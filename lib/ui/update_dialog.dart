import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../data/update_check.dart';
import 'update_download_dialog.dart';

/// The update dialog, in the same AlertDialog shape as the
/// app's confirm dialogs. Returns true when the user taps
/// Download, false otherwise. Download opens the in-app
/// download dialog; the browser is never involved.
Future<bool> showUpdateDialog(
  BuildContext context, {
  required ReleaseInfo release,
  required String currentVersion,
}) async {
  final download = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Pembaruan tersedia'),
      content: Text(
        'RanPOS ${release.tag} sudah tersedia. '
        'Kamu memakai $currentVersion.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Nanti'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Download'),
        ),
      ],
    ),
  );
  return download == true;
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
    final download = await showUpdateDialog(
      context,
      release: result.release!,
      currentVersion: current,
    );
    if (download && context.mounted) {
      await showUpdateDownloadDialog(context, release: result.release!);
    }
  } catch (_) {
    // The update check must never disturb the cashier.
  }
}
