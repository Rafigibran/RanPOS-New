import 'package:open_filex/open_filex.dart';

/// Plain-language install failure. The message is safe to show
/// to a shop user as-is.
class ApkInstallException implements Exception {
  final String message;
  const ApkInstallException(this.message);
  @override
  String toString() => message;
}

/// Opens a downloaded APK in the Android package installer, so
/// the user taps Install once and the new version installs
/// over the current one. No browser is involved: the file is
/// handed to the installer through the file provider, and on
/// the first update Android asks once to allow installs from
/// RanPOS. The opener is injectable so tests never touch the
/// platform channel.
class ApkInstaller {
  const ApkInstaller({
    Future<OpenResult> Function(String path, String? type)? openFile,
  }) : _openFile = openFile;

  final Future<OpenResult> Function(String path, String? type)? _openFile;

  Future<void> install(String apkPath) async {
    late final OpenResult result;
    try {
      result = _openFile != null
          ? await _openFile(apkPath, 'application/vnd.android.package-archive')
          : await OpenFilex.open(
              apkPath,
              type: 'application/vnd.android.package-archive',
            );
    } catch (_) {
      throw const ApkInstallException('Tidak bisa membuka installer.');
    }
    if (result.type == ResultType.done) return;
    switch (result.type) {
      case ResultType.permissionDenied:
        throw const ApkInstallException(
          'Izin install dari RanPOS belum aktif. Aktifkan di Pengaturan, lalu coba lagi.',
        );
      case ResultType.fileNotFound:
        throw const ApkInstallException(
          'Berkas download tidak ditemukan. Download ulang.',
        );
      default:
        throw ApkInstallException(
          result.message.isEmpty
              ? 'Tidak bisa membuka installer.'
              : result.message,
        );
    }
  }
}
