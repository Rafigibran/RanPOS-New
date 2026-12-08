import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../core/l10n.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/money.dart';
import '../../core/receipt.dart';
import '../../data/exports.dart';
import '../../data/printer_service.dart';
import '../widgets.dart';

/// The business logo on the receipt preview, from the logo file
/// path in Settings. A missing path, a missing file, or a web
/// build simply shows nothing: the logo never blocks the receipt.
Widget _logoHeader(String logoPath) {
  if (kIsWeb || logoPath.isEmpty) return const SizedBox.shrink();
  try {
    final file = File(logoPath);
    if (!file.existsSync()) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Image.file(
        file,
        height: 56,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      ),
    );
  } catch (_) {
    return const SizedBox.shrink();
  }
}

/// Paper-style receipt preview for an order, with PDF share,
/// WhatsApp text, email, and Bluetooth print actions. Bluetooth
/// printing uses the saved printer and reports its live status;
/// it is never claimed as printed without a device test.
///
/// The header, footer, date and number formats all come from the
/// business settings the owner fills in: when a field is empty it
/// is left off the receipt instead of showing a placeholder.
Future<void> showReceiptDialog(
  BuildContext context, {
  required String lang,
  required Map<String, dynamic> order,
  required List<Map<String, dynamic>> items,
  required List<Map<String, dynamic>> payments,
  required Map<String, dynamic>? biz,
  required String code,
  required String symbol,
  String dateFormat = 'dd/mm/yyyy',
  String numberFormat = 'id',
  int debtRemaining = 0,
}) {
  String tr(String k) => L.t(lang, k);
  final confirmed = payments.where((p) => p['status'] == 'confirmed').toList();
  final paid = confirmed.fold<int>(0, (s, p) => s + (p['amount_minor'] as int));
  final total = order['total_minor'] as int;
  final change = calcChange(paid: paid, total: total);
  final created = DateTime.tryParse(
    order['created_at'] as String? ?? '',
  )?.toLocal();
  final dateStr = created == null ? '' : formatReceiptDate(created, dateFormat);
  final email = (biz?['email'] as String? ?? '').trim();
  final footer = (biz?['receipt_footer'] as String? ?? '').trim();
  final logoPath = (biz?['logo_path'] as String? ?? '').trim();
  String m(int v) => formatMoneyWithStyle(v, code, symbol, numberFormat);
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
              _logoHeader(logoPath),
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
              if (email.isNotEmpty)
                Text(
                  email,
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
                              '  ${it['quantity']} x ${m(it['price_minor'] as int)}',
                              style: mono.copyWith(color: Colors.black54),
                            ),
                          ),
                          Text(
                            m(
                              (it['price_minor'] as int) *
                                  (it['quantity'] as int),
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
              line(tr('subtotal'), m(order['subtotal_minor'] as int)),
              if ((order['discount_minor'] as int? ?? 0) > 0)
                line('Diskon', '-${m(order['discount_minor'] as int)}'),
              if ((order['service_minor'] as int? ?? 0) > 0)
                line('Biaya layanan', m(order['service_minor'] as int)),
              line(tr('tax'), m(order['tax_minor'] as int)),
              line(tr('total'), m(total), bold: true),
              const SizedBox(height: 8),
              const _DashedLine(),
              const SizedBox(height: 8),
              for (final p in confirmed)
                line(
                  paymentMethodLabel(p['method'] as String),
                  m(p['amount_minor'] as int),
                ),
              if (debtRemaining > 0) line('Sisa hutang', m(debtRemaining)),
              if (change > 0) line(tr('change'), m(change)),
              if (confirmed.isEmpty) line(tr('paymentStatus'), tr('unpaid')),
              const SizedBox(height: 8),
              const _DashedLine(),
              const SizedBox(height: 12),
              Text(
                footer.isNotEmpty ? footer : tr('thankYou'),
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
                        address: biz?['address'] as String? ?? '',
                        phone: biz?['phone'] as String? ?? '',
                        email: email,
                        footer: footer,
                        dateStr: dateStr,
                        numberFormat: numberFormat,
                        logoPath: logoPath,
                        payments: confirmed,
                        debtRemaining: debtRemaining,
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
                        email: email,
                        footer: footer.isNotEmpty ? footer : 'Terima kasih.',
                        currencyCode: code,
                        numberFormat: numberFormat,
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
                        debtRemaining: debtRemaining,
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
                      final text = buildReceiptText(
                        businessName: biz?['name'] as String? ?? 'RanPOS',
                        address: biz?['address'] as String? ?? '',
                        phone: biz?['phone'] as String? ?? '',
                        email: email,
                        footer: footer.isNotEmpty ? footer : 'Terima kasih.',
                        currencyCode: code,
                        numberFormat: numberFormat,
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
                        debtRemaining: debtRemaining,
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
