import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:poteplay/update_check.dart';

Map<String, dynamic> release(
  String tag, {
  bool pre = false,
  bool draft = false,
  List<String> assets = const [],
}) => {
  'tag_name': tag,
  'prerelease': pre,
  'draft': draft,
  'body': 'listinha',
  'html_url': 'https://github.com/tavernadopote/PotePlay/releases/$tag',
  'assets': [
    for (final a in assets)
      {
        'name': a,
        'browser_download_url': 'https://example.invalid/$a',
        'size': 10,
      },
  ],
};

void main() {
  group('ReleaseVersion', () {
    test('parse e ordem estável > instável da mesma base', () {
      expect(ReleaseVersion.parse('v0.1.0')!.label, '0.1.0');
      expect(ReleaseVersion.parse('v0.1.3-instavel')!.unstable, isTrue);
      expect(
        ReleaseVersion.parse('0.1.0')! >
            ReleaseVersion.parse('0.1.0-instavel')!,
        isTrue,
      );
      expect(ReleaseVersion.parse('lixo'), isNull);
    });

    test('revisão com letra ordena a < b < c < próximo patch', () {
      expect(ReleaseVersion.parse('v0.2.4b-instavel')!.label, '0.2.4b-instavel');
      expect(
        ReleaseVersion.parse('0.2.4b-instavel')! >
            ReleaseVersion.parse('0.2.4-instavel')!,
        isTrue,
      );
      expect(
        ReleaseVersion.parse('0.2.4c-instavel')! >
            ReleaseVersion.parse('0.2.4b-instavel')!,
        isTrue,
      );
      expect(
        ReleaseVersion.parse('0.2.5-instavel')! >
            ReleaseVersion.parse('0.2.4c-instavel')!,
        isTrue,
      );
    });
  });

  group('pickUpdate', () {
    final releases = [
      release('v0.0.62-instavel', pre: true),
      release('v0.1.0'),
      release('v9.9.9', draft: true),
      release('v0.0.60'),
    ];

    test('estável ignora pre-release e rascunho', () {
      final u = pickUpdate(releases, includeUnstable: false, current: '0.0.61');
      expect(u!.version.label, '0.1.0');
      expect(u.unstable, isFalse);
    });

    test('instável ligado pega a maior, mesmo pre-release', () {
      final u = pickUpdate(
        [release('v0.1.3-instavel', pre: true), release('v0.1.0')],
        includeUnstable: true,
        current: '0.1.0',
      );
      expect(u!.version.label, '0.1.3-instavel');
      expect(u.unstable, isTrue);
    });

    test('sem versão maior = null', () {
      expect(
        pickUpdate(releases, includeUnstable: true, current: '0.1.0'),
        isNull,
      );
    });
  });

  group('assetFor', () {
    final u = pickUpdate(
      [
        release(
          'v0.1.0',
          assets: const [
            'PotePlay-0.1.0-android-arm64-v8a.apk',
            'PotePlay-0.1.0-android-armeabi-v7a.apk',
            'PotePlay-0.1.0-linux-x86_64.AppImage',
            'PotePlay-0.1.0-windows-x64.zip',
            'SHA256SUMS.txt',
          ],
        ),
      ],
      includeUnstable: false,
      current: '0.0.61',
    )!;

    test('escolhe o arquivo certo por plataforma/arquitetura', () {
      expect(
        u.assetFor(platform: 'linux')!.name,
        contains('linux-x86_64.AppImage'),
      );
      expect(
        u.assetFor(platform: 'windows')!.name,
        contains('windows-x64.zip'),
      );
      expect(u.assetFor(platform: 'android')!.name, contains('arm64-v8a.apk'));
      expect(
        u.assetFor(platform: 'android', arch: 'armeabi-v7a')!.name,
        contains('armeabi-v7a.apk'),
      );
    });

    test('ABI conhecida nunca recebe APK de outra arquitetura', () {
      final semV7a = pickUpdate(
        [
          release(
            'v0.1.0',
            assets: const ['PotePlay-0.1.0-android-arm64-v8a.apk'],
          ),
        ],
        includeUnstable: false,
        current: '0.0.61',
      )!;
      expect(semV7a.assetFor(platform: 'android', arch: 'armeabi-v7a'), isNull);
    });
  });

  group('confirmar atualização', () {
    test('Android baixa/instala, PC e Windows abrem a release', () {
      expect(
        updateConfirmAction(platform: 'android'),
        UpdateConfirmAction.downloadAndInstall,
      );
      expect(
        updateConfirmAction(platform: 'linux'),
        UpdateConfirmAction.openRelease,
      );
      expect(
        updateConfirmAction(platform: 'windows'),
        UpdateConfirmAction.openRelease,
      );
    });

    test('download grava inteiro via .part e renomeia', () async {
      final dir = await Directory.systemTemp.createTemp('poteplay-update');
      addTearDown(() => dir.delete(recursive: true));
      final bytes = List<int>.generate(1000, (i) => i % 251);
      final client = MockClient((_) async => http.Response.bytes(bytes, 200));
      var lastProgress = 0.0;
      final file = await downloadUpdateAsset(
        const UpdateAsset(
          'PotePlay-0.1.2-android-arm64-v8a.apk',
          'https://x/y',
          1000,
        ),
        directory: dir,
        client: client,
        onProgress: (f) => lastProgress = f ?? lastProgress,
      );
      expect(await file.readAsBytes(), bytes);
      expect(File('${file.path}.part').existsSync(), isFalse);
      expect(lastProgress, 1);
    });

    test('tamanho divergente falha sem deixar APK', () async {
      final dir = await Directory.systemTemp.createTemp('poteplay-update');
      addTearDown(() => dir.delete(recursive: true));
      final client = MockClient((_) async => http.Response.bytes([1, 2], 200));
      await expectLater(
        downloadUpdateAsset(
          const UpdateAsset('a.apk', 'https://x/y', 999),
          directory: dir,
          client: client,
        ),
        throwsStateError,
      );
      expect(dir.listSync(), isEmpty);
    });
  });
}
