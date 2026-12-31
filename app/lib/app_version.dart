/// Versão do PotePlay — fonte única da verdade no Dart.
///
/// Usada no título da janela, no Sobre e no User-Agent das requisições.
/// Ao subir a versão, atualizar aqui, em `pubspec.yaml` e no título da
/// janela Linux (`linux/runner/my_application.cc`, que não lê Dart).
///
/// Revisão pequena com letra (regra Leandro 24/12/2026): correção
/// pequena da mesma versão ganha letra — 0.2.4a, 0.2.4b, até 0.2.4c
/// (no máximo 3 correções com letra); depois sobe o patch (0.2.5).
/// A letra vive aqui, no título e na tag; o `pubspec.yaml` fica na
/// base numérica (0.2.4) e quem sobe é o versionCode.
const String appVersion = '0.2.17b';

/// Título da janela: identifica a build assim que o app abre.
const String appWindowTitle = 'PotePlay $appVersion';

/// User-Agent enviado a extensões, canais e fontes.
const String appUserAgent = 'PotePlay/$appVersion';

/// versionCode Android da 0.2.17b-instavel (pubspec `0.2.17+2172`).
/// Esquema crescente: ((major*100+minor)*100+patch)*10 + revisão
/// (instável 0; revisão com letra a=1, b=2, c=3; estável fecha a base).
/// Ex.: 0.2.4-instavel=+2040, 0.2.4c-instavel=+2043.
/// Nunca reutilizar nem diminuir: Android recusa downgrade.
const int appVersionCode = 2172;
