import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/sync_service.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets.dart';

class SyncPage extends ConsumerStatefulWidget {
  const SyncPage({super.key});
  @override
  ConsumerState<SyncPage> createState() => _SyncPageState();
}

class _SyncPageState extends ConsumerState<SyncPage> {
  bool _busy = false;
  String _last = '';

  Future<void> _sync() async {
    setState(() => _busy = true);
    final result = await SyncService().syncPending();
    ref.read(refreshProvider.notifier).state++;
    setState(() {
      _busy = false;
      _last =
          'Status: ${result.status}, tersinkron: ${result.synced}, gagal: ${result.failed}.';
    });
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(refreshProvider);
    final pos = ref.watch(posProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Sinkronisasi')),
      body: FutureBuilder(
        future: Future.wait([pos.syncQueue(), SyncService().isOnline]),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final queue = snap.data![0] as List<Map<String, dynamic>>;
          final online = snap.data![1] as bool;
          final pending = queue.where((q) => q['status'] == 'pending').length;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              RanCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Status koneksi: ${online ? 'Online' : 'Offline'}'),
                    Text(SyncService().configurationStatus),
                    Text('Antrean tertunda: $pending'),
                    if (_last.isNotEmpty) Text(_last),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _busy ? null : _sync,
                        child: Text(
                          _busy ? 'Menyinkronkan...' : 'Sinkronkan Sekarang',
                        ),
                      ),
                    ),
                    const Text(
                      'Transaksi offline disimpan lokal dan diantrekan dengan kunci idempotency, sehingga sinkronisasi ulang tidak membuat penjualan ganda.',
                      style: TextStyle(color: RanTheme.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Riwayat Sinkronisasi',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
              ),
              const SizedBox(height: 8),
              if (queue.isEmpty)
                EmptyState(
                  title: 'Antrean kosong',
                  hint:
                      'Penjualan baru akan muncul di sini sebelum tersinkron.',
                )
              else
                for (final q in queue)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: RanCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${q['entity']} : ${q['entity_id']}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            'Status: ${q['status']}, percobaan: ${q['attempts']}',
                          ),
                          if ((q['last_error'] as String?)?.isNotEmpty == true)
                            Text(
                              'Error: ${q['last_error']}',
                              style: const TextStyle(
                                color: Colors.red,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}
