import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/update_info.dart';
import '../services/update_platform.dart';

typedef DownloadProgress = void Function(int received, int? total);

/// Finds and downloads a newer APK. Uses its own HTTP clients, never the
/// ApiClient, so no login token can reach these requests.
class AppUpdater {
  const AppUpdater({
    this.platform = const ChannelUpdatePlatform(),
    http.Client Function() newClient = http.Client.new,
    bool isWeb = kIsWeb,
  })  : _newClient = newClient,
        _isWeb = isWeb;

  static const String versionUrl =
      'https://www.score-hymn.com/app/version.json';

  /// Limit for the whole version request, and for each silence while
  /// downloading.
  static const Duration timeout = Duration(seconds: 15);

  final UpdatePlatform platform;
  final http.Client Function() _newClient;
  final bool _isWeb;

  // A browser on Android also reports TargetPlatform.android.
  bool get _isSupported =>
      !_isWeb && defaultTargetPlatform == TargetPlatform.android;

  /// The newer version, or null when there is none or anything went wrong.
  Future<UpdateInfo?> check() async {
    if (!_isSupported) return null;
    try {
      final installed = await platform.installedBuild();
      if (installed == null) return null;
      final info = await _fetchInfo();
      return info != null && info.build > installed ? info : null;
    } catch (e) {
      debugPrint('update check failed: $e');
      return null;
    }
  }

  Future<UpdateInfo?> _fetchInfo() async {
    final client = _newClient();
    try {
      final response = await client.get(Uri.parse(versionUrl)).timeout(timeout);
      if (response.statusCode != 200) return null;
      return UpdateInfo.tryParse(jsonDecode(utf8.decode(response.bodyBytes)));
    } finally {
      client.close();
    }
  }

  ApkDownload download(UpdateInfo info) => ApkDownload._(
        client: _newClient(),
        platform: platform,
        url: info.apkUrl,
      );
}

/// A single download attempt. Every way it can end goes through [_finish].
class ApkDownload {
  ApkDownload._({
    required http.Client client,
    required UpdatePlatform platform,
    required Uri url,
  })  : _client = client,
        _platform = platform,
        _url = url;

  final http.Client _client;
  final UpdatePlatform _platform;
  final Uri _url;

  final Completer<String?> _result = Completer<String?>();
  Timer? _stallTimer;
  StreamSubscription<List<int>>? _subscription;
  RandomAccessFile? _file;
  String? _path;
  int _received = 0;
  int? _total;

  /// Completes with the path of the complete file, or null when the download
  /// failed or was cancelled. Never throws.
  Future<String?> start(DownloadProgress onProgress) {
    _restartStallTimer();
    unawaited(_open(onProgress));
    return _result.future;
  }

  void cancel() => _finish(complete: false);

  Future<void> _open(DownloadProgress onProgress) async {
    try {
      final path = await _platform.apkPath();
      if (_result.isCompleted) return;

      // Without this, a compressed body would not match Content-Length.
      final request = http.Request('GET', _url)
        ..headers['accept-encoding'] = 'identity';
      final response = await _client.send(request);
      if (_result.isCompleted) {
        response.stream.listen((_) {}, onError: (_) {}).cancel().ignore();
        return;
      }
      if (response.statusCode != 200) {
        _fail('status ${response.statusCode}');
        return;
      }

      _total = response.contentLength;
      _path = path;
      _file = File(path).openSync(mode: FileMode.write);
      _restartStallTimer();
      _subscription = response.stream.listen(
        (chunk) => _onChunk(chunk, onProgress),
        onError: _fail,
        onDone: _onDone,
      );
    } catch (e) {
      _fail(e);
    }
  }

  void _onChunk(List<int> chunk, DownloadProgress onProgress) {
    if (_result.isCompleted) return;
    _restartStallTimer();
    try {
      _file!.writeFromSync(chunk);
    } catch (e) {
      _fail(e);
      return;
    }
    _received += chunk.length;
    onProgress(_received, _total);
  }

  void _onDone() {
    final total = _total;
    if (_received == 0 || (total != null && _received != total)) {
      _fail('received $_received of $total bytes');
      return;
    }
    _finish(complete: true);
  }

  void _restartStallTimer() {
    _stallTimer?.cancel();
    _stallTimer = Timer(AppUpdater.timeout, () => _fail('no data'));
  }

  void _fail(Object error) {
    if (_result.isCompleted) return;
    debugPrint('update download failed: $error');
    _finish(complete: false);
  }

  void _finish({required bool complete}) {
    if (_result.isCompleted) return;
    _stallTimer?.cancel();
    _subscription?.cancel().ignore();
    _client.close();

    var usable = complete;
    try {
      _file?.closeSync();
      if (!usable && _file != null) File(_path!).deleteSync();
    } catch (e) {
      debugPrint('update file cleanup failed: $e');
      usable = false;
    }
    _result.complete(usable ? _path : null);
  }
}
