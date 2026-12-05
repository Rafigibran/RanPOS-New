import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/money.dart';
import '../../core/plans.dart';
import '../../data/manual_payment_service.dart';
import '../theme.dart';
import '../widgets.dart';

/// Bottom sheet for a manual QRIS payment: show the business QRIS
/// code, let the buyer type the amount they paid, and upload a
/// proof photo. Returns true when the request was recorded.
/// No payment gateway is involved; the owner verifies the payment
/// in the web admin panel.
Future<bool?> showManualPaymentSheet(
  BuildContext context, {
  required PlanId plan,
  required String submittedBy,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _ManualPaymentSheet(plan: plan, submittedBy: submittedBy),
  );
}

class _ManualPaymentSheet extends StatefulWidget {
  final PlanId plan;
  final String submittedBy;
  const _ManualPaymentSheet({required this.plan, required this.submittedBy});

  @override
  State<_ManualPaymentSheet> createState() => _ManualPaymentSheetState();
}

class _ManualPaymentSheetState extends State<_ManualPaymentSheet> {
  late final TextEditingController _amount;
  Uint8List? _proof;
  String _proofContentType = 'image/jpeg';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _amount = TextEditingController(
      text: planLimits[widget.plan]!.priceMinor.toString(),
    );
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _pickProof(ImageSource source) async {
    final picked = await ImagePicker().pickImage(
      source: source,
      maxWidth: 1600,
      imageQuality: 80,
    );
    if (picked == null || !mounted) return;
    final bytes = await picked.readAsBytes();
    final lower = picked.path.toLowerCase();
    setState(() {
      _proof = bytes;
      _proofContentType = lower.endsWith('.png') ? 'image/png' : 'image/jpeg';
    });
  }

  Future<void> _submit() async {
    final amount = parseAmountMinor(_amount.text);
    if (amount == null) {
      showPlainMessage(context, 'Nominal yang dibayar belum diisi.');
      return;
    }
    if (_proof == null || _proof!.isEmpty) {
      showPlainMessage(context, 'Bukti pembayaran belum dipilih.');
      return;
    }
    setState(() => _busy = true);
    try {
      await ManualPaymentService().submit(
        plan: widget.plan,
        amountMinor: amount,
        proofBytes: _proof!,
        proofContentType: _proofContentType,
        submittedBy: widget.submittedBy,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showPlainMessage(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final price = planLimits[widget.plan]!.priceMinor;
    final amount = parseAmountMinor(_amount.text);
    final mismatch = amount != null && amount != price;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Bayar paket ${planName(widget.plan)}',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
            ),
            const SizedBox(height: 4),
            const Text(
              'Pindai kode di bawah dengan aplikasi pembayaran, lalu bayar sesuai nominal paket.',
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFD9E6F7)),
              ),
              child: Column(
                children: [
                  Image.asset(
                    'assets/qris-wizardnative.png',
                    width: 220,
                    height: 220,
                    fit: BoxFit.contain,
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'WizardNative',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    'NMID: ID1026587276373',
                    style: TextStyle(color: RanTheme.mutedOf(context)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Nominal paket: ${formatMoney(price, 'IDR', 'Rp')}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _amount,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Nominal yang dibayar',
                prefixText: 'Rp ',
                border: OutlineInputBorder(),
              ),
            ),
            if (mismatch) ...[
              const SizedBox(height: 6),
              const Text(
                'Nominal berbeda dengan harga paket. Pemilik akan memeriksa selisihnya sebelum menyetujui.',
              ),
            ],
            const SizedBox(height: 12),
            if (_proof != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.memory(_proof!, height: 160, fit: BoxFit.cover),
              ),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _pickProof(ImageSource.gallery),
                    icon: const Icon(Icons.photo),
                    label: Text(_proof == null ? 'Pilih bukti' : 'Ganti bukti'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _pickProof(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt),
                    label: const Text('Foto bukti'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: _busy ? null : _submit,
              child: Text(_busy ? 'Mengirim...' : 'Kirim bukti pembayaran'),
            ),
            const SizedBox(height: 6),
            const Text(
              'Pembayaran diperiksa pemilik di panel admin. Paket lama tetap aktif sampai pembayaran disetujui.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
