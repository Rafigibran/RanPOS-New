import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/permissions.dart';
import '../../data/store.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'shell.dart';

/// First-run setup: on a fresh install the database holds no
/// business name and no staff rows, so the user is asked for
/// both before the cashier opens. The business name lands in
/// the business profile (receipts, header), the owner name
/// becomes the owner staff row (greeting, approvals), and the
/// session is updated so the new name is used right away.
/// Settings and the staff screen can change both later.
class SetupPage extends ConsumerStatefulWidget {
  const SetupPage({super.key});
  @override
  ConsumerState<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends ConsumerState<SetupPage> {
  final _business = TextEditingController();
  final _owner = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _business.dispose();
    _owner.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final businessName = _business.text.trim();
    final ownerName = _owner.text.trim();
    if (businessName.isEmpty || ownerName.isEmpty) {
      showPlainMessage(context, 'Isi nama usaha dan nama pemilik dulu.');
      return;
    }
    setState(() => _saving = true);
    try {
      final repo = ref.read(repoProvider);
      await repo.saveBusiness({
        'name': businessName,
        'currency_code': 'IDR',
        'currency_symbol': 'Rp',
        'tax_percent': 10,
      });
      final ownerId = newId();
      await ref.read(posProvider).upsertStaff({
        'id': ownerId,
        'owner_id': 'local-owner',
        'name': ownerName,
        'role': 'owner',
        'pin_hash': '',
        'outlet_id': null,
        'is_active': 1,
        'created_at': nowIso(),
      });
      final operator = SessionUser(
        staffId: ownerId,
        name: ownerName,
        role: StaffRole.owner,
      );
      ref.read(currentSessionProvider.notifier).state = operator;
      ref.read(staffSessionProvider.notifier).state = operator.toMap();
      if (!mounted) return;
      await Navigator.of(
        context,
      ).pushReplacement(MaterialPageRoute(builder: (_) => const ShellPage()));
    } catch (e) {
      if (mounted) showPlainMessage(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.storefront, size: 56, color: RanTheme.accent),
              const SizedBox(height: 16),
              const Text(
                'Selamat datang di RanPOS',
                textAlign: TextAlign.center,
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 22),
              ),
              const SizedBox(height: 8),
              Text(
                'Isi nama usaha dan nama pemilik dulu. '
                'Nanti bisa diubah lagi di Pengaturan dan Staf.',
                textAlign: TextAlign.center,
                style: TextStyle(color: RanTheme.mutedOf(context)),
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _business,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'Nama usaha'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _owner,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _save(),
                decoration: const InputDecoration(labelText: 'Nama pemilik'),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'Menyimpan...' : 'Mulai'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
