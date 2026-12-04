// Receipt text builder, used for the on-screen receipt, the PDF
// receipt and the WhatsApp/email share text. No long dash characters
// are used in receipt output.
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
  String footer = 'Terima kasih.',
}) {
  final b = StringBuffer();
  b.writeln(businessName);
  if (address.isNotEmpty) b.writeln(address);
  if (phone.isNotEmpty) b.writeln(phone);
  b.writeln('No: $saleNumber');
  b.writeln('Tanggal: $createdAt');
  b.writeln('Kasir: $cashier');
  b.writeln('--------------------------------');
  for (final line in lines) {
    b.writeln(line.name);
    b.writeln(
      '  ${line.qty} x $currencySymbol${line.price} = $currencySymbol${line.total}',
    );
  }
  b.writeln('--------------------------------');
  b.writeln('Subtotal: $currencySymbol$subtotal');
  if (discount > 0) b.writeln('Diskon: -$currencySymbol$discount');
  if (service > 0) b.writeln('Biaya layanan: $currencySymbol$service');
  if (tax > 0) b.writeln('Pajak: $currencySymbol$tax');
  b.writeln('TOTAL: $currencySymbol$total');
  for (final p in payments) {
    b.writeln('${p.method}: $currencySymbol${p.amount}');
  }
  if (changeDue > 0) b.writeln('Kembalian: $currencySymbol$changeDue');
  b.writeln(footer);
  return b.toString();
}
