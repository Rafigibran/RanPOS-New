import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/money.dart';
import '../../data/exports.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'order_detail.dart';

/// Laporan Transaksi, following the reference layout: period chips,
/// four summary cards, then one card per transaction with cashier,
/// subtotal, tax and total, and a payment method chip.
class TxReportsPage extends ConsumerStatefulWidget {
  final String lang;
  const TxReportsPage({super.key, required this.lang});
  @override
  ConsumerState<TxReportsPage> createState() => _TxReportsPageState();
}

class _TxReportsPageState extends ConsumerState<TxReportsPage> {
  String _period = 'all';
  String _query = '';
  DateTime? _customFrom;
  DateTime? _customTo;

  (DateTime?, DateTime?, String) _range() {
    final now = DateTime.now();
    switch (_period) {
      case 'today':
        final from = DateTime(now.year, now.month, now.day);
        return (from, from.add(const Duration(days: 1)), 'Hari Ini');
      case 'week':
        return (now.subtract(const Duration(days: 7)), null, 'Minggu Ini');
      case 'month':
        return (DateTime(now.year, now.month, 1), null, 'Bulan Ini');
      case 'year':
        return (DateTime(now.year, 1, 1), null, 'Tahun Ini');
      case 'custom':
        return (_customFrom, _customTo, 'Periode khusus');
      default:
        return (null, null, 'Semua');
    }
  }

