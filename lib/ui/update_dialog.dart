import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/update_check.dart';

/// The update dialog, in the same AlertDialog shape as the
/// app's confirm dialogs. The Download action is injected so
/// tests can observe it without opening a browser.
Future<void> showUpdateDialog(
  BuildContext context, {
  required ReleaseInfo release,
  required String currentVersion,
  required Future<void> Function(String url) onDownload,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Pembaruan tersedia'),
      content: Text(
        'RanPOS ${release.tag} sudah tersedia. '
        'Kamu memakai $currentVersion.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Nanti'),
        ),
        ElevatedButton(
          onPressed: () async {
            Navigator.pop(ctx);
            await onDownload(release.downloadUrl);
          },
          child: const Text('Download'),
        ),
      ],
    ),
  );
}

Future<void> _openDownloadUrl(String url) async {
  final uri = Uri.parse(url);
  if (await canLaunchUrl(uri)) {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}

/// The installed version string in the same shape as a release
/// tag, for example `2.5.0+26`.
Future<String> currentVersionString() async {
  final info = await PackageInfo.fromPlatform();
  return '${info.version}+${info.buildNumber}';
}

/// Checks once per app launch and shows the dialog only when a
/// newer release is confirmed. Silent in every other case:
/// offline, no releases yet, or any failure. Safe to call on
/// every start; the guard makes repeat calls a no-op.
bool _checkedThisLaunch = false;

Future<void> maybeShowUpdateDialog(
  BuildContext context, {
  UpdateChecker? checker,
}) async {
  if (_checkedThisLaunch) return;
  _checkedThisLaunch = true;
  try {
    final current = await currentVersionString();
    final result = await (checker ?? UpdateChecker()).check(current);
    if (result.status != UpdateStatus.available ||
        result.release == null ||
        !context.mounted) {
      return;
    }
    await showUpdateDialog(
      context,
      release: result.release!,
      currentVersion: current,
      onDownload: _openDownloadUrl,
    );
  } catch (_) {
    // The update check must never disturb the cashier.
  }
}
