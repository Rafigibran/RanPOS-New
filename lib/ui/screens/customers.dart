import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n.dart';
import '../../core/money.dart';
import '../../core/plain_text.dart';
import '../../data/store.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets.dart';

class CustomersPage extends ConsumerStatefulWidget {
  final String lang;
  const CustomersPage({super.key, required this.lang});
  @override
  ConsumerState<CustomersPage> createState() => _CustomersPageState();
}

class _CustomersPageState extends ConsumerState<CustomersPage> {
  String _query = '';
  String _currencyCode = 'IDR';
  String _currencySymbol = 'Rp';
  String _money(int value) =>
      formatMoney(value, _currencyCode, _currencySymbol);
  String tr(String k) => L.t(widget.lang, k);

  Future<void> _edit([Map<String, dynamic>? existing]) async {
    final name = TextEditingController(
      text: existing?['name'] as String? ?? '',
    );
    final email = TextEditingController(
      text: existing?['email'] as String? ?? '',
    );
    final address = TextEditingController(
      text: existing?['address'] as String? ?? '',
    );
    final phone = TextEditingController(
      text: existing?['phone'] as String? ?? '',
    );
    final group = TextEditingController(
      text: existing?['group_name'] as String? ?? '',
    );
    final credit = TextEditingController(
      text: existing == null ? '0' : '${existing['credit_limit_minor'] ?? 0}',
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? tr('add') : tr('edit')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: InputDecoration(labelText: tr('customerName')),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: phone,
              decoration: const InputDecoration(labelText: 'Phone'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: email,
              decoration: const InputDecoration(labelText: 'Email'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: group,
              decoration: const InputDecoration(labelText: 'Grup pelanggan'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: credit,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Batas kredit (Rp)'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: address,
              decoration: const InputDecoration(labelText: 'Address'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('save')),
          ),
        ],
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    await ref.read(repoProvider).upsertCustomer({
      'id': existing?['id'] ?? newId(),
      'name': name.text.trim(),
      'phone': phone.text.trim(),
      'email': email.text.trim(),
      'address': address.text.trim(),
      'notes': existing?['notes'] ?? '',
      'group_name': group.text.trim(),
      'points': existing?['points'] ?? 0,
      'credit_limit_minor':
          int.tryParse(credit.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0,
      'debt_minor': existing?['debt_minor'] ?? 0,
      'created_at': existing?['created_at'] ?? nowIso(),
    });
    ref.read(refreshProvider.notifier).state++;
    setState(() {});
  }

  Future<void> _detail(Map<String, dynamic> c) async {
    final pos = ref.read(posProvider);
    final repo = ref.read(repoProvider);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        builder: (_, scroll) => FutureBuilder(
          future: Future.wait([
            repo.ordersForCustomer(c['id'] as String),
            pos.customerPayments(c['id'] as String),
            pos.vouchers(),
          ]),
          builder: (context, snap) {
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final orders = snap.data![0];
            final payments = snap.data![1];
            final vouchers = (snap.data![2])
                .where((v) => v['customer_id'] == c['id'])
                .toList();
            final debt = c['debt_minor'] as int? ?? 0;
            final points = c['points'] as int? ?? 0;
            final totalSpent = orders.fold<int>(
              0,
              (a, o) => a + (o['total_minor'] as int),
            );
            return ListView(
              controller: scroll,
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  c['name'] as String,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 19,
                  ),
                ),
                Text(
                  'Total belanja: ${_money(totalSpent)} • ${orders.length} transaksi',
                  style: TextStyle(color: RanTheme.mutedOf(context)),
                ),
                const SizedBox(height: 12),
                RanCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Utang: ${_money(debt)}'),
                      Text(
                        'Batas kredit: ${_money(c['credit_limit_minor'] as int? ?? 0)}',
                      ),
                      Text('Poin: $points (100 poin = voucher Rp10.000)'),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        onPressed: debt <= 0
                            ? null
                            : () async {
                                Navigator.pop(ctx);
                                await _payDebt(c);
                              },
                        child: const Text('Bayar utang'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: points < 100
                            ? null
                            : () async {
                                Navigator.pop(ctx);
                                await _exchangePoints(c);
                              },
                        child: const Text('Tukar poin'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _edit(c);
                        },
                        child: const Text('Edit'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text(
                  'Voucher pelanggan ini',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                if (vouchers.isEmpty)
                  Text(
                    'Belum ada voucher.',
                    style: TextStyle(color: RanTheme.mutedOf(context)),
                  )
                else
                  for (final v in vouchers)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('${v['code']}'),
                      subtitle: Text(
                        'Nilai ${_money(v['value'] as int)} • Terpakai ${v['used_count']}/${v['usage_limit'] ?? '-'}',
                      ),
                    ),
                const SizedBox(height: 12),
                const Text(
                  'Riwayat transaksi',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                if (orders.isEmpty)
                  Text(
                    'Belum ada transaksi.',
                    style: TextStyle(color: RanTheme.mutedOf(context)),
                  )
                else
                  for (final o in orders)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(o['display_number'] as String),
                      subtitle: Text(
                        '${formatDateText(DateTime.tryParse(o['created_at'] as String) ?? DateTime.now(), 'dd/mm/yyyy')} • ${o['payment_status']}',
                      ),
                      trailing: Text(
                        _money(o['total_minor'] as int),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                const SizedBox(height: 12),
                const Text(
                  'Pembayaran utang',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                if (payments.isEmpty)
                  Text(
                    'Belum ada pembayaran utang.',
                    style: TextStyle(color: RanTheme.mutedOf(context)),
                  )
                else
                  for (final p in payments)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(_money(p['amount_minor'] as int)),
                      subtitle: Text('${p['method']} • ${p['note'] ?? ''}'),
                    ),
              ],
            );
          },
        ),
      ),
    );
    ref.read(refreshProvider.notifier).state++;
    setState(() {});
  }

  Future<void> _payDebt(Map<String, dynamic> c) async {
    final amount = TextEditingController();
    var method = 'cash';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Bayar utang pelanggan'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Sisa utang: ${_money(c['debt_minor'] as int? ?? 0)}'),
              const SizedBox(height: 8),
              TextField(
                controller: amount,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Jumlah (Rp)'),
              ),
              DropdownButtonFormField<String>(
                initialValue: method,
                decoration: const InputDecoration(labelText: 'Metode'),
                items: const [
                  DropdownMenuItem(value: 'cash', child: Text('Tunai')),
                  DropdownMenuItem(value: 'qris', child: Text('QRIS')),
                  DropdownMenuItem(
                    value: 'transfer',
                    child: Text('Transfer Bank'),
                  ),
                  DropdownMenuItem(value: 'card', child: Text('Kartu')),
                ],
                onChanged: (v) => setDlg(() => method = v ?? 'cash'),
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
    if (ok != true) return;
    try {
      await ref
          .read(posProvider)
          .payCustomerDebt(
            customerId: c['id'] as String,
            amount:
                int.tryParse(amount.text.replaceAll(RegExp(r'[^0-9]'), '')) ??
                0,
            method: method,
          );
      if (mounted) showPlainMessage(context, 'Pembayaran utang tersimpan.');
    } catch (e) {
      if (mounted) showPlainMessage(context, e);
    }
    ref.read(refreshProvider.notifier).state++;
    setState(() {});
  }

  Future<void> _exchangePoints(Map<String, dynamic> c) async {
    final ok = await confirmAction(
      context,
      title: 'Tukar 100 poin?',
      message:
          '100 poin ditukar menjadi voucher Rp10.000 untuk pelanggan ini. Voucher bisa dipakai di kasir.',
      confirmLabel: 'Tukar',
    );
    if (!ok) return;
    try {
      final code = await ref
          .read(posProvider)
          .exchangePointsForVoucher(c['id'] as String);
      if (mounted) {
        showPlainMessage(context, 'Voucher dibuat: $code.');
      }
    } catch (e) {
      if (mounted) showPlainMessage(context, e);
    }
    ref.read(refreshProvider.notifier).state++;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(refreshProvider);
    final repo = ref.watch(repoProvider);
    final biz = ref.watch(businessProvider).value;
    _currencyCode = biz?['currency_code'] as String? ?? 'IDR';
    _currencySymbol = biz?['currency_symbol'] as String? ?? 'Rp';
    return Scaffold(
      appBar: AppBar(title: Text(tr('selectCustomer'))),
      floatingActionButton: FloatingActionButton(
        backgroundColor: RanTheme.accent,
        onPressed: () => _edit(),
        child: const Icon(Icons.add, color: Colors.white),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              decoration: InputDecoration(
                hintText: tr('searchOrder'),
                prefixIcon: const Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Expanded(
            child: FutureBuilder(
              future: repo.customers(),
              builder: (context, snap) {
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final list = snap.data!
                    .where(
                      (c) =>
                          _query.isEmpty ||
                          (c['name'] as String).toLowerCase().contains(
                            _query.toLowerCase(),
                          ),
                    )
                    .toList();
                if (list.isEmpty) {
                  return EmptyState(title: tr('empty'), hint: '');
                }
                return ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: list.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    final c = list[i];
                    return RanCard(
                      onTap: () => _detail(c),
                      child: Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: const Color(0xFFFFE8E0),
                            child: Text(
                              initials(c['name'] as String),
                              style: const TextStyle(
                                color: RanTheme.accent,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  c['name'] as String,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if ((c['email'] as String).isNotEmpty)
                                  Text(
                                    c['email'] as String,
                                    style: TextStyle(
                                      color: RanTheme.mutedOf(context),
                                      fontSize: 12,
                                    ),
                                  ),
                                Text(
                                  'Poin: ${c['points'] ?? 0} · Utang: ${c['debt_minor'] ?? 0}${(c['group_name'] as String?)?.isNotEmpty == true ? ' · ${c['group_name']}' : ''}',
                                  style: TextStyle(
                                    color: RanTheme.mutedOf(context),
                                    fontSize: 12,
                                  ),
                                ),
                                if ((c['address'] as String).isNotEmpty)
                                  Text(
                                    c['address'] as String,
                                    style: TextStyle(
                                      color: RanTheme.mutedOf(context),
                                      fontSize: 12,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right,
                            color: RanTheme.mutedOf(context),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
