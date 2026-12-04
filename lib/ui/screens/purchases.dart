import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/money.dart';
import '../../data/db.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets.dart';

class PurchasesPage extends ConsumerStatefulWidget {
  const PurchasesPage({super.key});
  @override
  ConsumerState<PurchasesPage> createState() => _PurchasesPageState();
}

class _PurchasesPageState extends ConsumerState<PurchasesPage> {
  int _tab = 0;

  Future<void> _supplierDialog([Map<String, dynamic>? existing]) async {
    final name = TextEditingController(
      text: existing?['name'] as String? ?? '',
    );
    final phone = TextEditingController(
      text: existing?['phone'] as String? ?? '',
    );
    final address = TextEditingController(
      text: existing?['address'] as String? ?? '',
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Tambah Supplier' : 'Edit Supplier'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Nama supplier'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: phone,
              decoration: const InputDecoration(labelText: 'Telepon'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: address,
              decoration: const InputDecoration(labelText: 'Alamat'),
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
    if (ok != true || name.text.trim().isEmpty) return;
    await ref.read(posProvider).upsertSupplier({
      'id': existing?['id'] ?? newId(),
      'name': name.text.trim(),
      'contact_name': existing?['contact_name'] ?? '',
      'phone': phone.text.trim(),
      'email': existing?['email'] ?? '',
      'address': address.text.trim(),
      'notes': existing?['notes'] ?? '',
      'debt_minor': existing?['debt_minor'] ?? 0,
      'created_at': existing?['created_at'] ?? nowIso(),
    });
    ref.read(refreshProvider.notifier).state++;
    setState(() {});
  }

  Future<void> _createPo(
    List<Map<String, dynamic>> suppliers,
    List<Map<String, dynamic>> products,
  ) async {
    if (suppliers.isEmpty || products.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tambah supplier dan produk dulu.')),
      );
      return;
    }
    var supplierId = suppliers.first['id'] as String;
    final selected = <String, int>{};
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Purchase Order Baru'),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: supplierId,
                    decoration: const InputDecoration(labelText: 'Supplier'),
                    items: [
                      for (final s in suppliers)
                        DropdownMenuItem(
                          value: s['id'] as String,
                          child: Text(s['name'] as String),
                        ),
                    ],
                    onChanged: (v) => setDlg(() => supplierId = v!),
                  ),
                  const SizedBox(height: 8),
                  for (final p in products)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(p['name'] as String),
                      subtitle: Text(
                        'Modal ${formatMoney(p['cost_minor'] as int? ?? 0, 'IDR', 'Rp')}',
                      ),
                      value: selected.containsKey(p['id'] as String),
                      onChanged: (v) => setDlg(() {
                        if (v == true) {
                          selected[p['id'] as String] = 10;
                        } else {
                          selected.remove(p['id']);
                        }
                      }),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Buat PO'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || selected.isEmpty) return;
    final items = selected.entries.map((e) {
      final p = products.firstWhere((x) => x['id'] == e.key);
      return {
        'menu_item_id': e.key,
        'item_name': p['name'],
        'qty': e.value,
        'cost_minor': p['cost_minor'] ?? 0,
      };
    }).toList();
    await ref
        .read(posProvider)
        .createPurchaseOrder(supplierId: supplierId, items: items);
    ref.read(refreshProvider.notifier).state++;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(refreshProvider);
    final pos = ref.watch(posProvider);
    final repo = ref.watch(repoProvider);
    final biz = ref.watch(businessProvider).value;
    final code = biz?['currency_code'] as String? ?? 'IDR';
    final symbol = biz?['currency_symbol'] as String? ?? 'Rp';
    return Scaffold(
      appBar: AppBar(title: const Text('Supplier dan Pembelian')),
      body: FutureBuilder(
        future: Future.wait([
          pos.suppliers(),
          pos.purchaseOrders(),
          repo.menuItems(),
        ]),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final suppliers = snap.data![0];
          final posList = snap.data![1];
          final totalDebt = suppliers.fold<int>(
            0,
            (a, s) => a + (s['debt_minor'] as int),
          );
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(child: _tabBtn('Supplier', 0)),
                    const SizedBox(width: 8),
                    Expanded(child: _tabBtn('Purchase Order', 1)),
                  ],
                ),
              ),
              Expanded(
                child: _tab == 0
                    ? ListView(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        children: [
                          RanCard(
                            child: Text(
                              'Total utang supplier: ${formatMoney(totalDebt, code, symbol)}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          for (final s in suppliers)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: RanCard(
                                onTap: () => _supplierDialog(s),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      s['name'] as String,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    if ((s['phone'] as String? ?? '')
                                        .isNotEmpty)
                                      Text(
                                        s['phone'] as String,
                                        style: const TextStyle(
                                          color: RanTheme.muted,
                                        ),
                                      ),
                                    if ((s['address'] as String? ?? '')
                                        .isNotEmpty)
                                      Text(
                                        s['address'] as String,
                                        style: const TextStyle(
                                          color: RanTheme.muted,
                                        ),
                                      ),
                                    Text(
                                      'Utang: ${formatMoney(s['debt_minor'] as int, code, symbol)}',
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          if (suppliers.isEmpty)
                            EmptyState(
                              title: 'Belum ada supplier',
                              hint: 'Tekan tombol tambah di bawah.',
                            ),
                        ],
                      )
                    : ListView(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        children: [
                          for (final po in posList)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: RanCard(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          po['number'] as String,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        StatusChip(
                                          label: po['status'] as String,
                                          color: RanTheme.blue,
                                          icon: Icons.shopping_bag,
                                        ),
                                      ],
                                    ),
                                    Text(
                                      'Total: ${formatMoney(po['total_minor'] as int, code, symbol)}',
                                    ),
                                    Text(
                                      'Dibayar: ${formatMoney(po['paid_minor'] as int, code, symbol)}',
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        if (po['status'] != 'received' &&
                                            po['status'] != 'paid')
                                          Expanded(
                                            child: OutlinedButton(
                                              onPressed: () async {
                                                await pos.receivePurchaseOrder(
                                                  po['id'] as String,
                                                );
                                                ref
                                                    .read(
                                                      refreshProvider.notifier,
                                                    )
                                                    .state++;
                                                setState(() {});
                                              },
                                              child: const Text(
                                                'Terima Barang',
                                              ),
                                            ),
                                          ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: ElevatedButton(
                                            onPressed: () async {
                                              await pos.paySupplier(
                                                po['supplier_id'] as String,
                                                po['total_minor'] as int,
                                                po['id'] as String,
                                              );
                                              ref
                                                  .read(
                                                    refreshProvider.notifier,
                                                  )
                                                  .state++;
                                              setState(() {});
                                            },
                                            child: const Text('Bayar Lunas'),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          if (posList.isEmpty)
                            EmptyState(
                              title: 'Belum ada PO',
                              hint: 'Buat PO dari produk yang sudah ada.',
                            ),
                        ],
                      ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: RanTheme.accent,
        onPressed: () async {
          if (_tab == 0) {
            await _supplierDialog();
          } else {
            final suppliers = await pos.suppliers();
            final products = await repo.menuItems();
            if (mounted) await _createPo(suppliers, products);
          }
        },
        child: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }

  Widget _tabBtn(String label, int index) => ElevatedButton(
    style: ElevatedButton.styleFrom(
      backgroundColor: _tab == index ? RanTheme.accent : Colors.white,
      foregroundColor: _tab == index ? Colors.white : RanTheme.ink,
    ),
    onPressed: () => setState(() => _tab = index),
    child: Text(label),
  );
}
