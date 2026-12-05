import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import '../core/env_config.dart';
import '../core/plans.dart';
import 'supabase_config.dart';

/// Calls the owner-deployed Supabase Edge Function
/// sekalipay-payment, which holds the payment gateway credentials
/// as server secrets and signs every gateway request server-side.
/// The Flutter app never sees the API key or the secret key, and
/// never talks to the gateway directly.
///
/// The function verifies the caller's Supabase user JWT before it
/// does anything, so the Authorization header must carry the live
/// session access token. The anon key only goes in the `apikey`
/// header. Sending the anon key as the Bearer token does not work:
/// the function checks the token against the Auth user endpoint,
/// which rejects anything that is not a user session, and every
/// call then fails as unauthorized. (The Firebase sync function
/// takes the anon key as its Bearer token because it verifies a
/// Firebase ID token from the request body instead; that pattern
/// does not apply here.)
///
/// The function is the only place that knows the gateway. When it
/// is not deployed yet, or the gateway credentials are not set,
/// this throws [SekaliPayUnavailable] so the caller can record the
/// plan as pending for owner PIN activation instead of dead-ending.
/// Specific gateway rejections throw [SekaliPayError] with a plain
/// Indonesian message. Neither ever reports a fake success.
class SekaliPayUnavailable implements Exception {
  const SekaliPayUnavailable(this.message);
  final String message;
  @override
  String toString() => message;
}

class SekaliPayError implements Exception {
  const SekaliPayError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// HTTP statuses from our own Edge Function that mean the payment
/// service itself is not available, as opposed to a payment that
/// was attempted and rejected: 404 is the function not deployed,
/// 501 is the gateway credentials not set on the server.
bool gatewayUnavailableStatus(int status) => status == 404 || status == 501;

/// Maps a gateway error code to a plain Indonesian message. The
/// codes come from the gateway documentation and are decided by
/// code, never by message text, because the text can change
/// language. Unknown codes fall back to a short retry message.
String sekaliPayErrorMessage(String? code, int status) {
  switch (code) {
    case 'UNAUTHORIZED':
      return 'Sesi sudah berakhir. Masuk ulang, lalu coba lagi.';
    case 'MERCHANT_KYC_INCOMPLETE':
      return 'Verifikasi akun pembayaran belum lengkap. Hubungi pemilik usaha untuk melengkapinya.';
    case 'PAYMENT_METHOD_NOT_AVAILABLE':
    case 'PAYMENT_METHOD_NOT_ENABLED':
      return 'Metode pembayaran belum aktif. Hubungi pemilik usaha untuk mengaktifkannya.';
    case 'PAYMENT_METHOD_UNAVAILABLE':
      return 'Metode pembayaran sedang tidak tersedia. Coba lagi nanti.';
    case 'AMOUNT_OUT_OF_RANGE':
    case 'AMOUNT_BELOW_FEE':
      return 'Nominal paket di luar batas metode pembayaran. Hubungi pemilik usaha.';
    case 'RATE_LIMIT_EXCEEDED':
      return 'Terlalu banyak percobaan. Tunggu sebentar, lalu coba lagi.';
    case 'PAYMENT_GATEWAY_ERROR':
    case 'INTERNAL_SERVER_ERROR':
    case 'SERVICE_UNAVAILABLE':
      return 'Pembayaran sedang bermasalah di sisi penyedia. Coba lagi nanti.';
    case 'PAYMENT_NOT_FOUND':
      return 'Tagihan tidak ditemukan. Coba buat pembayaran lagi dari tombol Pilih paket.';
    case 'VALIDATION_FAILED':
      return 'Data pembayaran belum lengkap. Periksa data usaha di Pengaturan, lalu coba lagi.';
    default:
      if (status == 422) {
        return 'Data pembayaran belum lengkap. Periksa data usaha di Pengaturan, lalu coba lagi.';
      }
      // Sementara, sampai penyebab pastinya diketahui dari kode
      // galat server: kode atau status ditampilkan apa adanya di
      // akhir pesan, supaya pemilik bisa mengirimkannya dan
      // pesan ini diganti kalimat biasa. Bukan teks permanen.
      if (code != null && code.isNotEmpty) {
        return 'Pembayaran tidak bisa dibuat. Coba lagi nanti. (Kode: $code)';
      }
      return 'Pembayaran tidak bisa dibuat. Coba lagi nanti. (Status: $status)';
  }
}

/// One invoice created through the gateway, as returned by the
/// Edge Function. Which pay detail is filled depends on the
/// method: a QR image link for QRIS, a number for virtual
/// accounts, or a checkout link for e-wallets. [paymentLink] is
/// always filled and is the simplest way to pay.
class SekaliPayInvoice {
  const SekaliPayInvoice({
    required this.merchantRefId,
    required this.invoice,
    required this.amount,
    required this.fee,
    required this.total,
    required this.feeBearer,
    required this.netAmount,
    required this.paymentCode,
    required this.paymentName,
    required this.paymentLink,
    required this.qrLink,
    required this.virtualAccount,
    required this.checkoutUrl,
    required this.expiredAt,
    required this.status,
  });

