import 'dart:convert';
import 'package:http/http.dart' as http;
import '../core/env_config.dart';
import '../core/plans.dart';

/// Calls the owner-deployed Supabase Edge Function
/// sakurupiah-create-subscription, which holds the SakuRupiah API
/// credentials as server secrets. The Flutter app never sees the
/// SakuRupiah API ID or key. If the function is not deployed yet,
/// or answers with the honest stub status, this throws
/// [PaymentServiceUnavailable] so the caller can record the plan
/// as pending for owner PIN activation instead of dead-ending.
/// It never reports a fake success.
class PaymentServiceUnavailable implements Exception {
  const PaymentServiceUnavailable(this.message);
  final String message;
  @override
  String toString() => message;
}

/// HTTP statuses that mean the payment service itself is not
/// available, as opposed to a payment that was attempted and
/// rejected.
bool paymentServiceUnavailableStatus(int status) =>
    status == 404 || status == 501;

class SakuRupiahService {
  Future<({String? paymentUrl, String? reference, String message})>
  createSubscription(PlanId plan) async {
    if (!supabaseConfigured) {
      throw const PaymentServiceUnavailable(
        'Layanan pembayaran belum siap. Hubungi pemilik usaha untuk mengaktifkan pembayaran langganan.',
      );
    }
    final limits = planLimits[plan]!;
    final url = Uri.parse(
      '${supabaseUrl.replaceAll(RegExp(r'/+$'), '')}/functions/v1/sakurupiah-create-subscription',
    );
    final res = await http
        .post(
          url,
          headers: {
            'apikey': supabaseAnonKey,
            'Authorization': 'Bearer $supabaseAnonKey',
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
      throw Exception('Pembayaran gagal (${res.statusCode}). Coba lagi nanti.');
    }
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    return (
      paymentUrl: body['payment_url'] as String?,
      reference: body['reference'] as String?,
      message: (body['message'] as String?) ?? 'Lanjutkan pembayaran.',
    );
  }
}
