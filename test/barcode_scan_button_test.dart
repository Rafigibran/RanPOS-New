import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The Barcode field in the Tambah Menu / Edit Produk dialog scans
/// with the camera: the same BarcodeScanPage the cashier screen
/// already uses, wired to fill the field with the scanned code.
void main() {
  test('the product form scans barcodes with the camera', () {
    final products = File('lib/ui/screens/products.dart').readAsStringSync();
    expect(products, contains("import 'barcode_scan.dart';"));
    expect(products, contains('BarcodeScanPage()'));
    expect(products, contains('Icons.qr_code_scanner'));
    expect(products, contains('barcode.text = scanned;'));
  });

  test('the scanner returns the scanned code to its caller', () {
    final scanner = File('lib/ui/screens/barcode_scan.dart').readAsStringSync();
    expect(scanner, contains('Navigator.of(context).pop(code);'));
    expect(scanner, contains('MobileScanner'));
  });

  test('the camera permission is declared for Android', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    expect(manifest, contains('android.permission.CAMERA'));
  });
}
