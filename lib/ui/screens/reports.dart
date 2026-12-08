import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n.dart';
import '../../core/money.dart';
import '../../core/plain_text.dart';
import '../../data/exports.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets.dart';

class ReportsPage extends ConsumerStatefulWidget {
  final String lang;
  const ReportsPage({super.key, required this.lang});
  @override
  ConsumerState<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends ConsumerState<ReportsPage> {
  String _period = 'today';
  DateTime? _customFrom;
  DateTime? _customTo;
  String tr(String k) => L.t(widget.lang, k);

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
    final repo = ref.watch(repoProvider);
    final pos = ref.watch(posProvider);
    final biz = ref.watch(businessProvider).value;
    final code = biz?['currency_code'] as String? ?? 'USD';
    final symbol = biz?['currency_symbol'] as String? ?? '\$';
    final now = DateTime.now();
    DateTime? from;
    DateTime? to;
    if (_period == 'today') {
      from = DateTime(now.year, now.month, now.day);
      to = from.add(const Duration(days: 1));
    }
    if (_period == 'week') {
      from = now.subtract(const Duration(days: 7));
    }
    if (_period == 'month') {
      from = DateTime(now.year, now.month, 1);
    }
    if (_period == 'year') {
      from = DateTime(now.year, 1, 1);
    }
    if (_period == 'custom') {
      from = _customFrom;
      to = _customTo;
    }
    return Scaffold(
      appBar: AppBar(title: Text(tr('reports'))),
      body: FutureBuilder(
        future: Future.wait([
          repo.report(from: from, to: to),
          pos.salesByCashier(from: from, to: to),
          pos.salesByOutlet(from: from, to: to),
          pos.debtSummary(),
          pos.slowSellers(),
          pos.purchaseSummaryBySupplier(),
          repo.topProducts(from: from, to: to),
          repo.salesByHour(from: from, to: to),
        ]),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final r = snap.data![0] as Map<String, dynamic>;
          final byCashier = snap.data![1] as List<Map<String, dynamic>>;
          final byOutlet = snap.data![2] as List<Map<String, dynamic>>;
          final debt = snap.data![3] as Map<String, dynamic>;
          final slow = snap.data![4] as List<Map<String, dynamic>>;
          final bySupplier = snap.data![5] as List<Map<String, dynamic>>;
          final topProducts = snap.data![6] as List<Map<String, dynamic>>;
          final byHour = snap.data![7] as List<Map<String, dynamic>>;
          final maxHourRevenue = byHour.fold<int>(
            0,
            (m, row) => (row['revenue'] as int) > m ? row['revenue'] as int : m,
          );
          final revenue = r['revenue'] as int;
          final count = r['orders'] as int;
          final avg = count == 0 ? 0 : revenue ~/ count;
          final byMethod = r['byMethod'] as List<Map<String, dynamic>>;
          final top = r['top'] as List<Map<String, dynamic>>;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  children: [
                    for (final (value, label) in [
                      ('today', 'Hari ini'),
                      ('week', '7 hari'),
                      ('month', 'Bulan ini'),
                      ('year', 'Tahun ini'),
                      ('all', 'Semua'),
                      ('custom', 'Periode khusus'),
                    ])
                      ChoiceChip(
                        label: Text(label),
                        selected: _period == value,
                        selectedColor: RanTheme.accent,
                        labelStyle: TextStyle(
                          color: _period == value
                              ? Colors.white
                              : RanTheme.inkOf(context),
                        ),
                        onSelected: (_) {
                          if (value == 'custom') {
                            _pickCustom();
                          } else {
                            setState(() => _period = value);
                          }
                        },
                      ),
                  ],
                ),
                if (_period == 'custom' && _customFrom != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      '${formatDateText(_customFrom!, 'dd/mm/yyyy')} s/d ${formatDateText(_customTo!.subtract(const Duration(days: 1)), 'dd/mm/yyyy')}',
                      style: TextStyle(color: RanTheme.mutedOf(context)),
                    ),
                  ),
                const SizedBox(height: 16),
                RanCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('totalEarnings'),
                        style: TextStyle(color: RanTheme.mutedOf(context)),
                      ),
                      MoneyText(
                        revenue,
                        code: code,
                        symbol: symbol,
                        style: const TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text('${tr('orders')}: $count'),
                      Text('Rata-rata: ${formatMoney(avg, code, symbol)}'),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  tr('popularDishes'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 17,
                  ),
                ),
                const SizedBox(height: 8),
                if (top.isEmpty)
                  Text(
                    'Belum ada penjualan pada periode ini.',
                    style: TextStyle(color: RanTheme.mutedOf(context)),
                  ),
                for (final t in top)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: RanCard(
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              t['name'] as String,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Text('x${t['qty']}'),
                          const SizedBox(width: 12),
                          MoneyText(
                            t['value'] as int,
                            code: code,
                            symbol: symbol,
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                const Text(
                  'Per metode bayar',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                ),
                const SizedBox(height: 8),
                for (final m in byMethod)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: RanCard(
                      child: Row(
                        children: [
                          Expanded(child: Text(m['method'] as String)),
                          MoneyText(
                            m['total'] as int,
                            code: code,
                            symbol: symbol,
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                const Text(
                  'Per kasir',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                ),
                const SizedBox(height: 8),
                if (byCashier.isEmpty)
                  Text(
                    'Belum ada penjualan pada periode ini.',
                    style: TextStyle(color: RanTheme.mutedOf(context)),
                  ),
                for (final row in byCashier)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: RanCard(
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${row['cashier_name'] ?? 'Tanpa nama'} (${row['orders']} transaksi)',
                            ),
                          ),
                          MoneyText(
                            (row['total'] as int?) ?? 0,
                            code: code,
                            symbol: symbol,
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                const Text(
                  'Per outlet',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                ),
                const SizedBox(height: 8),
                if (byOutlet.isEmpty)
                  Text(
                    'Belum ada penjualan pada periode ini.',
                    style: TextStyle(color: RanTheme.mutedOf(context)),
                  ),
                for (final row in byOutlet)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: RanCard(
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${row['outlet_name'] ?? 'Outlet utama'} (${row['orders']} transaksi)',
                            ),
                          ),
                          MoneyText(
                            (row['total'] as int?) ?? 0,
                            code: code,
                            symbol: symbol,
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                const Text(
                  'Utang dan pengeluaran',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                ),
                const SizedBox(height: 8),
                RanCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Utang pelanggan: ${formatMoney(debt['customerDebt'] as int? ?? 0, code, symbol)} (${debt['customersWithDebt'] ?? 0} pelanggan)',
                      ),
                      Text(
                        'Utang supplier: ${formatMoney(debt['supplierDebt'] as int? ?? 0, code, symbol)} (${debt['suppliersWithDebt'] ?? 0} supplier)',
                      ),
                      Text(
                        'Pengeluaran kas: ${formatMoney(debt['expenses'] as int? ?? 0, code, symbol)}',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Pembelian per supplier',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                ),
                const SizedBox(height: 8),
                if (bySupplier.isEmpty)
                  Text(
                    'Belum ada pembelian.',
                    style: TextStyle(color: RanTheme.mutedOf(context)),
                  ),
                for (final row in bySupplier)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: RanCard(
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${row['supplier']} (${row['orders']} PO)',
                            ),
                          ),
                          MoneyText(
                            (row['total'] as int?) ?? 0,
                            code: code,
                            symbol: symbol,
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                const Text(
                  'Produk paling lambat laku',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                ),
                const SizedBox(height: 8),
                for (final row in slow)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: RanCard(
                      child: Row(
                        children: [
                          Expanded(child: Text(row['name'] as String)),
                          Text('Terjual ${row['qty']}'),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                const Text(
                  'Produk terlaris',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                ),
                const SizedBox(height: 8),
                if (topProducts.isEmpty)
                  Text(
                    'Belum ada penjualan pada periode ini.',
                    style: TextStyle(color: RanTheme.mutedOf(context)),
                  ),
                for (var i = 0; i < topProducts.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: RanCard(
                      child: Row(
                        children: [
                          SizedBox(
                            width: 28,
                            child: Text(
                              '${i + 1}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              topProducts[i]['name'] as String,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Text('x${topProducts[i]['qty']}'),
                          const SizedBox(width: 12),
                          MoneyText(
                            topProducts[i]['value'] as int,
                            code: code,
                            symbol: symbol,
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                const Text(
                  'Jam ramai',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                ),
                const SizedBox(height: 4),
                Text(
                  'Berdasarkan jam pesanan dibuat, dari pesanan yang tidak dibatalkan.',
                  style: TextStyle(
                    color: RanTheme.mutedOf(context),
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 8),
                if (byHour.every((row) => (row['orders'] as int) == 0))
                  Text(
                    'Belum ada pesanan pada periode ini.',
                    style: TextStyle(color: RanTheme.mutedOf(context)),
                  ),
                for (final row in byHour)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 44,
                          child: Text(
                            '${(row['hour'] as int).toString().padLeft(2, '0')}:00',
                          ),
                        ),
                        Expanded(
                          child: Container(
                            height: 10,
                            decoration: BoxDecoration(
                              color: RanTheme.tileTintOf(context),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: maxHourRevenue == 0
                                  ? 0
                                  : (row['revenue'] as int) / maxHourRevenue,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: RanTheme.accent,
                                  borderRadius: BorderRadius.circular(5),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text('${row['orders']} trx'),
                        const SizedBox(width: 8),
                        MoneyText(
                          row['revenue'] as int,
                          code: code,
                          symbol: symbol,
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      final rows = await ref
                          .read(repoProvider)
                          .transactionRows(from: from, to: to);
                      final path = await ExportService().transactionsCsv(rows);
                      if (context.mounted) {
                        showPlainMessage(context, 'File CSV tersimpan: $path');
                      }
                    },
                    icon: const Icon(Icons.download),
                    label: Text(tr('exportCsv')),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Pendapatan dihitung dari pembayaran yang sudah diterima. Pesanan yang dibatalkan tidak dihitung.',
                  style: TextStyle(
                    color: RanTheme.mutedOf(context),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
