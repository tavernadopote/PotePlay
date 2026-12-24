/// Versão do PotePlay — fonte única da verdade no Dart.
///
/// Usada no título da janela, no Sobre e no User-Agent das requisições.
/// Ao subir a versão, atualizar aqui, em `pubspec.yaml` e no título da
/// janela Linux (`linux/runner/my_application.cc`, que não lê Dart).
const String appVersion = '0.2.2';

/// Título da janela: identifica a build assim que o app abre.
const String appWindowTitle = 'PotePlay $appVersion';

/// User-Agent enviado a extensões, canais e fontes.
const String appUserAgent = 'PotePlay/$appVersion';

/// versionCode Android da 0.2.2-instavel (pubspec `0.2.2+2020`).
/// Esquema crescente: ((major*100+minor)*100+patch)*10 + revisão
/// da mesma versão (instável 0, estável 1; correções sobem a revisão).
/// Ex.: 0.1.2-instavel=+1020, 0.1.2 estável=+1021, 0.2.0-instavel=+2000, 0.2.0 estável=+2001.
/// Nunca reutilizar nem diminuir: Android recusa downgrade.
const int appVersionCode = 2020;
