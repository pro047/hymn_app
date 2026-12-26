/// The published version, read from version.json.
class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.build,
    required this.apkUrl,
  });

  final String version;
  final int build;
  final Uri apkUrl;

  /// Null unless every field is present and well formed. Unknown fields are
  /// ignored.
  static UpdateInfo? tryParse(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final version = json['version'];
    final build = json['build'];
    final apkUrl = json['apk_url'];
    if (version is! String || build is! int || apkUrl is! String) return null;
    if (build <= 0) return null;

    final uri = Uri.tryParse(apkUrl);
    if (uri == null || !uri.isScheme('https') || uri.host.isEmpty) return null;
    return UpdateInfo(version: version, build: build, apkUrl: uri);
  }
}
