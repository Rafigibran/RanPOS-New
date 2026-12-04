import 'package:flutter/foundation.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import '../core/receipt.dart';
import 'store.dart';
import 'pos_service.dart';

/// Real Bluetooth thermal printing through the device Bluetooth
/// stack. Every call returns a plain result and never claims a
/// print happened when the printer did not accept the text.
/// Printing is only attempted on a real Android device; on web
/// and desktop the methods report that the printer is not ready.
class PrinterResult {
  final bool ok;
  final String message;
  const PrinterResult(this.ok, this.message);
}

class BluetoothPrinterService {
  final PosService _pos = PosService();

  Future<bool> get isSupported async {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android;
  }

  Future<PrinterResult> checkStatus() async {
    if (!await isSupported) {
      return const PrinterResult(
        false,
        'Cetak Bluetooth hanya bisa dipakai di HP Android.',
      );
    }
    try {
      final enabled = await PrintBluetoothThermal.bluetoothEnabled;
      if (!enabled) {
        return const PrinterResult(
          false,
          'Bluetooth HP belum menyala. Nyalakan Bluetooth, lalu coba lagi.',
        );
      }
      final connected = await PrintBluetoothThermal.connectionStatus;
      final saved = await _pos.defaultBluetoothPrinter();
      if (saved == null) {
        return const PrinterResult(
          false,
          'Belum ada printer yang dipilih. Pilih printer dulu di Pengaturan Printer.',
        );
      }
      if (!connected) {
        return PrinterResult(
          false,
          'Printer ${saved['name']} belum terhubung. Tekan Sambungkan di Pengaturan Printer.',
        );
      }
      return PrinterResult(true, 'Printer ${saved['name']} terhubung.');
    } catch (_) {
      return const PrinterResult(
        false,
        'Printer belum siap. Periksa Bluetooth dan printer, lalu coba lagi.',
      );
    }
  }

  Future<List<({String name, String mac})>> pairedPrinters() async {
    if (!await isSupported) return const [];
    try {
      final list = await PrintBluetoothThermal.pairedBluetooths;
      return list.map((b) => (name: b.name, mac: b.macAdress)).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<PrinterResult> connectTo(String name, String mac) async {
    if (!await isSupported) {
      return const PrinterResult(
        false,
        'Cetak Bluetooth hanya bisa dipakai di HP Android.',
      );
    }
    try {
      final ok = await PrintBluetoothThermal.connect(macPrinterAddress: mac);
      if (!ok) {
        return const PrinterResult(
          false,
          'Printer tidak bisa disambungkan. Pastikan printer menyala dan sudah dipasangkan di HP.',
        );
      }
      await _pos.upsertBluetoothPrinter({
        'id': newId(),
        'name': name,
        'mac_address': mac,
        'paper_size': '58mm',
        'is_default': 1,
        'last_used_at': nowIso(),
      });
      return PrinterResult(true, 'Printer $name terhubung.');
    } catch (_) {
      return const PrinterResult(
        false,
        'Printer tidak bisa disambungkan. Coba lagi nanti.',
      );
    }
  }

  Future<PrinterResult> disconnect() async {
    try {
      await PrintBluetoothThermal.disconnect;
      return const PrinterResult(true, 'Printer diputuskan.');
    } catch (_) {
      return const PrinterResult(false, 'Printer belum siap.');
    }
  }

  /// Print receipt text. The 58mm thermal line is kept short so
  /// long product names wrap on the printer instead of overflowing.
  Future<PrinterResult> printReceiptText(String receiptText) async {
    final status = await checkStatus();
    if (!status.ok) return status;
    try {
      final lines = receiptText.split('\n');
      for (final line in lines) {
        final ok = await PrintBluetoothThermal.writeString(
          printText: PrintTextSize(size: 2, text: '$line\n'),
        );
        if (!ok) {
          return const PrinterResult(
            false,
            'Printer tidak menerima struk. Periksa kertas dan koneksi, lalu cetak ulang dari halaman Pesanan.',
          );
        }
      }
      return const PrinterResult(true, 'Struk terkirim ke printer.');
    } catch (_) {
      return const PrinterResult(
        false,
        'Struk gagal dicetak. Coba cetak ulang dari halaman Pesanan.',
      );
    }
  }

  String receiptTextForSale({
    required String businessName,
    required String address,
    required String phone,
    required String saleNumber,
    required String createdAt,
    required String cashier,
    required List<({String name, int qty, int price, int total})> lines,
    required int subtotal,
    required int discount,
    required int service,
    required int tax,
    required int total,
    required List<({String method, int amount})> payments,
    required int changeDue,
    required String currencySymbol,
  }) => buildReceiptText(
    businessName: businessName,
    address: address,
    phone: phone,
    saleNumber: saleNumber,
    createdAt: createdAt,
    cashier: cashier,
    lines: lines,
    subtotal: subtotal,
    discount: discount,
    service: service,
    tax: tax,
    total: total,
    payments: payments,
    changeDue: changeDue,
    currencySymbol: currencySymbol,
  );
}
