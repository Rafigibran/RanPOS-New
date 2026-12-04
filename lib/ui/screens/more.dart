import 'package:flutter/material.dart';
import '../../core/l10n.dart';
import '../theme.dart';
import '../widgets.dart';
import 'advanced_settings.dart';
import 'pos.dart';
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
import 'sync_screen.dart';
import 'tx_reports.dart';
import 'returns.dart';

class MorePage extends StatelessWidget {
  final String lang;
  const MorePage({super.key, required this.lang});
  String tr(String k) => L.t(lang, k);
  @override
  Widget build(BuildContext context) {
    final tiles = [
      (Icons.point_of_sale, 'Kasir (POS)', () => PosPage(lang: lang)),
      (Icons.restaurant_menu, tr('menu'), () => MenuPage(lang: lang)),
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
      (
        Icons.card_membership,
        'Paket dan Langganan',
        () => const SubscriptionPage(),
      ),
      (Icons.sync, 'Sinkronisasi', () => const SyncPage()),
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
      itemCount: tiles.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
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
                  color: const Color(0xFFEAF3FF),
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
              const Icon(Icons.chevron_right, color: RanTheme.muted),
            ],
          ),
        );
      },
    );
  }
}
