import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/plain_text.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets.dart';

/// Owner-visible activity and login history: who did what, and
/// when. Login failures are listed too, so a locked account can
/// be understood without technical detail.
class ActivityLogPage extends ConsumerStatefulWidget {
  const ActivityLogPage({super.key});
  @override
  ConsumerState<ActivityLogPage> createState() => _ActivityLogPageState();
}

class _ActivityLogPageState extends ConsumerState<ActivityLogPage> {
  bool _showLogins = false;

  @override
  Widget build(BuildContext context) {
    ref.watch(refreshProvider);
    final pos = ref.watch(posProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Riwayat Aktivitas')),
      body: FutureBuilder(
        future: Future.wait([pos.activityLog(), pos.loginHistory()]),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final log = snap.data![0];
          final logins = snap.data![1];
          final shown = _showLogins ? logins : log;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                      value: false,
                      label: Text('Aktivitas penting'),
                    ),
                    ButtonSegment(value: true, label: Text('Riwayat masuk')),
                  ],
                  selected: {_showLogins},
                  onSelectionChanged: (v) =>
                      setState(() => _showLogins = v.first),
                ),
              ),
              Expanded(
                child: shown.isEmpty
                    ? EmptyState(
                        title: _showLogins
                            ? 'Belum ada riwayat masuk'
                            : 'Belum ada aktivitas',
                        hint: _showLogins
                            ? 'Setiap percobaan masuk akan tercatat di sini.'
                            : 'Aktivitas penting seperti masuk, ganti paket, dan retur akan tercatat di sini.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: shown.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          final row = shown[i];
                          final created = DateTime.tryParse(
                            row['created_at'] as String? ?? '',
                          );
                          final when = created == null
                              ? ''
                              : '${formatDateText(created, 'dd/mm/yyyy')} ${formatClock(created)}';
                          if (_showLogins) {
                            final ok = row['success'] == 1;
                            return RanCard(
                              child: Row(
                                children: [
                                  Icon(
                                    ok ? Icons.check_circle : Icons.cancel,
                                    color: ok
                                        ? RanTheme.successOf(context)
                                        : RanTheme.dangerOf(context),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          ok
                                              ? 'Masuk berhasil: ${row['identifier']}'
                                              : 'Masuk gagal: ${row['identifier']}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        Text(
                                          when,
                                          style: TextStyle(
                                            color: RanTheme.mutedOf(context),
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }
                          return RanCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${row['action']}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  '${row['actor_name']} (${row['actor_role']})',
                                ),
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
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
