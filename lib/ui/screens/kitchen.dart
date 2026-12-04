import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets.dart';

/// Kitchen display: new, preparing, ready, done. Tapping a card
/// moves the order one step forward. Ready orders can be shared
/// as a kitchen ticket through WhatsApp or any share target.
class KitchenPage extends ConsumerStatefulWidget {
  const KitchenPage({super.key});
  @override
  ConsumerState<KitchenPage> createState() => _KitchenPageState();
}

const _kitchenStages = ['new', 'preparing', 'ready', 'done'];

String _stageLabel(String s) => switch (s) {
  'new' => 'Baru',
  'preparing' => 'Diproses',
  'ready' => 'Siap',
  _ => 'Selesai',
};

String _nextStage(String s) {
  final i = _kitchenStages.indexOf(s);
  if (i < 0 || i >= _kitchenStages.length - 1) return s;
  return _kitchenStages[i + 1];
}

class _KitchenPageState extends ConsumerState<KitchenPage> {
  String _filter = 'all';

  Future<void> _advance(
    BuildContext context,
    Map<String, dynamic> order,
  ) async {
    final next = _nextStage(order['kitchen_status'] as String? ?? 'new');
    await ref.read(repoProvider).setKitchenStatus(order['id'] as String, next);
    ref.read(refreshProvider.notifier).state++;
    if (context.mounted && next == 'ready') {
      showPlainMessage(context, 'Pesanan ${order['display_number']} siap.');
    }
  }

  Future<void> _shareTicket(Map<String, dynamic> order) async {
    final items = await ref
        .read(repoProvider)
        .orderItems(order['id'] as String);
    final buf = StringBuffer();
    buf.writeln('TIKET DAPUR ${order['display_number']}');
    buf.writeln('Meja: ${order['table_name'] ?? '-'}');
    buf.writeln('Tipe: ${order['order_type']}');
    for (final item in items) {
      buf.write('${item['quantity']}x ${item['item_name']}');
      final note = item['note'] as String?;
      if (note != null && note.isNotEmpty) buf.write(' ($note)');
      buf.writeln();
    }
    await SharePlus.instance.share(
      ShareParams(text: buf.toString(), title: 'Tiket dapur'),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(refreshProvider);
    final repo = ref.watch(repoProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Dapur')),
      body: FutureBuilder(
        future: repo.orders(),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final all = snap.data!
              .where(
                (o) =>
                    (o['order_status'] as String) != 'cancelled' &&
                    (o['order_status'] as String) != 'completed',
              )
              .toList();
          final shown = _filter == 'all'
              ? all
              : all
                    .where(
                      (o) =>
                          (o['kitchen_status'] as String? ?? 'new') == _filter,
                    )
                    .toList();
          return Column(
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Row(
                  children: [
                    for (final f in ['all', ..._kitchenStages])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(f == 'all' ? 'Semua' : _stageLabel(f)),
                          selected: _filter == f,
                          onSelected: (_) => setState(() => _filter = f),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: shown.isEmpty
                    ? const EmptyState(
                        title: 'Tidak ada pesanan di dapur',
                        hint: 'Pesanan baru dari kasir akan muncul di sini.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: shown.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          final order = shown[i];
                          final stage =
                              order['kitchen_status'] as String? ?? 'new';
                          final isLast = stage == 'done';
                          return RanCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${order['display_number']}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 16,
                                        ),
                                      ),
                                    ),
                                    StatusChip(
                                      label: _stageLabel(stage),
                                      color: stage == 'ready'
                                          ? RanTheme.green
                                          : RanTheme.amber,
                                      icon: Icons.soup_kitchen,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Meja: ${order['table_name'] ?? '-'}  •  ${order['order_type']}',
                                  style: TextStyle(
                                    color: RanTheme.mutedOf(context),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        onPressed: () => _shareTicket(order),
                                        icon: const Icon(Icons.share),
                                        label: const Text('Tiket dapur'),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: ElevatedButton(
                                        onPressed: isLast
                                            ? null
                                            : () => _advance(context, order),
                                        child: Text(
                                          'Jadi ${_stageLabel(_nextStage(stage))}',
                                        ),
                                      ),
                                    ),
                                  ],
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