  Future<void> _pickCustom() async {
    final from = await showDatePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDate: _customFrom ?? DateTime.now(),
    );
    if (from == null || !mounted) return;
    final to = await showDatePicker(
      context: context,
      firstDate: from,
      lastDate: DateTime.now().add(const Duration(days: 1)),
      initialDate: _customTo ?? DateTime.now(),
    );
    if (to == null || !mounted) return;
    setState(() {
      _customFrom = DateTime(from.year, from.month, from.day);
      _customTo = DateTime(
        to.year,
        to.month,
        to.day,
      ).add(const Duration(days: 1));
      _period = 'custom';
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(refreshProvider);
    final repo = ref.watch(repoProvider);
    final biz = ref.watch(businessProvider).value;
    final code = biz?['currency_code'] as String? ?? 'IDR';
    final symbol = biz?['currency_symbol'] as String? ?? 'Rp';
    final (from, to, label) = _range();
    return Scaffold(
      appBar: AppBar(
        title: const Column(
          children: [
            Text('Laporan Transaksi'),
            Text(
              'Lihat semua riwayat transaksi',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w400),
            ),
          ],
        ),
      ),
      body: FutureBuilder(
        future: Future.wait([
          repo.transactionRows(from: from, to: to),
          repo.orders(),
        ]),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final rows = snap.data![0];
          final orders = snap.data![1];
          final inRange = orders.where((o) {
            if (from != null &&
                DateTime.parse(o['created_at'] as String).isBefore(from)) {
              return false;
            }
            if (to != null &&
                DateTime.parse(o['created_at'] as String).isAfter(to)) {
              return false;
            }
            if (_query.isEmpty) return true;
            return (o['display_number'] as String).toLowerCase().contains(
              _query.toLowerCase(),
            );
          }).toList();
          final totalSales = inRange.fold<int>(
            0,
            (a, o) => a + (o['total_minor'] as int),
          );
          final totalDiscount = inRange.fold<int>(
            0,
            (a, o) => a + ((o['discount_minor'] as int?) ?? 0),
          );
          final paidOrders = inRange
              .where((o) => o['payment_status'] == 'paid')
              .length;
          final grouped = <String, List<Map<String, dynamic>>>{};
          for (final r in rows) {
            final key = r['display_number'] as String;
            grouped.putIfAbsent(key, () => []).add(r);
          }
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  children: [
                    for (final p in const [
                      ('all', 'Semua'),
                      ('today', 'Hari Ini'),
                      ('week', 'Minggu Ini'),
                      ('month', 'Bulan Ini'),
                      ('year', 'Tahun Ini'),
                      ('custom', 'Periode khusus'),
                    ])
                      ChoiceChip(
                        label: Text(p.$2),
                        selected: _period == p.$1,
                        selectedColor: RanTheme.accent,
                        labelStyle: TextStyle(
                          color: _period == p.$1
                              ? Colors.white
                              : RanTheme.inkOf(context),
                        ),
                        onSelected: (_) {
                          if (p.$1 == 'custom') {
                            _pickCustom();
                          } else {
                            setState(() => _period = p.$1);
                          }
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  decoration: const InputDecoration(
                    hintText: 'Cari nomor transaksi',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
                const SizedBox(height: 12),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 1.5,
                  children: [
                    _summary(
                      'Total Transaksi',
                      '$paidOrders / ${inRange.length}',
                      Icons.receipt_long,
                    ),
                    _summary(
                      'Total Penjualan',
                      formatMoney(totalSales, code, symbol),
                      Icons.payments,
                    ),
                    _summary(
                      'Total Diskon',
                      formatMoney(totalDiscount, code, symbol),
                      Icons.discount,
                    ),
                    _summary('Periode', label, Icons.calendar_today),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final path = await ExportService().transactionsExcel(
                            rows,
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Excel: $path')),
                            );
                          }
                        },
                        icon: const Icon(Icons.download),
                        label: const Text('Ekspor Excel'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final path = await ExportService().financePdf(
                            businessName: biz?['name'] as String? ?? 'RanPOS',
                            periodLabel: label,
                            summary: await ref
                                .read(posProvider)
                                .financeSummary(from: from, to: to),
                            currencyCode: code,
                            currencySymbol: symbol,
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('PDF: $path')),
                            );
                          }
                        },
                        icon: const Icon(Icons.picture_as_pdf),
                        label: const Text('Ekspor PDF'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (inRange.isEmpty)
                  EmptyState(
                    title: 'Belum ada transaksi',
                    hint: 'Transaksi muncul setelah penjualan pertama.',
                  )
                else
                  for (final o in inRange)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: RanCard(
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => OrderDetailPage(
                              lang: widget.lang,
                              orderId: o['id'] as String,
                            ),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '#${o['display_number']}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                StatusChip(
                                  label:
                                      ((grouped[o['display_number']]
                                                      ?.first['method']
                                                  as String?) ??
                                              'cash')
                                          .toUpperCase(),
                                  color: RanTheme.blue,
                                  icon: Icons.payment,
                                ),
                              ],
                            ),
                            Text(
                              '${o['created_at']}',
                              style: TextStyle(
                                color: RanTheme.mutedOf(context),
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Kasir: ${o['cashier_name'] ?? 'Admin'}',
                              style: const TextStyle(fontSize: 13),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Subtotal',
                                  style: TextStyle(
                                    color: RanTheme.mutedOf(context),
                                  ),
                                ),
                                Text(
                                  formatMoney(
                                    o['subtotal_minor'] as int,
                                    code,
                                    symbol,
                                  ),
                                ),
                              ],
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Pajak',
                                  style: TextStyle(
                                    color: RanTheme.mutedOf(context),
                                  ),
                                ),
                                Text(
                                  formatMoney(
                                    o['tax_minor'] as int,
                                    code,
                                    symbol,
                                  ),
                                ),
                              ],
                            ),
                            const Divider(),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Total',
                                  style: TextStyle(fontWeight: FontWeight.w800),
                                ),
                                Text(
                                  formatMoney(
                                    o['total_minor'] as int,
                                    code,
                                    symbol,
                                  ),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _summary(String label, String value, IconData icon) => RanCard(
    padding: const EdgeInsets.all(12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: RanTheme.accent),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(color: RanTheme.mutedOf(context), fontSize: 12),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
        ),
      ],
    ),
  );
}
