import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/money.dart';
import '../../core/plain_text.dart';
import '../../core/receipt.dart';
import '../../data/repository.dart';
import '../../data/store.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets.dart';

/// Customer debts from credit sales: what is still owed, when
/// it is due, and the installments paid so far. Overdue is
/// computed from the due date, never stored.
class DebtsPage extends ConsumerStatefulWidget {
  final String lang;
  const DebtsPage({super.key, required this.lang});
  @override
  ConsumerState<DebtsPage> createState() => _DebtsPageState();
}

class _DebtsPageState extends ConsumerState<DebtsPage> {
  String _filter = 'all';

  void _refresh() => ref.read(refreshProvider.notifier).state++;

  String _statusText(Map<String, dynamic> debt, DateTime now) {
    if (debt['status'] == 'paid') return 'Lunas';
    if (isDebtOverdue(debt, now)) return 'Jatuh tempo';
    return 'Belum lunas';
  }

  Future<void> _detailDialog(
    Map<String, dynamic> debt,
    String code,
    String symbol,
  ) async {
    final repo = ref.read(repoProvider);
    final settings = await repo.allSettings();
    final methods = (settings['payment_methods'] ?? 'cash,qris,transfer,card')
        .split(',')
        .where((e) => e.isNotEmpty)
        .toList();
    if (!mounted) return;
    final payments = await repo.debtPayments(debt['id'] as String);
    if (!mounted) return;
    final remaining = debtRemaining(debt);
    final amountCtrl = TextEditingController(text: remaining.toString());
    var method = methods.isEmpty ? 'cash' : methods.first;
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(debt['customer_name'] as String? ?? 'Pelanggan'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Pesanan: ${debt['display_number'] ?? '-'}'),
                Text(
                  'Total hutang: ${formatMoney(intVal(debt['total_minor']), code, symbol)}',
                ),
                Text(
                  'Sudah dibayar: ${formatMoney(intVal(debt['paid_minor']), code, symbol)}',
                ),
                Text(
                  'Sisa: ${formatMoney(remaining, code, symbol)}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  'Jatuh tempo: ${formatDateText(DateTime.tryParse(debt['due_date'] as String? ?? '') ?? DateTime.now(), 'dd/mm/yyyy')}',
                ),
                const SizedBox(height: 12),
                const Text(
                  'Catat cicilan',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: amountCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Nominal cicilan',
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: method,
                  decoration: const InputDecoration(labelText: 'Metode'),
                  items: [
                    for (final m in methods)
                      DropdownMenuItem(
                        value: m,
                        child: Text(paymentMethodLabel(m)),
                      ),
                  ],
                  onChanged: (v) => setDlg(() => method = v ?? 'cash'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Catatan (opsional)',
                  ),
                ),
                if (payments.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'Riwayat cicilan',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  for (final p in payments)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        '${paymentMethodLabel(p['method'] as String)}: ${formatMoney(intVal(p['amount_minor']), code, symbol)}',
                      ),
                      subtitle: Text(
                        (p['note'] as String?)?.isNotEmpty == true
                            ? p['note'] as String
                            : formatDateText(
                                DateTime.tryParse(
                                      p['paid_at'] as String? ?? '',
                                    ) ??
                                    DateTime.now(),
                                'dd/mm/yyyy',
                              ),
                      ),
                    ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Tutup'),
            ),
            TextButton(
              onPressed: () {
                setDlg(() => amountCtrl.text = remaining.toString());
              },
              child: const Text('Lunasi'),
            ),
            ElevatedButton(
              onPressed: () async {
                final amount = parseIntInput(amountCtrl.text);
                try {
                  await repo.recordDebtPayment(
                    debt['id'] as String,
                    amountMinor: amount,
                    method: method,
                    note: noteCtrl.text.trim().isEmpty
                        ? null
                        : noteCtrl.text.trim(),
                  );
                } catch (e) {
                  if (ctx.mounted) showPlainMessage(ctx, e);
                  return;
                }
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: const Text('Simpan cicilan'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      _refresh();
      setState(() {});
      if (mounted) showPlainMessage(context, 'Cicilan tercatat.');
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(refreshProvider);
    final repo = ref.watch(repoProvider);
    final biz = ref.watch(businessProvider).value;
    final code = biz?['currency_code'] as String? ?? 'IDR';
    final symbol = biz?['currency_symbol'] as String? ?? 'Rp';
    final now = DateTime.now();
    return Scaffold(
      appBar: AppBar(title: const Text('Hutang Pelanggan')),
      body: FutureBuilder(
        future: repo.debtsWithCustomers(),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final all = snap.data!;
          final open = all.where((d) => d['status'] == 'open').toList();
          final totalRemaining = open.fold<int>(
            0,
            (sum, d) => sum + debtRemaining(d),
          );
          final overdueCount = open.where((d) => isDebtOverdue(d, now)).length;
          final shown = all.where((d) {
            switch (_filter) {
              case 'open':
                return d['status'] == 'open';
              case 'paid':
                return d['status'] == 'paid';
              case 'overdue':
                return d['status'] == 'open' && isDebtOverdue(d, now);
              default:
                return true;
            }
          }).toList();
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              RanCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Total sisa hutang: ${formatMoney(totalRemaining, code, symbol)}',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      '${open.length} hutang belum lunas, $overdueCount jatuh tempo.',
                      style: TextStyle(color: RanTheme.mutedOf(context)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  for (final (value, label) in [
                    ('all', 'Semua'),
                    ('open', 'Belum lunas'),
                    ('paid', 'Lunas'),
                    ('overdue', 'Jatuh tempo'),
                  ])
                    ChoiceChip(
                      label: Text(label),
                      selected: _filter == value,
                      selectedColor: RanTheme.accent,
                      labelStyle: TextStyle(
                        color: _filter == value
                            ? Colors.white
                            : RanTheme.inkOf(context),
                      ),
                      onSelected: (_) => setState(() => _filter = value),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              if (shown.isEmpty)
                EmptyState(
                  title: 'Belum ada hutang',
                  hint: _filter == 'all'
                      ? 'Hutang muncul di sini saat penjualan dibayar sebagian atau dicatat sebagai hutang di kasir.'
                      : 'Tidak ada hutang pada filter ini.',
                ),
              for (final debt in shown)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: RanCard(
                    onTap: () => _detailDialog(debt, code, symbol),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                debt['customer_name'] as String? ?? 'Pelanggan',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                'Pesanan: ${debt['display_number'] ?? '-'}',
                                style: TextStyle(
                                  color: RanTheme.mutedOf(context),
                                  fontSize: 12,
                                ),
                              ),
                              Text(
                                'Jatuh tempo: ${formatDateText(DateTime.tryParse(debt['due_date'] as String? ?? '') ?? now, 'dd/mm/yyyy')}',
                                style: TextStyle(
                                  color: RanTheme.mutedOf(context),
                                  fontSize: 12,
                                ),
                              ),
                              Text(
                                _statusText(debt, now),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: _statusText(debt, now) == 'Lunas'
                                      ? RanTheme.blue
                                      : RanTheme.dangerOf(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              'Sisa',
                              style: TextStyle(
                                color: RanTheme.mutedOf(context),
                                fontSize: 12,
                              ),
                            ),
                            MoneyText(
                              debtRemaining(debt),
                              code: code,
                              symbol: symbol,
                            ),
                          ],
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
