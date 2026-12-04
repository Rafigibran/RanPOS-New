import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n.dart';
import '../../core/plans.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'activity_log.dart';
import 'advanced_settings.dart';
import 'kitchen.dart';
import 'pos.dart';
import 'printer_settings.dart';
import 'create_order.dart';
import 'customers.dart';
import 'finance_report.dart';
import 'menu.dart';
import 'products.dart';
import 'promos.dart';
import 'purchases.dart';
import 'reports.dart';
import 'settings.dart';
import 'shifts.dart';
import 'staff.dart';
import 'stock.dart';
import 'stock_tools.dart';
import 'subscription.dart';
import 'tx_reports.dart';
import 'returns.dart';

class MorePage extends ConsumerWidget {
  final String lang;
  const MorePage({super.key, required this.lang});
  String tr(String k) => L.t(lang, k);

  Future<void> _openGated(
    BuildContext context,
    WidgetRef ref,
    String feature,
    PlanId required,
    Widget page,
  ) async {
    final plan = await ref.read(posProvider).currentPlan();
    if (!planLimits[plan]!.atLeast(required)) {
      if (!context.mounted) return;
      await showPlanGateSheet(
        context,
        feature: feature,
        requiredPlan: required,
        onViewPlans: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const SubscriptionPage())),
      );
      return;
    }
    if (!context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tiles = [
      (Icons.point_of_sale, 'Kasir (POS)', () => PosPage(lang: lang)),
      (Icons.restaurant_menu, tr('menu'), () => MenuPage(lang: lang)),
      (Icons.soup_kitchen, 'Dapur', () => const KitchenPage()),
      (Icons.inventory_2, 'Kelola Produk', () => ProductsPage(lang: lang)),
      (Icons.people, tr('customers'), () => CustomersPage(lang: lang)),
      (Icons.inventory_2_outlined, tr('stock'), () => StockPage(lang: lang)),
      (Icons.fact_check, 'Opname dan Transfer', () => const StockToolsPage()),
      (Icons.bar_chart, tr('reports'), () => ReportsPage(lang: lang)),
      (
        Icons.receipt_long,
        'Laporan Transaksi',
        () => TxReportsPage(lang: lang),
      ),
      (
        Icons.account_balance,
        'Laporan Keuangan',
        () => FinanceReportPage(lang: lang),
      ),
      (
        Icons.shopping_bag,
        'Supplier dan Pembelian',
        () => const PurchasesPage(),
      ),
      (Icons.schedule, 'Shift dan Kas', () => const ShiftsPage()),
      (Icons.keyboard_return, 'Retur', () => const ReturnsPage()),
      (Icons.discount, 'Diskon dan Promo', () => const PromosPage()),
      (Icons.badge, 'Karyawan dan Hak Akses', () => const StaffPage()),
      (Icons.history, 'Riwayat Aktivitas', () => const ActivityLogPage()),
      (Icons.print, 'Printer Bluetooth', () => const PrinterSettingsPage()),
      (
        Icons.card_membership,
        'Paket dan Langganan',
        () => const SubscriptionPage(),
      ),
      (
        Icons.table_restaurant,
        'Order Meja (Dine-in)',
        () => CreateOrderPage(lang: lang),
      ),
      (Icons.tune, 'Pengaturan Lanjutan', () => const AdvancedSettingsPage()),
      (Icons.settings, tr('settings'), () => SettingsPage(lang: lang)),
    ];
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: tiles.length + 1,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        if (i == tiles.length) {
          return RanCard(
            onTap: () => _openGated(
              context,
              ref,
              'Dashboard gabungan semua outlet dan analitik lanjutan',
              PlanId.business,
              ReportsPage(lang: lang),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: RanTheme.tileTintOf(context),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.analytics, color: RanTheme.accent),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Dashboard gabungan (BUSINESS)',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        'Semua outlet dan analitik lanjutan',
                        style: TextStyle(
                          color: RanTheme.mutedOf(context),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: RanTheme.mutedOf(context)),
              ],
            ),
          );
        }
        final t = tiles[i];
        return RanCard(
          onTap: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => t.$3())),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: RanTheme.tileTintOf(context),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(t.$1, color: RanTheme.accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  t.$2,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              Icon(Icons.chevron_right, color: RanTheme.mutedOf(context)),
            ],
          ),
        );
      },
    );
  }
}
