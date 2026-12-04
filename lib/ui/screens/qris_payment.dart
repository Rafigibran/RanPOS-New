import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/money.dart';
import '../../core/plans.dart';

/// Shows the dynamic QRIS code for a plan price. Returns true when
/// the user confirms the payment was made, false when cancelled.
/// Confirming only means the user says the payment was sent: the
/// plan is recorded as pending and still needs owner PIN
/// activation after the owner checks the merchant wallet. The QR
/// code is always rendered on a white background so any wallet
/// or banking app can scan it, in light and dark mode alike.
Future<bool?> showQrisPaymentDialog(
  BuildContext context, {
  required PlanId plan,
  required String qris,
  required int amount,
  required String reference,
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
            Container(
              color: Colors.white,
              padding: const EdgeInsets.all(12),
              child: QrImageView(
                data: qris,
                size: 220,
                backgroundColor: Colors.white,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '${formatMoney(amount, 'IDR', 'Rp')} / bulan',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
            const SizedBox(height: 4),
            Text('Referensi: $reference'),
            const SizedBox(height: 10),
            const Text(
              'Pindai kode QRIS ini dengan dompet digital atau m-banking lain. Nominal sudah sesuai harga paket, tidak perlu mengetik nominal.',
            ),
            const SizedBox(height: 8),
            const Text(
              'Kode ini hanya untuk satu pembayaran. Setelah dibayar, periksa notifikasi dompet merchant, lalu minta pemilik mengaktifkan paket dengan PIN di halaman ini.',
            ),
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
