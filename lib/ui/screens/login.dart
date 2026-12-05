import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/auth_logic.dart';
import '../../core/permissions.dart';
import '../../core/plain_text.dart';
import '../../core/remembered_email.dart';
import '../../data/auth_service.dart';
import '../../data/auth_bridge_service.dart';
import '../../data/firebase_auth_service.dart';
import '../../data/firebase_config.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets.dart';

/// The app gate: owner setup on first use, then email/password or
/// staff PIN login. Nothing inside the app is reachable without a
/// signed-in session. All messages are plain Indonesian.
class LoginPage extends ConsumerStatefulWidget {
  final bool locked;
  const LoginPage({super.key, this.locked = false});
  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  bool _loadingStaff = true;
  bool _hasStaff = false;
  bool _ownerKnown = false;
  bool _forceSignIn = false;
  bool _forceSetup = false;
  bool _needsConfirmation = false;
  bool _staffRowMissing = false;
  String? _loadError;
  bool _usePin = false;
  bool _busy = false;
  String? _error;
  Map<String, dynamic>? _selectedStaff;

  final _name = TextEditingController();
  final _business = TextEditingController(text: 'Usaha Saya');
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _pin = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    // Whether an owner account exists can only be read after
    // sign-in, because the staff table is only visible to a
    // signed-in account. Without a session the check returns
    // empty even when the account exists, so the setup screen
    // must always offer a way into the sign-in form. A small
    // on-device flag remembers that an owner was created or
    // signed in before, so returning users land on sign-in
    // instead of setup after signing out. It holds no business
    // data and never decides access by itself.
    bool ownerKnown = false;
    try {
      ownerKnown =
          (await SharedPreferences.getInstance()).getBool('ranpos_has_owner') ??
          false;
    } catch (_) {}
    // Remember only the email address from the last successful
    // email sign-in, so the next visit only asks for the password.
    // Passwords and PINs are never stored here.
    try {
      final lastEmail = await loadRememberedEmail();
      if (mounted &&
          _email.text.isEmpty &&
          lastEmail != null &&
          lastEmail.isNotEmpty) {
        _email.text = lastEmail;
      }
    } catch (_) {}
    try {
      final has = await AuthService().hasAnyStaff;
      if (mounted) {
        setState(() {
          _hasStaff = has;
          _ownerKnown = ownerKnown;
          _loadError = null;
          _loadingStaff = false;
        });
      }
    } catch (e) {
      // No silent local sign-in: when the data cannot be reached,
      // show one plain message with a retry instead of the login form.
      if (mounted) {
        setState(() {
          _ownerKnown = ownerKnown;
          _loadError = cleanUserMessage(e);
          _loadingStaff = false;
        });
      }
    }
  }

  Future<void> _markOwnerKnown() async {
    try {
      await (await SharedPreferences.getInstance()).setBool(
        'ranpos_has_owner',
        true,
      );
    } catch (_) {}
  }

  Future<void> _rememberEmail() async {
    await saveRememberedEmail(_email.text.trim());
  }

  /// Sign-in form when the user asked for it, the app is locked,
  /// a session is active with staff, or an owner was seen before.
  /// The setup form shows only on first use, or when the user
  /// explicitly asks to create or recover the owner account.
  bool get _showSignIn {
    if (widget.locked) return true;
    if (_forceSetup) return false;
    return _forceSignIn || _hasStaff || _ownerKnown;
  }

  void _setSession(Map<String, dynamic> staff) {
    final session = sessionFromStaff(staff);
    ref.read(currentSessionProvider.notifier).state = session;
    ref.read(staffSessionProvider.notifier).state = session.toMap();
    ref.read(refreshProvider.notifier).state++;
  }

  Future<void> _setupOwner() async {
    if (_name.text.trim().isEmpty ||
        _email.text.trim().isEmpty ||
        _business.text.trim().isEmpty) {
      setState(() => _error = 'Isi nama, email, dan nama usaha dulu.');
      return;
    }
    if (!isValidPassword(_password.text)) {
      setState(() => _error = 'Kata sandi minimal 6 karakter.');
      return;
    }
    if (!isValidPin(_pin.text.trim())) {
      setState(() => _error = 'PIN harus 4 sampai 6 angka.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _needsConfirmation = false;
    });
    try {
      final result = await AuthService().ensureOwner(
        name: _name.text.trim(),
        email: _email.text.trim(),
        password: _password.text,
        pin: _pin.text.trim(),
        businessName: _business.text.trim(),
      );
      final repo = ref.read(repoProvider);
      await repo.saveBusiness({
        'name': _business.text.trim(),
        'currency_code': 'IDR',
        'currency_symbol': 'Rp',
        'tax_percent': 10,
        'tax_inclusive': false,
        'address': '',
        'phone': '',
        'service_percent': 0,
      });
      await _markOwnerKnown();
      await _rememberEmail();
      _setSession(result.staff);
      if (result.recovered && mounted) {
        showPlainMessage(context, 'Akun lama dipakai lagi. Kamu sudah masuk.');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = cleanUserMessage(e);
          if (e is AuthFailure) {
            _needsConfirmation = e.kind == AuthFailureKind.emailNotConfirmed;
            // A recovery path that ends at sign-in must not trap
            // the user on the setup form with a dead-end error.
            if (e.kind == AuthFailureKind.alreadyRegistered) {
              _forceSignIn = true;
              _forceSetup = false;
            }
          }
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loginEmail() async {
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Isi email dan kata sandi dulu.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _needsConfirmation = false;
      _staffRowMissing = false;
    });
    try {
      final staff = await _attemptEmailSignIn();
      await _markOwnerKnown();
      await _rememberEmail();
      _setSession(staff);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = cleanUserMessage(e);
          if (e is AuthFailure) {
            _needsConfirmation = e.kind == AuthFailureKind.emailNotConfirmed;
            _staffRowMissing = e.kind == AuthFailureKind.staffRowMissing;
          }
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// One sign-in attempt, with one Firebase healing retry. A
  /// password reset through Firebase changes only the Firebase
  /// password until the sync runs, and an email Firebase already
  /// verified still blocks Supabase until the confirmation is
  /// copied over. In both cases the typed password is proven to
  /// Firebase, the sync runs, and the sign-in is tried once more.
  /// Anything else fails with the real error.
  Future<Map<String, dynamic>> _attemptEmailSignIn() async {
    try {
      return await AuthService().signInWithEmail(
        _email.text.trim(),
        _password.text,
      );
    } on AuthFailure catch (e) {
      if (e.kind != AuthFailureKind.invalidCredentials &&
          e.kind != AuthFailureKind.emailNotConfirmed) {
        rethrow;
      }
      bool healed;
      try {
        healed = e.kind == AuthFailureKind.invalidCredentials
            ? await AuthService().recoverPasswordViaFirebase(
                _email.text.trim(),
                _password.text,
              )
            : await AuthService().verifyEmailViaFirebase(
                _email.text.trim(),
                _password.text,
              );
      } on AuthBridgeUnavailable catch (syncError) {
        throw Exception(syncError.message);
      }
      if (!healed) rethrow;
      return await AuthService().signInWithEmail(
        _email.text.trim(),
        _password.text,
      );
    }
  }

  Future<void> _resendConfirmation() async {
    if (_email.text.trim().isEmpty) {
      setState(() => _error = 'Isi email dulu.');
      return;
    }
    setState(() => _busy = true);
    try {
      // Verification emails go through Firebase when it
      // initialized, landing on the owner's domain page. The
      // Supabase resend stays as the fallback when Firebase is
      // off or the password field is empty.
      if (FirebaseConfig.initialized && _password.text.isNotEmpty) {
        await FirebaseAuthService().sendVerificationEmail(
          _email.text.trim(),
          _password.text,
        );
        if (mounted) {
          showPlainMessage(
            context,
            'Email verifikasi dikirim ulang. Buka tautan di email, lalu tekan Masuk lagi.',
          );
        }
      } else {
        await AuthService().resendConfirmationEmail(_email.text.trim());
        if (mounted) {
          showPlainMessage(
            context,
            'Email konfirmasi dikirim ulang. Periksa kotak masuk email kamu.',
          );
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = cleanUserMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loginPin() async {
    if (_selectedStaff == null) {
      setState(() => _error = 'Pilih nama kamu dulu.');
      return;
    }
    if (!isValidPin(_pin.text.trim())) {
      setState(() => _error = 'PIN harus 4 sampai 6 angka.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // PIN is checked against the selected account only, so one
      // person's PIN can never open another person's account.
      final pos = ref.read(posProvider);
      final staff = await pos.staff();
      final row = staff.where((s) => s['id'] == _selectedStaff!['id']).toList();
      if (row.isEmpty) throw Exception('Akun tidak ditemukan.');
      final expected = hashCredentialHex(
        _pin.text.trim(),
        row.first['id'] as String,
      );
      if (row.first['pin_hash'] != expected) {
        // Reuse the shared lockout path through a failed attempt:
        // record it and surface the same plain message.
        final now = DateTime.now();
        final failed = (row.first['failed_attempts'] as int? ?? 0) + 1;
        String? lockUntil;
        if (failed >= maxFailedAttempts) {
          lockUntil = now.add(lockoutDuration).toIso8601String();
        }
        await pos.setStaffLock(row.first['id'] as String, failed, lockUntil);
        await pos.recordLoginAttempt(
          staffId: row.first['id'] as String,
          identifier: row.first['name'] as String,
          success: false,
        );
        if (lockUntil != null) {
          throw Exception(lockoutMessage(DateTime.parse(lockUntil), now));
        }
        throw Exception(
          'PIN salah. Sisa percobaan: ${maxFailedAttempts - failed}.',
        );
      }
      final checked = await AuthService().signInWithPin(_pin.text.trim());
      _setSession(checked);
    } catch (e) {
      if (mounted) setState(() => _error = cleanUserMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgotPassword() async {
    if (_email.text.trim().isEmpty) {
      setState(() => _error = 'Isi email dulu, lalu tekan Lupa kata sandi.');
      return;
    }
    setState(() => _busy = true);
    try {
      await AuthService().sendPasswordReset(_email.text.trim());
      if (mounted) {
        setState(() => _error = null);
        showPlainMessage(
          context,
          'Tautan pemulihan dikirim ke email kamu. Buka tautan itu, isi kata sandi baru di halaman yang terbuka, lalu masuk lagi di sini.',
        );
      }
    } catch (e) {
      if (mounted) setState(() => _error = cleanUserMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loadingStaff) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_loadError != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Masuk')),
        body: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'RanPOS',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Text(_loadError!),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    setState(() {
                      _loadingStaff = true;
                      _loadError = null;
                    });
                    _load();
                  },
                  child: const Text('Coba lagi'),
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (!_showSignIn) return _setupScaffold();
    return Scaffold(
      appBar: AppBar(title: const Text('Masuk')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.locked)
              const RanCard(
                child: Text(
                  'Aplikasi terkunci karena lama tidak dipakai. Masuk lagi untuk lanjut.',
                ),
              ),
            if (widget.locked) const SizedBox(height: 12),
            const Text(
              'RanPOS',
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              'Masuk untuk memakai kasir, stok, dan laporan.',
              style: TextStyle(color: RanTheme.mutedOf(context)),
            ),
            const SizedBox(height: 20),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                  value: false,
                  label: Text('Email dan kata sandi'),
                ),
                ButtonSegment(value: true, label: Text('PIN karyawan')),
              ],
              selected: {_usePin},
              onSelectionChanged: (v) => setState(() => _usePin = v.first),
            ),
            const SizedBox(height: 16),
            if (!_usePin) ...[
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Kata sandi'),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _busy ? null : _forgotPassword,
                  child: const Text('Lupa kata sandi'),
                ),
              ),
            ] else
              _pinForm(),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: RanTheme.dangerOf(context)),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _busy ? null : (_usePin ? _loginPin : _loginEmail),
                child: Text(_busy ? 'Memeriksa...' : 'Masuk'),
              ),
            ),
            const SizedBox(height: 12),
            if (_needsConfirmation) ...[
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: _busy ? null : _resendConfirmation,
                  child: const Text('Kirim ulang email konfirmasi'),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Sudah konfirmasi dari email? Tekan Masuk lagi.',
                style: TextStyle(
                  color: RanTheme.mutedOf(context),
                  fontSize: 12,
                ),
              ),
            ],
            if (_staffRowMissing) ...[
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                          _forceSetup = true;
                          _forceSignIn = false;
                          _error = null;
                          _staffRowMissing = false;
                        }),
                  child: const Text('Pulihkan akun pemilik'),
                ),
              ),
              const SizedBox(height: 8),
            ],
            TextButton(
              onPressed: _busy
                  ? null
                  : () => setState(() {
                      _forceSetup = true;
                      _forceSignIn = false;
                      _error = null;
                    }),
              child: const Text('Buat atau pulihkan akun pemilik'),
            ),
            Text(
              'Akun terkunci selama 5 menit setelah 5 kali gagal. Bila lupa PIN, hubungi pemilik usaha.',
              style: TextStyle(color: RanTheme.mutedOf(context), fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pinForm() {
    return FutureBuilder(
      future: ref.read(posProvider).staff(),
      builder: (context, snap) {
        final list = snap.data ?? const <Map<String, dynamic>>[];
        final active = list.where((s) => s['is_active'] == 1).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _selectedStaff?['id'] as String?,
              decoration: const InputDecoration(labelText: 'Nama kamu'),
              items: [
                for (final s in active)
                  DropdownMenuItem(
                    value: s['id'] as String,
                    child: Text(
                      '${s['name']} (${roleLabel(roleFromName(s['role'] as String?))})',
                    ),
                  ),
              ],
              onChanged: (v) => setState(() {
                _selectedStaff = active.where((s) => s['id'] == v).firstOrNull;
              }),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _pin,
              keyboardType: TextInputType.number,
              obscureText: true,
              maxLength: 6,
              decoration: const InputDecoration(
                labelText: 'PIN',
                counterText: '',
              ),
            ),
            if (_selectedStaff != null &&
                (_selectedStaff!['locked_until'] as String?) != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  lockoutMessage(
                    DateTime.tryParse(
                      _selectedStaff!['locked_until'] as String,
                    ),
                    DateTime.now(),
                  ),
                  style: TextStyle(color: RanTheme.dangerOf(context)),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _setupScaffold() {
    return Scaffold(
      appBar: AppBar(title: const Text('Mulai memakai RanPOS')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Buat akun pemilik',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              'Akun ini yang mengatur karyawan, paket, dan pengaturan. Isi sekali, lalu pakai untuk masuk.',
              style: TextStyle(color: RanTheme.mutedOf(context)),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _business,
              decoration: const InputDecoration(labelText: 'Nama usaha'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Nama kamu'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _password,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Kata sandi (minimal 6 karakter)',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _pin,
              keyboardType: TextInputType.number,
              obscureText: true,
              maxLength: 6,
              decoration: const InputDecoration(
                labelText: 'PIN (4 sampai 6 angka)',
                counterText: '',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: RanTheme.dangerOf(context)),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _busy ? null : _setupOwner,
                child: Text(_busy ? 'Menyimpan...' : 'Buat akun dan mulai'),
              ),
            ),
            const SizedBox(height: 12),
            if (_needsConfirmation) ...[
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: _busy ? null : _resendConfirmation,
                  child: const Text('Kirim ulang email konfirmasi'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: _busy ? null : _setupOwner,
                  child: const Text('Saya sudah konfirmasi, lanjutkan'),
                ),
              ),
              const SizedBox(height: 8),
            ],
            Center(
              child: TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                        _forceSignIn = true;
                        _forceSetup = false;
                        _error = null;
                        _needsConfirmation = false;
                      }),
                child: const Text('Sudah punya akun? Masuk'),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Kata sandi dan PIN hanya tersimpan dalam bentuk yang tidak bisa dibaca langsung. Jangan berikan PIN kamu ke orang lain.',
              style: TextStyle(color: RanTheme.mutedOf(context), fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
