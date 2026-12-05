import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/money.dart';
import '../../core/plans.dart';
import '../../data/sekalipay_service.dart';

/// Shows the payment details for a plan invoice created through
/// the payment gateway. Returns true when the user confirms the
/// payment was made, false when cancelled. Confirming only means
/// the user says the payment was sent: the caller still checks
/// the invoice status before anything is shown as paid, and the
/// plan activates only after the payment is confirmed. The QR
/// image is always rendered on a white background so any wallet
/// or banking app can scan it, in light and dark mode alike.
Future<bool?> showSekaliPayPaymentDialog(
  BuildContext context, {
  required PlanId plan,
  required SekaliPayInvoice invoice,
}) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      title: Text('Bayar paket ${planName(plan)}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (invoice.qrLink != null) ...[
              Container(
                color: Colors.white,
                padding: const EdgeInsets.all(12),
                child: Image.network(
                  invoice.qrLink!,
                  width: 220,
                  height: 220,
                  errorBuilder: (_, _, _) => const SizedBox(
                    width: 220,
                    height: 220,
                    child: Center(
                      child: Text(
                        'Kode QR tidak bisa dimuat. Buka halaman bayar di bawah.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (invoice.virtualAccount != null) ...[
              const Text(
                'Nomor virtual account',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              SelectableText(
                invoice.virtualAccount!,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                ),
              ),
              const SizedBox(height: 12),
            ],
            Text(
              'Total bayar ${formatMoney(invoice.total, 'IDR', 'Rp')}',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
            const SizedBox(height: 4),
            const Text(
              'Bayar sesuai total di atas. Nominal sudah termasuk biaya.',
            ),
            const SizedBox(height: 4),
            Text('Referensi: ${invoice.merchantRefId}'),
            const SizedBox(height: 4),
            const Text('Tagihan berlaku 30 menit.'),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () async {
                  final uri = Uri.parse(invoice.paymentLink);
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                },
                child: const Text('Buka halaman bayar'),
              ),
            ),
            if (invoice.checkoutUrl != null) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () async {
                    final uri = Uri.parse(invoice.checkoutUrl!);
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  },
                  child: const Text('Buka aplikasi pembayaran'),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Batal'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Saya sudah bayar'),
        ),
      ],
    ),
  );
}
