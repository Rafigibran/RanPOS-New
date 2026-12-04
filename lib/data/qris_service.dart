import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/env_config.dart';
import '../core/plans.dart';
import 'sakurupiah_service.dart';

/// Requests a dynamic QRIS code for a plan price from the
/// owner-deployed Supabase Edge Function dana-qris-create. The
/// function holds the owner's static merchant QRIS payload as a
/// server secret and returns only the generated dynamic string,
/// which the app renders as a QR code. The app never sees the
/// static payload.
///
/// When the function is not deployed, or the secret is not set,
/// this throws [PaymentServiceUnavailable] so the caller falls
/// back to recording a pending subscription for owner PIN
/// activation. Payment verification is manual on this path: the
/// owner checks the merchant wallet notification, then activates
/// the plan with a PIN. Nothing is ever shown as paid.
class QrisService {
  QrisService({http.Client? client, Uri? functionUrl, String? anonKey})
    : _client = client ?? http.Client(),
      _functionUrl = functionUrl,
      _anonKey = anonKey;

  final http.Client _client;
  final Uri? _functionUrl;
  final String? _anonKey;

  Future<({String qris, String reference, int amount})> createQris(
    PlanId plan,
  ) async {
    final url = _functionUrl;
    final key = _anonKey;
    if (url == null || key == null) {
      if (!supabaseConfigured) {
        throw const PaymentServiceUnavailable(
          'Layanan pembayaran belum siap. Hubungi pemilik usaha untuk mengaktifkan pembayaran langganan.',
        );
      }
    }
    final limits = planLimits[plan]!;
    final target =
        url ??
        Uri.parse(
          '${supabaseUrl.replaceAll(RegExp(r'/+$'), '')}/functions/v1/dana-qris-create',
        );
    final auth = key ?? supabaseAnonKey;
    final res = await _client
        .post(
          target,
          headers: {
            'apikey': auth,
            'Authorization': 'Bearer $auth',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'plan': plan.name,
            'amount_minor': limits.priceMinor,
          }),
        )
        .timeout(const Duration(seconds: 30));
    if (paymentServiceUnavailableStatus(res.statusCode)) {
      throw const PaymentServiceUnavailable(
        'Layanan pembayaran belum siap. Hubungi pemilik usaha untuk mengaktifkan pembayaran langganan, atau minta aktivasi manual dengan PIN pemilik.',
      );
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(
        'Pembuatan kode QRIS gagal (${res.statusCode}). Coba lagi nanti.',
      );
    }
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final qris = body['qris'] as String?;
    final reference = body['reference'] as String?;
    if (qris == null ||
        qris.isEmpty ||
        reference == null ||
        reference.isEmpty) {
      throw Exception('Kode QRIS tidak diterima. Coba lagi nanti.');
    }
    return (
      qris: qris,
      reference: reference,
      amount: (body['amount'] as num?)?.toInt() ?? limits.priceMinor,
    );
  }
}
