import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/cart.dart';
import '../../core/l10n.dart';
import '../../core/money.dart';
import '../../core/permissions.dart';
import '../../core/plans.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'barcode_scan.dart';

class PosPage extends ConsumerStatefulWidget {
  final String lang;
  const PosPage({super.key, required this.lang});
  @override
  ConsumerState<PosPage> createState() => _PosPageState();
}

class _PosPageState extends ConsumerState<PosPage> {
  String _query = '';
  String? _catId;
  bool _grid = true;
  final Map<String, CartLine> _cart = {};
  final Map<String, Map<String, dynamic>> _meta = {};
  String? _customerId;
  String _note = '';
  int _discountPercent = 0;
  int _discountMinor = 0;
  String _approver = '';
  String tr(String k) => L.t(widget.lang, k);

  StaffRole get _role {
    final s = ref.read(staffSessionProvider);
    return roleFromName(s?['role']);
  }

  SaleTotals _totals(
    int taxPercent,
    bool taxInclusive,
    int servicePercent, [
    int roundingStep = 1,
  ]) {
    return calcSaleTotals(
      lines: _cart.values.toList(),
      transactionDiscountPercent: _discountPercent,
      transactionDiscountMinor: _discountMinor,
      taxPercent: taxPercent,
      taxInclusive: taxInclusive,
      servicePercent: servicePercent,
      roundingStep: roundingStep,
    );
  }

  Future<void> _scan() async {
    final code = await Navigator.of(
      context,
    ).push<String>(MaterialPageRoute(builder: (_) => const BarcodeScanPage()));
    if (code == null || code.isEmpty || !mounted) return;
    setState(() => _query = code);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Barcode: $code')));
  }

