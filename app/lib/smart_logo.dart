import 'dart:collection' show LinkedHashMap;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Contraste automático de logo/ícone (Leandro, 18/12/2026):
/// logo branco com fundo transparente some no tema claro e
/// ícone preto transparente some no escuro/AMOLED — erro comum
/// de autor de extensão/lista sem experiência de design. A
/// placa atrás do logo se ajusta sozinha: amostra a imagem
/// (transparência + luminância média dos pixels visíveis);
/// logo claro ganha placa escura, logo escuro ganha placa
/// clara, nos dois temas. Imagem opaca (foto/capa) não ganha
/// placa — ela já é o próprio fundo.

/// Luminância média (0..1) e fração transparente dos pixels
/// RGBA crus. Amostra a cada [step] pixels pra não pesar na
/// TV fraca. Puro/testável.
({double luminance, double transparentFraction}) sampleLogoPixels(
  List<int> rgba, {
  int step = 4,
}) {
  var visible = 0;
  var transparent = 0;
  var sum = 0.0;
  for (var i = 0; i + 3 < rgba.length; i += 4 * step) {
    final a = rgba[i + 3];
    if (a < 128) {
      transparent++;
      continue;
    }
    visible++;
    // Luminância percebida (Rec. 601), ponderada pelo alfa.
    sum +=
        (0.299 * rgba[i] + 0.587 * rgba[i + 1] + 0.114 * rgba[i + 2]) /
        255.0 *
        (a / 255.0);
  }
  final total = visible + transparent;
  if (total == 0) return (luminance: 0.5, transparentFraction: 1.0);
  return (
    luminance: visible == 0 ? 0.5 : sum / visible,
    transparentFraction: transparent / total,
  );
}

/// Cor da placa atrás do logo, ou null quando a imagem é
/// opaca e dispensa placa. Logo claro → placa escura; logo
/// escuro → placa clara; meio-tom → neutro do tema que
/// contrasta com o logo (não com o fundo da tela).
Color? logoPlateColor({
  required double luminance,
  required double transparentFraction,
  required Brightness brightness,
}) {
  // Praticamente opaca: a imagem cobre a placa, placa é peso morto.
  if (transparentFraction < 0.03) return null;
  if (luminance >= 0.62) return const Color(0xFF26262B);
  if (luminance <= 0.38) return const Color(0xFFF1F1F4);
  // Meio-tom: placa do lado oposto ao tema, pra logo e placa
  // não brigarem com o fundo da interface.
  return brightness == Brightness.dark
      ? const Color(0xFFE8E8EC)
      : const Color(0xFF34343A);
}

/// Decisões já amostradas por URL (sessão): logo repetido em
/// lista/grade não reamostra nem pisca. Teto LRU: lista de
/// canais grande não vira cache infinito na TV fraca.
final LinkedHashMap<String, Color?> _plateCache = LinkedHashMap();
const int smartLogoPlateCacheMax = 128;

Color? _plateCacheGet(String url) {
  final v = _plateCache.remove(url);
  if (v != null || _plateCache.containsKey(url)) _plateCache[url] = v;
  return v;
}

bool _plateCacheHas(String url) => _plateCache.containsKey(url);

void _plateCachePut(String url, Color? plate) {
  _plateCache.remove(url);
  _plateCache[url] = plate;
  while (_plateCache.length > smartLogoPlateCacheMax) {
    _plateCache.remove(_plateCache.keys.first);
  }
}

/// Largura de decode do logo: tamanho exibido (menos o
/// respiro da placa) × DPR, preso 32–342. Sem largura usa
/// a altura; sem os dois, 96 — antes caía em 342 sempre e
/// a amostragem decodificava o original inteiro.
int smartLogoDecodeWidth({
  double? width,
  double? height,
  double padding = 4,
  double devicePixelRatio = 1,
}) {
  final shown = (width?.isFinite ?? false)
      ? width!
      : (height?.isFinite ?? false)
      ? height!
      : 96.0;
  final inner = (shown - padding * 2).clamp(16.0, 342.0);
  return (inner * devicePixelRatio).ceil().clamp(32, 342);
}

