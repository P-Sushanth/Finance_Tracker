import 'dart:convert';
import 'package:finance_tracker/features/backup/update_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('UpdateService GitHub Releases Tests', () {
    test('compareVersions compares semver tags accurately', () {
      expect(UpdateService.compareVersions('1.0.1', '1.0.0'), greaterThan(0));
      expect(UpdateService.compareVersions('v1.2.0', '1.1.9'), greaterThan(0));
      expect(UpdateService.compareVersions('1.0.0', '1.0.0'), equals(0));
      expect(UpdateService.compareVersions('1.0.0', 'v1.0.1'), lessThan(0));
    });

    test('selects matching ABI APK from GitHub release assets', () {
      final info = AppUpdateInfo.fromGitHubRelease(
        map: {
          'tag_name': 'v1.1.0',
          'body': 'Category limits screen and in-app updates.',
          'assets': [
            {
              'name': 'app-arm64-v8a-release.apk',
              'browser_download_url': 'https://example.com/arm64.apk',
            },
            {
              'name': 'app-armeabi-v7a-release.apk',
              'browser_download_url': 'https://example.com/armeabi.apk',
            },
            {
              'name': 'app-release.apk',
              'browser_download_url': 'https://example.com/universal.apk',
            },
          ],
        },
        currentVersionCode: 1,
        currentVersionName: '1.0.0',
        primaryAbi: 'armeabi-v7a',
      );

      expect(info.isUpdateAvailable, isTrue);
      expect(info.latestVersionName, '1.1.0');
      expect(info.apkUrl, 'https://example.com/armeabi.apk');
    });

    test('falls back to universal APK when ABI asset is absent', () {
      final info = AppUpdateInfo.fromGitHubRelease(
        map: {
          'tag_name': 'v1.1.0',
          'body': 'Notes',
          'assets': [
            {
              'name': 'app-release.apk',
              'browser_download_url': 'https://example.com/universal.apk',
            },
          ],
        },
        currentVersionCode: 1,
        currentVersionName: '1.0.0',
        primaryAbi: 'armeabi-v7a',
      );

      expect(info.apkUrl, 'https://example.com/universal.apk');
    });

    test('checkForUpdate parses GitHub Releases API response', () async {
      final mockClient = MockClient((request) async {
        expect(request.url.toString(), UpdateService.defaultManifestUrl);
        return http.Response(
          json.encode({
            'tag_name': 'v1.0.2',
            'body': 'Fix bugs',
            'assets': [
              {
                'name': 'app-armeabi-v7a-release.apk',
                'browser_download_url': 'https://example.com/v1.0.2-armeabi-v7a.apk',
              },
            ],
          }),
          200,
        );
      });

      final service = UpdateService(mockClient);
      final info = await service.checkForUpdate(primaryAbi: 'armeabi-v7a');

      expect(info.isUpdateAvailable, isTrue);
      expect(info.latestVersionName, '1.0.2');
      expect(info.apkUrl, 'https://example.com/v1.0.2-armeabi-v7a.apk');
    });
  });
}
