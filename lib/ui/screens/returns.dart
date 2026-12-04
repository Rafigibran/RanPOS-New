import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/permissions.dart';
import '../../core/plain_text.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets.dart';

class ReturnsPage extends ConsumerStatefulWidget {
  const ReturnsPage({super.key});
  @override
  ConsumerState<ReturnsPage> createState() => _ReturnsPageState();
}

class _ReturnsPageState extends ConsumerState<ReturnsPage> {
  Future<void> _create() async {
    final repo = ref.read(repoProvider);
    final pos = ref.read(posProvider);
    final orders = await repo.orders();
    if (!mounted) return;
    final payable = orders
        .where((o) => o['order_status'] != 'cancelled')
        .take(20)
        .toList();
    if (payable.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Belum ada transaksi untuk diretur.')),
        );
      }
      return;
    }
    var orderId = payable.first['id'] as String;
    final reason = TextEditingController();
    var method = 'cash';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Retur Baru'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: orderId,
                  decoration: const InputDecoration(labelText: 'Transaksi'),
                  items: [
                    for (final o in payable)
                      DropdownMenuItem(
                        value: o['id'] as String,
                        child: Text(o['display_number'] as String),
                      ),
                  ],
                  onChanged: (v) => setDlg(() => orderId = v!),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: reason,
                  decoration: const InputDecoration(labelText: 'Alasan retur'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: method,
                  decoration: const InputDecoration(
                    labelText: 'Metode pengembalian dana',
                  ),
                  items: const [
                    DropdownMenuItem(value: 'cash', child: Text('Tunai')),
                    DropdownMenuItem(value: 'qris', child: Text('QRIS')),
                    DropdownMenuItem(
                      value: 'transfer',
                      child: Text('Transfer'),
                    ),
                    DropdownMenuItem(
                      value: 'replacement',
                      child: Text('Ganti produk'),
                    ),
                  ],
                  onChanged: (v) => setDlg(() => method = v ?? 'cash'),
                ),
                Text(
                  'Pilih item dan jumlah yang diretur pada langkah berikutnya. Stok dikembalikan otomatis.',
                  style: TextStyle(
                    color: RanTheme.mutedOf(context),
                    fontSize: 12,
                  ),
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
              child: const Text('Lanjut'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || reason.text.trim().isEmpty) return;
    final allItems = await repo.orderItems(orderId);
    final chosen = await _pickReturnItems(allItems);
    if (chosen == null || chosen.isEmpty) return;
    final session = ref.read(currentSessionProvider);
    final role =
        session?.role ?? roleFromName(ref.read(staffSessionProvider)?['role']);
    String? approvedBy;
    if (!mounted) return;
    if (!Permissions.canApproveReturn(role)) {
      approvedBy = await askApproval(
        context,
        'Retur ini butuh persetujuan PIN Owner atau Manager.',
      );
      if (approvedBy == null) return;
    }
    try {
      await pos.createReturn(
        orderId: orderId,
        items: chosen,
        reason: reason.text.trim(),
        refundMethod: method,
        role: role,
        approvedBy: approvedBy,
      );
      ref.read(refreshProvider.notifier).state++;
      setState(() {});
      if (mounted) {
        showPlainMessage(context, 'Retur selesai, stok dikembalikan.');
      }
    } catch (e) {
      if (mounted) {
        showPlainMessage(context, e);
      }
    }
  }

  Future<List<Map<String, dynamic>>?> _pickReturnItems(
    List<Map<String, dynamic>> items,
  ) async {
    final qtys = <String, int>{
      for (final i in items) i['id'] as String: i['quantity'] as int,
    };
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Item yang diretur'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final i in items)
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${i['item_name']} (dibeli ${i['quantity']})',
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.remove_circle_outline),
                        onPressed: () => setDlg(() {
                          final q = (qtys[i['id'] as String] ?? 0) - 1;
                          qtys[i['id'] as String] = q < 0 ? 0 : q;
                        }),
                      ),
                      Text('${qtys[i['id'] as String] ?? 0}'),
                      IconButton(
                        icon: const Icon(Icons.add_circle_outline),
                        onPressed: () => setDlg(() {
                          final q = (qtys[i['id'] as String] ?? 0) + 1;
                          final max = i['quantity'] as int;
                          qtys[i['id'] as String] = q > max ? max : q;
                        }),
                      ),
                    ],
                  ),
                Text(
                  'Jumlah 0 berarti item tidak diretur.',
                  style: TextStyle(
                    color: RanTheme.mutedOf(context),
                    fontSize: 12,
                  ),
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
              child: const Text('Proses Retur'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return null;
    return [
      for (final i in items)
        if ((qtys[i['id'] as String] ?? 0) > 0)
          {
            'menu_item_id': i['menu_item_id'],
            'item_name': i['item_name'],
            'qty': qtys[i['id'] as String],
            'price_minor': i['price_minor'],
          },
    ];
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(refreshProvider);
    final pos = ref.watch(posProvider);
    final biz = ref.watch(businessProvider).value;
    final code = biz?['currency_code'] as String? ?? 'IDR';
    final symbol = biz?['currency_symbol'] as String? ?? 'Rp';
    return Scaffold(
      appBar: AppBar(title: const Text('Retur dan Pengembalian Dana')),
      floatingActionButton: FloatingActionButton(
        backgroundColor: RanTheme.accent,
        onPressed: _create,
        child: const Icon(Icons.add, color: Colors.white),
      ),
      body: FutureBuilder(
        future: pos.returns(),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final list = snap.data!;
          if (list.isEmpty) {
            return EmptyState(
              title: 'Belum ada retur',
              hint: 'Retur sebagian atau seluruh transaksi dari tombol tambah.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, i) {
              final r = list[i];
              return RanCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Retur ${formatDateText(DateTime.tryParse(r['created_at'] as String) ?? DateTime.now(), 'dd/mm/yyyy')}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        MoneyText(
                          r['total_minor'] as int,
                          code: code,
                          symbol: symbol,
                        ),
                      ],
                    ),
                    Text('Alasan: ${r['reason']}'),
                    Text('Disetujui: ${r['approved_by'] ?? '-'}'),
                    Text('Metode: ${r['refund_method']}'),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
