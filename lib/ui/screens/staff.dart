import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/permissions.dart';
import '../../data/db.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets.dart';

class StaffPage extends ConsumerStatefulWidget {
  const StaffPage({super.key});
  @override
  ConsumerState<StaffPage> createState() => _StaffPageState();
}

class _StaffPageState extends ConsumerState<StaffPage> {
  Future<void> _edit([Map<String, dynamic>? existing]) async {
    final pos = ref.read(posProvider);
    final name = TextEditingController(
      text: existing?['name'] as String? ?? '',
    );
    final email = TextEditingController(
      text: existing?['email'] as String? ?? '',
    );
    final pin = TextEditingController();
    var role = existing?['role'] as String? ?? 'cashier';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(existing == null ? 'Tambah Karyawan' : 'Edit Karyawan'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Nama'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: email,
                decoration: const InputDecoration(labelText: 'Email'),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: role,
                decoration: const InputDecoration(labelText: 'Peran'),
                items: const [
                  DropdownMenuItem(value: 'owner', child: Text('Owner')),
                  DropdownMenuItem(value: 'manager', child: Text('Manager')),
                  DropdownMenuItem(value: 'cashier', child: Text('Kasir')),
                  DropdownMenuItem(
                    value: 'stock_keeper',
                    child: Text('Staf Inventaris'),
                  ),
                ],
                onChanged: (v) => setDlg(() => role = v ?? 'cashier'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: pin,
                keyboardType: TextInputType.number,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'PIN baru (kosongkan bila tidak diubah)',
                ),
              ),
              const Text(
                'PIN disimpan sebagai hash, bukan teks biasa.',
                style: TextStyle(color: RanTheme.muted, fontSize: 12),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    final id = existing?['id'] as String? ?? newId();
    var pinHash = existing?['pin_hash'] as String?;
    if (pin.text.isNotEmpty) pinHash = pos.hashPin(pin.text.trim(), id);
    try {
      await pos.upsertStaff({
        'id': id,
        'name': name.text.trim(),
        'email': email.text.trim(),
        'role': role,
        'pin_hash': pinHash,
        'outlet_id': existing?['outlet_id'],
        'is_active': 1,
        'last_login_at': existing?['last_login_at'],
        'created_at': existing?['created_at'] ?? nowIso(),
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
      return;
    }
    ref.read(refreshProvider.notifier).state++;
    setState(() {});
  }

  Future<void> _pinLogin() async {
    final pin = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Masuk dengan PIN'),
        content: TextField(
          controller: pin,
          keyboardType: TextInputType.number,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'PIN karyawan'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Masuk'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final found = await _PinAuth().lookup(ref, pin.text.trim());
    if (!mounted) return;
    if (found == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('PIN salah atau akun tidak aktif.')),
      );
    } else {
      ref.read(staffSessionProvider.notifier).state = found;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Masuk sebagai ${found['name']} (${found['role']}).'),
        ),
      );
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(refreshProvider);
    final pos = ref.watch(posProvider);
    final session = ref.watch(staffSessionProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Karyawan dan Hak Akses'),
        actions: [
          IconButton(
            icon: const Icon(Icons.login),
            onPressed: _pinLogin,
            tooltip: 'Masuk PIN',
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: RanTheme.accent,
        onPressed: () => _edit(),
        child: const Icon(Icons.add, color: Colors.white),
      ),
      body: FutureBuilder(
        future: pos.staff(),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final list = snap.data!;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              RanCard(
                child: Text(
                  session == null
                      ? 'Sesi saat ini: Admin (Owner). Masuk dengan PIN karyawan untuk menguji pembatasan peran.'
                      : 'Sesi saat ini: ${session['name']} (${session['role']}).',
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Matriks Hak Akses',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
              ),
              const SizedBox(height: 8),
              for (final role in StaffRole.values)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: RanCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          roleLabel(role),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          'Lihat modal: ${Permissions.canViewCost(role) ? 'Ya' : 'Tidak'}',
                        ),
                        Text(
                          'Lihat keuangan: ${Permissions.canViewFinance(role) ? 'Ya' : 'Tidak'}',
                        ),
                        Text(
                          'Setujui diskon/retur: ${Permissions.canApproveDiscount(role) ? 'Ya' : 'Tidak'}',
                        ),
                        Text(
                          'Kelola staf: ${Permissions.canManageStaff(role) ? 'Ya' : 'Tidak'}',
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              const Text(
                'Daftar Karyawan',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
              ),
              const SizedBox(height: 8),
              if (list.isEmpty)
                EmptyState(
                  title: 'Belum ada karyawan',
                  hint:
                      'Owner adalah akun default. Tambah karyawan dengan peran dan PIN.',
                )
              else
                for (final s in list)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: RanCard(
                      onTap: () => _edit(s),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s['name'] as String,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  roleLabel(roleFromName(s['role'] as String?)),
                                ),
                              ],
                            ),
                          ),
                          StatusChip(
                            label: s['is_active'] == 1 ? 'Aktif' : 'Nonaktif',
                            color: s['is_active'] == 1
                                ? RanTheme.green
                                : RanTheme.muted,
                            icon: Icons.person,
                          ),
                        ],
                      ),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}

class _PinAuth {
  Future<Map<String, String>?> lookup(WidgetRef ref, String pin) async {
    final pos = ref.read(posProvider);
    final staff = await pos.staff();
    for (final s in staff) {
      final hash = s['pin_hash'] as String?;
      if (hash == null) continue;
      if (pos.hashPin(pin, s['id'] as String) == hash && s['is_active'] == 1) {
        return {'name': s['name'] as String, 'role': s['role'] as String};
      }
    }
    return null;
  }
}
