import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/money.dart';
import '../../data/store.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets.dart';

class PromosPage extends ConsumerStatefulWidget {
  const PromosPage({super.key});
  @override
  ConsumerState<PromosPage> createState() => _PromosPageState();
}

class _PromosPageState extends ConsumerState<PromosPage> {
  Future<void> _edit([Map<String, dynamic>? existing]) async {
    final codeCtrl = TextEditingController(
      text: existing?['code'] as String? ?? '',
    );
    final nameCtrl = TextEditingController(
      text: existing?['name'] as String? ?? '',
    );
    final valueCtrl = TextEditingController(
      text: existing == null ? '' : '${existing['value']}',
    );
    final minCtrl = TextEditingController(
      text: existing == null ? '0' : '${existing['min_purchase_minor']}',
    );
    final startsCtrl = TextEditingController(
      text: existing?['starts_at'] as String? ?? '',
    );
    final endsCtrl = TextEditingController(
      text: existing?['ends_at'] as String? ?? '',
    );
    final limitCtrl = TextEditingController(
      text: existing?['usage_limit'] == null
          ? ''
          : '${existing?['usage_limit']}',
    );
    var active = (existing?['is_active'] as int? ?? 1) == 1;
    var kind = existing?['kind'] as String? ?? 'percent';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(existing == null ? 'Promo Baru' : 'Edit Promo'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: codeCtrl,
                decoration: const InputDecoration(labelText: 'Kode promo'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Nama promo'),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: kind,
                decoration: const InputDecoration(labelText: 'Jenis'),
                items: const [
                  DropdownMenuItem(value: 'percent', child: Text('Persen')),
                  DropdownMenuItem(value: 'nominal', child: Text('Nominal')),
                  DropdownMenuItem(
                    value: 'bogo',
                    child: Text('Beli 1 gratis 1'),
                  ),
                ],
                onChanged: (v) => setDlg(() => kind = v ?? 'percent'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: valueCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: kind == 'percent'
                      ? 'Nilai persen'
                      : 'Nilai nominal (Rp)',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: minCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Minimal pembelian (Rp)',
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: startsCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Mulai (yyyy-mm-dd)',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: endsCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Berakhir (yyyy-mm-dd)',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: limitCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Batas pakai (kosong = tanpa batas)',
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Promo aktif'),
                value: active,
                onChanged: (v) => setDlg(() => active = v),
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
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || codeCtrl.text.trim().isEmpty) return;
    await ref.read(posProvider).upsertPromo({
      'id': existing?['id'] ?? newId(),
      'code': codeCtrl.text.trim().toUpperCase(),
      'name': nameCtrl.text.trim(),
      'kind': kind,
      'value': parseIntInput(valueCtrl.text),
      'min_purchase_minor': parseIntInput(minCtrl.text),
      'category_id': existing?['category_id'],
      'starts_at': startsCtrl.text.trim().isEmpty
          ? null
          : startsCtrl.text.trim(),
      'ends_at': endsCtrl.text.trim().isEmpty ? null : endsCtrl.text.trim(),
      'usage_limit': limitCtrl.text.trim().isEmpty
          ? null
          : parseIntInput(limitCtrl.text),
      'used_count': existing?['used_count'] ?? 0,
      'is_active': active ? 1 : 0,
    });
    ref.read(refreshProvider.notifier).state++;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(refreshProvider);
    final pos = ref.watch(posProvider);
    final biz = ref.watch(businessProvider).value;
    final code = biz?['currency_code'] as String? ?? 'IDR';
    final symbol = biz?['currency_symbol'] as String? ?? 'Rp';
    return Scaffold(
      appBar: AppBar(title: const Text('Diskon dan Promosi')),
      floatingActionButton: FloatingActionButton(
        backgroundColor: RanTheme.accent,
        onPressed: () => _edit(),
        child: const Icon(Icons.add, color: Colors.white),
      ),
      body: FutureBuilder(
        future: pos.promos(),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final list = snap.data!;
          if (list.isEmpty) {
            return EmptyState(
              title: 'Belum ada promo',
              hint:
                  'Buat kode promo persen atau nominal dengan minimal pembelian.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, i) {
              final p = list[i];
              return RanCard(
                onTap: () => _edit(p),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p['code'] as String,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          Text(p['name'] as String),
                          Text(
                            'Minimal: ${formatMoney(p['min_purchase_minor'] as int, code, symbol)}',
                            style: TextStyle(
                              color: RanTheme.mutedOf(context),
                              fontSize: 12,
                            ),
                          ),
                          Text(
                            'Terpakai: ${p['used_count']} kali',
                            style: TextStyle(
                              color: RanTheme.mutedOf(context),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      p['kind'] == 'percent'
                          ? '${p['value']}%'
                          : formatMoney(p['value'] as int, code, symbol),
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: RanTheme.inkOf(context),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        await pos.deletePromo(p['id'] as String);
                        ref.read(refreshProvider.notifier).state++;
                        setState(() {});
                      },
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
