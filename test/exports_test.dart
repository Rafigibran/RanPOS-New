import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ranpos/data/exports.dart';
import 'package:ranpos/data/external_storage.dart';

class FakeStorageAccess extends ExternalStorageAccess {
  FakeStorageAccess({required this.granted, this.root});

  final bool granted;
  final String? root;

  @override
  Future<bool> canWriteSharedStorage() async => granted;

  @override
  Future<String?> sharedStorageRoot() async => root;
}

void main() {
  late Directory dir;
  late ExportService service;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ranpos-export-');
    service = ExportService(directoryProvider: () async => dir);
  });

  tearDown(() async {
    await dir.delete(recursive: true);
  });

  test('receiptPdf writes a PDF file', () async {
    final path = await service.receiptPdf(
      businessName: 'Toko Uji',
      saleNumber: 'RAN-1',
      lines: [
        {'item_name': 'Nipis Madu', 'quantity': 2, 'price_minor': 5000},
      ],
      subtotal: 10000,
      discount: 0,
      service: 0,
      tax: 1000,
      total: 11000,
      currencyCode: 'IDR',
      currencySymbol: 'Rp',
    );
    expect(path, '${dir.path}/struk-RAN-1.pdf');
    final bytes = await File(path).readAsBytes();
    expect(bytes.length, greaterThan(0));
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
  });

  test('financePdf writes a PDF file', () async {
    final path = await service.financePdf(
      businessName: 'Toko Uji',
      periodLabel: 'Januari',
      summary: {
        'revenue': 100000,
        'cogs': 40000,
        'gross': 60000,
        'discounts': 0,
        'tax': 10000,
        'net': 50000,
        'orders': 3,
        'items': 5,
        'returns': 0,
      },
      currencyCode: 'IDR',
      currencySymbol: 'Rp',
    );
    expect(path, '${dir.path}/laporan-keuangan.pdf');
    expect(await File(path).length(), greaterThan(0));
  });

  test('transactionsExcel writes a workbook', () async {
    final path = await service.transactionsExcel([
      {
        'display_number': 'RAN-1',
        'created_at': '2026-12-06',
        'order_type': 'dine_in',
        'order_status': 'completed',
        'payment_status': 'paid',
        'total_minor': 11000,
        'method': 'tunai',
        'amount_minor': 11000,
      },
    ]);
    expect(path, '${dir.path}/laporan-transaksi.xlsx');
    expect(await File(path).length(), greaterThan(0));
  });

  test('productsCsv writes the header and one quoted row', () async {
    final path = await service.productsCsv([
      {
        'name': 'Nipis "Madu"',
        'sku': 'SKU1',
        'barcode': '123',
        'category_id': 'minuman',
        'price_minor': 5000,
        'cost_minor': 3400,
        'stock_quantity': 10,
        'unit': 'pcs',
        'brand': '',
      },
    ]);
    final text = await File(path).readAsString();
    expect(
      text,
      'name,sku,barcode,category,price_minor,cost_minor,stock,unit,brand\n'
      '"Nipis ""Madu""","SKU1","123","minuman","5000","3400","10","pcs",""\n',
    );
  });

  test('transactionsCsv keeps the report columns', () async {
    final path = await service.transactionsCsv([
      {
        'display_number': 'RAN-1',
        'created_at': '2026-12-06',
        'order_type': 'dine_in',
        'order_status': 'completed',
        'payment_status': 'paid',
        'total_minor': 11000,
        'method': 'tunai',
        'amount_minor': 11000,
        'pay_status': 'lunas',
        'paid_at': '2026-12-06',
      },
    ]);
    final text = await File(path).readAsString();
    expect(
      text,
      'order_number,created_at,order_type,order_status,payment_status,total_minor,method,amount_minor,payment_row_status,paid_at\n'
      '"RAN-1","2026-12-06","dine_in","completed","paid","11000","tunai","11000","lunas","2026-12-06"\n',
    );
  });

  test('shared storage root puts exports under RanPOS/Export', () async {
    final root = await Directory.systemTemp.createTemp('ranpos-shared-');
    try {
      final shared = ExportService(
        storageAccess: FakeStorageAccess(granted: true, root: root.path),
      );
      final path = await shared.productsCsv([]);
      expect(path, '${root.path}/RanPOS/Export/produk.csv');
      expect(await File(path).exists(), isTrue);
    } finally {
      await root.delete(recursive: true);
    }
  });
}