/// Logo com placa de contraste automático. [fallback] aparece
/// sem URL ou se a imagem falhar. O raio acompanha a geometria
/// do app via [radius] (quem chama passa `geoRadius`).
class SmartLogo extends StatefulWidget {
  const SmartLogo({
    super.key,
    required this.url,
    required this.fallback,
    this.fit = BoxFit.contain,
    this.radius = 8,
    this.padding = 4,
    this.width,
    this.height,
  });

  final String? url;
  final Widget fallback;
  final BoxFit fit;
  final double radius;
  final double padding;
  final double? width;
  final double? height;

  @override
  State<SmartLogo> createState() => _SmartLogoState();
}

class _SmartLogoState extends State<SmartLogo> {
  Color? _plate;
  bool _sampled = false;
  ImageStream? _stream;
  ImageStreamListener? _listener;

  Brightness? _brightness;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Brilho do TEMA do app (não o do sistema): meio-tom
    // decidia pelo aparelho e errava com tema forçado.
    final b = Theme.of(context).brightness;
    if (_brightness != b) {
      _brightness = b;
      _sample();
    }
  }

  @override
  void didUpdateWidget(SmartLogo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _plate = null;
      _sampled = false;
      _sample();
    }
  }

  @override
  void dispose() {
    _detach();
    super.dispose();
  }

  void _detach() {
    if (_stream != null && _listener != null) {
      _stream!.removeListener(_listener!);
    }
    _stream = null;
    _listener = null;
  }

  void _sample() {
    final url = widget.url;
    if (url == null || url.isEmpty) return;
    if (_plateCacheHas(url)) {
      _plate = _plateCacheGet(url);
      _sampled = true;
      return;
    }
    _detach();
    // Amostragem decodifica reduzido (64px), nunca o
    // original: logo de extensão pode vir 2000×2000.
    final provider = ResizeImage(
      NetworkImage(url),
      width: 64,
      height: 64,
      policy: ResizeImagePolicy.fit,
    );
    final stream = provider.resolve(ImageConfiguration.empty);
    _stream = stream;
    _listener = ImageStreamListener(
      (info, _) async {
        _detach();
        try {
          final data = await info.image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          if (data == null) return;
          final sample = sampleLogoPixels(data.buffer.asUint8List());
          // Brilho do tema só entra no meio-tom; claro/escuro
          // decidem sozinhos. Sem context aqui (async), usa o
          // brilho da plataforma como aproximação do tema.
          final plate = logoPlateColor(
            luminance: sample.luminance,
            transparentFraction: sample.transparentFraction,
            brightness: _brightness ?? Brightness.dark,
          );
          _plateCachePut(url, plate);
          if (mounted) {
            setState(() {
              _plate = plate;
              _sampled = true;
            });
          }
        } catch (_) {
          // Amostragem falhou: fica a placa neutra, sem quebrar.
        }
      },
      onError: (_, _) {
        _detach();
        // Erro não cacheia (pode ser rede), mas não deixa a
        // placa neutra atrás do fallback pra sempre.
        if (mounted) {
          setState(() {
            _plate = null;
            _sampled = true;
          });
        }
      },
    );
    stream.addListener(_listener!);
  }

  @override
  Widget build(BuildContext context) {
    final url = widget.url;
    final scheme = Theme.of(context).colorScheme;
    // Antes de amostrar: neutro do tema (nunca branco puro,
    // que era justamente onde o logo branco sumia).
    final plate = _sampled ? _plate : scheme.surfaceContainerHighest;
    final image = (url == null || url.isEmpty)
        ? widget.fallback
        : Image.network(
            url,
            fit: widget.fit,
            width: widget.width,
            height: widget.height,
            // Decodifica no tamanho exibido, não no original.
            cacheWidth: smartLogoDecodeWidth(
              width: widget.width,
              height: widget.height,
              padding: widget.padding,
              devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
            ),
            errorBuilder: (_, _, _) => widget.fallback,
            // Sem piscar branco enquanto carrega.
            frameBuilder: (context, child, frame, wasSync) =>
                frame == null && !wasSync ? widget.fallback : child,
          );
    if (plate == null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(widget.radius),
        child: image,
      );
    }
    return Container(
      width: widget.width,
      height: widget.height,
      padding: EdgeInsets.all(widget.padding),
      decoration: BoxDecoration(
        color: plate,
        borderRadius: BorderRadius.circular(widget.radius),
      ),
      child: image,
    );
  }
}
