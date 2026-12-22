import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/error_report.dart';
import 'package:poteplay/qr_text.dart';
import 'package:poteplay/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('relatório de erro opt-in', () {
    test('sanitiza URL, e-mail, token, hash e pasta pessoal', () {
      final clean = sanitizeReportText(
        'falhou https://user:senha@cdn.exemplo.com/video/ep1.mkv'
        '?token=abc123&sid=xyz pra leandro@exemplo.com '
        'api_key=segredo hash 0123456789abcdef0123456789abcdef01234567 '
        'em /home/leandro/Videos',
      );
      expect(clean, contains('https://cdn.exemplo.com/…'));
      expect(clean, isNot(contains('senha')));
      expect(clean, isNot(contains('ep1.mkv')));
      expect(clean, isNot(contains('abc123')));
      expect(clean, isNot(contains('leandro@exemplo.com')));
      expect(clean, isNot(contains('segredo')));
      expect(clean, isNot(contains('0123456789abcdef')));
      expect(clean, isNot(contains('/home/leandro')));
    });

    test('fonte vira resumo sem endereço completo nem arquivo', () {
      final http = sourceDescriptor(
        addonName: 'Extensão X',
        qualityLabel: '1080p',
        url: 'https://cdn.exemplo.com/a/b.mkv?token=abc',
        sizeLabel: '300 MB',
      );
      expect(http, contains('Extensão X'));
      expect(http, contains('1080p'));
      expect(http, contains('https://cdn.exemplo.com'));
      expect(http, isNot(contains('b.mkv')));
      expect(http, isNot(contains('token')));

      final p2p = sourceDescriptor(
        addonName: 'Extensão Y',
        qualityLabel: '720p',
        isTorrent: true,
      );
      expect(p2p, contains('P2P/torrent'));
    });

    test('issue pré-preenchida sem token e com ambiente limpo', () {
      final body = buildErrorReport(
        appVersion: '0.1.9',
        device: 'TCL TV · Android 11 · armeabi-v7a · RAM 1024 MB',
        layout: 'TV (controle)',
        diagnostic: 'Motor: Media3 · fonte https://cdn.exemplo.com/x?jwt=abc',
        errorSummary: 'Travou aos 3s',
      );
      final url = githubIssueUrl(title: 'Erro no PotePlay 0.1.9', body: body);
      final uri = Uri.parse(url);
      expect(uri.host, 'github.com');
      expect(uri.path, '/tavernadopote/PotePlay/issues/new');
      expect(uri.queryParameters['body'], contains('Media3'));
      expect(url, isNot(contains('jwt')));
      expect(url, isNot(contains('abc')));
    });

    test('URL gigante é cortada com aviso', () {
      final url = githubIssueUrl(
        title: 'Erro',
        body: 'x' * 30000,
      );
      expect(utf8.encode(url).length, lessThanOrEqualTo(7000));
      expect(Uri.parse(url).queryParameters['body'], contains('cortado'));
    });

    test('QR da TV cabe no encoder próprio (213 bytes)', () {
      final url = githubIssueQrUrl(
        appVersion: '0.1.9',
        device:
            'TCL Smart TV Pro 4K modelo bem longo de nome comprido '
            '(TV) · Android 11 (SDK 30) · armeabi-v7a · RAM 1024 MB',
        layout: 'TV (controle)',
        errorSummary: 'O vídeo travou muito e congestionou o aparelho inteiro',
      );
      expect(utf8.encode(url).length, lessThanOrEqualTo(qrMaxBytes));
      expect(() => encodeQrText(url), returnsNormally);
    });


    test('página do celular leva relatório completo, copiar e GitHub', () {
      final page = errorReportPhonePage(
        body: 'linha <script>alert(1)</script> & fim',
        issueUrl: 'https://github.com/tavernadopote/PotePlay/issues/new?title=x&body=y',
      );
      expect(page, contains('Copiar relatório'));
      expect(page, contains('Abrir no GitHub'));
      expect(page, contains('&lt;script&gt;'));
      expect(page, isNot(contains('<script>alert')));
      expect(page, contains('navigator.clipboard'));
    });

    test('servidor local só serve com token e fecha', () async {
      final server = ErrorReportPhoneServer(
        body: 'relatório completo',
        issueUrl: 'https://github.com/tavernadopote/PotePlay/issues/new',
      );
      expect(await server.start(hostOverride: '127.0.0.1'), isTrue);
      final client = HttpClient();
      try {
        final ok = await (await client.getUrl(Uri.parse(server.url!))).close();
        expect(ok.statusCode, 200);
        expect(await utf8.decodeStream(ok), contains('relatório completo'));
        final bad = await (await client.getUrl(
          Uri.parse(server.url!).replace(path: '/sem-token/'),
        )).close();
        expect(bad.statusCode, 404);
        await bad.drain<void>();
      } finally {
        client.close(force: true);
        server.close();
      }
    });

    test('consentimento desligado por padrão e persiste ligado', () async {
      SharedPreferences.setMockInitialValues({});
      final settings = AppSettings();
      await settings.loadForProfile('padrao');
      expect(settings.errorReportsEnabled, isFalse);
      settings.setErrorReportsEnabled(true);
      expect(settings.errorReportsEnabled, isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('error_reports_enabled'), isTrue);
      // Consentimento não viaja na exportação de configuração.
      expect(
        settings.toTransferJson().containsKey('error_reports_enabled'),
        isFalse,
      );
    });

    test('texto de consentimento diz padrão e limites', () {
      expect(errorReportConsentText, contains('Desligado por padrão'));
      expect(errorReportConsentText, contains('nada é enviado'));
      expect(errorReportConsentText, contains('Nunca leva'));
    });
  });
}
