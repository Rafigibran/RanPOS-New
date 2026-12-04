import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/money.dart';
import '../../core/plain_text.dart';
import '../../state/app_state.dart';
import '../widgets.dart';

class StockToolsPage extends ConsumerStatefulWidget {
  const StockToolsPage({super.key});
  @override
  ConsumerState<StockToolsPage> createState() => _StockToolsPageState();
}

class _StockToolsPageState extends ConsumerState<StockToolsPage> {
  Future<void> _count(Map<String, dynamic> item) async {
    final counted = TextEditingController(text: '${item['stock_quantity']}');
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Stock Opname: ${item['name']}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Stok sistem: ${item['stock_quantity']}'),
            TextField(
              controller: counted,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Stok terhitung'),
            ),
            TextField(
              controller: note,
              decoration: const InputDecoration(labelText: 'Catatan selisih'),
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
    );
    if (ok != true) return;
    await ref
        .read(posProvider)
        .recordStockCount(
          itemId: item['id'] as String,
          countedQty: parseIntInput(counted.text),
          note: note.text.trim(),
        );
    ref.read(refreshProvider.notifier).state++;
    setState(() {});
  }

  Future<void> _transfer(Map<String, dynamic> item) async {
    final qty = TextEditingController(text: '1');
    final from = TextEditingController(text: 'Outlet 1');
    final to = TextEditingController(text: 'Outlet 2');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Transfer Stok Antar Outlet'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: from,
              decoration: const InputDecoration(labelText: 'Dari outlet'),
            ),
            TextField(
              controller: to,
              decoration: const InputDecoration(labelText: 'Ke outlet'),
            ),
            TextField(
              controller: qty,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Jumlah'),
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
            child: const Text('Transfer'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref
          .read(posProvider)
          .transferStock(
            itemId: item['id'] as String,
            qty: parseIntInput(qty.text),
            fromOutlet: from.text.trim(),
            toOutlet: to.text.trim(),
          );
      ref.read(refreshProvider.notifier).state++;
      setState(() {});
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(cleanUserMessage(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(refreshProvider);
    final repo = ref.watch(repoProvider);
    final pos = ref.watch(posProvider);
    final biz = ref.watch(businessProvider).value;
    final code = biz?['currency_code'] as String? ?? 'IDR';
    final symbol = biz?['currency_symbol'] as String? ?? 'Rp';
    return Scaffold(
      appBar: AppBar(title: const Text('Opname dan Transfer Stok')),
      body: FutureBuilder(
        future: Future.wait([
          repo.menuItems(),
          pos.stockCounts(),
          pos.inventoryValue(),
        ]),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final items = (snap.data![0] as List<Map<String, dynamic>>)
              .where((i) => i['stock_tracking'] == 1)
              .toList();
          final counts = snap.data![1] as List<Map<String, dynamic>>;
          final value = snap.data![2] as int;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              RanCard(
                child: Text(
                  'Laporan nilai persediaan: ${formatMoney(value, code, symbol)} (stok x harga modal).',
                ),
              ),
              const SizedBox(height: 12),
              for (final it in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: RanCard(
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            it['name'] as String,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        Text('Stok: ${it['stock_quantity']}'),
                        TextButton(
                          onPressed: () => _count(it),
                          child: const Text('Opname'),
                        ),
                        TextButton(
                          onPressed: () => _transfer(it),
                          child: const Text('Transfer'),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              const Text(
                'Riwayat Opname',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
              ),
              const SizedBox(height: 8),
              for (final c in counts)
                ListTile(
                  title: Text('Selisih: ${c['variance']}'),
                  subtitle: Text('${c['note']}'),
                  trailing: Text(
                    'Sistem ${c['system_qty']} -> Hitung ${c['counted_qty']}',
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
