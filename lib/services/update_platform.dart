import 'package:flutter/services.dart';

/// What the update needs from Android. Replaced by a fake in tests.
abstract interface class UpdatePlatform {
  /// versionCode of the installed app, or null when unknown.
  Future<int?> installedBuild();

  /// Where the APK must be saved. Always the same file in the app cache.
  Future<String> apkPath();

  /// Opens the Android installer for the file at [path].
  Future<void> install(String path);
}

/// Answered by MainActivity.kt.
class ChannelUpdatePlatform implements UpdatePlatform {
  const ChannelUpdatePlatform();

  static const MethodChannel channel = MethodChannel('hymn/app_update');

  @override
  Future<int?> installedBuild() => channel.invokeMethod<int>('installedBuild');

  @override
  Future<String> apkPath() async =>
      (await channel.invokeMethod<String>('apkPath'))!;

  @override
  Future<void> install(String path) =>
      channel.invokeMethod<void>('install', path);
}
