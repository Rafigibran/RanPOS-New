import 'dart:convert';
import 'package:http/http.dart' as http;
import '../core/env_config.dart';
import '../core/plans.dart';

/// Calls the owner-deployed Supabase Edge Function
/// sakurupiah-create-subscription, which holds the SakuRupiah API
/// credentials as server secrets. The Flutter app never sees the
/// SakuRupiah API ID or key. If the function is not deployed yet,
/// this throws an honest setup message, never a fake success.
class SakuRupiahService {
  Future<({String? paymentUrl, String? reference, String message})>
  createSubscription(PlanId plan) async {
    if (!supabaseConfigured) {
      throw Exception(
        'Supabase belum terkonfigurasi di build ini. Owner harus mengisi GitHub Secrets SUPABASE_URL dan SUPABASE_ANON_KEY, lalu deploy Edge Function SakuRupiah. Lihat docs/sakurupiah-setup.md.',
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
    if (res.statusCode == 404 || res.statusCode == 501) {
      throw Exception(
        'Edge Function SakuRupiah belum ter-deploy atau belum dikonfigurasi. Owner harus deploy supabase/functions/sakurupiah-create-subscription dan set secret SAKURUPIAH_API_ID dan SAKURUPIAH_API_KEY di Supabase.',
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
