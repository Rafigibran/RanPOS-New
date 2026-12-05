import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/auth_logic.dart';
import '../../core/permissions.dart';
import '../../data/store.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'activity_log.dart';

/// Staff management. There is no login: the app opens straight
/// to the cashier. Staff rows exist so PIN approvals can tell
/// who approved, and so the permission matrix documents what
/// each role may do. A staff row needs only a name, a role, and
/// an optional PIN; the PIN is only asked for approvals.
class StaffPage extends ConsumerStatefulWidget {
  const StaffPage({super.key});
  @override
  ConsumerState<StaffPage> createState() => _StaffPageState();
}

class _StaffPageState extends ConsumerState<StaffPage> {
  Future<void> _edit([Map<String, dynamic>? existing]) async {
    final pos = ref.read(posProvider);
    final session = ref.read(currentSessionProvider);
    final isNew = existing == null;
    final name = TextEditingController(
      text: existing?['name'] as String? ?? '',
    );
    final pin = TextEditingController();
    var role = existing?['role'] as String? ?? 'cashier';
    var active = (existing?['is_active'] as int? ?? 1) == 1;
    String? outletId = existing?['outlet_id'] as String?;
    final outlets = await pos.outlets();
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(isNew ? 'Tambah Karyawan' : 'Edit Karyawan'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'Nama'),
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
                DropdownButtonFormField<String?>(
                  initialValue: outletId,
                  decoration: const InputDecoration(labelText: 'Outlet'),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('Semua outlet'),
                    ),
                    for (final o in outlets)
                      DropdownMenuItem(
                        value: o['id'] as String,
                        child: Text(o['name'] as String),
                      ),
                  ],
                  onChanged: (v) => setDlg(() => outletId = v),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: pin,
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  maxLength: 6,
                  decoration: InputDecoration(
                    labelText: isNew
                        ? 'PIN persetujuan (4 sampai 6 angka, boleh kosong)'
                        : 'PIN persetujuan baru (kosongkan bila tidak diubah)',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'PIN hanya dipakai untuk menyetujui diskon, retur, dan pembatalan. PIN disimpan dalam bentuk yang tidak bisa dibaca langsung.',
                  style: TextStyle(
                    color: RanTheme.mutedOf(context),
                    fontSize: 12,
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Akun aktif'),
                  subtitle: const Text('Akun nonaktif tidak bisa menyetujui.'),
                  value: active,
                  onChanged: (v) => setDlg(() => active = v),
                ),
              ],
            ),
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
    if (ok != true || !mounted) return;
    if (name.text.trim().isEmpty) {
      showPlainMessage(context, 'Isi nama dulu.');
      return;
    }
    if (pin.text.isNotEmpty && !isValidPin(pin.text.trim())) {
      showPlainMessage(context, 'PIN harus 4 sampai 6 angka.');
      return;
    }
    final id = existing?['id'] as String? ?? newId();
    final row = <String, dynamic>{
      'id': id,
      'name': name.text.trim(),
      'role': role,
      'pin_hash': existing?['pin_hash'],
      'outlet_id': outletId,
      'is_active': active ? 1 : 0,
      'created_at': existing?['created_at'] ?? nowIso(),
    };
    if (pin.text.isNotEmpty) {
      row['pin_hash'] = hashCredentialHex(pin.text.trim(), id);
    }
    try {
      await pos.upsertStaff(row);
      await pos.logActivity(
        session?.name ?? 'Sistem',
        session?.role.name ?? '',
        isNew ? 'Tambah karyawan' : 'Edit karyawan',
        name.text.trim(),
      );
    } catch (e) {
      if (mounted) showPlainMessage(context, e);
      return;
    }
    ref.read(refreshProvider.notifier).state++;
    setState(() {});
  }

  Future<void> _delete(Map<String, dynamic> s) async {
    final ok = await confirmAction(
      context,
      title: 'Hapus karyawan?',
      message:
          'Akun ${s['name']} akan dihapus. Riwayat transaksi yang sudah ada tidak ikut terhapus.',
    );
    if (!ok) return;
    try {
      await ref.read(posProvider).deleteStaff(s['id'] as String);
    } catch (e) {
      if (mounted) showPlainMessage(context, e);
      return;
    }
    ref.read(refreshProvider.notifier).state++;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(refreshProvider);
    final pos = ref.watch(posProvider);
    final session = ref.watch(currentSessionProvider);
    final canManage =
        session != null && Permissions.canManageStaff(session.role);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Karyawan dan Hak Akses'),
        actions: [
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: 'Riwayat aktivitas',
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const ActivityLogPage())),
          ),
        ],
      ),
      floatingActionButton: canManage
          ? FloatingActionButton(
              backgroundColor: RanTheme.accent,
              onPressed: () => _edit(),
              child: const Icon(Icons.add, color: Colors.white),
            )
          : null,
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      session == null
                          ? 'Aplikasi berjalan tanpa login.'
                          : 'Operator: ${session.name} (${roleLabel(session.role)}).',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Aplikasi langsung membuka kasir tanpa login. PIN hanya dipakai untuk persetujuan diskon, retur, dan pembatalan. Bila belum ada PIN pemilik atau manager, persetujuan berjalan tanpa PIN.',
                    ),
                  ],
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
                          'Lihat harga modal: ${Permissions.canViewCost(role) ? 'Ya' : 'Tidak'}',
                        ),
                        Text(
                          'Lihat laporan keuangan: ${Permissions.canViewFinance(role) ? 'Ya' : 'Tidak'}',
                        ),
                        Text(
                          'Setujui diskon dan retur: ${Permissions.canApproveDiscount(role) ? 'Ya' : 'Tidak'}',
                        ),
                        Text(
                          'Kelola karyawan: ${Permissions.canManageStaff(role) ? 'Ya' : 'Tidak'}',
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
                const EmptyState(
                  title: 'Belum ada karyawan',
                  hint:
                      'Tambah karyawan di sini bila perlu. PIN persetujuan bisa diatur per karyawan.',
                )
              else
                for (final s in list)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: RanCard(
                      onTap: canManage ? () => _edit(s) : null,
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
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          StatusChip(
                            label: s['is_active'] == 1 ? 'Aktif' : 'Nonaktif',
                            color: s['is_active'] == 1
                                ? RanTheme.green
                                : RanTheme.mutedOf(context),
                            icon: Icons.person,
                          ),
                          if (canManage)
                            IconButton(
                              icon: const Icon(Icons.delete_outline),
                              tooltip: 'Hapus',
                              onPressed: () => _delete(s),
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
