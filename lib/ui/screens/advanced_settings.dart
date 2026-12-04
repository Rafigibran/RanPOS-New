import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../state/app_state.dart';
import '../widgets.dart';
import 'printer_settings.dart';

class AdvancedSettingsPage extends ConsumerStatefulWidget {
  const AdvancedSettingsPage({super.key});
  @override
  ConsumerState<AdvancedSettingsPage> createState() =>
      _AdvancedSettingsPageState();
}

class _AdvancedSettingsPageState extends ConsumerState<AdvancedSettingsPage> {
  Future<void> _editNumber(String key, String label, String initial) async {
    final ctrl = TextEditingController(text: initial);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(label),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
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
    if (ok == true) {
      await ref.read(posProvider).setSetting(key, ctrl.text.trim());
      if (key == 'service_percent') {
        final parsed = int.tryParse(ctrl.text.trim()) ?? 0;
        await ref.read(posProvider).setBusinessServicePercent(parsed);
      }
      ref.read(refreshProvider.notifier).state++;
      setState(() {});
    }
  }

  Future<void> _editFooter(String initial) async {
    final ctrl = TextEditingController(text: initial);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Kaki struk'),
        content: TextField(controller: ctrl),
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
    if (ok == true) {
      final repo = ref.read(repoProvider);
      final biz = await repo.business();
      await repo.saveBusiness({
        'name': biz?['name'] ?? 'RanPOS',
        'currency_code': biz?['currency_code'] ?? 'IDR',
        'currency_symbol': biz?['currency_symbol'] ?? 'Rp',
        'tax_percent': biz?['tax_percent'] ?? 10,
        'tax_inclusive': (biz?['tax_inclusive'] as int? ?? 0) == 1,
        'address': biz?['address'] ?? '',
        'phone': biz?['phone'] ?? '',
        'service_percent': biz?['service_percent'] ?? 0,
        'receipt_footer': ctrl.text,
      });
      ref.read(refreshProvider.notifier).state++;
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final pos = ref.watch(posProvider);
    final themeMode = ref.watch(themeModeProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan Lanjutan')),
      body: FutureBuilder(
        future: Future.wait([
          pos.getSetting('service_percent'),
          pos.getSetting('round_total'),
          pos.getSetting('allow_negative_stock'),
          ref.read(repoProvider).business(),
          pos.getSetting('receipt_prefix'),
        ]),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final values = snap.data!;
          final service = values[0] as String? ?? '0';
          final rounding = (values[1] as String?) == '1';
          final allowNegativeRaw = values[2] as String?;
          final allowNegative =
              allowNegativeRaw == 'true' || allowNegativeRaw == '1';
          final biz = values[3] as Map<String, dynamic>?;
          final footer = biz?['receipt_footer'] as String? ?? 'Terima kasih.';
          final prefix = values[4] as String? ?? 'RAN';
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              RanCard(
                child: Column(
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Biaya layanan (%)'),
                      trailing: Text('$service%'),
                      onTap: () => _editNumber(
                        'service_percent',
                        'Biaya layanan (%)',
                        service,
                      ),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Bulatkan total ke 500 terdekat'),
                      value: rounding,
                      onChanged: (v) async {
                        await pos.setSetting('round_total', v ? '1' : '0');
                        ref.read(refreshProvider.notifier).state++;
                        setState(() {});
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Mode gelap'),
                      value: themeMode == ThemeMode.dark,
                      onChanged: (v) async {
                        ref.read(themeModeProvider.notifier).state = v
                            ? ThemeMode.dark
                            : ThemeMode.light;
                        final prefs = await SharedPreferences.getInstance();
                        await prefs.setString(
                          'ranpos_theme_mode',
                          v ? 'dark' : 'light',
                        );
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Izinkan stok negatif'),
                      subtitle: const Text(
                        'Bila mati, penjualan melebihi stok ditolak.',
                      ),
                      value: allowNegative,
                      onChanged: (v) async {
                        await pos.setSetting(
                          'allow_negative_stock',
                          v ? '1' : '0',
                        );
                        ref.read(refreshProvider.notifier).state++;
                        setState(() {});
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              RanCard(
                child: Column(
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Kaki struk'),
                      subtitle: Text(footer),
                      onTap: () => _editFooter(footer),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Printer Bluetooth'),
                      subtitle: const Text(
                        'Pilih dan sambungkan printer di halaman printer.',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const PrinterSettingsPage(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              RanCard(
                child: Text(
                  'Format tanggal dan angka diatur di Pengaturan utama. Nomor transaksi dibuat otomatis per hari dengan awalan $prefix.',
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
