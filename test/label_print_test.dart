import 'package:flutter_test/flutter_test.dart';
import 'package:ranpos/data/printer_service.dart';

void main() {
  group('label printing', () {
    test('buildLabelText has name, price, and barcode lines', () {
      final text = buildLabelText(
        name: 'Nipis Madu',
        priceMinor: 5000,
        code: 'IDR',
        symbol: 'Rp',
        barcode: '8991234567890',
      );
      expect(text, 'Nipis Madu\nRp5.000\n8991234567890');
    });

    test('buildLabelText without a barcode has two lines', () {
      final text = buildLabelText(
        name: 'Kopi',
        priceMinor: 12000,
        code: 'IDR',
        symbol: 'Rp',
      );
      expect(text, 'Kopi\nRp12.000');
    });

    test('code128Bytes builds a correct Code 128 command for 123', () {
      final bytes = code128Bytes('123');
      expect(bytes, [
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
        6,
        104,
        49,
        50,
        51,
        8,
        106,
        0x0A,
      ]);
    });

    test('code128Bytes rejects empty, long, and non-ASCII data', () {
      expect(code128Bytes(''), isNull);
      expect(code128Bytes('x' * 31), isNull);
      expect(code128Bytes('café'), isNull);
      expect(code128Bytes('x' * 30), isNotNull);
    });

    test('code128Bytes length byte matches the body', () {
      final bytes = code128Bytes('8991234567890')!;
      final header = bytes.indexOf(73);
      expect(bytes[header + 1], 16);
      expect(bytes.length, header + 2 + 16 + 1);
    });
  });
}
