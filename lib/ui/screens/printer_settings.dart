import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/plans.dart';
import '../../data/printer_service.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets.dart';

/// Bluetooth printer settings. The saved printer and paper size
/// live in the Supabase bluetooth_printers table. Printing itself
/// is only possible on a real Android phone with the printer
/// paired; the status line always says plainly what is missing.
class PrinterSettingsPage extends ConsumerStatefulWidget {
  const PrinterSettingsPage({super.key});
  @override
  ConsumerState<PrinterSettingsPage> createState() =>
      _PrinterSettingsPageState();
}

class _PrinterSettingsPageState extends ConsumerState<PrinterSettingsPage> {
  final _svc = BluetoothPrinterService();
  List<({String name, String mac})> _paired = const [];
  String _status = 'Memeriksa printer...';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final status = await _svc.checkStatus();
    final paired = await _svc.pairedPrinters();
    if (mounted) {
      setState(() {
        _status = status.message;
        _paired = paired;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final pos = ref.watch(posProvider);
    final planAsync = ref.watch(planProvider);
    final canPrint = planAsync.value?.atLeast(PlanId.starter) ?? false;
    return Scaffold(
      appBar: AppBar(title: const Text('Printer Bluetooth')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (!canPrint)
                  RanCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Cetak Bluetooth tersedia mulai paket Starter.',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Paket gratis tetap bisa memakai struk PDF dan bagikan struk digital dari halaman Pesanan.',
                        ),
                        const SizedBox(height: 10),
                        ElevatedButton(
                          onPressed: () =>
                              Navigator.of(context).pushNamed('/subscription'),
                          child: const Text('Lihat paket'),
                        ),
                      ],
                    ),
                  ),
                if (!canPrint) const SizedBox(height: 12),
                RanCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Status printer',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      Text(_status),
                      const SizedBox(height: 10),
                      OutlinedButton(
                        onPressed: _refresh,
                        child: const Text('Periksa lagi'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                FutureBuilder(
                  future: pos.defaultBluetoothPrinter(),
                  builder: (context, snap) {
                    final saved = snap.data;
                    return RanCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Printer yang disimpan',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            saved == null
                                ? 'Belum ada printer yang disimpan.'
                                : '${saved['name']} (${saved['mac_address']})\nUkuran kertas: ${saved['paper_size']}',
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
                const Text(
                  'Printer yang sudah dipasangkan di HP',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                if (_paired.isEmpty)
                  const RanCard(
                    child: Text(
                      'Tidak ada printer yang dipasangkan di HP ini. Pasangkan printer di pengaturan Bluetooth HP, lalu kembali ke halaman ini.',
                    ),
                  )
                else
                  for (final p in _paired)
                    RanCard(
                      child: Row(
                        children: [
                          const Icon(Icons.print, color: RanTheme.accent),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  p.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  p.mac,
                                  style: TextStyle(
                                    color: RanTheme.mutedOf(context),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          ElevatedButton(
                            onPressed: !canPrint
                                ? null
                                : () async {
                                    final result = await _svc.connectTo(
                                      p.name,
                                      p.mac,
                                    );
                                    if (context.mounted) {
                                      showPlainMessage(context, result.message);
                                      await _refresh();
                                    }
                                  },
                            child: const Text('Sambungkan'),
                          ),
                        ],
                      ),
                    ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () async {
                    final result = await _svc.disconnect();
                    if (context.mounted) {
                      showPlainMessage(context, result.message);
                      await _refresh();
                    }
                  },
                  child: const Text('Putuskan printer'),
                ),
                const SizedBox(height: 12),
                Text(
                  'Cetak Bluetooth belum diuji di HP. Sebelum dipakai untuk pelanggan, cetak satu struk percobaan dari halaman Pesanan dan periksa hasilnya.',
                  style: TextStyle(
                    color: RanTheme.mutedOf(context),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
    );
  }
}
