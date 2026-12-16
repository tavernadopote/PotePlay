/// Versão do PotePlay — fonte única da verdade no Dart.
///
/// Usada no título da janela, no Sobre e no User-Agent das requisições.
/// Ao subir a versão, atualizar aqui, em `pubspec.yaml` e no título da
/// janela Linux (`linux/runner/my_application.cc`, que não lê Dart).
const String appVersion = '0.0.32';

/// Título da janela: identifica a build assim que o app abre.
const String appWindowTitle = 'PotePlay $appVersion';

/// User-Agent enviado a extensões, canais e fontes.
const String appUserAgent = 'PotePlay/$appVersion';
