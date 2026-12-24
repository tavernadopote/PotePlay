import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/media3_player.dart';

/// Tela nativa da TV (degrau E, 23/12/2026): a 0.1.13
/// reiniciou a TCL antes do vídeo aparecer com a composição
/// híbrida por cima. Estes testes provam a ponte Dart do
/// transporte nativo; o comportamento na TCL é teste do
/// Leandro na publicação.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('poteplay/native-player');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  Future<void> sendFromNative(String method, Object? args) {
    return messenger.handlePlatformMessage(
      'poteplay/native-player',
      const StandardMethodCodec().encodeMethodCall(MethodCall(method, args)),
      (_) {},
    );
  }

  group('tela nativa da TV', () {
    test('interno nunca usa Activity separada que parece outro player', () {
      expect(
        chooseUseNativeTvPlayer(usingMedia3: true, tv: true, embedded: false),
        isFalse,
      );
      expect(
        chooseUseNativeTvPlayer(usingMedia3: true, tv: false, embedded: false),
        isFalse,
      );
    });

    test('estado nativo marca nativeActivity pro diagnóstico', () {
      final state = Media3PlayerState.fromMap({
        'nativeActivity': true,
        'playing': true,
        'positionMs': 42000,
        'durationMs': 1200000,
        'decoderName': 'OMX.google.h264.decoder',
        'tracksIncluded': false,
      });
      expect(state.nativeActivity, isTrue);
      expect(state.playing, isTrue);
      expect(state.position, const Duration(seconds: 42));
      expect(state.decoderName, 'OMX.google.h264.decoder');

      final platformView = Media3PlayerState.fromMap({
        'playing': false,
        'tracksIncluded': false,
      });
      expect(platformView.nativeActivity, isFalse);
    });

    test('open manda título e ajuste de áudio; stop fecha a tela', () async {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final controller = Media3PlayerController()..useNativeActivity();
      expect(controller.usesNativeActivity, isTrue);
      await controller.open(
        url: 'https://example.invalid/video.mp4',
        headers: const {},
        live: false,
        weakTv: true,
        quality: 'auto',
        speed: 1,
        volume: 100,
        title: 'Episódio 1',
      );
      await controller.stop();

      expect(calls.map((c) => c.method), ['open', 'stop', 'close']);
      final args = calls.first.arguments as Map;
      expect(args['title'], 'Episódio 1');
      expect(args['forceHardwareAudio'], isFalse);
      await controller.dispose();
    });

    test('estado, saída e faixa escolhida chegam do nativo', () async {
      messenger.setMockMethodCallHandler(channel, (call) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final controller = Media3PlayerController()..useNativeActivity();
      final states = <Media3PlayerState>[];
      final exits = <NativePlayerExit>[];
      final choices = <NativeTrackChoice>[];
      final subs = [
        controller.states.listen(states.add),
        controller.nativeExits.listen(exits.add),
        controller.nativeTrackChoices.listen(choices.add),
      ];

      await sendFromNative('state', {
        'nativeActivity': true,
        'playing': true,
        'positionMs': 10000,
        'durationMs': 60000,
        'tracksIncluded': false,
      });
      await sendFromNative('trackChosen', {
        'type': 'subtitle',
        'language': 'pt',
        'label': 'Português',
        'off': false,
      });
      await sendFromNative('exited', {
        'action': 'sources',
        'positionMs': 10000,
        'durationMs': 60000,
      });
      await Future<void>.delayed(Duration.zero);

      expect(states.single.nativeActivity, isTrue);
      expect(choices.single.isAudio, isFalse);
      expect(choices.single.language, 'pt');
      expect(exits.single.action, 'sources');
      expect(exits.single.position, const Duration(seconds: 10));

      for (final sub in subs) {
        await sub.cancel();
      }
      await controller.dispose();
    });

    test('pergunta continuar resolve pela resposta nativa', () async {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      final controller = Media3PlayerController()..useNativeActivity();
      final future = controller.askResumeNative(const Duration(minutes: 12));
      await Future<void>.delayed(Duration.zero);
      expect(calls.single.method, 'resumePrompt');
      await sendFromNative('resumeChoice', {'keep': false});
      expect(await future, isFalse);
      await controller.dispose();
    });
  });
}
