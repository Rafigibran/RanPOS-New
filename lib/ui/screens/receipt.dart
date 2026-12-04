import 'package:flutter/material.dart';
import '../../core/l10n.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/money.dart';
import '../../core/plans.dart';
import '../../core/receipt.dart';
import '../../data/exports.dart';
import '../../data/pos_service.dart';
import '../../data/printer_service.dart';
import '../widgets.dart';

/// Paper-style receipt preview for an order, with PDF share,
/// WhatsApp text, email, and Bluetooth print actions. Bluetooth
/// printing uses the saved printer and reports its live status;
/// it is never claimed as printed without a device test.
Future<void> showReceiptDialog(
  BuildContext context, {
  required String lang,
  required Map<String, dynamic> order,
  required List<Map<String, dynamic>> items,
  required List<Map<String, dynamic>> payments,
  required Map<String, dynamic>? biz,
  required String code,
  required String symbol,
}) {
  String tr(String k) => L.t(lang, k);
  final confirmed = payments.where((p) => p['status'] == 'confirmed').toList();
  final paid = confirmed.fold<int>(0, (s, p) => s + (p['amount_minor'] as int));
  final total = order['total_minor'] as int;
  final change = calcChange(paid: paid, total: total);
  final created = DateTime.tryParse(
    order['created_at'] as String? ?? '',
  )?.toLocal();
  final dateStr = created == null
      ? ''
      : '${created.day.toString().padLeft(2, '0')}/${created.month.toString().padLeft(2, '0')}/${created.year} '
            '${created.hour.toString().padLeft(2, '0')}:${created.minute.toString().padLeft(2, '0')}';
  // Paper stays white in both modes, so its ink is fixed dark:
  // theme text colours would be unreadable on white paper.
  final mono = const TextStyle(
    fontFamily: 'monospace',
    fontSize: 13,
    color: Colors.black,
  );

  Widget line(String left, String right, {bool bold = false}) {
    final style = mono.copyWith(
      fontWeight: bold ? FontWeight.w800 : FontWeight.w400,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(child: Text(left, style: style)),
          Text(right, style: style),
        ],
      ),
    );
  }

  return showDialog(
    context: context,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.all(20),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 360),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                (biz?['name'] as String? ?? 'RanPOS').toUpperCase(),
                textAlign: TextAlign.center,
                style: mono.copyWith(fontWeight: FontWeight.w800, fontSize: 16),
              ),
              if ((biz?['address'] as String? ?? '').isNotEmpty)
                Text(
                  biz!['address'] as String,
                  textAlign: TextAlign.center,
                  style: mono.copyWith(fontSize: 12, color: Colors.black54),
                ),
              if ((biz?['phone'] as String? ?? '').isNotEmpty)
                Text(
                  biz!['phone'] as String,
                  textAlign: TextAlign.center,
                  style: mono.copyWith(fontSize: 12, color: Colors.black54),
                ),
              const SizedBox(height: 8),
              const _DashedLine(),
              const SizedBox(height: 8),
              line(order['display_number'] as String, dateStr),
              line(
                tr('receipt'),
                (order['order_type'] as String) == 'dine_in'
                    ? tr('dineIn')
                    : tr('takeaway'),
              ),
              const SizedBox(height: 8),
              const _DashedLine(),
              const SizedBox(height: 8),
              for (final it in items)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(it['item_name'] as String, style: mono),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '  ${it['quantity']} x ${formatMoney(it['price_minor'] as int, code, symbol)}',
                              style: mono.copyWith(color: Colors.black54),
                            ),
                          ),
                          Text(
                            formatMoney(
                              (it['price_minor'] as int) *
                                  (it['quantity'] as int),
                              code,
                              symbol,
                            ),
                            style: mono,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              const _DashedLine(),
              const SizedBox(height: 8),
              line(
                tr('subtotal'),
                formatMoney(order['subtotal_minor'] as int, code, symbol),
              ),
              line(
                tr('tax'),
                formatMoney(order['tax_minor'] as int, code, symbol),
              ),
              line(tr('total'), formatMoney(total, code, symbol), bold: true),
              const SizedBox(height: 8),
              const _DashedLine(),
              const SizedBox(height: 8),
              for (final p in confirmed)
                line(
                  '${tr('paymentMethod')}: ${(p['method'] as String) == 'cash' ? tr('cash') : tr('card')}',
                  formatMoney(p['amount_minor'] as int, code, symbol),
                ),
              if (change > 0)
                line(tr('change'), formatMoney(change, code, symbol)),
              if (confirmed.isEmpty) line(tr('paymentStatus'), tr('unpaid')),
              const SizedBox(height: 8),
              const _DashedLine(),
              const SizedBox(height: 12),
              Text(
                tr('thankYou'),
                textAlign: TextAlign.center,
                style: mono.copyWith(fontSize: 12),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  TextButton.icon(
                    onPressed: () async {
                      final path = await ExportService().receiptPdf(
                        businessName: biz?['name'] as String? ?? 'RanPOS',
                        saleNumber: order['display_number'] as String,
                        lines: items,
                        subtotal: order['subtotal_minor'] as int,
                        discount: (order['discount_minor'] as int?) ?? 0,
                        service: (order['service_minor'] as int?) ?? 0,
                        tax: order['tax_minor'] as int,
                        total: total,
                        currencyCode: code,
                        currencySymbol: symbol,
                      );
                      await SharePlus.instance.share(
                        ShareParams(
                          files: [XFile(path)],
                          text: 'Struk ${order['display_number']}',
                        ),
                      );
                    },
                    icon: const Icon(Icons.picture_as_pdf),
                    label: const Text('PDF'),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      final text = buildReceiptText(
                        businessName: biz?['name'] as String? ?? 'RanPOS',
                        address: biz?['address'] as String? ?? '',
                        phone: biz?['phone'] as String? ?? '',
                        saleNumber: order['display_number'] as String,
                        createdAt: dateStr,
                        cashier: (order['cashier_name'] as String?) ?? 'Admin',
                        lines: [
                          for (final it in items)
                            (
                              name: it['item_name'] as String,
                              qty: it['quantity'] as int,
                              price: it['price_minor'] as int,
                              total:
                                  (it['price_minor'] as int) *
                                  (it['quantity'] as int),
                            ),
                        ],
                        subtotal: order['subtotal_minor'] as int,
                        discount: (order['discount_minor'] as int?) ?? 0,
                        service: (order['service_minor'] as int?) ?? 0,
                        tax: order['tax_minor'] as int,
                        total: total,
                        payments: [
                          for (final pay in confirmed)
                            (
                              method: pay['method'] as String,
                              amount: pay['amount_minor'] as int,
                            ),
                        ],
                        changeDue: change,
                        currencySymbol: symbol,
                      );
                      final uri = Uri.parse(
                        'https://wa.me/?text=${Uri.encodeComponent(text)}',
                      );
                      await launchUrl(
                        uri,
                        mode: LaunchMode.externalApplication,
                      );
                    },
                    icon: const Icon(Icons.chat),
                    label: const Text('WhatsApp'),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      final plan = await PosService().currentPlan();
                      if (plan == PlanId.free) {
                        if (!context.mounted) return;
                        await showPlanGateSheet(
                          context,
                          feature: 'Cetak Bluetooth',
                          requiredPlan: PlanId.starter,
                          onViewPlans: () =>
                              Navigator.of(context).pushNamed('/subscription'),
                        );
                        return;
                      }
                      final text = buildReceiptText(
                        businessName: biz?['name'] as String? ?? 'RanPOS',
                        address: biz?['address'] as String? ?? '',
                        phone: biz?['phone'] as String? ?? '',
                        saleNumber: order['display_number'] as String,
                        createdAt: dateStr,
                        cashier: (order['cashier_name'] as String?) ?? 'Kasir',
                        lines: [
                          for (final it in items)
                            (
                              name: it['item_name'] as String,
                              qty: it['quantity'] as int,
                              price: it['price_minor'] as int,
                              total:
                                  (it['price_minor'] as int) *
                                  (it['quantity'] as int),
                            ),
                        ],
                        subtotal: order['subtotal_minor'] as int,
                        discount: (order['discount_minor'] as int?) ?? 0,
                        service: (order['service_minor'] as int?) ?? 0,
                        tax: order['tax_minor'] as int,
                        total: total,
                        payments: [
                          for (final pay in confirmed)
                            (
                              method: pay['method'] as String,
                              amount: pay['amount_minor'] as int,
                            ),
                        ],
                        changeDue: change,
                        currencySymbol: symbol,
                      );
                      final result = await BluetoothPrinterService()
                          .printReceiptText(text);
                      if (context.mounted) {
                        showPlainMessage(context, result.message);
                      }
                    },
                    icon: const Icon(Icons.print),
                    label: const Text('Cetak Bluetooth'),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      final uri = Uri(
                        scheme: 'mailto',
                        queryParameters: {
                          'subject': 'Struk ${order['display_number']}',
                          'body':
                              'Struk terlampir dalam PDF dari aplikasi. Nomor: ${order['display_number']}.',
                        },
                      );
                      await launchUrl(uri);
                    },
                    icon: const Icon(Icons.email),
                    label: const Text('Email'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(tr('cancel')),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _DashedLine extends StatelessWidget {
  const _DashedLine();
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final count = (constraints.maxWidth / 10).floor().clamp(1, 60);
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(
            count,
            (_) => const SizedBox(
              width: 5,
              height: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(color: Colors.black26),
              ),
            ),
          ),
        );
      },
    );
  }
}