  final String merchantRefId;
  final String invoice;
  final int amount;
  final int fee;
  final int total;
  final String feeBearer;
  final int netAmount;
  final String paymentCode;
  final String paymentName;
  final String paymentLink;
  final String? qrLink;
  final String? virtualAccount;
  final String? checkoutUrl;
  final String expiredAt;
  final String status;

  static SekaliPayInvoice fromJson(Map<String, dynamic> json) {
    final merchantRefId = json['merchant_ref_id'] as String?;
    final invoice = json['invoice'] as String?;
    final paymentLink = json['payment_link'] as String?;
    if (merchantRefId == null ||
        merchantRefId.isEmpty ||
        invoice == null ||
        invoice.isEmpty ||
        paymentLink == null ||
        paymentLink.isEmpty) {
      throw const SekaliPayError(
        'Tagihan pembayaran tidak bisa dibuat. Coba lagi nanti.',
      );
    }
    return SekaliPayInvoice(
      merchantRefId: merchantRefId,
      invoice: invoice,
      amount: (json['amount'] as num?)?.toInt() ?? 0,
      fee: (json['fee'] as num?)?.toInt() ?? 0,
      total: (json['total'] as num?)?.toInt() ?? 0,
      feeBearer: (json['fee_bearer'] as String?) ?? 'customer',
      netAmount: (json['net_amount'] as num?)?.toInt() ?? 0,
      paymentCode: (json['payment_code'] as String?) ?? '',
      paymentName: (json['payment_name'] as String?) ?? '',
      paymentLink: paymentLink,
      qrLink: json['qr_link'] as String?,
      virtualAccount: json['virtual_account'] as String?,
      checkoutUrl: json['checkout_url'] as String?,
      expiredAt: (json['expired_at'] as String?) ?? '',
      status: (json['status'] as String?) ?? 'pending',
    );
  }
}

class SekaliPayService {
  SekaliPayService({
    http.Client? client,
    Uri? functionUrl,
    String? anonKey,
    String? Function()? accessToken,
  }) : _client = client ?? http.Client(),
       _functionUrl = functionUrl,
       _anonKey = anonKey,
       _accessToken = accessToken ?? _liveAccessToken;

  final http.Client _client;
  final Uri? _functionUrl;
  final String? _anonKey;
  final String? Function() _accessToken;

  static String? _liveAccessToken() =>
      SupabaseConfig.client?.auth.currentSession?.accessToken;

  static const _timeout = Duration(seconds: 30);

  /// A unique order reference for one invoice. It is the
  /// idempotency key: retrying a create with the same reference
  /// returns the same invoice instead of a second one.
  String newMerchantRefId(PlanId plan) {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final random = Random.secure();
    final suffix = List.generate(
      4,
      (_) => chars[random.nextInt(chars.length)],
    ).join();
    return 'RANPOS-${plan.name.toUpperCase()}-'
        '${DateTime.now().millisecondsSinceEpoch}-$suffix';
  }

  Uri get _target {
    final url = _functionUrl;
    if (url != null) return url;
    if (!supabaseConfigured) {
      throw const SekaliPayUnavailable(
        'Layanan pembayaran belum disiapkan. Hubungi pemilik usaha untuk mengaktifkan pembayaran langganan.',
      );
    }
    return Uri.parse(
      '${supabaseUrl.replaceAll(RegExp(r'/+$'), '')}/functions/v1/sekalipay-payment',
    );
  }

  String get _auth => _anonKey ?? supabaseAnonKey;

