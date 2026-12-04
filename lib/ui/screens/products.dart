import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/money.dart';
import '../../core/permissions.dart';
import '../../core/plans.dart';
import '../../data/db.dart';
import '../../data/exports.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets.dart';

/// Kelola Produk, following the reference layout: a blue total
/// inventory value card, three stat cards, then a product list with
/// stock and cost, plus a Tambah Menu button.
class ProductsPage extends ConsumerStatefulWidget {
  final String lang;
  const ProductsPage({super.key, required this.lang});
  @override
  ConsumerState<ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends ConsumerState<ProductsPage> {
  String _query = '';
  String? _catId;

  StaffRole get _role {
    final s = ref.read(staffSessionProvider);
    return roleFromName(s?['role']);
  }

  Future<void> _edit([Map<String, dynamic>? existing]) async {
    final repo = ref.read(repoProvider);
    final pos = ref.read(posProvider);
    if (existing == null) {
      try {
        await pos.checkProductLimit();
      } on PlanLimitException catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('$e')));
        }
        return;
      }
    }
    final biz = await repo.business();
    final code = biz?['currency_code'] as String? ?? 'IDR';
    final zero = isZeroDecimal(code);
    final name = TextEditingController(
      text: existing?['name'] as String? ?? '',
    );
    final desc = TextEditingController(
      text: existing?['description'] as String? ?? '',
    );
    final sku = TextEditingController(text: existing?['sku'] as String? ?? '');
    final barcode = TextEditingController(
      text: existing?['barcode'] as String? ?? '',
    );
    final brand = TextEditingController(
      text: existing?['brand'] as String? ?? '',
    );
    final unit = TextEditingController(
      text: existing?['unit'] as String? ?? 'pcs',
    );
    final variant = TextEditingController(
      text: existing?['variant_name'] as String? ?? '',
    );
    String disp(int v) => zero
        ? '$v'
        : (v / 100).toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '');
    int toMinor(String s) {
      final p = parseAmountInput(s);
      return zero ? p.round() : (p * 100).round();
    }

    final price = TextEditingController(
      text: existing == null ? '' : disp(existing['price_minor'] as int),
    );
    final cost = TextEditingController(
      text: existing == null ? '' : disp(existing['cost_minor'] as int? ?? 0),
    );
    final wholesale = TextEditingController(
      text: existing == null
          ? ''
          : disp(existing['wholesale_minor'] as int? ?? 0),
    );
    final stock = TextEditingController(
      text: existing == null ? '10' : '${existing['stock_quantity']}',
    );
    final low = TextEditingController(
      text: existing == null ? '5' : '${existing['low_stock_threshold']}',
    );
    var catId = existing?['category_id'] as String?;
    var active = (existing?['is_active'] as int? ?? 1) == 1;
    var track = (existing?['stock_tracking'] as int? ?? 1) == 1;
    var photoPath = existing?['photo_path'] as String?;
    final cats = await repo.categories();
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(existing == null ? 'Tambah Menu' : 'Edit Produk'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (photoPath != null && File(photoPath!).existsSync())
                  Image.file(File(photoPath!), height: 120),
                TextButton.icon(
                  onPressed: () async {
                    final picked = await ImagePicker().pickImage(
                      source: ImageSource.gallery,
                    );
                    if (picked != null) setDlg(() => photoPath = picked.path);
                  },
                  icon: const Icon(Icons.photo),
                  label: const Text('Pilih foto produk'),
                ),
                TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'Nama'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: desc,
                  decoration: const InputDecoration(labelText: 'Deskripsi'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: sku,
                  decoration: const InputDecoration(labelText: 'SKU'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: barcode,
                  decoration: const InputDecoration(labelText: 'Barcode'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: brand,
                  decoration: const InputDecoration(labelText: 'Merek'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: unit,
                        decoration: const InputDecoration(labelText: 'Satuan'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: variant,
                        decoration: const InputDecoration(labelText: 'Varian'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: price,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: 'Harga jual ($code)'),
                ),
                const SizedBox(height: 8),
                if (Permissions.canViewCost(_role)) ...[
                  TextField(
                    controller: cost,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Harga modal ($code)',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: wholesale,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Harga grosir ($code)',
                    ),
                  ),
                  const SizedBox(height: 8),
                ] else
                  const Text(
                    'Harga modal hanya terlihat untuk Owner dan Manager.',
                    style: TextStyle(color: RanTheme.muted, fontSize: 12),
                  ),
                DropdownButtonFormField<String?>(
                  initialValue: catId,
                  decoration: const InputDecoration(labelText: 'Kategori'),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('-'),
                    ),
                    for (final c in cats)
                      DropdownMenuItem<String?>(
                        value: c['id'] as String,
                        child: Text(c['name'] as String),
                      ),
                  ],
                  onChanged: (v) => setDlg(() => catId = v),
                ),
                SwitchListTile(
                  value: track,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Lacak stok'),
                  onChanged: (v) => setDlg(() => track = v),
                ),
                SwitchListTile(
                  value: active,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Produk aktif'),
                  onChanged: (v) => setDlg(() => active = v),
                ),
                if (track) ...[
                  TextField(
                    controller: stock,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Stok'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: low,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Batas stok minimum',
                    ),
                  ),
                ],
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
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    final oldPrice = existing?['price_minor'] as int? ?? 0;
    final newPrice = toMinor(price.text);
    final row = {
      'id': existing?['id'] ?? newId(),
      'category_id': catId,
      'name': name.text.trim(),
      'description': desc.text.trim(),
      'price_minor': newPrice,
      'sku': sku.text.trim().isEmpty ? null : sku.text.trim(),
      'is_active': active ? 1 : 0,
      'stock_tracking': track ? 1 : 0,
      'stock_quantity': track ? parseIntInput(stock.text) : 0,
      'low_stock_threshold': parseIntInput(low.text),
      'created_at': existing?['created_at'] ?? nowIso(),
      'updated_at': nowIso(),
      'brand': brand.text.trim(),
      'barcode': barcode.text.trim().isEmpty ? null : barcode.text.trim(),
      'unit': unit.text.trim().isEmpty ? 'pcs' : unit.text.trim(),
      'cost_minor': Permissions.canViewCost(_role)
          ? toMinor(cost.text)
          : (existing?['cost_minor'] as int? ?? 0),
      'wholesale_minor': Permissions.canViewCost(_role)
          ? toMinor(wholesale.text)
          : (existing?['wholesale_minor'] as int? ?? 0),
      'variant_name': variant.text.trim(),
      'photo_path': photoPath,
    };
    await repo.upsertMenuItem(row);
    if (existing != null) {
      await pos.recordPriceChange(
        row['id'] as String,
        oldPrice,
        newPrice,
        ref.read(staffSessionProvider)?['name'],
      );
    }
    ref.read(refreshProvider.notifier).state++;
    setState(() {});
  }

  Future<void> _duplicate(Map<String, dynamic> it) async {
    final pos = ref.read(posProvider);
    try {
      await pos.checkProductLimit();
    } on PlanLimitException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
      return;
    }
    final copy = Map<String, dynamic>.from(it)
      ..['id'] = newId()
      ..['name'] = '${it['name']} (salinan)'
      ..['sku'] = null
      ..['barcode'] = null
      ..['created_at'] = nowIso()
      ..['updated_at'] = nowIso();
    await ref.read(repoProvider).upsertMenuItem(copy);
    ref.read(refreshProvider.notifier).state++;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(refreshProvider);
    final repo = ref.watch(repoProvider);
    final pos = ref.watch(posProvider);
    final biz = ref.watch(businessProvider).value;
    final code = biz?['currency_code'] as String? ?? 'IDR';
    final symbol = biz?['currency_symbol'] as String? ?? 'Rp';
    return Scaffold(
      appBar: AppBar(
        title: const Column(
          children: [
            Text('Kelola Produk'),
            Text(
              'Manajemen produk dan stok',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w400),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.download),
            tooltip: 'Ekspor CSV',
            onPressed: () async {
              final path = await ExportService().productsCsv(
                await repo.menuItems(),
              );
              if (context.mounted) {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text('CSV: $path')));
              }
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: RanTheme.accent,
        onPressed: () => _edit(),
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text('Tambah Menu', style: TextStyle(color: Colors.white)),
      ),
      body: FutureBuilder(
        future: Future.wait([
          repo.menuItems(),
          repo.categories(),
          pos.inventoryValue(),
        ]),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final items = snap.data![0] as List<Map<String, dynamic>>;
          final cats = snap.data![1] as List<Map<String, dynamic>>;
          final invValue = snap.data![2] as int;
          final active = items.where((i) => i['is_active'] == 1).toList();
          final totalStock = active.fold<int>(
            0,
            (a, i) => a + (i['stock_quantity'] as int),
          );
          final avgPrice = active.isEmpty
              ? 0
              : active.fold<int>(0, (a, i) => a + (i['price_minor'] as int)) ~/
                    active.length;
          final filtered = active
              .where((i) => _catId == null || i['category_id'] == _catId)
              .where(
                (i) =>
                    _query.isEmpty ||
                    (i['name'] as String).toLowerCase().contains(
                      _query.toLowerCase(),
                    ),
              )
              .toList();
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Cari produk',
                    prefixIcon: Icon(Icons.search),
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
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: const Text('Semua'),
                        selected: _catId == null,
                        selectedColor: RanTheme.accent,
                        labelStyle: TextStyle(
                          color: _catId == null
                              ? Colors.white
                              : RanTheme.accentDark,
                        ),
                        onSelected: (_) => setState(() => _catId = null),
                      ),
                    ),
                    for (final c in cats)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(c['name'] as String),
                          selected: _catId == c['id'],
                          selectedColor: RanTheme.accent,
                          labelStyle: TextStyle(
                            color: _catId == c['id']
                                ? Colors.white
                                : RanTheme.accentDark,
                          ),
                          onSelected: (_) =>
                              setState(() => _catId = c['id'] as String),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: RanTheme.headerBlue,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Total Nilai Barang',
                        style: TextStyle(color: Colors.white70),
                      ),
                      Text(
                        formatMoney(invValue, code, symbol),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          _stat('Jenis Produk', '${active.length}'),
                          _stat('Total Stok', '$totalStock Pcs'),
                          _stat(
                            'Rata-rata Harga',
                            formatMoney(avgPrice, code, symbol),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? EmptyState(
                        title: 'Belum ada produk',
                        hint: 'Tekan Tambah Menu untuk produk pertama.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          final it = filtered[i];
                          final photo = it['photo_path'] as String?;
                          return RanCard(
                            onTap: () => _edit(it),
                            child: Row(
                              children: [
                                if (photo != null && File(photo).existsSync())
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: Image.file(
                                      File(photo),
                                      width: 52,
                                      height: 52,
                                      fit: BoxFit.cover,
                                    ),
                                  )
                                else
                                  DishThumb(
                                    name: it['name'] as String,
                                    size: 52,
                                  ),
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
                                      Text(
                                        'Stok: ${it['stock_quantity']}',
                                        style: const TextStyle(
                                          color: RanTheme.muted,
                                          fontSize: 12,
                                        ),
                                      ),
                                      if (Permissions.canViewCost(_role))
                                        Text(
                                          'Modal: ${formatMoney(it['cost_minor'] as int? ?? 0, code, symbol)}',
                                          style: const TextStyle(
                                            color: RanTheme.muted,
                                            fontSize: 12,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    MoneyText(
                                      it['price_minor'] as int,
                                      code: code,
                                      symbol: symbol,
                                    ),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          icon: const Icon(
                                            Icons.copy,
                                            size: 18,
                                          ),
                                          onPressed: () => _duplicate(it),
                                        ),
                                        IconButton(
                                          icon: const Icon(
                                            Icons.archive_outlined,
                                            size: 18,
                                          ),
                                          onPressed: () async {
                                            await repo.archiveMenuItem(
                                              it['id'] as String,
                                            );
                                            ref
                                                .read(refreshProvider.notifier)
                                                .state++;
                                            setState(() {});
                                          },
                                        ),
                                      ],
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

  Widget _stat(String label, String value) => Expanded(
    child: Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 11),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