  Future<void> _hold() async {
    if (_cart.isEmpty) return;
    final payload = jsonEncode([
      for (final l in _cart.values)
        {
          'id': l.itemId,
          'name': l.name,
          'price_minor': l.unitPriceMinor,
          'qty': l.qty,
          'line_discount_minor': l.lineDiscountMinor,
        },
    ]);
    await ref
        .read(posProvider)
        .holdSale(payload, customerId: _customerId, note: _note);
    setState(() {
      _cart.clear();
      _meta.clear();
    });
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Transaksi ditahan.')));
    }
  }

  Future<void> _showHeld() async {
    final held = await ref.read(posProvider).heldSales();
    if (!mounted) return;
    final picked = await showDialog<Map<String, dynamic>?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Transaksi ditahan'),
        content: SizedBox(
          width: double.maxFinite,
          child: held.isEmpty
              ? const Text('Tidak ada transaksi yang ditahan.')
              : ListView(
                  shrinkWrap: true,
                  children: [
                    for (final h in held)
                      ListTile(
                        title: Text(h['created_at'] as String),
                        subtitle: Text(h['note'] as String),
                        onTap: () => Navigator.pop(ctx, h),
                      ),
                  ],
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
    if (picked == null) return;
    final raw = jsonDecode(picked['cart_json'] as String) as List;
    final items = await ref.read(repoProvider).menuItems();
    final byId = {for (final i in items) i['id'] as String: i};
    setState(() {
      _cart.clear();
      _meta.clear();
      for (final r in raw) {
        final m = r as Map<String, dynamic>;
        final item = byId[m['id'] as String];
        if (item == null) continue;
        _cart[m['id'] as String] = CartLine(
          itemId: m['id'] as String,
          name: m['name'] as String,
          unitPriceMinor: m['price_minor'] as int,
          costMinor: item['cost_minor'] as int? ?? 0,
          qty: m['qty'] as int,
          lineDiscountMinor: m['line_discount_minor'] as int? ?? 0,
        );
        _meta[m['id'] as String] = item;
      }
      _customerId = picked['customer_id'] as String?;
    });
    await ref.read(posProvider).removeHeld(picked['id'] as String);
  }

  Future<void> _discountDialog() async {
    final pct = TextEditingController(text: '$_discountPercent');
    final nominal = TextEditingController(text: '$_discountMinor');
    final approver = TextEditingController(text: _approver);
    final needsApproval =
        !Permissions.canApproveDiscount(_role) &&
        (_discountPercent > 0 || _discountMinor > 0);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Diskon transaksi'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: pct,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Persen (0-100)'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: nominal,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Nominal (Rp)'),
            ),
            if (!Permissions.canApproveDiscount(_role)) ...[
              const SizedBox(height: 12),
              TextField(
                controller: approver,
                decoration: const InputDecoration(
                  labelText: 'Nama penyetuju (Owner/Manager)',
                ),
              ),
              const Text(
                'Diskon oleh kasir butuh persetujuan Owner atau Manager.',
                style: TextStyle(color: RanTheme.muted, fontSize: 12),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Terapkan'),
          ),
        ],
      ),
    );
    if (ok == true) {
      setState(() {
        _discountPercent = parseIntInput(pct.text).clamp(0, 100);
        _discountMinor = parseIntInput(nominal.text);
        _approver = approver.text.trim();
      });
    }
    if (needsApproval) {
      // Re-evaluate after dialog: approval is enforced at payment time.
    }
  }

  Future<void> _pay(
    String code,
    String symbol,
    int taxPercent,
    bool taxInclusive,
    int servicePercent,
    int roundingStep,
  ) async {
    final totals = _totals(
      taxPercent,
      taxInclusive,
      servicePercent,
      roundingStep,
    );
    if (!Permissions.canApproveDiscount(_role) &&
        (totals.transactionDiscount > 0 || totals.lineDiscount > 0) &&
        _approver.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Diskon butuh nama penyetuju Owner atau Manager.'),
          ),
        );
      }
      return;
    }
    final parts = <Map<String, dynamic>>[];
    var cashGiven = 0;
    final paid = await showDialog<int?>(
      context: context,
      builder: (ctx) => _PaymentDialog(
        total: totals.total,
        code: code,
        symbol: symbol,
        onParts: (p, cash) {
          parts
            ..clear()
            ..addAll(p);
          cashGiven = cash;
        },
      ),
    );
    if (paid == null || parts.isEmpty) return;
    try {
      final lines = _cart.values.map((l) {
        final m = _meta[l.itemId]!;
        return {
          'id': l.itemId,
          'name': l.name,
          'price_minor': l.unitPriceMinor,
          'unit_price_minor': l.unitPriceMinor,
          'cost_minor': l.costMinor,
          'qty': l.qty,
          'line_discount_minor': l.discount,
          'stock_tracking': m['stock_tracking'],
          'stock_quantity': m['stock_quantity'],
        };
      }).toList();
      final orderId = await ref
          .read(posProvider)
          .createSale(
            lines: lines,
            payments: parts,
            transactionDiscountPercent: _discountPercent,
            transactionDiscountMinor: _discountMinor,
            taxPercent: taxPercent,
            taxInclusive: taxInclusive,
            servicePercent: servicePercent,
            roundingStep: roundingStep,
            customerId: _customerId,
            note: _note,
            cashierName: ref.read(staffSessionProvider)?['name'] ?? 'Admin',
          );
      ref.read(refreshProvider.notifier).state++;
      final change = calcChangeDue(paid: cashGiven, total: totals.total);
      setState(() {
        _cart.clear();
        _meta.clear();
        _discountPercent = 0;
        _discountMinor = 0;
        _note = '';
      });
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Pembayaran berhasil'),
          content: Text(
            'Nomor transaksi tersimpan (ID: ${orderId.substring(0, 8)}).'
            '${change > 0 ? ' Kembalian: ${formatMoney(change, code, symbol)}.' : ''}'
            ' Struk PDF tersedia dari halaman Pesanan.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Selesai'),
            ),
          ],
        ),
      );
    } on PlanLimitException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(refreshProvider);
    final repo = ref.watch(repoProvider);
    final biz = ref.watch(businessProvider).value;
    final code = biz?['currency_code'] as String? ?? 'IDR';
    final symbol = biz?['currency_symbol'] as String? ?? 'Rp';
    final taxPercent = biz?['tax_percent'] as int? ?? 10;
    final taxInclusive = (biz?['tax_inclusive'] as int? ?? 0) == 1;
    final servicePercentFromBiz = biz?['service_percent'] as int? ?? 0;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          children: [
            Text(biz?['name'] as String? ?? 'RanPOS'),
            const Text(
              'Kasir, semua kebutuhan dalam satu tempat',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w400),
            ),
          ],
        ),
        actions: [
          IconButton(icon: const Icon(Icons.qr_code_scanner), onPressed: _scan),
          IconButton(
            icon: const Icon(Icons.pause_circle_outline),
            onPressed: _showHeld,
          ),
        ],
      ),
      body: FutureBuilder(
        future: Future.wait([
          repo.menuItems(),
          repo.categories(),
          repo.customers(),
          ref.read(posProvider).getSetting('service_percent'),
          ref.read(posProvider).getSetting('rounding_step'),
        ]),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final items = snap.data![0] as List<Map<String, dynamic>>;
          final cats = snap.data![1] as List<Map<String, dynamic>>;
          final customers = snap.data![2] as List<Map<String, dynamic>>;
          final serviceSetting = snap.data![3] as String?;
          final roundingSetting = snap.data![4] as String?;
          final servicePercent =
              int.tryParse(serviceSetting ?? '') ?? servicePercentFromBiz;
          final roundingStep = int.tryParse(roundingSetting ?? '') ?? 1;
          final filtered = items
              .where((i) => i['is_active'] == 1)
              .where((i) => _catId == null || i['category_id'] == _catId)
              .where((i) {
                if (_query.isEmpty) return true;
                final q = _query.toLowerCase();
                return (i['name'] as String).toLowerCase().contains(q) ||
                    (i['sku'] as String? ?? '').toLowerCase().contains(q) ||
                    (i['barcode'] as String? ?? '').toLowerCase().contains(q);
              })
              .toList();
          final totals = _totals(
            taxPercent,
            taxInclusive,
            servicePercent,
            roundingStep,
          );
          final itemCount = _cart.values.fold(0, (a, l) => a + l.qty);
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: TextField(
                  decoration: InputDecoration(
                    hintText: 'Cari menu, SKU, atau barcode',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.qr_code_scanner),
                      onPressed: _scan,
                    ),
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    _chip(
                      'Semua',
                      _catId == null,
                      () => setState(() => _catId = null),
                    ),
                    for (final c in cats)
                      _chip(
                        c['name'] as String,
                        _catId == c['id'],
                        () => setState(() => _catId = c['id'] as String),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String?>(
                        initialValue: _customerId,
                        decoration: const InputDecoration(
                          labelText: 'Pelanggan (Walk-in bila kosong)',
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('Walk-in'),
                          ),
                          for (final c in customers)
                            DropdownMenuItem<String?>(
                              value: c['id'] as String,
                              child: Text(c['name'] as String),
                            ),
                        ],
                        onChanged: (v) => setState(() => _customerId = v),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: _grid ? 'Tampilan daftar' : 'Tampilan grid',
                      onPressed: () => setState(() => _grid = !_grid),
                      icon: Icon(_grid ? Icons.list : Icons.grid_view),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? EmptyState(
                        title: tr('empty'),
                        hint: 'Tambah produk di Kelola Produk.',
                      )
                    : _grid
                    ? GridView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              crossAxisSpacing: 12,
                              mainAxisSpacing: 12,
                              childAspectRatio: 0.86,
                            ),
                        itemCount: filtered.length,
                        itemBuilder: (_, i) =>
                            _productCard(filtered[i], code, symbol),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          final it = filtered[i];
                          return RanCard(
                            child: Row(
                              children: [
                                DishThumb(name: it['name'] as String, size: 48),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        it['name'] as String,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      MoneyText(
                                        it['price_minor'] as int,
                                        code: code,
                                        symbol: symbol,
                                      ),
                                      Text(
                                        'Stok: ${it['stock_quantity']}',
                                        style: const TextStyle(
                                          color: RanTheme.muted,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  onPressed: () => _add(it),
                                  icon: const Icon(
                                    Icons.add_circle,
                                    color: RanTheme.accent,
                                    size: 30,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '$itemCount item, Subtotal ${formatMoney(totals.subtotal, code, symbol)}',
                          ),
                        ),
                        TextButton(
                          onPressed: _discountDialog,
                          child: const Text('Diskon'),
                        ),
                        TextButton(
                          onPressed: _hold,
                          child: const Text('Tahan'),
                        ),
                      ],
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Total',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 17,
                          ),
                        ),
                        Text(
                          formatMoney(totals.total, code, symbol),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 20,
                            color: RanTheme.accentDark,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Pajak ${formatMoney(totals.tax, code, symbol)}'
                      '${totals.service > 0 ? ', Layanan ${formatMoney(totals.service, code, symbol)}' : ''}'
                      '${totals.transactionDiscount + totals.lineDiscount > 0 ? ', Diskon ${formatMoney(totals.transactionDiscount + totals.lineDiscount, code, symbol)}' : ''}',
                      style: const TextStyle(
                        color: RanTheme.muted,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _cart.isEmpty
                            ? null
                            : () => _showCart(
                                code,
                                symbol,
                                taxPercent,
                                taxInclusive,
                                servicePercent,
                                roundingStep,
                              ),
                        child: const Text('Lihat Keranjang dan Bayar'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        selectedColor: RanTheme.accent,
        labelStyle: TextStyle(
          color: selected ? Colors.white : RanTheme.accentDark,
        ),
        onSelected: (_) => onTap(),
      ),
    );
  }

  Widget _productCard(Map<String, dynamic> it, String code, String symbol) {
    final stock = it['stock_quantity'] as int;
    final qty = _cart[it['id']]?.qty ?? 0;
    return RanCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF3FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.restaurant, color: RanTheme.accent),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF3FF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$stock',
                  style: const TextStyle(
                    color: RanTheme.accentDark,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            it['name'] as String,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const Spacer(),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  MoneyText(
                    it['price_minor'] as int,
                    code: code,
                    symbol: symbol,
                  ),
                  Text(
                    'Modal ${formatMoney(it['cost_minor'] as int? ?? 0, code, symbol)}',
                    style: const TextStyle(fontSize: 11, color: RanTheme.muted),
                  ),
                ],
              ),
              if (qty == 0)
                IconButton(
                  onPressed: () => _add(it),
                  icon: const Icon(
                    Icons.add_circle,
                    color: RanTheme.accent,
                    size: 30,
                  ),
                )
              else
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: () => _changeQty(it, -1),
                    ),
                    Text(
                      '$qty',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.add_circle,
                        color: RanTheme.accent,
                      ),
                      onPressed: () => _changeQty(it, 1),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }

  void _add(Map<String, dynamic> it) {
    if (it['stock_tracking'] == 1 && (it['stock_quantity'] as int) <= 0) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Stok habis.')));
      return;
    }
    setState(() {
      _meta[it['id'] as String] = it;
      final existing = _cart[it['id'] as String];
      _cart[it['id'] as String] = CartLine(
        itemId: it['id'] as String,
        name: it['name'] as String,
        unitPriceMinor: it['price_minor'] as int,
        costMinor: it['cost_minor'] as int? ?? 0,
        qty: (existing?.qty ?? 0) + 1,
        lineDiscountMinor: existing?.lineDiscountMinor ?? 0,
      );
    });
  }

  void _changeQty(Map<String, dynamic> it, int delta) {
    setState(() {
      final existing = _cart[it['id'] as String];
      if (existing == null) return;
      final next = existing.qty + delta;
      if (next <= 0) {
        _cart.remove(it['id']);
      } else {
        _cart[it['id'] as String] = existing.copyWith(qty: next);
      }
    });
  }

  Future<void> _showCart(
    String code,
    String symbol,
    int taxPercent,
    bool taxInclusive,
    int servicePercent,
    int roundingStep,
  ) async {
    final noteCtrl = TextEditingController(text: _note);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final totals = _totals(
            taxPercent,
            taxInclusive,
            servicePercent,
            roundingStep,
          );
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom,
              left: 16,
              right: 16,
              top: 16,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Keranjang',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                  ),
                  const SizedBox(height: 8),
                  for (final line in _cart.values)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(line.name),
                      subtitle: Text(
                        '${formatMoney(line.unitPriceMinor, code, symbol)}'
                        '${line.discount > 0 ? ' - Diskon ${formatMoney(line.discount, code, symbol)}' : ''}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.remove_circle_outline),
                            onPressed: () {
                              setState(() {
                                final next = line.qty - 1;
                                if (next <= 0) {
                                  _cart.remove(line.itemId);
                                } else {
                                  _cart[line.itemId] = line.copyWith(qty: next);
                                }
                              });
                              setSheet(() {});
                            },
                          ),
                          Text('${line.qty}'),
                          IconButton(
                            icon: const Icon(
                              Icons.add_circle,
                              color: RanTheme.accent,
                            ),
                            onPressed: () {
                              setState(
                                () => _cart[line.itemId] = line.copyWith(
                                  qty: line.qty + 1,
                                ),
                              );
                              setSheet(() {});
                            },
                          ),
                        ],
                      ),
                    ),
                  TextField(
                    controller: noteCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Catatan transaksi',
                    ),
                    onChanged: (v) => _note = v,
                  ),
                  const SizedBox(height: 12),
                  _sumRow(
                    'Subtotal',
                    formatMoney(totals.subtotal, code, symbol),
                  ),
                  _sumRow(
                    'Diskon',
                    formatMoney(
                      totals.lineDiscount + totals.transactionDiscount,
                      code,
                      symbol,
                    ),
                  ),
                  _sumRow(
                    'Biaya layanan',
                    formatMoney(totals.service, code, symbol),
                  ),
                  _sumRow('Pajak', formatMoney(totals.tax, code, symbol)),
                  const Divider(),
                  _sumRow('Total', formatMoney(totals.total, code, symbol)),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _pay(
                          code,
                          symbol,
                          taxPercent,
                          taxInclusive,
                          servicePercent,
                          roundingStep,
                        );
                      },
                      child: const Text('Bayar'),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _sumRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
      ],
    ),
  );
}

