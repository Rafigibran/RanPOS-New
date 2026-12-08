import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/auth_logic.dart';
import '../../core/cart.dart';
import '../../core/l10n.dart';
import '../../core/money.dart';
import '../../core/permissions.dart';
import '../../core/plain_text.dart';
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
  String? _promoId;
  String _promoCode = '';
  int _promoDiscountMinor = 0;
  String? _voucherId;
  String _voucherCode = '';
  int _voucherAmount = 0;
  final _searchCtrl = TextEditingController();
  String _currencyCode = 'IDR';
  String _currencySymbol = 'Rp';
  String _money(int value) =>
      formatMoney(value, _currencyCode, _currencySymbol);
  String tr(String k) => L.t(widget.lang, k);

  StaffRole get _role {
    final session = ref.read(currentSessionProvider);
    if (session != null) return session.role;
    final s = ref.read(staffSessionProvider);
    return roleFromName(s?['role']);
  }

  void _resetDiscounts() {
    _discountPercent = 0;
    _discountMinor = 0;
    _approver = '';
    _promoId = null;
    _promoCode = '';
    _promoDiscountMinor = 0;
    _voucherId = null;
    _voucherCode = '';
    _voucherAmount = 0;
  }

  int _effectivePrice(Map<String, dynamic> item, int qty) {
    final base = item['price_minor'] as int;
    final customerPrice = _customerId == null
        ? null
        : (item['customer_price_minor'] as int? ?? 0);
    return effectiveUnitPrice(
      basePriceMinor: base,
      qty: qty,
      qtyPriceJson: item['qty_price_json'] as String?,
      customerGroupPriceMinor: customerPrice != null && customerPrice > 0
          ? customerPrice
          : null,
    );
  }

  void _repriceCart() {
    for (final entry in _cart.entries.toList()) {
      final item = _meta[entry.key];
      if (item == null) continue;
      final price = _effectivePrice(item, entry.value.qty);
      if (price != entry.value.unitPriceMinor) {
        _cart[entry.key] = entry.value.copyWith(unitPriceMinor: price);
      }
    }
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
      extraDiscountMinor: _promoDiscountMinor + _voucherAmount,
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
    // An exact barcode match adds the product straight away, so an
    // external scanner that types the code and presses Enter works
    // the same way as the camera scan.
    final items = await ref.read(repoProvider).menuItems();
    final match = items
        .where(
          (i) =>
              (i['barcode'] as String? ?? '').toLowerCase() ==
              code.toLowerCase(),
        )
        .toList();
    if (match.length == 1) {
      _add(match.first);
      if (mounted) {
        showPlainMessage(context, '${match.first['name']} ditambahkan.');
      }
      return;
    }
    setState(() {
      _query = code;
      _searchCtrl.text = code;
    });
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
      _resetDiscounts();
    });
    if (mounted) {
      showPlainMessage(context, 'Transaksi ditahan.');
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
                      Builder(
                        builder: (_) {
                          final raw =
                              jsonDecode(h['cart_json'] as String) as List;
                          var total = 0;
                          var count = 0;
                          for (final r in raw) {
                            final m = r as Map<String, dynamic>;
                            total +=
                                (m['price_minor'] as int) * (m['qty'] as int) -
                                (m['line_discount_minor'] as int? ?? 0);
                            count += m['qty'] as int;
                          }
                          final created = DateTime.tryParse(
                            h['created_at'] as String,
                          );
                          return ListTile(
                            title: Text(
                              created == null
                                  ? '$count item'
                                  : '${formatDateText(created, 'dd/mm/yyyy')} ${formatClock(created)} • $count item',
                            ),
                            subtitle: Text(
                              [
                                _money(total),
                                if ((h['note'] as String).isNotEmpty)
                                  h['note'] as String,
                              ].join(' • '),
                            ),
                            onTap: () => Navigator.pop(ctx, h),
                          );
                        },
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
            const SizedBox(height: 8),
            Text(
              'Diskon besar (di atas 20% atau di atas Rp50.000) butuh persetujuan PIN Owner atau Manager.',
              style: TextStyle(color: RanTheme.mutedOf(context), fontSize: 12),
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
            child: const Text('Terapkan'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    if (!mounted) return;
    final pctValue = parseIntInput(pct.text).clamp(0, 100);
    final nominalValue = parseIntInput(nominal.text);
    final subtotal = _cart.values.fold<int>(
      0,
      (a, l) => a + l.gross - l.discount,
    );
    if (discountNeedsApproval(
      subtotalMinor: subtotal,
      percent: pctValue,
      nominalMinor: nominalValue,
    )) {
      final approver = await askApproval(
        context,
        'Diskon ${pctValue > 0 ? '$pctValue%' : _money(nominalValue)} butuh persetujuan Owner atau Manager.',
      );
      if (approver == null) {
        if (mounted) {
          showPlainMessage(
            context,
            'Diskon besar dibatalkan karena tidak ada persetujuan.',
          );
        }
        return;
      }
      _approver = approver;
    }
    setState(() {
      _discountPercent = pctValue;
      _discountMinor = nominalValue;
    });
  }

  Future<void> _applyPromoCode(String code) async {
    final pos = ref.read(posProvider);
    final promo = await pos.promos();
    final match = promo
        .where(
          (p) =>
              (p['code'] as String? ?? '').toUpperCase() == code.toUpperCase(),
        )
        .toList();
    if (match.isEmpty) {
      if (mounted) showPlainMessage(context, 'Kode promo tidak ditemukan.');
      return;
    }
    final subtotal = _cart.values.fold<int>(
      0,
      (a, l) => a + l.gross - l.discount,
    );
    final promoRow = match.first;
    final int value;
    if (promoRow['kind'] == 'bogo') {
      value = pos.bogoDiscount([
        for (final l in _cart.values)
          {'qty': l.qty, 'unit_price_minor': l.unitPriceMinor},
      ]);
    } else {
      value = pos.evaluatePromo(promoRow, subtotal);
    }
    if (value <= 0) {
      if (mounted) {
        showPlainMessage(
          context,
          'Kode promo tidak bisa dipakai untuk belanja ini. Periksa periode dan minimal belanja.',
        );
      }
      return;
    }
    setState(() {
      _promoId = match.first['id'] as String;
      _promoCode = code.toUpperCase();
      _promoDiscountMinor = value;
    });
    if (mounted) {
      showPlainMessage(
        context,
        'Promo $_promoCode dipakai: potongan ${_money(value)}.',
      );
    }
  }

  Future<void> _applyVoucherCode(String code) async {
    final pos = ref.read(posProvider);
    final voucher = await pos.findVoucher(code);
    if (voucher == null) {
      if (mounted) showPlainMessage(context, 'Voucher tidak ditemukan.');
      return;
    }
    final subtotal = _cart.values.fold<int>(
      0,
      (a, l) => a + l.gross - l.discount,
    );
    final value = pos.voucherValue(voucher, subtotal, DateTime.now());
    if (value <= 0) {
      if (mounted) {
        showPlainMessage(
          context,
          'Voucher tidak bisa dipakai untuk belanja ini. Periksa masa berlaku dan minimal belanja.',
        );
      }
      return;
    }
    setState(() {
      _voucherId = voucher['id'] as String;
      _voucherCode = code.toUpperCase();
      _voucherAmount = value;
    });
    if (mounted) {
      showPlainMessage(
        context,
        'Voucher $_voucherCode dipakai: potongan ${_money(value)}.',
      );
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
    final subtotal = _cart.values.fold<int>(
      0,
      (a, l) => a + l.gross - l.discount,
    );
    if (_approver.isEmpty &&
        discountNeedsApproval(
          subtotalMinor: subtotal,
          percent: _discountPercent,
          nominalMinor: _discountMinor,
        )) {
      final approver = await askApproval(
        context,
        'Diskon pada transaksi ini butuh persetujuan Owner atau Manager.',
      );
      if (approver == null) return;
      _approver = approver;
    }
    final settings = await ref.read(repoProvider).allSettings();
    final methods = (settings['payment_methods'] ?? 'cash,qris,transfer,card')
        .split(',')
        .where((e) => e.isNotEmpty)
        .toList();
    final parts = <Map<String, dynamic>>[];
    var cashGiven = 0;
    DateTime? debtDueDate;
    if (!mounted) return;
    final paid = await showDialog<int?>(
      context: context,
      builder: (ctx) => _PaymentDialog(
        total: totals.total,
        code: code,
        symbol: symbol,
        methods: methods.isEmpty ? ['cash'] : methods,
        hasCustomer: _customerId != null,
        onParts: (p, cash, due) {
          parts
            ..clear()
            ..addAll(p);
          cashGiven = cash;
          debtDueDate = due;
        },
      ),
    );
    if (paid == null) return;
    if (parts.isEmpty && debtDueDate == null) return;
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
      await ref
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
            promoId: _promoId,
            promoDiscountMinor: _promoDiscountMinor,
            voucherId: _voucherId,
            voucherAmount: _voucherAmount,
            debtDueDate: debtDueDate,
            cashierName:
                ref.read(currentSessionProvider)?.name ??
                ref.read(staffSessionProvider)?['name'] ??
                'Kasir',
          );
      ref.read(refreshProvider.notifier).state++;
      final change = calcChangeDue(paid: cashGiven, total: totals.total);
      setState(() {
        _cart.clear();
        _meta.clear();
        _note = '';
        _resetDiscounts();
      });
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Pembayaran berhasil'),
          content: Text(
            'Transaksi tersimpan.'
            '${change > 0 ? ' Kembalian: ${formatMoney(change, code, symbol)}.' : ''}'
            '${debtDueDate != null ? ' Sisa pembayaran dicatat sebagai hutang, jatuh tempo ${formatDateText(debtDueDate!, 'dd/mm/yyyy')}.' : ''}'
            ' Struk tersedia dari halaman Pesanan.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Selesai'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) showPlainMessage(context, e);
    }
  }

  Future<void> _cancelCart() async {
    if (_cart.isEmpty) return;
    final ok = await confirmAction(
      context,
      title: 'Batalkan transaksi?',
      message:
          'Semua item di keranjang akan dihapus. Transaksi yang sudah dibayar tidak terpengaruh.',
      confirmLabel: 'Ya, batalkan',
    );
    if (!ok) return;
    setState(() {
      _cart.clear();
      _meta.clear();
      _note = '';
      _resetDiscounts();
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(refreshProvider);
    final repo = ref.watch(repoProvider);
    final biz = ref.watch(businessProvider).value;
    final code = biz?['currency_code'] as String? ?? 'IDR';
    final symbol = biz?['currency_symbol'] as String? ?? 'Rp';
    _currencyCode = code;
    _currencySymbol = symbol;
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
          ref.read(posProvider).getSetting('round_total'),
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
          final roundingStep = roundingSetting == '1' ? 500 : 1;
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
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    hintText: 'Cari menu, SKU, atau barcode',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.qr_code_scanner),
                      onPressed: _scan,
                    ),
                  ),
                  onChanged: (v) => setState(() => _query = v),
                  onSubmitted: (v) async {
                    final items = await ref.read(repoProvider).menuItems();
                    final q = v.trim().toLowerCase();
                    final match = items
                        .where(
                          (i) =>
                              (i['barcode'] as String? ?? '').toLowerCase() ==
                                  q ||
                              (i['sku'] as String? ?? '').toLowerCase() == q,
                        )
                        .toList();
                    if (match.length == 1) {
                      _add(match.first);
                      setState(() {
                        _query = '';
                        _searchCtrl.clear();
                      });
                    }
                  },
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
                        onChanged: (v) => setState(() {
                          _customerId = v;
                          _repriceCart();
                        }),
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
                                        style: TextStyle(
                                          color: RanTheme.mutedOf(context),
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
                color: Theme.of(context).colorScheme.surface,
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
                        TextButton(
                          onPressed: _cancelCart,
                          child: const Text('Batal'),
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
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 20,
                            color: RanTheme.inkOf(context),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Pajak ${formatMoney(totals.tax, code, symbol)}'
                      '${totals.service > 0 ? ', Layanan ${formatMoney(totals.service, code, symbol)}' : ''}'
                      '${totals.transactionDiscount + totals.lineDiscount + totals.extraDiscount > 0 ? ', Diskon ${formatMoney(totals.transactionDiscount + totals.lineDiscount + totals.extraDiscount, code, symbol)}' : ''}'
                      '${_promoCode.isNotEmpty ? ' • Promo $_promoCode' : ''}'
                      '${_voucherCode.isNotEmpty ? ' • Voucher $_voucherCode' : ''}',
                      style: TextStyle(
                        color: RanTheme.mutedOf(context),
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
          color: selected ? Colors.white : RanTheme.inkOf(context),
        ),
        onSelected: (_) => onTap(),
      ),
    );
  }

  Widget _productCard(Map<String, dynamic> it, String code, String symbol) {
    final stock = it['stock_quantity'] as int;
    final qty = _cart[it['id']]?.qty ?? 0;
    final showCost = Permissions.canViewCost(_role);
    final displayPrice = _effectivePrice(it, qty > 0 ? qty : 1);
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
                  color: RanTheme.tileTintOf(context),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.restaurant, color: RanTheme.accent),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: RanTheme.tileTintOf(context),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$stock',
                  style: TextStyle(
                    color: RanTheme.tileTextOf(context),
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
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MoneyText(
                      displayPrice,
                      code: code,
                      symbol: symbol,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (showCost)
                      Text(
                        'Modal ${formatMoney(it['cost_minor'] as int? ?? 0, code, symbol)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: RanTheme.mutedOf(context),
                        ),
                      ),
                  ],
                ),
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
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: () => _changeQty(it, -1),
                    ),
                    Text(
                      '$qty',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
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
      showPlainMessage(context, 'Stok habis.');
      return;
    }
    setState(() {
      _meta[it['id'] as String] = it;
      final existing = _cart[it['id'] as String];
      final nextQty = (existing?.qty ?? 0) + 1;
      _cart[it['id'] as String] = CartLine(
        itemId: it['id'] as String,
        name: it['name'] as String,
        unitPriceMinor: _effectivePrice(it, nextQty),
        costMinor: it['cost_minor'] as int? ?? 0,
        qty: nextQty,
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
        _cart[it['id'] as String] = existing.copyWith(
          qty: next,
          unitPriceMinor: _effectivePrice(it, next),
        );
      }
    });
  }

  Future<void> _editLinePrice(CartLine line) async {
    final priceCtrl = TextEditingController(
      text: line.unitPriceMinor.toString(),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Ubah harga ${line.name}'),
        content: TextField(
          controller: priceCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Harga satuan (Rp)'),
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
    if (!mounted) return;
    final newPrice = parseIntInput(priceCtrl.text);
    if (newPrice <= 0) {
      showPlainMessage(context, 'Harga harus lebih dari 0.');
      return;
    }
    if (newPrice != line.unitPriceMinor &&
        !Permissions.canApproveDiscount(_role)) {
      final approver = await askApproval(
        context,
        'Ubah harga ${line.name} menjadi ${_money(newPrice)} butuh persetujuan Owner atau Manager.',
      );
      if (approver == null) return;
      _approver = approver;
    }
    setState(() {
      _cart[line.itemId] = line.copyWith(unitPriceMinor: newPrice);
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
    final promoCtrl = TextEditingController(text: _promoCode);
    final voucherCtrl = TextEditingController(text: _voucherCode);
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
                      onTap: () async {
                        Navigator.pop(ctx);
                        await _editLinePrice(line);
                      },
                      title: Text(line.name),
                      subtitle: Text(
                        '${formatMoney(line.unitPriceMinor, code, symbol)}'
                        '${line.discount > 0 ? ' - Diskon ${formatMoney(line.discount, code, symbol)}' : ''}'
                        ' • Ketuk untuk ubah harga',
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
                  // Full-width fields with the apply action inside
                  // the field: the previous Row of an expanded
                  // field plus a button failed to lay out inside
                  // this bottom sheet (the button received an
                  // infinite width), so both rows took up space
                  // without painting anything.
                  TextField(
                    controller: promoCtrl,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (v) async {
                      final c = v.trim();
                      Navigator.pop(ctx);
                      if (c.isNotEmpty) await _applyPromoCode(c);
                    },
                    decoration: InputDecoration(
                      labelText: 'Kode promo',
                      suffixIcon: TextButton(
                        onPressed: () async {
                          final c = promoCtrl.text.trim();
                          Navigator.pop(ctx);
                          if (c.isNotEmpty) await _applyPromoCode(c);
                        },
                        child: const Text('Pakai'),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: voucherCtrl,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (v) async {
                      final c = v.trim();
                      Navigator.pop(ctx);
                      if (c.isNotEmpty) await _applyVoucherCode(c);
                    },
                    decoration: InputDecoration(
                      labelText: 'Kode voucher',
                      suffixIcon: TextButton(
                        onPressed: () async {
                          final c = voucherCtrl.text.trim();
                          Navigator.pop(ctx);
                          if (c.isNotEmpty) await _applyVoucherCode(c);
                        },
                        child: const Text('Pakai'),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _sumRow(
                    'Subtotal',
                    formatMoney(totals.subtotal, code, symbol),
                  ),
                  _sumRow(
                    'Diskon',
                    formatMoney(
                      totals.lineDiscount +
                          totals.transactionDiscount +
                          totals.extraDiscount,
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
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _cancelCart();
                      },
                      child: const Text('Batalkan transaksi'),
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
  final List<String> methods;
  final bool hasCustomer;
  final void Function(
    List<Map<String, dynamic>> parts,
    int cashGiven,
    DateTime? debtDueDate,
  )
  onParts;
  const _PaymentDialog({
    required this.total,
    required this.code,
    required this.symbol,
    required this.methods,
    required this.hasCustomer,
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
  bool _payAsDebt = false;
  DateTime _dueDate = DateTime.now().add(const Duration(days: 14));
  String? _error;

  int get _paid => _parts.fold(0, (a, p) => a + (p['amount_minor'] as int));

  @override
  void initState() {
    super.initState();
    if (widget.methods.isNotEmpty) _method = widget.methods.first;
  }

  String _methodLabel(String m) => switch (m) {
    'cash' => 'Tunai',
    'qris' => 'QRIS',
    'transfer' => 'Transfer Bank',
    'card' => 'Kartu',
    'ewallet' => 'E-Wallet',
    _ => m,
  };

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
              items: [
                for (final m in widget.methods)
                  DropdownMenuItem(value: m, child: Text(_methodLabel(m))),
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
            for (var i = 0; i < _parts.length; i++)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(_methodLabel(_parts[i]['method'] as String)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      formatMoney(
                        _parts[i]['amount_minor'] as int,
                        widget.code,
                        widget.symbol,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, size: 20),
                      tooltip: 'Hapus bagian',
                      onPressed: () => setState(() {
                        _parts.removeAt(i);
                        _error = null;
                      }),
                    ),
                  ],
                ),
              ),
            TextButton.icon(
              onPressed: () {
                final amt = parseIntInput(_amount.text);
                if (amt <= 0) {
                  setState(() => _error = 'Jumlah harus lebih dari nol.');
                  return;
                }
                if (amt > remaining) {
                  setState(
                    () => _error =
                        'Jumlah melebihi sisa ${formatMoney(remaining, widget.code, widget.symbol)}.',
                  );
                  return;
                }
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
                  _error = null;
                });
              },
              icon: const Icon(Icons.add),
              label: const Text('Tambah metode (split payment)'),
            ),
            if (remaining > 0) ...[
              const SizedBox(height: 4),
              if (widget.hasCustomer)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Sisanya menjadi hutang'),
                  subtitle: Text(
                    'Sisa ${formatMoney(remaining, widget.code, widget.symbol)} dicatat sebagai hutang pelanggan.',
                  ),
                  value: _payAsDebt,
                  onChanged: (v) => setState(() => _payAsDebt = v ?? false),
                )
              else
                Text(
                  'Pilih pelanggan di kasir untuk mengaktifkan hutang.',
                  style: TextStyle(
                    color: RanTheme.mutedOf(context),
                    fontSize: 12,
                  ),
                ),
              if (_payAsDebt && widget.hasCustomer)
                Row(
                  children: [
                    const Text('Jatuh tempo: '),
                    TextButton(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          firstDate: DateTime.now(),
                          lastDate: DateTime.now().add(
                            const Duration(days: 365),
                          ),
                          initialDate: _dueDate,
                        );
                        if (picked != null) {
                          setState(() => _dueDate = picked);
                        }
                      },
                      child: Text(formatDateText(_dueDate, 'dd/mm/yyyy')),
                    ),
                  ],
                ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 4),
              Text(
                _error!,
                style: TextStyle(color: RanTheme.dangerOf(context)),
              ),
            ],
            Text(
              'QRIS, transfer, dan kartu dicatat di sini. Periksa bukti pembayaran sebelum menutup transaksi.',
              style: TextStyle(color: RanTheme.mutedOf(context), fontSize: 12),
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
          onPressed: _parts.isEmpty && !(_payAsDebt && widget.hasCustomer)
              ? null
              : () {
                  final amounts = [
                    for (final p in _parts) p['amount_minor'] as int,
                  ];
                  final String? error;
                  if (_payAsDebt && widget.hasCustomer) {
                    error = _paid > widget.total
                        ? 'Jumlah pembayaran melebihi total.'
                        : null;
                  } else {
                    error = paymentPartsError(
                      total: widget.total,
                      parts: amounts,
                      hasCustomer: widget.hasCustomer,
                      payRemainderAsDebt: false,
                    );
                  }
                  if (error != null) {
                    setState(() => _error = error);
                    return;
                  }
                  widget.onParts(
                    List.of(_parts),
                    cashGiven,
                    _payAsDebt && _paid < widget.total ? _dueDate : null,
                  );
                  Navigator.pop(context, _paid);
                },
          child: Text(
            _paid >= widget.total
                ? 'Bayar Lunas'
                : (_payAsDebt && widget.hasCustomer
                      ? (_parts.isEmpty
                            ? 'Simpan sebagai hutang'
                            : 'Bayar Sebagian dan Hutang')
                      : 'Bayar Sebagian'),
          ),
        ),
      ],
    );
  }
}
