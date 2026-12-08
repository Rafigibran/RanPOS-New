import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n.dart';
import '../../core/plain_text.dart';
import '../../core/money.dart';
import '../../data/store.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'order_detail.dart';

class TablesPage extends ConsumerStatefulWidget {
  final String lang;
  const TablesPage({super.key, required this.lang});
  @override
  ConsumerState<TablesPage> createState() => _TablesPageState();
}

class _TablesPageState extends ConsumerState<TablesPage> {
  String? _floorId;
  String tr(String k) => L.t(widget.lang, k);

  void _refresh() => ref.read(refreshProvider.notifier).state++;

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _floorDialog({Map<String, dynamic>? floor}) async {
    final nameCtrl = TextEditingController(
      text: floor?['name'] as String? ?? '',
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('addFloor')),
        content: TextField(
          controller: nameCtrl,
          decoration: InputDecoration(labelText: tr('floorName')),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr('cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('save')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final name = nameCtrl.text.trim();
    if (name.isEmpty) return;
    try {
      await ref.read(repoProvider).upsertFloor({
        'id': floor?['id'] ?? newId(),
        'name': name,
        'sort_order': floor?['sort_order'] ?? DateTime.now().millisecond,
      });
      _refresh();
      setState(() {});
    } catch (e) {
      _snack(cleanUserMessage(e));
    }
  }

  Future<void> _deleteFloor(Map<String, dynamic> floor) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(floor['name'] as String),
        content: Text(tr('deleteFloorConfirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr('cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('delete')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(repoProvider).deleteFloor(floor['id'] as String);
      if (_floorId == floor['id']) _floorId = null;
      _refresh();
      setState(() {});
    } catch (e) {
      _snack(tr('floorHasTables'));
    }
  }

  Future<void> _tableDialog({
    Map<String, dynamic>? table,
    required List<Map<String, dynamic>> floors,
    String? defaultFloorId,
  }) async {
    final labelCtrl = TextEditingController(
      text: table?['label'] as String? ?? '',
    );
    final capCtrl = TextEditingController(
      text: (table?['capacity'] as int? ?? 4).toString(),
    );
    var floorId =
        table?['floor_id'] as String? ??
        defaultFloorId ??
        (floors.isEmpty ? null : floors.first['id'] as String);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(table == null ? tr('addTable') : tr('editTable')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: labelCtrl,
                decoration: InputDecoration(labelText: tr('tableLabel')),
                autofocus: true,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: capCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: tr('capacity')),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey(floorId),
                initialValue: floorId,
                decoration: InputDecoration(labelText: tr('chooseFloor')),
                items: [
                  for (final f in floors)
                    DropdownMenuItem(
                      value: f['id'] as String,
                      child: Text(f['name'] as String),
                    ),
                ],
                onChanged: (v) => setDlg(() => floorId = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(tr('cancel')),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr('save')),
            ),
          ],
        ),
      ),
    );
    if (ok != true || floorId == null) return;
    final label = labelCtrl.text.trim();
    if (label.isEmpty) return;
    final cap = parseIntInput(capCtrl.text);
    try {
      await ref.read(repoProvider).upsertTable({
        'id': table?['id'] ?? newId(),
        'label': label,
        'capacity': cap > 0 ? cap : 4,
        'floor_id': floorId,
        'is_active': 1,
      });
      _refresh();
      setState(() {});
    } catch (e) {
      _snack(cleanUserMessage(e));
    }
  }

  Future<List<Map<String, dynamic>>> _upcomingFor(String tableId) async {
    final repo = ref.read(repoProvider);
    final all = await repo.reservationsForTable(tableId);
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    return all.where((r) {
      if (r['status'] == 'cancelled') return false;
      final at = DateTime.tryParse(r['reserved_at'] as String? ?? '');
      return at != null && !at.isBefore(startOfToday);
    }).toList();
  }

  Future<void> _reservationsDialog(Map<String, dynamic> table) async {
    var upcoming = await _upcomingFor(table['id'] as String);
    if (!mounted) return;
    final repo = ref.read(repoProvider);
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text('Reservasi ${table['label']}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (upcoming.isEmpty)
                  const Text('Belum ada reservasi mendatang.'),
                for (final r in upcoming)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(r['customer_name'] as String),
                    subtitle: Text(
                      '${formatDateText(DateTime.tryParse(r['reserved_at'] as String? ?? '') ?? DateTime.now(), 'dd/mm/yyyy')} '
                      '${formatClock(DateTime.tryParse(r['reserved_at'] as String? ?? '') ?? DateTime.now())} • '
                      '${r['party_size']} tamu • ${r['status'] == 'seated' ? 'Sudah duduk' : 'Dipesan'}',
                    ),
                    trailing: r['status'] == 'booked'
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TextButton(
                                onPressed: () async {
                                  await repo.updateReservationStatus(
                                    r['id'] as String,
                                    'seated',
                                  );
                                  upcoming = await _upcomingFor(
                                    table['id'] as String,
                                  );
                                  setDlg(() {});
                                },
                                child: const Text('Duduki'),
                              ),
                              TextButton(
                                onPressed: () async {
                                  final ok = await confirmAction(
                                    ctx,
                                    title: 'Batalkan reservasi?',
                                    message:
                                        'Reservasi ${r['customer_name']} akan dibatalkan.',
                                    confirmLabel: 'Ya, batalkan',
                                  );
                                  if (!ok) return;
                                  await repo.updateReservationStatus(
                                    r['id'] as String,
                                    'cancelled',
                                  );
                                  upcoming = await _upcomingFor(
                                    table['id'] as String,
                                  );
                                  setDlg(() {});
                                },
                                child: const Text('Batalkan'),
                              ),
                            ],
                          )
                        : null,
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('cancel')),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(ctx);
                final created = await _reservationFormDialog(table);
                if (created && mounted) {
                  await _reservationsDialog(table);
                }
              },
              child: const Text('Tambah reservasi'),
            ),
          ],
        ),
      ),
    );
    _refresh();
    setState(() {});
  }

  Future<bool> _reservationFormDialog(Map<String, dynamic> table) async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final partyCtrl = TextEditingController(
      text: '${table['capacity'] as int? ?? 4}',
    );
    final durationCtrl = TextEditingController(text: '120');
    final noteCtrl = TextEditingController();
    var date = DateTime.now();
    var time = TimeOfDay.now();
    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text('Reservasi ${table['label']}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Nama pelanggan',
                  ),
                  autofocus: true,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Telepon (opsional)',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: partyCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Jumlah tamu'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            firstDate: DateTime.now(),
                            lastDate: DateTime.now().add(
                              const Duration(days: 90),
                            ),
                            initialDate: date,
                          );
                          if (picked != null) setDlg(() => date = picked);
                        },
                        child: Text(formatDateText(date, 'dd/mm/yyyy')),
                      ),
                    ),
                    Expanded(
                      child: TextButton(
                        onPressed: () async {
                          final picked = await showTimePicker(
                            context: ctx,
                            initialTime: time,
                          );
                          if (picked != null) setDlg(() => time = picked);
                        },
                        child: Text(time.format(ctx)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: durationCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Durasi (menit)',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Catatan (opsional)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () async {
                try {
                  await ref
                      .read(repoProvider)
                      .createReservation(
                        tableId: table['id'] as String,
                        customerName: nameCtrl.text,
                        phone: phoneCtrl.text,
                        partySize: parseIntInput(partyCtrl.text),
                        reservedAt: DateTime(
                          date.year,
                          date.month,
                          date.day,
                          time.hour,
                          time.minute,
                        ),
                        durationMinutes: parseIntInput(durationCtrl.text),
                        note: noteCtrl.text,
                      );
                } catch (e) {
                  _snack(cleanUserMessage(e));
                  return;
                }
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
    if (created == true) {
      _snack('Reservasi tersimpan.');
      _refresh();
      setState(() {});
    }
    return created == true;
  }

  Future<void> _tableOptions(
    Map<String, dynamic> table,
    List<Map<String, dynamic>> floors,
    bool occupied,
  ) async {
    final repo = ref.read(repoProvider);
    final openOrder = occupied
        ? await repo.openOrderForTable(table['id'] as String)
        : null;
    if (!mounted) return;
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(table['label'] as String),
        content: Text('${table['capacity']} ${tr('guest')}'),
        actions: [
          if (openOrder != null) ...[
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'order'),
              child: const Text('Lihat pesanan'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'move'),
              child: const Text('Pindah meja'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'merge'),
              child: const Text('Gabung meja'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'split'),
              child: const Text('Pisah tagihan'),
            ),
          ],
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'reservasi'),
            child: const Text('Reservasi'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'edit'),
            child: Text(tr('edit')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'delete'),
            child: Text(
              tr('delete'),
              style: TextStyle(color: RanTheme.dangerOf(context)),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('cancel')),
          ),
        ],
      ),
    );
    if (choice == 'order' && openOrder != null) {
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => OrderDetailPage(
            lang: widget.lang,
            orderId: openOrder['id'] as String,
          ),
        ),
      );
      _refresh();
      setState(() {});
    } else if (choice == 'move' && openOrder != null) {
      await _moveOrder(table, openOrder);
    } else if (choice == 'merge' && openOrder != null) {
      await _mergeOrder(table, openOrder);
    } else if (choice == 'split' && openOrder != null) {
      await _splitOrder(openOrder);
    } else if (choice == 'reservasi') {
      await _reservationsDialog(table);
    } else if (choice == 'edit') {
      await _tableDialog(table: table, floors: floors);
    } else if (choice == 'delete') {
      if (occupied) {
        _snack(tr('tableOccupied'));
        return;
      }
      try {
        await ref.read(repoProvider).deleteTable(table['id'] as String);
        _refresh();
        setState(() {});
      } catch (e) {
        _snack(cleanUserMessage(e));
      }
    }
  }

  Future<void> _moveOrder(
    Map<String, dynamic> table,
    Map<String, dynamic> order,
  ) async {
    final repo = ref.read(repoProvider);
    final tables = await repo.tables();
    final occupied = await repo.occupiedTableIds();
    final free = tables
        .where((t) => t['id'] != table['id'] && !occupied.contains(t['id']))
        .toList();
    if (free.isEmpty) {
      _snack('Tidak ada meja kosong untuk pindah.');
      return;
    }
    String? targetId = free.first['id'] as String;
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Pindah meja'),
          content: DropdownButtonFormField<String>(
            initialValue: targetId,
            items: [
              for (final t in free)
                DropdownMenuItem(
                  value: t['id'] as String,
                  child: Text(t['label'] as String),
                ),
            ],
            onChanged: (v) => setDlg(() => targetId = v),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Pindah'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || targetId == null) return;
    try {
      await repo.moveOrderToTable(order['id'] as String, targetId);
      _snack('Pesanan dipindah ke meja tujuan.');
    } catch (e) {
      _snack(cleanUserMessage(e));
    }
    _refresh();
    setState(() {});
  }

  Future<void> _mergeOrder(
    Map<String, dynamic> table,
    Map<String, dynamic> order,
  ) async {
    final repo = ref.read(repoProvider);
    final tables = await repo.tables();
    final occupied = await repo.occupiedTableIds();
    final others = <Map<String, dynamic>>[];
    for (final t in tables) {
      if (t['id'] == table['id'] || !occupied.contains(t['id'])) continue;
      final other = await repo.openOrderForTable(t['id'] as String);
      if (other != null) {
        others.add({'table': t, 'order': other});
      }
    }
    if (others.isEmpty) {
      _snack('Tidak ada meja lain yang sedang dipakai.');
      return;
    }
    Map<String, dynamic>? picked = others.first;
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Gabung meja'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Pesanan meja lain akan digabung ke meja ini.'),
              const SizedBox(height: 8),
              DropdownButtonFormField<Map<String, dynamic>>(
                initialValue: picked,
                items: [
                  for (final o in others)
                    DropdownMenuItem(
                      value: o,
                      child: Text(
                        (o['table'] as Map<String, dynamic>)['label'] as String,
                      ),
                    ),
                ],
                onChanged: (v) => setDlg(() => picked = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Gabung'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || picked == null) return;
    try {
      await repo.mergeOrders(
        (picked!['order'] as Map<String, dynamic>)['id'] as String,
        order['id'] as String,
      );
      _snack('Meja berhasil digabung.');
    } catch (e) {
      _snack(cleanUserMessage(e));
    }
    _refresh();
    setState(() {});
  }

  Future<void> _splitOrder(Map<String, dynamic> order) async {
    final repo = ref.read(repoProvider);
    final items = await repo.orderItems(order['id'] as String);
    if (!mounted) return;
    final selected = <String>{};
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Pisah tagihan'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Pilih item yang dipisah ke tagihan baru.'),
                for (final item in items)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${item['quantity']}x ${item['item_name']}'),
                    value: selected.contains(item['id'] as String),
                    onChanged: (v) => setDlg(() {
                      if (v == true) {
                        selected.add(item['id'] as String);
                      } else {
                        selected.remove(item['id'] as String);
                      }
                    }),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Pisah'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || selected.isEmpty) return;
    try {
      await repo.splitOrder(order['id'] as String, selected.toList());
      _snack('Tagihan berhasil dipisah.');
    } catch (e) {
      _snack(cleanUserMessage(e));
    }
    _refresh();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(refreshProvider);
    final repo = ref.watch(repoProvider);
    return FutureBuilder(
      future: Future.wait([
        repo.floors(),
        repo.tables(),
        repo.occupiedTableIds(),
        repo.todaysReservations(),
      ]),
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final floors = snap.data![0] as List<Map<String, dynamic>>;
        final tables = snap.data![1] as List<Map<String, dynamic>>;
        final occupied = snap.data![2] as Set<String>;
        final todays = snap.data![3] as List<Map<String, dynamic>>;
        final reservedIds = {for (final r in todays) r['table_id'] as String};
        final floorIds = floors.map((f) => f['id'] as String).toSet();
        final floor = (_floorId != null && floorIds.contains(_floorId))
            ? _floorId
            : (floors.isEmpty ? null : floors.first['id'] as String);
        final shown = tables.where((t) => t['floor_id'] == floor).toList();
        return Column(
          children: [
            const SizedBox(height: 12),
            if (floors.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: EmptyState(
                  title: tr('noTables'),
                  hint: tr('noTablesHint'),
                ),
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    for (final f in floors)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: GestureDetector(
                          onLongPress: () => _deleteFloor(f),
                          child: ChoiceChip(
                            label: Text(f['name'] as String),
                            selected: floor == f['id'],
                            selectedColor: RanTheme.accent,
                            labelStyle: TextStyle(
                              color: floor == f['id']
                                  ? Colors.white
                                  : RanTheme.inkOf(context),
                            ),
                            onSelected: (_) =>
                                setState(() => _floorId = f['id'] as String),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _floorDialog(),
                      icon: const Icon(Icons.layers_outlined, size: 18),
                      label: Text(tr('addFloor')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: floors.isEmpty
                          ? null
                          : () => _tableDialog(
                              floors: floors,
                              defaultFloorId: floor,
                            ),
                      icon: const Icon(Icons.add, size: 18),
                      label: Text(tr('addTable')),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: RanCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _legend(RanTheme.blue, tr('available')),
                    _legend(RanTheme.accent, tr('occupied')),
                    _legend(RanTheme.warningOf(context), tr('reserved')),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: shown.isEmpty
                  ? EmptyState(title: tr('noTables'), hint: tr('noTablesHint'))
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final w = constraints.maxWidth;
                        final count = w < 380 ? 3 : (w < 640 ? 4 : 6);
                        return GridView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: count,
                                crossAxisSpacing: 12,
                                mainAxisSpacing: 12,
                                childAspectRatio: 0.78,
                              ),
                          itemCount: shown.length,
                          itemBuilder: (context, i) {
                            final t = shown[i];
                            final occ = occupied.contains(t['id']);
                            final reserved =
                                !occ && reservedIds.contains(t['id']);
                            return RanCard(
                              onTap: () => _tableOptions(t, floors, occ),
                              padding: const EdgeInsets.all(10),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.table_restaurant,
                                    color: occ
                                        ? RanTheme.accent
                                        : (reserved
                                              ? RanTheme.warningOf(context)
                                              : RanTheme.blue),
                                    size: 26,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    t['label'] as String,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    occ
                                        ? tr('occupied')
                                        : (reserved
                                              ? tr('reserved')
                                              : tr('available')),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: occ
                                          ? RanTheme.accent
                                          : (reserved
                                                ? RanTheme.warningOf(context)
                                                : RanTheme.blue),
                                    ),
                                  ),
                                  Text(
                                    '${t['capacity']} ${tr('guest')}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: RanTheme.mutedOf(context),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _legend(Color c, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: c, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12),
          ),
        ),
      ],
    );
  }
}
