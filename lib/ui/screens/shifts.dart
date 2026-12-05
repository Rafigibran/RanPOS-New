import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/money.dart';
import '../../core/plain_text.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets.dart';

class ShiftsPage extends ConsumerStatefulWidget {
  const ShiftsPage({super.key});
  @override
  ConsumerState<ShiftsPage> createState() => _ShiftsPageState();
}

class _ShiftsPageState extends ConsumerState<ShiftsPage> {
  Future<void> _open() async {
    final name = TextEditingController(
      text: ref.read(staffSessionProvider)?['name'] ?? 'Admin',
    );
    final cash = TextEditingController(text: '0');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Buka Shift'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Nama kasir'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: cash,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Modal kas awal (Rp)',
              ),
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
            child: const Text('Buka'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref
          .read(posProvider)
          .startShift(
            cashierName: name.text.trim(),
            openingCash: parseIntInput(cash.text),
          );
      ref.read(refreshProvider.notifier).state++;
      setState(() {});
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(cleanUserMessage(e))));
      }
    }
  }

  Future<void> _cashMove(String? shiftId, String kind) async {
    final amount = TextEditingController();
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(kind == 'in' ? 'Uang Masuk' : 'Uang Keluar'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amount,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Jumlah (Rp)'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: reason,
              decoration: const InputDecoration(labelText: 'Alasan'),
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
    );
    if (ok != true) return;
    await ref
        .read(posProvider)
        .addCashMovement(
          shiftId: shiftId,
          kind: kind,
          amount: parseIntInput(amount.text),
          reason: reason.text.trim(),
        );
    ref.read(refreshProvider.notifier).state++;
    setState(() {});
  }

  Future<void> _close(
    Map<String, dynamic> shift,
    String code,
    String symbol,
  ) async {
    final counted = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tutup Shift'),
        content: TextField(
          controller: counted,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Uang tunai aktual (Rp)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final result = await ref
        .read(posProvider)
        .closeShift(
          shiftId: shift['id'] as String,
          countedCash: parseIntInput(counted.text),
        );
    ref.read(refreshProvider.notifier).state++;
    setState(() {});
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Selisih kas: ${formatMoney(result['difference'] as int, code, symbol)}. Shift terkunci.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(refreshProvider);
    final pos = ref.watch(posProvider);
    final biz = ref.watch(businessProvider).value;
    final code = biz?['currency_code'] as String? ?? 'IDR';
    final symbol = biz?['currency_symbol'] as String? ?? 'Rp';
    return Scaffold(
      appBar: AppBar(title: const Text('Shift dan Kas')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: RanTheme.accent,
        onPressed: _open,
        icon: const Icon(Icons.play_arrow, color: Colors.white),
        label: const Text('Buka Shift', style: TextStyle(color: Colors.white)),
      ),
      body: FutureBuilder(
        future: Future.wait([pos.openShift(), pos.shiftHistory()]),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final open = snap.data![0] as Map<String, dynamic>?;
          final history = snap.data![1] as List<Map<String, dynamic>>;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (open != null)
                RanCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Shift Terbuka',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 17,
                        ),
                      ),
                      Text('Kasir: ${open['cashier_name']}'),
                      Text('Dibuka: ${open['opened_at']}'),
                      Text(
                        'Modal awal: ${formatMoney(open['opening_cash_minor'] as int, code, symbol)}',
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () =>
                                  _cashMove(open['id'] as String, 'in'),
                              child: const Text('Uang Masuk'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () =>
                                  _cashMove(open['id'] as String, 'out'),
                              child: const Text('Uang Keluar'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () => _close(open, code, symbol),
                          child: const Text('Tutup Shift'),
                        ),
                      ),
                    ],
                  ),
                )
              else
                RanCard(
                  child: const Text(
                    'Tidak ada shift terbuka. Buka shift untuk mulai mencatat kas.',
                  ),
                ),
              const SizedBox(height: 16),
              const Text(
                'Riwayat Shift',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
              ),
              const SizedBox(height: 8),
              for (final s in history)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: RanCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${s['cashier_name']}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            StatusChip(
                              label: s['status'] == 'open'
                                  ? 'Terbuka'
                                  : 'Terkunci',
                              color: s['status'] == 'open'
                                  ? RanTheme.amber
                                  : RanTheme.green,
                              icon: Icons.lock,
                            ),
                          ],
                        ),
                        Text(
                          'Modal: ${formatMoney(s['opening_cash_minor'] as int, code, symbol)}',
                        ),
                        if (s['expected_cash_minor'] != null)
                          Text(
                            'Kas sistem: ${formatMoney(s['expected_cash_minor'] as int, code, symbol)}',
                          ),
                        if (s['difference_minor'] != null)
                          Text(
                            'Selisih: ${formatMoney(s['difference_minor'] as int, code, symbol)}',
                            style: TextStyle(
                              color: (s['difference_minor'] as int) == 0
                                  ? RanTheme.successOf(context)
                                  : RanTheme.dangerOf(context),
                              fontWeight: FontWeight.w700,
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
