import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/player.dart';

void main() {
  group('faixas do player', () {
    test('pseudo-faixas auto/no nunca aparecem', () {
      expect(isRealTrackId('auto'), isFalse);
      expect(isRealTrackId('no'), isFalse);
      expect(isRealTrackId('1'), isTrue);
      expect(isRealTrackId('2'), isTrue);
    });

    test('áudio: idioma por extenso, codec, canais e taxa', () {
      final label = trackDisplayLabel(
        audio: true,
        index: 1,
        language: 'jpn',
        codec: 'aac',
        channelsCount: 2,
        samplerate: 48000,
        bitrate: 192000,
      );
      expect(label.title, 'Japonês');
      expect(label.subtitle, contains('AAC'));
      expect(label.subtitle, contains('Estéreo'));
      expect(label.subtitle, contains('48 kHz'));
      expect(label.subtitle, contains('192 kbps'));
    });

    test('título da faixa manda, idioma vai pro subtítulo', () {
      final label = trackDisplayLabel(
        audio: true,
        index: 2,
        title: 'Dublado PT-BR 5.1',
        language: 'por',
        codec: 'eac3',
        channels: '5.1',
        isDefault: true,
      );
      expect(label.title, 'Dublado PT-BR 5.1');
      expect(label.subtitle, contains('Português'));
      expect(label.subtitle, contains('E-AC-3'));
      expect(label.subtitle, contains('5.1'));
      expect(label.subtitle, contains('padrão do arquivo'));
    });

    test('legenda sem título mostra idioma, não código cru', () {
      final label = trackDisplayLabel(
        audio: false,
        index: 1,
        language: 'eng',
        codec: 'subrip',
      );
      expect(label.title, 'Inglês');
      expect(label.subtitle, 'SRT');
    });

    test('sem título nem idioma: numera pela posição', () {
      final label = trackDisplayLabel(audio: false, index: 3);
      expect(label.title, 'Legenda 3');
      expect(label.subtitle, isEmpty);
    });
  });

  group('painéis compactos do player', () {
    final src = File('lib/player.dart').readAsStringSync();

    test('botão de áudio sempre visível, sem depender de faixas', () {
      // Antes sumia com uma faixa só e o atraso de áudio ficava
      // inalcançável.
      expect(src.contains('Áudio SEMPRE visível'), isTrue);
      expect(
        src.contains('audio.where((t) => isRealTrackId(t.id)).length > 1'),
        isFalse,
      );
    });

    test('atraso de áudio e legenda mora no painel de faixas', () {
      expect(src.contains('_delayRow(audio: audio'), isTrue);
      expect(src.contains("'Atraso do áudio'"), isTrue);
      expect(src.contains("'Atraso da legenda'"), isTrue);
      expect(src.contains("'audio-delay'"), isTrue);
    });

    test('fontes/áudio/legenda são painel no canto, não folha modal', () {
      expect(src.contains('showModalBottomSheet'), isFalse);
      expect(src.contains('_panelBox'), isTrue);
      expect(src.contains('sourcesPanelBuilder'), isTrue);
    });
  });
}
