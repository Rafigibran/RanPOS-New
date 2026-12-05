import 'dart:io';
import 'package:excel/excel.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../core/money.dart';

/// Real file exports: PDF receipts and finance reports, and Excel
/// workbooks for transactions. Every export writes a file into the
/// app documents folder and returns its path. No export button in
/// the app is a dead button.
class ExportService {
  Future<String> _outPath(String fileName) async {
    final dir = await getApplicationDocumentsDirectory();
    return '${dir.path}/$fileName';
  }

  Future<String> receiptPdf({
    required String businessName,
    required String saleNumber,
    required List<Map<String, dynamic>> lines,
    required int subtotal,
    required int discount,
    required int service,
    required int tax,
    required int total,
    required String currencyCode,
    required String currencySymbol,
    String address = '',
    String phone = '',
    String email = '',
    String footer = 'Terima kasih.',
    String dateStr = '',
    String numberFormat = 'id',
    String logoPath = '',
  }) async {
    String m(int v) =>
        formatMoneyWithStyle(v, currencyCode, currencySymbol, numberFormat);
    // The logo is optional and best-effort: a missing or unreadable
    // file simply leaves the receipt without a logo.
    pw.MemoryImage? logo;
    if (logoPath.trim().isNotEmpty) {
      try {
        final bytes = await File(logoPath.trim()).readAsBytes();
        if (bytes.isNotEmpty) logo = pw.MemoryImage(bytes);
      } catch (_) {
        logo = null;
      }
    }
    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            if (logo != null) ...[
              pw.Image(logo, height: 48),
              pw.SizedBox(height: 8),
            ],
            pw.Text(
              businessName,
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
            ),
            if (address.isNotEmpty) pw.Text(address),
            if (phone.isNotEmpty) pw.Text(phone),
            if (email.isNotEmpty) pw.Text(email),
            pw.Text('Struk $saleNumber'),
            if (dateStr.isNotEmpty) pw.Text(dateStr),
            pw.SizedBox(height: 12),
            for (final line in lines)
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Expanded(
                    child: pw.Text('${line['item_name']} x${line['quantity']}'),
                  ),
                  pw.Text(
                    m((line['price_minor'] as int) * (line['quantity'] as int)),
                  ),
                ],
              ),
            pw.Divider(),
            pw.Text('Subtotal: ${m(subtotal)}'),
            if (discount > 0) pw.Text('Diskon: ${m(discount)}'),
            if (service > 0) pw.Text('Biaya layanan: ${m(service)}'),
            pw.Text('Pajak: ${m(tax)}'),
            pw.Text(
              'TOTAL: ${m(total)}',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            ),
            if (footer.isNotEmpty) ...[
              pw.SizedBox(height: 12),
              pw.Text(footer),
            ],
          ],
        ),
      ),
    );
    final path = await _outPath('struk-$saleNumber.pdf');
    await File(path).writeAsBytes(await doc.save());
    return path;
  }

  Future<String> financePdf({
    required String businessName,
    required String periodLabel,
    required Map<String, dynamic> summary,
    required String currencyCode,
    required String currencySymbol,
  }) async {
    String m(int v) => formatMoney(v, currencyCode, currencySymbol);
    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              'Laporan Keuangan',
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
            ),
            pw.Text('$businessName, periode $periodLabel'),
            pw.SizedBox(height: 12),
            pw.Text('Pendapatan: ${m(summary['revenue'] as int)}'),
            pw.Text('Harga Pokok Penjualan: ${m(summary['cogs'] as int)}'),
            pw.Text('Laba Kotor: ${m(summary['gross'] as int)}'),
            pw.Text('Diskon: ${m(summary['discounts'] as int)}'),
            pw.Text('Pajak: ${m(summary['tax'] as int)}'),
            pw.Text(
              'LABA BERSIH: ${m(summary['net'] as int)}',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 8),
            pw.Text('Transaksi: ${summary['orders']}'),
            pw.Text('Item terjual: ${summary['items']}'),
            pw.Text('Nilai retur: ${m(summary['returns'] as int)}'),
          ],
        ),
      ),
    );
    final path = await _outPath('laporan-keuangan.pdf');
    await File(path).writeAsBytes(await doc.save());
    return path;
  }

  Future<String> transactionsExcel(List<Map<String, dynamic>> rows) async {
    final excel = Excel.createExcel();
    final sheet = excel['Transaksi'];
    sheet.appendRow([
      TextCellValue('Nomor'),
      TextCellValue('Tanggal'),
      TextCellValue('Tipe'),
      TextCellValue('Status'),
      TextCellValue('Status Bayar'),
      TextCellValue('Total'),
      TextCellValue('Metode'),
      TextCellValue('Dibayar'),
    ]);
    for (final r in rows) {
      sheet.appendRow([
        TextCellValue('${r['display_number'] ?? ''}'),
        TextCellValue('${r['created_at'] ?? ''}'),
        TextCellValue('${r['order_type'] ?? ''}'),
        TextCellValue('${r['order_status'] ?? ''}'),
        TextCellValue('${r['payment_status'] ?? ''}'),
        IntCellValue((r['total_minor'] as int?) ?? 0),
        TextCellValue('${r['method'] ?? ''}'),
        IntCellValue((r['amount_minor'] as int?) ?? 0),
      ]);
    }
    final bytes = excel.save();
    final path = await _outPath('laporan-transaksi.xlsx');
    await File(path).writeAsBytes(bytes!);
    return path;
  }

  Future<String> productsCsv(List<Map<String, dynamic>> products) async {
    final buf = StringBuffer(
      'name,sku,barcode,category,price_minor,cost_minor,stock,unit,brand\n',
    );
    String cell(Object? v) {
      final s = (v ?? '').toString().replaceAll('"', '""');
      return '"$s"';
    }

    for (final p in products) {
      buf.writeln(
        [
          cell(p['name']),
          cell(p['sku']),
          cell(p['barcode']),
          cell(p['category_id']),
          cell(p['price_minor']),
          cell(p['cost_minor']),
          cell(p['stock_quantity']),
          cell(p['unit']),
          cell(p['brand']),
        ].join(','),
      );
    }
    final path = await _outPath('produk.csv');
    await File(path).writeAsString(buf.toString());
    return path;
  }
}

/// Bluetooth printing is implemented in printer_service.dart with
/// the device Bluetooth stack and the saved printer from the local
/// database. It has not been verified on a real printer yet, so the
/// printer settings screen always shows the live connection status
/// and the app never claims a print happened without a device test.
class BluetoothPrinterStatus {
  static const bool verifiedOnDevice = false;
  static const String statusMessage =
      'Cetak Bluetooth belum diuji di printer sungguhan. Periksa status printer di Pengaturan Printer, lalu cetak satu struk percobaan.';
}
