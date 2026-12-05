import 'package:flutter/services.dart';

/// Talks to the small storage channel in MainActivity. Every
/// call fails soft: on a platform without the channel, or when
/// anything goes wrong, the answers mean "no access", and the
/// backup folder falls back to the app-specific location.
class ExternalStorageAccess {
  const ExternalStorageAccess({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('ranpos/storage');

  final MethodChannel _channel;

  /// True when the app may write to the shared storage root:
  /// Android 10 and below (legacy storage), or Android 11 and
  /// above with the all-files-access permission granted.
  Future<bool> canWriteSharedStorage() async {
    try {
      return await _channel.invokeMethod<bool>('canWriteSharedStorage') ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// The shared storage root, `/storage/emulated/0` on a phone,
  /// or null when the channel is unavailable.
  Future<String?> sharedStorageRoot() async {
    try {
      return await _channel.invokeMethod<String>('sharedStorageRoot');
    } catch (_) {
      return null;
    }
  }

  /// Opens the system page where the user grants RanPOS
  /// all-files access. Never throws.
  Future<void> openManageStorageSettings() async {
    try {
      await _channel.invokeMethod<void>('openManageStorageSettings');
    } catch (_) {}
  }
}
