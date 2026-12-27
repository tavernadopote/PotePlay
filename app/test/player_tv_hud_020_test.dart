import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poteplay/player.dart';

void main() {
  group('spinner só em travamento real (24/12/2026)', () {
    test('buffer normal com posição avançando não mostra roda', () {
      expect(
        playerSpinnerVisible(
          opened: true,
          playing: true,
          buffering: true,
          sinceAdvance: const Duration(milliseconds: 300),
        ),
        isFalse,
      );
    });

    test('posição congelada além do limiar mostra', () {
      expect(
        playerSpinnerVisible(
          opened: true,
          playing: true,
          buffering: true,
          sinceAdvance: const Duration(seconds: 2),
        ),
        isTrue,
      );
    });

    test('abertura mostra; pausa da pessoa nunca', () {
      expect(
        playerSpinnerVisible(
          opened: false,
          playing: false,
          buffering: true,
          sinceAdvance: Duration.zero,
        ),
        isTrue,
      );
      expect(
        playerSpinnerVisible(
          opened: true,
          playing: false,
          buffering: true,
          sinceAdvance: const Duration(seconds: 30),
        ),
        isFalse,
      );
      expect(
        playerSpinnerVisible(
          opened: true,
          playing: true,
          buffering: false,
          sinceAdvance: const Duration(seconds: 30),
        ),
        isFalse,
      );
    });
  });

  group('aviso de RAM só com travamento (24/12/2026)', () {
    bool notice({
      bool suggestion = true,
      bool dismissed = false,
      bool alreadyShown = false,
      Duration since = const Duration(seconds: 5),
      bool buffering = true,
      bool playing = true,
    }) => ramNoticeVisible(
      suggestion: suggestion,
      dismissed: dismissed,
      alreadyShown: alreadyShown,
      opened: true,
      playing: playing,
      buffering: buffering,
      sinceAdvance: since,
    );

    test('tocando bem, mesmo com RAM apertada: silêncio', () {
      expect(notice(since: const Duration(milliseconds: 400)), isFalse);
      expect(notice(buffering: false), isFalse);
    });

    test('aperto sustentado + travamento mostra uma vez', () {
      expect(notice(), isTrue);
      expect(notice(dismissed: true), isFalse);
      expect(notice(alreadyShown: true), isFalse);
      expect(notice(suggestion: false), isFalse);
    });
  });

  group('HUD inteiro alcançável no controle', () {
    final src = File('lib/player.dart').readAsStringSync();

    test('↑ da barra de baixo sobe; topo e flutuantes têm travessia', () {
      expect(src, contains('_focusUpFromBottom(idx)'));
      expect(src, contains('onKeyEvent: _onTopBarKey'));
      expect(src, contains('onKeyEvent: _onFloatingKey'));
      expect(src, contains('focusNode: _skipFocusNode'));
      expect(src, contains('focusNode: _nextCardFocusNode'));
      expect(src, contains('focusNode: _ramNoticeFocusNode'));
      expect(src, contains('final node = _nextTopNode('));
    });

    test('painel foca primeiro item e devolve foco a quem abriu', () {
      expect(src, contains('_panelScopeNode.nextFocus()'));
      expect(src, contains('_refocusPanelOpener()'));
      expect(src, contains('_panelOpenerNode'));
    });

    test('aviso de RAM dispensável e spinner sem buffering cru', () {
      expect(src, contains('_dismissRamNotice'));
      expect(src, contains("tooltip: 'Dispensar aviso'"));
      expect(src, isNot(contains('if (_buffering && _error == null)')));
      expect(src, contains('playerSpinnerVisible('));
      expect(src, contains('ramNoticeVisible('));
    });
  });

  group('upgrade navegação TV (SmartTube/Just Player)', () {
    test('HUD escondido: ←/→ busca, ↑/↓ acorda controles', () {
      expect(
        tvHiddenHudAction(LogicalKeyboardKey.arrowLeft),
        TvHiddenHudAction.seekBack,
      );
      expect(
        tvHiddenHudAction(LogicalKeyboardKey.arrowRight),
        TvHiddenHudAction.seekForward,
      );
      expect(
        tvHiddenHudAction(LogicalKeyboardKey.arrowUp),
        TvHiddenHudAction.showControls,
      );
      expect(
        tvHiddenHudAction(LogicalKeyboardKey.arrowDown),
        TvHiddenHudAction.showControls,
      );
      expect(
        tvHiddenHudAction(LogicalKeyboardKey.select),
        TvHiddenHudAction.none,
      );
    });

    test('passo da busca acelera na rajada', () {
      expect(playerTvSeekStepSeconds(1), 10);
      expect(playerTvSeekStepSeconds(2), 10);
      expect(playerTvSeekStepSeconds(3), 20);
      expect(playerTvSeekStepSeconds(4), 30);
      expect(playerTvSeekStepSeconds(9), 60);
    });

    test('atalho direcional só HUD escondido; visível navega foco', () {
      TvArrowAction act(bool visible, bool playerNode, LogicalKeyboardKey k) =>
          playerTvArrowAction(
            controlsVisible: visible,
            playerNodeFocused: playerNode,
            key: k,
          );
      // Escondido: ←/→ busca, ↑/↓ acorda.
      expect(
        act(false, true, LogicalKeyboardKey.arrowLeft),
        TvArrowAction.seekBack,
      );
      expect(
        act(false, true, LogicalKeyboardKey.arrowRight),
        TvArrowAction.seekForward,
      );
      expect(
        act(false, true, LogicalKeyboardKey.arrowUp),
        TvArrowAction.showControls,
      );
      // Visível com botão focado: travessia normal, sem seek.
      for (final k in [
        LogicalKeyboardKey.arrowLeft,
        LogicalKeyboardKey.arrowRight,
        LogicalKeyboardKey.arrowUp,
        LogicalKeyboardKey.arrowDown,
      ]) {
        expect(act(true, false, k), TvArrowAction.traverse);
        // Visível sem botão: só entra nos controles.
        expect(act(true, true, k), TvArrowAction.focusControls);
      }
      // TV: HUD visível seta navega; escondido busca.
      expect(
        directionalShortcutAllowed(controlsVisible: true, tvLayout: true),
        isFalse,
      );
      expect(
        directionalShortcutAllowed(controlsVisible: false, tvLayout: true),
        isTrue,
      );
      // PC: seta busca independente do HUD.
      expect(
        directionalShortcutAllowed(controlsVisible: true, tvLayout: false),
        isTrue,
      );
    });

    test('rajada de busca continua buscando com HUD acordado', () {
      // Segundo ←/→ da rajada: HUD já visível e foco ainda a
      // caminho da timeline não pode cair na navegação.
      expect(
        playerTvArrowAction(
          controlsVisible: true,
          playerNodeFocused: true,
          key: LogicalKeyboardKey.arrowRight,
          pendingSeek: true,
        ),
        TvArrowAction.seekForward,
      );
      expect(
        playerTvArrowAction(
          controlsVisible: true,
          playerNodeFocused: false,
          key: LogicalKeyboardKey.arrowLeft,
          pendingSeek: true,
        ),
        TvArrowAction.seekBack,
      );
      // ↑/↓ na rajada segue navegação, sem buscar.
      expect(
        playerTvArrowAction(
          controlsVisible: true,
          playerNodeFocused: false,
          key: LogicalKeyboardKey.arrowUp,
          pendingSeek: true,
        ),
        TvArrowAction.traverse,
      );
    });

    test('foco do HUD pintado forte sobre o vídeo', () {
      final src = File('lib/player.dart').readAsStringSync();
      expect(src, contains('_hudFocusFrame'));
      expect(src, contains('alpha: 0.38'));
      expect(src, contains('_topIconButton('));
      expect(src, contains('_speedButton(accent)'));
      expect(src, contains('_scheduleTvFocusRecovery()'));
      expect(src, contains('_tvRemoteFallbackKeyHandler'));
      expect(src, contains('ExcludeFocus('));
    });

    test('busca acumulada executa uma vez; voltar cancela', () {
      final src = File('lib/player.dart').readAsStringSync();
      expect(src, contains('_queueTvSeek(-1)'));
      expect(src, contains('_commitPendingSeek'));
      expect(src, contains('_cancelPendingSeek()'));
      expect(src, contains('Duration(milliseconds: 700)'));
      expect(src, contains('_focusedHudLabel'));
      expect(src, contains('_focusBottomReturn();'));
    });
  });

  group('travessia completa relatada na TCL (24/12/2026)', () {
    final src = File('lib/player.dart').readAsStringSync();
    test('HUD abre com foco visível no Tocar', () {
      expect(src, contains('HUD já nasce visível: foco visível no Tocar'));
      expect(src, contains('_bottomFirstFocusNode.requestFocus();'));
    });
    test('velocidade 1x é círculo padrão, não pílula vertical', () {
      expect(src, contains('fixedSize: const Size(40, 40)'));
      expect(src, contains('shape: const CircleBorder()'));
    });
    test('timeline intercepta antes do Slider e ↑ volta aos botões', () {
      expect(
        src,
        contains('HardwareKeyboard.instance.addHandler(_timelineKeyHandler)'),
      );
      expect(src, contains('bool _timelineKeyHandler(KeyEvent event)'));
      expect(src, contains('_timelineFocusNode.hasPrimaryFocus'));
      expect(src, isNot(contains('OK confirma a busca')));
      expect(src, contains("'Barra de tempo'"));
    });
    test('erro é fileira própria, sem pular o meio', () {
      expect(src, contains('onKeyEvent: _onErrorKey'));
      expect(src, contains('_errorOrder.first.requestFocus()'));
      expect(src, contains('focusNode: _nextErrorNode()'));
    });
  });

  group('diálogo continuar toma a navegação (25/12/2026)', () {
    final src = File('lib/player.dart').readAsStringSync();
    test('foco inicial pedido explicitamente no Continuar', () {
      expect(src, contains('_resumeContinueFocusNode.requestFocus()'));
      expect(src, contains('focusNode: _resumeContinueFocusNode'));
      expect(src, contains('focusNode: _resumeRestartFocusNode'));
    });
    test('HUD fora da travessia e setas presas no diálogo', () {
      expect(src, contains('excluding: _resumePromptAt != null'));
      expect(src, contains('_resumeRestartFocusNode.requestFocus()'));
    });
    test('voltar com pergunta aberta sai do player', () {
      expect(src, contains('canPop:\n            _resumePromptAt != null'));
    });
    test('reflexo de 2s só arma no sumir automático', () {
      // Arma dentro do timer de esconder, nunca no voltar
      // manual; canPop fecha durante a janela pro voltar do
      // sistema passar pela camada em vez de sair direto.
      final schedule = src.substring(
        src.indexOf('void _scheduleHide()'),
        src.indexOf('void _hideControls()'),
      );
      expect(schedule, contains('_hudAutoHideReflex.armed('));
      expect(src, contains('!_hudAutoHideReflexActive &&'));
      final consume = src.substring(
        src.indexOf('bool _consumeBackLayer()'),
        src.indexOf('void _showControlsAndFocusBottom()'),
      );
      expect(consume, contains('PlayerBackAction.absorbAutoHideReflex'));
      expect(consume, isNot(contains('_hudAutoHideReflex.armed(')));
    });
  });

  group('foco inicial no play/pause (TCL 26/12/2026)', () {
    final src = File('lib/player.dart').readAsStringSync();
    test('OK pausar/tocar mostra HUD com navegação no play/pause', () {
      // Pausou e não achou foco; só na terceira ← a pintura
      // apareceu. O toggle pousa no play/pause pós-frame.
      expect(src, contains('void _focusPlayPause()'));
      expect(src, contains('_lastBottomNode = _bottomFirstFocusNode;'));
      final toggle = src.substring(
        src.indexOf('void _togglePlayPauseWithFeedback()'),
      );
      expect(toggle, contains('_focusPlayPause();'));
    });
    test('acordar/recuperar HUD pousa no play, não em botão lembrado', () {
      final wake = src.substring(
        src.indexOf('void _showControlsAndFocusBottom()'),
        src.indexOf('void _showControlsAndFocusTimeline()'),
      );
      expect(wake, contains('_focusPlayPause();'));
      expect(wake, isNot(contains('_focusBottomReturn();')));
    });
    test('travessia ←/→ registra onde está; retorno exige nó vivo', () {
      expect(src, contains('_lastBottomNode = _bottomOrder[idx - 1];'));
      expect(src, contains('_lastBottomNode = _bottomOrder[idx + 1];'));
      expect(src, contains('last.context != null'));
    });
  });
}

