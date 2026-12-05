import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// One GitHub release, reduced to what the update dialog needs.
class ReleaseInfo {
  /// The release tag as published, for example `v2.5.0+26`.
  final String tag;

  /// Where the Download button goes: the APK asset's direct
  /// download link. A release without an APK file never
  /// produces a [ReleaseInfo].
  final String downloadUrl;

  const ReleaseInfo({required this.tag, required this.downloadUrl});
}

enum UpdateStatus {
  /// The installed build is current, or newer than the release.
  upToDate,

  /// A newer release exists and carries an APK file.
  available,

  /// A newer release exists but carries no APK file, so there
  /// is nothing to download directly. No dialog is shown.
  noApk,

  /// The check could not run: no internet, no releases yet, or
  /// an unexpected response. Never shown to the user as an error.
  unavailable,
}

class UpdateCheckResult {
  final UpdateStatus status;
  final ReleaseInfo? release;
  const UpdateCheckResult(this.status, [this.release]);
}

/// Numeric version comparison for tags like `v2.5.0+26`,
/// `2.5.0`, or `v2.5.0`. The leading `v` is ignored, the core
/// is compared segment by segment, and the build number after
/// `+` breaks ties. Returns a negative number when [a] is older
/// than [b], zero when they match, positive when [a] is newer.
int compareVersions(String a, String b) {
  List<int> coreParts(String v) {
    final core = v
        .trim()
        .replaceFirst(RegExp(r'^v', caseSensitive: false), '')
        .split('+')
        .first;
    return core.split('.').map((e) => int.tryParse(e) ?? 0).toList();
  }

  int buildOf(String v) {
    final split = v.split('+');
    if (split.length < 2) return 0;
    return int.tryParse(split.last.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
  }

  final aParts = coreParts(a);
  final bParts = coreParts(b);
  for (var i = 0; i < 3; i++) {
    final aPart = i < aParts.length ? aParts[i] : 0;
    final bPart = i < bParts.length ? bParts[i] : 0;
    if (aPart != bPart) return aPart.compareTo(bPart);
  }
  return buildOf(a).compareTo(buildOf(b));
}

/// How a response body is fetched, injectable so tests can fake
/// the network without touching it.
typedef FetchBody = Future<String> Function(Uri uri);

Future<String> _defaultFetch(Uri uri) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final request = await client
        .getUrl(uri)
        .timeout(const Duration(seconds: 8));
    request.headers.set('User-Agent', 'RanPOS');
    request.headers.set('Accept', 'application/vnd.github+json');
    final response = await request.close().timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) {
      throw HttpException('GitHub returned ${response.statusCode}');
    }
    return await response
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 8));
  } finally {
    client.close();
  }
}

/// Checks the latest GitHub release of this app against the
/// installed version. Every failure collapses to
/// [UpdateStatus.unavailable]: an offline phone must never see
/// an error, and the dialog only ever appears when a newer
/// release is confirmed.
class UpdateChecker {
  static const repo = 'Rafigibran/RanPOS-New';
  static final latestReleaseUri = Uri.parse(
    'https://api.github.com/repos/$repo/releases/latest',
  );

  final FetchBody _fetch;

  UpdateChecker({FetchBody? fetchBody}) : _fetch = fetchBody ?? _defaultFetch;

  Future<UpdateCheckResult> check(String currentVersion) async {
    try {
      final body = await _fetch(
        latestReleaseUri,
      ).timeout(const Duration(seconds: 12));
      final json = jsonDecode(body);
      if (json is! Map<String, dynamic>) {
        return const UpdateCheckResult(UpdateStatus.unavailable);
      }
      final tag = (json['tag_name'] as String?)?.trim();
      if (tag == null || tag.isEmpty) {
        return const UpdateCheckResult(UpdateStatus.unavailable);
      }
      if (compareVersions(tag, currentVersion) <= 0) {
        return const UpdateCheckResult(UpdateStatus.upToDate);
      }
      // Direct download only: the dialog's Download button must
      // start the APK download, never open the release page. A
      // newer release without an APK file shows no dialog.
      String? apkUrl;
      final assets = json['assets'];
      if (assets is List) {
        for (final asset in assets) {
          if (asset is Map) {
            final name = (asset['name'] as String?) ?? '';
            final assetUrl = asset['browser_download_url'] as String?;
            if (name.toLowerCase().endsWith('.apk') &&
                assetUrl != null &&
                assetUrl.isNotEmpty) {
              apkUrl = assetUrl;
              break;
            }
          }
        }
      }
      if (apkUrl == null) {
        return const UpdateCheckResult(UpdateStatus.noApk);
      }
      return UpdateCheckResult(
        UpdateStatus.available,
        ReleaseInfo(tag: tag, downloadUrl: apkUrl),
      );
    } catch (_) {
      return const UpdateCheckResult(UpdateStatus.unavailable);
    }
  }
}
