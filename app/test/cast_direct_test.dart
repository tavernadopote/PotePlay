import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/cast_ui.dart';
import 'package:poteplay/extensions.dart';

void main() {
  group('transmitir direto do episódio (item 9)', () {
    test('fonte resolvida vira item do Cast sem player', () {
      const source = StreamSource(
        addonId: 'x',
        addonName: 'Extensão X',
        url: 'https://cdn.exemplo.com/ep1.mkv',
        filename: 'ep1.mkv',
        externalSubtitles: [
          ExternalSubtitle(lang: 'pt', url: 'https://cdn.exemplo.com/a.srt'),
          ExternalSubtitle(lang: 'pt', url: 'https://cdn.exemplo.com/a.vtt'),
          ExternalSubtitle(lang: 'pt', url: 'https://cdn.exemplo.com/a.vtt'),
        ],
      );
      final item = castItemForSource(
        source: source,
        title: 'Série — T1:E1',
        subtitle: 'Extensão X · 1080p',
        posterUrl: 'https://img.exemplo.com/p.jpg',
      );
      expect(item.url, 'https://cdn.exemplo.com/ep1.mkv');
      expect(item.contentType, 'video/x-matroska');
      // Duplicada cai; SRT fica na lista mas não atravessa.
      expect(item.subtitles, hasLength(2));
      expect(item.acceptedSubtitles, hasLength(1));
      expect(item.acceptedSubtitles.single.contentType, 'text/vtt');
    });

    test('avisos honestos antes de conectar', () {
      const clean = StreamSource(
        addonId: 'x',
        addonName: 'X',
        url: 'https://cdn.exemplo.com/v.mp4',
      );
      expect(castWarningsForSource(clean), isEmpty);

      const risky = StreamSource(
        addonId: 'x',
        addonName: 'X',
        url: 'https://cdn.exemplo.com/v.mkv',
        httpHeaders: {'Referer': 'https://exemplo.com'},
        notWebReady: true,
        externalSubtitles: [
          ExternalSubtitle(lang: 'pt', url: 'https://cdn.exemplo.com/a.ass'),
        ],
      );
      final warnings = castWarningsForSource(risky);
      expect(warnings, hasLength(4));
      expect(warnings.join(' '), contains('cabeçalhos'));
      expect(warnings.join(' '), contains('MKV'));
      expect(warnings.join(' '), contains('sem legenda externa'));
    });

    test('fonte sem HTTP avisa que o receiver não busca', () {
      const p2p = StreamSource(
        addonId: 'x',
        addonName: 'X',
        infoHash: '0123456789abcdef0123456789abcdef01234567',
      );
      final warnings = castWarningsForSource(p2p);
      expect(warnings, hasLength(1));
      expect(warnings.single, contains('não tem endereço HTTP'));
    });

    test('relógio dos controles', () {
      expect(castClockLabel(0), '0:00');
      expect(castClockLabel(61000), '1:01');
      expect(castClockLabel(3723000), '1:02:03');
      expect(castClockLabel(-500), '0:00');
    });

    test('checklist do receptor só depois de procurar um tempo', () {
      expect(
        castShowDiscoveryChecklist(
          deviceCount: 0,
          searchingFor: const Duration(seconds: 5),
        ),
        isFalse,
      );
      expect(
        castShowDiscoveryChecklist(
          deviceCount: 0,
          searchingFor: const Duration(seconds: 12),
        ),
        isTrue,
      );
      expect(
        castShowDiscoveryChecklist(
          deviceCount: 1,
          searchingFor: const Duration(minutes: 1),
        ),
        isFalse,
      );
    });

    test('falha ao conectar nomeia o pré-requisito do receptor', () {
      final generic = castConnectFailureMessage(
        nativeError: null,
        deviceName: 'TV da sala',
      );
      expect(generic, contains('TV da sala'));
      expect(generic, contains('mesmo Wi-Fi'));
      expect(generic, contains('Google Play Services'));
      // Erro do nativo, quando existe, é o que aparece.
      expect(
        castConnectFailureMessage(
          nativeError: 'Aparelho não encontrado na rede.',
          deviceName: 'TV da sala',
        ),
        'Aparelho não encontrado na rede.',
      );
    });
  });
}
