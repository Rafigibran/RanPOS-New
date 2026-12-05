import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../data/apk_download.dart';
import '../data/apk_install.dart';
import '../data/update_check.dart';

enum _DownloadState { downloading, done, error }

/// The in-app update flow: the APK downloads here with a
/// progress bar, and the Install button hands the finished
/// file to the Android installer. The browser is never opened.
/// The dialog cannot be dismissed by tapping outside while a
/// download runs; Batal cancels the download.
Future<void> showUpdateDownloadDialog(
  BuildContext context, {
  required ReleaseInfo release,
  ApkDownloader? downloader,
  ApkInstaller? installer,
  File? destination,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _UpdateDownloadDialog(
      release: release,
      downloader: downloader ?? ApkDownloader(),
      installer: installer ?? const ApkInstaller(),
      destination: destination,
    ),
  );
}

class _UpdateDownloadDialog extends StatefulWidget {
  final ReleaseInfo release;
  final ApkDownloader downloader;
  final ApkInstaller installer;
  final File? destination;

  const _UpdateDownloadDialog({
    required this.release,
    required this.downloader,
    required this.installer,
    this.destination,
  });

  @override
  State<_UpdateDownloadDialog> createState() => _UpdateDownloadDialogState();
}

class _UpdateDownloadDialogState extends State<_UpdateDownloadDialog> {
  _DownloadState _state = _DownloadState.downloading;
  int _received = 0;
  int? _total;
  String? _error;
  String? _installError;
  bool _installing = false;
  File? _file;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    if (_state == _DownloadState.downloading) {
      widget.downloader.cancel();
    }
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _state = _DownloadState.downloading;
      _received = 0;
      _total = null;
      _error = null;
      _installError = null;
    });
    try {
      final destination =
          widget.destination ??
          File('${(await getTemporaryDirectory()).path}/ranpos-update.apk');
      final file = await widget.downloader.download(
        url: Uri.parse(widget.release.downloadUrl),
        destination: destination,
        onProgress: (received, total) {
          if (mounted) {
            setState(() {
              _received = received;
              _total = total;
            });
          }
        },
      );
      if (!mounted) return;
      setState(() {
        _file = file;
        _state = _DownloadState.done;
      });
    } on DownloadCancelled {
      // The dialog is already closing; nothing to show.
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _state = _DownloadState.error;
        _error = e is HttpException
            ? 'Tidak bisa mengunduh. Periksa internet lalu coba lagi.'
            : 'Download gagal. Coba lagi.';
      });
    }
  }

  Future<void> _install() async {
    final file = _file;
    if (file == null || _installing) return;
    setState(() {
      _installing = true;
      _installError = null;
    });
    try {
      await widget.installer.install(file.path);
      if (mounted) Navigator.pop(context);
    } on ApkInstallException catch (e) {
      if (!mounted) return;
      setState(() {
        _installing = false;
        _installError = e.message;
      });
    }
  }

  String _mb(int bytes) => (bytes / 1048576).toStringAsFixed(1);

  String get _title {
    switch (_state) {
      case _DownloadState.downloading:
        return 'Mengunduh pembaruan';
      case _DownloadState.done:
        return 'Pembaruan siap dipasang';
      case _DownloadState.error:
        return 'Download gagal';
    }
  }

  @override
  Widget build(BuildContext context) {
    final percent = _total != null && _total! > 0
        ? (_received / _total!).clamp(0.0, 1.0)
        : null;
    return AlertDialog(
      title: Text(_title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('RanPOS ${widget.release.tag}'),
          const SizedBox(height: 14),
          if (_state == _DownloadState.downloading) ...[
            LinearProgressIndicator(value: percent),
            const SizedBox(height: 10),
            Text(
              _total == null
                  ? 'Mengunduh... ${_mb(_received)} MB'
                  : 'Mengunduh... ${_mb(_received)} MB dari ${_mb(_total!)} MB (${((percent ?? 0) * 100).round()}%)',
            ),
          ],
          if (_state == _DownloadState.done) ...[
            const Text(
              'Download selesai. Tekan Install untuk memasang versi baru.',
            ),
            if (_installError != null) ...[
              const SizedBox(height: 10),
              Text(
                _installError!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
          if (_state == _DownloadState.error) ...[
            Text(_error ?? 'Download gagal. Coba lagi.'),
          ],
        ],
      ),
      actions: [
        if (_state == _DownloadState.downloading)
          TextButton(
            onPressed: () {
              widget.downloader.cancel();
              Navigator.pop(context);
            },
            child: const Text('Batal'),
          ),
        if (_state == _DownloadState.done) ...[
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Nanti'),
          ),
          ElevatedButton(
            onPressed: _installing ? null : _install,
            child: Text(_installing ? 'Membuka...' : 'Install'),
          ),
        ],
        if (_state == _DownloadState.error) ...[
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Tutup'),
          ),
          ElevatedButton(onPressed: _start, child: const Text('Coba lagi')),
        ],
      ],
    );
  }
}
