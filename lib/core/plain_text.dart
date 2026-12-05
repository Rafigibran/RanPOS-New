// Plain-language user messages. Technical detail stays in code
// comments, owner documents and the activity log. Anything shown
// to a shop user goes through [cleanUserMessage] first, so a
// database, network or platform error never leaks jargon into
// the shop floor. New UI text must use these plain sentences
// and must not invent new technical terms.
String cleanUserMessage(Object error) {
  if (error is String) return _clean(error);
  final raw = error.toString();
  return _clean(raw);
}

String _clean(String raw) {
  var text = raw.trim();
  if (text.startsWith('Exception: ')) {
    text = text.substring('Exception: '.length);
  }
  if (text.startsWith('Exception(')) {
    text = text
        .replaceFirst(RegExp(r'^Exception\('), '')
        .replaceAll(RegExp(r'\)$'), '');
  }
  final lower = text.toLowerCase();
  if (lower.contains('batas paket') ||
      lower.contains('upgrade paket') ||
      lower.contains('maksimal') ||
      lower.contains('persetujuan') ||
      lower.contains('stok tidak cukup') ||
      lower.contains('stok habis') ||
      lower.contains('shift') ||
      lower.contains('akun terkunci') ||
      lower.contains('pin salah') ||
      lower.contains('kata sandi salah') ||
      lower.contains('pembayaran gagal') ||
      lower.contains('sudah terdaftar') ||
      lower.contains('belum dikonfirmasi') ||
      lower.contains('kotak masuk') ||
      lower.contains('data pemilik belum ada') ||
      lower.contains('akun lama') ||
      lower.contains('coba lagi')) {
    return text;
  }
  if (lower.contains('socket') ||
      lower.contains('network') ||
      lower.contains('connection') ||
      lower.contains('timeout') ||
      lower.contains('host lookup') ||
      lower.contains('failed host')) {
    return 'Periksa koneksi internet, lalu coba lagi.';
  }
  if (lower.contains('permission') || lower.contains('denied')) {
    return 'Izin belum diberikan. Izinkan dulu di pengaturan HP, lalu coba lagi.';
  }
  if (lower.contains('not found') || lower.contains('no such')) {
    return 'Data tidak ditemukan. Muat ulang halaman, lalu coba lagi.';
  }
  if (lower.contains('unique') || lower.contains('already exists')) {
    return 'Data sudah ada. Gunakan nama atau kode yang berbeda.';
  }
  if (lower.contains('database') ||
      lower.contains('sqflite') ||
      lower.contains('supabase') ||
      lower.contains('github') ||
      lower.contains('edge function') ||
      lower.contains('secret') ||
      lower.contains('dart-define') ||
      lower.contains('idempotency') ||
      lower.contains('rls') ||
      lower.contains('status code') ||
      lower.contains('platformexception') ||
      lower.contains('missingpluginexception')) {
    return 'Terjadi kesalahan. Coba lagi nanti. Bila masih gagal, hubungi pemilik usaha.';
  }
  if (text.length > 140) {
    return 'Terjadi kesalahan. Coba lagi nanti.';
  }
  return text.isEmpty ? 'Terjadi kesalahan. Coba lagi nanti.' : text;
}

/// Words that must never appear in user-visible strings in lib/ui
/// or in messages thrown to the UI from lib/data. Code comments,
/// identifiers and owner documents are allowed to use them.
const List<String> bannedUiWords = [
  'Edge Function',
  'edge function',
  'Supabase',
  'GitHub Secrets',
  'GitHub',
  'dart-define',
  'idempotency',
  'sync_status',
  'SakuRupiah',
  'SekaliPay',
  'RLS',
  'Exception:',
  'PlatformException',
  'sqflite',
  'Fase 1',
  'stub',
  'TODO',
];

/// Short date text from a saved format setting. Supported formats:
/// dd/mm/yyyy, mm/dd/yyyy and yyyy-mm-dd. Anything else falls back
/// to dd/mm/yyyy. No external date package is needed.
String formatDateText(DateTime date, String format) {
  final d = date.day.toString().padLeft(2, '0');
  final m = date.month.toString().padLeft(2, '0');
  final y = date.year.toString();
  switch (format) {
    case 'mm/dd/yyyy':
      return '$m/$d/$y';
    case 'yyyy-mm-dd':
      return '$y-$m-$d';
    default:
      return '$d/$m/$y';
  }
}

String formatClock(DateTime date) =>
    '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
