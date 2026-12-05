import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// Plain-language failure opening a user-visible folder. Safe
/// to show as-is.
class AccessibleFolderException implements Exception {
  final String message;
  const AccessibleFolderException(this.message);
  @override
  String toString() => message;
}

/// The app-specific base used before shared storage: the
/// external files folder when available, else the documents
/// folder. Android hides this location from file managers.
Future<Directory> _legacyBase() async {
  Directory? base;
  try {
    base = await getExternalStorageDirectory();
  } catch (_) {
    base = null;
  }
  base ??= await getApplicationDocumentsDirectory();
  return base;
}

/// The old hidden location of [relativePath], for migrating
/// files left there into shared storage.
Future<Directory> legacyAppFolder(String relativePath) async {
  final base = await _legacyBase();
  return Directory('${base.path}/$relativePath');
}

/// Resolves a folder the owner can open from any file manager:
/// `<shared storage root>/<relativePath>` when the app may
/// write to shared storage, else the same path under the
/// app-specific base. The folder is created when missing.
/// Throws [AccessibleFolderException] when no folder can be
/// opened at all.
Future<Directory> resolveAccessibleFolder(
  String relativePath, {
  ExternalStorageAccess? access,
}) async {
  final storage = access ?? const ExternalStorageAccess();
  try {
    if (await storage.canWriteSharedStorage()) {
      final root = await storage.sharedStorageRoot();
      if (root != null && root.isNotEmpty) {
        final dir = Directory('$root/$relativePath');
        await dir.create(recursive: true);
        return dir;
      }
    }
  } catch (_) {
    // Fall through to the app-specific folder below.
  }
  try {
    final dir = await legacyAppFolder(relativePath);
    await dir.create(recursive: true);
    return dir;
  } catch (_) {
    throw const AccessibleFolderException('Tidak bisa membuka folder.');
  }
}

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
