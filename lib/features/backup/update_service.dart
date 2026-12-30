import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class AppUpdateInfo {
  final int currentVersionCode;
  final String currentVersionName;
  final int latestVersionCode;
  final String latestVersionName;
  final String apkUrl;
  final String releaseNotes;
  final bool isUpdateAvailable;

  const AppUpdateInfo({
    required this.currentVersionCode,
    required this.currentVersionName,
    required this.latestVersionCode,
    required this.latestVersionName,
    required this.apkUrl,
    required this.releaseNotes,
    required this.isUpdateAvailable,
  });

  factory AppUpdateInfo.fromMap({
    required Map<String, dynamic> map,
    required int currentVersionCode,
    required String currentVersionName,
  }) {
    final latestCode = (map['version_code'] as num?)?.toInt() ?? currentVersionCode;
    final latestName = (map['version_name'] as String?) ?? currentVersionName;
    final apkUrl = (map['apk_url'] as String?) ?? '';
    final notes = (map['release_notes'] as String?) ?? 'No release notes provided.';

    return AppUpdateInfo(
      currentVersionCode: currentVersionCode,
      currentVersionName: currentVersionName,
      latestVersionCode: latestCode,
      latestVersionName: latestName,
      apkUrl: apkUrl,
      releaseNotes: notes,
      isUpdateAvailable: latestCode > currentVersionCode,
    );
  }

  factory AppUpdateInfo.fromGitHubRelease({
    required Map<String, dynamic> map,
    required int currentVersionCode,
    required String currentVersionName,
    String primaryAbi = '',
  }) {
    final rawTag = (map['tag_name'] as String?) ?? currentVersionName;
    final latestName = rawTag.replaceFirst(RegExp(r'^v', caseSensitive: false), '').trim();
    final notes = ((map['body'] as String?) ?? '').trim();
    final assets = (map['assets'] as List?) ?? const [];

    final apkUrl = _selectBestApkUrl(assets, primaryAbi);
    final isNewer = UpdateService.compareVersions(latestName, currentVersionName) > 0;

    return AppUpdateInfo(
      currentVersionCode: currentVersionCode,
      currentVersionName: currentVersionName,
      latestVersionCode: isNewer ? currentVersionCode + 1 : currentVersionCode,
      latestVersionName: latestName,
      apkUrl: apkUrl,
      releaseNotes: notes.isNotEmpty ? notes : 'No release notes provided.',
      isUpdateAvailable: isNewer && apkUrl.isNotEmpty,
    );
  }

  static String _selectBestApkUrl(List assets, String primaryAbi) {
    final normalizedAbi = primaryAbi.trim().toLowerCase();
    String? abiMatch;
    String? universalMatch;
    String? fallbackApk;

    for (final item in assets) {
      if (item is! Map) continue;
      final name = ((item['name'] as String?) ?? '').toLowerCase();
      final url = (item['browser_download_url'] as String?) ?? '';
      if (!name.endsWith('.apk') || url.isEmpty) continue;

      fallbackApk ??= url;
      if (normalizedAbi.isNotEmpty && name.contains(normalizedAbi)) {
        abiMatch = url;
      } else if (name == 'app-release.apk' || name.contains('universal')) {
        universalMatch = url;
      }
    }

    return abiMatch ?? universalMatch ?? fallbackApk ?? '';
  }
}

enum ApkInstallStatus {
  launched,
  needsPermission,
}

class UpdateService {
  static const int currentVersionCode = 2;
  static const String currentVersionName = '1.0.1';
  static const String defaultManifestUrl =
      'https://api.github.com/repos/P-Sushanth/Finance_Tracker/releases/latest';

  static const MethodChannel _channel =
      MethodChannel('com.personal.finance_tracker/updater');

  final http.Client _client;

  UpdateService([http.Client? client]) : _client = client ?? http.Client();

