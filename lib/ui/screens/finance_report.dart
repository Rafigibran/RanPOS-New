import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/money.dart';
import '../../data/exports.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets.dart';

/// Laporan Keuangan (P&L), following the reference layout: period
/// chips, revenue and COGS lines, gross profit, discount and tax,
/// net profit, then a metrics grid and a comparison with the
/// previous period of the same length.
class FinanceReportPage extends ConsumerStatefulWidget {
  final String lang;
  const FinanceReportPage({super.key, required this.lang});
  @override
  ConsumerState<FinanceReportPage> createState() => _FinanceReportPageState();
}

class _FinanceReportPageState extends ConsumerState<FinanceReportPage> {
  String _period = 'month';
  DateTime? _customFrom;
  DateTime? _customTo;

  (DateTime?, DateTime?, String) _range() {
    final now = DateTime.now();
    switch (_period) {
      case 'today':
        final from = DateTime(now.year, now.month, now.day);
        return (from, from.add(const Duration(days: 1)), 'Hari Ini');
      case 'week':
        return (now.subtract(const Duration(days: 7)), now, 'Minggu Ini');
      case 'year':
        return (DateTime(now.year, 1, 1), now, 'Tahun Ini');
      case 'all':
        return (null, null, 'Semua');
      case 'custom':
        return (_customFrom, _customTo, 'Periode khusus');
      default:
        return (DateTime(now.year, now.month, 1), now, 'Bulan Ini');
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
    final pos = ref.watch(posProvider);
    final repo = ref.watch(repoProvider);
    final biz = ref.watch(businessProvider).value;
    final code = biz?['currency_code'] as String? ?? 'IDR';
    final symbol = biz?['currency_symbol'] as String? ?? 'Rp';
    final (from, to, label) = _range();
    DateTime? prevFrom;
    DateTime? prevTo;
    if (from != null && to != null) {
      final len = to.difference(from);
      prevTo = from;
      prevFrom = from.subtract(len);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Laporan Keuangan')),
      body: FutureBuilder(
        future: Future.wait([
          pos.financeSummary(from: from, to: to),
          pos.financeSummary(from: prevFrom, to: prevTo),
          repo.report(from: from, to: to),
        ]),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final s = snap.data![0];
          final prev = snap.data![1];
          final report = snap.data![2];
          final revenue = s['revenue'] as int;
          final prevRevenue = prev['revenue'] as int;
          final diff = revenue - prevRevenue;
          final orders = s['orders'] as int;
          final avg = orders == 0 ? 0 : revenue ~/ orders;
          final grossPct = revenue == 0
              ? 0.0
              : (s['gross'] as int) / revenue * 100;
          final netPct = revenue == 0 ? 0.0 : (s['net'] as int) / revenue * 100;
          final byMethod = report['byMethod'] as List<Map<String, dynamic>>;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  children: [
                    for (final p in const [
                      ('today', 'Hari Ini'),
                      ('week', 'Minggu Ini'),
                      ('month', 'Bulan Ini'),
                      ('year', 'Tahun Ini'),
                      ('all', 'Semua'),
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
                const SizedBox(height: 16),
                RanCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Laporan Keuangan (P&L)',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      _row(
                        'Pendapatan Penjualan',
                        formatMoney(revenue, code, symbol),
                        false,
                      ),
                      _row(
                        'Harga Pokok Penjualan',
                        '-${formatMoney(s['cogs'] as int, code, symbol)}',
                        true,
                      ),
                      const Divider(),
                      _row(
                        'Laba Kotor',
                        formatMoney(s['gross'] as int, code, symbol),
                        false,
                        suffix: '${grossPct.toStringAsFixed(1)}%',
                      ),
                      _row(
                        'Diskon dan Pajak',
                        '-${formatMoney((s['discounts'] as int) + (s['tax'] as int), code, symbol)}',
                        true,
                      ),
                      const Divider(),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'LABA BERSIH',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                          Text(
                            formatMoney(s['net'] as int, code, symbol),
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 18,
                              color: RanTheme.successOf(context),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        '${netPct.toStringAsFixed(1)}% dari pendapatan',
                        style: TextStyle(
                          color: RanTheme.mutedOf(context),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Metrik Penting',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
                ),
                const SizedBox(height: 8),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 1.5,
                  children: [
                    _metric('Transaksi', '$orders'),
                    _metric('Item Terjual', '${s['items']}'),
                    _metric(
                      'Rata-rata Transaksi',
                      formatMoney(avg, code, symbol),
                    ),
                    _metric(
                      'Total Diskon',
                      formatMoney(s['discounts'] as int, code, symbol),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                RanCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Perbandingan Periode Sebelumnya',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Periode ini: ${formatMoney(revenue, code, symbol)}',
                      ),
                      Text(
                        'Periode sebelumnya: ${formatMoney(prevRevenue, code, symbol)}',
                      ),
                      Text(
                        'Selisih: ${diff >= 0 ? '+' : ''}${formatMoney(diff, code, symbol)}',
                        style: TextStyle(
                          color: diff >= 0
                              ? RanTheme.successOf(context)
                              : RanTheme.dangerOf(context),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Metode Pembayaran',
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
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      final path = await ExportService().financePdf(
                        businessName: biz?['name'] as String? ?? 'RanPOS',
                        periodLabel: label,
                        summary: s,
                        currencyCode: code,
                        currencySymbol: symbol,
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(
                          context,
                        ).showSnackBar(SnackBar(content: Text('PDF: $path')));
                      }
                    },
                    icon: const Icon(Icons.picture_as_pdf),
                    label: const Text('Ekspor PDF'),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Laba dihitung dari harga modal produk. Isi harga modal di Kelola Produk agar laba akurat.',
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

  Widget _row(String label, String value, bool negative, {String? suffix}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label),
            Text(
              suffix == null ? value : '$value  $suffix',
              style: TextStyle(
                color: negative
                    ? RanTheme.dangerOf(context)
                    : RanTheme.inkOf(context),
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      );

  Widget _metric(String label, String value) => RanCard(
    padding: const EdgeInsets.all(12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(color: RanTheme.mutedOf(context), fontSize: 12),
        ),
        const SizedBox(height: 4),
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
