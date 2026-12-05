import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n.dart';
import '../../core/money.dart';
import '../../core/plain_text.dart';
import '../../core/permissions.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'notifications.dart';
import 'order_detail.dart';
import 'finance_report.dart';
import 'tx_reports.dart';

class HomePage extends ConsumerStatefulWidget {
  final String lang;
  final void Function(int) goTab;
  final VoidCallback openCreate;
  const HomePage({
    super.key,
    required this.lang,
    required this.goTab,
    required this.openCreate,
  });
  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  String _period = 'today';
  String tr(String k) => L.t(widget.lang, k);

  String greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return tr('greetingMorning');
    if (h < 18) return tr('greetingAfternoon');
    return tr('greetingEvening');
  }

  /// The greeting names a real person only: the built-in fallback
  /// operator (staffId 'local-owner', shown as 'Pemilik') is a role,
  /// not a name, so with no staff row the greeting stands alone
  /// instead of calling the owner 'Pemilik'.
  String _greetingText() {
    final session = ref.read(currentSessionProvider);
    if (session == null || session.staffId == 'local-owner') {
      return greeting();
    }
    return '${greeting()}, ${session.name}';
  }

  /// Stat card with a fixed-height label area: long labels may wrap to two
  /// lines, but the number below always stays aligned across cards.
  Widget _statCard({
    required IconData icon,
    required Color color,
    required String label,
    required String value,
  }) {
    return Expanded(
      child: RanCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 34,
              child: Row(
                children: [
                  Icon(icon, size: 16, color: color),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      label,
                      style: const TextStyle(fontSize: 12),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              value,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(repoProvider);
    final bizAsync = ref.watch(businessProvider);
    final session = ref.watch(currentSessionProvider);
    final canViewFinance =
        session == null || Permissions.canViewFinance(session.role);
    return bizAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text(cleanUserMessage(e))),
      data: (biz) {
        final code = biz?['currency_code'] as String? ?? 'USD';
        final symbol = biz?['currency_symbol'] as String? ?? '\$';
        final name = biz?['name'] as String? ?? 'RanPOS';
        return FutureBuilder(
          future: Future.wait([
            repo.orders(),
            repo.menuItems(),
            repo.report(),
            repo.popularItems(),
          ]),
          builder: (context, snap) {
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final orders = snap.data![0] as List<Map<String, dynamic>>;
            final items = snap.data![1] as List<Map<String, dynamic>>;
            final report = snap.data![2] as Map<String, dynamic>;
            final popularRows = snap.data![3] as List<Map<String, dynamic>>;
            final now = DateTime.now();
            final periodStart = switch (_period) {
              'week' => now.subtract(const Duration(days: 7)),
              'month' => now.subtract(const Duration(days: 30)),
              'year' => DateTime(now.year, 1, 1),
              _ => DateTime(now.year, now.month, now.day),
            };
            final periodOrders = orders.where((o) {
              final created = DateTime.tryParse(o['created_at'] as String);
              return created != null &&
                  !created.isBefore(periodStart) &&
                  o['order_status'] != 'cancelled';
            }).toList();
            // Daily totals for the chart, oldest first, from real orders.
            final buckets = <String, int>{};
            for (final o in periodOrders) {
              final created = DateTime.tryParse(o['created_at'] as String)!;
              final key = _period == 'year'
                  ? '${created.year}-${created.month.toString().padLeft(2, '0')}'
                  : '${created.year}-${created.month.toString().padLeft(2, '0')}-${created.day.toString().padLeft(2, '0')}';
              buckets[key] = (buckets[key] ?? 0) + (o['total_minor'] as int);
            }
            final bucketKeys = buckets.keys.toList()..sort();
            final maxBucket = bucketKeys.isEmpty
                ? 0
                : bucketKeys
                      .map((k) => buckets[k]!)
                      .reduce((a, b) => a > b ? a : b);
            final revenue = canViewFinance
                ? periodOrders.fold<int>(
                    0,
                    (a, o) => a + (o['total_minor'] as int),
                  )
                : (report['revenue'] as int? ?? 0);
            final inProgress = orders
                .where((o) => o['order_status'] == 'in_progress')
                .length;
            final waiting = orders
                .where(
                  (o) =>
                      (o['payment_status'] == 'unpaid' ||
                          o['payment_status'] == 'partially_paid') &&
                      o['order_status'] != 'cancelled',
                )
                .length;
            final outStock = items
                .where(
                  (i) =>
                      i['stock_tracking'] == 1 &&
                      (i['stock_quantity'] as int) <= 0,
                )
                .toList();
            final lowStock = items
                .where(
                  (i) =>
                      i['stock_tracking'] == 1 &&
                      (i['stock_quantity'] as int) > 0 &&
                      (i['stock_quantity'] as int) <=
                          (i['low_stock_threshold'] as int),
                )
                .toList();
            // Best sellers computed from real sales (non-cancelled orders),
            // by quantity sold. Falls back to the order-time average price
            // when the menu item was deleted since.
            final itemById = {for (final i in items) i['id'] as String: i};
            final popular = popularRows.map((r) {
              final menu = itemById[r['menu_item_id'] as String? ?? ''];
              final qty = (r['qty'] as int?) ?? 0;
              return {
                'name': r['name'] as String,
                'price_minor':
                    menu?['price_minor'] as int? ??
                    (qty > 0 ? (r['value'] as int) ~/ qty : 0),
              };
            }).toList();
            final cardW = (MediaQuery.of(context).size.width * 0.38).clamp(
              132.0,
              160.0,
            );
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: RanTheme.accent,
                          borderRadius: BorderRadius.circular(23),
                        ),
                        child: const Icon(
                          Icons.store,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                            ),
                            Text(
                              _greetingText(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: RanTheme.mutedOf(context),
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                NotificationsPage(lang: widget.lang),
                          ),
                        ),
                        icon: const Icon(Icons.notifications_outlined),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final (value, label) in [
                        ('today', 'Hari ini'),
                        ('week', '7 hari'),
                        ('month', '30 hari'),
                        ('year', 'Tahun ini'),
                      ])
                        ChoiceChip(
                          label: Text(label),
                          selected: _period == value,
                          onSelected: (_) => setState(() => _period = value),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (!canViewFinance)
                    RanCard(
                      child: const Text(
                        'Total pendapatan hanya terlihat untuk Owner dan Manager.',
                      ),
                    )
                  else ...[
                    Text(
                      tr('totalEarnings'),
                      style: TextStyle(color: RanTheme.mutedOf(context)),
                    ),
                    const SizedBox(height: 4),
                    // Shrinks on narrow screens so long amounts never overflow.
                    FittedBox(
                      alignment: Alignment.centerLeft,
                      fit: BoxFit.scaleDown,
                      child: MoneyText(
                        revenue,
                        code: code,
                        symbol: symbol,
                        style: const TextStyle(
                          fontSize: 36,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${periodOrders.length} transaksi pada periode ini',
                      style: TextStyle(
                        color: RanTheme.mutedOf(context),
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (bucketKeys.isNotEmpty)
                      RanCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Pendapatan per hari',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              height: 90,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  for (final k in bucketKeys)
                                    Expanded(
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 2,
                                        ),
                                        child: Tooltip(
                                          message:
                                              '$k: ${formatMoney(buckets[k]!, code, symbol)}',
                                          child: Container(
                                            height: maxBucket == 0
                                                ? 4
                                                : 8 +
                                                      74 *
                                                          buckets[k]! /
                                                          maxBucket,
                                            decoration: BoxDecoration(
                                              color: RanTheme.accent,
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      _statCard(
                        icon: Icons.soup_kitchen,
                        color: RanTheme.warningOf(context),
                        label: tr('inProgress'),
                        value: '$inProgress',
                      ),
                      const SizedBox(width: 12),
                      _statCard(
                        icon: Icons.hourglass_bottom,
                        color: RanTheme.blue,
                        label: tr('waitingPayment'),
                        value: '$waiting',
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        tr('popularDishes'),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      TextButton(
                        onPressed: () => widget.goTab(3),
                        child: Text(tr('viewAll')),
                      ),
                    ],
                  ),
                  if (popular.isEmpty)
                    EmptyState(title: tr('popularDishes'), hint: tr('empty'))
                  else
                    SizedBox(
                      height: 152,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: popular.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 12),
                        itemBuilder: (context, i) {
                          final it = popular[i];
                          return SizedBox(
                            width: cardW,
                            child: RanCard(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  DishThumb(name: it['name'] as String),
                                  const Spacer(),
                                  Text(
                                    it['name'] as String,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  FittedBox(
                                    alignment: Alignment.centerLeft,
                                    fit: BoxFit.scaleDown,
                                    child: MoneyText(
                                      it['price_minor'] as int,
                                      code: code,
                                      symbol: symbol,
                                      style: const TextStyle(
                                        color: RanTheme.accent,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 24),
                  Text(
                    tr('outOfStock'),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (outStock.isEmpty && lowStock.isEmpty)
                    RanCard(
                      child: Text(
                        tr('empty'),
                        style: TextStyle(color: RanTheme.mutedOf(context)),
                      ),
                    )
                  else ...[
                    for (final it in [...outStock, ...lowStock])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: RanCard(
                          child: Row(
                            children: [
                              DishThumb(name: it['name'] as String, size: 48),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  it['name'] as String,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              StatusChip(
                                label: (it['stock_quantity'] as int) <= 0
                                    ? tr('outOfStock')
                                    : tr('lowStock'),
                                color: (it['stock_quantity'] as int) <= 0
                                    ? RanTheme.dangerOf(context)
                                    : RanTheme.amber,
                                icon: Icons.inventory_2_outlined,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                  const SizedBox(height: 24),
                  Text(
                    tr('recentTransactions'),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (orders.isEmpty)
                    EmptyState(title: tr('empty'), hint: tr('emptyOrdersHint'))
                  else
                    ...orders
                        .take(5)
                        .map(
                          (o) => Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: RanCard(
                              onTap: () => Navigator.of(context)
                                  .push(
                                    MaterialPageRoute(
                                      builder: (_) => OrderDetailPage(
                                        lang: widget.lang,
                                        orderId: o['id'] as String,
                                      ),
                                    ),
                                  )
                                  .then(
                                    (_) => ref
                                        .read(refreshProvider.notifier)
                                        .state++,
                                  ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          o['display_number'] as String,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 140,
                                        ),
                                        child: FittedBox(
                                          alignment: Alignment.centerRight,
                                          fit: BoxFit.scaleDown,
                                          child: MoneyText(
                                            o['total_minor'] as int,
                                            code: code,
                                            symbol: symbol,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    (o['order_type'] as String) == 'dine_in'
                                        ? tr('dineIn')
                                        : tr('takeaway'),
                                    style: TextStyle(
                                      color: RanTheme.mutedOf(context),
                                      fontSize: 12,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  OrderStatusChips(
                                    lang: widget.lang,
                                    order: o,
                                    alignment: WrapAlignment.start,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => TxReportsPage(lang: widget.lang),
                            ),
                          ),
                          child: const Text('Laporan Transaksi'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  FinanceReportPage(lang: widget.lang),
                            ),
                          ),
                          child: const Text('Laporan Keuangan'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: widget.openCreate,
                      child: Text(tr('createOrder')),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
