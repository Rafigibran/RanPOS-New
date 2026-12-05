import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/env_config.dart';

/// Typed failure for the auth sync Edge Function being missing or
/// not set up yet. Callers fall back to the Supabase-only flows
/// instead of showing a dead end.
class AuthBridgeUnavailable implements Exception {
  final String message;
  const AuthBridgeUnavailable(this.message);
  @override
  String toString() => message;
}

bool authBridgeUnavailableStatus(int status) => status == 404 || status == 501;

/// Calls the firebase-auth-sync Edge Function, which verifies a
/// Firebase ID token and applies the result to the matching
/// Supabase Auth account with the service role key. The service
/// role key never leaves the server. The app only ever sends the
/// Firebase ID token, and for a password sync, the new password
/// over the same call so the two accounts end up with the same
/// password.
class AuthBridgeService {
  AuthBridgeService({http.Client? client, Uri? functionUrl, String? anonKey})
    : _client = client ?? http.Client(),
      _functionUrl = functionUrl,
      _anonKey = anonKey;

  final http.Client _client;
  final Uri? _functionUrl;
  final String? _anonKey;

  /// Marks the Supabase account confirmed after Firebase verified
  /// the same email address. Returns true when the sync applied.
  Future<bool> confirmEmail(String idToken) async {
    final res = await _call(<String, dynamic>{
      'action': 'confirm-email',
      'idToken': idToken,
    });
    return res['ok'] == true;
  }

  /// Sets the Supabase account password to the password the user
  /// just set through Firebase. Returns true when it applied.
  Future<bool> syncPassword(String idToken, String newPassword) async {
    final res = await _call(<String, dynamic>{
      'action': 'sync-password',
      'idToken': idToken,
      'password': newPassword,
    });
    return res['ok'] == true;
  }

  Future<Map<String, dynamic>> _call(Map<String, dynamic> body) async {
    final url = _functionUrl;
    final key = _anonKey;
    if (url == null || key == null) {
      if (!supabaseConfigured) {
        throw const AuthBridgeUnavailable(
          'Layanan sinkronisasi belum siap. Hubungi pemilik usaha.',
        );
      }
    }
    final target =
        url ??
        Uri.parse(
          '${supabaseUrl.replaceAll(RegExp(r'/+$'), '')}/functions/v1/firebase-auth-sync',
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
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 30));
    if (authBridgeUnavailableStatus(res.statusCode)) {
      throw const AuthBridgeUnavailable(
        'Layanan sinkronisasi belum siap. Hubungi pemilik usaha untuk menyelesaikannya.',
      );
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Sinkronisasi akun gagal. Coba lagi nanti.');
    }
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    if (decoded['ok'] != true) {
      throw Exception('Sinkronisasi akun gagal. Coba lagi nanti.');
    }
    return decoded;
  }
}
