import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/plain_text.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets.dart';

/// Owner-visible activity history: who did what, and when.
/// There is no login, so there is no login history: only
/// business activity is listed.
class ActivityLogPage extends ConsumerStatefulWidget {
  const ActivityLogPage({super.key});
  @override
  ConsumerState<ActivityLogPage> createState() => _ActivityLogPageState();
}

class _ActivityLogPageState extends ConsumerState<ActivityLogPage> {
  @override
  Widget build(BuildContext context) {
    ref.watch(refreshProvider);
    final pos = ref.watch(posProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Riwayat Aktivitas')),
      body: FutureBuilder(
        future: pos.activityLog(),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final log = snap.data!;
          return log.isEmpty
              ? const EmptyState(
                  title: 'Belum ada aktivitas',
                  hint:
                      'Aktivitas penting seperti penjualan, retur, dan perubahan stok akan tercatat di sini.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: log.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final row = log[i];
                    final created = DateTime.tryParse(
                      row['created_at'] as String? ?? '',
                    );
                    final when = created == null
                        ? ''
                        : '${formatDateText(created, 'dd/mm/yyyy')} ${formatClock(created)}';
                    return RanCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${row['action']}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text('${row['actor_name']} (${row['actor_role']})'),
                          if ((row['detail'] as String? ?? '').isNotEmpty)
                            Text(row['detail'] as String),
                          Text(
                            when,
                            style: TextStyle(
                              color: RanTheme.mutedOf(context),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                );
        },
      ),
    );
  }
}
