import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/l10n.dart';
import '../../core/money.dart';
import '../../core/plain_text.dart';
import '../../data/supabase_backup.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets.dart';

const _paymentMethodOptions = [
  ('cash', 'Tunai'),
  ('qris', 'QRIS'),
  ('transfer', 'Transfer bank'),
  ('card', 'Kartu'),
];

/// Settings that are actually applied: currency, tax, service
/// charge, date and number format, receipt number prefix, enabled
/// payment methods, language, theme, negative stock, rounding,
/// and auto lock. All labels are plain Indonesian; technical
/// detail stays in the owner guide only.
class SettingsPage extends ConsumerStatefulWidget {
  final String lang;
  const SettingsPage({super.key, required this.lang});
  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  bool _loaded = false;
  String _status = '';
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _footer = TextEditingController();
  final _logo = TextEditingController();
  final _tax = TextEditingController();
  final _service = TextEditingController();
  final _prefix = TextEditingController();
  final _lockMinutes = TextEditingController();
  String _currency = 'IDR';
  bool _taxInclusive = false;
  String _dateFormat = 'dd/mm/yyyy';
  String _numberFormat = 'id';
  Set<String> _methods = {'cash', 'qris', 'transfer', 'card'};
  bool _allowNegative = false;
  bool _rounding = false;
  String _theme = 'light';