class _PaymentDialog extends StatefulWidget {
  final int total;
  final String code;
  final String symbol;
  final void Function(List<Map<String, dynamic>> parts, int cashGiven) onParts;
  const _PaymentDialog({
    required this.total,
    required this.code,
    required this.symbol,
    required this.onParts,
  });
  @override
  State<_PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<_PaymentDialog> {
  String _method = 'cash';
  final _amount = TextEditingController();
  final _cash = TextEditingController();
  final _ref = TextEditingController();
  final List<Map<String, dynamic>> _parts = [];

  int get _paid => _parts.fold(0, (a, p) => a + (p['amount_minor'] as int));

  @override
  Widget build(BuildContext context) {
    final remaining = remainingDue(total: widget.total, paid: _paid);
    final cashGiven = parseIntInput(_cash.text);
    final change = calcChangeDue(paid: cashGiven, total: widget.total);
    return AlertDialog(
      title: const Text('Pembayaran'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Total: ${formatMoney(widget.total, widget.code, widget.symbol)}',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
            ),
            Text('Sisa: ${formatMoney(remaining, widget.code, widget.symbol)}'),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _method,
              decoration: const InputDecoration(labelText: 'Metode'),
              items: const [
                DropdownMenuItem(value: 'cash', child: Text('Tunai')),
                DropdownMenuItem(value: 'qris', child: Text('QRIS')),
                DropdownMenuItem(
                  value: 'transfer',
                  child: Text('Transfer Bank'),
                ),
                DropdownMenuItem(value: 'card', child: Text('Kartu')),
                DropdownMenuItem(value: 'ewallet', child: Text('E-Wallet')),
              ],
              onChanged: (v) => setState(() => _method = v ?? 'cash'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amount,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Jumlah dibayar'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _ref,
              decoration: const InputDecoration(
                labelText: 'Referensi (opsional)',
              ),
            ),
            if (_method == 'cash') ...[
              const SizedBox(height: 8),
              TextField(
                controller: _cash,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Uang tunai diterima',
                ),
                onChanged: (_) => setState(() {}),
              ),
              Text(
                'Kembalian: ${formatMoney(change, widget.code, widget.symbol)}',
              ),
            ],
            const SizedBox(height: 8),
            for (final p in _parts)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${p['method']}'),
                trailing: Text(
                  formatMoney(
                    p['amount_minor'] as int,
                    widget.code,
                    widget.symbol,
                  ),
                ),
              ),
            TextButton.icon(
              onPressed: () {
                final amt = parseIntInput(_amount.text);
                if (amt <= 0) return;
                setState(() {
                  _parts.add({
                    'method': _method,
                    'amount_minor': amt,
                    'reference': _ref.text.trim().isEmpty
                        ? null
                        : _ref.text.trim(),
                  });
                  _amount.clear();
                  _ref.clear();
                });
              },
              icon: const Icon(Icons.add),
              label: const Text('Tambah metode (split payment)'),
            ),
            const Text(
              'QRIS, transfer, dan kartu dicatat sebagai pembayaran manual di Fase 1. Integrasi gateway otomatis belum live.',
              style: TextStyle(color: RanTheme.muted, fontSize: 12),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        ElevatedButton(
          onPressed: _parts.isEmpty
              ? null
              : () {
                  widget.onParts(List.of(_parts), cashGiven);
                  Navigator.pop(context, _paid);
                },
          child: Text(_paid >= widget.total ? 'Bayar Lunas' : 'Bayar Sebagian'),
        ),
      ],
    );
  }
}
