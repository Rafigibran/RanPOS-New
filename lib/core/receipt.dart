// Receipt text builder, used for the on-screen receipt, the PDF
// receipt and the WhatsApp/email share text. No long dash characters
// are used in receipt output.
//
// Every field the owner fills in Settings under Usaha and Struk
// dan transaksi lands here: business name, address, phone, email,
// receipt footer, and the date and number formats. A field left
// empty in Settings is simply left off the receipt.

import 'money.dart';

/// Display label for a stored payment method code. Both
/// spellings of cash found in stored rows are covered.
String paymentMethodLabel(String method) => switch (method) {
  'cash' || 'tunai' => 'Tunai',
  'qris' => 'QRIS',
  'transfer' => 'Transfer Bank',
  'card' || 'kartu' => 'Kartu',
  'ewallet' => 'E-Wallet',
  _ => method,
};

/// Formats a date and time with the date-format setting from
/// Settings ('dd/mm/yyyy', 'mm/dd/yyyy', 'yyyy-mm-dd'). The time
/// part is always 24-hour HH:mm. Unknown values fall back to
/// day/month/year.
String formatReceiptDate(DateTime dt, String dateFormat) {
  final d = dt.day.toString().padLeft(2, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final y = dt.year.toString();
  final time =
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  final date = switch (dateFormat) {
    'mm/dd/yyyy' => '$m/$d/$y',
    'yyyy-mm-dd' => '$y-$m-$d',
    _ => '$d/$m/$y',
  };
  return '$date $time';
}

String buildReceiptText({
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
  int debtRemaining = 0,
}) {
  String m(int v) =>
      formatMoneyWithStyle(v, currencyCode, currencySymbol, numberFormat);
  final b = StringBuffer();
  b.writeln(businessName);
  if (address.isNotEmpty) b.writeln(address);
  if (phone.isNotEmpty) b.writeln(phone);
  if (email.isNotEmpty) b.writeln(email);
  b.writeln('No: $saleNumber');
  b.writeln('Tanggal: $createdAt');
  b.writeln('Kasir: $cashier');
  b.writeln('--------------------------------');
  for (final line in lines) {
    b.writeln(line.name);
    b.writeln('  ${line.qty} x ${m(line.price)} = ${m(line.total)}');
  }
  b.writeln('--------------------------------');
  b.writeln('Subtotal: ${m(subtotal)}');
  if (discount > 0) b.writeln('Diskon: -${m(discount)}');
  if (service > 0) b.writeln('Biaya layanan: ${m(service)}');
  if (tax > 0) b.writeln('Pajak: ${m(tax)}');
  b.writeln('TOTAL: ${m(total)}');
  for (final p in payments) {
    b.writeln('${paymentMethodLabel(p.method)}: ${m(p.amount)}');
  }
  if (debtRemaining > 0) b.writeln('Sisa hutang: ${m(debtRemaining)}');
  if (changeDue > 0) b.writeln('Kembalian: ${m(changeDue)}');
  b.writeln(footer);
  return b.toString();
}