  String tr(String k) => L.t(widget.lang, k);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repo = ref.read(repoProvider);
    final biz = await repo.business();
    final settings = await repo.allSettings();
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _name.text = biz?['name'] as String? ?? '';
      _address.text = biz?['address'] as String? ?? '';
      _phone.text = biz?['phone'] as String? ?? '';
      _email.text = biz?['email'] as String? ?? '';
      _footer.text = biz?['receipt_footer'] as String? ?? '';
      _logo.text = biz?['logo_path'] as String? ?? '';
      _tax.text = (biz?['tax_percent'] as int? ?? 10).toString();
      _service.text = (biz?['service_percent'] as int? ?? 0).toString();
      _currency = biz?['currency_code'] as String? ?? 'IDR';
      _taxInclusive = (biz?['tax_inclusive'] as int? ?? 0) == 1;
      _dateFormat = settings['date_format'] ?? 'dd/mm/yyyy';
      _numberFormat = settings['number_format'] ?? 'id';
      _prefix.text = settings['receipt_prefix'] ?? 'RAN';
      _methods = (settings['payment_methods'] ?? 'cash,qris,transfer,card')
          .split(',')
          .where((e) => e.isNotEmpty)
          .toSet();
      if (_methods.isEmpty) _methods = {'cash'};
      _allowNegative = settings['allow_negative_stock'] == '1';
      _rounding = settings['round_total'] == '1';
      _lockMinutes.text = settings['auto_lock_minutes'] ?? '5';
      _theme = prefs.getString('ranpos_theme_mode') ?? 'light';
      _loaded = true;
    });
  }

  Future<void> _save() async {
    final repo = ref.read(repoProvider);
    await repo.saveBusiness({
      'name': _name.text.trim(),
      'currency_code': _currency,
      'currency_symbol': currencySymbols[_currency] ?? _currency,
      'tax_percent': parseIntInput(_tax.text),
      'tax_inclusive': _taxInclusive,
      'address': _address.text.trim(),
      'phone': _phone.text.trim(),
      'service_percent': parseIntInput(_service.text),
      'email': _email.text.trim(),
      'receipt_footer': _footer.text.trim(),
      'logo_path': _logo.text.trim(),
    });
    await repo.setSetting('date_format', _dateFormat);
    await repo.setSetting('number_format', _numberFormat);
    await repo.setSetting('receipt_prefix', _prefix.text.trim());
    await repo.setSetting('payment_methods', _methods.join(','));
    await repo.setSetting('allow_negative_stock', _allowNegative ? '1' : '0');
    await repo.setSetting('round_total', _rounding ? '1' : '0');
    final lock = int.tryParse(_lockMinutes.text) ?? 5;
    await repo.setSetting('auto_lock_minutes', lock.clamp(1, 60).toString());
    ref.read(refreshProvider.notifier).state++;
    if (mounted) {
      showPlainMessage(context, 'Pengaturan tersimpan.');
    }
  }

  Future<void> _localBackup() async {
    final repo = ref.read(repoProvider);
    final backup = await repo.buildBackup();
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/ranpos-backup.json');
    await file.writeAsString(jsonEncode(backup));
    if (mounted) {
      setState(() => _status = 'Cadangan tersimpan di HP ini.');
    }
  }

  Future<void> _localRestore() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/ranpos-backup.json');
    if (!await file.exists()) {
      setState(() => _status = 'Belum ada file cadangan di HP ini.');
      return;
    }
    if (!mounted) return;
    final ok = await confirmAction(
      context,
      title: 'Pulihkan cadangan?',
      message:
          'Data yang ada sekarang akan diganti dengan isi cadangan. Lanjutkan?',
      confirmLabel: 'Pulihkan',
    );
    if (!ok) return;
    try {
      final data =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      await ref.read(repoProvider).restoreBackup(data);
      ref.read(refreshProvider.notifier).state++;
      setState(() => _status = 'Cadangan berhasil dipulihkan.');
    } catch (e) {
      setState(() => _status = cleanUserMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final langChoice = ref.watch(languageProvider);
    if (!_loaded) {
      return Scaffold(
        appBar: AppBar(title: Text(tr('settings'))),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(tr('settings'))),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Usaha',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Nama usaha'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _address,
              decoration: const InputDecoration(labelText: 'Alamat'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _phone,
              decoration: const InputDecoration(labelText: 'Nomor telepon'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _email,
              decoration: const InputDecoration(labelText: 'Email usaha'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _footer,
              decoration: const InputDecoration(
                labelText: 'Tulisan di bawah struk',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _logo,
              decoration: const InputDecoration(
                labelText: 'Lokasi file logo (opsional)',
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _currency,
              decoration: const InputDecoration(labelText: 'Mata uang'),
              items: [
                for (final e in currencySymbols.entries)
                  DropdownMenuItem(
                    value: e.key,
                    child: Text('${e.key} (${e.value})'),
                  ),
              ],
              onChanged: (v) => setState(() => _currency = v ?? 'IDR'),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _tax,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Pajak (%)'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _service,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Biaya layanan (%)',
                    ),
                  ),
                ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Harga sudah termasuk pajak'),
              value: _taxInclusive,
              onChanged: (v) => setState(() => _taxInclusive = v),
            ),
            const SizedBox(height: 12),
            const Text(
              'Struk dan transaksi',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _prefix,
              decoration: const InputDecoration(
                labelText: 'Awalan nomor struk',
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _dateFormat,
              decoration: const InputDecoration(labelText: 'Format tanggal'),
              items: const [
                DropdownMenuItem(
                  value: 'dd/mm/yyyy',
                  child: Text('Hari/Bulan/Tahun (31/12/2026)'),
                ),
                DropdownMenuItem(
                  value: 'mm/dd/yyyy',
                  child: Text('Bulan/Hari/Tahun (12/31/2026)'),
                ),
                DropdownMenuItem(
                  value: 'yyyy-mm-dd',
                  child: Text('Tahun-Bulan-Hari (2026-12-31)'),
                ),
              ],
              onChanged: (v) => setState(() => _dateFormat = v ?? 'dd/mm/yyyy'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _numberFormat,
              decoration: const InputDecoration(labelText: 'Format angka'),
              items: const [
                DropdownMenuItem(
                  value: 'id',
                  child: Text('Indonesia (1.000,50)'),
                ),
                DropdownMenuItem(
                  value: 'en',
                  child: Text('Inggris (1,000.50)'),
                ),
              ],
              onChanged: (v) => setState(() => _numberFormat = v ?? 'id'),
            ),
            const SizedBox(height: 12),
            const Text(
              'Metode bayar yang dipakai',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            for (final (value, label) in _paymentMethodOptions)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(label),
                value: _methods.contains(value),
                onChanged: (v) => setState(() {
                  if (v == true) {
                    _methods.add(value);
                  } else {
                    _methods.remove(value);
                  }
                  if (_methods.isEmpty) _methods.add('cash');
                }),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Izinkan stok minus'),
              subtitle: const Text(
                'Bila dimatikan, penjualan melebihi stok akan ditolak.',
              ),
              value: _allowNegative,
              onChanged: (v) => setState(() => _allowNegative = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Bulatkan total ke 500 terdekat'),
              value: _rounding,
              onChanged: (v) => setState(() => _rounding = v),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _lockMinutes,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Kunci otomatis setelah (menit)',
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _theme,
              decoration: const InputDecoration(labelText: 'Tampilan'),
              items: const [
                DropdownMenuItem(value: 'light', child: Text('Terang')),
                DropdownMenuItem(value: 'dark', child: Text('Gelap')),
              ],
              onChanged: (v) async {
                if (v == null) return;
                setState(() => _theme = v);
                ref.read(themeModeProvider.notifier).state = v == 'dark'
                    ? ThemeMode.dark
                    : ThemeMode.light;
                final prefs = await SharedPreferences.getInstance();
                await prefs.setString('ranpos_theme_mode', v);
              },
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _save,
                child: const Text('Simpan pengaturan'),
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Bahasa',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              key: ValueKey(langChoice),
              initialValue: langChoice,
              items: [
                DropdownMenuItem(
                  value: 'system',
                  child: Text(tr('systemDefault')),
                ),
                const DropdownMenuItem(
                  value: 'id',
                  child: Text('Bahasa Indonesia'),
                ),
                const DropdownMenuItem(value: 'en', child: Text('English')),
                const DropdownMenuItem(value: 'ja', child: Text('日本語')),
                const DropdownMenuItem(value: 'zh', child: Text('简体中文')),
                const DropdownMenuItem(value: 'es', child: Text('Español')),
                const DropdownMenuItem(value: 'ar', child: Text('العربية')),
              ],
              onChanged: (v) async {
                if (v == null) return;
                ref.read(languageProvider.notifier).state = v;
                final prefs = await SharedPreferences.getInstance();
                await prefs.setString('ranpos_language', v);
              },
            ),
            const SizedBox(height: 24),
            const Text(
              'Cadangan data',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
            const SizedBox(height: 8),
            const Text(
              'Cadangan tersimpan di HP ini. Cadangan ke server hanya bila pemilik sudah menyiapkan akun cadangan.',
              style: TextStyle(color: RanTheme.muted, fontSize: 12),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _localBackup,
                    child: const Text('Buat cadangan'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: _localRestore,
                    child: const Text('Pulihkan cadangan'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            const Text(
              'Cadangan ke server (opsional)',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
            const SizedBox(height: 8),
            const Text(
              'Hanya isi dengan alamat dan kunci akses akun cadangan milik usaha. Jangan isi kunci rahasia di sini.',
              style: TextStyle(color: RanTheme.muted, fontSize: 12),
            ),
            const SizedBox(height: 12),
            _ServerBackupForm(onStatus: (s) => setState(() => _status = s)),
            if (_status.isNotEmpty) ...[
              const SizedBox(height: 12),
              RanCard(child: Text(_status)),
            ],
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () async {
                  final ok = await confirmAction(
                    context,
                    title: 'Hapus semua data?',
                    message:
                        'Semua produk, transaksi, dan pengaturan akan dihapus dari HP ini. Buat cadangan dulu bila data masih dibutuhkan.',
                  );
                  if (ok) {
                    await ref.read(repoProvider).clearAllData();
                    ref.read(refreshProvider.notifier).state++;
                  }
                },
                child: const Text('Hapus semua data'),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'RanPOS 1.2.0, com.rafdevplay.ranpos. Data tersimpan di HP dan bisa dipakai tanpa internet.',
              style: TextStyle(color: RanTheme.muted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class _ServerBackupForm extends ConsumerStatefulWidget {
  final void Function(String) onStatus;
  const _ServerBackupForm({required this.onStatus});
  @override
  ConsumerState<_ServerBackupForm> createState() => _ServerBackupFormState();
}

class _ServerBackupFormState extends ConsumerState<_ServerBackupForm> {
  final _url = TextEditingController();
  final _key = TextEditingController();
  final _email = TextEditingController();
  final _pass = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    SupabaseBackup.connection().then((c) {
      if (mounted) {
        setState(() {
          _url.text = c.$1 ?? '';
          _key.text = c.$2 ?? '';
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TextField(
          controller: _url,
          decoration: const InputDecoration(
            labelText: 'Alamat server cadangan',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _key,
          decoration: const InputDecoration(labelText: 'Kunci akses'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _email,
          decoration: const InputDecoration(labelText: 'Email akun'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _pass,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Kata sandi akun'),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _busy
                    ? null
                    : () async {
                        setState(() => _busy = true);
                        try {
                          if (SupabaseBackup.looksLikeSecretKey(_key.text)) {
                            throw Exception(
                              'Kunci rahasia tidak boleh dipakai di sini.',
                            );
                          }
                          await SupabaseBackup.saveConnection(
                            _url.text,
                            _key.text,
                          );
                          final ok = await SupabaseBackup.testConnection(
                            _url.text,
                            _key.text,
                          );
                          widget.onStatus(
                            ok
                                ? 'Koneksi ke server cadangan berhasil.'
                                : 'Koneksi ke server cadangan gagal. Periksa alamat dan kunci, lalu coba lagi.',
                          );
                        } catch (e) {
                          widget.onStatus(cleanUserMessage(e));
                        }
                        if (mounted) setState(() => _busy = false);
                      },
                child: const Text('Uji koneksi'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: _busy
                    ? null
                    : () async {
                        setState(() => _busy = true);
                        try {
                          await SupabaseBackup.saveConnection(
                            _url.text,
                            _key.text,
                          );
                          await SupabaseBackup.signIn(
                            _url.text,
                            _key.text,
                            _email.text,
                            _pass.text,
                          );
                          widget.onStatus('Masuk ke akun cadangan berhasil.');
                        } catch (e) {
                          widget.onStatus(cleanUserMessage(e));
                        }
                        if (mounted) setState(() => _busy = false);
                      },
                child: const Text('Simpan dan masuk'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _busy
                    ? null
                    : () async {
                        setState(() => _busy = true);
                        try {
                          final backup = await ref
                              .read(repoProvider)
                              .buildBackup();
                          await SupabaseBackup.uploadBackup(backup);
                          widget.onStatus('Cadangan terkirim ke server.');
                        } catch (e) {
                          widget.onStatus(cleanUserMessage(e));
                        }
                        if (mounted) setState(() => _busy = false);
                      },
                child: const Text('Cadangkan ke server'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextButton(
                onPressed: () async {
                  await SupabaseBackup.disconnect();
                  widget.onStatus('Koneksi cadangan diputuskan.');
                },
                child: const Text('Putuskan'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
