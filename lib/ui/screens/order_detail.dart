import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/l10n.dart';
import '../../core/permissions.dart';
import '../../core/plain_text.dart';
import '../../core/money.dart';
import '../../data/repository.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'menu_picker.dart';
import 'receipt.dart';

class OrderDetailPage extends ConsumerStatefulWidget {
  final String lang;
  final String orderId;
  const OrderDetailPage({super.key, required this.lang, required this.orderId});
  @override
  ConsumerState<OrderDetailPage> createState() => _OrderDetailPageState();
}

class _OrderDetailPageState extends ConsumerState<OrderDetailPage> {
  String tr(String k) => L.t(widget.lang, k);

  Future<void> _pay(
    Map<String, dynamic> order,
    String code,
    String symbol,
  ) async {
    var method = 'cash';
    final messenger = ScaffoldMessenger.of(context);
    final amountCtrl = TextEditingController(
      text: ((order['total_minor'] as int) / (isZeroDecimal(code) ? 1 : 100))
          .toString(),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('confirmPay')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${tr('total')}: ${formatMoney(order['total_minor'] as int, code, symbol)}',
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: method,
              items: [
                DropdownMenuItem(value: 'cash', child: Text(tr('cash'))),
                DropdownMenuItem(value: 'card', child: Text(tr('card'))),
              ],
              onChanged: (v) => method = v ?? 'cash',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(labelText: tr('amountPaid')),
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
            child: Text(tr('payBills')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final parsed = parseAmountInput(amountCtrl.text);
    final minor = isZeroDecimal(code) ? parsed.round() : (parsed * 100).round();
    if (minor <= 0) {
      messenger.showSnackBar(SnackBar(content: Text(tr('invalidAmount'))));
      return;
    }
    try {
      await ref.read(repoProvider).recordPayment(widget.orderId, method, minor);
      if (!mounted) return;
      final change = calcChange(
        paid: minor,
        total: order['total_minor'] as int,
      );
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            change > 0
                ? '${tr('change')}: ${formatMoney(change, code, symbol)}'
                : tr('paid'),
          ),
        ),
      );
      ref.read(refreshProvider.notifier).state++;
      setState(() {});
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(cleanUserMessage(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(refreshProvider);
    final repo = ref.watch(repoProvider);
    final biz = ref.watch(businessProvider).value;
    final code = biz?['currency_code'] as String? ?? 'USD';
    final symbol = biz?['currency_symbol'] as String? ?? '\$';
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('detailOrder')),
        actions: [
          IconButton(
            icon: const Icon(Icons.receipt_long_outlined),
            tooltip: tr('receipt'),
            onPressed: () async {
              final r = ref.read(repoProvider);
              final b = ref.read(businessProvider).value;
              final o = await r.orderById(widget.orderId);
              if (o == null || !context.mounted) return;
              final it = await r.orderItems(widget.orderId);
              final pay = await r.paymentsFor(widget.orderId);
              if (!context.mounted) return;
              final debt = await r.debtForOrder(widget.orderId);
              final remaining = debt == null || debt['status'] != 'open'
                  ? 0
                  : debtRemaining(debt);
              if (!context.mounted) return;
              final settings = await r.allSettings();
              if (!context.mounted) return;
              await showReceiptDialog(
                context,
                lang: widget.lang,
                order: o,
                items: it,
                payments: pay,
                biz: b,
                code: code,
                symbol: symbol,
                dateFormat: settings['date_format'] ?? 'dd/mm/yyyy',
                numberFormat: settings['number_format'] ?? 'id',
                debtRemaining: remaining,
              );
            },
          ),
        ],
      ),
      body: FutureBuilder(
        future: Future.wait([
          repo.orderById(widget.orderId),
          repo.orderItems(widget.orderId),
          repo.customers(),
          repo.tables(),
          repo.paymentsFor(widget.orderId),
        ]),
        builder: (context, snap) {
          if (!snap.hasData || snap.data![0] == null) {
            return const Center(child: CircularProgressIndicator());
          }
          final order = snap.data![0] as Map<String, dynamic>;
          final items = snap.data![1] as List<Map<String, dynamic>>;
          final customers = snap.data![2] as List<Map<String, dynamic>>;
          final tables = snap.data![3] as List<Map<String, dynamic>>;
          final payments = snap.data![4] as List<Map<String, dynamic>>;
          final cust = customers
              .where((c) => c['id'] == order['customer_id'])
              .toList();
          final table = tables
              .where((t) => t['id'] == order['table_id'])
              .toList();
          final paid = payments
              .where((p) => p['status'] == 'confirmed')
              .fold<int>(0, (s, p) => s + (p['amount_minor'] as int));
          final remaining = (order['total_minor'] as int) - paid;
          final editable =
              order['order_status'] != 'completed' &&
              order['order_status'] != 'cancelled';
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RanCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFE8E0),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Center(
                              child: Text(
                                table.isEmpty
                                    ? 'T'
                                    : table.first['label'] as String,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: RanTheme.accent,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              order['display_number'] as String,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Padding(
                        padding: const EdgeInsets.only(left: 60),
                        child: Text(
                          '${(order['order_type'] as String) == 'dine_in' ? tr('dineIn') : tr('takeaway')} · ${order['guest_count']} ${tr('guest')}',
                          style: TextStyle(
                            color: RanTheme.mutedOf(context),
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      OrderStatusChips(
                        lang: widget.lang,
                        order: order,
                        alignment: WrapAlignment.start,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  tr('customerInfo'),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                RanCard(
                  child: Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: RanTheme.accent,
                        child: Text(
                          initials(
                            cust.isEmpty
                                ? tr('walkIn')
                                : cust.first['name'] as String,
                          ),
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          cust.isEmpty
                              ? tr('walkIn')
                              : cust.first['name'] as String,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  tr('transactionDetails'),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                RanCard(
                  child: Column(
                    children: [
                      for (final it in items)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  it['item_name'] as String,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Text('x${it['quantity']}  '),
                              MoneyText(
                                (it['price_minor'] as int) *
                                    (it['quantity'] as int),
                                code: code,
                                symbol: symbol,
                              ),
                            ],
                          ),
                        ),
                      const Divider(),
                      _row(
                        tr('items'),
                        '${items.fold<int>(0, (s, i) => s + (i['quantity'] as int))}',
                      ),
                      _row(
                        tr('subtotal'),
                        formatMoney(
                          order['subtotal_minor'] as int,
                          code,
                          symbol,
                        ),
                      ),
                      _row(
                        tr('tax'),
                        formatMoney(order['tax_minor'] as int, code, symbol),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            tr('total'),
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          MoneyText(
                            order['total_minor'] as int,
                            code: code,
                            symbol: symbol,
                          ),
                        ],
                      ),
                      if (remaining > 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(tr('unpaid')),
                              MoneyText(remaining, code: code, symbol: symbol),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (editable)
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showMenuPicker(
                          context,
                          lang: widget.lang,
                        );
                        if (picked != null) {
                          try {
                            await repo.addItemToOrder(
                              widget.orderId,
                              picked.$1,
                              picked.$2,
                            );
                            ref.read(refreshProvider.notifier).state++;
                            setState(() {});
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(cleanUserMessage(e))),
                              );
                            }
                          }
                        }
                      },
                      icon: const Icon(Icons.add),
                      label: Text('+ ${tr('addItem')}'),
                    ),
                  ),
                const SizedBox(height: 12),
                if (editable)
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final stages = ['new', 'preparing', 'ready', 'done'];
                        final labels = {
                          'new': 'Baru',
                          'preparing': 'Diproses',
                          'ready': 'Siap',
                          'done': 'Selesai',
                        };
                        final current =
                            (order['kitchen_status'] as String?) ?? 'new';
                        final next =
                            stages[(stages.indexOf(current) + 1).clamp(
                              0,
                              stages.length - 1,
                            )];
                        await repo.setKitchenStatus(widget.orderId, next);
                        ref.read(refreshProvider.notifier).state++;
                        setState(() {});
                        if (context.mounted) {
                          showPlainMessage(
                            context,
                            'Status dapur: ${labels[next]}.',
                          );
                        }
                      },
                      icon: const Icon(Icons.soup_kitchen),
                      label: Text(
                        'Status dapur: ${{'new': 'Baru', 'preparing': 'Diproses', 'ready': 'Siap', 'done': 'Selesai'}[(order['kitchen_status'] as String?) ?? 'new']} (ketuk untuk lanjut)',
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                if (editable && order['order_status'] == 'in_progress')
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () async {
                        await repo.updateOrderStatus(widget.orderId, 'ready');
                        ref.read(refreshProvider.notifier).state++;
                        setState(() {});
                      },
                      child: Text(tr('markReady')),
                    ),
                  ),
                if (editable && order['order_status'] == 'ready')
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () async {
                        await repo.updateOrderStatus(
                          widget.orderId,
                          'completed',
                        );
                        ref.read(refreshProvider.notifier).state++;
                        setState(() {});
                      },
                      child: Text(tr('markCompleted')),
                    ),
                  ),
                const SizedBox(height: 12),
                if ((order['payment_status'] == 'unpaid' ||
                        order['payment_status'] == 'partially_paid') &&
                    order['order_status'] != 'cancelled')
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () => _pay(order, code, symbol),
                      icon: const Icon(Icons.payment),
                      label: Text(tr('payBills')),
                    ),
                  ),
                const SizedBox(height: 12),
                if (editable)
                  SizedBox(
                    width: double.infinity,
                    child: TextButton(
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        final hasPaid = payments.any(
                          (p) => p['status'] == 'confirmed',
                        );
                        final session = ref.read(currentSessionProvider);
                        if (session == null ||
                            !Permissions.canApproveDiscount(session.role)) {
                          final approver = await askApproval(
                            context,
                            'Membatalkan transaksi ini butuh persetujuan PIN Owner atau Manager.',
                          );
                          if (approver == null) return;
                        }
                        if (!context.mounted) return;
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: Text(tr('cancelled')),
                            content: Text(
                              hasPaid
                                  ? tr('cancelPaidConfirm')
                                  : '${tr('cancelled')}?',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: Text(tr('cancel')),
                              ),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.red,
                                ),
                                onPressed: () => Navigator.pop(ctx, true),
                                child: Text(tr('cancelled')),
                              ),
                            ],
                          ),
                        );
                        if (ok != true) return;
                        try {
                          await repo.updateOrderStatus(
                            widget.orderId,
                            'cancelled',
                            reason: 'cancelled_by_staff',
                          );
                          ref.read(refreshProvider.notifier).state++;
                          if (!mounted) return;
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text(
                                hasPaid
                                    ? tr('paymentsRefunded')
                                    : tr('cancelled'),
                              ),
                            ),
                          );
                          setState(() {});
                        } catch (e) {
                          if (!mounted) return;
                          messenger.showSnackBar(
                            SnackBar(content: Text(cleanUserMessage(e))),
                          );
                        }
                      },
                      child: Text(
                        tr('cancelled'),
                        style: TextStyle(color: RanTheme.dangerOf(context)),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [Text(label), Text(value)],
      ),
    );
  }
}