  Future<Map<String, dynamic>> _post(Map<String, dynamic> body) async {
    final target = _target;
    final auth = _auth;
    // The function rejects anything that is not a user session
    // token, so a missing session is a plain session error before
    // any request is sent.
    final token = _accessToken();
    if (token == null || token.isEmpty) {
      throw const SekaliPayError(
        'Sesi sudah berakhir. Masuk ulang, lalu coba lagi.',
      );
    }
    http.Response res;
    try {
      res = await _client
          .post(
            target,
            headers: {
              'apikey': auth,
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(_timeout);
    } on TimeoutException {
      // A timeout leaves the result unknown. Retry once with the
      // same body: the reference makes the retry safe.
      res = await _client
          .post(
            target,
            headers: {
              'apikey': auth,
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(_timeout);
    }
    Map<String, dynamic>? decoded;
    try {
      decoded = jsonDecode(res.body) as Map<String, dynamic>;
    } catch (_) {
      decoded = null;
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      final code = decoded?['code'] as String?;
      if (code == null) {
        // No machine-readable code: a missing function (HTML
        // 404) or an unconfigured gateway (501) means the
        // service is unavailable; anything else is a failure.
        if (gatewayUnavailableStatus(res.statusCode)) {
          throw const SekaliPayUnavailable(
            'Layanan pembayaran belum disiapkan. Hubungi pemilik usaha untuk mengaktifkan pembayaran langganan, atau minta aktivasi manual dengan PIN pemilik.',
          );
        }
        throw SekaliPayError(
          'Pembayaran tidak bisa dibuat. Coba lagi nanti. (Status: ${res.statusCode})',
        );
      }
      if (code == 'GATEWAY_NOT_CONFIGURED' ||
          code == 'RETURN_URL_REQUIRED' ||
          code == 'RETURN_URL_DOMAIN_NOT_ALLOWED' ||
          code == 'MISSING_API_KEY' ||
          code == 'INVALID_API_KEY' ||
          code == 'IP_WHITELIST_NOT_CONFIGURED' ||
          code == 'IP_NOT_WHITELISTED' ||
          code == 'MISSING_SIGNATURE' ||
          code == 'INVALID_SIGNATURE' ||
          code == 'MISSING_HMAC_SIGNATURE' ||
          code == 'INVALID_HMAC_SIGNATURE' ||
          code == 'TIMESTAMP_EXPIRED') {
        throw const SekaliPayUnavailable(
          'Layanan pembayaran belum disiapkan. Hubungi pemilik usaha untuk mengaktifkan pembayaran langganan, atau minta aktivasi manual dengan PIN pemilik.',
        );
      }
      throw SekaliPayError(sekaliPayErrorMessage(code, res.statusCode));
    }
    if (decoded == null) {
      throw const SekaliPayError(
        'Tagihan pembayaran tidak bisa dibuat. Coba lagi nanti.',
      );
    }
    return decoded;
  }

  Future<SekaliPayInvoice> createInvoice({
    required PlanId plan,
    required String merchantRefId,
    required String customerName,
    required String customerEmail,
    required String customerPhone,
  }) async {
    final limits = planLimits[plan]!;
    final body = await _post({
      'action': 'create',
      'plan': plan.name,
      'amount_minor': limits.priceMinor,
      'merchant_ref_id': merchantRefId,
      'customer_name': customerName,
      'customer_email': customerEmail,
      'customer_phone': customerPhone,
    });
    return SekaliPayInvoice.fromJson(body);
  }

  /// Returns the latest invoice status. [paid] is true for both
  /// the production `paid` status and the sandbox `completed`
  /// status. When paid, the server has already activated the plan.
  /// [paymentLink] is the gateway payment page, so a pending
  /// invoice can be reopened in the browser.
  Future<
    ({
      String status,
      bool paid,
      String? invoice,
      int? total,
      String? paymentLink,
    })
  >
  checkStatus(String merchantRefId) async {
    final body = await _post({
      'action': 'status',
      'merchant_ref_id': merchantRefId,
    });
    final status = (body['status'] as String?) ?? 'pending';
    return (
      status: status,
      paid: status == 'paid' || status == 'completed',
      invoice: body['invoice'] as String?,
      total: (body['total'] as num?)?.toInt(),
      paymentLink: body['payment_link'] as String?,
    );
  }
}
