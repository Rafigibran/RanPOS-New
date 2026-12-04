import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../data/exports.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets.dart';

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

  Future<void> _editText(String key, String label, String initial) async {
    final ctrl = TextEditingController(text: initial);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(label),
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
      await ref.read(posProvider).setSetting(key, ctrl.text);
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
          pos.getSetting('rounding_step'),
          pos.getSetting('allow_negative_stock'),
          pos.getSetting('receipt_footer'),
          pos.getSetting('printer_name'),
          pos.getSetting('printer_paper'),
        ]),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final values = snap.data!;
          final service = values[0] ?? '0';
          final rounding = values[1] ?? '1';
          final allowNegative = values[2] == 'true';
          final footer = values[3] ?? 'Terima kasih.';
          final printer = values[4] ?? '';
          final paper = values[5] ?? '58mm';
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
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Pembulatan harga (langkah)'),
                      trailing: Text(rounding),
                      onTap: () => _editNumber(
                        'rounding_step',
                        'Pembulatan harga',
                        rounding,
                      ),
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
                          v ? 'true' : 'false',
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
                      onTap: () =>
                          _editText('receipt_footer', 'Kaki struk', footer),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Nama printer Bluetooth'),
                      subtitle: Text(
                        printer.isEmpty ? 'Belum diatur' : printer,
                      ),
                      onTap: () => _editText(
                        'printer_name',
                        'Nama printer Bluetooth',
                        printer,
                      ),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Ukuran kertas struk'),
                      subtitle: Text(paper),
                      onTap: () => _editText(
                        'printer_paper',
                        'Ukuran kertas struk',
                        paper,
                      ),
                    ),
                    const Text(
                      BluetoothPrinterStatus.statusMessage,
                      style: TextStyle(color: RanTheme.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const RanCard(
                child: Text(
                  'Format tanggal mengikuti perangkat. Format angka mengikuti mata uang yang dipilih di Pengaturan utama. Nomor transaksi dibuat otomatis per hari dengan awalan RAN.',
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
