import 'package:flutter/foundation.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import '../core/money.dart';
import '../core/receipt.dart';
import 'store.dart';
import 'pos_service.dart';

/// Text lines of a product label: name, price, and the barcode
/// number when the product has one. The barcode number is
/// printed as text even when the barcode graphic below it is
/// printed too, so the number stays readable when a scanner
/// cannot read the graphic.
String buildLabelText({
  required String name,
  required int priceMinor,
  required String code,
  required String symbol,
  String? barcode,
  String numberFormat = 'id',
}) {
  final lines = [
    name,
    formatMoneyWithStyle(priceMinor, code, symbol, numberFormat),
  ];
  final number = (barcode ?? '').trim();
  if (number.isNotEmpty) lines.add(number);
  return lines.join('\n');
}

/// ESC/POS bytes for a Code 128 barcode graphic: init, bar
/// height and width, human readable text below the bars, then
/// the GS k command with a correct length byte, Code 128-B
/// start, data, checksum, and stop. Returns null when the data
/// cannot be a Code 128-B barcode: empty, longer than 30
/// characters, or holding characters outside printable ASCII.
/// Callers fall back to the barcode number as text in that
/// case. Untested on a real printer: the bytes follow the
/// ESC/POS command set, but no printer here has printed them.
List<int>? code128Bytes(String data) {
  if (data.isEmpty || data.length > 30) return null;
  final units = data.codeUnits;
  if (units.any((u) => u < 32 || u > 126)) return null;
  final body = <int>[104];
  var checksum = 104;
  for (var i = 0; i < units.length; i++) {
    final value = units[i] - 32;
    body.add(units[i]);
    checksum += (i + 1) * value;
  }
  body.add(checksum % 103);
  body.add(106);
  return [
    0x1B,
    0x40,
    0x1D,
    0x68,
    100,
    0x1D,
    0x77,
    2,
    0x1D,
    0x48,
    2,
    0x1D,
    0x6B,
    73,
    body.length,
    ...body,
    0x0A,
  ];
}

/// Real Bluetooth thermal printing through the device Bluetooth
/// stack. Every call returns a plain result and never claims a
/// print happened when the printer did not accept the text.
/// Printing is only attempted on a real Android device; on web
/// and desktop the methods report that the printer is not ready.
///
/// Every plugin call carries a timeout: print_bluetooth_thermal
/// 1.2.1 can wait forever when the Bluetooth permission is missing
/// on Android 12 and newer (fixed upstream in 1.2.4, which needs
/// Flutter 3.44, newer than this project's 3.38). A hung call must
/// turn into a plain "try again" message, never a frozen screen.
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
      final enabled = await PrintBluetoothThermal.bluetoothEnabled.timeout(
        const Duration(seconds: 10),
      );
      if (!enabled) {
        return const PrinterResult(
          false,
          'Bluetooth HP belum menyala. Nyalakan Bluetooth, lalu coba lagi.',
        );
      }
      final connected = await PrintBluetoothThermal.connectionStatus.timeout(
        const Duration(seconds: 10),
      );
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
      final list = await PrintBluetoothThermal.pairedBluetooths.timeout(
        const Duration(seconds: 15),
      );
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
      final ok = await PrintBluetoothThermal.connect(
        macPrinterAddress: mac,
      ).timeout(const Duration(seconds: 20));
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
      await PrintBluetoothThermal.disconnect.timeout(
        const Duration(seconds: 10),
      );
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
        ).timeout(const Duration(seconds: 15));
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

  /// Print one product label: name and price as text, then the
  /// Code 128 barcode graphic when the barcode number can be
  /// one. Products without a barcode get the text lines only.
  /// The barcode graphic is untested on a real printer.
  Future<PrinterResult> printProductLabel({
    required String name,
    required int priceMinor,
    required String code,
    required String symbol,
    String? barcode,
    String numberFormat = 'id',
  }) async {
    final status = await checkStatus();
    if (!status.ok) return status;
    try {
      final text = buildLabelText(
        name: name,
        priceMinor: priceMinor,
        code: code,
        symbol: symbol,
        barcode: barcode,
        numberFormat: numberFormat,
      );
      for (final line in text.split('\n')) {
        final ok = await PrintBluetoothThermal.writeString(
          printText: PrintTextSize(size: 2, text: '$line\n'),
        ).timeout(const Duration(seconds: 15));
        if (!ok) {
          return const PrinterResult(
            false,
            'Printer tidak menerima label. Periksa kertas dan koneksi, lalu coba lagi.',
          );
        }
      }
      final barcodeBytes = barcode == null
          ? null
          : code128Bytes(barcode.trim());
      if (barcodeBytes != null) {
        final ok = await PrintBluetoothThermal.writeBytes(
          barcodeBytes,
        ).timeout(const Duration(seconds: 15));
        if (!ok) {
          return const PrinterResult(
            false,
            'Printer tidak menerima barcode label. Periksa kertas dan koneksi, lalu coba lagi.',
          );
        }
      }
      return const PrinterResult(true, 'Label terkirim ke printer.');
    } catch (_) {
      return const PrinterResult(
        false,
        'Label gagal dicetak. Coba lagi nanti.',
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
    String email = '',
    String footer = 'Terima kasih.',
    String currencyCode = 'IDR',
    String numberFormat = 'id',
  }) => buildReceiptText(
    businessName: businessName,
    address: address,
    phone: phone,
    email: email,
    footer: footer,
    currencyCode: currencyCode,
    numberFormat: numberFormat,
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
