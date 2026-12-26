import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hymn_app/data/app_updater.dart';
import 'package:hymn_app/services/update_platform.dart';

class FakeUpdatePlatform implements UpdatePlatform {
  FakeUpdatePlatform(this.path, {this.build = 4});

  final String path;
  int? build;
  bool failBuild = false;
  bool failInstall = false;

  /// Path and file content at the moment of each installer call.
  final List<(String, List<int>)> installs = [];

  @override
  Future<int?> installedBuild() async {
    if (failBuild) throw StateError('fake build failure');
    return build;
  }

  @override
  Future<String> apkPath() async => path;

  @override
  Future<void> install(String path) async {
    installs.add((path, File(path).readAsBytesSync()));
    if (failInstall) throw StateError('fake install failure');
  }
}

/// Serves version.json and the APK, and records every request.
class FakeUpdateServer {
  FakeUpdateServer({required this.version, required this.apk});

  Future<http.Response> Function() version;
  Future<http.StreamedResponse> Function() apk;
  final List<http.BaseRequest> requests = [];

  List<http.BaseRequest> get versionRequests => requests
      .where((r) => r.url.toString() == AppUpdater.versionUrl)
      .toList();

  List<http.BaseRequest> get apkRequests => requests
      .where((r) => r.url.toString() != AppUpdater.versionUrl)
      .toList();

  http.Client client() => MockClient.streaming((request, _) async {
        requests.add(request);
        if (request.url.toString() != AppUpdater.versionUrl) return apk();
        final response = await version();
        return http.StreamedResponse(
          Stream.value(response.bodyBytes),
          response.statusCode,
          headers: response.headers,
        );
      });
}