  /// Reads the installed Android app version, falling back to compile-time constants.
  Future<({int versionCode, String versionName})> getInstalledVersion() async {
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>('getAppVersion');
      if (result != null) {
        final code = (result['versionCode'] as num?)?.toInt() ?? currentVersionCode;
        final name = (result['versionName'] as String?) ?? currentVersionName;
        return (versionCode: code, versionName: name);
      }
    } catch (_) {
      // Non-Android / unit test fallback.
    }
    return (versionCode: currentVersionCode, versionName: currentVersionName);
  }

  /// Returns the device's primary CPU ABI (e.g. `armeabi-v7a`, `arm64-v8a`).
  Future<String> getPrimaryAbi() async {
    try {
      final abi = await _channel.invokeMethod<String>('getPrimaryAbi');
      return abi ?? '';
    } catch (_) {
      return '';
    }
  }

  /// Compares two semantic version strings (e.g. `1.0.2` vs `1.0.0`).
  /// Returns > 0 if [a] > [b], < 0 if [a] < [b], or 0 if equal.
  static int compareVersions(String a, String b) {
    final cleanA = a.replaceFirst(RegExp(r'^v', caseSensitive: false), '').split('+').first.split('-').first;
    final cleanB = b.replaceFirst(RegExp(r'^v', caseSensitive: false), '').split('+').first.split('-').first;

    final partsA = cleanA.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final partsB = cleanB.split('.').map((e) => int.tryParse(e) ?? 0).toList();

    final maxLen = partsA.length > partsB.length ? partsA.length : partsB.length;
    for (int i = 0; i < maxLen; i++) {
      final valA = i < partsA.length ? partsA[i] : 0;
      final valB = i < partsB.length ? partsB[i] : 0;
      if (valA != valB) return valA.compareTo(valB);
    }
    return 0;
  }

  /// Checks for an available APK update from GitHub Releases (or a version.json manifest).
  Future<AppUpdateInfo> checkForUpdate({String? manifestUrl, String? primaryAbi}) async {
    final url = Uri.parse(manifestUrl ?? defaultManifestUrl);
    final installed = await getInstalledVersion();
    final abi = primaryAbi ?? await getPrimaryAbi();

    final response = await _client
        .get(
          url,
          headers: const {'Accept': 'application/vnd.github+json'},
        )
        .timeout(const Duration(seconds: 10));

    if (response.statusCode == 200) {
      final decoded = json.decode(response.body);
      if (decoded is Map<String, dynamic>) {
        if (decoded.containsKey('tag_name')) {
          return AppUpdateInfo.fromGitHubRelease(
            map: decoded,
            currentVersionCode: installed.versionCode,
            currentVersionName: installed.versionName,
            primaryAbi: abi,
          );
        }
        return AppUpdateInfo.fromMap(
          map: decoded,
          currentVersionCode: installed.versionCode,
          currentVersionName: installed.versionName,
        );
      }
    }

    throw Exception('Failed to load update info (HTTP ${response.statusCode})');
  }

  /// Downloads the APK from [apkUrl] to app cache and reports progress in [0.0, 1.0].
  Future<String> downloadApk(
    String apkUrl, {
    void Function(double progress)? onProgress,
  }) async {
    if (apkUrl.trim().isEmpty) {
      throw Exception('No APK download URL available for this release.');
    }

    final cacheDir = await getTemporaryDirectory();
    final updatesDir = Directory(p.join(cacheDir.path, 'updates'));
    if (!await updatesDir.exists()) {
      await updatesDir.create(recursive: true);
    }

    final targetFile = File(p.join(updatesDir.path, 'finance_tracker_update.apk'));
    if (await targetFile.exists()) {
      await targetFile.delete();
    }

    final request = http.Request('GET', Uri.parse(apkUrl));
    final streamedResponse = await _client.send(request).timeout(const Duration(minutes: 3));
    if (streamedResponse.statusCode != 200) {
      throw Exception('Download failed (HTTP ${streamedResponse.statusCode})');
    }

    final contentLength = streamedResponse.contentLength ?? 0;
    int received = 0;
    final sink = targetFile.openWrite();

    try {
      await for (final chunk in streamedResponse.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (contentLength > 0 && onProgress != null) {
          onProgress((received / contentLength).clamp(0.0, 1.0));
        }
      }
    } finally {
      await sink.close();
    }

    return targetFile.path;
  }

  /// Launches Android's package installer for the downloaded APK at [filePath].
  Future<ApkInstallStatus> installApk(String filePath) async {
    final result = await _channel.invokeMethod<String>(
      'installApk',
      {'filePath': filePath},
    );
    if (result == 'needs_permission') {
      return ApkInstallStatus.needsPermission;
    }
    return ApkInstallStatus.launched;
  }
}
