import 'dart:math';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/plans.dart';
import 'store.dart';
import 'supabase_config.dart';

/// Manual QRIS payment. The buyer scans the business QRIS code in
/// their own payment app, types the amount they paid, and uploads
/// a proof photo. The owner verifies the payment in the web admin
/// panel, or activates the plan with a PIN from the pending card.
/// No payment gateway is involved: the proof photo is the evidence,
/// and a person approves it.
const String proofBucket = 'payment-proofs';

/// Reference shared by the payment row and the pending
/// subscription row, so the pending card and the admin panel talk
/// about the same request.
String newPaymentReference(PlanId plan) {
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final random = Random.secure();
  final suffix = List.generate(
    4,
    (_) => chars[random.nextInt(chars.length)],
  ).join();
  final name = plan.name.toUpperCase();
  return 'RANPOS-$name-${DateTime.now().millisecondsSinceEpoch}-$suffix';
}

/// Parses a typed amount: grouping dots, spaces, and the Rp label
/// are ignored. Returns null for empty, zero, or non-numeric input.
int? parseAmountMinor(String input) {
  final digits = input.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return null;
  final value = int.tryParse(digits);
  if (value == null || value <= 0) return null;
  return value;
}

typedef ProofUploader =
    Future<String> Function(String path, List<int> bytes, String contentType);

Future<String> _defaultUploadProof(
  String path,
  List<int> bytes,
  String contentType,
) async {
  final client = SupabaseConfig.client;
  if (client == null) {
    throw const StoreException(
      'Data belum siap. Minta pemilik menyelesaikan penyiapan, lalu coba lagi.',
    );
  }
  await client.storage
      .from(proofBucket)
      .uploadBinary(
        path,
        Uint8List.fromList(bytes),
        fileOptions: FileOptions(contentType: contentType, upsert: true),
      );
  return path;
}

class ManualPaymentService {
  final DataStore _store;
  final ProofUploader _uploadProof;

  ManualPaymentService({DataStore? store, ProofUploader? uploadProof})
    : _store = store ?? createStore(),
      _uploadProof = uploadProof ?? _defaultUploadProof;

  /// Uploads the proof, records the payment request, and records
  /// the plan as pending. Returns the shared reference. The old
  /// plan stays active until the owner approves the payment.
  Future<String> submit({
    required PlanId plan,
    required int amountMinor,
    required List<int> proofBytes,
    required String proofContentType,
    required String submittedBy,
    String? reference,
  }) async {
    if (plan == PlanId.free) {
      throw const StoreException('Paket gratis tidak perlu pembayaran.');
    }
    if (amountMinor <= 0) {
      throw const StoreException('Nominal yang dibayar harus lebih dari 0.');
    }
    if (proofBytes.isEmpty) {
      throw const StoreException('Bukti pembayaran belum dipilih.');
    }
    final ownerId = await _store.ownerId();
    if (ownerId == null) {
      throw const StoreException(
        'Sesi sudah berakhir. Masuk ulang, lalu coba lagi.',
      );
    }
    final ref = reference ?? newPaymentReference(plan);
    final extension = proofContentType == 'image/png' ? 'png' : 'jpg';
    final path = '$ownerId/$ref.$extension';
    String proofPath;
    try {
      proofPath = await _uploadProof(path, proofBytes, proofContentType);
    } catch (e) {
      if (e is StoreException) rethrow;
      throw const StoreException(
        'Bukti pembayaran tidak bisa diunggah. Periksa koneksi internet, lalu coba lagi.',
      );
    }
    final now = nowIso();
    await _store.insert('manual_payments', {
      'id': newId(),
      'plan': plan.name,
      'status': 'pending',
      'amount_minor': amountMinor,
      'expected_minor': planLimits[plan]!.priceMinor,
      'proof_path': proofPath,
      'reference': ref,
      'submitted_by': submittedBy,
      'updated_at': now,
    });
    await _store.insert('subscriptions', {
      'id': newId(),
      'plan': plan.name,
      'status': 'pending',
      'started_at': null,
      'expires_at': null,
      'external_ref': ref,
      'updated_at': now,
    });
    return ref;
  }
}
