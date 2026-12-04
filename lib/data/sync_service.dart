import 'dart:convert';
import 'package:connectivity_plus/connectivity_plus.dart';
import '../core/env_config.dart';
import 'pos_service.dart';
import 'supabase_config.dart';

class SyncResult {
  final int synced;
  final int failed;
  final String status;
  const SyncResult({
    required this.synced,
    required this.failed,
    required this.status,
  });
}

/// Syncs the local queue to Supabase with idempotency keys.
/// The Supabase table is expected to have a unique constraint on
/// idempotency_key so a retried upload upserts instead of duplicating.
/// When Supabase is not configured, sync is a no-op with an honest
/// status message. Nothing here throws to the UI uncaught.
class SyncService {
  final PosService _pos = PosService();

  Future<bool> get isOnline async {
    try {
      final results = await Connectivity().checkConnectivity();
      return results.any((r) => r != ConnectivityResult.none);
    } catch (_) {
      return false;
    }
  }

  String get configurationStatus {
    if (!supabaseConfigured) {
      return 'Supabase belum terkonfigurasi. Jalankan build dengan --dart-define SUPABASE_URL dan SUPABASE_ANON_KEY, atau isi GitHub Secrets di CI.';
    }
    if (!SupabaseConfig.initialized) {
      return 'Supabase terkonfigurasi di build, tetapi inisialisasi gagal. Periksa URL dan kunci di GitHub Secrets.';
    }
    return 'Supabase terhubung.';
  }

  Future<SyncResult> syncPending() async {
    if (!supabaseConfigured || !SupabaseConfig.initialized) {
      return const SyncResult(synced: 0, failed: 0, status: 'not_configured');
    }
    final client = SupabaseConfig.client;
    if (client == null) {
      return const SyncResult(synced: 0, failed: 0, status: 'not_configured');
    }
    if (!await isOnline) {
      return const SyncResult(synced: 0, failed: 0, status: 'offline');
    }
    final queue = await _pos.syncQueue();
    final pending = queue.where((q) => q['status'] == 'pending').toList();
    var synced = 0;
    var failed = 0;
    for (final item in pending) {
      final key = item['idempotency_key'] as String;
      try {
        final payload =
            jsonDecode(item['payload_json'] as String) as Map<String, dynamic>;
        final table = _tableFor(item['entity'] as String);
        await client.from(table).upsert({
          ...payload,
          'idempotency_key': key,
        }, onConflict: 'idempotency_key').select();
        await _pos.markSyncDone(key);
        synced++;
      } catch (e) {
        failed++;
        await _pos.markSyncFailed(key, '$e');
      }
    }
    return SyncResult(
      synced: synced,
      failed: failed,
      status: failed > 0 ? 'partial' : 'done',
    );
  }

  String _tableFor(String entity) {
    switch (entity) {
      case 'sale':
        return 'sales';
      case 'product':
        return 'products';
      case 'customer':
        return 'customers';
      default:
        return 'sales';
    }
  }

  Future<void> enqueueProduct(Map<String, dynamic> product) async {
    final key = 'product-${product['id']}';
    await _pos.enqueueSync(
      key,
      'product',
      product['id'] as String,
      jsonEncode(product),
    );
  }
}
