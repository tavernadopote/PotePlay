import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/error_report.dart';

void main() {
  group('diagnóstico copiável pelo celular (item 13)', () {
    test('página do celular leva diagnóstico completo e copiar', () {
      final page = diagnosticPhonePage(
        diagnostic: 'linha <script>alert(1)</script> & fim',
      );
      expect(page, contains('Copiar diagnóstico'));
      expect(page, contains('navigator.clipboard'));
      expect(page, contains('&lt;script&gt;'));
      expect(page, isNot(contains('<script>alert')));
      // Copiar é o destino: nada de GitHub/envio nesta página.
      expect(page, isNot(contains('github.com')));
      expect(page, contains('Nada foi enviado'));
    });

    test('servidor do diagnóstico só serve com token e fecha', () async {
      final server = DiagnosticPhoneServer(
        diagnostic: 'PotePlay 0.1.12 — diagnóstico\nMotor: Media3',
      );
      expect(await server.start(hostOverride: '127.0.0.1'), isTrue);
      final client = HttpClient();
      try {
        final ok = await (await client.getUrl(Uri.parse(server.url!))).close();
        expect(ok.statusCode, 200);
        final body = await utf8.decodeStream(ok);
        expect(body, contains('Motor: Media3'));
        expect(body, contains('Copiar diagnóstico'));

        final bad = await (await client.getUrl(
          Uri.parse(server.url!).replace(path: '/sem-token/'),
        )).close();
        expect(bad.statusCode, 404);
        await bad.drain<void>();

        // Só GET: POST no caminho certo também é recusado.
        final post = await (await client.postUrl(
          Uri.parse(server.url!),
        )).close();
        expect(post.statusCode, 404);
        await post.drain<void>();
      } finally {
        client.close(force: true);
        server.close();
      }
    });

    test('token do QR é longo e muda a cada abertura', () async {
      final a = DiagnosticPhoneServer(diagnostic: 'a');
      final b = DiagnosticPhoneServer(diagnostic: 'b');
      expect(await a.start(hostOverride: '127.0.0.1'), isTrue);
      expect(await b.start(hostOverride: '127.0.0.1'), isTrue);
      try {
        final tokenA = Uri.parse(a.url!).pathSegments.first;
        final tokenB = Uri.parse(b.url!).pathSegments.first;
        // 128 bits em hex.
        expect(tokenA, hasLength(32));
        expect(tokenA, isNot(tokenB));
      } finally {
        a.close();
        b.close();
      }
    });

    test('código curto de reserva abre a mesma página', () async {
      final server = DiagnosticPhoneServer(diagnostic: 'Motor: Media3');
      expect(await server.start(hostOverride: '127.0.0.1'), isTrue);
      final client = HttpClient();
      try {
        expect(server.shortCode, hasLength(6));
        final url = Uri.parse(server.url!)
            .replace(path: '/${server.shortCode!.toLowerCase()}/');
        final ok = await (await client.getUrl(url)).close();
        expect(ok.statusCode, 200);
        await ok.drain<void>();
      } finally {
        client.close(force: true);
        server.close();
      }
    });
    test('sanitização da prévia tira token/URL completa', () {
      // O diálogo serve sanitizeReportText(diagnostic): prévia
      // na TV e página do celular mostram o mesmo texto limpo.
      final clean = sanitizeReportText(
        'Última reprodução: https://cdn.exemplo.com/v.mkv?token=segredo',
      );
      expect(clean, contains('https://cdn.exemplo.com/…'));
      expect(clean, isNot(contains('segredo')));
      expect(clean, isNot(contains('v.mkv')));
    });
  });
}
