import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui show instantiateImageCodec;
import 'dart:ui' show PlatformDispatcher;
import 'dart:io' show Directory, Platform, Process;

import 'package:flutter/gestures.dart' show PointerDeviceKind, kBackMouseButton;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:dynamic_system_colors/dynamic_system_colors.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'anilist.dart';
import 'anilist_auth.dart';
import 'anilist_phone_login.dart';
import 'anime_pairing.dart';
import 'app_version.dart';
import 'auth.dart';
import 'channels.dart';
import 'config_transfer.dart';
import 'device.dart';
import 'disk_cache.dart';
import 'episode_alerts.dart';
import 'error_report.dart';
import 'external_player.dart';
import 'extensions.dart';
import 'floating.dart';
import 'languages.dart';
import 'local_base.dart';
import 'local_media.dart';
import 'player.dart';

// PlayLoadingPage mora no player.dart (aba Canais usa a mesma
// tela); reexportada aqui pra quem já importava do main.
export 'player.dart' show PlayLoadingPage;
import 'profiles.dart';
import 'qr_text.dart';
import 'smart_logo.dart';
import 'system_colors.dart';
import 'settings.dart';
import 'skip_segments.dart';
import 'simkl.dart';
import 'tmdb.dart';
import 'torrent.dart';
import 'tracking.dart';
import 'trakt.dart';
import 'trakt_auth.dart';
import 'tv_add_extension.dart';
import 'trailers.dart';
import 'update_check.dart';

// client_id do Simkl: embutido e fixo (defaultClientId em
// simkl.dart). Sem UI de troca — decisão do Leandro
// (15/12/2026) pelo risco de uso mal-intencionado.

/// Idioma da sinopse TMDB: 'auto' (idioma do app/aparelho,
/// padrão) ou código de idioma da lista completa (Leandro,
/// 19/12/2026 — TMDB oferece muito mais que pt/en).
final overviewLangNotifier = ValueNotifier<String>('auto');

/// Chave TMDB do próprio usuário (opcional; sem ela, sinopse do Simkl).
/// Valor efetivo pro perfil ativo (compartilhamento abaixo).
final tmdbKeyNotifier = ValueNotifier<String>('');

/// Client ID do Trakt colado pela pessoa (Contas → Trakt),
/// enquanto o oficial do PotePlay não é registrado. É
/// identificador público do app dela, não segredo; o Client
/// Secret nunca entra no PotePlay.
final traktClientIdNotifier = ValueNotifier<String>('');

String get effectiveTraktClientId => officialTraktClientId.isNotEmpty
    ? officialTraktClientId
    : traktClientIdNotifier.value.trim();

/// Rastreio de anime (Leandro, 22/12/2026): AniList
/// conectada manda; sem conexão, Simkl. Filme/série sempre
/// Simkl. Local sempre grava (biblioteca do aparelho).
bool animeTracksOnAniList(MediaItem item) =>
    item.endpointType == 'anime' &&
    aniListAuth.isConnected &&
    item.ids['anilist'] != null;

/// Sobe status/progresso/nota do anime pra AniList.
/// Best-effort com erro propagado pra tela avisar.
Future<void> syncAnimeToAniList(
  MediaItem item, {
  String? appStatus,
  int? progress,
  int? rating,
  bool clearRating = false,
}) async {
  final id = int.tryParse(item.ids['anilist'] ?? '');
  if (id == null || !aniListAuth.isConnected) return;
  await AniListApi(token: aniListAuth.token).saveEntry(
    id,
    status: aniListStatusOf(appStatus),
    progress: progress,
    score: clearRating ? 0 : (rating == null ? null : rating * 10),
  );
}

/// Compartilhar a chave TMDB por perfil (Leandro, 19/12/2026):
/// caixa grande com caixinhas — dono compartilha ou guarda só
/// pra si; quem recebe e apaga, apaga só pra si, nunca pro dono
/// (a chave salva pode ser o que resta se perder a conta TMDB).
class TmdbKeySharing {
  String? ownerProfileId;
  bool shared = true;
  Set<String> hiddenForProfiles = {};
  bool hasStoredKey = false;

  bool get ownedByActive =>
      ownerProfileId == null || ownerProfileId == profileStore.activeId;

  bool visibleForActive() =>
      hasStoredKey &&
      !hiddenForProfiles.contains(profileStore.activeId) &&
      (shared || ownedByActive);

  Future<void> reload() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString('tmdb_api_key') ?? '';
    hasStoredKey = stored.trim().isNotEmpty;
    ownerProfileId = prefs.getString('tmdb_owner_profile');
    shared = prefs.getBool('tmdb_shared') ?? true;
    hiddenForProfiles =
        (prefs.getStringList('tmdb_hidden_profiles') ?? const []).toSet();
    tmdbKeyNotifier.value = visibleForActive() ? stored : '';
  }

  Future<void> save(String value, {required bool share}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('tmdb_api_key', value);
    await prefs.setString('tmdb_owner_profile', profileStore.activeId);
    await prefs.setBool('tmdb_shared', share);
    await prefs.remove('tmdb_hidden_profiles');
    await reload();
  }

  Future<void> setShared(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('tmdb_shared', value);
    if (value) await prefs.remove('tmdb_hidden_profiles');
    await reload();
  }

  /// Apagar: dono apaga a chave de verdade; quem só recebeu
  /// compartilhada esconde só pra si. Retorna true se apagou
  /// de verdade.
  Future<bool> deleteForActive() async {
    final prefs = await SharedPreferences.getInstance();
    if (ownedByActive) {
      await prefs.remove('tmdb_api_key');
      await prefs.remove('tmdb_owner_profile');
      await prefs.remove('tmdb_shared');
      await prefs.remove('tmdb_hidden_profiles');
      await reload();
      return true;
    }
    hiddenForProfiles.add(profileStore.activeId);
    await prefs.setStringList(
      'tmdb_hidden_profiles',
      hiddenForProfiles.toList(),
    );
    await reload();
    return false;
  }
}

final tmdbKeySharing = TmdbKeySharing();

/// O que o TMDB pode fazer no app (Contas → TMDB). Com a chave,
/// tudo vem ativado por padrão; a pessoa desativa o que não quer
/// (ex.: prefere os títulos do Simkl aos do TMDB).
class TmdbFeatures {
  const TmdbFeatures({
    this.overview = true,
    this.cast = true,
    this.extras = true,
    this.search = true,
    this.localizedTitles = true,
  });
  final bool overview; // sinopse localizada
  final bool cast; // elenco + filmografia
  final bool extras; // onde assistir, criação, coleção, palavras-chave
  final bool search; // busca ampliada (pessoas/estúdios/coleções/keywords)
  final bool localizedTitles; // títulos em português do TMDB

  TmdbFeatures copyWith({
    bool? overview,
    bool? cast,
    bool? extras,
    bool? search,
    bool? localizedTitles,
  }) => TmdbFeatures(
    overview: overview ?? this.overview,
    cast: cast ?? this.cast,
    extras: extras ?? this.extras,
    search: search ?? this.search,
    localizedTitles: localizedTitles ?? this.localizedTitles,
  );

  static Future<TmdbFeatures> load(SharedPreferences prefs) async =>
      TmdbFeatures(
        overview: prefs.getBool('tmdb_use_overview') ?? true,
        cast: prefs.getBool('tmdb_use_cast') ?? true,
        extras: prefs.getBool('tmdb_use_extras') ?? true,
        search: prefs.getBool('tmdb_use_search') ?? true,
        localizedTitles: prefs.getBool('tmdb_use_titles') ?? true,
      );

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('tmdb_use_overview', overview);
    await prefs.setBool('tmdb_use_cast', cast);
    await prefs.setBool('tmdb_use_extras', extras);
    await prefs.setBool('tmdb_use_search', search);
    await prefs.setBool('tmdb_use_titles', localizedTitles);
  }
}

final tmdbFeaturesNotifier = ValueNotifier<TmdbFeatures>(const TmdbFeatures());

/// TMDB utilizável agora: tem chave do usuário.
bool get tmdbAvailable => tmdbKeyNotifier.value.trim().isNotEmpty;

/// Formato do card pela proporção REAL da imagem (Leandro,
/// 18/12/2026): logo de canal espremido em pôster vertical e
/// capa horizontal cortada/borrada eram o mesmo erro — forçar
/// tudo no molde 2:3. A imagem manda: pôster, quadrado/logo
/// ou capa horizontal.
enum CardImageFormat { poster, square, horizontal }

CardImageFormat classifyCardImage(double? aspect, {bool isLive = false}) {
  if (aspect == null || aspect <= 0) {
    return isLive ? CardImageFormat.square : CardImageFormat.poster;
  }
  if (aspect < 0.85) return CardImageFormat.poster;
  if (aspect <= 1.3) return CardImageFormat.square;
  return CardImageFormat.horizontal;
}

/// Fonte do Descobrir/busca de títulos: 'auto' segue a
/// configuração (TMDB com chave + toggle ligado, senão Simkl),
/// 'simkl' força Simkl, 'tmdb' força TMDB (híbrido: anime
/// continua Simkl). Seletor visível na barra do Descobrir.
final discoverSourceNotifier = ValueNotifier<String>('auto');
String get tmdbLanguage {
  final v = overviewLangNotifier.value;
  if (v == 'auto') {
    final loc = deviceLocale;
    final country = loc.countryCode;
    return country == null || country.isEmpty
        ? loc.languageCode
        : '${loc.languageCode}-$country';
  }
  return switch (v) {
    'pt' => 'pt-BR',
    'en' => 'en-US',
    _ => v,
  };
}

/// Idioma do aparelho (padrão dos títulos e da localização).
Locale get deviceLocale => PlatformDispatcher.instance.locale;

/// Preferência de idioma de títulos pra este item: filmes/
/// séries e animes têm configuração separada (Localização).
String titleLanguagePreference(MediaItem item) => item.endpointType == 'anime'
    ? appSettings.titleLangAnime
    : appSettings.titleLangMoviesSeries;

/// Idioma de exibição resolvido ('pt', 'en'...), ou os
/// especiais 'romaji'/'original'. 'device' segue o aparelho.
String resolvedTitleLanguage(MediaItem item) {
  final pref = titleLanguagePreference(item);
  if (pref == 'romaji' || pref == 'original') return pref;
  if (pref == 'device') return deviceLocale.languageCode;
  return pref;
}

/// Tag TMDB do idioma de títulos (filmes/séries) pra consultas
/// de busca/descobrir: a consulta já volta no idioma de
/// exibição, então card e Detalhe mostram o mesmo nome.
String get titleTmdbLanguage {
  final pref = appSettings.titleLangMoviesSeries;
  final lang = pref == 'device' ? deviceLocale.languageCode : pref;
  return switch (lang) {
    'pt' => 'pt-BR',
    'en' => 'en-US',
    'romaji' || 'original' => 'en-US',
    _ => lang,
  };
}

/// Tag TMDB do idioma de títulos DESTE item (anime pode
/// divergir). Null = romaji/original, sem consulta de título.
String? titleLanguageTagOf(MediaItem item) {
  final lang = resolvedTitleLanguage(item);
  if (lang == 'romaji' || lang == 'original') return null;
  return switch (lang) {
    'pt' => 'pt-BR',
    'en' => 'en-US',
    _ => lang,
  };
}

/// País/idioma de localização resolvido (alvo do filtro
/// Localizado), independente do idioma de exibição.
({String language, String? country, String tag}) get localizationTarget {
  final pref = appSettings.localizationLocale;
  if (pref == 'device') {
    final loc = deviceLocale;
    final country = loc.countryCode;
    return (
      language: loc.languageCode,
      country: country,
      tag: country == null || country.isEmpty
          ? loc.languageCode
          : '${loc.languageCode}-$country',
    );
  }
  final parts = pref.split('-');
  return (
    language: parts.first,
    country: parts.length > 1 ? parts[1] : null,
    tag: pref,
  );
}

/// Título TMDB virando item do catálogo (busca híbrida/pré-carga).
/// O id TMDB fica em ids: abrir o Detalhe resolve no Simkl pela
/// ponte (pública, cacheada) p/ rastreio e fontes.
MediaItem mediaItemOfTmdbTitle(TmdbTitle t) => MediaItem(
  title: t.title,
  year: t.year,
  endpointType: t.mediaType == 'tv' ? 'tv' : 'movies',
  rating: t.rating,
  overview: t.overview,
  genres: t.genres,
  ids: {'tmdb': '${t.tmdbId}'},
  externalPosterUrl: t.posterUrl,
  externalFanartUrl: t.backdropUrl,
  country: t.country,
  // Data real da fonte: sem ela a mescla ordenava só pelo
  // ano e anime/filme/série não intercalavam por lançamento.
  released: t.mediaType == 'tv' ? null : t.releaseDate,
  firstAired: t.mediaType == 'tv' ? t.releaseDate : null,
  certification: t.certification,
  originalLanguage: t.originalLanguage,
  enTitle: t.originalTitle == t.title ? null : t.originalTitle,
  // A consulta já foi no idioma configurado: este é o título
  // de exibição; o original fica como alternativo pesquisável.
  localizedTitle: t.title,
  localizedTitleLanguage: titleTmdbLanguage,
  sources: const ['tmdb'],
  altTitles: [
    if (t.originalTitle != null &&
        t.originalTitle!.trim().isNotEmpty &&
        t.originalTitle!.trim().toLowerCase() != t.title.toLowerCase())
      AltTitle(name: t.originalTitle!.trim()),
  ],
);

/// Título que a tela mostra: o localizado no idioma
/// configurado, quando existe e o recurso está ligado.
/// Buscar pelo nome em outro idioma acha a obra (alternativo),
/// mas a exibição é sempre no idioma escolhido. Sem título
/// localizado (sem chave TMDB, recurso desligado ou obra que
/// o TMDB não tem), vale o nome do Simkl — em inglês
/// configurado, o en_title quando existe.
String displayTitleOf(MediaItem item) {
  if (!tmdbFeaturesNotifier.value.localizedTitles) return item.title;
  final lang = resolvedTitleLanguage(item);
  String? altOfType(bool Function(String type) test) {
    for (final alt in item.altTitles) {
      final type = alt.type?.toLowerCase() ?? '';
      if (test(type) && alt.name.trim().isNotEmpty) return alt.name.trim();
    }
    return null;
  }

  if (lang == 'romaji') {
    // Título do Simkl pra anime já é o romanizado; alternativo
    // marcado romaji vence quando existe.
    return altOfType((t) => t == 'romaji') ?? item.title;
  }
  if (lang == 'original') {
    return altOfType((t) => t == 'original') ??
        (item.originalLanguage == null
            ? null
            : altOfType((t) => t.split('-').first == item.originalLanguage)) ??
        item.title;
  }
  final localized = item.localizedTitle?.trim();
  if (localized != null &&
      localized.isNotEmpty &&
      item.localizedTitleLanguage?.toLowerCase().split('-').first == lang) {
    return localized;
  }
  // Alternativo com tag do idioma (Simkl): mesmo nome no card
  // e no Detalhe, sem precisar de chave TMDB.
  final tagged = altOfType((t) => t.split('-').first == lang);
  if (tagged != null) return tagged;
  if (lang == 'en') {
    final en = item.enTitle?.trim();
    if (en != null && en.isNotEmpty) return en;
  }
  return item.title;
}

/// Completa o título localizado dos resultados de busca que
/// vieram do Simkl/base local (os do TMDB já vêm no idioma).
/// Consulta leve e cacheada no TMDB, em lotes pequenos pra
/// não martelar a rede da TV; falha mantém o nome atual.
/// Sem chave ou com o recurso desligado, não faz nada —
/// título do Simkl é a escolha de quem desligou.
Future<List<MediaItem>> enrichLocalizedTitles(
  List<MediaItem> items, {
  TmdbApi? apiOverride,
  String? languageOverride,
}) async {
  if (!tmdbAvailable || !tmdbFeaturesNotifier.value.localizedTitles) {
    return items;
  }
  final api = apiOverride ?? TmdbApi(tmdbKeyNotifier.value.trim());
  final out = [...items];
  // Cada item no SEU idioma de títulos (anime pode divergir);
  // [languageOverride] força um idioma (sinal do filtro
  // Localizado, quando difere do idioma de exibição).
  String? tagFor(MediaItem item) =>
      languageOverride ?? titleLanguageTagOf(item);
  final pending = <int>[
    for (var i = 0; i < out.length; i++)
      if (out[i].tmdbId != null &&
          tagFor(out[i]) != null &&
          !(out[i].localizedTitleLanguage == tagFor(out[i]) &&
              (out[i].localizedTitle?.trim().isNotEmpty ?? false)) &&
          !out[i].hasLocalizedTitleFor(tagFor(out[i])!.split('-').first))
        i,
  ];
  const batch = 8;
  for (var start = 0; start < pending.length; start += batch) {
    final slice = pending.sublist(
      start,
      start + batch > pending.length ? pending.length : start + batch,
    );
    await Future.wait([
      for (final i in slice)
        () async {
          final language = tagFor(out[i])!;
          final title = await api.localizedTitle(
            out[i].endpointType,
            out[i].tmdbId!,
            language: language,
            animeType: out[i].animeType,
          );
          if (title != null) {
            out[i] = out[i].withLocalizedTitle(title, language);
          }
        }(),
    ]);
  }
  return out;
}

bool _preloadStarted = false;

/// Pré-carga automática da base local (texto primeiro): populares
/// de filme/série do TMDB, no máximo 1×/24 h, em segundo plano e
/// sequencial. Capas não baixam aqui — só o caminho fica salvo e
/// a imagem carrega quando aparece na tela. Sem chave TMDB, a
/// base se alimenta do CDN do Simkl (Home/calendário) e do uso,
/// sem gastar cota.
Future<void> preloadLocalBase() async {
  // Modo econômico: pré-carga desligada (menos chamadas).
  if (appSettings.economicMode) return;
  if (_preloadStarted) return;
  _preloadStarted = true;
  try {
    await localBase.ensureLoaded();
    final at = localBase.preloadedAt;
    if (at != null &&
        DateTime.now().difference(at) < const Duration(hours: 24)) {
      return;
    }
    final key = tmdbKeyNotifier.value.trim();
    if (key.isEmpty || !tmdbFeaturesNotifier.value.search) return;
    final tmdb = TmdbApi(key);
    for (final kind in const ['movie', 'tv']) {
      for (var page = 1; page <= 10; page++) {
        final r = await tmdb.discoverPopular(
          kind,
          page: page,
          language: titleTmdbLanguage,
        );
        if (r.titles.isEmpty) break;
        await localBase.remember(r.titles.map(mediaItemOfTmdbTitle));
      }
    }
    localBase.markPreloaded();
  } catch (_) {
    // Pré-carga é bônus: falhar não aparece pro usuário.
  }
}

/// Sessão do Simkl (AUTH V2), tokens do perfil ativo.
final simklAuth = SimklAuth();

/// Perfis de família locais.
final profileStore = ProfileStore();

/// Corte do perfil ativo na exibição de qualquer lista:
/// infantil esconde acima do teto e sem classificação
/// conhecida (completada da base local quando já vista).
List<MediaItem> profileVisibleItems(
  List<MediaItem> items, {
  bool explicitAdultOptIn = false,
}) {
  final profile = profileStore.active;
  // Clique explícito numa tag adulta é opt-in do perfil
  // adulto pra aquela página, mesmo com "ocultar adulto"
  // ligado nas recomendações. Infantil NUNCA entra aqui.
  if (explicitAdultOptIn && !profile.kid) return items;
  if (!profile.kid && !profile.hideAdult) return items;
  return [
    for (final item in items)
      if (profile.allowsItem(
        item.certification == null && localBase.certificationFor(item) != null
            ? item.mergedWith(
                MediaItem(
                  title: item.title,
                  certification: localBase.certificationFor(item),
                ),
              )
            : item,
      ))
        item,
  ];
}

/// Completa a classificação com a já vista na base local:
/// lista do Simkl/TMDB nem sempre traz certification, e sem
/// completar o filtro de faixa cortava título conhecido.
MediaItem withKnownCertification(MediaItem item) {
  if (item.certification != null) return item;
  final known = localBase.certificationFor(item);
  if (known == null) return item;
  return item.mergedWith(MediaItem(title: item.title, certification: known));
}

/// Rótulo adulto de chip do Detalhe/filtro (Hentai/Ecchi/
/// erótico). Infantil não vê o chip; adulto vê e o clique é
/// o opt-in da página da tag.
bool isAdultChipLabel(String label) =>
    RegExp(r'hentai|ecchi|erotic|adult', caseSensitive: false).hasMatch(label);

/// Slug de gênero do Simkl a partir do rótulo do Detalhe.
String discoverGenreSlug(String label) => label
    .trim()
    .toLowerCase()
    .replaceAll('science fiction', 'science-fiction')
    .replaceAll(' ', '-');

/// Filtro do clique num gênero/tag do Detalhe: slug que o
/// endpoint de gêneros do Simkl aceita vira [DiscoverFilters.genre];
/// o resto (Hentai incluso — fora do vocabulário, voltava
/// `null`/vazio) vira [DiscoverFilters.tag], que busca na base
/// local + AniList em perfil adulto.
DiscoverFilters detailChipDiscoverFilters(
  String type,
  String label, {
  required Set<String> supportedGenreSlugs,
}) {
  final slug = discoverGenreSlug(label);
  return supportedGenreSlugs.contains(slug)
      ? DiscoverFilters(type: type, genre: slug)
      : DiscoverFilters(type: type, tag: label.trim());
}

/// Sempre abrir "Quem vai assistir?" ao iniciar (global, não
/// por perfil — Leandro, 18/12/2026). LIGADO por padrão
/// (refino 19/12/2026): com 2+ usuários pergunta quem vai
/// assistir; com 1 só pula direto nele; desligado entra no
/// usuário anterior. Sem usuário nenhum, sempre abre a
/// criação, independente da opção.
final profilesOnStartupNotifier = ValueNotifier<bool>(true);

/// Regra da abertura (pura, testável): sem usuário criado
/// sempre abre; opção ligada só pergunta com 2+ usuários;
/// desligada entra direto no anterior.
bool shouldOpenProfilesOnStartup({
  required bool setting,
  required bool needsFirstProfile,
  required int profileCount,
}) => needsFirstProfile || (setting && profileCount >= 2);

/// Primeira abertura de app novo: abre direto na escolha de
/// usuário, com criar novo visível (Leandro, 19/12/2026).
/// Quem manda é [ProfileStore.needsFirstProfile]: sem usuário
/// criado, não há pra onde voltar.
bool get firstRunProfiles => profileStore.needsFirstProfile;

Future<void> setProfilesOnStartup(bool value) async {
  profilesOnStartupNotifier.value = value;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool('profiles_on_startup', value);
}

/// Sessão ociosa na TV (Leandro, 20/12/2026): depois de um
/// tempo sem uso — app em segundo plano/fechado ou parado na
/// tela — reabre em "Quem vai assistir?" e limpa o cache
/// leve. 0 = desligado. Padrão 60 min, só com 2+ usuários.
final tvIdleProfileMinutesNotifier = ValueNotifier<int>(60);
const tvIdleProfileOptions = [0, 15, 30, 60, 120, 240];

bool shouldReopenProfilesAfterIdle({
  required bool isTv,
  required int minutes,
  required int profileCount,
  required int? lastBackgroundMs,
  required int nowMs,
}) {
  if (!isTv || minutes <= 0 || profileCount < 2) return false;
  if (lastBackgroundMs == null) return false;
  return nowMs - lastBackgroundMs >= minutes * 60 * 1000;
}

Future<void> setTvIdleProfileMinutes(int value) async {
  tvIdleProfileMinutesNotifier.value = value;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setInt('tv_idle_profile_minutes', value);
}

/// Cache leve da sessão: imagens decodificadas e caches de
/// leitura em memória. Nunca login, biblioteca, fila
/// pendente nem disco.
void clearLightSessionCache() {
  PaintingBinding.instance.imageCache
    ..clear()
    ..clearLiveImages();
  SimklApi.clearLightMemoryCaches();
  skipSegmentsClient.clearCache();
}

/// Extensões Stremio instaladas pelo usuário (global, sem loja).
final addonStore = AddonStore();

/// Há extensão ligada que oferece fontes (recurso stream)?
bool get hasSourceExtensions => addonStore.enabled.any(
  (a) => a.manifest.resources.any((r) => r.name == 'stream'),
);

/// Botões Assistir/Fontes visíveis: com extensão de fontes,
/// ou sempre, se a pessoa configurou assim (Leandro,
/// 19/12/2026 — app zerado não mostra botão sem destino).
bool get showSourceButtons =>
    hasSourceExtensions || appSettings.alwaysShowSourceButtons;

/// Listas de canais do usuário (M3U, sem lista embutida).
final channelStore = ChannelStore()..addonStore = addonStore;

/// Última fonte por título/episódio (próximo episódio na mesma
/// fonte/bingeGroup e reusar o link do mesmo episódio).
final lastSourceCache = LastSourceCache();

/// Bases de segmentos puláveis (AniSkip/IntroDB), cache da sessão.
final skipSegmentsClient = SkipSegmentsClient();

/// Navegador raiz (atalho Esc volta de qualquer tela).
final navigatorKey = GlobalKey<NavigatorState>();

/// Pedido de troca de aba vindo de atalho (Ctrl+K ou /).
final shellTabNotifier = ValueNotifier<int>(0);

/// Destinos da navegação principal (coluna/cabeçalho/barra).
const shellDestinations = [
  (Icons.home_outlined, Icons.home, 'Início'),
  (Icons.explore_outlined, Icons.explore, 'Descobrir'),
  (Icons.bookmark_border, Icons.bookmark, 'Minha Lista'),
  (Icons.calendar_month_outlined, Icons.calendar_month, 'Calendário'),
  (Icons.live_tv_outlined, Icons.live_tv, 'Canais'),
  (Icons.settings_outlined, Icons.settings, 'Configurações'),
];

/// Foco de cada destino no Shell (coluna ou cabeçalho): o
/// voltar do Descobrir no modo TV mira aqui no segundo toque.
/// O cabeçalho repetido no Detalhe usa nós próprios, pra não
/// prender o mesmo nó em duas árvores ao mesmo tempo.
final shellNavFocusNodes = [
  for (final d in shellDestinations) FocusNode(debugLabel: 'nav-${d.$3}'),
];

/// Botão de perfil do cabeçalho: também é navegação (subir
/// da busca pode cair nele; voltar em 2 passos reconhece).
final shellProfileFocusNode = FocusNode(debugLabel: 'shell-profile');

/// Pedido de foco no campo de busca.
final searchFocusTick = ValueNotifier<int>(0);

/// Re-clicar no Início já estando nele = atualizar a Home
/// (Leandro, 16/12/2026: sem botão de atualizar solto no topo).
final homeRefreshTick = ValueNotifier<int>(0);

/// Organização explícita na própria Home (menu do carrossel:
/// mover/ocultar/fixar): único ajuste que reflete na hora.
/// Uso adaptativo acumula pelo fundo e só reorganiza ao
/// atualizar/sair e voltar (Home estática, Leandro 18/12/2026).
final homeRowsExplicitTick = ValueNotifier<int>(0);

/// Mesmo gesto no Calendário: re-clicar recarrega a semana/mês.
final calendarRefreshTick = ValueNotifier<int>(0);

/// Toque repetido na aba ativa (Leandro, 20/12/2026): volta
/// ao início/recarrega a seção. Valor = (aba, contador).
final shellRetapTick = ValueNotifier<(int, int)>((0, 0));

/// Voltar dentro da aba ativa antes de subir pra Home:
/// quem tem nível interno aberto (filtros do Descobrir,
/// categoria estreita das Configurações) registra aqui e
/// devolve true se consumiu o voltar.
final shellInnerBackHandlers = <bool Function()>[];

/// Evita o mesmo voltar ser tratado duas vezes (PopScope da
/// aba + PopScope do Shell na mesma rota).
int shellBackHandledMicros = 0;
bool get shellBackJustHandled =>
    DateTime.now().microsecondsSinceEpoch - shellBackHandledMicros < 50000;

/// Link stremio:// de qualquer site: busca o manifesto e
/// pede confirmação com nome/logo/host (sem mostrar a parte
/// de configuração da URL). Já instalada = atualizar.
Future<void> confirmStremioInstall(String link) async {
  final context = navigatorKey.currentContext;
  if (context == null) return;
  try {
    final prepared = await addonStore.prepareInstall(link);
    if (!context.mounted) return;
    final host = Uri.tryParse(prepared.url)?.host ?? '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          prepared.existing != null
              ? 'Atualizar extensão?'
              : 'Instalar extensão?',
        ),
        content: Row(
          children: [
            SmartLogo(
              url: prepared.manifest.logo,
              width: 44,
              height: 44,
              radius: appSettings.geoRadius(10),
              padding: 4,
              fallback: const Icon(Icons.extension_outlined, size: 26),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                '${prepared.manifest.name}'
                '${prepared.manifest.version != null ? ' v${prepared.manifest.version}' : ''}'
                '\n$host',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            autofocus: true,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(prepared.existing != null ? 'Atualizar' : 'Instalar'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final result = await addonStore.installPrepared(
      prepared.url,
      prepared.manifest,
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Extensão ${result.addon.manifest.name} '
            '${result.updated ? 'atualizada' : 'instalada'}.',
          ),
        ),
      );
    }
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não consegui ler essa extensão.')),
      );
    }
  }
}

/// Abre uma página no navegador do sistema (ex.: /configure de
/// uma extensão).
Future<void> openExternalUrl(String url) async {
  if (Platform.isLinux || Platform.isMacOS) {
    await Process.start(Platform.isLinux ? 'xdg-open' : 'open', [url]);
  } else {
    await const MethodChannel('poteplay/auth').invokeMethod('openUrl', url);
  }
}

/// Confirmação da atualização (popup da abertura/Home e botão
/// em Configurações → Sobre): Android baixa o APK da ABI certa
/// com progresso e abre o instalador por cima; PC/Windows só
/// avisa e abre a release. Falha cai pra página da versão.
Future<void> performUpdate(BuildContext context, AvailableUpdate update) async {
  if (updateConfirmAction() == UpdateConfirmAction.openRelease) {
    await openExternalUrl(
      update.pageUrl.isNotEmpty
          ? update.pageUrl
          : (update.assetFor()?.url ?? ''),
    );
    return;
  }
  final arch = await currentAndroidArch();
  final asset = update.assetFor(arch: arch);
  final dir = await updateDownloadDirectory();
  if (!context.mounted) return;
  if (asset == null || dir == null) {
    if (update.pageUrl.isNotEmpty) await openExternalUrl(update.pageUrl);
    return;
  }
  final progress = ValueNotifier<double?>(null);
  unawaited(
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: Text('Baixando PotePlay ${update.version.label}'),
        content: ValueListenableBuilder<double?>(
          valueListenable: progress,
          builder: (_, value, _) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LinearProgressIndicator(value: value),
              const SizedBox(height: 12),
              Text(
                value == null
                    ? 'Baixando…'
                    : 'Baixando… ${(value * 100).clamp(0, 100).toStringAsFixed(0)}%',
              ),
            ],
          ),
        ),
      ),
    ),
  );
  try {
    final apk = await downloadUpdateAsset(
      asset,
      directory: dir,
      onProgress: (f) => progress.value = f,
    );
    if (context.mounted) Navigator.of(context).pop();
    final outcome = await installAndroidUpdate(apk);
    if (!context.mounted) return;
    if (outcome == 'permission') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Permita instalar apps do PotePlay e toque em '
            'atualizar de novo.',
          ),
          duration: Duration(seconds: 10),
        ),
      );
    } else if (outcome == null && update.pageUrl.isNotEmpty) {
      await openExternalUrl(update.pageUrl);
    }
  } catch (_) {
    if (context.mounted) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Download da atualização falhou; tente de novo.'),
        ),
      );
    }
  }
}

/// Atualização conhecida e ainda não instalada: vira cartaz
/// na Home (0.1.4) mesmo depois de dispensar o popup.
final pendingUpdateNotifier = ValueNotifier<AvailableUpdate?>(null);

/// Popup de atualização ao abrir (Home): versão, listinha
/// curta e confirmar/dispensar. Dispensar cala esta versão.
Future<void> showUpdatePopup(
  BuildContext context,
  AvailableUpdate update,
) async {
  final android =
      updateConfirmAction() == UpdateConfirmAction.downloadAndInstall;
  final notes = update.notes.length > 600
      ? '${update.notes.substring(0, 600)}…'
      : update.notes;
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(
        'PotePlay ${update.version.label}'
        '${update.unstable ? ' (instável)' : ''} disponível',
      ),
      content: SingleChildScrollView(
        child: Text(
          notes.isEmpty
              ? (android
                    ? 'Baixar e instalar por cima, sem perder nada?'
                    : 'Nova versão na página de releases.')
              : notes,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            unawaited(UpdateAutoCheck.dismiss(update.version.label));
            Navigator.of(dialogContext).pop();
          },
          child: const Text('Agora não'),
        ),
        FilledButton(
          autofocus: true,
          onPressed: () {
            Navigator.of(dialogContext).pop();
            unawaited(performUpdate(context, update));
          },
          child: Text(android ? 'Atualizar agora' : 'Ver release'),
        ),
      ],
    ),
  );
}

/// Chave de dedupe de títulos: tipo + fonte + id. Id sozinho
/// colide — filme e série repetem número no TMDB, e o id do
/// Simkl pode igualar o do TMDB de outro título; sem a fonte
/// um título escondia o outro na grade do Todos. Sem id,
/// título+ano (também com o tipo junto).
String mediaItemDedupeKey(MediaItem item) {
  final id = item.simklId != null
      ? 'simkl:${item.simklId}'
      : item.malId != null
      ? 'mal:${item.malId}'
      : item.kitsuId != null
      ? 'kitsu:${item.kitsuId}'
      : item.ids['anilist'] != null
      ? 'anilist:${item.ids['anilist']}'
      : item.tmdbId != null
      ? 'tmdb:${item.tmdbId}'
      : 'titulo:${item.title.toLowerCase()}|${item.year}';
  return '${item.endpointType}|$id';
}

/// PIN de perfil válido: 4 a 8 dígitos, só números.
bool isValidProfilePin(String pin) => RegExp(r'^\d{4,8}$').hasMatch(pin);

/// A rota do Shell é a do topo? Qualquer rota empilhada
/// (Detalhe, Descobrir solto, diálogo, player) faz canPop
/// ser verdadeiro — atalho global não age atrás dela.
bool get shellRouteIsOnTop {
  final nav = navigatorKey.currentState;
  return nav != null && !nav.canPop();
}

/// Há um campo de texto editável com foco? '/' digitando
/// nele é texto, não atalho de busca.
bool get editableTextHasFocus {
  final context = FocusManager.instance.primaryFocus?.context;
  if (context == null) return false;
  return context.widget is EditableText ||
      context.findAncestorWidgetOfExactType<EditableText>() != null;
}

void goToSearch() {
  // Atrás de rota empilhada o atalho não rouba o foco pra
  // aba escondida do Shell.
  if (!shellRouteIsOnTop) return;
  shellTabNotifier.value = 1;
  searchFocusTick.value++;
}

/// Atalho de busca (Ctrl+K ou '/'): desabilitado atrás de
/// rota empilhada — e o '/' também digitando em campo de
/// texto. Desabilitado, a tecla NÃO é consumida: o '/' é
/// digitado normalmente em vez de sumir no atalho.
class _SearchShortcutIntent extends Intent {
  const _SearchShortcutIntent({required this.fromSlash});
  final bool fromSlash;
}

class _SearchShortcutAction extends Action<_SearchShortcutIntent> {
  @override
  bool isEnabled(_SearchShortcutIntent intent) =>
      shellRouteIsOnTop && (!intent.fromSlash || !editableTextHasFocus);

  @override
  Object? invoke(_SearchShortcutIntent intent) {
    goToSearch();
    return null;
  }
}

/// Esc = voltar respeitando PopScope (maybePop, não pop:
/// painel de filtros aberto / voltar em dois passos da TV
/// interceptam em vez de a rota cair direto).
class _BackShortcutIntent extends Intent {
  const _BackShortcutIntent();
}

class _BackShortcutAction extends Action<_BackShortcutIntent> {
  @override
  Object? invoke(_BackShortcutIntent intent) {
    final nav = navigatorKey.currentState;
    if (nav != null) unawaited(nav.maybePop());
    return null;
  }
}

/// Calendário é destino da navegação (índice 3, entre Minha
/// Lista e Canais), não página solta.
void goToCalendar() {
  shellTabNotifier.value = 3;
}

/// Pedido de status ao abrir Minha Lista pelo carrossel:
/// Continuar abre filtrado Assistindo, Minha Lista abre
/// Todos (Leandro, 19/12/2026).
final libraryStatusRequest = ValueNotifier<String?>(null);

/// Minha Lista é destino da navegação (índice 2).
void goToLibrary({String status = 'all'}) {
  libraryStatusRequest.value = status;
  shellTabNotifier.value = 2;
}

/// Transição suave padrão: desliza e esmaece.
PageRoute<T> fadeSlideRoute<T>({required WidgetBuilder builder}) {
  return PageRouteBuilder<T>(
    transitionDuration: const Duration(milliseconds: 260),
    reverseTransitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (context, animation, secondary) => builder(context),
    transitionsBuilder: (context, animation, secondary, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.04, 0),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Troca o perfil ativo: tema/layout e login Simkl passam a ser os dele.
Future<void> switchProfile(String id) async {
  await profileStore.setActive(id);
  await appSettings.loadForProfile(id);
  await simklAuth.loadForProfile(id);
  await aniListAuth.loadForProfile(id);
  await traktAuth.loadForProfile(id);
  addonStore.setActiveProfile(id);
  await tmdbKeySharing.reload();
  unawaited(api.loadLocalLibrary());
}

Future<void> main(List<String> args) async {
  // Rede de segurança: erro inesperado (ex.: stream quebrado) é
  // registrado, nunca fecha o app na cara do usuário.
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('PotePlay: erro capturado: $error');
    return true;
  };
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  // Leveza extrema: cache de imagens pequeno (TV alvo: 1 GB de RAM).
  PaintingBinding.instance.imageCache
    ..maximumSize = 60
    ..maximumSizeBytes = 12 << 20;
  final prefs = await SharedPreferences.getInstance();
  // Override antigo de client_id: ignorado e limpo.
  await prefs.remove('simkl_client_id');
  overviewLangNotifier.value = prefs.getString('overview_lang') ?? 'auto';
  diskCacheConfigNotifier.value = DiskCacheConfig(
    percent: prefs.getInt('disk_cache_percent') ?? 5,
    capMb: prefs.getInt('disk_cache_cap_mb') ?? 50,
  );
  tmdbFeaturesNotifier.value = await TmdbFeatures.load(prefs);
  discoverSourceNotifier.value = prefs.getString('discover_source') ?? 'auto';
  profilesOnStartupNotifier.value =
      prefs.getBool('profiles_on_startup') ?? true;
  tvIdleProfileMinutesNotifier.value =
      prefs.getInt('tv_idle_profile_minutes') ?? 60;
  AppSettings.deviceIsTv = await DeviceBridge.isTv();
  await profileStore.load();
  await appSettings.loadForProfile(profileStore.activeId);
  await simklAuth.loadForProfile(profileStore.activeId);
  await aniListAuth.loadForProfile(profileStore.activeId);
  await traktAuth.loadForProfile(profileStore.activeId);
  addonStore.setActiveProfile(profileStore.activeId);
  await tmdbKeySharing.reload();
  traktClientIdNotifier.value = prefs.getString('trakt_client_id') ?? '';
  await addonStore.load();
  await LocalPoster.loadAspectCache();
  await channelStore.load();
  unawaited(api.loadLocalLibrary());
  // Cores do sistema: arquivo JSON conhecido (Linux) primeiro;
  // pacote dynamic_system_colors como base/reserva (Android
  // Material You, Windows accent, Linux GTK).
  unawaited(() async {
    await SystemColors.instance.refresh();
    try {
      // Android Material You vem do CorePalette;
      // getAccentColor é macOS/Windows/GTK e volta null
      // no Android (app caía no verde reserva).
      final core = await DynamicColorPlugin.getCorePalette();
      final accent = core != null
          ? Color(core.primary.get(40))
          : await DynamicColorPlugin.getAccentColor();
      SystemColors.instance.setPackageSeed(accent, 'sistema');
    } catch (_) {}
  }());
  runApp(const PotePlayApp());
  // Install in Stremio (Android intent / Linux %u): confirma
  // antes de instalar, nunca direto; config da URL não loga.
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    String? link;
    for (final a in args) {
      if (a.startsWith('stremio://')) link = a;
    }
    if (Platform.isAndroid) {
      const channel = MethodChannel('poteplay/deeplink');
      channel.setMethodCallHandler((call) async {
        if (call.method == 'onLink') {
          await confirmStremioInstall(call.arguments.toString());
        }
      });
      link ??= await channel.invokeMethod<String>('initialLink');
    }
    if (link != null && link.startsWith('stremio://')) {
      await confirmStremioInstall(link);
    }
  });
}

SimklApi get api => SimklApi(defaultClientId, auth: simklAuth);

/// Rolagem suave configurável (Leandro, 17/12/2026), ligada
/// por padrão: física com inércia/elástico e arrastar com o
/// mouse nos carrosséis/listas/páginas. Desligada, física
/// firme (clamping) e sem arrastar com mouse — menos trabalho
/// pra aparelho fraco. Vale no app inteiro via MaterialApp.
class PoteScrollBehavior extends ScrollBehavior {
  const PoteScrollBehavior({required this.smooth});
  final bool smooth;

  @override
  Set<PointerDeviceKind> get dragDevices => smooth
      ? const {
          PointerDeviceKind.touch,
          PointerDeviceKind.mouse,
          PointerDeviceKind.stylus,
          PointerDeviceKind.trackpad,
        }
      : const {
          PointerDeviceKind.touch,
          PointerDeviceKind.stylus,
          PointerDeviceKind.trackpad,
        };

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) => smooth
      ? const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics())
      : const ClampingScrollPhysics(parent: AlwaysScrollableScrollPhysics());

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}

class PotePlayApp extends StatelessWidget {
  const PotePlayApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        appSettings,
        SystemColors.instance.seed,
        SystemColors.instance.background,
      ]),
      builder: (context, _) => MaterialApp(
        navigatorKey: navigatorKey,
        title: appWindowTitle,
        debugShowCheckedModeBanner: false,
        theme: appSettings.theme(Brightness.light),
        darkTheme: appSettings.theme(Brightness.dark),
        themeMode: appSettings.themeMode,
        scrollBehavior: PoteScrollBehavior(
          smooth: appSettings.effectiveSmoothScroll,
        ),
        builder: (context, child) {
          final mq = MediaQuery.of(context);
          return MediaQuery(
            data: mq.copyWith(
              textScaler: TextScaler.linear(appSettings.uiScale),
            ),
            child: Shortcuts(
              shortcuts: const {
                // Atalhos de PC: / ou Ctrl+K busca, Esc volta.
                SingleActivator(LogicalKeyboardKey.slash):
                    _SearchShortcutIntent(fromSlash: true),
                SingleActivator(LogicalKeyboardKey.keyK, control: true):
                    _SearchShortcutIntent(fromSlash: false),
                SingleActivator(LogicalKeyboardKey.escape):
                    _BackShortcutIntent(),
              },
              child: Actions(
                actions: {
                  _SearchShortcutIntent: _SearchShortcutAction(),
                  _BackShortcutIntent: _BackShortcutAction(),
                },
                // Botão lateral do mouse = voltar (PC), também
                // via maybePop pra respeitar o PopScope.
                child: Listener(
                  behavior: HitTestBehavior.translucent,
                  onPointerDown: (event) {
                    if (event.buttons & kBackMouseButton != 0) {
                      final nav = navigatorKey.currentState;
                      if (nav != null) unawaited(nav.maybePop());
                    }
                  },
                  child: TvIdleSessionGuard(
                    child: TvGlobalFocusRing(
                      child: TextFieldEscape(child: child!),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
        home: const Shell(),
      ),
    );
  }
}

/// Guarda da sessão ociosa na TV. Android TV pode manter o
/// processo vivo em segundo plano (onStop -> Flutter
/// `paused`) ou matar sem aviso; por isso o instante em que
/// saiu da frente fica salvo em disco e é conferido ao
/// voltar (`resumed`) e na abertura fria. Parado na frente
/// (sem tecla/toque) conta pelo timer. Nunca interrompe
/// rota empilhada (player/detalhe) no timer de frente; ao
/// voltar de segundo plano após o tempo, volta pra raiz e
/// pergunta quem vai assistir.
class TvIdleSessionGuard extends StatefulWidget {
  const TvIdleSessionGuard({super.key, required this.child});
  final Widget child;
  @override
  State<TvIdleSessionGuard> createState() => _TvIdleSessionGuardState();
}

class _TvIdleSessionGuardState extends State<TvIdleSessionGuard>
    with WidgetsBindingObserver {
  Timer? _timer;
  bool _opening = false;

  bool get _enabled =>
      appSettings.isTvLayout &&
      tvIdleProfileMinutesNotifier.value > 0 &&
      profileStore.profiles.length >= 2;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_onKey);
    appSettings.addListener(_schedule);
    profileStore.addListener(_schedule);
    tvIdleProfileMinutesNotifier.addListener(_schedule);
    _schedule();
    // Abertura fria depois de fechar/matar o app: se a tela
    // de perfis da abertura já vai abrir, ela resolve; senão
    // o tempo ocioso decide.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (shouldOpenProfilesOnStartup(
        setting: profilesOnStartupNotifier.value,
        needsFirstProfile: firstRunProfiles,
        profileCount: profileStore.profiles.length,
      )) {
        return;
      }
      await _checkBackgroundElapsed();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_onKey);
    appSettings.removeListener(_schedule);
    profileStore.removeListener(_schedule);
    tvIdleProfileMinutesNotifier.removeListener(_schedule);
    super.dispose();
  }

  DateTime? _lastArrowAt;
  LogicalKeyboardKey? _lastArrowKey;

  bool _onKey(KeyEvent event) {
    if (event is KeyDownEvent) _schedule();
    if (!appSettings.isTvLayout) return false;
    final key = event.logicalKey;
    // Cliques rápidos acumulados (Leandro, 21/12/2026): com a
    // TV lenta, repetições enfileiradas executavam depois e o
    // app "andava sozinho". OK/voltar repetido (segurar ou
    // fila) é descartado; seta repetida em rajada (<35 ms da
    // anterior, fila pós-travamento) também — segurar a seta
    // de verdade repete bem mais espaçado que isso.
    if (event is KeyRepeatEvent) {
      if (key == LogicalKeyboardKey.enter ||
          key == LogicalKeyboardKey.select ||
          key == LogicalKeyboardKey.gameButtonA ||
          key == LogicalKeyboardKey.goBack ||
          key == LogicalKeyboardKey.escape) {
        return true;
      }
      final now = DateTime.now();
      final last = _lastArrowAt;
      if (key == _lastArrowKey &&
          last != null &&
          now.difference(last).inMilliseconds < 35) {
        return true;
      }
      _lastArrowAt = now;
      _lastArrowKey = key;
    } else if (event is KeyDownEvent) {
      _lastArrowAt = DateTime.now();
      _lastArrowKey = key;
    }
    return false;
  }

  void _schedule() {
    _timer?.cancel();
    if (!_enabled || !mounted) return;
    _timer = Timer(
      Duration(minutes: tvIdleProfileMinutesNotifier.value),
      _onForegroundIdle,
    );
  }

  Future<void> _onForegroundIdle() async {
    if (!_enabled) return;
    // Player/detalhe/diálogo aberto: não arranca ninguém do
    // meio do vídeo; confere de novo em 1 minuto.
    if (!shellRouteIsOnTop) {
      _timer = Timer(const Duration(minutes: 1), _onForegroundIdle);
      return;
    }
    await _reopenProfiles();
  }

  Future<void> _reopenProfiles() async {
    if (_opening) return;
    final nav = navigatorKey.currentState;
    if (nav == null) return;
    _opening = true;
    clearLightSessionCache();
    nav.popUntil((route) => route.isFirst);
    await nav.push(
      fadeSlideRoute(builder: (_) => const ProfilesPage(initial: true)),
    );
    _opening = false;
    _schedule();
  }

  Future<void> _checkBackgroundElapsed() async {
    final prefs = await SharedPreferences.getInstance();
    final last = prefs.getInt('tv_last_background_at');
    await prefs.remove('tv_last_background_at');
    if (!mounted) return;
    if (shouldReopenProfilesAfterIdle(
      isTv: appSettings.isTvLayout,
      minutes: tvIdleProfileMinutesNotifier.value,
      profileCount: profileStore.profiles.length,
      lastBackgroundMs: last,
      nowMs: DateTime.now().millisecondsSinceEpoch,
    )) {
      await _reopenProfiles();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        _timer?.cancel();
        unawaited(() async {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setInt(
            'tv_last_background_at',
            DateTime.now().millisecondsSinceEpoch,
          );
        }());
      case AppLifecycleState.resumed:
        _schedule();
        unawaited(_checkBackgroundElapsed());
      case AppLifecycleState.inactive:
        break;
    }
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (_) => _schedule(),
    child: widget.child,
  );
}

/// Campo de texto não prende o foco (TV e PC): seta pra
/// cima/baixo sai do campo de uma linha pro vizinho naquela
/// direção, e voltar/Esc primeiro desfoca (fecha o teclado)
/// em vez de sair da tela inteira. Esquerda/direita seguem
/// movendo o cursor.
class TextFieldEscape extends StatefulWidget {
  const TextFieldEscape({super.key, required this.child});
  final Widget child;
  @override
  State<TextFieldEscape> createState() => TextFieldEscapeState();
}

class TextFieldEscapeState extends State<TextFieldEscape> {
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    final focus = FocusManager.instance.primaryFocus;
    // O nó de foco mora num Focus ancestral do EditableText.
    EditableText? editable;
    focus?.context?.visitAncestorElements((el) {
      if (el.widget is EditableText) {
        editable = el.widget as EditableText;
        return false;
      }
      return true;
    });
    if (editable == null || editable!.maxLines != 1) return false;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowUp:
        return focus!.focusInDirection(TraversalDirection.up);
      case LogicalKeyboardKey.arrowDown:
        return focus!.focusInDirection(TraversalDirection.down);
      case LogicalKeyboardKey.escape:
      case LogicalKeyboardKey.goBack:
        focus!.unfocus();
        return true;
      default:
        return false;
    }
  }

  @override
  Widget build(BuildContext context) =>
      Focus(autofocus: true, child: widget.child);
}

/// TextField em dois estados na TV: navegação pousa sem abrir
/// teclado e setas (inclusive lados) atravessam pro vizinho —
/// filtro ao lado alcançável. OK entra em edição (teclado,
/// cursor nas setas laterais); voltar/Esc fecha a edição e
/// volta pra navegação no mesmo campo, sem sair da tela.
/// Fora da TV é o TextField normal.
class TvTextField extends StatefulWidget {
  const TvTextField({
    super.key,
    this.controller,
    this.decoration,
    this.onChanged,
    this.onSubmitted,
    this.keyboardType,
    this.autofocus = false,
    this.focusNode,
    this.textInputAction,
    this.contextMenuBuilder,
    this.enableInteractiveSelection = true,
    this.inputFormatters,
    this.maxLength,
    this.obscureText = false,
    this.maxLines = 1,
    this.minLines,
    this.textAlign = TextAlign.start,
    this.style,
    this.readOnly = false,
  });
  final TextEditingController? controller;
  final InputDecoration? decoration;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputType? keyboardType;
  final bool autofocus;
  final FocusNode? focusNode;
  final TextInputAction? textInputAction;
  final EditableTextContextMenuBuilder? contextMenuBuilder;
  final bool enableInteractiveSelection;
  final List<TextInputFormatter>? inputFormatters;
  final int? maxLength;
  final bool obscureText;
  final int? maxLines;
  final int? minLines;
  final TextAlign textAlign;
  final TextStyle? style;
  final bool readOnly;
  @override
  State<TvTextField> createState() => _TvTextFieldState();
}

class _TvTextFieldState extends State<TvTextField> {
  bool _editing = false;
  // Dois nós na TV: navegação pousa no campo sem editar e o
  // EditableText fica fora do foco (ExcludeFocus), senão ele
  // consome as setas movendo o cursor e o D-pad nunca atravessa
  // pro vizinho (filtro ao lado). OK troca pro nó de edição;
  // voltar devolve o foco ao nó de navegação, sem sair da tela.
  // O focusNode externo, quando existe, é o de navegação na TV
  // (pedir foco nele pousa no campo) e o do campo fora dela.
  final FocusNode _editNode = FocusNode();
  final FocusNode _ownNavNode = FocusNode();
  FocusNode get _navNode => widget.focusNode ?? _ownNavNode;

  @override
  void dispose() {
    _editNode.dispose();
    _ownNavNode.dispose();
    super.dispose();
  }

  void _enterEditing() {
    setState(() => _editing = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _editNode.requestFocus();
    });
  }

  void _exitEditing({TraversalDirection? move}) {
    setState(() => _editing = false);
    SystemChannels.textInput.invokeMethod('TextInput.hide');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (move == null) {
        _navNode.requestFocus();
      } else {
        _navNode.focusInDirection(move);
      }
    });
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (appSettings.effectiveLayout != LayoutMode.tv) {
      return KeyEventResult.ignored;
    }
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final ok =
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.gameButtonA;
    if (!_editing) {
      if (ok) {
        _enterEditing();
        return KeyEventResult.handled;
      }
      final dir = switch (key) {
        LogicalKeyboardKey.arrowLeft => TraversalDirection.left,
        LogicalKeyboardKey.arrowRight => TraversalDirection.right,
        LogicalKeyboardKey.arrowUp => TraversalDirection.up,
        LogicalKeyboardKey.arrowDown => TraversalDirection.down,
        _ => null,
      };
      if (dir != null) {
        _navNode.focusInDirection(dir);
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.escape || key == LogicalKeyboardKey.goBack) {
      _exitEditing();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _exitEditing(move: TraversalDirection.up);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      _exitEditing(move: TraversalDirection.down);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final tv = appSettings.effectiveLayout == LayoutMode.tv;
    final field = TextField(
      controller: widget.controller,
      decoration: widget.decoration,
      onChanged: widget.onChanged,
      onSubmitted: (v) {
        if (tv && _editing) _exitEditing();
        widget.onSubmitted?.call(v);
      },
      keyboardType: widget.keyboardType,
      autofocus: widget.autofocus && !tv,
      focusNode: tv ? _editNode : _navNode,
      textInputAction: widget.textInputAction,
      contextMenuBuilder: widget.contextMenuBuilder,
      enableInteractiveSelection: widget.enableInteractiveSelection,
      inputFormatters: widget.inputFormatters,
      maxLength: widget.maxLength,
      obscureText: widget.obscureText,
      maxLines: widget.maxLines,
      minLines: widget.minLines,
      textAlign: widget.textAlign,
      style: widget.style ?? const TextStyle(fontSize: 14),
      readOnly: widget.readOnly || (tv && !_editing),
      showCursor: !tv || _editing,
      onTap: tv && !_editing ? _enterEditing : null,
    );
    if (!tv) return field;
    return PopScope(
      // Voltar com teclado aberto fecha só o teclado e
      // devolve o foco ao campo — nunca fecha a tela/diálogo
      // (criação de perfil na TV, Leandro 21/12/2026).
      canPop: !_editing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _editing) _exitEditing();
      },
      child: Focus(
        focusNode: _navNode,
        autofocus: widget.autofocus,
        onKeyEvent: _onKey,
        // Sem texto de dica: focar mostra o anel e OK edita,
        // como em qualquer controle (Leandro, 21/12/2026).
        child: TvFocusFrame(
          exactRadius: appSettings.geometry.radii.field,
          child: ExcludeFocus(excluding: !_editing, child: field),
        ),
      ),
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    shellTabNotifier.addListener(_onTabRequest);
    // Trocar coluna <-> cabeçalho (ou layout) aplica na hora:
    // sem escutar, o Shell só reconstruía quando o tema mudava
    // junto, e a troca parecia exigir sair e voltar do modo.
    appSettings.addListener(_onSettings);
    // Verificador automático: no máximo 1x a cada 12h, silêncio
    // em falha, aviso dispensável por versão. Nunca bloqueia.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!await UpdateAutoCheck.due()) return;
      await UpdateAutoCheck.markChecked();
      final result = await checkForUpdate(
        includeUnstable: appSettings.receiveUnstableUpdates,
      );
      final update = result.update;
      if (!mounted || update == null) return;
      pendingUpdateNotifier.value = update;
      if (await UpdateAutoCheck.wasDismissed(update.version.label)) {
        return;
      }
      if (!mounted) return;
      await showUpdatePopup(context, update);
    });
    if (shouldOpenProfilesOnStartup(
      setting: profilesOnStartupNotifier.value,
      needsFirstProfile: firstRunProfiles,
      profileCount: profileStore.profiles.length,
    )) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          Navigator.of(context).push(
            fadeSlideRoute(builder: (_) => const ProfilesPage(initial: true)),
          );
        }
      });
    }
  }

  @override
  void dispose() {
    shellTabNotifier.removeListener(_onTabRequest);
    appSettings.removeListener(_onSettings);
    super.dispose();
  }

  void _onSettings() {
    if (mounted) setState(() {});
  }

  void _onTabRequest() {
    if (mounted) setState(() => _index = shellTabNotifier.value);
  }

  void _select(int i) {
    // Re-clicar no destino atual volta ao início/recarrega a
    // seção (Leandro, 20/12/2026) em vez de botão de
    // atualizar solto no topo. Configurações volta pra raiz
    // (ou foca salvar/cancelar se houver pendência).
    if (i == _index) {
      if (i == 0) homeRefreshTick.value++;
      if (i == 3) calendarRefreshTick.value++;
      shellRetapTick.value = (i, shellRetapTick.value.$2 + 1);
    }
    shellTabNotifier.value = i;
    setState(() => _index = i);
  }

  bool _bottomBackStage = false;

  bool get _navHasFocus =>
      shellProfileFocusNode.hasFocus ||
      shellNavFocusNodes.any((n) => n.hasFocus) ||
      _bottomBackStage;

  void _focusNav(int i) {
    final node = shellNavFocusNodes[i.clamp(0, shellNavFocusNodes.length - 1)];
    if (node.context != null) {
      node.requestFocus();
    } else {
      // Barra inferior (celular) não usa esses nós: solta o
      // foco do conteúdo e marca o estágio navegação, senão
      // todo voltar desfocava de novo sem subir pra Home.
      _bottomBackStage = true;
      FocusManager.instance.primaryFocus?.unfocus();
    }
  }

  /// Voltar sobe a hierarquia canto por canto até a Home
  /// (Leandro, 20/12/2026): nível interno da aba primeiro,
  /// depois foco na navegação, depois aba Início focada na
  /// navegação; só então, na Home já focada na navegação,
  /// fecha o app (se a configuração permitir). Nunca fecha
  /// de surpresa com o foco preso no conteúdo — era o bug
  /// da TV: voltar na tela inicial fechava direto.
  void _handleShellBack(int effective) {
    if (shellBackJustHandled) return;
    for (final handler in shellInnerBackHandlers) {
      if (handler()) return;
    }
    if (!_navHasFocus) {
      _focusNav(effective);
      return;
    }
    if (effective != 0) {
      _bottomBackStage = false;
      _select(0);
      WidgetsBinding.instance.addPostFrameCallback((_) => _focusNav(0));
      return;
    }
    if (appSettings.closeOnBackAtHome) {
      SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Chave por perfil: trocar de perfil recria as páginas
    // (dados/filtros do anterior não vazam pro novo); trocar
    // de aba mantém tudo. Canais são globais, sem chave.
    final profileKey = profileStore.activeId;
    final pages = [
      HomePage(key: ValueKey('home-$profileKey')),
      DiscoverPage(key: ValueKey('discover-$profileKey'), embedded: true),
      LibraryPage(key: ValueKey('library-$profileKey')),
      CalendarPage(key: ValueKey('calendar-$profileKey'), embedded: true),
      ChannelsPage(
        store: channelStore,
        settings: appSettings,
        openChannel: (context, channel) =>
            openChannelPlayer(context, channel, store: channelStore),
        retapTick: shellRetapTick,
      ),
      SettingsPage(key: ValueKey('settings-$profileKey')),
    ];
    final wide = switch (appSettings.effectiveLayout) {
      LayoutMode.pc || LayoutMode.tv => true,
      LayoutMode.phone => false,
      LayoutMode.auto => MediaQuery.sizeOf(context).width >= 720,
    };
    // IndexedStack SEM chave pelo índice: com
    // ValueKey(_index) cada troca de aba destruía e recriava
    // TODAS as páginas — Descobrir/Início/Lista recarregavam
    // com spinner e delay de segundos. Sem a chave, cada aba
    // mantém estado/rolagem/dados e a troca é instantânea;
    // atualização vai em segundo plano (listeners de aba).
    // Aba escondida fora do foco e da semântica: sem isso o
    // Tab/setas do controle passeavam pelos controles das
    // abas invisíveis (IndexedStack mantém todas vivas).
    // Abas visíveis por perfil: Configurações (5) sempre aparece;
    // aba escondida some da navegação e, se era a atual, cai pra
    // primeira visível sem perder o estado das páginas.
    final visible = [
      for (final t in appSettings.visibleTabsOrdered) t.shellIndex,
    ];
    final navIndices = [...visible, 5];
    final effective = (_index == 5 || visible.contains(_index))
        ? _index
        : visible.first;
    final body = IndexedStack(
      index: effective,
      children: [
        for (var i = 0; i < pages.length; i++)
          ExcludeFocus(
            excluding: i != effective,
            child: ExcludeSemantics(excluding: i != effective, child: pages[i]),
          ),
      ],
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleShellBack(effective);
      },
      child: Builder(
        builder: (context) {
          if (!wide) {
            return Scaffold(
              body: SafeArea(child: body),
              bottomNavigationBar: NavigationBar(
                // Só ícones: com 5 destinos o texto comprimia e
                // desalinhava no estreito (print do Leandro).
                labelBehavior: NavigationDestinationLabelBehavior.alwaysHide,
                height: 64,
                selectedIndex: navIndices.indexOf(effective),
                onDestinationSelected: (pos) => _select(navIndices[pos]),
                destinations: [
                  for (final i in navIndices)
                    NavigationDestination(
                      icon: Icon(shellDestinations[i].$1),
                      selectedIcon: Icon(shellDestinations[i].$2),
                      label: shellDestinations[i].$3,
                    ),
                ],
              ),
            );
          }
          // Layout largo (PC e TV): coluna à esquerda ou cabeçalho
          // horizontal no topo, escolha em Aparência (Leandro adorou
          // o cabeçalho da TV e pediu no PC também, 17/12/2026).
          if (appSettings.navPlacement == NavPlacement.top) {
            return Scaffold(
              body: Column(
                children: [
                  TvTopNavBar(
                    selectedIndex: effective,
                    onSelect: _select,
                    onProfile: () => _openProfiles(context),
                    focusNodes: shellNavFocusNodes,
                    visibleIndices: visible,
                  ),
                  const Divider(height: 1),
                  Expanded(child: body),
                ],
              ),
            );
          }
          return Scaffold(
            body: Row(
              children: [
                _sideNav(context, visible, effective),
                const VerticalDivider(width: 1),
                Expanded(child: body),
              ],
            ),
          );
        },
      ),
    );
  }

  void _openProfiles(BuildContext context) =>
      Navigator.of(context)
          .push(fadeSlideRoute(builder: (_) => const ProfilesPage()));

  /// Coluna estreita à esquerda, só ícones; Configurações
  /// separada no fundo (colada nos atalhos ela se confundia).
  Widget _sideNav(BuildContext context, List<int> visible, int effective) {
    return SizedBox(
      width: 64,
      child: Column(
        children: [
          const SizedBox(height: 16),
          Image.asset('assets/logo-mark.png', width: 36),
          const SizedBox(height: 12),
          ListenableBuilder(
            listenable: profileStore,
            builder: (context, _) => _SideNavButton(
              focusNode: shellProfileFocusNode,
              tooltip: 'Perfil: ${profileStore.active.name}',
              selected: false,
              onTap: () => _openProfiles(context),
              child: Text(
                profileStore.active.emoji,
                style: const TextStyle(fontSize: 22),
              ),
            ),
          ),
          const SizedBox(height: 12),
          for (final i in visible)
            _SideNavButton(
              focusNode: shellNavFocusNodes[i],
              tooltip: shellDestinations[i].$3,
              selected: effective == i,
              onTap: () => _select(i),
              child: Icon(
                effective == i
                    ? shellDestinations[i].$2
                    : shellDestinations[i].$1,
              ),
            ),
          const Spacer(),
          _SideNavButton(
            focusNode: shellNavFocusNodes.last,
            tooltip: shellDestinations.last.$3,
            selected: effective == shellDestinations.length - 1,
            onTap: () => _select(shellDestinations.length - 1),
            child: Icon(
              effective == shellDestinations.length - 1
                  ? shellDestinations.last.$2
                  : shellDestinations.last.$1,
            ),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}

/// Botão da coluna lateral: mesmo destaque de foco do
/// banner/cabeçalho (borda forte + fundo), nunca ícone
/// invisível pro controle da TV (Leandro, 20/12/2026).
class _SideNavButton extends StatefulWidget {
  const _SideNavButton({
    required this.focusNode,
    required this.tooltip,
    required this.selected,
    required this.onTap,
    required this.child,
  });
  final FocusNode focusNode;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  @override
  State<_SideNavButton> createState() => _SideNavButtonState();
}

class _SideNavButtonState extends State<_SideNavButton> {
  bool _focused = false;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: widget.tooltip,
      child: Semantics(
        button: true,
        selected: widget.selected,
        label: widget.tooltip,
        child: Material(
          type: MaterialType.transparency,
          borderRadius: BorderRadius.circular(appSettings.geoRadius(24)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            focusNode: widget.focusNode,
            borderRadius: BorderRadius.circular(appSettings.geoRadius(24)),
            hoverColor: scheme.primary.withValues(alpha: 0.12),
            focusColor: Colors.transparent,
            onFocusChange: (f) => setState(() => _focused = f),
            onTap: widget.onTap,
            child: AnimatedContainer(
              duration: appSettings.isTvLayout
                  ? Duration.zero
                  : const Duration(milliseconds: 150),
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: _focused
                    ? scheme.primary.withValues(alpha: 0.34)
                    : widget.selected
                    ? scheme.primary.withValues(alpha: 0.16)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(appSettings.geoRadius(24)),
              ),
              child: IconTheme(
                data: IconThemeData(
                  color: widget.selected
                      ? scheme.primary
                      : scheme.onSurfaceVariant,
                ),
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Cabeçalho horizontal no topo (PC e TV): perfil à esquerda, destinos
/// no meio com ícone + nome, Configurações no canto direito.
/// Janela larga mas apertada (< 980) esconde os nomes pra não
/// comprimir — ícone e tooltip continuam. Reusado no Shell e
/// na página do título, onde o cabeçalho não some (Leandro,
/// 16/12/2026).
class TvTopNavBar extends StatelessWidget {
  const TvTopNavBar({
    super.key,
    required this.selectedIndex,
    required this.onSelect,
    required this.onProfile,
    this.focusNodes,
    this.visibleIndices,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onProfile;

  /// Nós de foco por destino; nulo = foco comum da árvore
  /// (cabeçalho repetido no Detalhe não divide nó com o Shell).
  final List<FocusNode>? focusNodes;

  /// Abas visíveis do perfil (índices 0–4); null = todas.
  final List<int>? visibleIndices;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    // Rótulos em todos só com folga; em 1280 (TV 720p/escala
    // maior) só o destino selecionado e o perfil têm nome —
    // senão a barra estoura (overflow de 226px no teste).
    final showLabels = width >= 1500;
    final showSelectedLabel = width >= 980;
    final last = shellDestinations.length - 1;
    return SizedBox(
      height: 64,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: width >= 1200 ? 24 : (width < 640 ? 8 : 16),
        ),
        child: Row(
          children: [
            // Estreito: logo sai pra caber perfil + destinos.
            if (width >= 640) ...[
              Image.asset('assets/logo-mark.png', width: 34),
              const SizedBox(width: 8),
            ],
            ListenableBuilder(
              listenable: profileStore,
              builder: (context, _) => _HeaderNavButton(
                focusNode: focusNodes == null ? null : shellProfileFocusNode,
                tooltip: 'Perfil: ${profileStore.active.name}',
                label: showSelectedLabel ? profileStore.active.name : null,
                leading: Text(
                  profileStore.active.emoji,
                  style: const TextStyle(fontSize: 20),
                ),
                selected: false,
                onTap: onProfile,
              ),
            ),
            const Spacer(),
            for (final (pos, i)
                in (visibleIndices ?? [for (var j = 0; j < last; j++) j])
                    .indexed) ...[
              if (pos > 0) const SizedBox(width: 6),
              _HeaderNavButton(
                focusNode: focusNodes?[i],
                tooltip: shellDestinations[i].$3,
                label: showLabels || (showSelectedLabel && selectedIndex == i)
                    ? shellDestinations[i].$3
                    : null,
                leading: Icon(
                  selectedIndex == i
                      ? shellDestinations[i].$2
                      : shellDestinations[i].$1,
                  size: 22,
                ),
                selected: selectedIndex == i,
                onTap: () => onSelect(i),
              ),
            ],
            const Spacer(),
            _HeaderNavButton(
              focusNode: focusNodes?.last,
              tooltip: shellDestinations[last].$3,
              label: showLabels || (showSelectedLabel && selectedIndex == last)
                  ? shellDestinations[last].$3
                  : null,
              leading: Icon(
                selectedIndex == last
                    ? shellDestinations[last].$2
                    : shellDestinations[last].$1,
                size: 22,
              ),
              selected: selectedIndex == last,
              onTap: () => onSelect(last),
            ),
          ],
        ),
      ),
    );
  }
}

/// Botão do cabeçalho: pílula com ícone + nome, selecionado na
/// cor de destaque e borda bem visível no foco (controle da TV).
class _HeaderNavButton extends StatefulWidget {
  const _HeaderNavButton({
    this.focusNode,
    required this.tooltip,
    required this.label,
    required this.leading,
    required this.selected,
    required this.onTap,
  });
  final FocusNode? focusNode;
  final String tooltip;
  final String? label;
  final Widget leading;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_HeaderNavButton> createState() => _HeaderNavButtonState();
}

class _HeaderNavButtonState extends State<_HeaderNavButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = widget.selected ? scheme.primary : scheme.onSurfaceVariant;
    return Tooltip(
      message: widget.tooltip,
      child: Semantics(
        button: true,
        selected: widget.selected,
        label: widget.tooltip,
        child: Material(
          type: MaterialType.transparency,
          borderRadius: BorderRadius.circular(appSettings.geoRadius(24)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            focusNode: widget.focusNode,
            borderRadius: BorderRadius.circular(appSettings.geoRadius(24)),
            hoverColor: scheme.primary.withValues(alpha: 0.10),
            focusColor: Colors.transparent,
            onFocusChange: (f) => setState(() => _focused = f),
            onTap: widget.onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              // Ícone sem nome: círculo perfeito 48×48 (antes
              // 44×48 virava oval esticado na TV, Leandro 21/12).
              // Com nome continua pílula de 48 de altura.
              width: widget.label == null ? 48 : null,
              height: 48,
              alignment: Alignment.center,
              padding: EdgeInsets.symmetric(
                horizontal: widget.label == null ? 0 : 16,
              ),
              decoration: BoxDecoration(
                color: _focused
                    ? scheme.primary.withValues(alpha: 0.34)
                    : widget.selected
                    ? scheme.primary.withValues(alpha: 0.16)
                    : Colors.transparent,
                shape: widget.label == null
                    ? BoxShape.circle
                    : BoxShape.rectangle,
                borderRadius: widget.label == null
                    ? null
                    : BorderRadius.circular(appSettings.geoRadius(24)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconTheme(
                    data: IconThemeData(color: fg),
                    child: widget.leading,
                  ),
                  if (widget.label != null) ...[
                    const SizedBox(width: 8),
                    // Flexible: na animação de largura da pílula
                    // (nome entra/sai ao trocar de aba) o texto
                    // encolhe em vez de estourar a Row.
                    Flexible(
                      child: Text(
                        widget.label!,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: widget.selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: fg,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class NoClientBanner extends StatelessWidget {
  const NoClientBanner({super.key});
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: simklAuth,
      builder: (context, _) {
        if (simklAuth.isLoggedIn) return const SizedBox.shrink();
        return Card(
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: ListTile(
            leading: const Icon(Icons.key_outlined, color: Colors.amber),
            title: const Text('Entre com sua conta do Simkl'),
            subtitle: const Text(
              'No Simkl atual, buscar e descobrir exigem login. '
              'Enquanto isso, mostramos dados de exemplo.',
            ),
            trailing: FilledButton(
              onPressed: simklAuth.busy ? null : () => loginSimkl(context),
              child: Text(simklAuth.busy ? 'Abrindo…' : 'Entrar'),
            ),
          ),
        );
      },
    );
  }
}

/// Convite de login: catálogo padrão é anônimo; só o pessoal
/// (histórico/favoritos) e busca/descobrir pedem conta no Simkl.
class LoginInvite extends StatelessWidget {
  const LoginInvite({super.key, required this.text});
  final String text;
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: simklAuth,
      builder: (context, _) {
        if (simklAuth.isLoggedIn) return const SizedBox.shrink();
        return Card(
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  text,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface
                        .withValues(alpha: 0.7),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: simklAuth.busy ? null : () => loginSimkl(context),
                  icon: const Icon(Icons.key_outlined, size: 18),
                  label: Text(simklAuth.busy ? 'Abrindo…' : 'Entrar no Simkl'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

Future<void> loginSimkl(BuildContext context) async {
  try {
    if (appSettings.effectiveLayout == LayoutMode.tv) {
      await loginSimklQr(context);
    } else {
      await simklAuth.login(defaultClientId);
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Login no Simkl feito!')));
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }
}

/// Login na TV por QR: celular escaneia, aprova no Simkl,
/// a TV conclui pelo polling do device flow. Código manual
/// embaixo do QR pra quem não usar a câmera.
Future<void> loginSimklQrOrBrowser(BuildContext context) async {
  if (appSettings.effectiveLayout == LayoutMode.tv) {
    await loginSimklQr(context);
  } else {
    await simklAuth.login(defaultClientId);
  }
}

Future<void> loginSimklQr(BuildContext context) async {
  final device = await simklAuth.startDeviceLogin(defaultClientId);
  if (!context.mounted) return;
  var cancelled = false;
  final polling = simklAuth.pollDeviceLogin(
    defaultClientId,
    device,
    cancelled: () => cancelled,
  );
  // Fecha o diálogo quando o polling resolve (sucesso/erro).
  unawaited(
    polling.then<void>(
      (_) {
        if (context.mounted) Navigator.of(context).pop();
      },
      onError: (_) {
        if (context.mounted) Navigator.of(context).pop();
      },
    ),
  );
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => AlertDialog(
      title: const Text('Entrar no Simkl pelo celular'),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            QrTextView(text: device.verificationUriComplete, size: 240),
            const SizedBox(height: 12),
            Text(
              'Aponte a câmera do celular ou abra '
              '${device.verificationUri} e digite:',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              device.userCode,
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 12),
            const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 8),
                Text('Esperando aprovação…'),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          autofocus: true,
          onPressed: () {
            cancelled = true;
            Navigator.of(context).pop();
          },
          child: const Text('Cancelar'),
        ),
      ],
    ),
  );
  await polling;
}

/// Menu de opções geral da mídia (Leandro, 17/12/2026):
/// segurar, botão de opções do controle ou botão direito do
/// mouse — em qualquer card, como já era nos episódios.
/// Assistir/detalhes, mudar status e remover, sem caçar o
/// Detalhe pra cada açãozinha.
Future<void> showMediaOptionsMenu(
  BuildContext context,
  MediaItem item, {
  Offset? anchorPoint,
  Rect? anchor,
}) async {
  String? current;
  if (item.simklId != null && !item.isLive) {
    try {
      current = (await api.watchState(item)).list;
    } catch (_) {}
  }
  if (!context.mounted) return;
  const options = [
    ('plantowatch', 'Quero assistir', Icons.bookmark_border),
    ('watching', 'Assistindo', Icons.play_circle_outline),
    ('completed', 'Assistido', Icons.check_circle_outline),
    ('hold', 'Em pausa', Icons.pause_circle_outline),
    ('dropped', 'Abandonado', Icons.cancel_outlined),
  ];
  // Menu flutuante ancorado onde clicou/tocou/focou (fora
  // bottom sheet, Leandro 18/12/2026).
  final choice = await showAnchoredOptions<String>(
    context,
    anchor: anchor,
    anchorPoint: anchorPoint,
    options: [
      AnchoredOption(
        value: 'open',
        label: item.isLive ? 'Assistir agora' : 'Abrir e assistir',
        icon: Icons.play_arrow,
      ),
      if (!item.isLive) ...[
        for (final (value, label, icon) in options)
          AnchoredOption(
            value: 'status:$value',
            label: current == value ? '$label ✓' : label,
            icon: icon,
          ),
        if (current != null)
          const AnchoredOption(
            value: 'remove',
            label: 'Remover da minha lista',
            icon: Icons.delete_outline,
          ),
      ],
    ],
  );
  if (!context.mounted || choice == null) return;
  void snack(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  try {
    if (choice == 'open') {
      if (item.isLive && item.simklId == null && item.sourceId != null) {
        await openLiveExtensionItem(context, item);
      } else {
        await Navigator.of(context)
            .push(fadeSlideRoute(builder: (_) => DetailPage(item: item)));
      }
    } else if (choice == 'remove') {
      await api.removeFromLibrary(item);
      snack('Removido da sua lista.');
    } else if (choice.startsWith('status:')) {
      final status = choice.substring(7);
      if (item.endpointType == 'movies' && status == 'completed') {
        await api.setMovieWatched(item, true);
      } else {
        await api.setListStatus(item, status);
      }
      snack('Marcado como ${options.firstWhere((o) => o.$1 == status).$2}.');
    }
  } catch (e) {
    snack(e.toString());
  }
}

/// Tecla de opções do controle/teclado (menu contextual).
bool isOptionsKey(LogicalKeyboardKey key) =>
    key == LogicalKeyboardKey.contextMenu ||
    key == LogicalKeyboardKey.gameButtonStart;

/// Barrinha de progresso do episódio/card (Leandro,
/// 17/12/2026): fração assistida na base interna do card;
/// 100% = risquinho verde completo, parcial = cor de destaque
/// sobre trilho escuro. Sem fração, não aparece.
class EpisodeProgressBar extends StatelessWidget {
  const EpisodeProgressBar({super.key, required this.fraction});
  final double fraction;

  @override
  Widget build(BuildContext context) {
    final f = fraction.clamp(0.0, 1.0);
    if (f <= 0) return const SizedBox.shrink();
    final complete = f >= 0.999;
    return Semantics(
      label: complete
          ? 'Assistido por completo'
          : 'Assistido ${(f * 100).round()}%',
      child: SizedBox(
        height: 4,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Colors.black54),
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: f,
              child: ColoredBox(
                color: complete
                    ? Colors.green
                    : Theme.of(context).colorScheme.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Selo de fontes na capa (Leandro, 19/12/2026): pílula com
/// até 3 círculos sobrepostos tipo cartas na mão; o da frente
/// (esquerda, por cima) é quem fornece o metadado exibido.
/// Selo de lançamento/episódio novo (Leandro, 19/12/2026):
/// só pra título salvo na biblioteca cuja estreia/episódio
/// saiu nos últimos 30 dias — salvou antes de sair, acabou
/// de lançar. Sem data exata conhecida, nenhum selo inventado.
String? releaseBadgeLabel(
  MediaItem item, {
  required bool inLibrary,
  DateTime? now,
}) {
  if (!inLibrary || item.isLive) return null;
  final today = now ?? DateTime.now();
  bool recent(DateTime? d) =>
      d != null &&
      !d.isAfter(today.add(const Duration(days: 1))) &&
      today.difference(d).inDays <= 30;
  if (item.endpointType == 'movies') {
    return recent(item.released) ? 'Lançamento' : null;
  }
  if (recent(item.lastAired) || recent(item.airDate)) {
    // Estreia da série inteira também é lançamento, não
    // episódio novo solto.
    if (recent(item.firstAired) &&
        (item.lastAired == null ||
            item.firstAired!.difference(item.lastAired!).inDays.abs() <= 1)) {
      return 'Lançamento';
    }
    return 'Episódio novo';
  }
  return recent(item.firstAired) ? 'Lançamento' : null;
}

class SourcePill extends StatelessWidget {
  const SourcePill({super.key, required this.item, this.compact = false});
  final MediaItem item;

  /// Card compacto: selo menor pra não pesar na capa nem
  /// brigar com o título dentro dela (21/12/2026).
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final sources = item.effectiveSources;
    if (sources.isEmpty) return const SizedBox.shrink();
    Widget circle(String source) {
      final (bg, label) = switch (source) {
        'simkl' => (const Color(0xFF1DB954), 'S'),
        'tmdb' => (const Color(0xFF01B4E4), 'T'),
        'anilist' => (const Color(0xFF02A9FF), 'A'),
        _ => (const Color(0xFF7C4DFF), 'E'),
      };
      final d = compact ? 18.0 : 22.0;
      return Container(
        width: d,
        height: d,
        decoration: BoxDecoration(
          color: bg,
          shape: BoxShape.circle,
          // Borda suave + sombra leve: borda preta dura em
          // selo pequeno serrilhava na capa (21/12/2026).
          border: Border.all(color: Colors.black26, width: 1),
          boxShadow: const [
            BoxShadow(
              color: Colors.black26,
              blurRadius: 3,
              offset: Offset(0, 1),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: source == 'extension' && item.extensionIconUrl != null
            ? ClipOval(
                clipBehavior: Clip.antiAlias,
                child: Image.network(
                  item.extensionIconUrl!,
                  width: compact ? 16 : 20,
                  height: compact ? 16 : 20,
                  fit: BoxFit.cover,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (_, _, _) => Text(
                    label,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: compact ? 9 : 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              )
            : Text(
                label,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: compact ? 9 : 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
      );
    }

    return Semantics(
      label:
          'Fontes: ${sources.map((e) => e == 'extension' ? 'extensão' : e.toUpperCase()).join(', ')}',
      child: SizedBox(
        key: const ValueKey('poster-source-pill'),
        width:
            (compact ? 18 : 22) +
            (sources.length - 1) * (compact ? 11.0 : 14.0),
        height: compact ? 18 : 22,
        child: Stack(
          children: [
            // Trás pra frente: o primeiro da lista fica por cima.
            for (var i = sources.length - 1; i >= 0; i--)
              Positioned(
                left: i * (compact ? 11.0 : 14.0),
                child: circle(sources[i]),
              ),
          ],
        ),
      ),
    );
  }
}

/// InkWell com o destaque de foco padrão do app:
/// sobreposição clareada do tamanho/formato exato do botão,
/// sem anel (Leandro, 21/12/2026). Categoria, capa, título
/// de fileira e navegação usam o mesmo — foco nunca
/// invisível no controle e o texto segue legível.
class FocusBorderInkWell extends StatefulWidget {
  const FocusBorderInkWell({
    super.key,
    required this.child,
    required this.onTap,
    this.onLongPress,
    this.onSecondaryTapDown,
    this.focusNode,
    this.radius = 10,
    this.padding = EdgeInsets.zero,
    this.autofocus = false,
  });
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final GestureTapDownCallback? onSecondaryTapDown;
  final FocusNode? focusNode;
  final double radius;
  final EdgeInsets padding;
  final bool autofocus;
  @override
  State<FocusBorderInkWell> createState() => _FocusBorderInkWellState();
}

class _FocusBorderInkWellState extends State<FocusBorderInkWell> {
  bool _focused = false;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(appSettings.geoRadius(widget.radius));
    return Material(
      type: MaterialType.transparency,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        borderRadius: radius,
        hoverColor: scheme.primary.withValues(alpha: 0.12),
        focusColor: Colors.transparent,
        onFocusChange: (f) => setState(() => _focused = f),
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        onSecondaryTapDown: widget.onSecondaryTapDown,
        child: AnimatedContainer(
          duration: appSettings.isTvLayout
              ? Duration.zero
              : const Duration(milliseconds: 150),
          padding: widget.padding,
          decoration: BoxDecoration(
            borderRadius: radius,
            color: _focused && appSettings.isTvLayout
                ? scheme.primary.withValues(alpha: 0.34)
                : Colors.transparent,
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Moldura de foco padrão (método do banner) pra controles que
/// o tema não alcança: pastas das Configurações, temas,
/// geometria e navegação — foco nunca invisível na TV.
/// O anel é SÓ do controle/TV: no celular (toque) e no PC ele
/// não acende — card se separa pelo preenchimento leve, não
/// por borda lilás em tudo (Leandro, 21/12/2026).
class TvFocusFrame extends StatefulWidget {
  const TvFocusFrame({
    super.key,
    required this.child,
    this.radius = 12,
    this.exactRadius,
  });
  final Widget child;

  /// Raio-base, escalado pela geometria.
  final double radius;

  /// Raio já final (tema: chip/campo/botão): não escala de
  /// novo — escalar raio do tema cortava a borda do controle.
  final double? exactRadius;
  @override
  State<TvFocusFrame> createState() => _TvFocusFrameState();
}

class _TvFocusFrameState extends State<TvFocusFrame> {
  bool _focused = false;
  // Ancestrais do mais perto pro mais longe (só os primeiros
  // contam no acendimento, ver _syncAll).
  List<Element> _ancestors = const [];

  // Coordenador único: antes CADA moldura escutava o
  // FocusManager e varria a árvore a cada tecla — com centenas
  // de chips/cards isso enrijecia a navegação na TCL fraca
  // (Leandro, 21/12/2026). Agora um listener só calcula a
  // cadeia de ancestrais do foco uma vez e só acende/apaga
  // quem mudou; o resto é consulta em conjunto.
  static final Set<_TvFocusFrameState> _frames = {};
  static FocusManager? _listeningTo;

  static void _syncAll() {
    final primary = FocusManager.instance.primaryFocus?.context;
    final chain = <Element>{};
    if (primary != null) {
      chain.add(primary as Element);
      primary.visitAncestorElements((e) {
        chain.add(e);
        return true;
      });
    }
    for (final f in _frames) {
      if (!f.mounted) continue;
      // Acende se o foco é ela/descendente dela (ela está na
      // cadeia do foco) ou ancestral COLADO nela (nó de
      // navegação do TvTextField: Focus pai da moldura, só
      // com Semantics/escopo de foco no meio). Ancestral
      // longe (coluna, lista, escopo da tela) não conta: era
      // isso que acendia vários cards ao mesmo tempo.
      var ancestorLit = false;
      if (primary != null) {
        for (final a in f._ancestors) {
          if (identical(a, primary)) {
            ancestorLit = true;
            break;
          }
          final w = a.widget;
          if (w is! Semantics &&
              !w.runtimeType.toString().contains('FocusInheritedScope')) {
            break;
          }
        }
      }
      final related =
          primary != null &&
          (chain.contains(f.context as Element) || ancestorLit);
      if (related != f._focused) {
        f._focused = related;
        f.setState(() {});
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _frames.add(this);
    if (_listeningTo != FocusManager.instance) {
      _listeningTo = FocusManager.instance;
      _listeningTo!.addListener(_syncAll);
    }
  }

  @override
  void dispose() {
    _frames.remove(this);
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final chain = <Element>[];
    context.visitAncestorElements((e) {
      chain.add(e);
      return true;
    });
    _ancestors = chain;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Anel só no layout TV (controle). Celular/PC: moldura
    // invisível, sem borda lilás geral.
    final lit = _focused && appSettings.isTvLayout;
    final radius = widget.exactRadius ?? appSettings.geoRadius(widget.radius);
    return AnimatedContainer(
      // Na TV sem animação: foco responde na hora e não gasta
      // quadros repintando na TCL de 1 GB.
      duration: appSettings.isTvLayout
          ? Duration.zero
          : const Duration(milliseconds: 120),
      decoration: const BoxDecoration(),
      // Sobreposição clareada pintada por cima, exatamente no
      // retângulo/raio do filho (sem anel): alfa moderado pra
      // texto/ícone seguir legível. SEM ClipRRect: recortar o
      // filho no raio da moldura cortava a borda de qualquer
      // controle cujo raio diferisse dela (chip pílula em
      // moldura 20, círculo em moldura suave).
      child: CustomPaint(
        foregroundPainter: lit
            ? TvFocusOverlayPainter(color: scheme.primary, radius: radius)
            : null,
        // Material próprio: ListTile/InkWell dentro da
        // moldura pintam fundo/ink nele, sem assert nem
        // splash escondido.
        child: Material(type: MaterialType.transparency, child: widget.child),
      ),
    );
  }
}

/// Sobreposição de foco: preenche exatamente o retângulo do
/// controle com a cor de destaque clareada (alfa 0.34), no
/// raio dele (nunca passa de metade do menor lado, então
/// chip pílula, botão e capa ganham o mesmo encaixe).
/// Substitui o anel em todo o app (Leandro, 21/12/2026):
/// de longe na TV o botão inteiro aceso se enxerga melhor
/// que um contorno, e o alfa moderado mantém o texto legível.
class TvFocusOverlayPainter extends CustomPainter {
  const TvFocusOverlayPainter({required this.color, required this.radius});
  final Color color;
  final double radius;

  /// Raio efetivo pra um tamanho: limitado ao encaixe.
  double effectiveRadius(Size size) {
    final maxR = (size.shortestSide / 2).clamp(0.0, double.infinity);
    return radius.clamp(0.0, maxR);
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset.zero & size,
        Radius.circular(effectiveRadius(size)),
      ),
      Paint()..color = color.withValues(alpha: 0.34),
    );
  }

  @override
  bool shouldRepaint(TvFocusOverlayPainter old) =>
      old.color != color || old.radius != radius;
}

/// Sobreposição global de foco da TV: clareia exatamente o
/// retângulo do foco primário pra QUALQUER controle que não
/// tem moldura própria (switch, segmented, dropdown, ícone
/// de perfil, ListTile...) — tipo de configuração sem
/// destaque era o foco invisível relatado em 21/12/2026.
/// Quem já tem TvFocusFrame/FocusBorderInkWell não ganha
/// sobreposição dupla.
class TvGlobalFocusRing extends StatefulWidget {
  const TvGlobalFocusRing({super.key, required this.child});
  final Widget child;
  @override
  State<TvGlobalFocusRing> createState() => _TvGlobalFocusRingState();
}

class _TvGlobalFocusRingState extends State<TvGlobalFocusRing> {
  Rect? _rect;
  double _radius = 20;
  bool _scheduled = false;

  /// Raio do anel conforme o controle focado: botão/chip
  /// pílula, card/ListTile raio de card, campo raio de campo,
  /// switch pílula. Raio fixo 20 descolava da borda em
  /// qualquer geometria que não fosse a padrão.
  double _radiusFor(BuildContext ctx) {
    final radii = appSettings.geometry.radii;
    var radius = radii.button;
    ctx.visitAncestorElements((e) {
      final w = e.widget;
      if (w is ListTile || w is SwitchListTile || w is CheckboxListTile) {
        radius = radii.card;
        return false;
      }
      if (w is TextField || w is TvTextField) {
        radius = radii.field;
        return false;
      }
      if (w is Switch || w is SegmentedButton) {
        radius = appSettings.geoRadius(999);
        return false;
      }
      if (w is DropdownButton || w is PopupMenuButton) {
        radius = appSettings.geoRadius(20);
        return false;
      }
      return true;
    });
    return radius;
  }

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_schedule);
    appSettings.addListener(_schedule);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_schedule);
    appSettings.removeListener(_schedule);
    super.dispose();
  }

  void _schedule() {
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (mounted) _measure();
    });
  }

  void _measure() {
    Rect? next;
    if (appSettings.isTvLayout) {
      final primary = FocusManager.instance.primaryFocus;
      final ctx = primary?.context;
      final box = ctx?.findRenderObject();
      if (ctx != null && box is RenderBox && box.hasSize) {
        var framed = false;
        ctx.visitAncestorElements((e) {
          // Uma fonte só de foco (0.1.8): quem já clareia por
          // conta própria não ganha a sobreposição global por
          // cima — era o foco duplicado (borda + clareado, ou
          // dois clareados de raios diferentes) e o Continuar
          // desalinhado no foco inicial, pois o retângulo
          // global nascia medido antes do layout assentar.
          // Botões do tema clareiam pelo overlayColor; cards,
          // episódio TV e slider têm overlay exato próprio.
          if (e.widget is TvFocusFrame ||
              e.widget is FocusBorderInkWell ||
              e.widget is ButtonStyleButton ||
              e.widget is PosterCard ||
              e.widget is _TvEpisodeFocus ||
              e.widget is TvSafeSlider ||
              e.widget is PopupMenuButton ||
              e.widget is DropdownButton) {
            framed = true;
            return false;
          }
          return true;
        });
        final size = MediaQuery.sizeOf(context);
        final rect = box.localToGlobal(Offset.zero) & box.size;
        // Escopo/raiz (quase a tela toda) não é controle.
        if (!framed &&
            rect.width < size.width * 0.92 &&
            rect.height < size.height * 0.92 &&
            rect.width > 8 &&
            rect.height > 8) {
          next = rect;
          _radius = _radiusFor(ctx);
        }
      }
    }
    if (next != _rect) setState(() => _rect = next);
  }

  @override
  Widget build(BuildContext context) {
    final rect = _rect;
    return NotificationListener<ScrollNotification>(
      onNotification: (_) {
        _schedule();
        return false;
      },
      child: Stack(
        children: [
          widget.child,
          if (rect != null && appSettings.isTvLayout)
            Positioned.fromRect(
              rect: rect,
              child: IgnorePointer(
                child: CustomPaint(
                  foregroundPainter: TvFocusOverlayPainter(
                    color: Theme.of(context).colorScheme.primary,
                    radius: _radius,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Focáveis (nó + retângulo global) de uma subárvore, pra
/// navegação linha por linha sem depender da travessia
/// geométrica padrão (que prioriza coluna e pula linha).
List<(FocusNode, Rect)> tvFocusableRects(Element root) {
  final out = <(FocusNode, Rect)>[];
  final seen = <FocusNode>{};
  void visit(Element e) {
    final w = e.widget;
    if (w is Focus && w.focusNode != null) {
      final node = w.focusNode!;
      final ctx = node.context;
      final box = ctx?.findRenderObject();
      if (node.canRequestFocus &&
          box is RenderBox &&
          box.hasSize &&
          seen.add(node)) {
        out.add((node, box.localToGlobal(Offset.zero) & box.size));
      }
    }
    e.visitChildren(visit);
  }

  root.visitChildren(visit);
  return out;
}

bool _focusTvNode(FocusNode node) {
  node.requestFocus();
  final ctx = node.context;
  if (ctx != null) {
    Scrollable.ensureVisible(ctx, alignment: 0.5, duration: Duration.zero);
  }
  return true;
}

/// Navegação por controle linha por linha (Leandro,
/// 21/12/2026): ↓ desce UMA linha (a próxima, item mais
/// perto na horizontal), ↑ sobe uma, ←/→ anda na mesma
/// linha. Sem linha vizinha, [onExitUp]/[onExitDown]
/// decidem pra onde sai (seção anterior/seguinte).
class TvRowTraversal extends StatelessWidget {
  const TvRowTraversal({
    super.key,
    required this.child,
    this.onExitUp,
    this.onExitDown,
  });
  final Widget child;
  final bool Function(double fromX)? onExitUp;
  final bool Function(double fromX)? onExitDown;

  @override
  Widget build(BuildContext context) {
    return Focus(
      canRequestFocus: false,
      onKeyEvent: (node, event) {
        if (!appSettings.isTvLayout ||
            (event is! KeyDownEvent && event is! KeyRepeatEvent)) {
          return KeyEventResult.ignored;
        }
        final key = event.logicalKey;
        if (key != LogicalKeyboardKey.arrowDown &&
            key != LogicalKeyboardKey.arrowUp &&
            key != LogicalKeyboardKey.arrowLeft &&
            key != LogicalKeyboardKey.arrowRight) {
          return KeyEventResult.ignored;
        }
        final primary = FocusManager.instance.primaryFocus;
        final root = node.context;
        if (primary == null || root == null) {
          return KeyEventResult.ignored;
        }
        final all = tvFocusableRects(root as Element);
        final current = all.where((e) => identical(e.$1, primary)).toList();
        if (current.isEmpty) return KeyEventResult.ignored;
        final cur = current.first.$2;
        bool sameRow(Rect r) => r.top < cur.bottom && r.bottom > cur.top;
        (FocusNode, Rect)? best;
        if (key == LogicalKeyboardKey.arrowLeft ||
            key == LogicalKeyboardKey.arrowRight) {
          final left = key == LogicalKeyboardKey.arrowLeft;
          for (final e in all) {
            if (identical(e.$1, primary) || !sameRow(e.$2)) continue;
            final dx = e.$2.center.dx - cur.center.dx;
            if (left ? dx >= -1 : dx <= 1) continue;
            if (best == null ||
                dx.abs() < (best.$2.center.dx - cur.center.dx).abs()) {
              best = e;
            }
          }
          if (best == null) return KeyEventResult.ignored;
          return _focusTvNode(best.$1)
              ? KeyEventResult.handled
              : KeyEventResult.ignored;
        }
        final down = key == LogicalKeyboardKey.arrowDown;
        // Linhas vizinhas agrupadas pela sobreposição vertical;
        // vale a PRIMEIRA linha na direção, nunca a coluna
        // mais alinhada de uma linha mais longe.
        final rows = <List<(FocusNode, Rect)>>[];
        final sorted =
            [
              for (final e in all)
                if (!identical(e.$1, primary) &&
                    (down
                        ? e.$2.center.dy > cur.bottom - 1
                        : e.$2.center.dy < cur.top + 1))
                  e,
            ]..sort(
              (a, b) => down
                  ? a.$2.center.dy.compareTo(b.$2.center.dy)
                  : b.$2.center.dy.compareTo(a.$2.center.dy),
            );
        for (final e in sorted) {
          final row = rows.where(
            (r) => e.$2.top < r.first.$2.bottom && e.$2.bottom > r.first.$2.top,
          );
          if (row.isEmpty) {
            rows.add([e]);
          } else {
            row.first.add(e);
          }
        }
        if (rows.isEmpty) {
          final exit = down ? onExitDown : onExitUp;
          return (exit?.call(cur.center.dx) ?? false)
              ? KeyEventResult.handled
              : KeyEventResult.ignored;
        }
        for (final e in rows.first) {
          if (best == null ||
              (e.$2.center.dx - cur.center.dx).abs() <
                  (best.$2.center.dx - cur.center.dx).abs()) {
            best = e;
          }
        }
        return _focusTvNode(best!.$1)
            ? KeyEventResult.handled
            : KeyEventResult.ignored;
      },
      child: child,
    );
  }
}

/// Slider seguro no D-pad (docs/tv-dpad-acessibilidade.md):
/// seta só navega; OK entra em edição; ←/→ ajusta; OK confirma;
/// voltar/Esc cancela e restaura. Fora da TV, slider normal.
class TvSafeSlider extends StatefulWidget {
  const TvSafeSlider({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 1,
    this.divisions,
    this.label,
  });
  final double value;
  final ValueChanged<double>? onChanged;
  final double min;
  final double max;
  final int? divisions;
  final String? label;
  @override
  State<TvSafeSlider> createState() => _TvSafeSliderState();
}

class _TvSafeSliderState extends State<TvSafeSlider> {
  bool _editing = false;
  // Rascunho local: ajustar NÃO chama onChanged a cada passo.
  // Antes, escala da interface/fonte rebuildava o app inteiro
  // e salvava a cada seta — era o travamento nas Configurações
  // na TV (Leandro, 21/12/2026). Só o OK confirma (e aí sim
  // aplica/salva uma vez); voltar descarta sem tocar em nada.
  double? _draft;
  final _node = FocusNode();
  double get _step => (widget.max - widget.min) / (widget.divisions ?? 20);
  double get _value => _draft ?? widget.value;
  void _adjust(int dir) {
    final v = (_value + dir * _step).clamp(widget.min, widget.max);
    setState(() => _draft = v.toDouble());
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final ok =
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.gameButtonA;
    if (!_editing) {
      if (ok) {
        setState(() {
          _editing = true;
          _draft = widget.value;
        });
        return KeyEventResult.handled;
      }
      // ←/→ navegando não alteram valor (era a armadilha).
      if (key == LogicalKeyboardKey.arrowLeft ||
          key == LogicalKeyboardKey.arrowRight) {
        return KeyEventResult.ignored;
      }
      return KeyEventResult.ignored;
    }
    if (ok) {
      final v = _draft;
      setState(() {
        _editing = false;
        _draft = null;
      });
      if (v != null && v != widget.value) widget.onChanged?.call(v);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      _adjust(-1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      _adjust(1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown) {
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape || key == LogicalKeyboardKey.goBack) {
      setState(() {
        _editing = false;
        _draft = null;
      });
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    if (appSettings.effectiveLayout != LayoutMode.tv) {
      // Arrastar também só aplica ao soltar (onChangeEnd):
      // sem rebuild do app inteiro a cada pixel do arrasto.
      return Slider(
        value: _value.clamp(widget.min, widget.max),
        min: widget.min,
        max: widget.max,
        divisions: widget.divisions,
        label: widget.label,
        onChanged: widget.onChanged == null
            ? null
            : (v) => setState(() => _draft = v),
        onChangeEnd: (v) {
          setState(() => _draft = null);
          widget.onChanged?.call(v);
        },
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return Focus(
      focusNode: _node,
      onKeyEvent: _onKey,
      child: Builder(
        builder: (context) {
          final focused = Focus.of(context).hasFocus;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _node.requestFocus(),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(appSettings.geoRadius(12)),
                // Sem borda de foco (0.1.8): só clareia o
                // retângulo exato; editando clareia mais leve
                // pra distinguir do foco de navegação.
                color: focused && !_editing
                    ? scheme.primary.withValues(alpha: 0.34)
                    : _editing
                    ? scheme.primary.withValues(alpha: 0.18)
                    : Colors.transparent,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: ExcludeFocus(
                      child: Slider(
                        value: _value.clamp(widget.min, widget.max),
                        min: widget.min,
                        max: widget.max,
                        divisions: widget.divisions,
                        label: widget.label,
                        onChanged: _editing
                            ? (v) => setState(() => _draft = v)
                            : null,
                      ),
                    ),
                  ),
                  Text(
                    _editing
                        ? '${widget.max <= 2 ? '${(_value * 100).round()}%' : _value.round()} · ← → · OK confirma'
                        : 'OK para ajustar',
                    style: TextStyle(fontSize: 11, color: scheme.primary),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Portão D-pad pra seletores (segmented/chips): uma parada de
/// foco, seta navega sem alterar, OK entra em edição, setas
/// escolhem, OK confirma, voltar cancela/restaura.
class TvEditGate extends StatefulWidget {
  const TvEditGate({
    super.key,
    required this.child,
    required this.current,
    required this.onRestore,
  });
  final Widget child;
  final Object? current;
  final ValueChanged<Object?> onRestore;
  @override
  State<TvEditGate> createState() => _TvEditGateState();
}

class _TvEditGateState extends State<TvEditGate> {
  bool _editing = false;
  Object? _before;
  final _node = FocusNode();
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final ok =
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.gameButtonA;
    if (!_editing) {
      if (ok) {
        setState(() {
          _editing = true;
          _before = widget.current;
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          // Foco na primeira opção de verdade (segmento da
          // pílula), não no controle seguinte: era isso que
          // prendia no Escuro sem dar pra escolher (21/12).
          final inner = _node.descendants.where(
            (n) => n.canRequestFocus && n.context != null,
          );
          if (inner.isNotEmpty) {
            inner.first.requestFocus();
          } else {
            FocusScope.of(context).nextFocus();
          }
        });
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (ok) {
      // OK primeiro ATIVA a opção focada (segmento claro/
      // sistema), depois confirma e volta pra pílula.
      final primary = FocusManager.instance.primaryFocus;
      if (primary != null && primary != _node && primary.context != null) {
        Actions.maybeInvoke(primary.context!, const ActivateIntent());
      }
      setState(() => _editing = false);
      _node.requestFocus();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape || key == LogicalKeyboardKey.goBack) {
      widget.onRestore(_before);
      setState(() => _editing = false);
      _node.requestFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    if (appSettings.effectiveLayout != LayoutMode.tv) return widget.child;
    final scheme = Theme.of(context).colorScheme;
    return Focus(
      focusNode: _node,
      onKeyEvent: _onKey,
      child: Builder(
        builder: (context) => Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(appSettings.geoRadius(12)),
            color: Focus.of(context).hasFocus || _editing
                ? scheme.primary.withValues(alpha: 0.18)
                : Colors.transparent,
            border: Border.all(
              color: Focus.of(context).hasFocus || _editing
                  ? scheme.primary
                  : Colors.transparent,
              width: 4,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: ExcludeFocus(excluding: !_editing, child: widget.child),
              ),
              const SizedBox(width: 8),
              Text(
                _editing ? 'OK confirma' : 'OK para ajustar',
                style: TextStyle(fontSize: 11, color: scheme.primary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Altura EXATA do PosterCard pra uma largura e formato:
/// respiro de 6 em volta (imagem tem largura-12) + bloco de
/// texto (compacto: só ano/tipo/nota; confortável: título
/// de 2 linhas + ano/tipo/nota). Grade, carrossel da Home e
/// placeholder usam a MESMA conta — antes a imagem era
/// calculada na largura cheia e a célula somava o
/// espaçamento de novo, sobrando fundo vazio embaixo do
/// card compacto no Descobrir (21/12/2026).
double posterCardHeight(
  double width,
  CardImageFormat format, {
  required bool compact,
}) {
  final imageH =
      (width - 12) *
      switch (format) {
        CardImageFormat.poster => 1.5,
        CardImageFormat.square => 1.0,
        CardImageFormat.horizontal => 9 / 16,
      };
  // 12 de respiro vertical + meta (~20); confortável soma
  // 8 de respiro + 40 do título de duas linhas.
  return imageH + (compact ? 32 : 80);
}

class PosterCard extends StatefulWidget {
  const PosterCard({
    super.key,
    required this.item,
    this.focusNode,
    this.onOpen,
    this.adaptiveWidth,
    this.gridWidth,
    this.hideLibraryBadge = false,
  });
  final MediaItem item;
  final FocusNode? focusNode;

  /// Largura base no carrossel: card horizontal alarga a
  /// partir dela; pôster/quadrado ficam nela. Null = grade
  /// (célula fixa, imagem contida sem corte).
  final double? adaptiveWidth;

  /// Largura exata da célula da grade completa: o molde
  /// acompanha o formato predominante da fileira (horizontal
  /// pra capa horizontal/esporte, quadrado pra ícone, pôster
  /// pra pôster) em vez de forçar vertical com cinza em
  /// cima/embaixo (Leandro, 18/12/2026).
  final double? gridWidth;

  /// Contexto onde já é óbvio que está na biblioteca
  /// (Continuar assistindo, Minha Lista): selo some pra não
  /// poluir (Leandro, 19/12/2026).
  final bool hideLibraryBadge;

  /// Abertura a partir de uma fileira (uso adaptativo).
  final VoidCallback? onOpen;
  @override
  State<PosterCard> createState() => _PosterCardState();
}

class _PosterCardState extends State<PosterCard> {
  bool _focused = false;
  double? _aspect;

  @override
  void initState() {
    super.initState();
    _aspect = LocalPoster.aspectOf(widget.item.posterUrl);
  }

  @override
  void didUpdateWidget(PosterCard old) {
    super.didUpdateWidget(old);
    if (old.item.posterUrl != widget.item.posterUrl) {
      _aspect = LocalPoster.aspectOf(widget.item.posterUrl);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final shownTitle = displayTitleOf(item);
    // Esporte/ao vivo com fanart: a capa é a horizontal,
    // não o logo quadrado.
    final useFanart = item.isLive && item.fanartUrl != null;
    final url = useFanart ? item.fanartUrl : item.posterUrl;
    final primary = Theme.of(context).colorScheme.primary;
    final format = useFanart
        ? CardImageFormat.horizontal
        : classifyCardImage(_aspect, isLive: item.isLive);
    final card = Semantics(
      button: true,
      label:
          '$shownTitle, ${item.typeLabel}'
          '${item.year != null ? ', ${item.year}' : ''}',
      // Material próprio com recorte: sem ele o hover/foco do
      // InkWell pinta no Material ancestral e vaza pra fora
      // do card (sobre os filtros do Descobrir, por exemplo).
      child: Focus(
        canRequestFocus: false,
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent && isOptionsKey(event.logicalKey)) {
            showMediaOptionsMenu(context, item, anchor: anchorRectOf(context));
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Material(
          type: MaterialType.transparency,
          borderRadius: BorderRadius.circular(appSettings.geoRadius(10)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            focusNode: widget.focusNode,
            onLongPress: () => showMediaOptionsMenu(
              context,
              item,
              anchor: anchorRectOf(context),
            ),
            onSecondaryTapDown: (d) => showMediaOptionsMenu(
              context,
              item,
              anchorPoint: d.globalPosition,
            ),
            borderRadius: BorderRadius.circular(appSettings.geoRadius(10)),
            hoverColor: primary.withValues(alpha: 0.12),
            focusColor: Colors.transparent,
            onFocusChange: (f) => setState(() => _focused = f),
            onTap: () {
              widget.onOpen?.call();
              // Canal/esporte ao vivo de extensão: direto pro
              // player, sem Detalhe vazio.
              if (item.isLive &&
                  item.simklId == null &&
                  item.sourceId != null) {
                openLiveExtensionItem(context, item);
              } else {
                Navigator.of(
                  context,
                ).push(fadeSlideRoute(builder: (_) => DetailPage(item: item)));
              }
            },
            child: CustomPaint(
              foregroundPainter: _focused && appSettings.isTvLayout
                  ? TvFocusOverlayPainter(
                      color: primary,
                      radius: appSettings.geoRadius(10),
                    )
                  : null,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(
                    appSettings.geoRadius(10),
                  ),
                  // Borda leve de repouso delimita a capa; foco
                  // NÃO engrossa borda (0.1.8) — quem marca a
                  // seleção é só a sobreposição clareada exata
                  // pintada por cima do card inteiro.
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant
                        .withValues(alpha: 0.55),
                    width: 1,
                  ),
                  color: Theme.of(context).colorScheme.surfaceContainerLow
                      .withValues(alpha: 0.55),
                  boxShadow: appSettings.cardShadows && !appSettings.isTvLayout
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.22),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ]
                      : null,
                ),
                // Respiro entre imagem e moldura do destaque.
                padding: const EdgeInsets.all(6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Formato pela imagem real: pôster 2:3,
                    // logo/quadrado 1:1 contido, capa
                    // horizontal 16:9. Na grade (célula fixa)
                    // mantém 2:3 e contém sem cortar.
                    AspectRatio(
                      aspectRatio:
                          widget.adaptiveWidth == null &&
                              widget.gridWidth == null
                          ? 2 / 3
                          : switch (format) {
                              CardImageFormat.poster => 2 / 3,
                              CardImageFormat.square => 1.0,
                              CardImageFormat.horizontal => 16 / 9,
                            },
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(
                                appSettings.geoRadius(10),
                              ),
                              child: Container(
                                width: double.infinity,
                                color: Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest,
                                child: url == null
                                    ? Center(
                                        child: Text(
                                          shownTitle
                                              .replaceFirst('Exemplo: ', '')
                                              .characters
                                              .first,
                                          style: TextStyle(
                                            fontSize: 40,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .primary,
                                          ),
                                        ),
                                      )
                                    : format == CardImageFormat.poster
                                    ? LocalPoster(
                                        url: url,
                                        width: double.infinity,
                                        height: double.infinity,
                                        cacheWidth: 342,
                                        expand: true,
                                        onAspect: _onAspect,
                                      )
                                    // Logo/quadrado e capa
                                    // horizontal: inteiro, sem
                                    // corte, placa de contraste
                                    // quando é logo transparente.
                                    : SmartLogo(
                                        url: url,
                                        width: double.infinity,
                                        height: double.infinity,
                                        radius: appSettings.geoRadius(10),
                                        padding:
                                            format == CardImageFormat.square
                                            ? 14
                                            : 0,
                                        fit: BoxFit.contain,
                                        // Falha rápida com inicial,
                                        // nunca placeholder cinza
                                        // eterno (extensão humilde).
                                        fallback: Center(
                                          child: Text(
                                            shownTitle
                                                .replaceFirst('Exemplo: ', '')
                                                .characters
                                                .first,
                                            style: TextStyle(
                                              fontSize: 40,
                                              color: primary,
                                            ),
                                          ),
                                        ),
                                      ),
                              ),
                            ),
                          ),
                          // Selo redondo: já está na biblioteca
                          // (local ou Simkl — união).
                          if ((item.simklId != null || item.tmdbId != null) &&
                              appSettings.showLibraryBadge &&
                              !widget.hideLibraryBadge)
                            Positioned(
                              top: 6,
                              right: 6,
                              child: ValueListenableBuilder<Set<String>>(
                                valueListenable: SimklApi.libraryKeysNotifier,
                                builder: (context, keys, _) =>
                                    SimklApi.isInLibrary(item, keys)
                                    ? Container(
                                        key: const ValueKey(
                                          'poster-library-badge',
                                        ),
                                        width: appSettings.compactCard
                                            ? 22
                                            : 26,
                                        height: appSettings.compactCard
                                            ? 22
                                            : 26,
                                        decoration: BoxDecoration(
                                          color: primary,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: Colors.black26,
                                            width: 1,
                                          ),
                                        ),
                                        child: Icon(
                                          Icons.bookmark,
                                          size: appSettings.compactCard
                                              ? 12
                                              : 15,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onPrimary,
                                        ),
                                      )
                                    : const SizedBox.shrink(),
                              ),
                            ),
                          if (appSettings.showSourceBadge)
                            Positioned(
                              top: 6,
                              left: 6,
                              child: SourcePill(
                                item: item,
                                compact: appSettings.compactCard,
                              ),
                            ),
                          // Selo de lançamento/episódio novo:
                          // embaixo na capa; no card compacto
                          // sobe pra baixo do selo de fonte, pra
                          // não cobrir o título dentro da capa.
                          if (appSettings.showReleaseBadge &&
                              (item.simklId != null || item.tmdbId != null))
                            Positioned(
                              left: 6,
                              top: appSettings.compactCard
                                  ? (appSettings.showSourceBadge ? 28 : 6)
                                  : null,
                              bottom: appSettings.compactCard ? null : 8,
                              child: ValueListenableBuilder<Set<String>>(
                                valueListenable: SimklApi.libraryKeysNotifier,
                                builder: (context, keys, _) {
                                  final label = releaseBadgeLabel(
                                    item,
                                    inLibrary: SimklApi.isInLibrary(item, keys),
                                  );
                                  if (label == null) {
                                    return const SizedBox.shrink();
                                  }
                                  return Container(
                                    key: const ValueKey('poster-release-badge'),
                                    padding: EdgeInsets.symmetric(
                                      horizontal: appSettings.compactCard
                                          ? 6
                                          : 8,
                                      vertical: appSettings.compactCard ? 2 : 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: primary,
                                      borderRadius: BorderRadius.circular(
                                        appSettings.geoRadius(999),
                                      ),
                                      border: Border.all(
                                        color: Colors.black26,
                                        width: 1,
                                      ),
                                    ),
                                    child: Text(
                                      label,
                                      style: TextStyle(
                                        fontSize: appSettings.compactCard
                                            ? 9
                                            : 10,
                                        fontWeight: FontWeight.w700,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onPrimary,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          // Card compacto (0.1.4/0.1.7): título
                          // dentro da capa sobre degradê, em
                          // qualquer tela (grade e carrossel da
                          // Home); foco mostra inteiro.
                          if (appSettings.compactCard)
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              child: Container(
                                padding: const EdgeInsets.fromLTRB(
                                  8,
                                  18,
                                  8,
                                  10,
                                ),
                                decoration: const BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.transparent,
                                      Colors.black87,
                                    ],
                                  ),
                                ),
                                child: Text(
                                  shownTitle,
                                  maxLines: _focused ? 4 : 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ),
                          // Progresso local (Continuar): barrinha na
                          // base da capa; 100% verde completo.
                          if (!item.isLive)
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              child: FutureBuilder<double?>(
                                future: PlaybackProgress.loadFraction(
                                  item,
                                  null,
                                ),
                                builder: (context, snap) {
                                  final f = snap.data;
                                  if (f == null || f <= 0) {
                                    return const SizedBox.shrink();
                                  }
                                  return EpisodeProgressBar(
                                    key: const ValueKey('poster-progress'),
                                    fraction: f,
                                  );
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (!appSettings.compactCard) ...[
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 40,
                        child: Text(
                          shownTitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    ],
                    Text(
                      [
                        if (item.airDate != null)
                          '${item.airDate!.day.toString().padLeft(2, '0')}/${item.airDate!.month.toString().padLeft(2, '0')} ${item.airDate!.hour.toString().padLeft(2, '0')}:${item.airDate!.minute.toString().padLeft(2, '0')}',
                        if (item.episodeLabel != null) item.episodeLabel!,
                        if (item.airDate == null && item.year != null)
                          '${item.year}',
                        if (item.airDate == null) item.typeLabel,
                        if (item.rating != null)
                          '★ ${item.rating!.toStringAsFixed(1)}',
                        if (item.isSample) 'exemplo',
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface
                            .withValues(alpha: 0.6),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final gridW = widget.gridWidth;
    if (gridW != null) {
      return Align(
        alignment: Alignment.topLeft,
        widthFactor: 1,
        heightFactor: 1,
        child: SizedBox(
          width: gridW,
          height: posterCardHeight(
            gridW,
            format,
            compact: appSettings.compactCard,
          ),
          child: card,
        ),
      );
    }
    final base = widget.adaptiveWidth;
    if (base == null) return card;
    // Card quadrado de verdade (não comprido tipo pôster): a
    // altura acompanha o formato da imagem, alinhado no topo
    // da fileira — a fileira reserva a altura do pôster, mas
    // o card em si não estica até lá.
    final cardWidth = format == CardImageFormat.horizontal ? base * 1.7 : base;
    return Align(
      alignment: Alignment.topLeft,
      widthFactor: 1,
      heightFactor: 1,
      child: SizedBox(
        width: cardWidth,
        height: posterCardHeight(
          cardWidth,
          format,
          compact: appSettings.compactCard,
        ),
        child: card,
      ),
    );
  }

  void _onAspect(double aspect) {
    if (mounted && _aspect != aspect) setState(() => _aspect = aspect);
  }
}

/// Formato predominante de uma fileira/grade: capa
/// horizontal (fanart ou proporção conhecida) manda molde
/// horizontal, ícone/logo ao vivo molde quadrado, resto
/// pôster. A grade completa usa o mesmo molde da fileira.
CardImageFormat predominantCardFormat(List<MediaItem> items) {
  if (items.isEmpty) return CardImageFormat.poster;
  var horizontal = 0;
  var square = 0;
  var poster = 0;
  for (final item in items) {
    final aspect = LocalPoster.aspectOf(item.posterUrl);
    if (item.fanartUrl != null && item.isLive) {
      horizontal++;
    } else {
      switch (classifyCardImage(aspect, isLive: item.isLive)) {
        case CardImageFormat.horizontal:
          horizontal++;
        case CardImageFormat.square:
          square++;
        case CardImageFormat.poster:
          poster++;
      }
    }
  }
  if (horizontal >= square && horizontal >= poster && horizontal > 0) {
    return CardImageFormat.horizontal;
  }
  if (square > poster) return CardImageFormat.square;
  return CardImageFormat.poster;
}

/// Remove HTML simples de sinopses (tags e entidades comuns).
String stripHtml(String raw) => raw
    .replaceAll(RegExp(r'<[^>]*>'), ' ')
    .replaceAll('&amp;', '&')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&nbsp;', ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Linha da lista detalhada (0.1.4): capa, título, ano/tipo/
/// nota e sinopse se já veio com o item (sem fetch extra).
class DetailedListTile extends StatelessWidget {
  const DetailedListTile({super.key, required this.item, this.focusNode});
  final MediaItem item;
  final FocusNode? focusNode;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.surfaceContainerLow,
      elevation: appSettings.cardShadows ? 2 : 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(appSettings.geoRadius(12)),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: InkWell(
        focusNode: focusNode,
        borderRadius: BorderRadius.circular(appSettings.geoRadius(12)),
        onTap: () =>
            Navigator.of(context)
                .push(fadeSlideRoute(builder: (_) => DetailPage(item: item))),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(appSettings.geoRadius(8)),
                child: SizedBox(
                  width: 72,
                  height: 108,
                  child: item.posterUrl == null
                      ? ColoredBox(color: scheme.surfaceContainerHighest)
                      : LocalPoster(
                          url: item.posterUrl!,
                          width: 72,
                          height: 108,
                          cacheWidth: 185,
                          expand: true,
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayTitleOf(item),
                      style: Theme.of(context).textTheme.titleMedium,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        if (item.year != null) '${item.year}',
                        item.typeLabel,
                        if (item.rating != null)
                          '★ ${item.rating!.toStringAsFixed(1)}',
                        if (item.episodeLabel != null) item.episodeLabel!,
                      ].join(' · '),
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: scheme.onSurface.withValues(alpha: 0.65),
                      ),
                    ),
                    if (item.overview != null &&
                        item.overview!.trim().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        stripHtml(item.overview!),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PosterGrid extends StatefulWidget {
  const PosterGrid({
    super.key,
    required this.items,
    this.footer,
    this.firstFocusNode,
    this.onNearEnd,
    this.hideLibraryBadge = false,
    this.explicitAdultOptIn = false,
  });
  final List<MediaItem> items;
  final Widget? footer;

  /// Rolou perto do fim: carrega a próxima página sozinho.
  /// Dispara UMA vez por tamanho de lista: a rolagem manda
  /// dezenas de notificações e cada repetição, durante o
  /// carregamento, era interpretada como "recarregar do
  /// início" — a grade apagava o que tinha carregado e
  /// voltava pra primeira página (bug de 16/12/2026).
  final VoidCallback? onNearEnd;

  /// Foco do primeiro card (buscar no modo TV cai nele).
  final FocusNode? firstFocusNode;
  final bool hideLibraryBadge;

  /// Opt-in adulto explícito da página (tag Hentai/faixa 18):
  /// sem repassar, a grade filtrava de novo o que o Descobrir
  /// já tinha liberado — contagem 103, grade vazia (22/12/2026).
  final bool explicitAdultOptIn;

  @override
  State<PosterGrid> createState() => _PosterGridState();
}

class _PosterGridState extends State<PosterGrid> {
  /// Assinatura da lista pra qual o "perto do fim" já
  /// disparou. Era só a quantidade: trocar de filtro com a
  /// mesma contagem da lista anterior (ex.: 100 de 30539 em
  /// Coreia do Sul depois de outra grade de 100) bloqueava a
  /// paginação pra sempre, sem botão de reserva (22/12/2026).
  String? _nearEndFiredFor;
  final _scrollController = ScrollController();

  String _listSignature(List<MediaItem> items) => items.isEmpty
      ? '0'
      : '${items.length}|${mediaItemDedupeKey(items.first)}'
            '|${mediaItemDedupeKey(items.last)}';

  void _maybeFireNearEnd() {
    if (!mounted || widget.onNearEnd == null) return;
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.axis != Axis.vertical || pos.extentAfter >= 800) return;
    final items = profileVisibleItems(
      widget.items,
      explicitAdultOptIn: widget.explicitAdultOptIn,
    );
    final signature = _listSignature(items);
    if (_nearEndFiredFor == signature) return;
    _nearEndFiredFor = signature;
    widget.onNearEnd!();
  }

  @override
  void didUpdateWidget(PosterGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Página nova anexada (ou carregamento terminou) com o
    // usuário já parado no fim: nenhuma notificação de
    // rolagem nova chega, então confere no próximo frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeFireNearEnd());
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = profileVisibleItems(
      widget.items,
      explicitAdultOptIn: widget.explicitAdultOptIn,
    );
    return LayoutBuilder(
      builder: (context, c) {
        final format = predominantCardFormat(items);
        final compact = c.maxWidth < 720;
        final targetW = switch (format) {
          CardImageFormat.horizontal => compact ? 220.0 : 300.0,
          CardImageFormat.square => compact ? 112.0 : 150.0,
          CardImageFormat.poster => compact ? 112.0 : 150.0,
        };
        final cols = switch (appSettings.effectiveLayout) {
          LayoutMode.phone => appSettings.posterColumnsPhone,
          // 7 colunas é o padrão TV, mas janela estreita não
          // espreme card abaixo de ~110px (overflow do título).
          LayoutMode.tv => appSettings.posterColumnsTv.clamp(
            2,
            (c.maxWidth / 110).floor().clamp(2, 8),
          ),
          _ => (c.maxWidth / targetW).floor().clamp(2, 8),
        };
        final cellW = (c.maxWidth - 24 - (cols - 1) * 12) / cols;
        // Lista detalhada (0.1.4): linhas com capa maior e
        // informações, sem buscar sinopse item a item.
        if (appSettings.contentViewMode == ContentViewMode.lista) {
          return NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.metrics.axis == Axis.vertical &&
                  n.metrics.extentAfter < 800) {
                _maybeFireNearEnd();
              }
              return false;
            },
            child: ListView.builder(
              controller: _scrollController,
              scrollCacheExtent: appSettings.isTvLayout
                  ? const ScrollCacheExtent.pixels(0)
                  : null,
              padding: const EdgeInsets.all(12),
              itemCount: items.length + (widget.footer == null ? 0 : 1),
              itemBuilder: (context, i) => i < items.length
                  ? DetailedListTile(
                      key: ValueKey('lista|${mediaItemDedupeKey(items[i])}'),
                      item: items[i],
                      focusNode: i == 0 ? widget.firstFocusNode : null,
                    )
                  : widget.footer!,
            ),
          );
        }
        return NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.metrics.axis == Axis.vertical &&
                n.metrics.extentAfter < 800) {
              _maybeFireNearEnd();
            }
            return false;
          },
          child: GridView.builder(
            controller: _scrollController,
            // TV fraca: sem pré-renderizar linhas fora da tela
            // (1098 títulos na Minha Lista engasgavam a abertura).
            scrollCacheExtent: appSettings.isTvLayout
                ? const ScrollCacheExtent.pixels(0)
                : null,
            padding: const EdgeInsets.all(12),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: cols,
              mainAxisSpacing: 14,
              crossAxisSpacing: 12,
              // Altura exata do card (imagem + textos + respiro):
              // proporção fixa estourava com card estreito (TV 7 col).
              childAspectRatio:
                  cellW /
                  posterCardHeight(
                    cellW,
                    format,
                    compact: appSettings.compactCard,
                  ),
            ),
            itemCount: items.length + (widget.footer == null ? 0 : 1),
            itemBuilder: (context, i) => i < items.length
                ? PosterCard(
                    // Chave estável: anexar página não recria os
                    // cards (capa/foco) que já estavam na tela.
                    key: ValueKey('poster|${mediaItemDedupeKey(items[i])}'),
                    item: items[i],
                    gridWidth: cellW,
                    hideLibraryBadge: widget.hideLibraryBadge,
                    focusNode: i == 0 ? widget.firstFocusNode : null,
                  )
                : widget.footer!,
          ),
        );
      },
    );
  }
}

/// Cache local do conteúdo de uma fileira da Home (extensão,
/// TMDB, streamings): voltar pra Home mostra o salvo na hora
/// e renova pelo fundo sem esvaziar — servidor humilde de
/// extensão não faz a tela parecer vazia/bugada (Leandro,
/// 18/12/2026). SharedPreferences, não o cache em disco:
/// funciona mesmo com cache em disco desligado.
Duration homeRowCacheTtl() => appSettings.economicMode
    ? const Duration(hours: 6)
    : const Duration(minutes: 30);

bool homeRowCacheStale(DateTime? at, {DateTime? now}) =>
    at == null || (now ?? DateTime.now()).difference(at) > homeRowCacheTtl();

String encodeHomeRowItems(List<MediaItem> items) =>
    jsonEncode([for (final i in items) i.toCacheJson()]);

List<MediaItem> decodeHomeRowItems(String? raw) {
  if (raw == null || raw.isEmpty) return const [];
  try {
    return [
      for (final e in (jsonDecode(raw) as List).whereType<Map>())
        MediaItem.fromCacheJson(e.cast<String, dynamic>()),
    ];
  } catch (_) {
    return const [];
  }
}

Future<({String? raw, DateTime? at})> loadHomeRowCache(String row) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final key = '${appSettings.keyPrefix}home_row_cache|$row';
    final at = prefs.getInt('$key|at');
    return (
      raw: prefs.getString(key),
      at: at == null ? null : DateTime.fromMillisecondsSinceEpoch(at),
    );
  } catch (_) {
    return (raw: null, at: null);
  }
}

Future<void> saveHomeRowCache(String row, String raw) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final key = '${appSettings.keyPrefix}home_row_cache|$row';
    await prefs.setString(key, raw);
    await prefs.setInt('$key|at', DateTime.now().millisecondsSinceEpoch);
  } catch (_) {}
}

/// Favoritos primeiro, depois a ordem da fonte; teto da
/// fileira da Home (20). Puro/testável.
List<WatchProviderInfo> orderProvidersForHome(
  List<WatchProviderInfo> providers,
  Set<int> favorites, {
  int limit = 20,
}) {
  final fav = [
    for (final p in providers)
      if (p.providerId != null && favorites.contains(p.providerId)) p,
  ];
  final rest = [
    for (final p in providers)
      if (p.providerId == null || !favorites.contains(p.providerId)) p,
  ];
  return [...fav, ...rest].take(limit).toList();
}

String encodeProviders(List<WatchProviderInfo> providers) => jsonEncode([
  for (final p in providers)
    {
      'name': p.name,
      'logoPath': p.logoPath,
      'kind': p.kind,
      'providerId': p.providerId,
      'displayPriority': p.displayPriority,
    },
]);

List<WatchProviderInfo> decodeProviders(String? raw) {
  if (raw == null || raw.isEmpty) return const [];
  try {
    return [
      for (final e in (jsonDecode(raw) as List).whereType<Map>())
        WatchProviderInfo(
          name: '${e['name'] ?? ''}',
          logoPath: e['logoPath']?.toString(),
          kind: e['kind']?.toString() ?? 'flatrate',
          providerId: (e['providerId'] as num?)?.toInt(),
          displayPriority: (e['displayPriority'] as num?)?.toInt(),
        ),
    ].where((p) => p.name.isNotEmpty).toList();
  } catch (_) {
    return const [];
  }
}

/// Menu de opções de um serviço de streaming (segurar, botão
/// direito, opções do controle): abrir e favoritar — em
/// qualquer lugar onde o serviço aparece.
Future<void> showProviderOptions(
  BuildContext context,
  WatchProviderInfo provider, {
  Offset? anchorPoint,
  Rect? anchor,
}) async {
  final id = provider.providerId;
  final fav = appSettings.isFavoriteProvider(id);
  final choice = await showAnchoredOptions<String>(
    context,
    anchor: anchor,
    anchorPoint: anchorPoint,
    options: [
      const AnchoredOption(
        value: 'open',
        label: 'Abrir serviço',
        icon: Icons.tv_outlined,
      ),
      if (id != null)
        AnchoredOption(
          value: 'fav',
          label: fav ? 'Desfavoritar' : 'Favoritar',
          icon: fav ? Icons.star : Icons.star_border,
        ),
    ],
  );
  if (!context.mounted || choice == null) return;
  if (choice == 'open') {
    await Navigator.of(context)
        .push(fadeSlideRoute(builder: (_) => ProviderPage(provider: provider)));
  } else if (choice == 'fav' && id != null) {
    final ok = appSettings.setFavoriteProvider(id, !fav);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          !ok
              ? 'Favoritos cheios: são '
                    '${AppSettings.maxFavoriteProviders}, o tamanho do '
                    'carrossel. Tire um pra entrar outro.'
              : fav
              ? '${provider.name} saiu dos favoritos.'
              : '${provider.name} favoritado: sempre no carrossel.',
        ),
      ),
    );
  }
}

/// Quadradinho de serviço (carrossel e grade): respiro entre
/// ícone e moldura do destaque hover/foco, estrela de
/// favorito, menu de opções.
class ProviderTile extends StatelessWidget {
  const ProviderTile({super.key, required this.provider, this.size = 88});
  final WatchProviderInfo provider;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appSettings,
      builder: (context, _) {
        final fav = appSettings.isFavoriteProvider(provider.providerId);
        return SizedBox(
          width: size + 16,
          child: InkWell(
            borderRadius: BorderRadius.circular(appSettings.geoRadius(12)),
            onTap: () => Navigator.of(context).push(
              fadeSlideRoute(builder: (_) => ProviderPage(provider: provider)),
            ),
            onLongPress: () => showProviderOptions(
              context,
              provider,
              anchor: anchorRectOf(context),
            ),
            onSecondaryTapDown: (d) => showProviderOptions(
              context,
              provider,
              anchorPoint: d.globalPosition,
            ),
            child: Padding(
              // Respiro: ícone nunca encosta na borda do
              // destaque (Leandro, 18/12/2026).
              padding: const EdgeInsets.all(6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Stack(
                    children: [
                      SmartLogo(
                        url: provider.logoUrl,
                        width: size,
                        height: size,
                        radius: appSettings.geoRadius(12),
                        padding: 10,
                        fallback: Icon(Icons.tv_outlined, size: size * 0.45),
                      ),
                      if (fav)
                        Positioned(
                          top: 2,
                          right: 2,
                          child: Icon(
                            Icons.star,
                            size: 18,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    provider.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Grade completa de serviços de streaming: todos os
/// quadradinhos, busca e filtro por tipo/favoritos.
class StreamingGridPage extends StatefulWidget {
  const StreamingGridPage({super.key, required this.providers});
  final List<WatchProviderInfo> providers;
  @override
  State<StreamingGridPage> createState() => _StreamingGridPageState();
}

class _StreamingGridPageState extends State<StreamingGridPage> {
  String _query = '';
  String _kind = 'all'; // all|flatrate|free|ads|fav

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appSettings,
      builder: (context, _) {
        final ordered = orderProvidersForHome(
          widget.providers,
          appSettings.favoriteProviders,
          limit: 10000,
        );
        final q = _query.trim().toLowerCase();
        final visible = ordered.where((p) {
          if (q.isNotEmpty && !p.name.toLowerCase().contains(q)) return false;
          return switch (_kind) {
            'fav' => appSettings.isFavoriteProvider(p.providerId),
            'all' => true,
            _ => p.kind == _kind,
          };
        }).toList();
        Widget chip(String value, String label) => TvFocusFrame(
          exactRadius: appSettings.geometry.radii.chip,
          child: FilterChip(
            label: Text(label, style: const TextStyle(fontSize: 12)),
            selected: _kind == value,
            visualDensity: VisualDensity.compact,
            onSelected: (_) => setState(() => _kind = value),
          ),
        );
        return Scaffold(
          appBar: AppBar(title: const Text('Serviços de streaming')),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TvTextField(
                            decoration: const InputDecoration(
                              isDense: true,
                              prefixIcon: Icon(Icons.search, size: 18),
                              hintText: 'Buscar serviço',
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (v) => setState(() => _query = v),
                          ),
                        ),
                        // Contadores só-texto à direita no largo;
                        // no celular eles apertavam a busca.
                        if (MediaQuery.sizeOf(context).width >= 700) ...[
                          const SizedBox(width: 12),
                          Flexible(
                            child: Text(
                              '${visible.length} serviços · '
                              '${appSettings.favoriteProviders.length} de '
                              '${AppSettings.maxFavoriteProviders} favoritos',
                              key: const ValueKey('streaming-counters'),
                              textAlign: TextAlign.right,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),
                    // Filtros numa linha rolável, sem tomar a
                    // tela no celular.
                    SizedBox(
                      height: 36,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          for (final c in [
                            chip('all', 'Todos'),
                            chip('flatrate', 'Streaming'),
                            chip('free', 'Grátis'),
                            chip('ads', 'Grátis com anúncios'),
                            chip('fav', 'Favoritos'),
                          ])
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: c,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: visible.isEmpty
                    ? const Center(
                        child: Text('Nenhum serviço com esse filtro.'),
                      )
                    : GridView.builder(
                        padding: const EdgeInsets.all(16),
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 132,
                              mainAxisSpacing: 16,
                              crossAxisSpacing: 12,
                              childAspectRatio: 0.82,
                            ),
                        itemCount: visible.length,
                        itemBuilder: (context, i) =>
                            ProviderTile(provider: visible[i]),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _scrollController = ScrollController();
  late Future<(HomeData, List<MediaItem>, List<MediaItem>)> _future = _load();

  /// Ordem congelada enquanto está na Home: nada pula durante
  /// a rolagem. Atualiza ao voltar pra aba, atualizar, reabrir
  /// ou organizar explicitamente pelo menu do carrossel.
  List<String> _frozenRows = effectiveHomeRows();

  void _refreezeRows() {
    if (mounted) setState(() => _frozenRows = effectiveHomeRows());
  }

  /// Último dado bom: atualização em segundo plano nunca
  /// volta pro spinner nem apaga a tela se a rede falhar.
  (HomeData, List<MediaItem>, List<MediaItem>)? _lastData;

  /// Episódios novos das séries acompanhadas (banner local,
  /// sem notificação do sistema). Some ao fechar; não repete.
  List<EpisodeAlert> _episodeAlerts = const [];
  int _enrichGeneration = 0;

  Future<(HomeData, List<MediaItem>, List<MediaItem>)> _load({
    bool force = false,
  }) async {
    final home = await api.home(force: force);
    // Continuar/Minha Lista leem da união local+Simkl: funcionam
    // sem login (biblioteca local) e não gastam chamada própria
    // (a sincronização, quando logado, é a do histórico).
    var history = const <MediaItem>[];
    var library = const <MediaItem>[];
    try {
      history = await api.history(force: force);
    } catch (_) {
      history = const [];
    }
    try {
      library = await api.homeLibrary();
    } catch (_) {
      library = const [];
    }
    // Base local: o que a Home viu fica pesquisável sem rede;
    // pré-carga TMDB roda atrás, sem travar a tela.
    unawaited(
      localBase.remember([
        ...home.trendingMovies,
        ...home.trendingTv,
        ...home.trendingAnime,
        ...home.calendarAnime,
        ...history,
        ...library,
      ]),
    );
    unawaited(preloadLocalBase());
    if (simklAuth.isLoggedIn) {
      unawaited(_checkEpisodeAlerts());
    }
    // Relevância semeada da Minha Lista/histórico na
    // primeira abertura (só uma vez por perfil).
    appSettings.seedRelevanceFromLibrary([
      for (final item in [...library, ...history]) watchedTypeOfItem(item),
    ]);
    final data = (home, history, library);
    unawaited(_enrichHomeTitles(data));
    return data;
  }

  Future<void> _enrichHomeTitles(
    (HomeData, List<MediaItem>, List<MediaItem>) data,
  ) async {
    final generation = ++_enrichGeneration;
    try {
      Future<List<MediaItem>> enrich(List<MediaItem> items) =>
          enrichLocalizedTitles(items.take(60).toList())
              .then((head) => [...head, ...items.skip(60)]);
      final home = data.$1;
      final enrichedHome = HomeData(
        trendingMovies: await enrich(home.trendingMovies),
        trendingTv: await enrich(home.trendingTv),
        trendingAnime: await enrich(home.trendingAnime),
        calendarAnime: await enrich(home.calendarAnime),
      );
      final enriched = (
        enrichedHome,
        await enrich(data.$2),
        await enrich(data.$3),
      );
      if (!mounted || generation != _enrichGeneration) return;
      setState(() {
        _lastData = enriched;
        _future = Future.value(enriched);
      });
    } catch (_) {}
  }

  Future<void> _checkEpisodeAlerts() async {
    try {
      final items = await api.personalCalendar();
      final alerts = await EpisodeAlerts().check([
        for (final item in items)
          if (item.airDate != null)
            CalendarEpisode(
              id: item.simklId?.toString(),
              showTitle: displayTitleOf(item),
              episodeTitle: item.episodeLabel,
              airDate: item.airDate!,
            ),
      ]);
      if (mounted && alerts.isNotEmpty) {
        setState(() => _episodeAlerts = alerts);
      }
    } catch (_) {
      // Alerta é bônus: falhar não aparece pro usuário.
    }
  }

  void _reload({bool force = true}) {
    setState(() {
      _future = _load(force: force);
    });
    // Erro aparece no FutureBuilder; ignore() só evita o
    // "unhandled" se a rede responder antes do próximo frame.
    _future.ignore();
  }

  @override
  void initState() {
    super.initState();
    homeRefreshTick.addListener(_onRefreshTick);
    homeRowsExplicitTick.addListener(_refreezeRows);
    shellTabNotifier.addListener(_onTab);
  }

  @override
  void dispose() {
    homeRefreshTick.removeListener(_onRefreshTick);
    homeRowsExplicitTick.removeListener(_refreezeRows);
    shellTabNotifier.removeListener(_onTab);
    _scrollController.dispose();
    super.dispose();
  }

  /// Foco entrou no banner: rola a Home até o topo e mostra
  /// o banner inteiro (antes o botão focava com o banner
  /// oculto/ancorado no meio da tela — Leandro, 20/12/2026).
  void _scrollHomeToTop() {
    if (!_scrollController.hasClients) return;
    if (appSettings.effectiveSmoothScroll) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
      );
    } else {
      _scrollController.jumpTo(0);
    }
  }

  /// Voltou pra aba: atualiza atrás do que já está na tela
  /// (cache/portão de cota decidem o custo; sem spinner).
  void _onTab() {
    if (mounted && shellTabNotifier.value == 0 && _lastData != null) {
      _frozenRows = effectiveHomeRows();
      _reload(force: false);
    }
  }

  void _onRefreshTick() {
    if (mounted) {
      _frozenRows = effectiveHomeRows();
      _scrollHomeToTop();
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Sem barra superior: atualizar é re-clicar no Início,
    // busca mora no Descobrir, Calendário e perfil na
    // navegação (coluna/cabeçalho/barra inferior).
    return Scaffold(
      body: ListenableBuilder(
        listenable: simklAuth,
        builder: (context, _) =>
            FutureBuilder<(HomeData, List<MediaItem>, List<MediaItem>)>(
              future: _future,
              builder: (context, snap) {
                if (snap.hasData) _lastData = snap.data;
                final data = snap.data ?? _lastData;
                if (data == null &&
                    snap.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (data == null || data.$1.isEmpty) {
                  // Simkl fora do ar não esconde o resto: catálogos
                  // de extensão e histórico continuam aparecendo,
                  // com aviso e tentar de novo no topo.
                  final extRows = _frozenRows
                      .where((r) => r.startsWith('ext:'))
                      .toList();
                  final history = data?.$2 ?? const <MediaItem>[];
                  final library = data?.$3 ?? const <MediaItem>[];
                  if (extRows.isEmpty && history.isEmpty && library.isEmpty) {
                    return _HomeMessage(
                      icon: Icons.cloud_off_outlined,
                      text: snap.hasError
                          ? 'Não deu para carregar o catálogo agora.'
                          : 'Nada por aqui ainda.',
                      detail: snap.hasError
                          ? (SimklApi.lastHomeError ?? '${snap.error}')
                          : null,
                      onRetry: _reload,
                    );
                  }
                  return ListView(
                    controller: _scrollController,
                    scrollCacheExtent: appSettings.economicMode
                        ? const ScrollCacheExtent.pixels(0)
                        : null,
                    padding: const EdgeInsets.only(bottom: 24),
                    children: [
                      Card(
                        margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                        child: ListTile(
                          leading: const Icon(Icons.cloud_off_outlined),
                          title: const Text(
                            'Não deu para carregar o catálogo do Simkl agora.',
                          ),
                          subtitle: Text(
                            'O resto da tela inicial continua funcionando.'
                            '${SimklApi.lastHomeError == null ? '' : '\nDetalhe: ${SimklApi.lastHomeError}'}',
                          ),
                          trailing: FilledButton.tonal(
                            onPressed: _reload,
                            child: const Text('Tentar de novo'),
                          ),
                        ),
                      ),
                      // Fixos no topo também sem catálogo Simkl:
                      // Continuar, depois Minha Lista, depois o resto.
                      if (history.isNotEmpty)
                        _Carousel(
                          title: 'Continuar assistindo',
                          rowKey: 'simkl:history',
                          items: history,
                          onTitleTap: () => goToLibrary(status: 'watching'),
                        ),
                      if (library.isNotEmpty)
                        _Carousel(
                          title: 'Minha Lista',
                          rowKey: 'simkl:library',
                          items: library,
                          onTitleTap: goToLibrary,
                        ),
                      for (final row in extRows)
                        _ExtensionCatalogRow(
                          key: ValueKey('row|$row'),
                          rowKey: row.substring(4),
                        ),
                    ],
                  );
                }
                final (home, history, library) = data;
                // Filtro adulto/idade do perfil só nas recomendações.
                List<MediaItem> rec(List<MediaItem> items) =>
                    items.where(profileStore.active.allowsItem).toList();
                final trendingAnime = rec(home.trendingAnime);
                final trendingMovies = rec(home.trendingMovies);
                final trendingTv = rec(home.trendingTv);
                final calendarAnime = rec(home.calendarAnime);
                // Destaques do banner: mistura anime/filme/série
                // com fanart, sem repetir título.
                final bannerItems = <MediaItem>[];
                final seenBanner = <String>{};
                for (var i = 0; bannerItems.length < 5 && i < 20; i++) {
                  for (final list in [
                    trendingAnime,
                    trendingMovies,
                    trendingTv,
                  ]) {
                    if (i >= list.length) continue;
                    final item = list[i];
                    if (item.fanartUrl == null) continue;
                    if (!seenBanner.add(mediaItemDedupeKey(item))) continue;
                    bannerItems.add(item);
                    if (bannerItems.length >= 5) break;
                  }
                }
                return ListView(
                  controller: _scrollController,
                  padding: const EdgeInsets.only(bottom: 24),
                  children: [
                    // Banner rolável: destaques em alta alternando
                    // com o convite Simkl/TMDB enquanto não
                    // conectado (troca a antiga caixa de aviso).
                    if (bannerItems.isNotEmpty ||
                        !simklAuth.isLoggedIn ||
                        tmdbKeyNotifier.value.isEmpty)
                      Focus(
                        canRequestFocus: false,
                        onFocusChange: (f) {
                          if (f) _scrollHomeToTop();
                        },
                        child: HomeBannerCarousel(items: bannerItems),
                      ),
                    // Cartaz de atualização (0.1.4): aparece na
                    // Home quando há versão nova; tocar atualiza.
                    ValueListenableBuilder<AvailableUpdate?>(
                      valueListenable: pendingUpdateNotifier,
                      builder: (context, update, _) => update == null
                          ? const SizedBox.shrink()
                          : Card(
                              margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                              color: Theme.of(context)
                                  .colorScheme
                                  .primaryContainer,
                              child: ListTile(
                                leading: const Icon(Icons.system_update_alt),
                                title: Text(
                                  'PotePlay ${update.version.label}'
                                  '${update.unstable ? ' (instável)' : ''} disponível',
                                ),
                                subtitle: Text(
                                  update.notes.isEmpty
                                      ? 'Toque pra atualizar por cima, sem perder nada.'
                                      : update.notes
                                            .split('\n')
                                            .where((l) => l.trim().isNotEmpty)
                                            .take(2)
                                            .join(' '),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () =>
                                    unawaited(performUpdate(context, update)),
                              ),
                            ),
                    ),
                    if (_episodeAlerts.isNotEmpty)
                      Card(
                        margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                        child: ListTile(
                          leading: const Icon(
                            Icons.notifications_active_outlined,
                          ),
                          title: Text(
                            _episodeAlerts.length == 1
                                ? 'Episódio novo'
                                : '${_episodeAlerts.length} episódios novos',
                          ),
                          subtitle: Text(
                            _episodeAlerts
                                .take(3)
                                .map((a) => a.message)
                                .join('\n'),
                          ),
                          trailing: IconButton(
                            tooltip: 'Fechar aviso',
                            icon: const Icon(Icons.close),
                            onPressed: () =>
                                setState(() => _episodeAlerts = const []),
                          ),
                          onTap: goToCalendar,
                        ),
                      ),
                    // Carrosséis: Continuar assistindo e Minha Lista
                    // SEMPRE os dois primeiros, nessa ordem (fixos em
                    // effectiveHomeRows, acima de esporte/adaptativa);
                    // o resto segue o gerenciador da tela inicial.
                    for (final row in _frozenRows)
                      switch (row) {
                        'simkl:history' when history.isNotEmpty => _Carousel(
                          title: 'Continuar assistindo',
                          rowKey: 'simkl:history',
                          items: history,
                          onTitleTap: () => goToLibrary(status: 'watching'),
                        ),
                        'simkl:library' when library.isNotEmpty => _Carousel(
                          title: 'Minha Lista',
                          rowKey: 'simkl:library',
                          items: library,
                          onTitleTap: goToLibrary,
                        ),
                        'simkl:anime' => _Carousel(
                          title: 'Em alta · Anime',
                          rowKey: 'simkl:anime',
                          items: trendingAnime,
                        ),
                        'simkl:movies' => _Carousel(
                          title: 'Em alta · Filmes',
                          rowKey: 'simkl:movies',
                          items: trendingMovies,
                        ),
                        'simkl:tv' => _Carousel(
                          title: 'Em alta · Séries',
                          rowKey: 'simkl:tv',
                          items: trendingTv,
                        ),
                        'simkl:calendar' => _Carousel(
                          title: 'Calendário · Anime da semana',
                          rowKey: 'simkl:calendar',
                          items: calendarAnime,
                          onTitleTap: goToCalendar,
                        ),
                        'tmdb:streaming' => const _StreamingRow(
                          key: ValueKey('row|tmdb:streaming'),
                        ),
                        'tmdb:popular-movies' => const _TmdbCatalogRow(
                          key: ValueKey('row|tmdb:popular-movies'),
                          rowKey: 'tmdb:popular-movies',
                          kind: 'movie',
                        ),
                        'tmdb:popular-tv' => const _TmdbCatalogRow(
                          key: ValueKey('row|tmdb:popular-tv'),
                          rowKey: 'tmdb:popular-tv',
                          kind: 'tv',
                        ),
                        _ when row.startsWith('ext:') => _ExtensionCatalogRow(
                          key: ValueKey('row|$row'),
                          rowKey: row.substring(4),
                        ),
                        _ => const SizedBox.shrink(),
                      },
                  ],
                );
              },
            ),
      ),
    );
  }
}

/// Carrosséis FIXOS da Home (Leandro, 17/12/2026): Continuar
/// assistindo e Minha Lista são sempre os dois primeiros, nessa
/// ordem, acima de esporte ao vivo e da ordenação adaptativa —
/// mesmo se o usuário reordenou ou removeu as fileiras no
/// gerenciador. Sem conteúdo, o carrossel simplesmente não
/// aparece (a ordem dos demais não muda).
const pinnedHomeRows = ['simkl:history', 'simkl:library'];

/// Fileiras da Home via TMDB (só com chave): streamings entra
/// sozinha; populares são opt-in no Adicionar catálogo e
/// deduplicam por sinônimo com as Em alta do Simkl/extensões.
const tmdbRowLabels = {
  'tmdb:streaming': 'TMDB · Serviços de streaming',
  'tmdb:popular-movies': 'TMDB · Populares Filmes',
  'tmdb:popular-tv': 'TMDB · Populares Séries',
};

const tmdbRowConcepts = {
  'tmdb:popular-movies': 'trending:movies',
  'tmdb:popular-tv': 'trending:tv',
};

/// Tipos que uma fileira oferece, p/ relevância treinada pelo
/// que a pessoa assiste: assistir muito anime sobe fileiras
/// de anime mesmo sem abrir por elas (idem filme/série/
/// esporte/ao vivo). Fixados e ordem manual continuam mandando
/// no desempate; aplica só ao sair/voltar (Home estática).
List<String> homeRowAffinityTypes(String row) {
  switch (row) {
    case 'simkl:anime' || 'simkl:calendar':
      return const ['anime'];
    case 'simkl:movies' || 'tmdb:popular-movies':
      return const ['movies'];
    case 'simkl:tv' || 'tmdb:popular-tv':
      return const ['tv'];
    case 'tmdb:streaming':
      return const ['movies', 'tv'];
  }
  if (row.startsWith('ext:')) {
    final parts = row.substring(4).split('|');
    if (parts.length == 3) {
      for (final addon in addonStore.enabled) {
        if (addon.manifest.id != parts[0]) continue;
        for (final catalog in addon.manifest.catalogs) {
          if (catalog.type != parts[1] || catalog.id != parts[2]) continue;
          if (isSportsCatalog(catalog)) return const ['sports', 'live'];
          if (isLiveCatalog(catalog)) return const ['live', 'sports'];
          final concept = catalogConcept(catalog);
          if (concept != null && concept.contains(':')) {
            return [concept.split(':').last];
          }
          return switch (catalog.type) {
            'movie' || 'movies' => const ['movies'],
            'anime' => const ['anime'],
            'series' || 'tv' || 'show' || 'shows' => const ['tv'],
            _ => const [],
          };
        }
      }
    }
  }
  return const [];
}

/// Relevância dinâmica combinada: abertura pela fileira +
/// afinidade com o que assiste (o tipo mais forte manda).
int homeRowDynamicRelevance(String row) {
  final byOpening = appSettings.homeRowRelevance(row);
  var byWatched = 0;
  for (final type in homeRowAffinityTypes(row)) {
    final t = appSettings.watchedTypeRelevance(type);
    if (t > byWatched) byWatched = t;
  }
  return byOpening + byWatched;
}

/// Tipo treinável de uma mídia assistida.
String watchedTypeOfItem(MediaItem item) {
  if (item.isLive) {
    final text = '${item.title} ${item.genres.join(' ')}'.toLowerCase();
    return text.contains('esporte') ||
            text.contains('futebol') ||
            text.contains('sport')
        ? 'sports'
        : 'live';
  }
  return switch (item.endpointType) {
    'anime' => 'anime',
    'movies' => 'movies',
    _ => 'tv',
  };
}

/// Fileiras efetivas da Home: as fixas no topo + as escolhidas
/// pelo usuário + catálogos de extensão automáticos
/// deduplicados por sinônimo (conceito já coberto por fileira
/// padrão do Simkl ou por outra extensão anterior é
/// descartado). Esporte primeiro entre as NÃO fixas, se o
/// usuário priorizou.
List<String> effectiveHomeRows() {
  // Fixas fora da lista ordenável: entram no fim, na frente de
  // tudo, na ordem de pinnedHomeRows.
  final rows = [
    for (final r in appSettings.homeRows)
      if (!pinnedHomeRows.contains(r) &&
          !appSettings.hiddenHomeRows.contains(r))
        r,
  ];
  // Carrossel de streamings: entra sozinho com chave TMDB,
  // sai pelo olho/gerenciador como qualquer fileira.
  if (tmdbAvailable &&
      !rows.contains('tmdb:streaming') &&
      !appSettings.hiddenHomeRows.contains('tmdb:streaming')) {
    rows.insert(0, 'tmdb:streaming');
  }
  if (appSettings.homeAutoExtensionRows) {
    final covered = <String>{
      // As fixas cobrem o conceito delas (ex.: catálogo
      // "continuar assistindo" de extensão não duplica o fixo).
      for (final r in [...pinnedHomeRows, ...rows])
        if (simklRowConcepts[r] != null) simklRowConcepts[r]!,
      for (final r in rows)
        if (tmdbRowConcepts[r] != null) tmdbRowConcepts[r]!,
    };
    // Conceitos das extensões já escolhidas manualmente também
    // cobrem (manual vence automático).
    for (final addon in addonStore.enabled) {
      for (final catalog in addon.manifest.catalogs) {
        final key =
            'ext:${AppSettings.catalogKey(addon.manifest.id, catalog.type, catalog.id)}';
        if (rows.contains(key)) {
          final concept = catalogConcept(catalog);
          if (concept != null) covered.add(concept);
        }
      }
    }
    for (final addon in addonStore.enabled) {
      for (final catalog in addon.manifest.catalogs) {
        if (catalogIsAddonStore(catalog)) continue;
        final key =
            'ext:${AppSettings.catalogKey(addon.manifest.id, catalog.type, catalog.id)}';
        if (rows.contains(key)) continue;
        if (appSettings.hiddenHomeRows.contains(key)) continue;
        final concept = catalogConcept(catalog);
        if (concept != null && covered.contains(concept)) continue;
        if (concept != null) covered.add(concept);
        rows.add(key);
      }
    }
  }
  // Ordenação adaptativa por uso (perfil): relevância em
  // degraus sobe a fileira aos poucos e a ordem manual
  // desempata (sort estável por índice). As fixas não estão
  // aqui: uso nenhum passa por cima delas.
  final indexed = rows.indexed.toList();
  indexed.sort((a, b) {
    final byRelevance = homeRowDynamicRelevance(b.$2)
        .compareTo(homeRowDynamicRelevance(a.$2));
    return byRelevance != 0 ? byRelevance : a.$1.compareTo(b.$1);
  });
  rows
    ..clear()
    ..addAll(indexed.map((e) => e.$2));
  if (appSettings.homeSportsFirst) {
    bool isSportsRow(String row) {
      if (!row.startsWith('ext:')) return false;
      final parts = row.substring(4).split('|');
      if (parts.length != 3) return false;
      for (final addon in addonStore.enabled) {
        if (addon.manifest.id != parts[0]) continue;
        for (final catalog in addon.manifest.catalogs) {
          if (catalog.type == parts[1] && catalog.id == parts[2]) {
            return isSportsCatalog(catalog) || isLiveCatalog(catalog);
          }
        }
      }
      return false;
    }

    final sports = rows.where(isSportsRow).toList();
    if (sports.isNotEmpty) {
      // Ao vivo primeiro; demais modalidades agrupadas por
      // modalidade (futebol junto, basquete junto...).
      String modalityOf(String row) {
        final parts = row.substring(4).split('|');
        return sportsModality(parts.join(' ')) ?? 'Esportes';
      }

      sports.sort((a, b) => modalityOf(a).compareTo(modalityOf(b)));
      rows.removeWhere(isSportsRow);
      // Primeiro entre as não fixas: as fixas continuam acima.
      rows.insertAll(0, sports);
    }
  }
  // Pins em qualquer posição (Leandro, 17/12/2026): pinada
  // fica onde foi fixada; livres (adaptativa/esporte/manual)
  // preenchem o resto. Continuar/Minha Lista são os pins
  // 1º/2º e nunca saem daí.
  return applyHomeRowPins(rows, appSettings.homeRowPins);
}

/// Aplica pins de posição sobre as fileiras livres já
/// ordenadas. Determinístico: pins ordenados por posição;
/// colisão resolve empurrando pra próxima vaga livre.
List<String> applyHomeRowPins(List<String> freeOrdered, Map<String, int> pins) {
  final all = [...pinnedHomeRows, ...freeOrdered];
  final pinned = <String, int>{
    'simkl:history': 0,
    'simkl:library': 1,
    for (final e in pins.entries)
      if (all.contains(e.key) && !pinnedHomeRows.contains(e.key))
        e.key: e.value,
  };
  final free = [
    for (final r in all)
      if (!pinned.containsKey(r)) r,
  ];
  final result = List<String?>.filled(all.length, null);
  final byPos = pinned.entries.toList()
    ..sort((a, b) => a.value.compareTo(b.value));
  for (final e in byPos) {
    var pos = e.value.clamp(0, result.length - 1);
    while (result[pos] != null && pos < result.length - 1) {
      pos++;
    }
    while (result[pos] != null && pos > 0) {
      pos--;
    }
    result[pos] = e.key;
  }
  var fi = 0;
  for (var i = 0; i < result.length; i++) {
    result[i] ??= free[fi++];
  }
  return result.cast<String>();
}

/// Mover carrossel na própria Home: troca com o vizinho na
/// ordem efetiva e persiste a ordem manual resultante.
void moveHomeRowInEffective(String row, int delta) {
  final eff = effectiveHomeRows();
  final i = eff.indexOf(row);
  final j = i + delta;
  if (i < 0 || j < 0 || j >= eff.length) return;
  // Continuar/Minha Lista não saem do topo.
  if (pinnedHomeRows.contains(row) || pinnedHomeRows.contains(eff[j])) {
    return;
  }
  final next = [...eff];
  next[i] = eff[j];
  next[j] = row;
  appSettings.setHomeRowsOrder(next);
  // Pinada movida: o pin acompanha a nova posição.
  if (appSettings.isHomeRowPinned(row)) {
    appSettings.setHomeRowPinned(row, true, next);
  }
}

/// Grade completa de um carrossel (OK no cabeçalho lateral).
class CarouselGridPage extends StatelessWidget {
  const CarouselGridPage({
    super.key,
    required this.title,
    required this.items,
    this.hideLibraryBadge = false,
  });
  final String title;
  final List<MediaItem> items;
  final bool hideLibraryBadge;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: items.isEmpty
        ? const Center(child: Text('Nada por aqui ainda.'))
        : PosterGrid(items: items, hideLibraryBadge: hideLibraryBadge),
  );
}

/// Menu do carrossel (opções no cabeçalho): ocultar, mover,
/// fixar/desfixar e abrir a grade — organizar na própria Home.
Future<void> showCarouselMenu(
  BuildContext context, {
  required String rowKey,
  required String title,
  required List<MediaItem> items,
  Offset? anchorPoint,
  Rect? anchor,
  VoidCallback? onOpenGrid,
}) async {
  final fixed = pinnedHomeRows.contains(rowKey);
  final pinned = appSettings.isHomeRowPinned(rowKey);
  final eff = effectiveHomeRows();
  final index = eff.indexOf(rowKey);
  final choice = await showAnchoredOptions<String>(
    context,
    anchor: anchor,
    anchorPoint: anchorPoint,
    options: [
      const AnchoredOption(
        value: 'grid',
        label: 'Abrir grade completa',
        icon: Icons.grid_view_outlined,
      ),
      if (!fixed) ...[
        AnchoredOption(
          value: 'pin',
          label: pinned
              ? 'Desfixar (volta a se organizar sozinho)'
              : 'Fixar nesta posição',
          icon: pinned ? Icons.push_pin : Icons.push_pin_outlined,
        ),
        if (index > 2)
          const AnchoredOption(
            value: 'up',
            label: 'Mover pra cima',
            icon: Icons.arrow_upward,
          ),
        if (index >= 0 && index < eff.length - 1)
          const AnchoredOption(
            value: 'down',
            label: 'Mover pra baixo',
            icon: Icons.arrow_downward,
          ),
        const AnchoredOption(
          value: 'hide',
          label: 'Ocultar este carrossel',
          icon: Icons.visibility_off_outlined,
        ),
      ],
    ],
  );
  if (!context.mounted || choice == null) return;
  switch (choice) {
    case 'grid':
      if (onOpenGrid != null) {
        onOpenGrid();
      } else {
        await Navigator.of(context).push(
          fadeSlideRoute(
            builder: (_) => CarouselGridPage(title: title, items: items),
          ),
        );
      }
    case 'pin':
      appSettings.setHomeRowPinned(rowKey, !pinned, effectiveHomeRows());
      homeRowsExplicitTick.value++;
    case 'up':
      moveHomeRowInEffective(rowKey, -1);
      homeRowsExplicitTick.value++;
    case 'down':
      moveHomeRowInEffective(rowKey, 1);
      homeRowsExplicitTick.value++;
    case 'hide':
      appSettings.hideHomeRow(rowKey);
      homeRowsExplicitTick.value++;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('"$title" ocultado da tela inicial.')),
      );
  }
}

class _HomeMessage extends StatelessWidget {
  const _HomeMessage({
    required this.icon,
    required this.text,
    this.detail,
    this.onRetry,
  });
  final IconData icon;
  final String text;

  /// Erro real, visível pra reportar (diagnóstico).
  final String? detail;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 40,
            color: Theme.of(context).colorScheme.onSurface
                .withValues(alpha: 0.38),
          ),
          const SizedBox(height: 12),
          Text(
            text,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurface
                  .withValues(alpha: 0.7),
            ),
          ),
          if (detail != null && detail!.isNotEmpty) ...[
            const SizedBox(height: 8),
            SelectableText(
              'Detalhe do erro: $detail',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurface
                    .withValues(alpha: 0.55),
              ),
            ),
            TextButton.icon(
              onPressed: () => Clipboard.setData(ClipboardData(text: detail!)),
              icon: const Icon(Icons.copy, size: 16),
              label: const Text('Copiar erro'),
            ),
          ],
          if (onRetry != null) ...[
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: onRetry,
              child: const Text('Tentar de novo'),
            ),
          ],
        ],
      ),
    ),
  );
}

/// Banner do topo da Home. Degradê suave de baixo pra cima
/// em qualquer largura (sem faixa preta): escurece aos
/// poucos desde o terço superior pra o título ficar legível
/// sobre a imagem, como no estreito.
/// Banner da Home rolável com timer (Leandro, 19/12/2026):
/// alterna os destaques Em alta e, sem conexão, os convites
/// Simkl/TMDB no mesmo molde. Arrastar troca na mão; modo
/// econômico não gira sozinho.
class HomeBannerCarousel extends StatefulWidget {
  const HomeBannerCarousel({super.key, required this.items});
  final List<MediaItem> items;
  @override
  State<HomeBannerCarousel> createState() => _HomeBannerCarouselState();
}

class _HomeBannerCarouselState extends State<HomeBannerCarousel> {
  final _controller = PageController();
  final _bannerNode = FocusNode(debugLabel: 'home-banner');
  Timer? _timer;
  int _page = 0;
  bool _focusInside = false;

  int get _count =>
      widget.items.length +
      (simklAuth.isLoggedIn ? 0 : 1) +
      (tmdbKeyNotifier.value.isEmpty ? 1 : 0);

  @override
  void initState() {
    super.initState();
    simklAuth.addListener(_restart);
    tmdbKeyNotifier.addListener(_restart);
    _restart();
  }

  void _restart() {
    _timer?.cancel();
    if (_count < 2 || appSettings.economicMode) return;
    _timer = Timer.periodic(const Duration(seconds: 6), (_) {
      // Não gira debaixo do foco/hover nem fora da Home.
      if (!mounted ||
          !_controller.hasClients ||
          _focusInside ||
          shellTabNotifier.value != 0) {
        return;
      }
      final next = (_page + 1) % _count;
      _controller.animateToPage(
        next,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    simklAuth.removeListener(_restart);
    tmdbKeyNotifier.removeListener(_restart);
    _controller.dispose();
    _bannerNode.dispose();
    super.dispose();
  }

  /// TV: o banner INTEIRO é uma parada de foco (Leandro,
  /// 21/12/2026), não os botões dentro dele. ←/→ troca o
  /// banner; no limite, sai pra navegação; ↑/↓ sai do banner
  /// (cima = navegação, baixo = primeira fileira); OK abre o
  /// título (ou a ação do convite Simkl/TMDB).
  KeyEventResult _onBannerKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    void goNav() {
      final index = shellTabNotifier.value.clamp(
        0,
        shellNavFocusNodes.length - 1,
      );
      final nav = shellNavFocusNodes[index];
      if (nav.context != null) nav.requestFocus();
    }

    if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight) {
      final next = _page + (key == LogicalKeyboardKey.arrowRight ? 1 : -1);
      if (next < 0 || next >= _count) {
        goNav();
      } else {
        _controller.animateToPage(
          next,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
        );
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      goNav();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      _bannerNode.focusInDirection(TraversalDirection.down);
      return KeyEventResult.handled;
    }
    final ok =
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.gameButtonA;
    if (ok && event is KeyDownEvent) {
      if (_page < widget.items.length) {
        Navigator.of(context).push(
          fadeSlideRoute(builder: (_) => DetailPage(item: widget.items[_page])),
        );
      } else if (!simklAuth.isLoggedIn && _page == widget.items.length) {
        if (!simklAuth.busy) loginSimkl(context);
      } else {
        Navigator.of(context).push(
          fadeSlideRoute(
            builder: (_) => const SettingsPage(initialCategory: 'Contas'),
          ),
        );
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final rawPages = <Widget>[
      for (final item in widget.items) HomeBanner(item: item),
      if (!simklAuth.isLoggedIn) const _PromoBanner.simkl(),
      if (tmdbKeyNotifier.value.isEmpty) const _PromoBanner.tmdb(),
    ];
    // Página vizinha fora da tela não é parada de foco.
    final pages = [
      for (var i = 0; i < rawPages.length; i++)
        ExcludeFocus(excluding: i != _page, child: rawPages[i]),
    ];
    if (pages.isEmpty) return const SizedBox.shrink();
    final wide = switch (appSettings.effectiveLayout) {
      LayoutMode.pc || LayoutMode.tv => true,
      LayoutMode.phone => false,
      LayoutMode.auto => MediaQuery.sizeOf(context).width >= 720,
    };
    final tv = appSettings.effectiveLayout == LayoutMode.tv;
    return Focus(
      canRequestFocus: false,
      onFocusChange: (f) => _focusInside = f,
      child: Column(
        children: [
          // O retângulo do banner é UM só: margem 12/12/12/4 e
          // altura 300/210 aqui, páginas sem margem própria na
          // TV, e o anel (TvFocusFrame) pintado colado nessas
          // bordas. Antes o anel era um AnimatedContainer com
          // margem 6 e raio 16 ao redor de um banner com margem
          // 12 e raio 14 — borda desalinhada do banner
          // (Leandro, 21/12/2026).
          Container(
            margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            height: wide ? 300 : 210,
            child: Focus(
              focusNode: tv ? _bannerNode : null,
              canRequestFocus: tv,
              onKeyEvent: tv ? _onBannerKey : null,
              child: TvFocusFrame(
                radius: 24,
                // Na TV os botões de dentro nem aparecem nem são
                // paradas: quem recebe o foco é o banner inteiro
                // e OK abre a página do conteúdo.
                child: ExcludeFocus(
                  excluding: tv,
                  child: PageView(
                    controller: _controller,
                    onPageChanged: (i) => setState(() => _page = i),
                    children: pages,
                  ),
                ),
              ),
            ),
          ),
          if (pages.length > 1)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < pages.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _page ? 18 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      color: i == _page
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.onSurfaceVariant
                                .withValues(alpha: 0.35),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Convite Simkl/TMDB no molde do banner Em alta.
class _PromoBanner extends StatelessWidget {
  const _PromoBanner.simkl() : simkl = true;
  const _PromoBanner.tmdb() : simkl = false;
  final bool simkl;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tv = appSettings.isTvLayout;
    final wide = switch (appSettings.effectiveLayout) {
      LayoutMode.pc || LayoutMode.tv => true,
      LayoutMode.phone => false,
      LayoutMode.auto => MediaQuery.sizeOf(context).width >= 720,
    };
    return Container(
      height: wide ? 300 : 210,
      // Na TV a margem é do carrossel (anel colado no banner).
      margin: tv ? EdgeInsets.zero : const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(appSettings.geoRadius(14)),
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: simkl
                      ? [const Color(0xFF123524), const Color(0xFF07130C)]
                      : [const Color(0xFF0B2A3F), const Color(0xFF04121D)],
                ),
              ),
            ),
            Positioned(
              right: 18,
              top: 18,
              child: Icon(
                simkl ? Icons.cloud_sync_outlined : Icons.movie_filter_outlined,
                size: wide ? 120 : 80,
                color: scheme.primary.withValues(alpha: 0.28),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 14,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    simkl ? 'Simkl' : 'TMDB',
                    style: TextStyle(
                      color: scheme.primary,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                  Text(
                    simkl
                        ? 'Sua lista salva na nuvem'
                        : 'Sinopses e elenco no seu idioma',
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    simkl
                        ? 'Sem conta, tudo fica salvo neste aparelho. '
                              'Conecte ao Simkl para sincronizar '
                              'histórico, lista e episódios entre '
                              'aparelhos.'
                        : 'Com a sua chave gratuita do TMDB, o '
                              'PotePlay busca sinopse, elenco, '
                              'títulos e imagens extras. Sem ela, o '
                              'catálogo do Simkl continua inteiro.',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                  // Na TV sem botão dentro do banner: OK no
                  // banner inteiro faz a ação do convite.
                  if (!tv) const SizedBox(height: 12),
                  if (!tv)
                    FilledButton.icon(
                      onPressed: simkl
                          ? (simklAuth.busy ? null : () => loginSimkl(context))
                          : () => Navigator.of(context).push(
                              fadeSlideRoute(
                                builder: (_) => const SettingsPage(
                                  initialCategory: 'Contas',
                                ),
                              ),
                            ),
                      icon: Icon(
                        simkl ? Icons.key_outlined : Icons.vpn_key_outlined,
                        size: 18,
                      ),
                      label: Text(
                        simkl
                            ? (simklAuth.busy ? 'Abrindo…' : 'Entrar no Simkl')
                            : 'Adicionar chave do TMDB',
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HomeBanner extends StatelessWidget {
  const HomeBanner({super.key, required this.item, this.imageProvider});
  final MediaItem item;

  /// Só pra teste visual; no app vem da rede.
  final ImageProvider? imageProvider;
  @override
  Widget build(BuildContext context) {
    final wide = switch (appSettings.effectiveLayout) {
      LayoutMode.pc || LayoutMode.tv => true,
      LayoutMode.phone => false,
      LayoutMode.auto => MediaQuery.sizeOf(context).width >= 720,
    };
    final tv = appSettings.isTvLayout;
    return Container(
      height: wide ? 300 : 210,
      // Na TV a margem é do carrossel (anel colado no banner).
      margin: tv ? EdgeInsets.zero : const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(appSettings.geoRadius(14)),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (imageProvider != null)
              Image(image: imageProvider!, fit: BoxFit.cover)
            else
              Image.network(
                item.fanartUrl!,
                fit: BoxFit.cover,
                // TV decodifica menor: banner 1600px em RAM numa
                // TCL de 1 GB pesa e atrasa a troca de foco.
                cacheWidth: appSettings.isTvLayout ? 960 : (wide ? 1280 : 960),
                errorBuilder: (_, _, _) => ColoredBox(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                ),
              ),
            // Degradê só na parte inferior (190/140px): cobrindo o
            // banner inteiro, no app real o shader clampava a
            // última cor a 80% da altura e virava faixa preta com
            // degrau (validado no print do app rodando).
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: wide ? 190 : 140,
              child: const DecoratedBox(
                key: ValueKey('home-banner-gradient'),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    // 3 paradas: transparente -> escuro no rodapé.
                    colors: [
                      Colors.transparent,
                      Color(0x40000000),
                      Color(0xE0000000),
                    ],
                    stops: [0, 0.55, 1],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 14,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Em alta',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                      shadows: const [
                        Shadow(color: Colors.black87, blurRadius: 6),
                      ],
                    ),
                  ),
                  Text(
                    displayTitleOf(item),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      shadows: [Shadow(color: Colors.black87, blurRadius: 8)],
                    ),
                  ),
                  Text(
                    [
                      if (item.year != null) '${item.year}',
                      item.typeLabel,
                      if (item.rating != null)
                        '★ ${item.rating!.toStringAsFixed(1)}',
                      ...item.genres.take(3),
                    ].join(' · '),
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      shadows: [Shadow(color: Colors.black87, blurRadius: 6)],
                    ),
                  ),
                  // Na TV sem Assistir/Detalhes dentro do
                  // banner: a seleção do controle basta e OK
                  // abre a página do conteúdo (não reproduz).
                  if (!tv) const SizedBox(height: 12),
                  if (!tv)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: () => Navigator.of(context).push(
                            fadeSlideRoute(
                              builder: (_) => DetailPage(item: item),
                            ),
                          ),
                          icon: const Icon(Icons.play_arrow, size: 18),
                          label: const Text('Assistir'),
                        ),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Colors.white70),
                          ),
                          onPressed: () => Navigator.of(context).push(
                            fadeSlideRoute(
                              builder: (_) => DetailPage(item: item),
                            ),
                          ),
                          child: const Text('Detalhes'),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ponta de carrossel: segurar ←/→ no primeiro/último item
/// para ali, sem vazar o foco pra fora da lista (elenco,
/// títulos alternativos, próxima seção). Vale pra todo
/// carrossel — episódios já tinham, recomendados/similares/
/// elenco/Home vazavam (Leandro, 16/12/2026). Descer/subir
/// continua sendo ↓/↑; Tab não é afetado.
class CarouselEndStop extends StatelessWidget {
  const CarouselEndStop({
    super.key,
    required this.isFirst,
    required this.isLast,
    required this.child,
    this.allowLeftExit = false,
    this.passLeft = false,
  });
  final bool isFirst;
  final bool isLast;
  final Widget child;

  /// Home: esquerda no primeiro card alcança a navegação
  /// (coluna lateral/cabeçalho) em vez de travar — a barra
  /// era inalcançável pelo controle (Leandro, 20/12/2026).
  final bool allowLeftExit;

  /// Esquerda no primeiro item passa pro vizinho (cabeçalho
  /// lateral da fileira), sem travar nem pular pra navegação.
  final bool passLeft;

  @override
  Widget build(BuildContext context) {
    if (!isFirst && !isLast) return child;
    return Focus(
      canRequestFocus: false,
      onKeyEvent: (node, event) {
        if (allowLeftExit &&
            isFirst &&
            (event is KeyDownEvent || event is KeyRepeatEvent) &&
            event.logicalKey == LogicalKeyboardKey.arrowLeft) {
          final index = shellTabNotifier.value.clamp(
            0,
            shellNavFocusNodes.length - 1,
          );
          final nav = shellNavFocusNodes[index];
          if (nav.context != null) {
            nav.requestFocus();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        }
        if (passLeft &&
            isFirst &&
            event.logicalKey == LogicalKeyboardKey.arrowLeft) {
          return KeyEventResult.ignored;
        }
        return _stopAtCarouselEnd(event, isFirst: isFirst, isLast: isLast);
      },
      child: child,
    );
  }
}

class _Carousel extends StatefulWidget {
  const _Carousel({
    required this.title,
    required this.items,
    this.onTitleTap,
    this.rowKey,
  });
  final String title;
  final List<MediaItem> items;
  final VoidCallback? onTitleTap;
  final String? rowKey;
  @override
  State<_Carousel> createState() => _CarouselState();
}

/// Cabeçalho lateral do carrossel (lógica estilo Tanix que o
/// Leandro mostrou, 17/12/2026 — sem copiar espaçamento):
/// coluna à esquerda com o nome da fileira; OK/clique abre a
/// grade completa; opções (segurar/botão direito/tecla de
/// opções) abre ocultar/mover/fixar. Descendo, o foco vai de
/// mídia pra mídia sem parar aqui; esquerda a partir do
/// primeiro card alcança o cabeçalho.
class CarouselSideHeader extends StatelessWidget {
  const CarouselSideHeader({
    super.key,
    required this.title,
    required this.count,
    required this.onOpen,
    this.onOptions,
    this.pinned = false,
  });
  final String title;
  final int count;
  final VoidCallback onOpen;
  final void Function(Offset? anchorPoint, Rect? anchor)? onOptions;
  final bool pinned;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Focus(
      canRequestFocus: false,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent && isOptionsKey(event.logicalKey)) {
          onOptions?.call(null, anchorRectOf(context));
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: FocusBorderInkWell(
        key: const ValueKey('carousel-side-header'),
        onTap: onOpen,
        onLongPress: onOptions == null
            ? null
            : () => onOptions!(null, anchorRectOf(context)),
        onSecondaryTapDown: onOptions == null
            ? null
            : (d) => onOptions!(d.globalPosition, null),
        child: Container(
          width: 148,
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
          alignment: Alignment.centerLeft,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        height: 1.15,
                      ),
                    ),
                  ),
                  if (pinned)
                    Icon(Icons.push_pin, size: 14, color: scheme.primary),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$count itens',
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  Icon(
                    Icons.chevron_right,
                    size: 16,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CarouselState extends State<_Carousel> {
  final _controller = ScrollController();
  bool _canLeft = false;
  bool _canRight = false;

  /// Quantidade específica por fileira na Home (Leandro,
  /// 18/12/2026): rolou até o fim, card "Ver tudo" abre a
  /// grade completa — nada de carrossel infinito na Home.
  static const homeRowLimit = 20;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_updateArrows);
  }

  void _updateArrows() {
    if (!_controller.hasClients) return;
    final pos = _controller.position;
    final left = pos.pixels > 4;
    final right = pos.pixels < pos.maxScrollExtent - 4;
    if (left != _canLeft || right != _canRight) {
      setState(() {
        _canLeft = left;
        _canRight = right;
      });
    }
  }

  void _scroll(double delta) {
    final target = (_controller.offset + delta).clamp(
      0.0,
      _controller.position.maxScrollExtent,
    );
    if (appSettings.effectiveSmoothScroll) {
      _controller.animateTo(
        target,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
      );
    } else {
      _controller.jumpTo(target);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _openGrid() {
    final row = widget.rowKey;
    if (row != null) {
      appSettings.recordHomeRowUse(
        row,
        points: AppSettings.relevanceGridPoints,
      );
    }
    Navigator.of(context).push(
      fadeSlideRoute(
        builder: (_) => CarouselGridPage(
          title: widget.title,
          items: widget.items,
          hideLibraryBadge:
              widget.rowKey == 'simkl:history' ||
              widget.rowKey == 'simkl:library',
        ),
      ),
    );
  }

  void _openMenu([Offset? anchorPoint, Rect? anchor]) {
    final row = widget.rowKey;
    if (row == null) return;
    showCarouselMenu(
      context,
      rowKey: row,
      title: widget.title,
      items: widget.items,
      anchorPoint: anchorPoint,
      anchor: anchor,
    );
  }

  /// Card "Ver tudo" no fim da fileira, mesmo tamanho do card.
  Widget _seeAllCard(double cardW) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: cardW,
      child: Padding(
        padding: const EdgeInsets.only(right: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 2 / 3,
              child: Material(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(appSettings.geoRadius(10)),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: const ValueKey('carousel-see-all'),
                  focusColor: Colors.transparent,
                  hoverColor: scheme.primary.withValues(alpha: 0.12),
                  onTap: widget.onTitleTap ?? _openGrid,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.grid_view_outlined,
                        size: 32,
                        color: scheme.primary,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Ver tudo',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        '${profileVisibleItems(widget.items).length} itens',
                        style: Theme.of(context).textTheme.labelSmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = profileVisibleItems(widget.items);
    if (items.isEmpty) return const SizedBox.shrink();
    final wide = switch (appSettings.effectiveLayout) {
      LayoutMode.pc || LayoutMode.tv => true,
      LayoutMode.phone => false,
      LayoutMode.auto => MediaQuery.sizeOf(context).width >= 720,
    };
    final tvLayout = appSettings.effectiveLayout == LayoutMode.tv;
    // TV: 3 capas inteiras + metade da quarta na área útil
    // (desconta navegação/cabeçalho lateral e margens).
    final size = MediaQuery.sizeOf(context);
    final cardW = tvLayout
        ? (() {
            final byCols =
                (size.width - (appSettings.homeSideHeader ? 300 : 140)) /
                appSettings.posterColumnsTv;
            final byRows = (size.height / appSettings.posterRowsTv - 96) / 1.5;
            return byCols < byRows ? byCols : byRows;
          })().clamp(120.0, 380.0)
        : (wide
              ? 150.0
              : (size.width / appSettings.posterColumnsPhone).clamp(
                  82.0,
                  190.0,
                ));
    final sideHeader = wide && appSettings.homeSideHeader;
    // Setas de rolagem são auxílio de mouse (PC): TV usa
    // D-pad, celular usa o dedo — seta lá só viraria parada
    // de foco ou poluição.
    final pcMode = switch (appSettings.effectiveLayout) {
      LayoutMode.pc => true,
      LayoutMode.auto => MediaQuery.sizeOf(context).width >= 720,
      LayoutMode.tv || LayoutMode.phone => false,
    };
    final shown = items.length > homeRowLimit ? homeRowLimit : items.length;
    final hasMore = items.length > homeRowLimit;
    final list = Stack(
      children: [
        SizedBox(
          height: posterCardHeight(
            cardW,
            CardImageFormat.poster,
            compact: appSettings.compactCard,
          ),
          child: ListView.builder(
            controller: _controller,
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: sideHeader ? 4 : 12),
            itemCount: shown + (hasMore ? 1 : 0),
            itemBuilder: (context, i) => CarouselEndStop(
              // Com cabeçalho lateral, esquerda no primeiro
              // card alcança o cabeçalho; sem ele, alcança a
              // navegação do Shell (allowLeftExit).
              allowLeftExit: !sideHeader,
              passLeft: sideHeader,
              isFirst: i == 0,
              isLast: i == shown + (hasMore ? 1 : 0) - 1,
              child: i >= shown
                  ? _seeAllCard(cardW)
                  : Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: PosterCard(
                        adaptiveWidth: cardW,
                        hideLibraryBadge:
                            widget.rowKey == 'simkl:history' ||
                            widget.rowKey == 'simkl:library',
                        item: items[i],
                        onOpen: widget.rowKey == null
                            ? null
                            : () =>
                                  appSettings.recordHomeRowUse(widget.rowKey!),
                      ),
                    ),
            ),
          ),
        ),
        // Setas visíveis no PC quando há pra onde rolar:
        // esquerda some no início, direita some no fim
        // (onde mora o card "Ver tudo").
        if (pcMode && _canLeft)
          Positioned(
            left: 4,
            top: 0,
            bottom: 0,
            child: Center(
              child: ExcludeFocus(
                child: IconButton.filledTonal(
                  tooltip: 'Voltar',
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => _scroll(-cardW * 4),
                ),
              ),
            ),
          ),
        if (pcMode && _canRight)
          Positioned(
            right: 4,
            top: 0,
            bottom: 0,
            child: Center(
              child: ExcludeFocus(
                child: IconButton.filledTonal(
                  tooltip: 'Avançar',
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => _scroll(cardW * 4),
                ),
              ),
            ),
          ),
      ],
    );
    if (sideHeader) {
      return Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            CarouselSideHeader(
              title: widget.title,
              count: items.length,
              pinned:
                  widget.rowKey != null &&
                  appSettings.isHomeRowPinned(widget.rowKey!),
              onOpen: widget.onTitleTap ?? _openGrid,
              onOptions: widget.rowKey == null ? null : _openMenu,
            ),
            Expanded(child: list),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 18, 12, 8),
          child: FocusBorderInkWell(
            onTap: widget.onTitleTap ?? _openGrid,
            onLongPress: widget.rowKey == null
                ? null
                : () => _openMenu(null, anchorRectOf(context)),
            onSecondaryTapDown: widget.rowKey == null
                ? null
                : (d) => _openMenu(d.globalPosition),
            radius: 6,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Icon(Icons.chevron_right, size: 18),
              ],
            ),
          ),
        ),
        list,
      ],
    );
  }
}

/// Lista de títulos de uma referência TMDB (estúdio, coleção,
/// palavra-chave ou emissora). Tocar abre o Detalhe normal.
class TmdbRefPage extends StatefulWidget {
  const TmdbRefPage({super.key, required this.kind, required this.ref});
  final String kind; // companies | collections | keywords | networks
  final TmdbRef ref;
  @override
  State<TmdbRefPage> createState() => _TmdbRefPageState();
}

class _TmdbRefPageState extends State<TmdbRefPage> {
  List<PersonCredit>? _titles;
  String? _error;
  TitleListFilters _filters = const TitleListFilters();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!tmdbAvailable) {
      setState(
        () => _error =
            'Esta lista vem do TMDB e precisa da sua chave em '
            'Configurações → Contas → Conta TMDB.',
      );
      return;
    }
    try {
      final titles = await TmdbApi(
        tmdbKeyNotifier.value.trim(),
      ).titlesForRef(widget.kind, widget.ref.id, language: titleTmdbLanguage);
      if (mounted) setState(() => _titles = titles);
    } catch (e) {
      if (mounted) setState(() => _error = 'Não deu para carregar: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _titles == null
        ? null
        : applyTitleListFilters([
            for (final c in _titles!)
              MediaItem(
                title: c.title,
                year: c.year,
                endpointType: c.mediaType == 'tv' ? 'tv' : 'movies',
                rating: c.rating,
                externalPosterUrl: c.posterUrl,
                ids: {'tmdb': '${c.tmdbId}'},
                sources: const ['tmdb'],
              ),
          ], _filters);
    return Scaffold(
      appBar: AppBar(title: Text(widget.ref.name)),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ContentPageHeader(
            identity: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SmartLogo(
                  url: widget.ref.imageUrl,
                  width: 64,
                  height: 64,
                  radius: appSettings.geoRadius(12),
                  padding: 6,
                  fallback: const Icon(Icons.tv_outlined, size: 40),
                ),
                const SizedBox(width: 16),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.ref.name,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      widget.kind == 'networks'
                          ? 'Emissora / serviço'
                          : 'Catálogo',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ],
            ),
            filters: _filters,
            onChanged: (f) => setState(() => _filters = f),
            counterText: items == null ? null : '${items.length} títulos',
          ),
          Expanded(
            child: _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(_error!, textAlign: TextAlign.center),
                    ),
                  )
                : items == null
                ? const Center(child: CircularProgressIndicator())
                : items.isEmpty
                ? const Center(child: Text('Nenhum título com esses filtros.'))
                : PosterGrid(items: items),
          ),
        ],
      ),
    );
  }
}

/// Lista personalizada do Simkl aberta pelo link/ID colado
/// na busca de Listas (a API não tem busca global de listas
/// e só entrega pra PRO/VIP — ver SimklCustomList).
class SimklListPage extends StatefulWidget {
  const SimklListPage({super.key, required this.ref, this.initial});
  final TmdbRef ref;
  final SimklCustomList? initial;
  @override
  State<SimklListPage> createState() => _SimklListPageState();
}

class _SimklListPageState extends State<SimklListPage> {
  SimklCustomList? _list;
  List<MediaItem> _items = const [];
  int _page = 1;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _list = widget.initial;
    _items = widget.initial?.items ?? const [];
    if (_list == null) _load();
  }

  Future<void> _load() async {
    try {
      final list = await api.customList(widget.ref.id);
      if (mounted) {
        setState(() {
          _list = list;
          _items = list.items;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  bool get _hasMore => _list != null && _page < _list!.totalPages;

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final next = await api.customList(widget.ref.id, page: _page + 1);
      if (mounted) {
        setState(() {
          _page++;
          _items = [..._items, ...next.items];
        });
      }
    } catch (_) {
      // Botão continua lá pra tentar de novo.
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    return Scaffold(
      appBar: AppBar(title: Text(list?.name ?? widget.ref.name)),
      body: _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_error!, textAlign: TextAlign.center),
              ),
            )
          : list == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Text(
                    'Lista do Simkl'
                    '${list.itemCount != null ? ' · ${list.itemCount} títulos' : ''}'
                    '${list.description != null && list.description!.isNotEmpty ? '\n${list.description}' : ''}',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
                Expanded(
                  child: _items.isEmpty
                      ? const Center(child: Text('Lista vazia.'))
                      : PosterGrid(
                          items: _items,
                          onNearEnd: _hasMore ? _loadMore : null,
                          footer: _hasMore
                              ? Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: FilledButton.tonal(
                                    onPressed: _loadingMore ? null : _loadMore,
                                    child: Text(
                                      _loadingMore
                                          ? 'Carregando…'
                                          : 'Carregar mais',
                                    ),
                                  ),
                                )
                              : null,
                        ),
                ),
              ],
            ),
    );
  }
}

/// Listas públicas de um usuário da AniList (sem login):
/// personalizadas primeiro, depois as de status. Perfil
/// privado volta aviso honesto.
class AniListUserListsPage extends StatefulWidget {
  const AniListUserListsPage({super.key, required this.user});
  final AniListUserRef user;
  @override
  State<AniListUserListsPage> createState() => _AniListUserListsPageState();
}

class _AniListUserListsPageState extends State<AniListUserListsPage> {
  List<AniListUserList>? _lists;
  int _selected = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final lists = await AniListApi().userLists(widget.user.name);
      if (mounted) setState(() => _lists = lists);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final lists = _lists;
    return Scaffold(
      appBar: AppBar(title: Text(widget.user.name)),
      body: _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_error!, textAlign: TextAlign.center),
              ),
            )
          : lists == null
          ? const Center(child: CircularProgressIndicator())
          : lists.isEmpty
          ? const Center(
              child: Text('Esse usuário não tem listas públicas de anime.'),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Text(
                    'Listas públicas da AniList (não oficial)',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      for (var i = 0; i < lists.length; i++) ...[
                        if (i > 0) const SizedBox(width: 8),
                        ChoiceChip(
                          label: Text(
                            '${lists[i].name} · ${lists[i].items.length}',
                          ),
                          selected: _selected == i,
                          onSelected: (_) => setState(() => _selected = i),
                        ),
                      ],
                    ],
                  ),
                ),
                Expanded(
                  child: lists[_selected].items.isEmpty
                      ? const Center(child: Text('Lista vazia.'))
                      : PosterGrid(items: lists[_selected].items),
                ),
              ],
            ),
    );
  }
}

/// Lista pública do Trakt aberta da busca de Listas.
class TraktListPage extends StatefulWidget {
  const TraktListPage({super.key, required this.list});
  final TraktListRef list;
  @override
  State<TraktListPage> createState() => _TraktListPageState();
}

class _TraktListPageState extends State<TraktListPage> {
  List<MediaItem> _items = const [];
  int _page = 1;
  bool _hasMore = false;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  TraktApi get _api => TraktApi(effectiveTraktClientId);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await _api.listItems(widget.list.id);
      if (mounted) {
        setState(() {
          _items = r.items;
          _hasMore = r.hasMore;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final r = await _api.listItems(widget.list.id, page: _page + 1);
      if (mounted) {
        setState(() {
          _page++;
          _items = [..._items, ...r.items];
          _hasMore = r.hasMore;
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = widget.list;
    return Scaffold(
      appBar: AppBar(title: Text(list.name)),
      body: _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_error!, textAlign: TextAlign.center),
              ),
            )
          : _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Text(
                    'Lista pública do Trakt'
                    '${list.userName != null ? ' · de ${list.userName}' : ''}'
                    '${list.itemCount != null ? ' · ${list.itemCount} títulos' : ''}'
                    '${list.description != null ? '\n${list.description}' : ''}',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
                Expanded(
                  child: _items.isEmpty
                      ? const Center(child: Text('Lista vazia.'))
                      : PosterGrid(
                          items: _items,
                          onNearEnd: _hasMore ? _loadMore : null,
                          footer: _hasMore
                              ? Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: FilledButton.tonal(
                                    onPressed: _loadingMore ? null : _loadMore,
                                    child: Text(
                                      _loadingMore
                                          ? 'Carregando…'
                                          : 'Carregar mais',
                                    ),
                                  ),
                                )
                              : null,
                        ),
                ),
              ],
            ),
    );
  }
}

/// Filtros básicos das páginas de ator e de serviço de
/// streaming (Leandro, 18/12/2026): tipo, ordenação e
/// localização, no espaço vazio do cabeçalho.
enum TitleKindFilter { all, movies, series, anime }

enum TitleSortFilter { popularity, release, rating }

class TitleListFilters {
  const TitleListFilters({
    this.kind = TitleKindFilter.all,
    this.sort = TitleSortFilter.popularity,
    this.localizedOnly = false,
    this.query = '',
    this.minYear,
    this.maxYear,
    this.minRating,
    this.status = 'all',
    this.showStatus = false,
  });
  final TitleKindFilter kind;
  final TitleSortFilter sort;
  final bool localizedOnly;

  /// Busca dentro da página + filtro preciso de data/nota
  /// (Leandro, 19/12/2026: redescobrir obra esquecida na
  /// Crunchyroll, obras recentes de um ator).
  final String query;
  final int? minYear;
  final int? maxYear;
  final double? minRating;

  /// Status da Minha Lista ('all' = Todos) e se o painel
  /// mostra a seção Status (só Minha Lista usa).
  final String status;
  final bool showStatus;

  /// Quantos filtros fora do padrão (badge do botão Filtros;
  /// busca não conta, ela já está visível no campo).
  int get activeCount =>
      (kind != TitleKindFilter.all ? 1 : 0) +
      (sort != TitleSortFilter.popularity ? 1 : 0) +
      (localizedOnly ? 1 : 0) +
      (minYear != null || maxYear != null ? 1 : 0) +
      (minRating != null ? 1 : 0) +
      (status != 'all' ? 1 : 0);

  TitleListFilters copyWith({
    TitleKindFilter? kind,
    TitleSortFilter? sort,
    bool? localizedOnly,
    String? query,
    int? minYear,
    bool clearMinYear = false,
    int? maxYear,
    bool clearMaxYear = false,
    double? minRating,
    bool clearMinRating = false,
    String? status,
    bool? showStatus,
  }) => TitleListFilters(
    kind: kind ?? this.kind,
    sort: sort ?? this.sort,
    localizedOnly: localizedOnly ?? this.localizedOnly,
    query: query ?? this.query,
    minYear: clearMinYear ? null : (minYear ?? this.minYear),
    maxYear: clearMaxYear ? null : (maxYear ?? this.maxYear),
    minRating: clearMinRating ? null : (minRating ?? this.minRating),
    status: status ?? this.status,
    showStatus: showStatus ?? this.showStatus,
  );
}

/// Título localizado de verdade: nome exibido diferente do
/// original (pista de localização, nunca promessa de dublagem).
bool hasLocalizedTitle(MediaItem item) {
  final loc = (item.localizedTitle ?? item.title).trim().toLowerCase();
  final orig = (item.enTitle ?? '').trim().toLowerCase();
  return orig.isNotEmpty && loc != orig;
}

List<MediaItem> applyTitleListFilters(
  List<MediaItem> items,
  TitleListFilters f,
) {
  final q = f.query.trim().toLowerCase();
  var out = items.where((i) {
    final kindOk = switch (f.kind) {
      TitleKindFilter.all => true,
      TitleKindFilter.movies => i.endpointType == 'movies',
      TitleKindFilter.series => i.endpointType == 'tv',
      TitleKindFilter.anime => i.endpointType == 'anime',
    };
    final statusOk = f.status == 'all' || i.status == f.status;
    final queryOk = q.isEmpty || librarySearchMatches(i, f.query);
    final yearOk =
        (f.minYear == null || (i.year ?? 0) >= f.minYear!) &&
        (f.maxYear == null || (i.year ?? 9999) <= f.maxYear!);
    final ratingOk = f.minRating == null || (i.rating ?? 0) >= f.minRating!;
    return kindOk &&
        statusOk &&
        queryOk &&
        yearOk &&
        ratingOk &&
        (!f.localizedOnly || hasLocalizedTitle(i));
  }).toList();
  switch (f.sort) {
    case TitleSortFilter.popularity:
      break; // ordem da fonte já é popularidade/relevância
    case TitleSortFilter.release:
      out.sort((a, b) {
        final byYear = (b.year ?? 0).compareTo(a.year ?? 0);
        return byYear != 0 ? byYear : (b.rating ?? 0).compareTo(a.rating ?? 0);
      });
    case TitleSortFilter.rating:
      out.sort((a, b) => (b.rating ?? 0).compareTo(a.rating ?? 0));
  }
  return out;
}

/// MODELO: PaginaDeConteudo — ator, streaming, emissora,
/// estúdio, coleção e palavra-chave são o MESMO modelo
/// ([ContentPageHeader] + [TitleListFiltersBar] + grade).
/// Mexer aqui vale pra todos os usos; página nova desse tipo
/// entra neste modelo, nunca nasce layout próprio (Leandro,
/// 19/12/2026).
///
/// Barra do modelo: busca + UM botão Filtros numa linha só.
/// Os filtros moram em janela pop-up flutuante igual ao
/// Descobrir — antes os botões quebravam pra segunda linha
/// desalinhados (print do Leandro, 19/12/2026).
class TitleListFiltersBar extends StatelessWidget {
  const TitleListFiltersBar({
    super.key,
    required this.filters,
    required this.onChanged,
    this.searchHint = 'Buscar nesta página',
  });
  final TitleListFilters filters;
  final ValueChanged<TitleListFilters> onChanged;
  final String searchHint;

  Future<void> _openFilters(BuildContext context) async {
    final applied = await showCenteredFloating<TitleListFilters>(
      context,
      maxWidth: 520,
      builder: (_) => _TitleListFiltersPanel(initial: filters),
    );
    if (applied != null) onChanged(applied);
  }

  @override
  Widget build(BuildContext context) {
    final active = filters.activeCount;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 280),
            child: TvTextField(
              key: const ValueKey('content-page-search'),
              decoration: InputDecoration(
                isDense: true,
                prefixIcon: const Icon(Icons.search, size: 18),
                hintText: searchHint,
                border: const OutlineInputBorder(),
              ),
              onChanged: (v) => onChanged(filters.copyWith(query: v)),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Badge(
          isLabelVisible: active > 0,
          label: Text('$active'),
          child: OutlinedButton.icon(
            key: const ValueKey('content-page-filters'),
            onPressed: () => _openFilters(context),
            icon: const Icon(Icons.tune_outlined, size: 18),
            label: const Text('Filtros'),
          ),
        ),
      ],
    );
  }
}

/// Painel de filtros do modelo PaginaDeConteudo: rascunho +
/// Aplicar/Limpar, igual ao Descobrir. Fechar sem aplicar
/// descarta.
class _TitleListFiltersPanel extends StatefulWidget {
  const _TitleListFiltersPanel({required this.initial});
  final TitleListFilters initial;
  @override
  State<_TitleListFiltersPanel> createState() => _TitleListFiltersPanelState();
}

class _TitleListFiltersPanelState extends State<_TitleListFiltersPanel> {
  late TitleListFilters _draft = widget.initial;

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 8),
    child: Text(
      text,
      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
    ),
  );

  Widget _chip(String label, bool selected, VoidCallback onTap) => TvFocusFrame(
    exactRadius: appSettings.geometry.radii.chip,
    child: ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      selected: selected,
      visualDensity: VisualDensity.compact,
      showCheckmark: false,
      onSelected: (_) => setState(onTap),
    ),
  );

  @override
  Widget build(BuildContext context) {
    // Cabeçalho e rodapé fixos, só as seções rolam: Aplicar
    // nunca fica fora da tela em janela baixa (19/12/2026).
    return Padding(
      // Respiro interno acompanha o raio da janela (24):
      // Tipo/Sem/Aplicar não encostam na curva do canto.
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Filtros',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
              IconButton(
                tooltip: 'Fechar',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close, size: 18),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _label('Tipo'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _chip(
                        'Tudo',
                        _draft.kind == TitleKindFilter.all,
                        () =>
                            _draft = _draft.copyWith(kind: TitleKindFilter.all),
                      ),
                      _chip(
                        'Filmes',
                        _draft.kind == TitleKindFilter.movies,
                        () => _draft = _draft.copyWith(
                          kind: TitleKindFilter.movies,
                        ),
                      ),
                      _chip(
                        'Séries',
                        _draft.kind == TitleKindFilter.series,
                        () => _draft = _draft.copyWith(
                          kind: TitleKindFilter.series,
                        ),
                      ),
                      _chip(
                        'Anime',
                        _draft.kind == TitleKindFilter.anime,
                        () => _draft = _draft.copyWith(
                          kind: TitleKindFilter.anime,
                        ),
                      ),
                    ],
                  ),
                  if (_draft.showStatus) ...[
                    _label('Status'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final st in const [
                          ('all', 'Todos'),
                          ('watching', 'Assistindo'),
                          ('plantowatch', 'Quero assistir'),
                          ('completed', 'Assistido'),
                          ('hold', 'Em pausa'),
                          ('dropped', 'Abandonado'),
                        ])
                          _chip(
                            st.$2,
                            _draft.status == st.$1,
                            () => _draft = _draft.copyWith(status: st.$1),
                          ),
                      ],
                    ),
                  ],
                  _label('Organizar'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _chip(
                        'Populares',
                        _draft.sort == TitleSortFilter.popularity,
                        () => _draft = _draft.copyWith(
                          sort: TitleSortFilter.popularity,
                        ),
                      ),
                      _chip(
                        'Lançamento',
                        _draft.sort == TitleSortFilter.release,
                        () => _draft = _draft.copyWith(
                          sort: TitleSortFilter.release,
                        ),
                      ),
                      _chip(
                        'Nota',
                        _draft.sort == TitleSortFilter.rating,
                        () => _draft = _draft.copyWith(
                          sort: TitleSortFilter.rating,
                        ),
                      ),
                    ],
                  ),
                  _label('Ano'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _chip(
                        'Qualquer ano',
                        _draft.minYear == null && _draft.maxYear == null,
                        () => _draft = _draft.copyWith(
                          clearMinYear: true,
                          clearMaxYear: true,
                        ),
                      ),
                      for (final y in [2020, 2010, 2000, 1990, 1980])
                        _chip(
                          '$y+',
                          _draft.minYear == y,
                          () => _draft = _draft.copyWith(
                            minYear: y,
                            clearMaxYear: true,
                          ),
                        ),
                      _chip(
                        'Antes de 1980',
                        _draft.maxYear == 1979,
                        () => _draft = _draft.copyWith(
                          clearMinYear: true,
                          maxYear: 1979,
                        ),
                      ),
                    ],
                  ),
                  _label('Nota mínima'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _chip(
                        'Qualquer nota',
                        _draft.minRating == null,
                        () => _draft = _draft.copyWith(clearMinRating: true),
                      ),
                      for (final r in [6, 7, 8, 9])
                        _chip(
                          'Nota $r+',
                          _draft.minRating == r.toDouble(),
                          () =>
                              _draft = _draft.copyWith(minRating: r.toDouble()),
                        ),
                    ],
                  ),
                  _label('Localização'),
                  Wrap(
                    spacing: 8,
                    children: [
                      _chip(
                        'Localizado',
                        _draft.localizedOnly,
                        () => _draft = _draft.copyWith(
                          localizedOnly: !_draft.localizedOnly,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Flexible(
                child: Text(
                  _draft.activeCount == 0
                      ? 'Sem filtro ativo'
                      : '${_draft.activeCount} filtro(s) ativo(s)',
                  style: const TextStyle(fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () => setState(
                  () => _draft = TitleListFilters(
                    query: _draft.query,
                    showStatus: _draft.showStatus,
                  ),
                ),
                child: const Text('Limpar'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(_draft),
                child: const Text('Aplicar filtros'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// MODELO PaginaDeConteudo, cabeçalho: identidade (ícone/foto + nome +
/// subtítulo) e, na mesma linha quando cabe, a barra de
/// busca/filtros; contadores só-texto à direita.
class ContentPageHeader extends StatelessWidget {
  const ContentPageHeader({
    super.key,
    required this.identity,
    required this.filters,
    required this.onChanged,
    this.counterText,
    this.trailing,
    this.searchHint = 'Buscar nesta página',
  });
  final Widget identity;
  final TitleListFilters filters;
  final ValueChanged<TitleListFilters> onChanged;
  final String? counterText;
  final Widget? trailing;
  final String searchHint;

  @override
  Widget build(BuildContext context) {
    final bar = TitleListFiltersBar(
      filters: filters,
      onChanged: onChanged,
      searchHint: searchHint,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: LayoutBuilder(
        builder: (context, c) {
          if (c.maxWidth < 760) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: identity),
                    if (counterText != null && c.maxWidth >= 560)
                      Flexible(
                        child: Text(
                          counterText!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ?trailing,
                  ],
                ),
                if (counterText != null && c.maxWidth < 560)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      counterText!,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                const SizedBox(height: 12),
                bar,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Flexible(child: identity),
              const SizedBox(width: 16),
              Expanded(child: bar),
              if (counterText != null) ...[
                const SizedBox(width: 16),
                Text(
                  counterText!,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              ?trailing,
            ],
          );
        },
      ),
    );
  }
}

/// Página de um serviço de streaming, no molde da página do
/// ator: ícone no topo esquerdo, nome e filtros básicos no
/// espaço vazio do cabeçalho. Títulos vêm do TMDB
/// (with_watch_providers, região BR); abrir um título resolve
/// no Simkl como sempre.
class ProviderPage extends StatefulWidget {
  const ProviderPage({super.key, required this.provider});
  final WatchProviderInfo provider;
  @override
  State<ProviderPage> createState() => _ProviderPageState();
}

class _ProviderPageState extends State<ProviderPage> {
  List<MediaItem>? _items;
  String? _error;
  TitleListFilters _filters = const TitleListFilters();
  bool _loadingMore = false;
  int _page = 0;
  int _totalPages = 1;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({bool reset = false}) async {
    final providerId = widget.provider.providerId;
    if (!tmdbAvailable || providerId == null) {
      setState(
        () => _error =
            'A página do serviço vem do TMDB e precisa da sua '
            'chave em Configurações → Contas → Conta TMDB. Sem '
            'chave, a rede/plataforma do Simkl continua no '
            'Detalhe de cada mídia.',
      );
      return;
    }
    if (reset) {
      _page = 0;
      _items = null;
    }
    setState(() => _loadingMore = true);
    try {
      final sort = _filters.sort == TitleSortFilter.release
          ? 'release'
          : 'popularity';
      final next = _page + 1;
      final r = await TmdbApi(tmdbKeyNotifier.value.trim()).providerTitles(
        providerId,
        kind: 'all',
        sort: sort,
        page: next,
        language: titleTmdbLanguage,
      );
      if (!mounted) return;
      final fresh = r.titles.map(mediaItemOfTmdbTitle).toList();
      unawaited(localBase.remember(fresh));
      setState(() {
        _page = next;
        _totalPages = r.totalPages;
        final merged = reset ? fresh : [...?_items, ...fresh];
        final seen = <String>{};
        _items = [
          for (final i in merged)
            if (seen.add('${i.endpointType}|${i.tmdbId}')) i,
        ];
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'Não deu para carregar: $e');
    }
    if (mounted) setState(() => _loadingMore = false);
  }

  Widget _favoriteStar() => ListenableBuilder(
    listenable: appSettings,
    builder: (context, _) {
      final id = widget.provider.providerId;
      final fav = appSettings.isFavoriteProvider(id);
      return IconButton(
        key: const ValueKey('provider-favorite-star'),
        tooltip: fav ? 'Desfavoritar' : 'Favoritar',
        icon: Icon(fav ? Icons.star : Icons.star_border, size: 28),
        color: fav ? Theme.of(context).colorScheme.primary : null,
        onPressed: id == null
            ? null
            : () => appSettings.setFavoriteProvider(id, !fav),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final provider = widget.provider;
    final filtered = _items == null
        ? null
        : applyTitleListFilters(_items!, _filters);
    return Scaffold(
      appBar: AppBar(title: Text(provider.name)),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ContentPageHeader(
            identity: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SmartLogo(
                  url: provider.logoUrl,
                  width: 64,
                  height: 64,
                  radius: appSettings.geoRadius(12),
                  padding: 6,
                  fallback: const Icon(Icons.tv_outlined, size: 40),
                ),
                const SizedBox(width: 16),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        provider.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      Text(
                        'Streaming · Brasil',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            filters: _filters,
            onChanged: (f) {
              final sortChanged =
                  (f.sort == TitleSortFilter.release) !=
                  (_filters.sort == TitleSortFilter.release);
              setState(() => _filters = f);
              if (sortChanged) _load(reset: true);
            },
            counterText: filtered == null ? null : '${filtered.length} títulos',
            trailing: _favoriteStar(),
          ),
          Expanded(
            child: _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(_error!, textAlign: TextAlign.center),
                    ),
                  )
                : filtered == null
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                ? const Center(child: Text('Nenhum título com esses filtros.'))
                : PosterGrid(
                    items: filtered,
                    // Automático ao rolar; no modo econômico
                    // volta o botão Carregar mais abaixo.
                    onNearEnd:
                        _page < _totalPages &&
                            !_loadingMore &&
                            !appSettings.economicMode
                        ? () => _load()
                        : null,
                  ),
          ),
          if (_items != null &&
              _page < _totalPages &&
              (appSettings.economicMode || _loadingMore))
            Padding(
              padding: const EdgeInsets.all(12),
              child: Center(
                child: FilledButton.tonalIcon(
                  onPressed: _loadingMore ? null : () => _load(),
                  icon: _loadingMore
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.expand_more, size: 18),
                  label: Text(_loadingMore ? 'Carregando…' : 'Carregar mais'),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Filmografia de uma pessoa do elenco (TMDB combined_credits).
/// Clicar num ator antes caía na Busca por título e não achava nada:
/// a busca do Simkl é só por título. Aqui a lista vem do TMDB e cada
/// título abre o Detalhe normal (resolvido no Simkl pelo id TMDB).
class PersonPage extends StatefulWidget {
  const PersonPage({super.key, required this.member});
  final CastMember member;
  @override
  State<PersonPage> createState() => _PersonPageState();
}

class _PersonPageState extends State<PersonPage> {
  List<PersonCredit>? _credits;
  String? _error;
  TitleListFilters _filters = const TitleListFilters();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final key = tmdbKeyNotifier.value.trim();
    if (key.isEmpty || widget.member.id == null) {
      setState(
        () => _error =
            'A filmografia vem do TMDB e precisa da sua chave em '
            'Configurações → Contas → Conta TMDB.',
      );
      return;
    }
    try {
      final credits = await TmdbApi(key)
          .personCredits(widget.member.id!, language: tmdbLanguage);
      if (mounted) setState(() => _credits = credits);
    } catch (e) {
      if (mounted) setState(() => _error = 'Não deu para carregar: $e');
    }
  }

  MediaItem _itemOf(PersonCredit c) => MediaItem(
    title: c.title,
    year: c.year,
    endpointType: c.mediaType == 'tv' ? 'tv' : 'movies',
    rating: c.rating,
    externalPosterUrl: c.posterUrl,
    ids: {'tmdb': '${c.tmdbId}'},
    localizedTitle: c.title,
    enTitle: c.originalTitle == c.title ? null : c.originalTitle,
  );

  @override
  Widget build(BuildContext context) {
    final m = widget.member;
    return Scaffold(
      appBar: AppBar(title: Text(m.name)),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ContentPageHeader(
            identity: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (m.photoUrl != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(
                      appSettings.geoRadius(10),
                    ),
                    child: Image.network(
                      m.photoUrl!,
                      width: 64,
                      height: 64,
                      fit: BoxFit.cover,
                      cacheWidth: 185,
                      errorBuilder: (_, _, _) =>
                          const Icon(Icons.person_outline, size: 64),
                    ),
                  ),
                const SizedBox(width: 16),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(m.name, style: Theme.of(context).textTheme.titleLarge),
                    if (m.character != null)
                      Text(
                        'como ${m.character}',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                  ],
                ),
              ],
            ),
            filters: _filters,
            onChanged: (f) => setState(() => _filters = f),
            counterText: _credits == null
                ? null
                : '${_credits!.length} trabalhos',
          ),
          Expanded(
            child: _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(_error!, textAlign: TextAlign.center),
                    ),
                  )
                : _credits == null
                ? const Center(child: CircularProgressIndicator())
                : _credits!.isEmpty
                ? const Center(child: Text('Nenhum trabalho encontrado.'))
                : Builder(
                    builder: (context) {
                      final filtered = applyTitleListFilters([
                        for (final c in _credits!) _itemOf(c),
                      ], _filters);
                      return filtered.isEmpty
                          ? const Center(
                              child: Text('Nenhum trabalho com esses filtros.'),
                            )
                          : PosterGrid(items: filtered);
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Descobrir + Busca numa aba só (pedido do Leandro, 16/12/2026):
/// campo de busca no topo da página de filtros. Sem texto, navega
/// pelos filtros do Simkl; com texto, busca títulos (Simkl) já
/// filtrando o resultado pelos mesmos filtros, ou pessoas/estúdios/
/// coleções/palavras-chave (TMDB, com chave + busca ampliada).
/// Organizar (separado de filtrar — Leandro, 19/12/2026):
/// reordena o que já carregou/passou nos filtros. Popularidade
/// mantém a ordem da fonte (é ela que sabe); data/nota ordenam
/// localmente, combinável com qualquer filtro.
/// País do item (código ou nome, como cada fonte manda)
/// casa com o código do filtro? Desconhecido não casa.
bool countryMatchesCode(String? country, String code) {
  final c = country?.trim().toLowerCase();
  if (c == null || c.isEmpty) return false;
  const names = {
    'brazil': 'br',
    'united states': 'us',
    'usa': 'us',
    'united kingdom': 'gb',
    'japan': 'jp',
    'south korea': 'kr',
    'korea': 'kr',
    'china': 'cn',
    'taiwan': 'tw',
    'hong kong': 'hk',
    'thailand': 'th',
    'india': 'in',
    'france': 'fr',
    'germany': 'de',
    'spain': 'es',
    'italy': 'it',
    'mexico': 'mx',
    'argentina': 'ar',
    'portugal': 'pt',
    'canada': 'ca',
    'australia': 'au',
  };
  return (names[c] ?? c) == code;
}

List<MediaItem> organizeItems(List<MediaItem> items, String sort) {
  // Data real da fonte; sem ela, o ano vira aproximação
  // (1º de janeiro) pra item sem data não afundar atrás de
  // tudo que tem data, nem liderar só pelo ano.
  DateTime? dateOf(MediaItem i) =>
      i.released ?? i.firstAired ?? (i.year == null ? null : DateTime(i.year!));
  final today = DateTime.now();
  int byDate(MediaItem a, MediaItem b, {required bool newest}) {
    final da = dateOf(a), db = dateOf(b);
    if (newest) {
      // "Mais recentes" é o que já lançou: futuro (2027 ainda
      // não lançado) vai depois do lançado, mais perto
      // primeiro — não lidera a grade (22/12/2026).
      final fa = da != null && da.isAfter(today);
      final fb = db != null && db.isAfter(today);
      if (fa != fb) return fa ? 1 : -1;
      if (fa && fb) return da.compareTo(db);
    }
    if (da != null && db != null) {
      return newest ? db.compareTo(da) : da.compareTo(db);
    }
    if (da != null) return -1;
    if (db != null) return 1;
    return 0;
  }

  final indexed = items.asMap().entries.toList();
  int stable(int c, MapEntry<int, MediaItem> a, MapEntry<int, MediaItem> b) =>
      c != 0 ? c : a.key.compareTo(b.key);
  switch (sort) {
    case 'release-date':
      indexed.sort(
        (a, b) => stable(byDate(a.value, b.value, newest: true), a, b),
      );
    case 'release-date-asc':
      indexed.sort(
        (a, b) => stable(byDate(a.value, b.value, newest: false), a, b),
      );
    case 'rank':
      indexed.sort(
        (a, b) =>
            stable((b.value.rating ?? 0).compareTo(a.value.rating ?? 0), a, b),
      );
    default:
      return items;
  }
  return [for (final e in indexed) e.value];
}

/// Histórico de pesquisa: mais nova primeiro, sem repetir,
/// teto moderado (Leandro, 19/12/2026).
List<String> addSearchHistory(List<String> history, String query) {
  final q = query.trim();
  if (q.isEmpty) return history;
  return [
    q,
    for (final h in history)
      if (h.toLowerCase() != q.toLowerCase()) h,
  ].take(12).toList();
}

class DiscoverPage extends StatefulWidget {
  const DiscoverPage({
    super.key,
    this.initialFilters,
    this.initialQuery,
    this.initialMode = 'titles',
    this.embedded = false,
    this.initialItems = const [],
  });
  final DiscoverFilters? initialFilters;
  final String? initialQuery;

  /// titles | people | companies | collections | keywords
  /// (modos TMDB só com chave + busca ampliada ativada).
  final String initialMode;

  /// Aba do Shell: só carrega ao ser aberta pela primeira vez
  /// (não gastar consulta do Simkl — e risco de 429 — no arranque).
  final bool embedded;

  /// Semeadura p/ testes (sem rede/login): produção usa vazio.
  final List<MediaItem> initialItems;
  @override
  State<DiscoverPage> createState() => _DiscoverPageState();
}

class _DiscoverPageState extends State<DiscoverPage> {
  // Sem filtro inicial (aba Descobrir): o "ocultar biblioteca"
  // volta como o perfil deixou (persistido); o resto é padrão.
  late DiscoverFilters _f =
      widget.initialFilters ??
      DiscoverFilters(
        hideInLibrary: appSettings.discoverHideInLibrary,
        localizedOnly: appSettings.discoverLocalizedOnly,
      );
  late final _controller = TextEditingController(
    text: widget.initialQuery ?? '',
  );

  /// Campo de busca: seta pra baixo/cima sai do campo (no
  /// controle da TV o foco prendia aqui — EditableText consome
  /// as setas pra mover o cursor e ninguém saía da barra).
  late final _focusNode = FocusNode(
    debugLabel: 'discover-search',
    onKeyEvent: (node, event) => _onSearchKey(event),
  );
  final _filtersButtonFocusNode = FocusNode(
    debugLabel: 'discover-filters-button',
  );

  /// Escopo próprio do painel de filtros: com ele aberto, o
  /// direcional fica preso dentro do painel (Leandro,
  /// 16/12/2026 — antes o foco vazava pros resultados atrás
  /// do painel). Sair é voltar, clicar em Filtros, tocar fora
  /// ou descer além da última fileira, que fecha o painel e
  /// cai nos resultados.
  final _panelScopeNode = FocusScopeNode(debugLabel: 'discover-filters-panel');

  /// Um nó por chip de tipo/modo: abrir o painel restaura o
  /// foco no chip selecionado (padrão de TV: foco volta pra
  /// onde a pessoa estava, não pro começo da lista).
  final _typeFocusNodes = <String, FocusNode>{
    for (final key in [
      'all',
      'movie',
      'tv',
      'anime',
      'people',
      'companies',
      'collections',
      'keywords',
    ])
      key: FocusNode(debugLabel: 'discover-filter-$key'),
  };
  final _firstResultFocusNode = FocusNode(debugLabel: 'discover-first-result');

  /// Painel de filtros flutuante (correção do Leandro,
  /// 16/12/2026): a barra de busca + botão Filtros é fixa no
  /// topo e nada reexpande/encolhe sozinho ao rolar ou
  /// navegar. Clicar em Filtros abre o painel por cima dos
  /// resultados (sem empurrar o conteúdo); clicar de novo,
  /// voltar ou tocar fora fecha.
  bool _filtersOpen = false;
  bool _panelHasFocus = false;

  /// Rascunho do painel (Leandro, 16/12/2026): mexer nos
  /// filtros NÃO aplica nada — nem consulta, nem grade — até
  /// apertar "Aplicar filtros". Fechar sem aplicar (voltar,
  /// tocar fora, botão Filtros, descer pros resultados)
  /// descarta o rascunho. Antes cada toque disparava uma
  /// consulta na fila serializada do Simkl e a grade demorava
  /// a acompanhar (com a cota estourada, parecia que o filtro
  /// nem tinha sido aplicado).
  DiscoverFilters? _draft;
  bool _draftSearchAll = false;
  String _draftMode = 'titles';
  String _draftSource = 'auto'; // auto=Mesclado | simkl | tmdb | ext:<nome>

  /// Filtros próprios da extensão escolhida (extra com opções
  /// do catálogo, ex.: genre) — só aparecem no painel quando
  /// ela é a fonte, integrados ao sistema unificado.
  Map<String, String> _draftExtExtra = {};
  Map<String, String> _appliedExtExtra = {};

  /// Categoria (catálogo) da extensão fonte: '' = Todos.
  /// Fonte vale pro Descobrir inteiro, não só pesquisa.
  String _draftExtCategory = '';
  String _appliedExtCategory = '';
  DiscoverFilters get _panelFilters => _draft ?? _f;
  String get _panelMode => _draftMode;
  bool get _draftDirty =>
      _draft != null &&
      (_draft != _f ||
          _draftSearchAll != _searchAll ||
          _panelMode != _effectiveMode ||
          _draftSource != discoverSourceNotifier.value ||
          _draftExtExtra.toString() != _appliedExtExtra.toString() ||
          _draftExtCategory != _appliedExtCategory);

  late String _mode = widget.initialMode;

  /// Busca em todos os tipos (chip Todos). Vindo de um clique do
  /// Detalhe sem contexto de tipo, começa ligado; na aba, o tipo
  /// selecionado nos filtros é o escopo da busca.
  /// Padrão é Todos (filme + série + anime misturados); só um
  /// clique vindo do Detalhe com tipo definido começa estreito.
  late bool _searchAll =
      widget.initialFilters == null && widget.initialMode == 'titles';

  String _activeQuery = '';
  List<String> _history = const [];
  bool _historyOpen = false;

  String get _historyKey => '${appSettings.keyPrefix}search_history';

  Future<void> _loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() => _history = prefs.getStringList(_historyKey) ?? const []);
  }

  Future<void> _saveHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_historyKey, _history);
  }

  bool _activated = false;
  bool _started = false;
  bool _loading = false;

  /// Recarga do início pedida durante um carregamento (filtro
  /// mudou). Repetir "carregar mais" durante o carregamento
  /// NÃO entra aqui: era isso que apagava as páginas já
  /// carregadas e voltava pra primeira.
  bool _pendingDiscover = false;
  bool _pendingSearch = false;

  /// "Mais" pedido enquanto uma página carregava (rolou até
  /// o fim durante o carregamento): entra na fila e dispara
  /// ao terminar, em vez de se perder e travar a grade no
  /// fim sem continuidade (22/12/2026).
  bool _pendingDiscoverMore = false;
  bool _pendingSearchMore = false;

  /// Página que falhou no "mais": não tenta de novo sozinho
  /// (rolagem perto do fim viraria loop); o botão tenta.
  int? _discoverMoreFailedPage;
  int? _searchMoreFailedPage;
  String? _error;
  String? _warning;

  // Descobrir (sem texto).
  late List<MediaItem> _items = widget.initialItems;
  int _page = 0;
  int? _total;
  bool _discoverHasMore = false;

  // Busca (com texto): títulos Simkl ou referências TMDB.
  List<MediaItem> _searchItems = const [];
  int _discoverEnrichGeneration = 0;
  AddonCatalogSearchResult? _extSearch;
  bool _extSearching = false;
  List<TmdbRef> _refs = const [];
  final _simklLists = <int, SimklCustomList>{};
  final _anilistUsers = <int, AniListUserRef>{};
  final _traktLists = <int, TraktListRef>{};
  int _searchPage = 1;
  int _searchTotalPages = 1;
  bool _searchHasMore = false;

  static const _modes = [
    ('titles', 'Títulos'),
    ('people', 'Pessoas'),
    ('companies', 'Estúdios'),
    ('collections', 'Coleções'),
    ('keywords', 'Palavras-chave'),
    ('streaming', 'Streaming'),
    ('lists', 'Listas'),
  ];

  static const _genres = <String, List<(String, String)>>{
    'movie': [
      ('all', 'Todos'),
      ('action', 'Ação'),
      ('adventure', 'Aventura'),
      ('animation', 'Animação'),
      ('comedy', 'Comédia'),
      ('crime', 'Crime'),
      ('documentary', 'Documentário'),
      ('drama', 'Drama'),
      ('erotica', 'Erótico'),
      ('family', 'Família'),
      ('fantasy', 'Fantasia'),
      ('history', 'História'),
      ('horror', 'Terror'),
      ('music', 'Música'),
      ('mystery', 'Mistério'),
      ('romance', 'Romance'),
      ('science-fiction', 'Ficção científica'),
      ('thriller', 'Suspense'),
      ('tv-movie', 'Filme de TV'),
      ('war', 'Guerra'),
      ('western', 'Faroeste'),
    ],
    'tv': [
      ('all', 'Todos'),
      ('action', 'Ação'),
      ('adventure', 'Aventura'),
      ('animation', 'Animação'),
      ('awards-show', 'Premiação'),
      ('children', 'Infantil'),
      ('comedy', 'Comédia'),
      ('crime', 'Crime'),
      ('documentary', 'Documentário'),
      ('drama', 'Drama'),
      ('erotica', 'Erótico'),
      ('family', 'Família'),
      ('fantasy', 'Fantasia'),
      ('food', 'Culinária'),
      ('game-show', 'Game show'),
      ('history', 'História'),
      ('home-and-garden', 'Casa e jardim'),
      ('horror', 'Terror'),
      ('indie', 'Indie'),
      ('korean-drama', 'Dorama coreano'),
      ('mini-series', 'Minissérie'),
      ('musical', 'Musical'),
      ('mystery', 'Mistério'),
      ('news', 'Notícias'),
      ('podcast', 'Podcast'),
      ('reality', 'Reality'),
      ('romance', 'Romance'),
      ('science-fiction', 'Ficção científica'),
      ('soap', 'Novela'),
      ('special-interest', 'Interesse especial'),
      ('sport', 'Esporte'),
      ('suspense', 'Suspense'),
      ('talk-show', 'Talk show'),
      ('thriller', 'Thriller'),
      ('travel', 'Viagem'),
      ('video-game-play', 'Gameplay'),
      ('war', 'Guerra'),
      ('western', 'Faroeste'),
    ],
    'anime': [
      ('all', 'Todos'),
      ('action', 'Ação'),
      ('adventure', 'Aventura'),
      ('comedy', 'Comédia'),
      ('drama', 'Drama'),
      ('ecchi', 'Ecchi'),
      ('educational', 'Educativo'),
      ('fantasy', 'Fantasia'),
      ('gag-humor', 'Humor gag'),
      ('gore', 'Gore'),
      ('harem', 'Harém'),
      ('historical', 'Histórico'),
      ('horror', 'Terror'),
      ('idol', 'Idol'),
      ('isekai', 'Isekai'),
      ('josei', 'Josei'),
      ('kids', 'Infantil'),
      ('magic', 'Magia'),
      ('martial-arts', 'Artes marciais'),
      ('mecha', 'Mecha'),
      ('military', 'Militar'),
      ('music', 'Música'),
      ('mystery', 'Mistério'),
      ('mythology', 'Mitologia'),
      ('parody', 'Paródia'),
      ('psychological', 'Psicológico'),
      ('racing', 'Corrida'),
      ('reincarnation', 'Reencarnação'),
      ('romance', 'Romance'),
      ('samurai', 'Samurai'),
      ('school', 'Escolar'),
      ('sci-fi', 'Sci-fi'),
      ('seinen', 'Seinen'),
      ('shoujo', 'Shoujo'),
      ('shoujo-ai', 'Shoujo-ai'),
      ('shounen', 'Shounen'),
      ('shounen-ai', 'Shounen-ai'),
      ('slice-of-life', 'Slice of life'),
      ('space', 'Espaço'),
      ('sports', 'Esporte'),
      ('strategy-game', 'Jogo de estratégia'),
      ('super-power', 'Superpoder'),
      ('supernatural', 'Sobrenatural'),
      ('thriller', 'Suspense'),
      ('vampire', 'Vampiro'),
      ('yaoi', 'Yaoi'),
      ('yuri', 'Yuri'),
    ],
  };

  static const _countries = [
    ('all', 'Qualquer país'),
    ('br', 'Brasil'),
    ('us', 'EUA'),
    ('jp', 'Japão'),
    ('kr', 'Coreia do Sul'),
    ('gb', 'Reino Unido'),
    ('cn', 'China'),
    ('tw', 'Taiwan'),
    ('hk', 'Hong Kong'),
    ('th', 'Tailândia'),
    ('in', 'Índia'),
    ('fr', 'França'),
    ('de', 'Alemanha'),
    ('es', 'Espanha'),
    ('it', 'Itália'),
    ('mx', 'México'),
    ('ar', 'Argentina'),
    ('pt', 'Portugal'),
    ('ca', 'Canadá'),
    ('au', 'Austrália'),
    ('za', 'África do Sul'),
    ('at', 'Áustria'),
    ('be', 'Bélgica'),
    ('bo', 'Bolívia'),
    ('cl', 'Chile'),
    ('co', 'Colômbia'),
    ('cu', 'Cuba'),
    ('dk', 'Dinamarca'),
    ('eg', 'Egito'),
    ('ec', 'Equador'),
    ('ph', 'Filipinas'),
    ('fi', 'Finlândia'),
    ('gr', 'Grécia'),
    ('nl', 'Holanda'),
    ('hu', 'Hungria'),
    ('id', 'Indonésia'),
    ('ie', 'Irlanda'),
    ('il', 'Israel'),
    ('my', 'Malásia'),
    ('ng', 'Nigéria'),
    ('no', 'Noruega'),
    ('nz', 'Nova Zelândia'),
    ('py', 'Paraguai'),
    ('pe', 'Peru'),
    ('pl', 'Polônia'),
    ('cz', 'República Tcheca'),
    ('ro', 'Romênia'),
    ('ru', 'Rússia'),
    ('sg', 'Singapura'),
    ('se', 'Suécia'),
    ('ch', 'Suíça'),
    ('tr', 'Turquia'),
    ('ua', 'Ucrânia'),
    ('uy', 'Uruguai'),
    ('ve', 'Venezuela'),
    ('vn', 'Vietnã'),
  ];

  /// Emissora/plataforma (segmento network do Simkl; no TMDB é
  /// o mesmo conceito, with_networks). Só slugs documentados
  /// pela API — slug desconhecido o Simkl trata como 'all' em
  /// silêncio, então nada de chutar slug.
  static const _networks = <String, List<(String, String)>>{
    'tv': [
      ('all', 'Qualquer emissora'),
      ('netflix', 'Netflix'),
      ('hbo', 'HBO'),
      ('prime-video', 'Prime Video'),
      ('apple-tv', 'Apple TV+'),
    ],
    'anime': [
      ('all', 'Qualquer emissora'),
      ('tv-tokyo', 'TV Tokyo'),
      ('crunchyroll', 'Crunchyroll'),
      ('netflix', 'Netflix'),
    ],
  };

  static const _sorts = [
    ('popular-this-month', 'Popularidade (mês)'),
    ('popular-this-week', 'Popularidade (semana)'),
    ('popular-all-time', 'Popularidade (sempre)'),
    ('release-date', 'Mais recentes'),
    ('release-date-asc', 'Mais antigos'),
    ('rank', 'Melhor nota'),
    ('voted', 'Mais votados'),
    ('watched', 'Mais assistidos'),
  ];

  /// TMDB alimenta Descobrir/busca? Segue o seletor de fonte:
  /// auto = configuração (chave + toggle), tmdb = força com
  /// chave, simkl = nunca.
  bool get _tmdbSearch => switch (discoverSourceNotifier.value) {
    'simkl' => false,
    'tmdb' => tmdbAvailable,
    _ => tmdbAvailable && tmdbFeaturesNotifier.value.search,
  };
  // Tipos só-busca aparecem sempre (com traço separador);
  // sem TMDB eles mostram o convite/chave, não somem.
  String get _effectiveMode => _mode;
  bool get _searching => _activeQuery.isNotEmpty;
  String get _searchType => _searchAll ? 'all' : _f.type;

  String get _hint => switch (_effectiveMode) {
    'people' => 'Ator, atriz, diretor…',
    'companies' => 'Estúdio ou empresa…',
    'collections' => 'Coleção ou franquia…',
    'keywords' => 'Palavra-chave…',
    'lists' => 'Lista no Trakt, usuário na AniList ou link do Simkl…',
    _ => 'Filme, série ou anime…',
  };

  @override
  void initState() {
    super.initState();
    simklAuth.addListener(_onAuth);
    searchFocusTick.addListener(_onFocusRequest);
    shellTabNotifier.addListener(_onTab);
    shellRetapTick.addListener(_onRetap);
    shellInnerBackHandlers.add(_innerBack);
    for (final node in shellNavFocusNodes) {
      node.addListener(_onNavFocus);
    }
    shellProfileFocusNode.addListener(_onNavFocus);
    if (widget.initialItems.isNotEmpty) _started = true;
    unawaited(_loadHistory());
    _focusNode.addListener(_onSearchFocus);
    _activated = !widget.embedded || shellTabNotifier.value == 1;
    if (_activated) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _activate());
    }
  }

  void _onSearchFocus() {
    if (!_focusNode.hasFocus && _historyOpen) {
      setState(() => _historyOpen = false);
    } else if (_focusNode.hasFocus && _history.isNotEmpty && !_historyOpen) {
      setState(() => _historyOpen = true);
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onSearchFocus);
    simklAuth.removeListener(_onAuth);
    searchFocusTick.removeListener(_onFocusRequest);
    shellTabNotifier.removeListener(_onTab);
    shellRetapTick.removeListener(_onRetap);
    shellInnerBackHandlers.remove(_innerBack);
    for (final node in shellNavFocusNodes) {
      node.removeListener(_onNavFocus);
    }
    shellProfileFocusNode.removeListener(_onNavFocus);
    _controller.dispose();
    _focusNode.dispose();
    _filtersButtonFocusNode.dispose();
    _panelScopeNode.dispose();
    for (final node in _typeFocusNodes.values) {
      node.dispose();
    }
    _firstResultFocusNode.dispose();
    super.dispose();
  }

  void _onTab() {
    if (!widget.embedded) return;
    // Reconstrói pra o PopScope do voltar em dois passos só
    // valer com a aba ativa (IndexedStack mantém as outras
    // abas vivas na árvore).
    if (mounted) setState(() {});
    if (shellTabNotifier.value == 1 && !_activated) {
      _activated = true;
      _activate();
    }
  }

  /// Foco na navegação mudou: o voltar em dois passos libera
  /// o pop quando o foco já está no cabeçalho/coluna.
  void _onNavFocus() {
    if (mounted) setState(() {});
  }

  bool get _navHasFocus =>
      shellProfileFocusNode.hasFocus ||
      shellNavFocusNodes.any((n) => n.hasFocus);

  /// Voltar em dois passos só na aba Descobrir do modo TV:
  /// painel aberto fecha primeiro; depois o foco vai pra
  /// navegação. Fora disso (PC/celular/página solta) o voltar
  /// é o normal — exceto fechar o painel, que vale sempre.
  bool get _twoStepBack =>
      widget.embedded &&
      appSettings.effectiveLayout == LayoutMode.tv &&
      shellTabNotifier.value == 1;

  /// O voltar é interceptado só pra fechar o painel ou, no
  /// modo TV, levar o foco pra navegação. Aba inativa do
  /// Shell nunca intercepta.
  bool get _interceptBack =>
      (_filtersOpen && (!widget.embedded || shellTabNotifier.value == 1)) ||
      (_twoStepBack && !_navHasFocus);

  void _focusShellNav() {
    final index = shellTabNotifier.value.clamp(
      0,
      shellNavFocusNodes.length - 1,
    );
    final node = shellNavFocusNodes[index];
    if (node.context != null) node.requestFocus();
  }

  void _handleBack() {
    if (_filtersOpen) {
      _closeFilters();
    } else {
      _focusShellNav();
    }
  }

  /// Nível interno do Descobrir pro voltar do Shell: painel
  /// de filtros fecha primeiro; no TV, foco vai pra navegação
  /// antes de subir pra Home.
  bool _innerBack() {
    if (!widget.embedded || shellTabNotifier.value != 1) return false;
    if (!_interceptBack) return false;
    shellBackHandledMicros = DateTime.now().microsecondsSinceEpoch;
    _handleBack();
    return true;
  }

  /// Toque repetido no Descobrir: fecha filtros e volta ao
  /// início da grade recarregando.
  void _onRetap() {
    if (!widget.embedded || shellRetapTick.value.$1 != 1 || !mounted) return;
    if (_filtersOpen) _closeFilters(refocusButton: false);
    _activate();
  }

  void _toggleFilters() {
    if (_filtersOpen) {
      _closeFilters();
    } else {
      // Abrir semeia o rascunho com o que está aplicado.
      setState(() {
        _draft = _f;
        _draftSearchAll = _searchAll;
        _draftMode = _mode;
        _draftSource = discoverSourceNotifier.value;
        _draftExtExtra = {..._appliedExtExtra};
        _draftExtCategory = _appliedExtCategory;
        _filtersOpen = true;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final selected = _effectiveMode != 'titles'
            ? _effectiveMode
            : _searchAll
            ? 'all'
            : _f.type;
        _typeFocusNodes[selected]?.requestFocus();
      });
    }
  }

  /// Rascunho volta a espelhar o aplicado (painel fechado):
  /// sem resetar tudo, o _draftSearchAll/_draftMode do
  /// rascunho descartado vazavam pra fora do painel (gênero
  /// do resumo/busca lia o Todos descartado).
  void _resetDraft() {
    _draft = null;
    _draftSearchAll = _searchAll;
    _draftMode = _mode;
    _draftSource = discoverSourceNotifier.value;
    _draftExtExtra = {..._appliedExtExtra};
    _draftExtCategory = _appliedExtCategory;
  }

  /// Fecha o painel; se o foco estava dentro dele, volta pro
  /// botão Filtros (nunca se perde, nunca empurra conteúdo).
  /// Saindo por baixo ([refocusButton] falso), o foco vai pros
  /// resultados em vez de voltar pro botão.
  void _closeFilters({bool refocusButton = true}) {
    if (!_filtersOpen || !mounted) return;
    final refocus = refocusButton && _panelHasFocus;
    // Fechar sem aplicar descarta o rascunho inteiro.
    setState(() {
      _filtersOpen = false;
      _resetDraft();
    });
    if (refocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _filtersButtonFocusNode.requestFocus();
      });
    }
  }

  bool get _focusInPanel {
    final current = FocusManager.instance.primaryFocus;
    return current != null && _panelScopeNode.descendants.contains(current);
  }

  /// Sair do painel por baixo: fecha e cai no primeiro
  /// resultado (sem resultado, volta pro botão Filtros).
  void _exitFiltersDown() {
    _closeFilters(refocusButton: false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_firstResultFocusNode.context != null) {
        _firstResultFocusNode.requestFocus();
      } else {
        _filtersButtonFocusNode.requestFocus();
      }
    });
  }

  /// "Aplicar filtros": o rascunho vira o filtro de verdade,
  /// o painel fecha e UMA consulta só sai (ou nenhuma, se só
  /// filtro local de busca mudou). É o botão que o Leandro
  /// pediu pra grade não ficar correndo atrás de cada toque.
  void _confirmFilters() {
    final draft = _panelFilters;
    final draftAll = _draftSearchAll;
    final draftMode = _panelMode;
    final changed = _draftDirty;
    final scopeChanged =
        draft.type != _f.type ||
        draftAll != _searchAll ||
        draftMode != _effectiveMode;
    // "Ocultar biblioteca" é filtro local de exibição: persistido
    // por perfil e aplicado na hora sobre o que já carregou —
    // sozinho, não dispara consulta nova (nem gasta cota).
    final onlyHideChanged =
        changed &&
        !scopeChanged &&
        draft.copyWith(hideInLibrary: _f.hideInLibrary) == _f;
    appSettings.setDiscoverHideInLibrary(draft.hideInLibrary);
    appSettings.setDiscoverLocalizedOnly(draft.localizedOnly);
    final sourceChanged = _draftSource != discoverSourceNotifier.value;
    if (sourceChanged) {
      discoverSourceNotifier.value = _draftSource;
      SharedPreferences.getInstance().then(
        (prefs) => prefs.setString('discover_source', _draftSource),
      );
    }
    final extExtraChanged =
        _draftExtExtra.toString() != _appliedExtExtra.toString() ||
        _draftExtCategory != _appliedExtCategory;
    _appliedExtExtra = {..._draftExtExtra};
    _appliedExtCategory = _draftExtCategory;
    setState(() {
      _f = draft;
      _searchAll = draftAll;
      _mode = draftMode;
      _resetDraft();
      _filtersOpen = false;
      if (scopeChanged) {
        _searchItems = const [];
        _refs = const [];
        _searchHasMore = false;
        _error = null;
        _warning = null;
      }
    });
    if (changed) {
      if (_searching) {
        // Gênero/ano/país/nota/formato filtram localmente na
        // hora; troca de escopo ou de fonte busca de novo.
        if (scopeChanged || sourceChanged || extExtraChanged) {
          if (extExtraChanged && _activeQuery.isNotEmpty) {
            unawaited(_searchExtensions(_activeQuery));
          }
          _search();
        }
      } else if (draftMode != 'titles') {
        // Modo TMDB sem texto: só o convite de busca.
      } else if (!onlyHideChanged) {
        _loadDiscover();
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_firstResultFocusNode.context != null) {
        _firstResultFocusNode.requestFocus();
      } else {
        _filtersButtonFocusNode.requestFocus();
      }
    });
  }

  /// Mexer no painel só muda o rascunho.
  void _updateDraft(DiscoverFilters f) => setState(() => _draft = f);

  void _draftSelectType(String t) {
    setState(() {
      _draftMode = 'titles';
      if (t == 'all') {
        _draftSearchAll = true;
      } else {
        _draftSearchAll = false;
        // Trocar o tipo zera o refinamento (vocabulário muda),
        // mantendo a ordenação — como era antes do rascunho.
        _draft = DiscoverFilters(
          type: t,
          sort: _panelFilters.sort,
          hideInLibrary: _panelFilters.hideInLibrary,
          localizedOnly: _panelFilters.localizedOnly,
          ageRating: _panelFilters.ageRating,
        );
      }
    });
  }

  void _draftSelectMode(String m) => setState(() => _draftMode = m);

  void _clearDraft() => setState(() {
    _draft = const DiscoverFilters();
    _draftSearchAll = true;
    _draftMode = 'titles';
    _draftSource = 'auto'; // Mesclado é o padrão, sempre
    _draftExtExtra = {};
    _draftExtCategory = '';
  });

  /// Direcional preso no painel de filtros: setas andam só
  /// entre os controles dele; na borda de baixo, descer de
  /// novo fecha o painel e desce pros resultados. Nas outras
  /// bordas o foco fica (sair é voltar ou descer). Tab também
  /// circula dentro do painel; Esc fecha.
  KeyEventResult _onPanelKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (!_filtersOpen || !_focusInPanel) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      _closeFilters();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.tab) {
      if (HardwareKeyboard.instance.isShiftPressed) {
        _panelScopeNode.previousFocus();
      } else {
        _panelScopeNode.nextFocus();
      }
      return KeyEventResult.handled;
    }
    final direction = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowDown => TraversalDirection.down,
      LogicalKeyboardKey.arrowUp => TraversalDirection.up,
      LogicalKeyboardKey.arrowLeft => TraversalDirection.left,
      LogicalKeyboardKey.arrowRight => TraversalDirection.right,
      _ => null,
    };
    if (direction == null) return KeyEventResult.ignored;
    final before = FocusManager.instance.primaryFocus;
    final moved = _panelScopeNode.focusInDirection(direction);
    if (moved && _focusInPanel) return KeyEventResult.handled;
    // Não andou dentro do painel (ou andou pra fora dele):
    // embaixo é a saída; nas outras bordas, fica preso.
    if (direction == TraversalDirection.down) {
      _exitFiltersDown();
    } else if (moved && before != null) {
      before.requestFocus();
    }
    return KeyEventResult.handled;
  }

  /// Setas pra cima/baixo saem do campo de busca (esquerda/
  /// direita continuam editando o texto). Sem destino acima,
  /// vai pra navegação do Shell.
  KeyEventResult _onSearchKey(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final direction = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowDown => TraversalDirection.down,
      LogicalKeyboardKey.arrowUp => TraversalDirection.up,
      _ => null,
    };
    if (direction == null) return KeyEventResult.ignored;
    final moved = FocusScope.of(context).focusInDirection(direction);
    // Fallback pra navegação do Shell só na aba embutida: no
    // Descobrir empilhado (busca vinda do Detalhe) focava a
    // navegação escondida atrás da rota.
    if (!moved && direction == TraversalDirection.up && widget.embedded) {
      _focusShellNav();
    }
    return KeyEventResult.handled;
  }

  /// Resumo dos filtros ativos pra barrinha encolhida.
  String get _filterSummary {
    final mode = _effectiveMode;
    if (mode != 'titles') {
      return _modes.firstWhere((m) => m.$1 == mode).$2;
    }
    final parts = <String>[
      _searchAll
          ? 'Todos'
          : switch (_f.type) {
              'movie' => 'Filmes',
              'tv' => 'Séries',
              _ => 'Anime',
            },
    ];
    if (_f.genre != 'all') {
      for (final g in _genreOptions) {
        if (g.$1 == _f.genre) parts.add(g.$2);
      }
    }
    if (_f.hasTag) parts.add(_f.tag);
    if (_f.year != null) {
      parts.add(_f.yearIsDecade ? 'Anos ${_f.year}' : '${_f.year}');
    }
    if ((_searchAll || _f.type != 'anime') && _f.country != 'all') {
      for (final c in _countries) {
        if (c.$1 == _f.country) parts.add(c.$2);
      }
    }
    if (!_searchAll && !_searching && _f.network != 'all') {
      for (final n in _networks[_f.type] ?? const <(String, String)>[]) {
        if (n.$1 == _f.network) parts.add(n.$2);
      }
    }
    if (_f.minRating != null) {
      parts.add('Nota ${_f.minRating!.toStringAsFixed(0)}+');
    }
    if (_f.ageRatingLabel != null) parts.add(_f.ageRatingLabel!);
    if (_f.hideInLibrary) parts.add('Ocultando minha biblioteca');
    if (_f.localizedOnly) parts.add('Localizado');
    if (discoverSourceNotifier.value.startsWith('ext:')) {
      parts.add(discoverSourceNotifier.value.substring(4));
      if (_appliedExtCategory.isNotEmpty) {
        parts.add(_appliedExtCategory.split('|').last);
      }
    }
    for (final s in _sorts) {
      if (s.$1 == _f.sort) parts.add(s.$2);
    }
    return parts.join(' · ');
  }

  void _activate() {
    if (!mounted) return;
    if (_controller.text.trim().isNotEmpty) {
      _submitSearch();
    } else {
      _loadDiscover();
    }
  }

  void _onAuth() {
    if (!_activated || !simklAuth.isLoggedIn) return;
    if (_searching && _effectiveMode == 'titles' && _searchItems.isEmpty) {
      _search();
    } else if (!_searching && !_started) {
      _loadDiscover();
    }
  }

  void _onFocusRequest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  // --- Descobrir (sem texto) ---

  /// Página de tag/tema do Detalhe (ex.: Hentai). O endpoint
  /// de gêneros do Simkl não aceita esse slug (volta `null`),
  /// então a página nasce da base local + AniList (anime).
  /// Perfil infantil: vazio, sem rede e sem vazar título.
  /// Perfil adulto: o clique na tag é o opt-in desta página,
  /// mesmo com "ocultar adulto" ligado nas recomendações.
  Future<({List<MediaItem> items, bool hasMore, int? total, String? warning})>
  _tagDiscoverPage(DiscoverFilters filters, int page) async {
    if (profileStore.active.kid) {
      return (
        items: const <MediaItem>[],
        hasMore: false,
        total: 0,
        warning: 'Conteúdo adulto não aparece em perfil infantil.',
      );
    }
    bool extraFilters(MediaItem item) =>
        filters.ageMatches(item) &&
        filters.yearMatches(item.year) &&
        (filters.minRating == null ||
            (item.rating ?? 0) >= filters.minRating!) &&
        (filters.animeType == 'all' ||
            (item.animeType ?? '').replaceAll(RegExp(r's$'), '') ==
                filters.animeType.replaceAll(RegExp(r's$'), '')) &&
        (filters.network == 'all' ||
            (item.network ?? '').toLowerCase() ==
                filters.network.toLowerCase());
    final local = page == 1
        ? (await localBase.browse(filters)).where(extraFilters).toList()
        : const <MediaItem>[];
    if (filters.type != 'anime') {
      return (
        items: local,
        hasMore: false,
        total: local.length,
        warning: local.isEmpty
            ? 'Nada dessa tag na base local do aparelho.'
            : null,
      );
    }
    try {
      final remote = await AniListApi().tagPage(
        filters.tag,
        page: page,
        sort: filters.sort,
      );
      final merged = <MediaItem>[];
      final seen = <String>{};
      // Local primeiro: título já conhecido mantém Simkl/
      // biblioteca; AniList completa com os outros da tag.
      for (final item in [...local, ...remote.items.where(extraFilters)]) {
        if (seen.add(mediaItemDedupeKey(item))) merged.add(item);
      }
      return (
        items: merged,
        hasMore: remote.hasMore,
        total: remote.total,
        warning: null,
      );
    } catch (_) {
      return (
        items: local,
        hasMore: false,
        total: local.length,
        warning: local.isEmpty
            ? 'Não deu para buscar essa tag agora. Tente de novo.'
            : 'Mostrando a base local do aparelho: a busca da tag falhou.',
      );
    }
  }

  /// Uma página do Descobrir na fonte escolhida: com TMDB,
  /// filme/série vêm do TMDB com os filtros híbridos mapeados
  /// e anime continua Simkl (território dele); sem TMDB, tudo
  /// Simkl. Todos mistura os três tipos intercalados. Filtro
  /// sem equivalente no TMDB cai pro Simkl naquele tipo.
  /// Base local NÃO entra aqui — só quando tudo falha.
  Future<({List<MediaItem> items, bool hasMore, int? total, String? warning})>
  _discoverPage(DiscoverFilters filters, bool all, int page) async {
    // Tag do Detalhe (ou gênero fora do vocabulário do Simkl,
    // ex.: hentai vindo de filtro antigo) nunca vai pro
    // endpoint de gêneros: slug desconhecido volta `null`.
    final supported = {
      for (final g in _genres[filters.type] ?? const <(String, String)>[]) g.$1,
    };
    if (filters.hasTag ||
        (filters.genre != 'all' && !supported.contains(filters.genre))) {
      final tagFilters = filters.hasTag
          ? filters
          : filters.copyWith(
              genre: 'all',
              tag: filters.genre
                  .split('-')
                  .map(
                    (w) => w.isEmpty
                        ? w
                        : '${w[0].toUpperCase()}${w.substring(1)}',
                  )
                  .join(' '),
            );
      return _tagDiscoverPage(tagFilters, page);
    }
    // Fonte forçada = extensão, ou app zerado (sem login
    // Simkl, sem chave TMDB) com extensão instalada: o
    // Descobrir vem dos catálogos dela, filtrado pelo
    // sistema unificado (Leandro, 19/12/2026).
    final source = discoverSourceNotifier.value;
    final forcedExt = source.startsWith('ext:') ? source.substring(4) : null;
    final extOnly =
        forcedExt != null ||
        (!simklAuth.isLoggedIn &&
            !_tmdbSearch &&
            addonStore.enabled.isNotEmpty);
    if (extOnly) {
      if (page > 1) {
        return (
          items: const <MediaItem>[],
          hasMore: false,
          total: 0,
          warning: null,
        );
      }
      final items = await addonStore.discoverCatalogItems(
        addonName: forcedExt,
        extraFilters: _extExtraWithGenre(),
        categoryKey: _appliedExtCategory.isEmpty ? null : _appliedExtCategory,
        type: _searchAll ? null : _f.type,
      );
      final filtered = items.where(_passesSearchFilters).toList();
      return (
        items: filtered,
        hasMore: false,
        total: filtered.length,
        warning: null,
      );
    }
    // Faixa 18 em anime: Simkl não filtra faixa e a lista fina
    // nem traz classificação; AniList tem isAdult de verdade.
    // Só perfil adulto (opt-in da faixa escolhida).
    if (filters.ageRating == 18 &&
        !all &&
        filters.type == 'anime' &&
        !profileStore.active.kid) {
      final r = await AniListApi().adultPage(page: page, sort: filters.sort);
      return (
        items: r.items,
        hasMore: r.hasMore,
        total: r.total,
        warning: null,
      );
    }
    final types = all ? const ['movie', 'tv', 'anime'] : [filters.type];
    final perType = <String, List<MediaItem>>{};
    var hasMore = false;
    int? total = 0;
    String? warning;
    Object? firstError;
    var successes = 0;
    for (final type in types) {
      try {
        List<MediaItem>? items;
        // Catálogo de anime é AniList, sem login (base
        // principal); Simkl só de reserva se ela falhar.
        // Filme/série é TMDB (abaixo), rastreio Simkl.
        if (type == 'anime' && aniListAnimeBaseEnabled) {
          try {
            final r = await AniListApi().browsePage(
              page: page,
              sort: filters.sort,
              genre: filters.genre,
              format: filters.animeType,
              year: filters.yearIsDecade ? null : filters.year,
              adultOptIn:
                  !profileStore.active.kid &&
                  (filters.ageRating == 18 || filters.genre == 'hentai'),
            );
            if (r.items.isNotEmpty || page > 1) {
              items = r.items;
              hasMore = hasMore || r.hasMore;
              total = (total != null && r.total != null)
                  ? total + r.total!
                  : null;
            }
          } catch (_) {
            items = null; // cai pro Simkl abaixo
          }
        }
        if (items == null && type != 'anime' && _tmdbSearch) {
          final r = await TmdbApi(tmdbKeyNotifier.value.trim())
              .discoverFiltered(
                type,
                genre: filters.genre,
                year: filters.year,
                yearIsDecade: filters.yearIsDecade,
                country: filters.country,
                network: all ? 'all' : filters.network,
                sort: filters.sort,
                minRating: filters.minRating,
                ageRating: filters.ageRating,
                page: page,
                language: titleTmdbLanguage,
                nameTranslation: filters.localizedOnly
                    ? localizationTarget.tag
                    : null,
              );
          if (r != null && (r.titles.isNotEmpty || page > 1)) {
            items = [
              for (final t in r.titles)
                filters.localizedOnly
                    ? mediaItemOfTmdbTitle(t)
                          .withLocalizedSignal(localizationTarget.language)
                    : mediaItemOfTmdbTitle(t),
            ];
            hasMore = hasMore || page < r.totalPages;
            total = (total != null && r.totalResults != null)
                ? total + r.totalResults!
                : null;
          }
        }
        if (items == null) {
          if (!simklAuth.isLoggedIn) {
            throw SimklException(
              'Entre com sua conta do Simkl para descobrir.',
            );
          }
          final f = filters.copyWith(
            type: type,
            genre: type == 'anime'
                ? switch (filters.genre) {
                    'science-fiction' => 'sci-fi',
                    'animation' || 'family' || 'history' => 'all',
                    final g => g,
                  }
                : filters.genre,
            network: all ? 'all' : filters.network,
          );
          final r = await api.discover(f, page: page);
          items = r.items;
          hasMore = hasMore || r.hasMore;
          total = (total != null && r.totalItems != null)
              ? total + r.totalItems!
              : null;
          warning ??= r.warning;
        }
        // O endpoint de anime do Simkl não tem segmento de
        // país: sem este corte, Todos + Coreia do Sul vinha
        // com anime japonês misturado (22/12/2026). País
        // desconhecido não entra em filtro de país.
        if (type == 'anime' && filters.country != 'all') {
          items = items
              .where((i) => countryMatchesCode(i.country, filters.country))
              .toList();
        }
        perType[type] = items;
        successes++;
      } catch (e) {
        firstError ??= e;
      }
    }
    if (successes == 0) {
      throw firstError ??
          SimklException('Entre com sua conta do Simkl para descobrir.');
    }
    // Intercala os tipos (Todos não vira bloco de um tipo só)
    // e dedupe pela ponte de IDs/título+ano.
    final merged = <MediaItem>[];
    final seen = <String>{};
    var i = 0;
    var added = true;
    while (added) {
      added = false;
      for (final type in types) {
        final list = perType[type] ?? const <MediaItem>[];
        if (i >= list.length) continue;
        added = true;
        final item = list[i];
        if (seen.add(mediaItemDedupeKey(item))) merged.add(item);
      }
      i++;
    }
    return (items: merged, hasMore: hasMore, total: total, warning: warning);
  }

  void _enrichDiscoverInBackground() {
    final generation = ++_discoverEnrichGeneration;
    final snapshot = _items;
    unawaited(() async {
      try {
        var enriched = await enrichLocalizedTitles(snapshot);
        if (_f.localizedOnly) {
          final signaled = await enrichLocalizedTitles(
            enriched,
            languageOverride: localizationTarget.tag,
          );
          enriched = [
            for (var i = 0; i < enriched.length; i++)
              signaled[i].hasLocalizedTitleFor(localizationTarget.language)
                  ? enriched[i].withLocalizedSignal(localizationTarget.language)
                  : enriched[i],
          ];
        }
        if (!mounted || generation != _discoverEnrichGeneration) return;
        setState(() => _items = enriched);
      } catch (_) {}
    }());
  }

  Future<void> _loadDiscover({bool more = false}) async {
    // Anime tem catálogo AniList sem login; filme/série sem
    // TMDB nem Simkl não tem fonte.
    if (!simklAuth.isLoggedIn &&
        !_tmdbSearch &&
        addonStore.enabled.isEmpty &&
        !_f.hasTag &&
        _f.type != 'anime' &&
        !discoverSourceNotifier.value.startsWith('ext:')) {
      return;
    }
    if (_loading) {
      if (more) {
        _pendingDiscoverMore = true;
      } else {
        _pendingDiscover = true;
      }
      return;
    }
    if (more && _discoverMoreFailedPage == _page + 1) return;
    final filters = _f;
    final all = _searchAll;
    setState(() {
      _loading = true;
      _error = null;
      _warning = null;
      _started = true;
    });
    try {
      final page = more ? _page + 1 : 1;
      final r = await _discoverPage(filters, all, page);
      unawaited(localBase.remember(r.items));
      if (!mounted) return;
      // Filtro mudou no meio da consulta: a resposta velha não
      // pinta a grade; o finally dispara a consulta nova.
      if (filters != _f || all != _searchAll || _searching) {
        _pendingDiscover = true;
        return;
      }
      setState(() {
        _items = more ? _appendUnique(_items, r.items) : r.items;
        _discoverMoreFailedPage = null;
        _page = page;
        _total = r.total;
        _discoverHasMore = r.hasMore;
        _warning = r.warning;
      });
      _enrichDiscoverInBackground();
    } catch (e) {
      if (more) {
        // Falha paginando não apaga nada: mantém a grade, avisa
        // e o botão "Carregar mais" vira a nova tentativa.
        if (mounted && filters == _f && all == _searchAll && !_searching) {
          setState(() {
            _discoverMoreFailedPage = _page + 1;
            _warning =
                'Não deu para carregar mais agora. '
                'Toque em Carregar mais para tentar de novo.';
          });
        }
        return;
      }
      // Sem rede/cota em tudo: aí sim a base local responde.
      final local = await _localDiscover(filters, all);
      if (!mounted) return;
      if (filters != _f || all != _searchAll || _searching) {
        _pendingDiscover = true;
        return;
      }
      if (local.isNotEmpty) {
        setState(() {
          _items = local;
          _page = 1;
          _total = local.length;
          _discoverHasMore = false;
          _warning =
              'Mostrando a base local do aparelho: sem rede ou '
              'cota agora.';
        });
        _enrichDiscoverInBackground();
      } else {
        setState(() => _error = e.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
        if (_pendingSearch && _searching) {
          _pendingSearch = false;
          _search();
        } else if (_pendingDiscover && !_searching) {
          _pendingDiscover = false;
          _loadDiscover();
        } else if (_pendingDiscoverMore &&
            !_searching &&
            _discoverHasMore &&
            _discoverMoreFailedPage == null) {
          _pendingDiscoverMore = false;
          _loadDiscover(more: true);
        } else if (!_searching &&
            _discoverHasMore &&
            _page < 6 &&
            (_f.ageRating != null ||
                _f.localizedOnly ||
                _f.hideInLibrary ||
                _f.country != 'all') &&
            _visibleDiscoverItems.length < 12) {
          // Corte local (faixa/Localizado/biblioteca) esvaziou a
          // página: busca a seguinte sozinho em vez de deixar
          // grade vazia com "Carregar mais" (22/12/2026).
          _loadDiscover(more: true);
        }
      }
    }
  }

  static List<MediaItem> _appendUnique(
    List<MediaItem> current,
    List<MediaItem> next,
  ) {
    final seen = {for (final e in current) mediaItemDedupeKey(e)};
    return [
      ...current,
      for (final e in next)
        if (seen.add(mediaItemDedupeKey(e))) e,
    ];
  }

  Future<List<MediaItem>> _localDiscover(
    DiscoverFilters filters,
    bool all,
  ) async {
    if (!all) return localBase.browse(filters);
    final merged = <MediaItem>[];
    final seen = <String>{};
    for (final type in const ['movie', 'tv', 'anime']) {
      for (final item in await localBase.browse(filters.copyWith(type: type))) {
        if (seen.add(mediaItemDedupeKey(item))) merged.add(item);
      }
    }
    return merged;
  }

  /// Limpar filtros da barra do topo: vale na hora (fora do
  /// painel não há rascunho) e zera tudo, inclusive ordenação.
  void _clearAppliedFilters() {
    appSettings.setDiscoverHideInLibrary(false);
    setState(() {
      _f = const DiscoverFilters();
      _searchAll = true;
    });
    if (!_searching && _effectiveMode == 'titles') _loadDiscover();
  }

  // --- Busca (com texto) ---

  Future<void> _submitSearch() async {
    final q = _controller.text.trim();
    if (q.isEmpty) {
      _clearSearch();
      return;
    }
    setState(() {
      _history = addSearchHistory(_history, q);
      _historyOpen = false;
      _activeQuery = q;
      if (!_genreOptions.any((g) => g.$1 == _f.genre)) {
        _f = _f.copyWith(genre: 'all');
      }
    });
    // No controle da TV, buscar é ir pros resultados: o
    // painel fecha e o foco cai no primeiro resultado, sem
    // prender na barra de pesquisa. No PC/celular o foco
    // fica no campo.
    final tv = appSettings.effectiveLayout == LayoutMode.tv;
    if (tv) _closeFilters();
    // Busca nos catálogos das extensões em paralelo (não segura
    // a busca principal; grupo aparece quando chegar).
    unawaited(_saveHistory());
    unawaited(_searchExtensions(q));
    await _search();
    if (!mounted || !tv) return;
    if (_filteredSearchItems.isNotEmpty || _refs.isNotEmpty) {
      _firstResultFocusNode.requestFocus();
    }
  }

  void _clearSearch() {
    setState(() {
      _controller.clear();
      _activeQuery = '';
      _searchItems = const [];
      _refs = const [];
      _extSearch = null;
      _searchHasMore = false;
      _error = null;
      _warning = null;
    });
    // O botão de limpar some junto: foco volta pro campo.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
    if (_items.isEmpty) _loadDiscover();
  }

  static bool _manifestsRefreshedForSearch = false;

  Future<void> _searchExtensions(String q) async {
    setState(() => _extSearching = true);
    try {
      // Extensões instaladas antes do campo `extra` existir no
      // manifesto salvo não declaram busca: atualiza os manifestos
      // uma vez por sessão pra busca enxergar os catálogos.
      final anySearchable = addonStore.enabled.any(
        (a) => a.manifest.catalogs.any((c) => c.supportsSearch),
      );
      if (!anySearchable &&
          !_manifestsRefreshedForSearch &&
          addonStore.enabled.isNotEmpty) {
        _manifestsRefreshedForSearch = true;
        for (final addon in addonStore.enabled) {
          try {
            await addonStore.refresh(addon);
          } catch (_) {}
        }
      }
      final source = discoverSourceNotifier.value;
      final forcedExt = source.startsWith('ext:') ? source.substring(4) : null;
      final result = await addonStore.searchCatalogs(
        q,
        extraFilters: _extExtraWithGenre(),
        addonName: forcedExt,
        categoryKey: forcedExt == null || _appliedExtCategory.isEmpty
            ? null
            : _appliedExtCategory,
      );
      if (!mounted || q != _activeQuery) return;
      setState(() => _extSearch = result);
    } catch (_) {
      // Extensão fora do ar não derruba a busca principal.
    } finally {
      if (mounted && q == _activeQuery) {
        setState(() => _extSearching = false);
      }
    }
  }

  /// Busca de extensão em andamento: aviso discreto; os
  /// resultados entram mesclados na grade principal.
  Widget _extensionSearchSection(BuildContext context) {
    if (_extSearching && (_extSearch == null || _extSearch!.isEmpty)) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text('Procurando também nos catálogos das extensões…'),
      );
    }
    return const SizedBox.shrink();
  }

  Future<void> _search({bool more = false}) async {
    final q = _activeQuery;
    if (q.isEmpty) return;
    if (_loading) {
      // Aplicar filtro no meio de uma busca não pode se perder
      // (era um dos jeitos do catálogo "não atualizar").
      // "Mais" durante o carregamento entra na fila.
      if (more) {
        _pendingSearchMore = true;
      } else {
        _pendingSearch = true;
      }
      return;
    }
    if (more && _searchMoreFailedPage == _searchPage + 1) return;
    final scope = (_effectiveMode, _searchType);
    if (_effectiveMode == 'titles' &&
        !simklAuth.isLoggedIn &&
        !_tmdbSearch &&
        _searchType != 'anime' &&
        _searchType != 'all') {
      // Sem login e sem TMDB: tenta a base local antes do convite.
      // Anime/Todos têm AniList sem login.
      final local = await enrichLocalizedTitles(
        await localBase.search(q, _searchType),
      );
      if (!mounted) return;
      if (local.isNotEmpty) {
        setState(() {
          _searchItems = local;
          _refs = const [];
          _searchHasMore = false;
          _warning = 'Resultados da base local do aparelho.';
        });
      }
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _warning = null;
      if (!more) _searchPage = 1;
    });
    try {
      if (_effectiveMode == 'titles') {
        final page = more ? _searchPage + 1 : 1;
        // Catálogo por tipo (Leandro, 22/12/2026): filme/série
        // TMDB, anime AniList sem login; Simkl é rastreio e
        // reserva. Todos mescla TMDB + AniList.
        final useTmdb = _tmdbSearch && _searchType != 'anime';
        List<MediaItem>? results;
        var hasMore = false;
        String? warning;
        if (_searchType == 'anime' || _searchType == 'all') {
          try {
            final r = await AniListApi().searchAnime(q, page: page);
            if (r.items.isNotEmpty) {
              if (_searchType == 'anime') {
                results = r.items;
                hasMore = r.hasMore;
              } else {
                // Todos: AniList entra junto do TMDB abaixo.
                results = r.items;
                hasMore = r.hasMore;
              }
            }
          } catch (_) {
            if (_searchType == 'anime') results = null;
          }
        }
        if (useTmdb) {
          try {
            final kind = switch (_searchType) {
              'movie' => 'movie',
              'tv' => 'tv',
              _ => 'multi',
            };
            final r = await TmdbApi(tmdbKeyNotifier.value.trim())
                .searchTitles(kind, q, page: page, language: titleTmdbLanguage);
            if (r.titles.isNotEmpty) {
              final tmdbResults = r.titles.map(mediaItemOfTmdbTitle).toList();
              // Todos: intercala AniList (anime) com TMDB.
              results = results == null
                  ? tmdbResults
                  : [...tmdbResults, ...results];
              hasMore = hasMore || page < r.totalPages;
              if (!more) {
                // Tipo junto do id TMDB: filme e série repetem
                // número, um não pode esconder o outro.
                final seen = {
                  for (final e in results) '${e.endpointType}|${e.tmdbId}',
                };
                final local = await localBase.search(q, _searchType);
                results = [
                  ...results,
                  for (final e in local)
                    if (e.simklId != null &&
                        !seen.contains('${e.endpointType}|${e.tmdbId}'))
                      e,
                ];
              }
            }
          } catch (_) {
            results = null; // cai pro Simkl abaixo
          }
        }
        if (results == null) {
          try {
            results = await api.search(_searchType, q, page: page);
            hasMore = results.length >= 50 && page < 20;
            warning = SimklApi.lastSearchWarning;
          } catch (e) {
            final local = more
                ? const <MediaItem>[]
                : await localBase.search(q, _searchType);
            if (local.isEmpty) rethrow;
            results = local;
            warning =
                'Mostrando a base local do aparelho: o Simkl não '
                'respondeu agora (cota ou rede).';
          }
        }
        // Exibição no idioma configurado mesmo quando a busca
        // achou pelo nome em outro idioma (alternativo): o
        // que veio do Simkl/base local ganha o título
        // localizado do TMDB; o nome buscado fica como
        // alternativo na base local.
        results = await enrichLocalizedTitles(results);
        unawaited(localBase.remember(results));
        if (!mounted) return;
        if (scope != (_effectiveMode, _searchType) || q != _activeQuery) {
          _pendingSearch = true;
          return;
        }
        setState(() {
          _searchItems = more
              ? _appendUnique(_searchItems, results!)
              : results!;
          _searchMoreFailedPage = null;
          _refs = const [];
          if (more) _searchPage++;
          _searchHasMore = hasMore;
          _warning = warning;
        });
      } else if (_effectiveMode == 'streaming') {
        // Streaming (0.1.4): serviços do TMDB filtrados pelo
        // texto; abrir leva à página do serviço.
        final providers = await TmdbApi(tmdbKeyNotifier.value.trim())
            .watchProviders(language: titleTmdbLanguage);
        if (!mounted) return;
        final needle = q.toLowerCase();
        setState(() {
          _refs = [
            for (final pr in providers)
              if (pr.providerId != null &&
                  pr.name.toLowerCase().contains(needle))
                TmdbRef(
                  id: pr.providerId!,
                  name: pr.name,
                  subtitle: 'Serviço de streaming',
                  imagePath: pr.logoPath,
                ),
          ];
          _searchItems = const [];
          _searchHasMore = false;
          _warning = _refs.isEmpty
              ? 'Nenhum serviço com esse nome na região.'
              : null;
        });
      } else if (_effectiveMode == 'lists') {
        // Listas (22/12/2026): três origens honestas.
        // - Link/ID do Simkl abre a lista (só PRO/VIP; a API
        //   não busca por nome e raspar o site é proibido).
        // - Trakt busca lista pública pelo nome (precisa do
        //   Client ID do app; oficial pendente de registro,
        //   ou o colado em Contas → Trakt).
        // - AniList busca usuário público e abre as listas
        //   dele (status + personalizadas), sem login.
        final listId = SimklCustomList.extractListId(q);
        if (listId != null) {
          final list = await api.customList(listId);
          if (!mounted) return;
          setState(() {
            _simklLists[list.id] = list;
            _refs = [
              TmdbRef(
                id: list.id,
                name: list.name,
                subtitle:
                    'Lista do Simkl'
                    '${list.itemCount != null ? ' · ${list.itemCount} títulos' : ''}',
              ),
            ];
            _searchItems = const [];
            _searchHasMore = false;
            _warning = null;
          });
          return;
        }
        final refs = <TmdbRef>[];
        String? warning;
        final trakt = TraktApi(effectiveTraktClientId);
        if (trakt.configured) {
          try {
            for (final list in await trakt.searchLists(q)) {
              _traktLists[list.id] = list;
              refs.add(
                TmdbRef(
                  id: list.id,
                  name: list.name,
                  subtitle:
                      'Lista do Trakt'
                      '${list.userName != null ? ' · de ${list.userName}' : ''}'
                      '${list.itemCount != null ? ' · ${list.itemCount} títulos' : ''}',
                ),
              );
            }
          } catch (e) {
            warning = e.toString();
          }
        } else {
          warning =
              'Busca de listas do Trakt aguardando o registro do '
              'app (Client ID) — cole um seu em Configurações → '
              'Contas → Trakt pra usar já. Abaixo, usuários da '
              'AniList com esse nome.';
        }
        try {
          for (final user in await AniListApi().searchUsers(q)) {
            _anilistUsers[user.id] = user;
            refs.add(
              TmdbRef(
                id: user.id,
                name: user.name,
                subtitle: 'Usuário da AniList · listas públicas',
              ),
            );
          }
        } catch (e) {
          warning ??= e.toString();
        }
        if (!mounted) return;
        setState(() {
          _refs = refs;
          _searchItems = const [];
          _searchHasMore = false;
          _warning = warning;
        });
      } else {
        final r = await TmdbApi(tmdbKeyNotifier.value.trim()).searchRefs(
          _effectiveMode,
          q,
          page: more ? _searchPage + 1 : 1,
          language: titleTmdbLanguage,
        );
        if (!mounted) return;
        if (scope != (_effectiveMode, _searchType) || q != _activeQuery) {
          _pendingSearch = true;
          return;
        }
        setState(() {
          _refs = more ? [..._refs, ...r.refs] : r.refs;
          _searchItems = const [];
          _searchTotalPages = r.totalPages;
          if (more) _searchPage++;
          _searchHasMore = _searchPage < _searchTotalPages;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          if (more && (_searchItems.isNotEmpty || _refs.isNotEmpty)) {
            _searchMoreFailedPage = _searchPage + 1;
            _warning =
                'Não deu para carregar mais agora. '
                'Toque em Carregar mais para tentar de novo.';
          } else {
            _error = e.toString();
          }
        });
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
        if (_pendingSearch && _searching) {
          _pendingSearch = false;
          _search();
        } else if (_pendingDiscover && !_searching) {
          _pendingDiscover = false;
          _loadDiscover();
        } else if (_pendingSearchMore &&
            _searching &&
            _searchHasMore &&
            _searchMoreFailedPage == null) {
          _pendingSearchMore = false;
          _search(more: true);
        }
      }
    }
  }

  void _openRef(TmdbRef ref) {
    if (_effectiveMode == 'lists') {
      final subtitle = ref.subtitle ?? '';
      Navigator.of(context).push(
        fadeSlideRoute(
          builder: (_) => subtitle.startsWith('Lista do Trakt')
              ? TraktListPage(list: _traktLists[ref.id]!)
              : subtitle.startsWith('Usuário da AniList')
              ? AniListUserListsPage(user: _anilistUsers[ref.id]!)
              : SimklListPage(ref: ref, initial: _simklLists[ref.id]),
        ),
      );
    } else if (_effectiveMode == 'streaming') {
      Navigator.of(context).push(
        fadeSlideRoute(
          builder: (_) => ProviderPage(
            provider: WatchProviderInfo(
              providerId: ref.id,
              name: ref.name,
              logoPath: ref.imagePath,
              kind: 'flatrate',
            ),
          ),
        ),
      );
    } else if (_effectiveMode == 'people') {
      Navigator.of(context).push(
        fadeSlideRoute(
          builder: (_) => PersonPage(
            member: CastMember(
              name: ref.name,
              id: ref.id,
              profilePath: ref.imagePath,
            ),
          ),
        ),
      );
    } else {
      Navigator.of(context).push(
        fadeSlideRoute(
          builder: (_) => TmdbRefPage(kind: _effectiveMode, ref: ref),
        ),
      );
    }
  }

  // Filtros do Descobrir aplicados ao resultado da busca (local).
  static String _norm(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  bool _genreMatches(MediaItem item) {
    if (_searchAll || _f.genre == 'all') return true;
    const aliases = {
      'sciencefiction': {'sciencefiction', 'scifi'},
      'scifi': {'scifi', 'sciencefiction'},
      'koreandrama': {'koreandrama', 'drama'},
    };
    final wanted = aliases[_norm(_f.genre)] ?? {_norm(_f.genre)};
    return [...item.genres, ...item.tags].any((g) => wanted.contains(_norm(g)));
  }

  bool _formatMatches(MediaItem item) {
    if (_searchAll) return true;
    final raw = item.animeType?.toLowerCase();
    if (_f.type == 'anime' && _f.animeType != 'all') {
      if (raw == null || raw.isEmpty) return false;
      final want = _f.animeType.replaceAll(RegExp(r's$'), '');
      return raw.replaceAll(RegExp(r's$'), '') == want;
    }
    if (_f.type == 'tv' && _f.tvType != 'all') {
      if (raw == null || raw.isEmpty) return true; // formato desconhecido
      return _norm(raw) == _norm(_f.tvType);
    }
    return true;
  }

  bool _countryMatches(MediaItem item) =>
      _f.country == 'all' || countryMatchesCode(item.country, _f.country);

  /// Descobrir visível: com "ocultar biblioteca" ligado, some o
  /// que já está na biblioteca (união local+Simkl, mesmo selo da
  /// capa) — vale pra fonte que for (Simkl, TMDB ou base local),
  /// porque o corte é na exibição, sobre o já carregado.
  List<MediaItem> get _visibleDiscoverItems {
    var items = _f.hideInLibrary
        ? SimklApi.withoutLibraryItems(
            _items,
            SimklApi.libraryKeysNotifier.value,
          )
        : _items;
    if (_f.localizedOnly) {
      final lang = localizationTarget.language;
      items = items.where((i) => i.hasLocalizedTitleFor(lang)).toList();
    }
    if (_f.ageRating != null) {
      items = items.map(withKnownCertification).where(_f.ageMatches).toList();
    }
    return organizeItems(
      profileVisibleItems(items, explicitAdultOptIn: _f.isAdultOptIn),
      _f.sort,
    );
  }

  bool _passesSearchFilters(MediaItem item) {
    if (profileVisibleItems([
      item,
    ], explicitAdultOptIn: _f.isAdultOptIn).isEmpty) {
      return false;
    }
    if (_f.hasTag &&
        ![...item.genres, ...item.tags].any((g) => _norm(g) == _norm(_f.tag)) &&
        !(_f.isAdultTag && (item.certificationAge ?? 0) >= 18)) {
      return false;
    }
    if (_f.hideInLibrary &&
        SimklApi.isInLibrary(item, SimklApi.libraryKeysNotifier.value)) {
      return false;
    }
    if (_f.localizedOnly &&
        !item.hasLocalizedTitleFor(localizationTarget.language)) {
      return false;
    }
    if (!_f.ageMatches(withKnownCertification(item))) return false;
    if (!_f.yearMatches(item.year)) return false;
    if (_f.minRating != null && (item.rating ?? 0) < _f.minRating!) {
      return false;
    }
    return _genreMatches(item) && _formatMatches(item) && _countryMatches(item);
  }

  /// Busca mesclada (Leandro, 19/12/2026): resultados
  /// Simkl/TMDB + extensões numa grade só, unificados pelo ID
  /// (IMDb/Kitsu/MAL/TMDB) ou título+ano, filtrados pelo
  /// filtro completo do app. Hierarquia de metadado:
  /// TMDB → Simkl → extensão (anime: Simkl na frente); o que
  /// só a extensão tem entra com o meta dela, sem rastreio.
  /// Fonte forçada nos filtros: só aquela fonte aparece.
  List<MediaItem> get _filteredSearchItems {
    final source = discoverSourceNotifier.value;
    final forcedExt = source.startsWith('ext:') ? source.substring(4) : null;
    final base = (forcedExt != null || source == 'extension')
        ? const <MediaItem>[]
        : _searchItems.where(_passesSearchFilters).toList();
    if (source == 'simkl' || source == 'tmdb') {
      return organizeItems(base, _f.sort);
    }
    final ext = _extSearch;
    if (ext == null || ext.isEmpty) return organizeItems(base, _f.sort);
    String keyOf(MediaItem i) {
      for (final k in ['imdb', 'kitsu', 'mal', 'tmdb']) {
        final v = i.ids[k];
        if (v != null && v.isNotEmpty) return '$k:$v';
      }
      return 't:${_norm(i.title)}:${i.year ?? ''}';
    }

    final byKey = <String, int>{};
    final out = <MediaItem>[];
    for (final item in base) {
      byKey[keyOf(item)] = out.length;
      out.add(item);
    }
    for (final group in ext.groups) {
      if (forcedExt != null && group.addonName != forcedExt) continue;
      for (final item in group.items) {
        if (!_passesSearchFilters(item)) continue;
        final key = keyOf(item);
        final at = byKey[key];
        if (at == null) {
          byKey[key] = out.length;
          out.add(item);
        } else {
          // Mesmo título: unifica, selo ganha a extensão atrás
          // de quem fornece o metadado.
          final existing = out[at];
          final merged = <String>[
            ...existing.effectiveSources,
            if (!existing.effectiveSources.contains('extension')) 'extension',
          ];
          out[at] = existing.withSources(
            merged,
            iconUrl: item.extensionIconUrl,
          );
        }
      }
    }
    return organizeItems(out, _f.sort);
  }

  /// Gêneros da busca: só os que existem nos dois serviços.
  /// TV no TMDB não tem aventura/fantasia/terror/romance/
  /// suspense separados (nem dorama/minissérie, que são do
  /// Simkl); anime é território Simkl, mantém tudo.
  /// Gêneros do filtro APLICADO (resumo, envio da busca).
  List<(String, String)> get _genreOptions =>
      _genreOptionsFor(_f, searchAll: _searchAll);

  /// [searchAll] vem de quem chama: painel passa o rascunho,
  /// o resto passa o aplicado — rascunho descartado não pode
  /// mudar o vocabulário de gênero fora do painel.
  List<(String, String)> _genreOptionsFor(
    DiscoverFilters f, {
    required bool searchAll,
  }) {
    // Em Todos, vocabulário comum (o de filme, que os três
    // serviços entendem com o mapa de cada um).
    final base = _genres[searchAll ? 'movie' : f.type]!;
    // Hentai não é gênero do endpoint Simkl: entra como tag
    // explícita, só em perfil adulto (opt-in), nunca infantil.
    final all = (!searchAll && f.type == 'anime' && !profileStore.active.kid)
        ? [...base, ('tag:Hentai', 'Hentai')]
        : base;
    if (!_searching || f.type != 'tv') return all;
    const simklOnly = {
      'adventure',
      'fantasy',
      'horror',
      'korean-drama',
      'mini-series',
      'romance',
      'thriller',
    };
    return [
      for (final g in all)
        if (!simklOnly.contains(g.$1)) g,
    ];
  }

  Widget _dropdown<T>({
    required T value,
    required List<(T, String)> options,
    required ValueChanged<T> onChanged,
  }) {
    return TvFocusFrame(
      radius: 20,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 168),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          border: Border.all(
            color: Theme.of(context).colorScheme.onSurface
                .withValues(alpha: 0.24),
          ),
          borderRadius: BorderRadius.circular(appSettings.geoRadius(20)),
        ),
        child: DropdownButton<T>(
          value: value,
          isDense: true,
          iconSize: 18,
          isExpanded: true,
          underline: const SizedBox.shrink(),
          style: TextStyle(
            fontSize: 13,
            color: Theme.of(context).colorScheme.onSurface,
          ),
          dropdownColor: Theme.of(context).colorScheme.surfaceContainerHigh,
          items: [
            for (final o in options)
              DropdownMenuItem(value: o.$1, child: Text(o.$2)),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }

  Widget _choice(
    String label,
    bool selected,
    VoidCallback onPick, {
    FocusNode? focusNode,
  }) {
    // Chip do tema não tem borda de foco: moldura padrão por
    // fora, senão o controle anda invisível nos filtros.
    return TvFocusFrame(
      exactRadius: appSettings.geometry.radii.chip,
      child: ChoiceChip(
        focusNode: focusNode,
        label: Text(label, style: const TextStyle(fontSize: 13)),
        selected: selected,
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        labelPadding: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        onSelected: (_) => onPick(),
      ),
    );
  }

  /// Quantos filtros fora do padrão (badge no botão Filtros:
  /// no estreito não há resumo, então o estado precisa ser
  /// visível sem abrir o painel).
  int get _activeFilterCount => [
    _f.genre != 'all',
    _f.hasTag,
    _f.year != null,
    _f.country != 'all',
    _f.network != 'all',
    _f.animeType != 'all',
    _f.tvType != 'all',
    _f.sort != 'popular-this-month',
    _f.minRating != null,
    _f.ageRating != null,
    _f.hideInLibrary,
    _f.localizedOnly,
    discoverSourceNotifier.value != 'auto',
    _appliedExtCategory.isNotEmpty,
  ].where((active) => active).length;

  /// Contagem de resultados, discreta na linha do topo (antes
  /// era uma linha própria entre os filtros e a grade).
  String? get _countText {
    if (_effectiveMode != 'titles') return null;
    if (_searching) {
      final items = _filteredSearchItems;
      if (items.isEmpty) return null;
      return '${items.length} resultado${items.length == 1 ? '' : 's'} '
          'para “$_activeQuery”'
          '${items.length != _searchItems.length ? ' (filtros aplicados)' : ''}';
    }
    final visible = _visibleDiscoverItems;
    if (visible.isEmpty) return null;
    return _total == null
        ? '${visible.length} títulos'
        : '${visible.length} de $_total títulos'
              '${_f.minRating != null ? ' (nota filtrada nos carregados)' : ''}'
              '${_f.hideInLibrary ? ' (sem minha biblioteca)' : ''}'
              '${_f.localizedOnly ? ' (localizados)' : ''}'
              '${_f.ageRating != null ? ' (faixa nos carregados)' : ''}';
  }

  /// Aviso/erro discreto na linha do topo: ícone (e rótulo
  /// curto no largo), texto completo no tooltip, toque =
  /// atualizar/tentar de novo. Antes ocupava uma linha
  /// inteira só pra avisar da base local.
  Widget _statusButton(BuildContext context, {required bool wide}) {
    final warning = _warning;
    final error = _error;
    if (warning == null && error == null) return const SizedBox.shrink();
    final isError = error != null;
    final message = error ?? warning!;
    final short = isError
        ? 'Erro'
        : message.toLowerCase().contains('base local')
        ? 'Base local'
        : 'Aviso';
    final retry = _loading ? null : (_searching ? _search : _loadDiscover);
    final color = isError
        ? Theme.of(context).colorScheme.error
        : Theme.of(context).colorScheme.onSurfaceVariant;
    return Tooltip(
      message:
          '$message\nToque para ${isError ? 'tentar de novo' : 'atualizar'}.',
      child: wide
          ? TextButton.icon(
              onPressed: retry,
              icon: Icon(
                isError ? Icons.error_outline : Icons.schedule_outlined,
                size: 18,
                color: color,
              ),
              label: Text(short, style: TextStyle(color: color)),
            )
          : IconButton(
              onPressed: retry,
              tooltip: null,
              icon: Icon(
                isError ? Icons.error_outline : Icons.schedule_outlined,
                size: 20,
                color: color,
              ),
            ),
    );
  }

  /// Rótulo de grupo dentro do painel (Tipo / Refinar /
  /// Formato): varredura rápida a 3 m da TV, sem virar outra
  /// tela — referência Stremio/Plex de filtros agrupados.
  Widget _panelLabel(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelLarge
          ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
    ),
  );

  /// Painel flutuante de filtros: flutua por cima dos
  /// resultados logo abaixo da barra fixa, sem empurrar o
  /// conteúdo. Abre/fecha só pelo botão Filtros, voltar ou
  /// tocar fora — nada automático ao rolar/navegar.
  /// Switch compacto do painel: rótulo e switch na mesma
  /// linha, sem subtítulo ocupando outra.
  Widget _panelSwitch({
    required Key key,
    required String label,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return TvFocusFrame(
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(appSettings.geoRadius(12)),
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: const TextStyle(fontSize: 13)),
              const SizedBox(width: 6),
              ExcludeFocus(
                child: Switch(
                  value: value,
                  onChanged: onChanged,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Extra da extensão com o gênero do app já mapeado: extra
  /// genre/gênero/categoria é o MESMO filtro do painel, então
  /// não duplica dropdown — o gênero escolhido vira valor do
  /// extra quando a extensão declara opção equivalente
  /// (sinônimo/idioma: action = Ação).
  Map<String, String> _extExtraWithGenre() {
    final out = {..._appliedExtExtra};
    if (_f.genre == 'all' && !_f.hasTag) return out;
    const genreLabels = {
      'action': ['action', 'ação', 'acao'],
      'adventure': ['adventure', 'aventura'],
      'animation': ['animation', 'animação', 'animacao'],
      'comedy': ['comedy', 'comédia', 'comedia'],
      'crime': ['crime'],
      'documentary': ['documentary', 'documentário', 'documentario'],
      'drama': ['drama'],
      'family': ['family', 'família', 'familia'],
      'fantasy': ['fantasy', 'fantasia'],
      'history': ['history', 'história', 'historia'],
      'horror': ['horror', 'terror'],
      'hentai': ['hentai'],
      'ecchi': ['ecchi'],
      'harem': ['harem', 'harém'],
      'music': ['music', 'música', 'musica'],
      'mystery': ['mystery', 'mistério', 'misterio'],
      'romance': ['romance'],
      'science-fiction': [
        'science-fiction',
        'science fiction',
        'sci-fi',
        'ficção científica',
        'ficcao cientifica',
      ],
      'sci-fi': ['sci-fi', 'science-fiction', 'ficção científica'],
      'thriller': ['thriller', 'suspense'],
      'war': ['war', 'guerra'],
      'western': ['western', 'faroeste'],
    };
    final wanted =
        genreLabels[_f.hasTag ? _f.tag.toLowerCase() : _f.genre] ??
        [_f.hasTag ? _f.tag.toLowerCase() : _f.genre];
    for (final addon in addonStore.enabled) {
      for (final catalog in addon.manifest.catalogs) {
        for (final extra in catalog.extra) {
          if (unifiedExtraName(extra.name) != 'genre') continue;
          for (final option in extra.options) {
            if (wanted.contains(option.trim().toLowerCase())) {
              out[extra.name] = option;
              return out;
            }
          }
        }
      }
    }
    return out;
  }

  /// Categoria + filtros próprios da extensão fonte: categoria
  /// é o catálogo que ela oferece (Todos ou um só, tipo
  /// unificado no rótulo); extra com opções vira dropdown no
  /// mesmo painel, fora o que já é filtro do app (gênero).
  List<Widget> _extExtraPanel(BuildContext context) {
    final name = _draftSource.substring(4);
    InstalledAddon? addon;
    for (final a in addonStore.enabled) {
      if (a.manifest.name == name) addon = a;
    }
    if (addon == null) return const [];
    final categories = <String, String>{};
    final extras = <String, List<String>>{};
    for (final catalog in addon.manifest.catalogs) {
      if (catalogIsAddonStore(catalog) || isLiveCatalog(catalog)) {
        continue;
      }
      final label =
          '${catalog.name ?? catalog.id} · '
          '${unifiedCatalogTypeLabel(catalog.type)}';
      categories.putIfAbsent(catalogCategoryKey(catalog), () => label);
      for (final extra in catalog.extra) {
        if (extra.name == 'search' || extra.name == 'skip') continue;
        if (unifiedExtraName(extra.name) == 'genre') continue;
        if (extra.options.isEmpty) continue;
        final list = extras.putIfAbsent(extra.name, () => []);
        for (final o in extra.options) {
          if (!list.contains(o)) list.add(o);
        }
      }
    }
    if (categories.isEmpty && extras.isEmpty) return const [];
    return [
      const SizedBox(height: 8),
      _panelLabel(context, 'Categoria de $name'),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (categories.isNotEmpty)
            _dropdown<String>(
              value: categories.containsKey(_draftExtCategory)
                  ? _draftExtCategory
                  : '',
              options: [
                ('', 'Todos'),
                for (final e in categories.entries) (e.key, e.value),
              ],
              onChanged: (v) => setState(() => _draftExtCategory = v),
            ),
          for (final entry in extras.entries)
            _dropdown<String>(
              value: _draftExtExtra[entry.key] ?? '',
              options: [
                ('', '${entry.key}: todos'),
                for (final o in entry.value) (o, o),
              ],
              onChanged: (v) => setState(() {
                if (v.isEmpty) {
                  _draftExtExtra.remove(entry.key);
                } else {
                  _draftExtExtra[entry.key] = v;
                }
              }),
            ),
        ],
      ),
    ];
  }

  Widget _filtersPanel(
    BuildContext context,
    String mode,
    List<(int, String)> years, {
    required double maxHeight,
  }) {
    final f = _panelFilters;
    final searchAll = _draftSearchAll;
    final genreOptions = _genreOptionsFor(f, searchAll: searchAll);
    // Raio e respiro combinam: padding menor que a curva fazia
    // Tipo/Sem/Aplicar encostarem nos cantos arredondados.
    final panelRadius = appSettings.geometry.radii.panel;
    final panelInset = panelRadius.clamp(22.0, 28.0);
    Widget wrap(List<Widget> children) => Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: children,
    );
    return FocusScope(
      node: _panelScopeNode,
      child: Focus(
        canRequestFocus: false,
        onFocusChange: (hasFocus) => _panelHasFocus = hasFocus,
        onKeyEvent: _onPanelKey,
        child: Material(
          key: const ValueKey('discover-filters-panel'),
          elevation: 8,
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(panelRadius),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      panelInset,
                      panelInset,
                      panelInset,
                      4,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _panelLabel(context, 'Tipo'),
                        wrap([
                          _choice(
                            'Todos',
                            mode == 'titles' && searchAll,
                            () => _draftSelectType('all'),
                            focusNode: _typeFocusNodes['all'],
                          ),
                          for (final t in const [
                            ('movie', 'Filmes'),
                            ('tv', 'Séries'),
                            ('anime', 'Anime'),
                          ])
                            _choice(
                              t.$2,
                              mode == 'titles' && !searchAll && f.type == t.$1,
                              () => _draftSelectType(t.$1),
                              focusNode: _typeFocusNodes[t.$1],
                            ),
                          ...[
                            // Traço separador (0.1.4): tipos sem
                            // busca à esquerda, só-busca à direita,
                            // espaçamento igual dos dois lados.
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 2,
                              ),
                              child: Text(
                                '—',
                                style: TextStyle(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            for (final m in _modes.skip(1))
                              _choice(
                                m.$2,
                                mode == m.$1,
                                () => _draftSelectMode(m.$1),
                                focusNode: _typeFocusNodes[m.$1],
                              ),
                          ],
                        ]),
                        if (mode == 'titles') ...[
                          const SizedBox(height: 8),
                          _panelLabel(context, 'Fonte de pesquisa'),
                          // Mesclado é o padrão sempre; forçar uma
                          // fonte é escolha explícita aqui dentro
                          // (Leandro, 19/12/2026 — na barra, um
                          // botão sempre aceso matava a mesclagem).
                          wrap([
                            _choice(
                              'Mesclado',
                              _draftSource == 'auto',
                              () => setState(() => _draftSource = 'auto'),
                            ),
                            _choice(
                              'Simkl',
                              _draftSource == 'simkl',
                              () => setState(() => _draftSource = 'simkl'),
                            ),
                            _choice(
                              'TMDB',
                              _draftSource == 'tmdb',
                              () => setState(() => _draftSource = 'tmdb'),
                            ),
                            for (final addon in addonStore.enabled)
                              if (addon.manifest.catalogs.isNotEmpty)
                                _choice(
                                  addon.manifest.name,
                                  _draftSource == 'ext:${addon.manifest.name}',
                                  () => setState(() {
                                    _draftSource = 'ext:${addon.manifest.name}';
                                    _draftExtCategory = '';
                                    _draftExtExtra = {};
                                  }),
                                ),
                          ]),
                          // Filtros próprios da extensão: só
                          // quando ela é a fonte escolhida.
                          if (_draftSource.startsWith('ext:'))
                            ..._extExtraPanel(context),
                          const SizedBox(height: 8),
                          // Organizar é separado de filtrar
                          // (rótulos próprios, mesma linha
                          // compacta): combina com qualquer filtro.
                          Wrap(
                            spacing: 16,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                'Organizar',
                                style: Theme.of(context).textTheme.labelLarge,
                              ),
                              _dropdown<String>(
                                value: f.sort,
                                options: _sorts,
                                onChanged: (v) =>
                                    _updateDraft(f.copyWith(sort: v)),
                              ),
                              Text(
                                'Filtrar',
                                style: Theme.of(context).textTheme.labelLarge,
                              ),
                              _panelSwitch(
                                key: const ValueKey('hide-in-library-toggle'),
                                label: 'Ocultar minha biblioteca',
                                value: f.hideInLibrary,
                                onChanged: (v) =>
                                    _updateDraft(f.copyWith(hideInLibrary: v)),
                              ),
                              _panelSwitch(
                                key: const ValueKey('localized-only-toggle'),
                                label: 'Localizado (${localizationTarget.tag})',
                                value: f.localizedOnly,
                                onChanged: (v) =>
                                    _updateDraft(f.copyWith(localizedOnly: v)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          wrap([
                            _dropdown<String>(
                              value: f.hasTag
                                  ? 'tag:${f.tag}'
                                  : genreOptions.any((g) => g.$1 == f.genre)
                                  ? f.genre
                                  : 'all',
                              options: genreOptions,
                              onChanged: (v) => _updateDraft(
                                v.startsWith('tag:')
                                    ? f.copyWith(
                                        genre: 'all',
                                        tag: v.substring(4),
                                      )
                                    : f.copyWith(genre: v, clearTag: true),
                              ),
                            ),
                            _dropdown<int>(
                              // Década vem codificada negativa (-2010).
                              value: f.year == null
                                  ? 0
                                  : (f.yearIsDecade ? -f.year! : f.year!),
                              options: years,
                              onChanged: (v) => _updateDraft(
                                v == 0
                                    ? f.copyWith(clearYear: true)
                                    : f.copyWith(
                                        year: v.abs(),
                                        yearIsDecade: v < 0,
                                      ),
                              ),
                            ),
                            if (searchAll || f.type != 'anime')
                              _dropdown<String>(
                                value: f.country,
                                options: _countries,
                                onChanged: (v) =>
                                    _updateDraft(f.copyWith(country: v)),
                              ),
                            if (!searchAll &&
                                !_searching &&
                                _networks.containsKey(f.type))
                              _dropdown<String>(
                                value: f.network,
                                options: _networks[f.type]!,
                                onChanged: (v) =>
                                    _updateDraft(f.copyWith(network: v)),
                              ),
                            _dropdown<int>(
                              // Faixa etária: infantil só até o teto
                              // do perfil; 18 só adulto (opt-in).
                              value:
                                  (f.ageRating == null ||
                                      (profileStore.active.kid &&
                                          f.ageRating! >
                                              (profileStore.active.ageCeiling ??
                                                  0)))
                                  ? -1
                                  : f.ageRating!,
                              options: [
                                (-1, 'Qualquer faixa'),
                                (0, 'Livre'),
                                for (final age in const [10, 12, 14, 16, 18])
                                  if (!profileStore.active.kid ||
                                      age <=
                                          (profileStore.active.ageCeiling ?? 0))
                                    (age, '$age anos'),
                              ],
                              onChanged: (v) => _updateDraft(
                                v < 0
                                    ? f.copyWith(clearAgeRating: true)
                                    : f.copyWith(ageRating: v),
                              ),
                            ),
                            _dropdown<double>(
                              value: f.minRating ?? 0,
                              options: const [
                                (0.0, 'Qualquer nota'),
                                (5.0, 'Nota 5+'),
                                (6.0, 'Nota 6+'),
                                (7.0, 'Nota 7+'),
                                (8.0, 'Nota 8+'),
                                (9.0, 'Nota 9+'),
                              ],
                              onChanged: (v) => _updateDraft(
                                v == 0
                                    ? f.copyWith(clearRating: true)
                                    : f.copyWith(minRating: v),
                              ),
                            ),
                          ]),
                          if (!searchAll &&
                              (!_searching || f.type == 'anime') &&
                              (f.type == 'anime' || f.type == 'tv')) ...[
                            const Divider(height: 28),
                            _panelLabel(context, 'Formato'),
                            wrap([
                              for (final t
                                  in (f.type == 'anime'
                                      ? const [
                                          ('all', 'Todos os formatos'),
                                          ('tv', 'TV'),
                                          ('movies', 'Filme'),
                                          ('ovas', 'OVA'),
                                          ('onas', 'ONA'),
                                          ('specials', 'Especial'),
                                          ('music', 'Música'),
                                        ]
                                      : const [
                                          ('all', 'Todos os formatos'),
                                          ('series', 'Série'),
                                          ('mini-series', 'Minissérie'),
                                          ('specials', 'Especial'),
                                        ]))
                                _choice(
                                  t.$2,
                                  (f.type == 'anime'
                                          ? f.animeType
                                          : f.tvType) ==
                                      t.$1,
                                  () => _updateDraft(
                                    f.type == 'anime'
                                        ? f.copyWith(animeType: t.$1)
                                        : f.copyWith(tvType: t.$1),
                                  ),
                                ),
                            ]),
                          ],
                        ],
                      ],
                    ),
                  ),
                ),
                // Rodapé fixo: Aplicar sempre visível, mesmo no
                // compacto com o painel rolando.
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    panelInset,
                    4,
                    panelInset,
                    panelInset,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Divider(height: 20),
                      // Rodapé numa linha só: estado à esquerda,
                      // ações à direita.
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _draftDirty
                                  ? 'Alterações pendentes'
                                  : 'Sem alterações pendentes',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                            ),
                          ),
                          TextButton(
                            onPressed: _clearDraft,
                            style: TextButton.styleFrom(
                              minimumSize: const Size(0, 48),
                            ),
                            child: const Text('Limpar'),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.icon(
                            onPressed: _confirmFilters,
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 48),
                            ),
                            icon: const Icon(Icons.check, size: 18),
                            label: const Text('Aplicar filtros'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        appSettings,
        tmdbKeyNotifier,
        tmdbFeaturesNotifier,
        discoverSourceNotifier,
        TmdbApi.lastStatus,
        SimklApi.rateLimitNotifier,
        // Biblioteca mudou (marcou/removeu): grade re-filtra na
        // hora com "ocultar biblioteca" ligado.
        SimklApi.libraryKeysNotifier,
        simklAuth,
      ]),
      builder: (context, _) {
        final mode = _effectiveMode;
        final wide = MediaQuery.sizeOf(context).width >= 900;
        final narrow = MediaQuery.sizeOf(context).width < 600;
        final pad = wide ? 24.0 : 16.0;
        final currentYear = DateTime.now().year;
        final years = <(int, String)>[
          (0, 'Qualquer ano'),
          for (var d = (currentYear ~/ 10) * 10; d >= 1960; d -= 10)
            (-d, 'Anos $d'),
          // Anunciados do ano que vem também entram.
          for (var y = currentYear + 1; y >= 1960; y--) (y, '$y'),
        ];
        return PopScope(
          // Voltar recua um nível por vez (padrão TV): painel
          // aberto fecha; no modo TV, depois o foco vai pra
          // navegação; já na navegação, voltar é o normal.
          canPop: !_interceptBack,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && !shellBackJustHandled) {
              shellBackHandledMicros = DateTime.now().microsecondsSinceEpoch;
              _handleBack();
            }
          },
          // Sem AppBar/título próprio: o cabeçalho do app já
          // identifica a aba. Barra fixa de uma linha (busca +
          // Filtros logo ao lado da busca + resumo/aviso) no
          // lugar da antiga linha "Descobrir"; os filtros
          // abrem num painel flutuante sobre os resultados,
          // sem empurrar o conteúdo e sem abrir/fechar sozinho
          // ao rolar ou navegar.
          child: Scaffold(
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (mode == 'titles')
                  LoginInvite(
                    text: addonStore.enabled.isEmpty
                        ? 'Buscar e descobrir no Simkl pedem login '
                              '(regra atual do Simkl). Com uma '
                              'extensão instalada, a busca dela '
                              'funciona sem login e sem chave. Em '
                              'alta e calendário na Início são '
                              'abertos.'
                        : 'Você já busca e descobre pelas suas '
                              'extensões, sem login e sem chave. '
                              'Entrar no Simkl soma o catálogo '
                              'dele e sincroniza sua lista.',
                  ),
                Padding(
                  padding: EdgeInsets.fromLTRB(pad, 10, pad, 10),
                  child: Row(
                    children: [
                      if (!widget.embedded)
                        IconButton(
                          icon: const Icon(Icons.arrow_back),
                          tooltip: 'Voltar',
                          onPressed: () => Navigator.of(context).maybePop(),
                        ),
                      Expanded(
                        flex: 3,
                        child: TvTextField(
                          controller: _controller,
                          focusNode: _focusNode,
                          textInputAction: TextInputAction.search,
                          onSubmitted: (_) => _submitSearch(),
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            hintText: _hint,
                            prefixIcon: const Icon(Icons.search),
                            suffixIcon: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (_controller.text.isNotEmpty)
                                  IconButton(
                                    icon: const Icon(Icons.close),
                                    tooltip: 'Limpar busca',
                                    onPressed: _clearSearch,
                                  ),
                                // No estreito o Enter do teclado
                                // busca; a seta roubava largura
                                // do seletor de fonte.
                                if (!narrow)
                                  IconButton(
                                    icon: const Icon(Icons.arrow_forward),
                                    tooltip: 'Buscar',
                                    onPressed: _submitSearch,
                                  ),
                              ],
                            ),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Badge(
                        isLabelVisible: _activeFilterCount > 0,
                        label: Text('$_activeFilterCount'),
                        // Estreito: Filtros só ícone (tooltip diz o
                        // nome) pra caber busca + seletor de fonte.
                        child: Tooltip(
                          message: 'Filtros',
                          child: _filtersOpen
                              ? FilledButton.tonalIcon(
                                  focusNode: _filtersButtonFocusNode,
                                  onPressed: _toggleFilters,
                                  icon: const Icon(Icons.expand_less, size: 18),
                                  label: narrow
                                      ? const SizedBox.shrink()
                                      : const Text('Filtros'),
                                )
                              : OutlinedButton.icon(
                                  focusNode: _filtersButtonFocusNode,
                                  onPressed: _toggleFilters,
                                  icon: const Icon(Icons.tune, size: 18),
                                  label: narrow
                                      ? const SizedBox.shrink()
                                      : const Text('Filtros'),
                                ),
                        ),
                      ),
                      _statusButton(context, wide: wide),
                      if (wide)
                        Flexible(
                          flex: 2,
                          fit: FlexFit.loose,
                          child: Padding(
                            padding: const EdgeInsets.only(left: 12),
                            child: Text(
                              [_filterSummary, ?_countText].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                            ),
                          ),
                        ),
                      if (wide &&
                          (!_f.isDefault || !_searchAll) &&
                          !_filtersOpen)
                        IconButton(
                          icon: const Icon(
                            Icons.filter_alt_off_outlined,
                            size: 20,
                          ),
                          tooltip: 'Limpar filtros',
                          onPressed: _clearAppliedFilters,
                        ),
                    ],
                  ),
                ),
                if (_historyOpen && _history.isNotEmpty)
                  Padding(
                    // Dentro da janela, sem encostar na borda.
                    padding: EdgeInsets.fromLTRB(pad, 0, pad, 10),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: 560,
                          maxHeight: 288,
                        ),
                        child: Material(
                          elevation: 4,
                          borderRadius: BorderRadius.circular(
                            appSettings.geoRadius(12),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: ListView(
                            shrinkWrap: true,
                            children: [
                              for (final h in _history)
                                ListTile(
                                  dense: true,
                                  leading: const Icon(Icons.history, size: 18),
                                  title: Text(
                                    h,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  trailing: IconButton(
                                    icon: const Icon(Icons.close, size: 16),
                                    tooltip: 'Apagar do histórico',
                                    onPressed: () {
                                      setState(
                                        () => _history = [
                                          for (final e in _history)
                                            if (e != h) e,
                                        ],
                                      );
                                      unawaited(_saveHistory());
                                    },
                                  ),
                                  onTap: () {
                                    _controller.text = h;
                                    _submitSearch();
                                  },
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                if (narrow)
                  Padding(
                    padding: EdgeInsets.fromLTRB(pad, 0, pad, 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _filterSummary,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, stackConstraints) => Stack(
                      children: [
                        Positioned.fill(child: _results(context, mode, pad)),
                        if (_loading)
                          const Positioned(
                            top: 0,
                            left: 0,
                            right: 0,
                            child: LinearProgressIndicator(minHeight: 2),
                          ),
                        if (_filtersOpen) ...[
                          Positioned.fill(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: _closeFilters,
                              child: ColoredBox(
                                color: Theme.of(context).colorScheme.scrim
                                    .withValues(alpha: 0.35),
                              ),
                            ),
                          ),
                          Positioned(
                            top: 8,
                            left: pad,
                            right: pad,
                            child: _filtersPanel(
                              context,
                              _panelMode,
                              years,
                              // Cabe na área de resultados: rodapé
                              // Aplicar nunca cai fora da tela.
                              maxHeight: (stackConstraints.maxHeight * 0.78)
                                  .clamp(0, 640),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Estado vazio. Com [onLoadMore] (há próxima página, mas
  /// esta veio vazia/filtrada por inteiro) mostra o botão:
  /// sem ele a tela era um beco sem saída, sem como pedir a
  /// página seguinte.
  Widget _empty(String text, {VoidCallback? onLoadMore}) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text, textAlign: TextAlign.center),
          if (onLoadMore != null) ...[
            const SizedBox(height: 16),
            FilledButton.tonal(
              onPressed: _loading ? null : onLoadMore,
              child: Text(_loading ? 'Carregando…' : 'Carregar mais'),
            ),
          ],
        ],
      ),
    ),
  );

  void _loadMoreSearch() {
    _searchMoreFailedPage = null;
    _search(more: true);
  }

  void _loadMoreDiscover() {
    _discoverMoreFailedPage = null;
    _loadDiscover(more: true);
  }

  Widget _results(BuildContext context, String mode, double pad) {
    if (mode != 'titles') {
      if (_refs.isEmpty) {
        return _empty(
          mode == 'lists'
              ? (_loading
                    ? 'Buscando…'
                    : _error ??
                          'Busque uma lista pública pelo nome no '
                              'Trakt, um usuário da AniList pra ver as '
                              'listas públicas dele, ou cole o link/ID '
                              'de uma lista do Simkl (só abre pra '
                              'conta PRO/VIP).')
              : _searching
              ? (_loading
                    ? 'Buscando…'
                    : 'Nada encontrado para “$_activeQuery”.')
              : 'Busque no TMDB: $_hint',
          onLoadMore: _searching && _searchHasMore ? _loadMoreSearch : null,
        );
      }
      return NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (_searchHasMore &&
              !appSettings.economicMode &&
              n.metrics.axis == Axis.vertical &&
              n.metrics.extentAfter < 800) {
            _loadMoreSearch();
          }
          return false;
        },
        child: ListView.builder(
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: _refs.length + (_searchHasMore ? 1 : 0),
          itemBuilder: (context, i) {
            if (i >= _refs.length) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: FilledButton.tonal(
                    onPressed: _loading
                        ? null
                        : () {
                            _searchMoreFailedPage = null;
                            _search(more: true);
                          },
                    child: Text(_loading ? 'Carregando…' : 'Carregar mais'),
                  ),
                ),
              );
            }
            final ref = _refs[i];
            return ListTile(
              focusNode: i == 0 ? _firstResultFocusNode : null,
              minTileHeight: 56,
              leading: ref.imageUrl == null
                  ? const CircleAvatar(child: Icon(Icons.label_outline))
                  : CircleAvatar(backgroundImage: NetworkImage(ref.imageUrl!)),
              title: Text(ref.name),
              subtitle: (ref.subtitle == null || ref.subtitle!.isEmpty)
                  ? null
                  : Text(ref.subtitle!),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _openRef(ref),
            );
          },
        ),
      );
    }

    if (_searching) {
      final items = _filteredSearchItems;
      if (items.isEmpty) {
        return _empty(
          !simklAuth.isLoggedIn && addonStore.enabled.isEmpty
              ? 'Entre com sua conta do Simkl para buscar — ou '
                    'instale uma extensão, que busca sem login.'
              : _extSearching || _loading
              ? 'Buscando…'
              : _loading
              ? 'Buscando…'
              : _searchItems.isEmpty
              ? 'Nada encontrado para “$_activeQuery”.'
              : 'Nada para “$_activeQuery” com esses filtros. '
                    'Afrouxe um pouco.',
          // Página inteira filtrada fora, mas há mais: saída.
          onLoadMore: _searchHasMore ? _loadMoreSearch : null,
        );
      }
      // Contagem mora discreta na linha do topo (_countText).
      return PosterGrid(
        items: items,
        explicitAdultOptIn: _f.isAdultOptIn,
        firstFocusNode: _firstResultFocusNode,
        onNearEnd: _searchHasMore && !appSettings.economicMode
            ? () => _search(more: true)
            : null,
        footer: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_searchHasMore)
              Align(
                alignment: Alignment.topCenter,
                child: FilledButton.tonal(
                  onPressed: _loading
                      ? null
                      : () {
                          _searchMoreFailedPage = null;
                          _search(more: true);
                        },
                  child: Text(_loading ? 'Carregando…' : 'Carregar mais'),
                ),
              ),
            _extensionSearchSection(context),
          ],
        ),
      );
    }

    final visible = _visibleDiscoverItems;
    if (visible.isEmpty) {
      return _empty(
        _items.isNotEmpty && (_f.hideInLibrary || _f.localizedOnly)
            ? 'Tudo que carregou ficou fora dos filtros ativos '
                  '(biblioteca/Localizado). Carregue mais ou '
                  'desligue o filtro nos Filtros.'
            : !simklAuth.isLoggedIn &&
                  !_tmdbSearch &&
                  addonStore.enabled.isEmpty
            ? 'Entre com sua conta do Simkl para descobrir — ou '
                  'instale uma extensão, que descobre sem login.'
            : _loading || !_started
            ? 'Carregando…'
            : _f.ageRating != null && _items.isNotEmpty
            ? 'Nada da faixa ${_f.ageRatingLabel} nas páginas '
                  'carregadas (só entra classificação conhecida). '
                  'Carregue mais ou afrouxe o filtro.'
            : _f.hasTag
            ? profileStore.active.kid
                  ? 'Conteúdo adulto não aparece em perfil infantil.'
                  : 'Nada encontrado para a tag “${_f.tag}” com esses filtros.'
            : 'Nada com esses filtros. Tente afrouxar um pouco.',
        onLoadMore: _discoverHasMore ? _loadMoreDiscover : null,
      );
    }
    return PosterGrid(
      items: visible,
      explicitAdultOptIn: _f.isAdultOptIn,
      firstFocusNode: _firstResultFocusNode,
      onNearEnd: _discoverHasMore && !appSettings.economicMode
          ? () => _loadDiscover(more: true)
          : null,
      footer: _discoverHasMore
          ? Align(
              alignment: Alignment.topCenter,
              child: FilledButton.tonal(
                onPressed: _loading
                    ? null
                    : () {
                        _discoverMoreFailedPage = null;
                        _loadDiscover(more: true);
                      },
                child: Text(_loading ? 'Carregando…' : 'Carregar mais'),
              ),
            )
          : null,
    );
  }
}

/// Busca local na Minha Lista (título exibido/original/
/// alternativos, sem acento/caixa).
bool librarySearchMatches(MediaItem item, String query) {
  String norm(String v) => v
      .toLowerCase()
      .replaceAll(RegExp(r'[àáâãä]'), 'a')
      .replaceAll(RegExp(r'[èéêë]'), 'e')
      .replaceAll(RegExp(r'[ìíîï]'), 'i')
      .replaceAll(RegExp(r'[òóôõö]'), 'o')
      .replaceAll(RegExp(r'[ùúûü]'), 'u')
      .replaceAll('ç', 'c');
  final q = norm(query.trim());
  if (q.isEmpty) return true;
  final names = [
    item.title,
    ?item.enTitle,
    ?item.localizedTitle,
    for (final a in item.altTitles) a.name,
  ];
  return names.any((n) => norm(n).contains(q));
}

/// Minha Lista no modelo PaginaDeConteudo (Leandro,
/// 19/12/2026): mesma identidade + busca + botão Filtros
/// das páginas de ator/streaming/emissora, com Status
/// (Todos incluso) dentro do pop-up e contagem real —
/// nada de layout antigo com chips soltos nem teto de 100.
class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key});
  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  TitleListFilters _filters = const TitleListFilters(showStatus: true);
  Future<List<MediaItem>>? _future;
  List<MediaItem>? _lastItems;
  bool _wasLoggedIn = simklAuth.isLoggedIn;

  @override
  void initState() {
    super.initState();
    simklAuth.addListener(_onAuth);
    shellTabNotifier.addListener(_onTab);
    libraryStatusRequest.addListener(_onStatusRequest);
    shellRetapTick.addListener(_onRetap);
    _load();
    unawaited(api.loadLocalLibrary());
  }

  @override
  void dispose() {
    simklAuth.removeListener(_onAuth);
    shellTabNotifier.removeListener(_onTab);
    libraryStatusRequest.removeListener(_onStatusRequest);
    shellRetapTick.removeListener(_onRetap);
    super.dispose();
  }

  void _onStatusRequest() {
    final status = libraryStatusRequest.value;
    if (status == null || !mounted) return;
    libraryStatusRequest.value = null;
    setState(() => _filters = _filters.copyWith(status: status));
  }

  void _onTab() {
    if (mounted && shellTabNotifier.value == 2 && _lastItems != null) {
      _load();
    }
  }

  void _onRetap() {
    if (mounted && shellRetapTick.value.$1 == 2) _load(force: true);
  }

  void _onAuth() {
    if (!mounted) return;
    final logged = simklAuth.isLoggedIn;
    if (logged != _wasLoggedIn) {
      _wasLoggedIn = logged;
      _load();
      if (logged) unawaited(api.pairLocalWithSimkl());
    }
  }

  Future<List<MediaItem>> _libraryFuture({bool force = false}) async {
    // Tudo de uma vez da cópia local (união local+Simkl):
    // status/tipo/busca filtram aqui, contagem é a real.
    final items = await api.library('all', 'all', force: force);
    unawaited(localBase.remember(items));
    return items;
  }

  void _load({bool force = false}) {
    setState(() {
      _future = _libraryFuture(force: force);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ListenableBuilder(
        listenable: simklAuth,
        builder: (context, _) {
          return FutureBuilder<List<MediaItem>>(
            future: _future,
            builder: (context, snap) {
              if (snap.hasData) _lastItems = snap.data;
              final all = snap.data ?? _lastItems;
              final list = all == null
                  ? null
                  : applyTitleListFilters(all, _filters);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ContentPageHeader(
                    identity: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.bookmark,
                          size: 28,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text.rich(
                            TextSpan(
                              children: [
                                const TextSpan(text: 'Minha Lista'),
                                TextSpan(
                                  text: ' · Sua biblioteca',
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                      ],
                    ),
                    filters: _filters,
                    onChanged: (f) => setState(() => _filters = f),
                    searchHint: 'Buscar na minha lista…',
                    counterText: list == null
                        ? null
                        : '${list.length} '
                              '${list.length == 1 ? 'título' : 'títulos'}',
                    trailing: IconButton(
                      icon: const Icon(Icons.refresh),
                      tooltip: 'Atualizar',
                      onPressed: () => _load(force: true),
                    ),
                  ),
                  if (!simklAuth.isLoggedIn)
                    Card(
                      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: LayoutBuilder(
                          builder: (context, c) {
                            final text = Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  'Sua lista neste aparelho',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Funciona sem conta. Conecte ao Simkl '
                                  'para salvar na nuvem e sincronizar — '
                                  'o que já está aqui é juntado, nada '
                                  'se perde.',
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ],
                            );
                            final button = FilledButton.tonal(
                              onPressed: simklAuth.busy
                                  ? null
                                  : () => loginSimkl(context),
                              child: Text(
                                simklAuth.busy ? 'Abrindo…' : 'Entrar no Simkl',
                              ),
                            );
                            if (c.maxWidth < 560) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  text,
                                  const SizedBox(height: 12),
                                  button,
                                ],
                              );
                            }
                            return Row(
                              children: [
                                const Icon(Icons.bookmark_added_outlined),
                                const SizedBox(width: 16),
                                Expanded(child: text),
                                const SizedBox(width: 16),
                                button,
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                  Expanded(
                    child: list == null
                        ? (snap.hasError
                              ? _HomeMessage(
                                  icon: Icons.cloud_off_outlined,
                                  text: '${snap.error}',
                                  onRetry: _load,
                                )
                              : const Center(
                                  child: CircularProgressIndicator(),
                                ))
                        : list.isEmpty
                        ? _HomeMessage(
                            icon: Icons.bookmark_border,
                            text:
                                _filters.query.isNotEmpty ||
                                    _filters.activeCount > 0
                                ? 'Nada na lista com esses filtros.'
                                : simklAuth.isLoggedIn
                                ? 'Nada nesta lista ainda.'
                                : 'Nada nesta lista ainda. Adicione pelo '
                                      'botão Minha lista no Detalhe — fica '
                                      'salvo neste aparelho.',
                          )
                        : PosterGrid(items: list, hideLibraryBadge: true),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

/// Calendário de anime com alternância Semana/Mês (CDN público).
/// Semana: 7 colunas domingo→sábado com listinha compacta por dia.
/// Mês: grade dos dias com miniaturas; tocar no dia lista o dia.
/// Capa do cache local em disco: baixa uma vez, depois lê do
/// disco (trocar de aba não rebaixa). Memória segura a sessão.
class LocalPoster extends StatefulWidget {
  const LocalPoster({
    super.key,
    required this.url,
    required this.width,
    required this.height,
    this.cacheWidth = 90,
    this.expand = false,
    this.fit = BoxFit.cover,
    this.onAspect,
  });
  final String? url;
  final double width;
  final double height;
  final int cacheWidth;

  /// Preenche o pai (card da grade) em vez de tamanho fixo.
  final bool expand;

  /// Capa recorta (cover, padrão); logo de canal ao vivo usa
  /// contain — formato original inteiro, sem cortar as pontas.
  final BoxFit fit;

  /// Proporção real da imagem (largura/altura), quando
  /// conhecida: o card escolhe o formato por ela.
  final void Function(double aspect)? onAspect;

  /// Proporções já conhecidas por URL otimizada, persistidas
  /// (teto 600): card nasce no formato certo sem pular quando
  /// a imagem chega. Carregado no arranque.
  static final _aspects = <String, double>{};
  static bool _aspectsLoaded = false;

  static double? aspectOf(String? url) =>
      url == null ? null : _aspects[optimizedUrl(url)];

  static Future<void> loadAspectCache() async {
    if (_aspectsLoaded) return;
    _aspectsLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('poster_aspects');
      if (raw == null) return;
      final map = jsonDecode(raw);
      if (map is Map) {
        for (final e in map.entries) {
          if (e.value is num) {
            _aspects['${e.key}'] = (e.value as num).toDouble();
          }
        }
      }
    } catch (_) {}
  }

  static void _rememberAspect(String url, double aspect) {
    if (_aspects[url] == aspect) return;
    _aspects.remove(url);
    _aspects[url] = aspect;
    while (_aspects.length > 600) {
      _aspects.remove(_aspects.keys.first);
    }
    SharedPreferences.getInstance().then(
      (p) => p.setString('poster_aspects', jsonEncode(_aspects)),
    );
  }

  /// Memória da sessão com teto (TV de 1 GB): ~120 capas
  /// otimizadas; o resto vive no cache em disco.
  static final _memory = <String, Uint8List>{};
  static const _memoryMax = 120;

  static void _rememberMemory(String url, Uint8List bytes) {
    _memory.remove(url);
    _memory[url] = bytes;
    while (_memory.length > _memoryMax) {
      _memory.remove(_memory.keys.first);
    }
  }

  /// Capa otimizada: nunca baixar original gigante. TMDB
  /// w342 (nítido em TV/celular no card, ~20-50 KB), Simkl
  /// via wsrv w=342 q=75, fanart w=960. URL de extensão sem
  /// tamanho conhecido fica como veio (não dá pra adivinhar).
  static String optimizedUrl(String url) {
    // Modo econômico: capa menor (w185) — menos download,
    // mesma leitura no card.
    final w = appSettings.economicMode ? 185 : 342;
    var u = url.replaceFirst(
      RegExp(r'image\.tmdb\.org/t/p/(w\d+|original)/'),
      'image.tmdb.org/t/p/w$w/',
    );
    if (u.contains('wsrv.nl')) {
      u = u.replaceFirstMapped(RegExp(r'([?&])w=\d+'), (m) => '${m[1]}w=$w');
      u = u.replaceFirstMapped(RegExp(r'([?&])q=\d+'), (m) => '${m[1]}q=75');
    }
    return u;
  }

  @override
  State<LocalPoster> createState() => _LocalPosterState();
}

class _LocalPosterState extends State<LocalPoster> {
  Uint8List? _bytes;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(LocalPoster old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) {
      _bytes = null;
      _failed = false;
      _load();
    }
  }

  Future<void> _load() async {
    final raw = widget.url;
    final url = raw == null ? null : LocalPoster.optimizedUrl(raw);
    if (url == null || url.isEmpty) {
      if (mounted) setState(() => _failed = true);
      return;
    }
    final mem = LocalPoster._memory[url];
    if (mem != null) {
      if (mounted) {
        setState(() => _bytes = mem);
        _reportAspect(url, mem);
      }
      return;
    }
    final disk = await diskCache.getBytes('poster|$url');
    if (disk != null && disk.isNotEmpty) {
      final bytes = Uint8List.fromList(disk);
      LocalPoster._rememberMemory(url, bytes);
      if (mounted) {
        setState(() => _bytes = bytes);
        _reportAspect(url, bytes);
      }
      return;
    }
    try {
      final res = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 6));
      if (res.statusCode != 200 || res.bodyBytes.isEmpty) {
        throw Exception('${res.statusCode}');
      }
      LocalPoster._rememberMemory(url, res.bodyBytes);
      unawaited(diskCache.putBytes('poster|$url', res.bodyBytes));
      if (mounted) {
        setState(() => _bytes = res.bodyBytes);
        _reportAspect(url, res.bodyBytes);
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _reportAspect(String url, Uint8List bytes) async {
    final known = LocalPoster._aspects[url];
    if (known != null) {
      widget.onAspect?.call(known);
      return;
    }
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final w = frame.image.width;
      final h = frame.image.height;
      frame.image.dispose();
      codec.dispose();
      if (w <= 0 || h <= 0) return;
      final aspect = w / h;
      LocalPoster._rememberAspect(url, aspect);
      if (mounted) widget.onAspect?.call(aspect);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final placeholder = ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
    );
    return SizedBox(
      width: widget.expand ? double.infinity : widget.width,
      height: widget.expand ? double.infinity : widget.height,
      child: _failed
          ? placeholder
          : _bytes != null
          ? Image.memory(
              _bytes!,
              fit: widget.fit,
              cacheWidth: widget.cacheWidth,
              errorBuilder: (_, _, _) => placeholder,
            )
          : placeholder,
    );
  }
}

/// Calendário pessoal: só o que a pessoa acompanha/favorita
/// (assistindo, quero assistir, em pausa), anime/série/filme,
/// semana e mês. Colunas dos dias roláveis; capas do cache
/// local em disco.
class CalendarPage extends StatefulWidget {
  const CalendarPage({super.key, this.embedded = false, this.initialItems});

  /// Itens prontos (teste/validação visual); null = busca real.
  final List<MediaItem>? initialItems;

  /// Embutida na navegação: só busca na primeira ativação
  /// (abrir o app não gasta chamada à toa).
  final bool embedded;
  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  bool _month = false;
  Future<List<MediaItem>>? _weekFuture;
  Future<List<MediaItem>>? _monthFuture; // só carrega ao abrir o mês
  List<MediaItem>? _lastWeekItems;
  List<MediaItem>? _lastMonthItems;
  DateTime? _selectedDay;
  bool _activated = false;
  final _weekNode = FocusNode(debugLabel: 'calendar-week');
  final _monthNode = FocusNode(debugLabel: 'calendar-month');

  @override
  void initState() {
    super.initState();
    shellTabNotifier.addListener(_onTab);
    calendarRefreshTick.addListener(_onRefreshTick);
    simklAuth.addListener(_onAuth);
    if (widget.initialItems != null) {
      _activated = true;
      _weekFuture = Future.value(widget.initialItems);
      _monthFuture = Future.value(widget.initialItems);
    } else if (!widget.embedded || shellTabNotifier.value == 3) {
      _activated = true;
      _weekFuture = api.personalCalendar();
    }
  }

  @override
  void dispose() {
    _weekNode.dispose();
    _monthNode.dispose();
    shellTabNotifier.removeListener(_onTab);
    calendarRefreshTick.removeListener(_onRefreshTick);
    simklAuth.removeListener(_onAuth);
    super.dispose();
  }

  void _onAuth() {
    if (mounted && _activated && widget.initialItems == null) _reload();
  }

  void _onTab() {
    if (!widget.embedded || shellTabNotifier.value != 3) return;
    if (!_activated) {
      _activated = true;
      setState(() {
        _weekFuture = api.personalCalendar();
      });
      _weekFuture?.ignore();
    } else if (mounted && widget.initialItems == null) {
      // Voltou pra aba: atualiza atrás do que já está na
      // tela (sem spinner; re-clicar força com _reload).
      setState(() {
        _weekFuture = api.personalCalendar();
        if (_month) _monthFuture = api.personalCalendar(month: true);
      });
      _weekFuture?.ignore();
      _monthFuture?.ignore();
    }
  }

  void _onRefreshTick() {
    if (mounted && _activated) _reload();
  }

  static const _names = ['Dom', 'Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb'];
  static const _months = [
    'janeiro',
    'fevereiro',
    'março',
    'abril',
    'maio',
    'junho',
    'julho',
    'agosto',
    'setembro',
    'outubro',
    'novembro',
    'dezembro',
  ];

  void _reload() {
    setState(() {
      _weekFuture = api.personalCalendar(force: true);
      if (_month) _monthFuture = api.personalCalendar(month: true, force: true);
    });
    _weekFuture?.ignore();
    _monthFuture?.ignore();
  }

  Map<DateTime, List<MediaItem>> _byDay(List<MediaItem> items) {
    final byDay = <DateTime, List<MediaItem>>{};
    for (final item in profileVisibleItems(items)) {
      final d = item.airDate;
      if (d == null) continue;
      byDay.putIfAbsent(DateTime(d.year, d.month, d.day), () => []).add(item);
    }
    return byDay;
  }

  Widget _miniRow(MediaItem item, {bool autofocus = false}) {
    final d = item.airDate;
    final time = d == null
        ? ''
        : '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    return FocusBorderInkWell(
      autofocus: autofocus,
      radius: 8,
      onTap: () =>
          Navigator.of(context)
              .push(fadeSlideRoute(builder: (_) => DetailPage(item: item))),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(appSettings.geoRadius(4)),
              child: LocalPoster(url: item.posterUrl, width: 30, height: 42),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    displayTitleOf(item),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11),
                  ),
                  Text(
                    [
                      time,
                      item.typeLabel,
                      item.episodeLabel,
                    ].whereType<String>().join(' · '),
                    style: TextStyle(
                      fontSize: 10,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// TV: OK no dia abre popup com as mídias daquele dia;
  /// voltar fecha o popup e o foco volta pro dia (Leandro,
  /// 21/12/2026). Antes o foco andava pelas mídias dentro
  /// da coluna, sem anel visível.
  void _openDayPopup(DateTime day, List<MediaItem> dayItems) {
    final label =
        '${_names[day.weekday % 7]} '
        '${day.day.toString().padLeft(2, '0')}/'
        '${day.month.toString().padLeft(2, '0')}';
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(label),
        content: SizedBox(
          width: 520,
          child: dayItems.isEmpty
              ? const Text('Nada seu neste dia.')
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: dayItems.length,
                  itemBuilder: (context, j) =>
                      _miniRow(dayItems[j], autofocus: j == 0),
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Fechar'),
          ),
        ],
      ),
    );
  }

  Widget _weekView(List<MediaItem> items) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final sunday = today.subtract(Duration(days: today.weekday % 7));
    final byDay = _byDay(items);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final colW = width >= 1000 ? (width - 24 - 6 * 8) / 7 : 176.0;
        final colH = constraints.maxHeight - 24;
        // Horizontal só quando não cabe; cada coluna rola na
        // vertical por conta própria, altura da tela inteira.
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < 7; i++)
                Builder(
                  builder: (context) {
                    final day = sunday.add(Duration(days: i));
                    final dayItems = byDay[day] ?? const <MediaItem>[];
                    final isToday = day == today;
                    final tv = appSettings.effectiveLayout == LayoutMode.tv;
                    final column = Container(
                      width: colW,
                      height: colH,
                      margin: EdgeInsets.only(right: i == 6 ? 0 : 8),
                      padding: const EdgeInsets.fromLTRB(8, 8, 4, 4),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surfaceContainer
                            .withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(
                          appSettings.geoRadius(10),
                        ),
                        border: isToday
                            ? Border.all(
                                color: Theme.of(context).colorScheme.primary,
                              )
                            : null,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_names[i]} ${day.day.toString().padLeft(2, '0')}/${day.month.toString().padLeft(2, '0')}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: isToday
                                  ? Theme.of(context).colorScheme.primary
                                  : null,
                            ),
                          ),
                          Text(
                            dayItems.isEmpty
                                ? 'nada seu'
                                : '${dayItems.length} '
                                      '${dayItems.length == 1 ? 'título' : 'títulos'}',
                            style: TextStyle(
                              fontSize: 10,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Expanded(
                            child: dayItems.isEmpty
                                ? const Text('—')
                                : ExcludeFocus(
                                    // Na TV quem recebe foco é o
                                    // dia inteiro; mídia é no popup.
                                    excluding: tv,
                                    child: ListView.builder(
                                      itemCount: dayItems.length,
                                      itemBuilder: (context, j) =>
                                          _miniRow(dayItems[j]),
                                    ),
                                  ),
                          ),
                        ],
                      ),
                    );
                    if (!tv) return column;
                    return FocusBorderInkWell(
                      radius: 10,
                      onTap: () => _openDayPopup(day, dayItems),
                      child: column,
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _monthView(List<MediaItem> items) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final first = DateTime(now.year, now.month, 1);
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final lead = first.weekday % 7; // espaços antes do dia 1 (dom=0)
    final byDay = _byDay(items);
    final selected = _selectedDay ?? today;
    final selectedItems = byDay[selected] ?? const <MediaItem>[];
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Text(
          '${_months[now.month - 1]} de ${now.year}',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            for (final n in _names)
              Expanded(
                child: Center(
                  child: Text(
                    n,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
            childAspectRatio: 0.82,
          ),
          itemCount: lead + daysInMonth,
          itemBuilder: (context, i) {
            if (i < lead) return const SizedBox.shrink();
            final day = DateTime(now.year, now.month, i - lead + 1);
            final dayItems = byDay[day] ?? const <MediaItem>[];
            final isToday = day == today;
            final isSelected = day == selected;
            final tv = appSettings.effectiveLayout == LayoutMode.tv;
            return FocusBorderInkWell(
              radius: 8,
              onTap: () {
                setState(() => _selectedDay = day);
                if (tv) _openDayPopup(day, dayItems);
              },
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainer
                      .withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(appSettings.geoRadius(8)),
                  border: Border.all(
                    color: isSelected
                        ? Theme.of(context).colorScheme.primary
                        : (isToday
                              ? Theme.of(context).colorScheme.primary
                                    .withValues(alpha: 0.4)
                              : Colors.transparent),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${day.day}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: isToday
                            ? Theme.of(context).colorScheme.primary
                            : null,
                      ),
                    ),
                    const SizedBox(height: 4),
                    for (final item in dayItems.take(3))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(
                                appSettings.geoRadius(2),
                              ),
                              child: LocalPoster(
                                url: item.posterUrl,
                                width: 14,
                                height: 20,
                                cacheWidth: 42,
                              ),
                            ),
                            const SizedBox(width: 3),
                            Expanded(
                              child: Text(
                                displayTitleOf(item),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 9),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (dayItems.length > 3)
                      Text(
                        '+${dayItems.length - 3}',
                        style: const TextStyle(fontSize: 9),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        Text(
          'Dia ${selected.day}/${selected.month} · '
          '${selectedItems.length} episódios',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        if (selectedItems.isEmpty)
          const Text('Nada sai neste dia.')
        else
          ExcludeFocus(
            excluding: appSettings.effectiveLayout == LayoutMode.tv,
            child: Column(
              children: [for (final item in selectedItems) _miniRow(item)],
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Calendário'),
        actions: [
          // Metades iguais e fixas: sem o ✓ de selecionado (ele
          // entrava num segmento e empurrava a divisória, a
          // largura pulava ao alternar Semana/Mês). O fundo
          // preenchido já marca a seleção.
          // Semana/Mês como chips focáveis próprios: ↑ do dia
          // cai aqui (linha acima), não pula pra navegação.
          for (final (value, label, node) in [
            (false, 'Semana', _weekNode),
            (true, 'Mês', _monthNode),
          ])
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: TvFocusFrame(
                exactRadius: appSettings.geometry.radii.chip,
                child: ChoiceChip(
                  key: ValueKey('calendar-${value ? 'month' : 'week'}'),
                  focusNode: node,
                  // Largura igual nos dois chips: alternar
                  // Semana/Mês não pula a divisória nem o total.
                  label: SizedBox(
                    width: 60,
                    child: Text(label, textAlign: TextAlign.center),
                  ),
                  selected: _month == value,
                  showCheckmark: false,
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  onSelected: (_) => setState(() {
                    _month = value;
                    if (_month) {
                      _monthFuture ??= api.personalCalendar(month: true);
                    }
                  }),
                ),
              ),
            ),
          const SizedBox(width: 12),
        ],
      ),
      body: FutureBuilder<List<MediaItem>>(
        future: _month ? _monthFuture : _weekFuture,
        builder: (context, snap) {
          if (snap.hasData) {
            if (_month) {
              _lastMonthItems = snap.data;
            } else {
              _lastWeekItems = snap.data;
            }
          }
          final items =
              snap.data ?? (_month ? _lastMonthItems : _lastWeekItems);
          if (items == null && snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (items == null && snap.hasError) {
            return _HomeMessage(
              icon: Icons.cloud_off_outlined,
              text: 'Não deu para carregar o calendário agora.',
              onRetry: _reload,
            );
          }
          final list = items ?? const <MediaItem>[];
          if (list.isEmpty && widget.initialItems == null) {
            return _HomeMessage(
              icon: Icons.calendar_month_outlined,
              text: simklAuth.isLoggedIn
                  ? 'Nada que você acompanha sai '
                        '${_month ? 'neste mês' : 'nesta semana'}. '
                        'O calendário mostra só assistindo, quero '
                        'assistir e em pausa — anime, série e filme.'
                  : 'Entre no Simkl pra ver o calendário do que '
                        'você acompanha.',
              onRetry: _reload,
            );
          }
          return TvRowTraversal(
            // ↑ da primeira linha de dias vai pra Semana/Mês,
            // nunca direto pra barra de navegação (favorito).
            onExitUp: (_) {
              (_month ? _monthNode : _weekNode).requestFocus();
              return true;
            },
            child: _month ? _monthView(list) : _weekView(list),
          );
        },
      ),
    );
  }
}

/// Uma categoria de Configurações: grupo, ícone, título, o que tem
/// dentro (descrição), resumo do valor atual e a subpágina. A
/// descrição existe pra config importante não ficar escondida atrás
/// de um nome curto — ela aparece na lista e entra na busca.
/// Círculo dividido nas cores do tema (0.1.4).
class _ThemeCirclePainter extends CustomPainter {
  const _ThemeCirclePainter(this.colors);
  final List<Color> colors;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final sweep = 6.283185307179586 / colors.length;
    for (var i = 0; i < colors.length; i++) {
      canvas.drawArc(
        rect,
        -1.5707963267948966 + sweep * i,
        sweep,
        true,
        Paint()..color = colors[i],
      );
    }
  }

  @override
  bool shouldRepaint(_ThemeCirclePainter old) => old.colors != colors;
}

class _SettingsSectionHeader extends StatelessWidget {
  const _SettingsSectionHeader({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => child;
}

class _SettingsFieldLabel extends StatelessWidget {
  const _SettingsFieldLabel({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => child;
}

class _SettingsCategory {
  const _SettingsCategory({
    required this.group,
    required this.icon,
    required this.title,
    required this.description,
    required this.keywords,
    required this.summary,
    required this.builder,
  });

  /// Agrupamento da lista (Conta e perfis, Aparência, Reprodução,
  /// Canais, Sistema).
  final String group;
  final IconData icon;
  final String title;

  /// O que mora dentro, em linguagem simples.
  final String description;

  /// Termos extras pra busca nas configurações.
  final String keywords;
  final String Function() summary;
  final Widget Function(BuildContext context) builder;
}

/// Configurações em categorias: lista com ícone, título e resumo;
/// cada categoria abre sua subpágina limpa. Janela larga (PC): duas
/// colunas, categorias à esquerda e conteúdo à direita.
/// Atalhos e gestos do player (celular/TV/PC), todos
/// ligáveis/desligáveis (Leandro, 19/12/2026, modelo VLC).
class ShortcutSettingsContent extends StatelessWidget {
  const ShortcutSettingsContent({super.key});
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appSettings,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Gestos no celular (como o VLC): toque mostra/oculta '
            'os controles, arrastar à esquerda muda o brilho, à '
            'direita o volume, na horizontal busca no vídeo e '
            'toque duplo nas laterais avança/volta 10s.',
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Arrastar à esquerda: brilho'),
            value: appSettings.gestureBrightness,
            onChanged: appSettings.setGestureBrightness,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Arrastar à direita: volume'),
            value: appSettings.gestureVolume,
            onChanged: appSettings.setGestureVolume,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Arrastar na horizontal: buscar'),
            value: appSettings.gestureSeek,
            onChanged: appSettings.setGestureSeek,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Toque duplo nas laterais: ±10s'),
            value: appSettings.gestureDoubleTap,
            onChanged: appSettings.setGestureDoubleTap,
          ),
          const SizedBox(height: 8),
          const Text(
            'PC: espaço/K pausa, setas buscam e mudam volume, '
            'F tela cheia, M mudo. TV: OK pausa/mostra, setas '
            'buscam, Voltar fecha os controles.',
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Atalhos de teclado (PC)'),
            value: appSettings.keyboardShortcutsEnabled,
            onChanged: appSettings.setKeyboardShortcutsEnabled,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Atalhos do controle (TV)'),
            subtitle: const Text(
              'Desligado, o controle só navega nos botões da tela.',
            ),
            value: appSettings.remoteShortcutsEnabled,
            onChanged: appSettings.setRemoteShortcutsEnabled,
          ),
        ],
      ),
    );
  }
}

/// Tela de atalhos aberta de dentro do player: Voltar retorna
/// direto ao vídeo.
class ShortcutSettingsPage extends StatelessWidget {
  const ShortcutSettingsPage({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Atalhos e gestos')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: const [ShortcutSettingsContent()],
      ),
    );
  }
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, this.initialCategory});
  final String? initialCategory;
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  // Token nunca exibido/copiável: campo nasce vazio; salvar
  // substitui, lixeira apaga com confirmação.
  final TextEditingController _tmdbController = TextEditingController();
  final TextEditingController _traktController = TextEditingController();
  final TextEditingController _traktSecretController = TextEditingController();
  final TextEditingController _anilistTokenController = TextEditingController();
  final TextEditingController _anilistClientController =
      TextEditingController();
  final TextEditingController _debridKeyController = TextEditingController();
  final TextEditingController _torrentServerController =
      TextEditingController();
  final _searchController = TextEditingController();
  final _tmdbSaveFocusNode = FocusNode(debugLabel: 'settings-tmdb-save');
  final _categoryScrollController = ScrollController();
  final _contentScrollController = ScrollController();
  String _query = '';
  int _selected = 0;

  /// Filtro das pastas: só as com config fora do padrão.
  bool _onlyModified = false;

  /// No estreito, null = mostrando a lista; senão, a categoria aberta.
  int? _openNarrow;

  @override
  void initState() {
    super.initState();
    shellRetapTick.addListener(_onRetap);
    shellInnerBackHandlers.add(_innerBack);
    final wanted = widget.initialCategory;
    if (wanted != null) {
      final i = _categories.indexWhere((c) => c.title == wanted);
      if (i >= 0) {
        _selected = i;
        _openNarrow = i;
      }
    }
  }

  /// Voltar dentro das Configurações: categoria aberta no
  /// estreito fecha pra lista antes de subir pra Home.
  bool _innerBack() {
    if (!mounted || shellTabNotifier.value != 5) return false;
    if (_openNarrow == null) return false;
    setState(() => _openNarrow = null);
    return true;
  }

  /// Toque repetido em Configurações: volta pra raiz; se há
  /// token colado esperando salvar, o foco vai pro Salvar
  /// em vez de perder a pendência (Leandro, 20/12/2026).
  void _onRetap() {
    if (!mounted || shellRetapTick.value.$1 != 5) return;
    if (_tmdbController.text.trim().isNotEmpty) {
      final contas = _categories.indexWhere((c) => c.title == 'Contas');
      setState(() {
        if (contas >= 0) {
          _selected = contas;
          _openNarrow = contas;
        }
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _tmdbSaveFocusNode.context != null) {
          _tmdbSaveFocusNode.requestFocus();
        }
      });
      return;
    }
    setState(() {
      _openNarrow = null;
      _selected = 0;
      _query = '';
      _searchController.clear();
    });
    for (final c in [_categoryScrollController, _contentScrollController]) {
      if (c.hasClients) c.jumpTo(0);
    }
  }

  String? _liftedHomeRow;
  final _homeRowSearchController = TextEditingController();
  String _homeRowSearch = '';

  @override
  void dispose() {
    _tmdbController.dispose();
    _traktController.dispose();
    _debridKeyController.dispose();
    _torrentServerController.dispose();
    _searchController.dispose();
    _tmdbSaveFocusNode.dispose();
    _categoryScrollController.dispose();
    _contentScrollController.dispose();
    shellRetapTick.removeListener(_onRetap);
    shellInnerBackHandlers.remove(_innerBack);
    super.dispose();
  }

  String get _themeLabel => switch (appSettings.themeMode) {
    ThemeMode.dark => 'Escuro',
    ThemeMode.light => 'Claro',
    ThemeMode.system => 'Sistema',
  };

  List<_SettingsCategory> get _categories => [
    _SettingsCategory(
      group: 'Conta e perfis',
      icon: Icons.people_outline,
      title: 'Perfis',
      description: 'Quem assiste, idade e PIN; clonar, exportar e importar.',
      keywords:
          'perfil família criança infantil pin avatar quem assiste '
          'clonar exportar importar cópia backup',
      summary: () =>
          '${profileStore.active.emoji} ${profileStore.active.name} · '
          '${profileStore.active.ageLabel}',
      builder: _profilesContent,
    ),
    _SettingsCategory(
      group: 'Conta e perfis',
      icon: Icons.account_circle_outlined,
      title: 'Contas',
      description: 'Login do Simkl, sincronização e chave do TMDB.',
      keywords:
          'login entrar sair conta contas simkl tmdb elenco '
          'chave atores app sincronizar biblioteca '
          'local pareado cota',
      summary: () =>
          'Simkl ${simklAuth.isLoggedIn ? 'conectado' : 'não conectado'}'
          '${tmdbKeyNotifier.value.isEmpty ? '' : ' · TMDB ligado'}',
      builder: _accountContent,
    ),
    _SettingsCategory(
      group: 'Aparência',
      icon: Icons.palette_outlined,
      title: 'Aparência',
      description: 'Tema, cor, geometria, texto, layout, navegação e abas.',
      keywords:
          'tema cor paleta material escuro claro destaque amoled '
          'preto geometria quadrado arredondado redondo fonte '
          'tamanho escala layout pc celular tv controle janela '
          'barra texto navegação coluna cabeçalho topo esquerda '
          'menu abas visíveis rolagem suave mouse scroll',
      summary: () =>
          '$_themeLabel · ${appSettings.palette.name}'
          '${appSettings.amoledBlack ? ' · AMOLED' : ''}'
          ' · ${appSettings.geometry.label}'
          '${appSettings.navPlacement == NavPlacement.top ? ' · cabeçalho' : ''}',
      builder: _appearanceContent,
    ),
    _SettingsCategory(
      group: 'Aparência',
      icon: Icons.home_outlined,
      title: 'Tela inicial',
      description:
          'Carrosséis da Home: ordem, pin em qualquer posição, '
          'cabeçalho lateral e esporte.',
      keywords:
          'tela inicial home catálogos carrosséis ordem pin fixar '
          'ocultar cabeçalho lateral simkl extensão esporte ao vivo '
          'duplicado fileira arrastar',
      summary: () =>
          '${effectiveHomeRows().length} carrosséis ativos · '
          '${appSettings.homeRowPins.length} fixados',
      builder: _homeContent,
    ),
    _SettingsCategory(
      group: 'Reprodução',
      icon: Icons.play_circle_outline,
      title: 'Player e fontes',
      description:
          'Fontes, player, aparência da legenda, downloads e '
          'pular abertura.',
      keywords:
          'player fontes busca extensões uma por vez simultânea '
          'vídeo hardware hwdec qualidade fps travando 4k 1080p '
          'cam filtro hierarquia prioridade seeders legenda '
          'subtitle tamanho fonte cor pular abertura encerramento '
          'continuar retomar perguntar assistido porcentagem '
          'minutos restantes assistir automático download offline '
          'arquivo local mpv vlc cache rede sincronia diagnóstico '
          'decodificador placa processador volume pareado aparelho '
          'orientação horizontal deitado girar tela',
      summary: () =>
          '${appSettings.sourceMode == SourceSearchMode.sequential ? 'Uma por vez' : 'Simultânea'}'
          ' · ${appSettings.sourceHierarchy.map((c) => c.label).join(' > ')}',
      builder: _playerContent,
    ),
    _SettingsCategory(
      group: 'Reprodução',
      icon: Icons.hub_outlined,
      title: 'Torrent/P2P',
      description:
          'Fontes P2P opcionais: debrid com sua chave, servidor '
          'na rede ou motor neste aparelho. Desligado de fábrica.',
      keywords:
          'torrent p2p debrid real-debrid alldebrid torbox premiumize '
          'magnet seeders servidor streaming chromecast chave api',
      summary: () => switch (appSettings.torrentMode) {
        TorrentMode.off => 'Desligado — fonte P2P nem aparece',
        TorrentMode.debrid =>
          appSettings.torrentEnabled
              ? '${appSettings.debridProvider.label} · HTTP leve'
              : '${appSettings.debridProvider.label} · falta a chave',
        TorrentMode.server =>
          appSettings.torrentEnabled
              ? 'Servidor na rede · HTTP leve'
              : 'Servidor na rede · falta o endereço',
        TorrentMode.local =>
          AppSettings.deviceIsTv
              ? 'Neste aparelho · bloqueado nesta TV'
              : 'Neste aparelho',
      },
      builder: _torrentContent,
    ),
    _SettingsCategory(
      group: 'Reprodução',
      icon: Icons.language_outlined,
      title: 'Localização',
      description:
          'Idioma da sinopse, títulos, dublagem/áudio, legendas '
          'e país/idioma de localização.',
      keywords:
          'localização idioma título títulos romaji sinopse '
          'dublagem áudio legenda país português inglês japonês '
          'original aparelho localizado',
      summary: () =>
          'Títulos ${appSettings.titleLangMoviesSeries == 'device' ? 'do aparelho' : appSettings.titleLangMoviesSeries} · '
          'anime ${appSettings.titleLangAnime == 'device' ? 'do aparelho' : appSettings.titleLangAnime} · '
          'local ${localizationTarget.tag}',
      builder: _localizationContent,
    ),
    _SettingsCategory(
      group: 'Reprodução',
      icon: Icons.extension_outlined,
      title: 'Extensões',
      description: 'Instalar, ligar e ordenar extensões; loja e repositórios.',
      keywords:
          'extensões addons stremio loja repositório instalar '
          'manifest prioridade catálogos fontes',
      summary: () => addonStore.addons.isEmpty
          ? 'Nenhuma instalada'
          : '${addonStore.addons.length} instalada(s), '
                '${addonStore.enabled.length} ligada(s)',
      builder: _extensionsContent,
    ),
    _SettingsCategory(
      group: 'Canais',
      icon: Icons.live_tv_outlined,
      title: 'Canais',
      description:
          'Ligar/desligar Canais, listas IPTV (M3U, Xtream, '
          'Stalker): adicionar, editar, ordenar, remover.',
      keywords:
          'canais tv iptv m3u prévia lista grade xtream stalker '
          'epg playlist ao vivo',
      summary: () => !appSettings.channelsEnabled
          ? 'Desativado neste perfil'
          : channelStore.playlists.isEmpty
          ? 'Nenhuma lista ainda'
          : '${channelStore.playlists.length} lista(s) · '
                '${channelStore.allChannels.length} canais',
      builder: _channelsContent,
    ),
    _SettingsCategory(
      group: 'Sistema',
      icon: Icons.storage_outlined,
      title: 'Armazenamento',
      description: 'Cache em disco: espaço usado, teto máximo e limpar.',
      keywords:
          'armazenamento cache disco espaço livre limite limpar '
          'memória mb percentual teto',
      summary: () => diskCacheConfigNotifier.value.enabled
          ? 'Cache em disco: ${diskCacheConfigNotifier.value.percent}% '
                'do livre, até ${diskCacheConfigNotifier.value.capMb} MB'
          : 'Cache em disco desligado',
      builder: _storageContent,
    ),
    _SettingsCategory(
      group: 'Sistema',
      icon: Icons.info_outlined,
      title: 'Sobre',
      description: 'Versão, diagnóstico, licença e código-fonte.',
      keywords:
          'sobre versão licença gpl github codec libmpv '
          'diagnóstico cota copiar',
      summary: () => 'PotePlay $appVersion (beta)',
      builder: _aboutContent,
    ),
  ];

  /// Quantas configurações da pasta estão fora do padrão de
  /// fábrica (identificador + filtro pedidos em 21/12/2026).
  /// Comparação com os padrões de AppSettings.loadForProfile.
  int _modifiedCount(String title) {
    final a = appSettings;
    int n(List<bool> flags) => flags.where((f) => f).length;
    return switch (title) {
      'Perfis' => n([
        !profilesOnStartupNotifier.value,
        tvIdleProfileMinutesNotifier.value != 60,
      ]),
      'Contas' => n([simklAuth.isLoggedIn, tmdbKeyNotifier.value.isNotEmpty]),
      'Aparência' => n([
        a.themeMode != ThemeMode.dark,
        a.paletteId != 'verde',
        a.amoledBlack,
        a.geometry != GeometryPreset.redondo,
        a.fontScale != 1.0,
        a.uiScale != 1.0,
        a.layout != LayoutMode.auto,
        a.navPlacement != NavPlacement.top,
        a.visibleTabs.length != AppTab.values.length,
        a.posterColumnsPhone != 3,
        a.posterColumnsTv != 7,
        a.posterRowsTv != 2,
        !a.smoothScroll,
        a.economicMode,
        !a.closeOnBackAtHome,
        !a.showLibraryBadge || !a.showSourceBadge || !a.showReleaseBadge,
        !a.cardShadows,
        a.contentViewMode != ContentViewMode.confortavel,
      ]),
      'Tela inicial' => n([
        a.homeRows.join(',') != AppSettings.defaultHomeRows.join(','),
        a.hiddenHomeRows.isNotEmpty,
        !a.homeSideHeader,
        !a.homeAutoExtensionRows,
        !a.homeSportsFirst,
        a.favoriteProviders.isNotEmpty,
        a.homeCatalogs.isNotEmpty,
        a.discoverHideInLibrary,
        a.discoverLocalizedOnly,
      ]),
      'Player e fontes' => n([
        a.sourceMode != SourceSearchMode.sequential,
        !a.autoPlayEpisode,
        a.volumeNormalization,
        a.episodeTapOpensMenu,
        a.alwaysShowSourceButtons,
        !a.gestureBrightness || !a.gestureVolume || !a.gestureSeek,
        !a.pairVolumeWithDevice,
        !a.nextEpisodeAutoplay,
        !a.prefetchNextEpisode,
        a.playerOrientation != PlayerOrientation.landscape,
        a.allowedQualities.length != SourceQuality.values.length,
        a.skipMode != SkipMode.button,
        !a.resumePlayback,
        a.videoQuality != VideoQuality.auto,
        a.playerEngine != PlayerEngine.internal,
        a.decoder != DecoderMode.gpuSafe,
        a.cacheSecs != 120,
        a.watchedPercent != 90,
        a.resumeAskMode != ResumeAskMode.ask,
      ]),
      'Torrent/P2P' => n([
        a.torrentMode != TorrentMode.off,
        a.debridProvider != DebridProvider.realDebrid,
        a.debridApiKey.isNotEmpty,
        a.torrentServerUrl.isNotEmpty,
        a.torrentMaxSizeGb != 20,
        a.torrentWaitMinutes != 5,
        !a.torrentRemoveFromDebrid,
        a.torrentLocalBufferMb != 64,
      ]),
      'Localização' => n([
        a.titleLangMoviesSeries != 'device',
        a.titleLangAnime != 'device',
        a.localizationLocale != 'device',
        a.audioPrimary != 'pt' || a.audioSecondary != null,
        a.subPrimary != 'pt' || a.subSecondary != null,
        a.subSize != 55,
        a.subBackground,
      ]),
      'Extensões' => addonStore.addons.length,
      'Canais' => n([
        !a.channelsEnabled,
        channelStore.playlists.isNotEmpty,
        a.channelsViewMode != ChannelsViewMode.list,
        a.channelsSourceFilter != null,
      ]),
      'Armazenamento' => n([
        diskCacheConfigNotifier.value.percent != 5,
        diskCacheConfigNotifier.value.capMb != 50,
      ]),
      'Sobre' => n([a.receiveUnstableUpdates]),
      _ => 0,
    };
  }

  List<int> get _visible {
    final q = _query.trim().toLowerCase();
    return [
      for (var i = 0; i < _categories.length; i++)
        if ((q.isEmpty ||
                _categories[i].title.toLowerCase().contains(q) ||
                _categories[i].group.toLowerCase().contains(q) ||
                _categories[i].description.toLowerCase().contains(q) ||
                _categories[i].keywords.contains(q)) &&
            (!_onlyModified || _modifiedCount(_categories[i].title) > 0))
          i,
    ];
  }

  Widget _searchField({bool inTitleBar = false}) {
    final scheme = Theme.of(context).colorScheme;
    // Busca e filtro na mesma linha do título "Configurações":
    // na lateral da TV as linhas fixas comiam o espaço dos
    // cards de categoria (Leandro, 21/12/2026). O filtro vira
    // só ícone, com o nome no tooltip/semântica e estado pelo
    // preenchimento.
    return Padding(
      padding: inTitleBar
          ? EdgeInsets.zero
          : const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Row(
        children: [
          Expanded(
            child: TvTextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Buscar (legenda, cache)',
                prefixIcon: const Icon(Icons.search, size: 20),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                      ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(
                    appSettings.geoRadius(12),
                  ),
                ),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          const SizedBox(width: 8),
          TvFocusFrame(
            radius: appSettings.geoRadius(12),
            child: IconButton(
              tooltip: 'Só modificadas',
              isSelected: _onlyModified,
              icon: const Icon(Icons.tune_outlined, size: 20),
              selectedIcon: const Icon(Icons.tune, size: 20),
              style: IconButton.styleFrom(
                // Preenchimento leve igual aos cards; ligado,
                // destaque pra ler o estado de longe na TV.
                backgroundColor: _onlyModified
                    ? scheme.primaryContainer
                    : scheme.surfaceContainerLow,
                foregroundColor: _onlyModified
                    ? scheme.onPrimaryContainer
                    : scheme.onSurfaceVariant,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(
                    appSettings.geoRadius(12),
                  ),
                ),
                fixedSize: inTitleBar ? const Size(40, 40) : const Size(48, 48),
              ),
              onPressed: () => setState(() => _onlyModified = !_onlyModified),
            ),
          ),
        ],
      ),
    );
  }

  /// Cabeçalho de grupo da lista (não focável: é só orientação).
  Widget _groupHeader(String group) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Row(
        children: [
          Text(
            group.toUpperCase(),
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(child: Divider(height: 1)),
        ],
      ),
    );
  }

  /// Pastas como grade de cartões (ícone, nome, resumo e selo
  /// de modificadas) — padrão em TODA interface, inclusive a
  /// tela principal de Configurações na TV (Leandro,
  /// 21/12/2026). OK/toque abre a tela da pasta espaçosa;
  /// voltar retorna pra grade. Na TV o cartão focado ganha o
  /// anel do controle e a busca mora na linha do título.
  Widget _categoryGrid({bool searchInTitle = false}) {
    final visible = _visible;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    final cols = width >= 1500
        ? 5
        : width >= 700
        ? 4
        : width >= 520
        ? 3
        : 2;
    // Agrupa mantendo a ordem das categorias visíveis.
    final groups = <String, List<int>>{};
    for (final i in visible) {
      groups.putIfAbsent(_categories[i].group, () => []).add(i);
    }
    Widget folderButton(int i) {
      final c = _categories[i];
      final modified = _modifiedCount(c.title);
      final radius = BorderRadius.circular(appSettings.geoRadius(16));
      return TvFocusFrame(
        radius: 16,
        child: Material(
          color: scheme.surfaceContainerLow,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            borderRadius: radius,
            // TV: grade já nasce com foco no cartão selecionado
            // (e voltar da pasta pousa nele de novo).
            autofocus: appSettings.isTvLayout && i == _selected,
            onTap: () => setState(() {
              _selected = i;
              _openNarrow = i;
            }),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer,
                          borderRadius: BorderRadius.circular(
                            appSettings.geoRadius(14),
                          ),
                        ),
                        child: Icon(
                          c.icon,
                          size: 24,
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                      if (modified > 0)
                        Flexible(
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: scheme.primary.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '$modified fora do padrão',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.primary,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    c.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Expanded(
                    child: Text(
                      c.summary(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        if (!searchInTitle) _searchField(),
        Expanded(
          child: visible.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.search_off_outlined,
                        size: 40,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Nada encontrado por aqui.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Tenta uma palavra do que você quer mexer: '
                        '“legenda”, “cache”, “login”, “tema”…',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                )
              : CustomScrollView(
                  controller: _categoryScrollController,
                  slivers: [
                    for (final entry in groups.entries) ...[
                      SliverToBoxAdapter(child: _groupHeader(entry.key)),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                        sliver: SliverGrid(
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: cols,
                                crossAxisSpacing: 12,
                                mainAxisSpacing: 12,
                                mainAxisExtent: 156,
                              ),
                          delegate: SliverChildListDelegate([
                            for (final i in entry.value) folderButton(i),
                          ]),
                        ),
                      ),
                    ],
                    const SliverToBoxAdapter(child: SizedBox(height: 24)),
                  ],
                ),
        ),
      ],
    );
  }

  /// Subpágina: cabeçalho com ícone, título (no largo; no estreito
  /// o título já está na barra), descrição do que tem dentro e o
  /// estado atual — depois as seções. Largura máxima centrada pra
  /// linha de texto não atravessar um monitor 1920 inteiro.
  Widget _content(int i, {required bool wide}) {
    final c = _categories[i];
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: ListView(
          controller: _contentScrollController,
          // Celular: tela da pasta espaçosa, respiro maior.
          padding: EdgeInsets.fromLTRB(
            wide ? 24 : 12,
            wide ? 16 : 20,
            wide ? 24 : 12,
            wide ? 32 : 48,
          ),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(
                      appSettings.geoRadius(16),
                    ),
                  ),
                  child: Icon(
                    c.icon,
                    size: 26,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (wide)
                        Text(
                          c.title,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      Text(
                        c.description,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.info_outline,
                              size: 14,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                c.summary(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelMedium,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Cada configuração mora no seu próprio cartão
            // ilhado (âncora visual e de navegação), sem um
            // cartão gigante agrupando a pasta inteira e
            // espremendo o celular (Leandro, 21/12/2026).
            Material(
              type: MaterialType.transparency,
              child: _configCards(c.builder(context)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _configCards(Widget content) {
    if (content is! Column) return _configCard(content, 0);
    final children = <Widget>[];
    final items = content.children;
    bool isBoundary(int index, int step) {
      for (var j = index + step; j >= 0 && j < items.length; j += step) {
        if (items[j] is SizedBox) continue;
        return items[j] is _SettingsSectionHeader;
      }
      return true;
    }

    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      if (item is SizedBox) continue;
      if (item is _SettingsSectionHeader) {
        children.add(item);
        continue;
      }
      final first = isBoundary(i, -1);
      Widget child = item;
      bool isSliderLabel(Widget w) =>
          w is Text && (w.data?.contains(': ') ?? false);
      if (item is _SettingsFieldLabel &&
          i + 2 < items.length &&
          isSliderLabel(items[i + 1]) &&
          items[i + 2] is TvSafeSlider) {
        final label = items[i + 1] as Text;
        final slider = items[i + 2];
        i += 2;
        child = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [item, _sliderRow(label, slider)],
        );
      } else if (isSliderLabel(item) &&
          i + 1 < items.length &&
          items[i + 1] is TvSafeSlider) {
        child = _sliderRow(item as Text, items[++i]);
      } else if (item is _SettingsFieldLabel && i + 1 < items.length) {
        child = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [item, items[++i]],
        );
      }
      final last = isBoundary(i, 1);
      children.add(
        item is Card
            ? Padding(
                padding: EdgeInsets.only(bottom: last ? 14 : 2),
                child: item,
              )
            : _configCard(child, i, first: first, last: last),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }

  Widget _sliderRow(Text label, Widget slider) {
    final parts = label.data!.split(': ');
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(parts.first)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: scheme.secondaryContainer,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                parts.sublist(1).join(': '),
                style: TextStyle(
                  color: scheme.onSecondaryContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        slider,
      ],
    );
  }

  Widget _configCard(
    Widget child,
    int index, {
    bool first = true,
    bool last = true,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final radius = appSettings.geoRadius(16);
    return Container(
      key: ValueKey('settings-config-card-$index'),
      width: double.infinity,
      margin: EdgeInsets.only(bottom: last ? 14 : 2),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow.withValues(alpha: 0.65),
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(first ? radius : 4),
          bottom: Radius.circular(last ? radius : 4),
        ),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.45),
        ),
        boxShadow: appSettings.cardShadows && !appSettings.isTvLayout && last
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.16),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
  }

  /// TV: ↑ na primeira linha e ↓ na última linha de uma coluna
  /// (pastas ou conteúdo) param ali — não pulam pra coluna do
  /// lado (Leandro, 21/12/2026). De lado é ←/→, como sempre.
  Widget _stopVerticalEnds(Widget child, {bool allowUpExit = false}) {
    return Focus(
      canRequestFocus: false,
      onKeyEvent: (node, event) {
        if (appSettings.effectiveLayout != LayoutMode.tv) {
          return KeyEventResult.ignored;
        }
        if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
          return KeyEventResult.ignored;
        }
        final up = event.logicalKey == LogicalKeyboardKey.arrowUp;
        final down = event.logicalKey == LogicalKeyboardKey.arrowDown;
        if (!up && !down) return KeyEventResult.ignored;
        final primary = FocusManager.instance.primaryFocus;
        final primaryCtx = primary?.context;
        if (primary == null || primaryCtx == null) {
          return KeyEventResult.ignored;
        }
        // Foco fora desta coluna: não interfere.
        var inside = false;
        primaryCtx.visitAncestorElements((e) {
          if (e == node.context) inside = true;
          return !inside;
        });
        if (!inside) return KeyEventResult.ignored;
        double? topOf(FocusNode n) {
          final box = n.context?.findRenderObject() as RenderBox?;
          if (box == null || !box.hasSize) return null;
          return box.localToGlobal(Offset.zero).dy;
        }

        final myTop = topOf(primary);
        if (myTop == null) return KeyEventResult.ignored;
        var edge = myTop;
        for (final n in node.descendants) {
          if (!n.canRequestFocus || n.skipTraversal) continue;
          final t = topOf(n);
          if (t == null) continue;
          edge = up ? (t < edge ? t : edge) : (t > edge ? t : edge);
        }
        final atEdge = up ? myTop <= edge + 1 : myTop >= edge - 1;
        // Na coluna de pastas, ↑ no topo sai pra busca que mora
        // na linha do título; ↓ no fim continua parado.
        if (up && allowUpExit) return KeyEventResult.ignored;
        return atEdge ? KeyEventResult.handled : KeyEventResult.ignored;
      },
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Grade de cartões é o padrão em toda interface, inclusive
    // TV: nada de lista lateral mestre-detalhe. Pasta aberta
    // vira tela própria espaçosa; voltar retorna pra grade
    // (Leandro, 21/12/2026).
    return ListenableBuilder(
      listenable: Listenable.merge([
        appSettings,
        profileStore,
        simklAuth,
        addonStore,
        channelStore,
        overviewLangNotifier,
        tmdbKeyNotifier,
        tmdbFeaturesNotifier,
        diskCacheConfigNotifier,
      ]),
      builder: (context, _) {
        final open = _openNarrow;
        if (open != null) {
          return Scaffold(
            appBar: AppBar(
              leading: IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => setState(() => _openNarrow = null),
              ),
              title: Text(_categories[open].title),
            ),
            body: _stopVerticalEnds(
              _content(open, wide: false),
              allowUpExit: true,
            ),
          );
        }
        // Título + busca + filtro na mesma linha quando cabe
        // (TV/PC/deitado); celular em pé mantém busca no corpo.
        final searchInTitle =
            appSettings.isTvLayout || MediaQuery.sizeOf(context).width >= 700;
        return Scaffold(
          appBar: AppBar(
            title: searchInTitle
                ? Row(
                    children: [
                      const Text('Configurações'),
                      const SizedBox(width: 20),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 430),
                            child: _searchField(inTitleBar: true),
                          ),
                        ),
                      ),
                    ],
                  )
                : const Text('Configurações'),
          ),
          // ↑ na primeira linha da grade sai pra busca do
          // título; ↓ na última para ali, sem pular pra barra
          // de navegação.
          body: _stopVerticalEnds(
            _categoryGrid(searchInTitle: searchInTitle),
            allowUpExit: true,
          ),
        );
      },
    );
  }

  // --- Conteúdo de cada categoria -------------------------------------

  Widget _profilesContent(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          Icons.person_outline,
          'Perfil atual',
          subtitle:
              'Tema, cor, fonte, layout e login do Simkl são de '
              'cada perfil; ficam neste aparelho por enquanto.',
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Text(
            profileStore.active.emoji,
            style: const TextStyle(fontSize: 28),
          ),
          title: Text(profileStore.active.name),
          subtitle: Text(profileStore.active.ageLabel),
          trailing: FilledButton.tonal(
            onPressed: () =>
                Navigator.of(context)
                    .push(fadeSlideRoute(builder: (_) => const ProfilesPage())),
            child: const Text('Trocar / gerenciar'),
          ),
        ),
        ValueListenableBuilder<bool>(
          valueListenable: profilesOnStartupNotifier,
          builder: (context, on, _) => SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Sempre abrir a tela de perfis ao iniciar'),
            subtitle: const Text(
              'Ligado (padrão): com 2 ou mais usuários, pergunta '
              '"Quem vai assistir?" ao abrir; com 1 só, entra '
              'direto nele. Desligado, entra no usuário anterior.',
            ),
            value: on,
            onChanged: setProfilesOnStartup,
          ),
        ),
        ValueListenableBuilder<int>(
          valueListenable: tvIdleProfileMinutesNotifier,
          builder: (context, minutes, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('Sessão ociosa na TV'),
                subtitle: Text(
                  'Depois desse tempo sem uso — app fechado, em '
                  'segundo plano ou parado na tela — volta pra '
                  '"Quem vai assistir?" e limpa o cache leve '
                  '(imagens e buscas em memória; login e '
                  'biblioteca ficam). Só na TV e com 2 ou mais '
                  'usuários; não interrompe vídeo tocando.',
                ),
              ),
              TvEditGate(
                current: minutes,
                onRestore: (v) => setTvIdleProfileMinutes(v as int? ?? 60),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final option in tvIdleProfileOptions)
                      ChoiceChip(
                        label: Text(switch (option) {
                          0 => 'Desligado',
                          60 => '1 hora',
                          120 => '2 horas',
                          240 => '4 horas',
                          _ => '$option min',
                        }),
                        selected: minutes == option,
                        onSelected: (_) => setTvIdleProfileMinutes(option),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _sectionHeader(
          Icons.content_copy_outlined,
          'Cópia da configuração',
          subtitle:
              'Clonar este perfil ou levar a configuração pra '
              'outro aparelho.',
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: () async {
                final clone = await profileStore.clone(profileStore.activeId);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        clone == null
                            ? 'Não deu pra clonar o perfil.'
                            : 'Perfil clonado: ${clone.name} (sem PIN e '
                                  'sem login do Simkl).',
                      ),
                    ),
                  );
                }
              },
              icon: const Icon(Icons.copy_outlined),
              label: const Text('Clonar perfil atual'),
            ),
            OutlinedButton.icon(
              onPressed: () => showExportConfigDialog(context),
              icon: const Icon(Icons.upload_outlined),
              label: const Text('Exportar configuração'),
            ),
            OutlinedButton.icon(
              onPressed: () => showImportConfigDialog(context),
              icon: const Icon(Icons.download_outlined),
              label: const Text('Importar configuração'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'Exportar gera um JSON sem segredos: nada de PIN, token '
          'do Simkl, chave do TMDB ou senha de lista de canais.',
          style: TextStyle(fontSize: 12),
        ),
      ],
    );
  }

  /// Cabeçalho visual de seção dentro da subpágina: ícone em caixa
  /// tonal + título (+ resumo curto do que a seção faz) e uma linha
  /// separando do resto. Não é focável — é orientação, não controle.
  Widget _sectionHeader(IconData icon, String title, {String? subtitle}) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return _SettingsSectionHeader(
      child: Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: scheme.secondaryContainer,
                borderRadius: BorderRadius.circular(appSettings.geoRadius(12)),
              ),
              child: Icon(icon, size: 20, color: scheme.onSecondaryContainer),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Rótulo de um campo dentro da seção (menor que o cabeçalho,
  /// pra hierarquia ficar óbvia de relance e no foco da TV).
  Widget _fieldLabel(String title) => _SettingsFieldLabel(
    child: Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall
            ?.copyWith(fontWeight: FontWeight.w600),
      ),
    ),
  );

  /// Contas: conta do app, Simkl e TMDB num lugar só — contas
  /// futuras entram aqui como seção nova.
  Widget _accountContent(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          Icons.apps_outlined,
          'Conta do app',
          subtitle: 'Perfis e configurações neste aparelho.',
        ),
        const Text(
          'Ainda não há conta do PotePlay: perfis e configurações '
          'ficam neste aparelho. Quando a conta do app chegar '
          '(sincronizar perfis e configurações), ela mora aqui.',
        ),
        const SizedBox(height: 24),
        _sectionHeader(
          Icons.cloud_done_outlined,
          'Conta Simkl',
          subtitle:
              'Catálogo, biblioteca e sincronização do que você '
              'assiste.',
        ),
        Text(
          simklAuth.isLoggedIn
              ? 'Você está conectado ao Simkl.'
              : 'Buscar e descobrir exigem login no Simkl.',
        ),
        const SizedBox(height: 12),
        if (simklAuth.isLoggedIn) _simklSyncStatus(context),
        if (simklAuth.isLoggedIn)
          OutlinedButton.icon(
            onPressed: () async {
              await simklAuth.logout(defaultClientId);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Você saiu do Simkl.')),
                );
              }
            },
            icon: const Icon(Icons.logout),
            label: const Text('Sair do Simkl'),
          )
        else
          FilledButton.icon(
            onPressed: simklAuth.busy ? null : () => loginSimkl(context),
            icon: const Icon(Icons.login),
            label: Text(
              simklAuth.busy ? 'Abrindo o navegador…' : 'Entrar com Simkl',
            ),
          ),
        const SizedBox(height: 24),
        _sectionHeader(
          Icons.movie_outlined,
          'Conta TMDB',
          subtitle:
              'Sinopses, elenco e imagens em português (chave '
              'grátis, opcional).',
        ),
        _tmdbSection(context),
        const SizedBox(height: 24),
        _sectionHeader(
          Icons.list_alt_outlined,
          'Trakt',
          subtitle: 'Busca de listas públicas pelo nome, na aba Listas.',
        ),
        _traktSection(context),
        const SizedBox(height: 24),
        _sectionHeader(
          Icons.animation_outlined,
          'AniList',
          subtitle:
              'Catálogo de anime sem login; conectando, o '
              'rastreio de anime passa a ser nela.',
        ),
        _anilistSection(context),
      ],
    );
  }

  Widget _anilistSection(BuildContext context) {
    return AnimatedBuilder(
      animation: aniListAuth,
      builder: (context, _) {
        if (aniListAuth.isConnected) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Conectado como ${aniListAuth.userName ?? 'usuário AniList'}. '
                'Anime marcado aqui sobe pra sua lista AniList; '
                'filme e série continuam no Simkl.',
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  await aniListAuth.disconnect();
                  if (context.mounted) setState(() {});
                },
                icon: const Icon(Icons.logout, size: 16),
                label: const Text('Sair da AniList'),
              ),
            ],
          );
        }
        final uri = aniListAuth.authorizeUri();
        final isTv = appSettings.effectiveLayout == LayoutMode.tv;
        final isPhone = appSettings.effectiveLayout == LayoutMode.phone;
        // Entrar pelo celular: QR abre página local, o celular
        // aprova na página oficial da AniList e envia o token
        // de volta. Na TV é o caminho principal (nada de
        // digitar token com controle); no PC é alternativa.
        Future<void> loginByPhone() async {
          final connected = await showAniListPhoneLoginDialog(
            context,
            authorizeUri: uri!,
            onToken: (token) async {
              try {
                await aniListAuth.connectWithToken(token);
                return null;
              } catch (e) {
                return e.toString().replaceFirst('Bad state: ', '');
              }
            },
          );
          if (connected && context.mounted) {
            setState(() {});
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'AniList conectada: '
                  '${aniListAuth.userName ?? ''}. Rastreio de '
                  'anime agora é nela.',
                ),
              ),
            );
          }
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Sem conectar, anime já vem do catálogo AniList e '
              'o rastreio fica no Simkl. Conectando, status, '
              'progresso e nota de anime passam a morar na sua '
              'lista AniList. O login é na página web de '
              'aprovação da AniList (vale cerca de 1 ano; nunca '
              'compartilhe o token).',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 8),
            if (uri == null) ...[
              const Text(
                'O registro oficial do PotePlay na AniList está '
                'pendente. Quem quiser usar já pode registrar um '
                'app próprio: em anilist.co/settings/developer, '
                '"Create New Client" com redirect '
                'https://anilist.co/api/v2/oauth/pin, e colar só '
                'o Client ID aqui. Nunca cole o Client Secret.',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 8),
              if (!isTv)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => openExternalUrl(
                      'https://anilist.co/settings/developer',
                    ),
                    icon: const Icon(Icons.open_in_new, size: 16),
                    label: const Text('Registrar um app na AniList'),
                  ),
                ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Flexible(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 280),
                      child: TvTextField(
                        controller: _anilistClientController,
                        decoration: const InputDecoration(
                          labelText: 'Client ID da AniList',
                          isDense: true,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () async {
                      await aniListAuth.saveOwnClientId(
                        _anilistClientController.text,
                      );
                      _anilistClientController.clear();
                      if (context.mounted) setState(() {});
                    },
                    child: const Text('Salvar'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ] else ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (isTv)
                    FilledButton.icon(
                      onPressed: loginByPhone,
                      icon: const Icon(Icons.qr_code_2, size: 16),
                      label: const Text(
                        'Entrar com AniList pelo celular (QR)',
                      ),
                    )
                  else ...[
                    FilledButton.icon(
                      onPressed: () => openExternalUrl(uri.toString()),
                      icon: const Icon(Icons.login, size: 16),
                      label: const Text('Entrar com AniList'),
                    ),
                    if (!isPhone)
                      OutlinedButton.icon(
                        onPressed: loginByPhone,
                        icon: const Icon(Icons.qr_code_2, size: 16),
                        label: const Text('Entrar pelo celular (QR)'),
                      ),
                  ],
                ],
              ),
              if (isTv)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'O QR abre no celular a página de aprovação '
                    'da AniList; você aprova lá e o token volta '
                    'sozinho pra TV.',
                    style: TextStyle(fontSize: 12),
                  ),
                )
              else
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'Aprove na página da AniList e cole aqui '
                    'embaixo o token que ela mostrar.',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              if (officialAniListClientId.isEmpty &&
                  aniListAuth.ownClientId.isNotEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () async {
                      await aniListAuth.saveOwnClientId('');
                      if (context.mounted) setState(() {});
                    },
                    icon: const Icon(Icons.delete_outline, size: 16),
                    label: const Text('Apagar Client ID próprio'),
                  ),
                ),
            ],
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Flexible(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: TvTextField(
                      controller: _anilistTokenController,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Token da AniList (reserva)',
                        isDense: true,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: aniListAuth.busy
                      ? null
                      : () async {
                          try {
                            final name = await aniListAuth.connectWithToken(
                              _anilistTokenController.text,
                            );
                            _anilistTokenController.clear();
                            if (context.mounted) {
                              setState(() {});
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'AniList conectada: $name. Rastreio '
                                    'de anime agora é nela.',
                                  ),
                                ),
                              );
                            }
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(e.toString())),
                              );
                            }
                          }
                        },
                  child: const Text('Conectar'),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _traktSection(BuildContext context) {
    final hasOwn = traktClientIdNotifier.value.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'O Trakt deixa pesquisar listas públicas pelo nome, '
          'sem login e sem VIP — mas exige o Client ID de um '
          'app registrado. O registro oficial do PotePlay está '
          'pendente (conta Trakt + GitHub verificado e pedido '
          'de produção somente-leitura). Enquanto isso, quem '
          'quiser pode registrar um app próprio e colar o '
          'Client ID aqui; ele fica só neste aparelho. Nunca '
          'cole o Client Secret: leitura pública não usa '
          'segredo.',
          style: TextStyle(fontSize: 12),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => openExternalUrl(
              'https://developer.trakt.tv/docs/create-an-app',
            ),
            icon: const Icon(Icons.open_in_new, size: 16),
            label: const Text('Registrar um app no Trakt'),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 280),
                child: TvTextField(
                  controller: _traktController,
                  decoration: InputDecoration(
                    labelText: hasOwn
                        ? 'Client ID salvo (cole outro pra trocar)'
                        : 'Client ID do Trakt',
                    isDense: true,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: () async {
                final value = _traktController.text.trim();
                if (value.isEmpty) return;
                final prefs = await SharedPreferences.getInstance();
                await prefs.setString('trakt_client_id', value);
                traktClientIdNotifier.value = value;
                _traktController.clear();
                if (context.mounted) {
                  setState(() {});
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Client ID do Trakt salvo neste aparelho.'),
                    ),
                  );
                }
              },
              child: const Text('Salvar'),
            ),
            if (hasOwn)
              IconButton(
                tooltip: 'Apagar Client ID',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  final prefs = await SharedPreferences.getInstance();
                  await prefs.remove('trakt_client_id');
                  traktClientIdNotifier.value = '';
                  if (context.mounted) setState(() {});
                },
              ),
          ],
        ),
        const SizedBox(height: 16),
        AnimatedBuilder(
          animation: traktAuth,
          builder: (context, _) {
            if (traktAuth.isConnected) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Conectado como ${traktAuth.userName ?? 'usuário Trakt'}. '
                    'A aba Trakt aparece na caixa de rastreio do '
                    'Detalhe (watchlist, histórico e nota; o Trakt '
                    'não tem Em pausa/Abandonado).',
                    style: const TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await traktAuth.disconnect();
                      if (context.mounted) setState(() {});
                    },
                    icon: const Icon(Icons.logout, size: 16),
                    label: const Text('Sair do Trakt'),
                  ),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Pra rastrear no Trakt, conecte sua conta: '
                  'cole também o Client Secret do seu app '
                  '(fica só neste aparelho, nunca exporta) e '
                  'aprove o código em trakt.tv/activate.',
                  style: TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Flexible(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 280),
                        child: TvTextField(
                          controller: _traktSecretController,
                          obscureText: true,
                          decoration: InputDecoration(
                            labelText: traktAuth.hasOwnSecret
                                ? 'Client Secret salvo (cole outro pra trocar)'
                                : 'Client Secret do Trakt',
                            isDense: true,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: traktAuth.busy
                          ? null
                          : () async {
                              try {
                                await traktAuth.saveOwnCredentials(
                                  traktClientIdNotifier.value,
                                  _traktSecretController.text,
                                );
                                _traktSecretController.clear();
                                final code = await traktAuth
                                    .requestDeviceCode();
                                if (!context.mounted) return;
                                unawaited(
                                  openExternalUrl(code.verificationUrl),
                                );
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Aprove o código ${code.userCode} '
                                      'em ${code.verificationUrl}',
                                    ),
                                    duration: const Duration(seconds: 30),
                                  ),
                                );
                                final name = await traktAuth.pollDeviceToken(
                                  deviceCode: code.deviceCode,
                                  interval: code.interval,
                                  expiresIn: code.expiresIn,
                                );
                                if (context.mounted) {
                                  setState(() {});
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Trakt conectado: $name.'),
                                    ),
                                  );
                                }
                              } catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(e.toString())),
                                  );
                                }
                              }
                            },
                      child: const Text('Conectar Trakt'),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  /// Sincronização com o Simkl: alterações feitas com o Simkl
  /// indisponível ficam guardadas no aparelho e sobem sozinhas;
  /// aqui dá pra ver o que falta e forçar o envio agora.
  Widget _simklSyncStatus(BuildContext context) {
    // Carrega a fila persistida (o notifier atualiza a tela).
    api.pendingChanges();
    unawaited(api.loadLocalLibrary());
    return ValueListenableBuilder<List<PendingSyncChange>>(
      valueListenable: SimklApi.pendingNotifier,
      builder: (context, pending, _) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                pending.isEmpty
                    ? 'Tudo sincronizado com o Simkl.'
                    : '${pending.length} alteração(ões) guardada(s) '
                          'neste aparelho, aguardando subir pro Simkl. '
                          'Elas já valem aqui e sobem sozinhas quando '
                          'o Simkl voltar.',
              ),
              FutureBuilder<(int, int, int)>(
                future: () async {
                  final stats = await api.localLibraryStats();
                  final copy = await api.simklCopyCount();
                  return (stats.$1, stats.$2, copy);
                }(),
                builder: (context, snap) {
                  final stats = snap.data;
                  if (stats == null || (stats.$1 == 0 && stats.$3 == 0)) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Cópia completa do Simkl neste aparelho: '
                      '${stats.$3} título(s). '
                      'Editados aqui: ${stats.$1}, '
                      '${stats.$2 == 0 ? 'todos pareados (backup).' : '${stats.$2} ainda não pareado(s).'}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  );
                },
              ),
              for (final change in pending.take(5))
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '• ${change.title} — ${change.description}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              if (pending.length > 5)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '• e mais ${pending.length - 5}…',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  try {
                    final sent = await api.forceSync();
                    final left = SimklApi.pendingNotifier.value.length;
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(
                          left == 0
                              ? 'Sincronizado com o Simkl.'
                              : 'Subiram $sent; ainda faltam $left '
                                    '(o Simkl segue indisponível).',
                        ),
                      ),
                    );
                  } catch (e) {
                    messenger.showSnackBar(
                      SnackBar(content: Text('Não deu pra sincronizar: $e')),
                    );
                  }
                },
                icon: const Icon(Icons.sync),
                label: const Text('Sincronizar agora'),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Botão grande de pré-configuração da geometria: símbolo da
  /// forma dentro, desenhado com o próprio raio da opção.
  Widget _geometryButton(BuildContext context, GeometryPreset g) {
    final scheme = Theme.of(context).colorScheme;
    final selected = appSettings.geometry == g;
    final symbolRadius = switch (g) {
      GeometryPreset.quadrado => 0.0,
      GeometryPreset.suave => 6.0,
      GeometryPreset.arredondado => 14.0,
      GeometryPreset.redondo => 999.0,
    };
    return Semantics(
      button: true,
      selected: selected,
      label: 'Geometria ${g.label}',
      child: TvFocusFrame(
        child: InkWell(
          onTap: () => appSettings.setGeometry(g),
          borderRadius: BorderRadius.circular(appSettings.geoRadius(12)),
          child: Container(
            width: 132,
            constraints: const BoxConstraints(minHeight: 96),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: selected
                  ? scheme.primary.withValues(alpha: 0.16)
                  : scheme.surfaceContainerHighest.withValues(alpha: 0.5),
              border: Border.all(
                color: selected ? scheme.primary : scheme.outlineVariant,
                width: selected ? 2 : 1,
              ),
              borderRadius: BorderRadius.circular(appSettings.geoRadius(12)),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 56,
                  height: 36,
                  decoration: BoxDecoration(
                    color: selected ? scheme.primary : scheme.onSurfaceVariant,
                    borderRadius: BorderRadius.circular(symbolRadius),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  g.label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Botão grande do modelo de navegação, com desenho de como
  /// fica: coluna à esquerda ou cabeçalho no topo.
  Widget _navPlacementButton(BuildContext context, NavPlacement n) {
    final scheme = Theme.of(context).colorScheme;
    final selected = appSettings.navPlacement == n;
    final bar = selected ? scheme.primary : scheme.onSurfaceVariant;
    final content = scheme.surfaceContainerHighest;
    Widget line(double w) => Container(
      width: w,
      height: 6,
      decoration: BoxDecoration(
        color: content,
        borderRadius: BorderRadius.circular(3),
      ),
    );
    final diagram = switch (n) {
      NavPlacement.side => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 14,
            height: 44,
            decoration: BoxDecoration(
              color: bar,
              borderRadius: BorderRadius.circular(appSettings.geoRadius(4)),
            ),
          ),
          const SizedBox(width: 8),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              line(52),
              const SizedBox(height: 8),
              line(40),
              const SizedBox(height: 8),
              line(46),
            ],
          ),
        ],
      ),
      NavPlacement.top => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 74,
            height: 14,
            decoration: BoxDecoration(
              color: bar,
              borderRadius: BorderRadius.circular(appSettings.geoRadius(4)),
            ),
          ),
          const SizedBox(height: 8),
          line(52),
          const SizedBox(height: 8),
          line(40),
        ],
      ),
    };
    return Semantics(
      button: true,
      selected: selected,
      label: 'Navegação no PC e na TV: ${n.label}',
      child: TvFocusFrame(
        child: InkWell(
          onTap: () => appSettings.setNavPlacement(n),
          borderRadius: BorderRadius.circular(appSettings.geoRadius(12)),
          child: Container(
            width: 176,
            constraints: const BoxConstraints(minHeight: 120),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: selected
                  ? scheme.primary.withValues(alpha: 0.16)
                  : scheme.surfaceContainerHighest.withValues(alpha: 0.5),
              border: Border.all(
                color: selected ? scheme.primary : scheme.outlineVariant,
                width: selected ? 2 : 1,
              ),
              borderRadius: BorderRadius.circular(appSettings.geoRadius(12)),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(height: 48, child: Center(child: diagram)),
                const SizedBox(height: 8),
                Text(
                  n.label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _appearanceContent(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          Icons.palette_outlined,
          'Tema e cor',
          subtitle: 'Claro, escuro ou do sistema — e a cor de destaque.',
        ),
        _fieldLabel('Tema'),
        TvEditGate(
          current: appSettings.themeMode,
          onRestore: (v) => appSettings.setThemeMode(v as ThemeMode),
          child: SegmentedButton<ThemeMode>(
            segments: const [
              ButtonSegment(
                value: ThemeMode.dark,
                icon: Icon(Icons.dark_mode_outlined),
                label: Text('Escuro'),
              ),
              ButtonSegment(
                value: ThemeMode.light,
                icon: Icon(Icons.light_mode_outlined),
                label: Text('Claro'),
              ),
              ButtonSegment(
                value: ThemeMode.system,
                icon: Icon(Icons.brightness_auto_outlined),
                label: Text('Sistema'),
              ),
            ],
            selected: {appSettings.themeMode},
            onSelectionChanged: (v) => appSettings.setThemeMode(v.first),
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: const Text('Preto AMOLED'),
          subtitle: const Text(
            'No modo escuro, fundo preto puro; a cor de destaque '
            'continua nos ícones e botões. Desligado, valem os '
            'tons da paleta.',
            style: TextStyle(fontSize: 12),
          ),
          value: appSettings.amoledBlack,
          onChanged: appSettings.setAmoledBlack,
        ),
        const SizedBox(height: 12),
        _fieldLabel('Cor de destaque'),
        // Temas em retângulos em pé, rolagem lateral (0.1.4):
        // círculo dividido nas cores do tema + nome embaixo.
        // Sistema mostra a cor real detectada, não o verde.
        SizedBox(
          height: 128,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: palettes.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, i) {
              final p = palettes[i];
              final seed = p.id == 'sistema'
                  ? (SystemColors.instance.seed.value ?? p.seed)
                  : p.seed;
              final scheme = ColorScheme.fromSeed(
                seedColor: seed,
                brightness: Brightness.dark,
              );
              final selected = appSettings.paletteId == p.id;
              return TvFocusFrame(
                radius: 14,
                child: InkWell(
                  borderRadius: BorderRadius.circular(
                    appSettings.geoRadius(14),
                  ),
                  onTap: () => appSettings.setPalette(p.id),
                  child: Container(
                    width: 92,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(
                        appSettings.geoRadius(14),
                      ),
                      border: Border.all(
                        color: selected
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.outlineVariant
                                  .withValues(alpha: 0.5),
                        width: selected ? 2.5 : 1,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CustomPaint(
                          size: const Size(48, 48),
                          painter: _ThemeCirclePainter([
                            scheme.primary,
                            scheme.secondary,
                            scheme.tertiary,
                            p.darkBg ?? scheme.surfaceContainerHighest,
                          ]),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          p.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                        if (selected)
                          Icon(
                            Icons.check_circle,
                            size: 16,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        if (appSettings.paletteId == 'sistema') ...[
          const SizedBox(height: 8),
          ValueListenableBuilder<String?>(
            valueListenable: SystemColors.instance.source,
            builder: (context, source, _) => Text(
              source == null
                  ? 'Nenhuma cor do sistema detectada ainda: vale o '
                        'verde de reserva. No Linux o app procura '
                        'sozinho Noctalia e pywal/wallust.'
                  : 'Cor detectada de: $source. Mudou no sistema, '
                        'muda aqui sozinho.',
              style: const TextStyle(fontSize: 12),
            ),
          ),
          const SizedBox(height: 8),
          TvTextField(
            decoration: const InputDecoration(
              isDense: true,
              labelText: 'Arquivo de paleta JSON (opcional, reserva)',
              hintText: '~/.cache/wal/colors.json',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (v) async {
              final prefs = await SharedPreferences.getInstance();
              await prefs.setString('system_colors_path', v.trim());
              await SystemColors.instance.refresh();
            },
          ),
        ],
        const SizedBox(height: 24),
        _sectionHeader(Icons.rounded_corner_outlined, 'Geometria'),
        const Text(
          'O quanto o app é quadrado ou arredondado — vale pra '
          'botões, chips, cards, campos e painéis.',
          style: TextStyle(fontSize: 12),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final g in GeometryPreset.values) _geometryButton(context, g),
          ],
        ),
        const SizedBox(height: 24),
        _sectionHeader(
          Icons.text_fields_outlined,
          'Texto e layout',
          subtitle:
              'Escala do texto e da interface, e o jeito de '
              'navegar em cada aparelho.',
        ),
        Text('Tamanho da fonte: ${(appSettings.fontScale * 100).round()}%'),
        TvSafeSlider(
          value: appSettings.fontScale,
          min: 0.8,
          max: 1.4,
          divisions: 12,
          onChanged: appSettings.setFontScale,
        ),
        const SizedBox(height: 12),
        Text('Escala da interface: ${(appSettings.uiScale * 100).round()}%'),
        TvSafeSlider(
          value: appSettings.uiScale,
          min: 0.8,
          max: 1.3,
          divisions: 10,
          onChanged: appSettings.setUiScale,
        ),
        const SizedBox(height: 16),
        _fieldLabel('Cartazes visíveis'),
        Text('Colunas no celular: ${appSettings.posterColumnsPhone}'),
        TvSafeSlider(
          value: appSettings.posterColumnsPhone.toDouble(),
          min: 2,
          max: 6,
          divisions: 4,
          label: '${appSettings.posterColumnsPhone}',
          onChanged: (v) => appSettings.setPosterColumnsPhone(v.round()),
        ),
        Text('Colunas na TV: ${appSettings.posterColumnsTv}'),
        TvSafeSlider(
          value: appSettings.posterColumnsTv.toDouble(),
          min: 2,
          max: 8,
          divisions: 6,
          label: '${appSettings.posterColumnsTv}',
          onChanged: (v) => appSettings.setPosterColumnsTv(v.round()),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Sombras nos cartões e botões'),
          subtitle: const Text(
            'Separa cartões e botões do fundo em qualquer tema, '
            'inclusive tema do papel de parede.',
          ),
          value: appSettings.cardShadows,
          onChanged: appSettings.setCardShadows,
        ),
        _fieldLabel('Modelo de card'),
        TvEditGate(
          current: appSettings.contentViewMode,
          onRestore: (v) =>
              appSettings.setContentViewMode(v as ContentViewMode),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in ContentViewMode.values)
                TvFocusFrame(
                  exactRadius: appSettings.geometry.radii.chip,
                  child: ChoiceChip(
                    label: Text(m.label),
                    selected: appSettings.contentViewMode == m,
                    onSelected: (_) => appSettings.setContentViewMode(m),
                  ),
                ),
            ],
          ),
        ),
        const Text(
          'Card compacto põe o título dentro da capa e '
          'economiza espaço em todas as telas; card '
          'confortável é o padrão, com o título embaixo; '
          'lista detalhada mostra linhas com capa maior e '
          'informações nas páginas de conteúdo.',
          style: TextStyle(fontSize: 12),
        ),
        Text('Linhas na TV: ${appSettings.posterRowsTv}'),
        TvSafeSlider(
          value: appSettings.posterRowsTv.toDouble(),
          min: 1,
          max: 4,
          divisions: 3,
          label: '${appSettings.posterRowsTv}',
          onChanged: (v) => appSettings.setPosterRowsTv(v.round()),
        ),
        const SizedBox(height: 24),
        _fieldLabel('Layout'),
        // Chips com moldura própria: no seletor segmentado a
        // opção focada no controle era invisível (21/12/2026).
        TvEditGate(
          current: appSettings.layout,
          onRestore: (v) => appSettings.setLayout(v as LayoutMode),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (mode, icon, label) in const [
                (LayoutMode.auto, Icons.auto_awesome_outlined, 'Automático'),
                (LayoutMode.pc, Icons.computer_outlined, 'PC'),
                (LayoutMode.phone, Icons.smartphone_outlined, 'Celular'),
                (LayoutMode.tv, Icons.tv_outlined, 'TV'),
              ])
                TvFocusFrame(
                  exactRadius: appSettings.geometry.radii.chip,
                  child: ChoiceChip(
                    avatar: Icon(icon, size: 16),
                    label: Text(label),
                    selected: appSettings.layout == mode,
                    onSelected: (_) => appSettings.setLayout(mode),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Automático: navegação de PC/TV ou barra inferior '
          'no celular, conforme a largura da janela. TV: '
          'navegação só com direcionais, OK e voltar; segurar '
          'OK num episódio abre o menu de assistido.',
        ),
        const SizedBox(height: 24),
        _sectionHeader(Icons.tv_outlined, 'Navegação no PC e na TV'),
        const Text(
          'No PC e na TV, onde ficam Início, Descobrir, Minha '
          'Lista, Calendário e Canais: coluna à esquerda ou '
          'cabeçalho horizontal no topo. Vale pros dois; '
          'celular mantém a barra inferior.',
          style: TextStyle(fontSize: 12),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final n in NavPlacement.values)
              _navPlacementButton(context, n),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Fechar o app ao voltar na tela inicial'),
          subtitle: const Text(
            'Voltar sobe canto por canto até o Início focado na '
            'navegação; apertar voltar de novo fecha. Desligado, '
            'voltar no Início nunca fecha (bom pra TV).',
          ),
          value: appSettings.closeOnBackAtHome,
          onChanged: appSettings.setCloseOnBackAtHome,
        ),
        const SizedBox(height: 24),
        _sectionHeader(
          Icons.swipe_outlined,
          'Rolagem',
          subtitle: 'Movimento dos carrosséis, listas e páginas.',
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Rolagem suave'),
          subtitle: const Text(
            'Anima carrosséis, listas, páginas e a roda do mouse. '
            'Desligue num aparelho fraco pra rolar com salto '
            'instantâneo e gastar menos.',
          ),
          value: appSettings.smoothScroll,
          onChanged: appSettings.setSmoothScroll,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.eco_outlined),
          title: const Text('Modo econômico'),
          subtitle: const Text(
            'Um interruptor só: sem rolagem infinita (volta o '
            'botão Carregar mais), capas menores, menos '
            'chamadas e sem pré-carga, cache reaproveitado por '
            'mais tempo, sem pré-busca de fileira não vista, '
            'animações reduzidas e busca de fontes uma por vez. '
            'Desligar devolve cada ajuste como estava.',
          ),
          value: appSettings.economicMode,
          onChanged: appSettings.setEconomicMode,
        ),
        const SizedBox(height: 24),
        _sectionHeader(
          Icons.bookmark_outline,
          'Selos na capa',
          subtitle: 'Cada selo liga e desliga sozinho.',
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: const Text('Selo de biblioteca'),
          subtitle: const Text(
            'Marca o que já está na sua lista (some no Continuar '
            'assistindo e na Minha Lista, onde já é óbvio).',
            style: TextStyle(fontSize: 12),
          ),
          value: appSettings.showLibraryBadge,
          onChanged: appSettings.setShowLibraryBadge,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: const Text('Selo de fonte'),
          subtitle: const Text(
            'Cartinhas Simkl/TMDB/extensão no canto da capa.',
            style: TextStyle(fontSize: 12),
          ),
          value: appSettings.showSourceBadge,
          onChanged: appSettings.setShowSourceBadge,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: const Text('Selo de lançamento'),
          subtitle: const Text(
            'Avisa embaixo da capa quando um título salvo acabou '
            'de lançar ou ganhou episódio novo.',
            style: TextStyle(fontSize: 12),
          ),
          value: appSettings.showReleaseBadge,
          onChanged: appSettings.setShowReleaseBadge,
        ),
        const SizedBox(height: 24),
        _sectionHeader(Icons.tab_outlined, 'Abas visíveis'),
        const Text(
          'Quais abas aparecem na navegação deste perfil. '
          'Configurações sempre aparece; pelo menos uma aba '
          'fica visível.',
          style: TextStyle(fontSize: 12),
        ),
        for (final tab in AppTab.values)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(tab.label),
            value: appSettings.isTabVisible(tab),
            onChanged: (v) {
              if (!appSettings.setTabVisible(tab, v) && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Pelo menos uma aba precisa ficar visível.'),
                  ),
                );
              }
            },
          ),
      ],
    );
  }

  /// Pasta Torrent/P2P: tudo que aparece aqui é usado de
  /// verdade pelo resolvedor (torrent.dart). Nasce desligado;
  /// desligado, fonte P2P nem aparece na folha de Fontes.
  Widget _torrentContent(BuildContext context) {
    final mode = appSettings.torrentMode;
    if (_torrentServerController.text.isEmpty &&
        appSettings.torrentServerUrl.isNotEmpty) {
      _torrentServerController.text = appSettings.torrentServerUrl;
    }
    Widget chips<T>(
      List<(T, String)> options,
      T selected,
      void Function(T) onSelected, {
      bool Function(T)? enabled,
    }) {
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (value, label) in options)
            ChoiceChip(
              label: Text(label),
              selected: selected == value,
              onSelected: enabled != null && !enabled(value)
                  ? null
                  : (_) => onSelected(value),
            ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          Icons.hub_outlined,
          'Torrent/P2P',
          subtitle:
              'Opcional e desligado de fábrica. Desligado, fonte P2P '
              'nem aparece e nenhum motor roda. Ligado, P2P só entra '
              'quando você escolhe a fonte na mão — Assistir '
              'automático, troca automática e próximo episódio nunca '
              'escolhem P2P sozinhos. Nenhum conteúdo, extensão ou '
              'chave vem embutido no PotePlay.',
        ),
        _fieldLabel('Modo'),
        chips<TorrentMode>(
          [for (final m in TorrentMode.values) (m, m.label)],
          mode,
          appSettings.setTorrentMode,
          enabled: (m) => m != TorrentMode.local || !AppSettings.deviceIsTv,
        ),
        const SizedBox(height: 8),
        Text(
          AppSettings.deviceIsTv
              ? 'Nesta TV o motor local fica bloqueado: ela não tem '
                    'memória nem armazenamento pra isso. Debrid e '
                    'servidor na rede podem — o trabalho pesado é de '
                    'outro aparelho e a TV só toca HTTP leve, o mesmo '
                    'que um Chromecast tocaria.'
              : 'Debrid e servidor devolvem HTTP leve (serve pra TV e '
                    'pro Chromecast no futuro). Neste aparelho roda o '
                    'motor P2P aqui mesmo, só em aparelho forte.',
          style: const TextStyle(fontSize: 12),
        ),
        if (mode == TorrentMode.debrid) ...[
          const SizedBox(height: 16),
          _sectionHeader(
            Icons.cloud_outlined,
            'Debrid com a sua chave',
            subtitle:
                'O serviço baixa o torrent e devolve HTTP comum. '
                'A chave é sua, fica só neste perfil/aparelho, nunca '
                'é exportada nem aparece em log.',
          ),
          _fieldLabel('Serviço'),
          chips<DebridProvider>(
            [for (final d in DebridProvider.values) (d, d.label)],
            appSettings.debridProvider,
            appSettings.setDebridProvider,
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 320),
                  child: TvTextField(
                    controller: _debridKeyController,
                    obscureText: true,
                    enableInteractiveSelection: true,
                    contextMenuBuilder: (context, state) {
                      return AdaptiveTextSelectionToolbar.buttonItems(
                        anchors: state.contextMenuAnchors,
                        buttonItems: [
                          ContextMenuButtonItem(
                            type: ContextMenuButtonType.paste,
                            onPressed: () {
                              state.pasteText(SelectionChangedCause.toolbar);
                              state.hideToolbar();
                            },
                          ),
                        ],
                      );
                    },
                    decoration: InputDecoration(
                      labelText: appSettings.debridApiKey.isNotEmpty
                          ? 'Chave salva (cole outra pra trocar)'
                          : 'Chave ${appSettings.debridProvider.label}',
                      isDense: true,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () {
                  final value = _debridKeyController.text.trim();
                  if (value.isEmpty) return;
                  appSettings.setDebridApiKey(value);
                  _debridKeyController.clear();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Chave debrid salva neste perfil.'),
                    ),
                  );
                },
                child: const Text('Salvar'),
              ),
              if (appSettings.debridApiKey.isNotEmpty)
                IconButton(
                  tooltip: 'Apagar chave',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => appSettings.setDebridApiKey(''),
                ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Remover do debrid depois de gerar o link'),
            subtitle: const Text(
              'Limpa o torrent da sua conta depois que o link HTTP '
              'é gerado. Desligado, ele fica na conta do serviço.',
            ),
            value: appSettings.torrentRemoveFromDebrid,
            onChanged: appSettings.setTorrentRemoveFromDebrid,
          ),
        ],
        if (mode == TorrentMode.server) ...[
          const SizedBox(height: 16),
          _sectionHeader(
            Icons.dns_outlined,
            'Servidor na rede',
            subtitle:
                'Um aparelho forte da sua rede roda o P2P e serve '
                'HTTP leve pra cá. Endereço do servidor de streaming '
                'compatível com Stremio, por exemplo '
                'http://192.168.0.10:11470. Nada é procurado sozinho.',
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: TvTextField(
                    controller: _torrentServerController,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'Endereço do servidor',
                      hintText: 'http://192.168.0.10:11470',
                      isDense: true,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: () {
                  final value = _torrentServerController.text.trim();
                  if (value.isNotEmpty &&
                      parseTorrentServerUrl(value) == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Endereço inválido. Exemplo: '
                          'http://192.168.0.10:11470',
                        ),
                      ),
                    );
                    return;
                  }
                  appSettings.setTorrentServerUrl(value);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Servidor salvo neste perfil.'),
                    ),
                  );
                },
                child: const Text('Salvar'),
              ),
            ],
          ),
        ],
        if (mode == TorrentMode.local) ...[
          const SizedBox(height: 16),
          _sectionHeader(
            Icons.memory_outlined,
            'Motor neste aparelho',
            subtitle:
                'Aviso: P2P expõe seu IP a peers/trackers e envia '
                '(upload) os pedaços já baixados enquanto assiste. '
                'O motor também pode tentar abrir porta no roteador '
                'e anunciar na rede local. O arquivo fica numa pasta '
                'temporária e é apagado ao fechar o player.',
          ),
          _fieldLabel('Buffer inicial'),
          chips<int>(
            const [
              (16, '16 MB'),
              (32, '32 MB'),
              (64, '64 MB'),
              (128, '128 MB'),
            ],
            appSettings.torrentLocalBufferMb,
            appSettings.setTorrentLocalBufferMb,
          ),
          const Text(
            'Quanto do começo o motor prioriza pra começar sem '
            'travar. Maior = começo mais seguro, espera maior.',
            style: TextStyle(fontSize: 12),
          ),
        ],
        if (mode != TorrentMode.off) ...[
          const SizedBox(height: 16),
          _sectionHeader(
            Icons.tune_outlined,
            'Limites',
            subtitle: 'Valem pro modo escolhido acima.',
          ),
          _fieldLabel('Tamanho máximo do arquivo'),
          chips<int>(
            const [
              (2, '2 GB'),
              (5, '5 GB'),
              (10, '10 GB'),
              (20, '20 GB'),
              (50, '50 GB'),
            ],
            appSettings.torrentMaxSizeGb,
            appSettings.setTorrentMaxSizeGb,
          ),
          const SizedBox(height: 12),
          _fieldLabel('Tempo máximo de espera'),
          chips<int>(
            const [
              (1, '1 min'),
              (3, '3 min'),
              (5, '5 min'),
              (10, '10 min'),
              (20, '20 min'),
            ],
            appSettings.torrentWaitMinutes,
            appSettings.setTorrentWaitMinutes,
          ),
          const Text(
            'Tempo esperando debrid, servidor ou peers prepararem '
            'o vídeo antes de desistir com erro e oferecer outra '
            'fonte.',
            style: TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 12),
          Text(
            appSettings.torrentEnabled
                ? 'Pronto: fontes P2P aparecem na folha de Fontes, '
                      'marcadas como P2P, pra você escolher na mão.'
                : 'Ainda não está pronto: complete o modo acima. '
                      'Enquanto isso, fonte P2P não aparece.',
            style: const TextStyle(fontSize: 12),
          ),
        ],
      ],
    );
  }

  Widget _playerContent(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          Icons.travel_explore_outlined,
          'Fontes',
          subtitle:
              'De onde o vídeo vem: arquivos do aparelho, busca nas '
              'extensões e quais qualidades aparecem.',
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.folder_outlined),
          title: const Text('Arquivos locais e downloads'),
          subtitle: Text(
            isDownloadSupported(
                  isAndroid: Platform.isAndroid,
                  isTvLayout: appSettings.effectiveLayout == LayoutMode.tv,
                )
                ? 'Vídeos do aparelho e downloads pra assistir offline'
                : 'Vídeos do aparelho (download offline é só no celular)',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () =>
              Navigator.of(context)
                  .push(fadeSlideRoute(builder: (_) => const LocalMediaPage())),
        ),
        const SizedBox(height: 12),
        const Text(
          'Busca de fontes: uma por vez respeita a hierarquia '
          'das extensões; simultânea pergunta a todas ao mesmo '
          'tempo. Nos dois modos, o resultado aparece assim '
          'que chega.',
        ),
        const SizedBox(height: 12),
        SegmentedButton<SourceSearchMode>(
          segments: const [
            ButtonSegment(
              value: SourceSearchMode.sequential,
              icon: Icon(Icons.format_list_numbered),
              label: Text('Uma por vez'),
            ),
            ButtonSegment(
              value: SourceSearchMode.simultaneous,
              icon: Icon(Icons.bolt_outlined),
              label: Text('Simultânea'),
            ),
          ],
          selected: {appSettings.sourceMode},
          onSelectionChanged: (v) => appSettings.setSourceMode(v.first),
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Mostrar Assistir/Fontes sempre'),
          subtitle: const Text(
            'Automático (desligado): sem extensão de fontes, '
            'os botões somem do Detalhe e do menu do episódio '
            '(Trailer fica). Ligado: aparecem sempre.',
          ),
          value: appSettings.alwaysShowSourceButtons,
          onChanged: appSettings.setAlwaysShowSourceButtons,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Assistir automático'),
          subtitle: const Text(
            'OK rápido num episódio (TV) busca a fonte pelas '
            'configurações abaixo e reproduz direto. Desligado, '
            'OK abre a folha de Fontes pra escolher.',
          ),
          value: appSettings.autoPlayEpisode,
          onChanged: appSettings.setAutoPlayEpisode,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Normalizar volume'),
          subtitle: const Text(
            'Equilibra diálogo baixo e explosão alta. Modo '
            'econômico usa o filtro leve. Também fica no painel '
            'de áudio do player.',
          ),
          value: appSettings.volumeNormalization,
          onChanged: appSettings.setVolumeNormalization,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Toque no episódio abre menu (celular)'),
          subtitle: const Text(
            'Ligado: tocar num episódio abre assistir/fontes/'
            'marcar. Desligado: vai direto pras fontes.',
          ),
          value: appSettings.episodeTapOpensMenu,
          onChanged: appSettings.setEpisodeTapOpensMenu,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Próximo episódio automático'),
          subtitle: const Text(
            'Nos últimos 15 segundos aparece o card do próximo '
            'episódio com contagem; no fim, pula sozinho.',
          ),
          value: appSettings.nextEpisodeAutoplay,
          onChanged: appSettings.setNextEpisodeAutoplay,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Pré-buscar fontes do próximo episódio'),
          subtitle: const Text(
            'Perto do fim, busca as fontes do próximo em segundo '
            'plano pra pular sem esperar. Modo econômico desliga.',
          ),
          value: appSettings.prefetchNextEpisode,
          onChanged: appSettings.setPrefetchNextEpisode,
        ),
        const SizedBox(height: 16),
        if (Platform.isAndroid) ...[
          _sectionHeader(
            Icons.volume_up_outlined,
            'Volume e orientação (Android)',
            subtitle: 'Celular e TV: um volume só, tela deitada.',
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Volume pareado com o aparelho'),
            subtitle: const Text(
              'Slider, gesto e botões físicos mexem no mesmo '
              'volume do celular/TV. Desligado, o volume do '
              'player fica separado, como no PC.',
            ),
            value: appSettings.pairVolumeWithDevice,
            onChanged: appSettings.setPairVolumeWithDevice,
          ),
          const SizedBox(height: 8),
          _fieldLabel('Orientação ao assistir'),
          SegmentedButton<PlayerOrientation>(
            segments: const [
              ButtonSegment(
                value: PlayerOrientation.landscape,
                icon: Icon(Icons.screen_lock_landscape_outlined),
                label: Text('Horizontal fixo'),
              ),
              ButtonSegment(
                value: PlayerOrientation.auto,
                icon: Icon(Icons.screen_rotation_outlined),
                label: Text('Automático'),
              ),
            ],
            selected: {appSettings.playerOrientation},
            onSelectionChanged: (v) =>
                appSettings.setPlayerOrientation(v.first),
          ),
          const SizedBox(height: 16),
        ],
        _sectionHeader(
          Icons.gesture_outlined,
          'Atalhos e gestos do player',
          subtitle: 'Celular, TV e PC — cada um liga e desliga.',
        ),
        const ShortcutSettingsContent(),
        const SizedBox(height: 12),
        _fieldLabel('Qualidades das fontes'),
        const Text(
          'Cada qualidade liga e desliga sozinha — o app não impõe '
          'teto nenhum. TV 1080p? Desmarca 4K e ela nem aparece. '
          'TV 4K? Mantém tudo ligado e usa a hierarquia abaixo. '
          'Desligar quase tudo é escolha sua; se o filtro esconder '
          'todas as fontes de um título, a folha de Fontes avisa e '
          'o Assistir usa a melhor disponível.',
          style: TextStyle(fontSize: 12),
        ),
        const SizedBox(height: 8),
        // Chips compactos lado a lado (8 linhas de switch ocupavam
        // a página inteira): ligado = cor de destaque, desligado =
        // opaco. No máximo umas 3 linhas mesmo no estreito.
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final q in SourceQuality.values)
              FilterChip(
                label: Text(switch (q) {
                  SourceQuality.q2160 => '4K',
                  SourceQuality.q1440 => '1440p',
                  SourceQuality.q1080 => '1080p',
                  SourceQuality.q720 => '720p',
                  SourceQuality.q480 => '480p',
                  SourceQuality.q360OrLess => '360p ou menor',
                  SourceQuality.cam => 'CAM/TS',
                  SourceQuality.unknown => 'Sem informação',
                }),
                selected: appSettings.allowedQualities.contains(q),
                onSelected: (v) => appSettings.setQualityAllowed(q, v),
              ),
          ],
        ),
        const SizedBox(height: 8),
        _fieldLabel('Hierarquia das fontes'),
        const Text(
          'Arraste pela alça ou use subir/descer: o primeiro '
          'critério manda, o segundo desempata. Vale pro Assistir '
          'automático, pra folha de Fontes e pra canais com '
          'várias fontes. O idioma é inferido do texto da '
          'fonte/extensão — o catálogo não promete dublagem nem '
          'legenda.',
          style: TextStyle(fontSize: 12),
        ),
        const SizedBox(height: 8),
        ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          itemCount: appSettings.sourceHierarchy.length,
          onReorderItem: (oldIndex, newIndex) {
            final next = [...appSettings.sourceHierarchy];
            next.insert(newIndex, next.removeAt(oldIndex));
            appSettings.setSourceHierarchy(next);
          },
          itemBuilder: (context, i) {
            final c = appSettings.sourceHierarchy[i];
            return Card(
              key: ValueKey('source-criterion-${c.name}'),
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: ReorderableDragStartListener(
                  index: i,
                  child: const Icon(Icons.drag_indicator),
                ),
                title: Text('${i + 1}. ${c.label}'),
                subtitle: Text(c.description),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_upward, size: 18),
                      tooltip: 'Subir ${c.label}',
                      onPressed: i == 0
                          ? null
                          : () => appSettings.moveSourceCriterion(i, -1),
                    ),
                    IconButton(
                      icon: const Icon(Icons.arrow_downward, size: 18),
                      tooltip: 'Descer ${c.label}',
                      onPressed: i == appSettings.sourceHierarchy.length - 1
                          ? null
                          : () => appSettings.moveSourceCriterion(i, 1),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 24),
        _sectionHeader(
          Icons.play_circle_outline,
          'Reprodução',
          subtitle:
              'Player, decodificador, qualidade, cache de rede e '
              'sincronia do vídeo.',
        ),
        _fieldLabel('Player'),
        SegmentedButton<PlayerEngine>(
          segments: const [
            ButtonSegment(
              value: PlayerEngine.internal,
              icon: Icon(Icons.play_circle_outline),
              label: Text('Interno'),
            ),
            ButtonSegment(
              value: PlayerEngine.mpvSystem,
              icon: Icon(Icons.terminal_outlined),
              label: Text('MPV'),
            ),
            ButtonSegment(
              value: PlayerEngine.vlc,
              icon: Icon(Icons.traffic_outlined),
              label: Text('VLC'),
            ),
            ButtonSegment(
              value: PlayerEngine.device,
              icon: Icon(Icons.phone_android_outlined),
              label: Text('Aparelho'),
            ),
          ],
          selected: {appSettings.playerEngine},
          onSelectionChanged: (v) => appSettings.setPlayerEngine(v.first),
        ),
        const SizedBox(height: 8),
        const Text(
          'Interno (padrão) toca dentro do app. MPV/VLC do sistema '
          'e player do aparelho abrem em janela própria — não dá '
          'pra embutir eles aqui — mas com a fluidez madura deles. '
          'URL, headers e posição inicial vão junto quando o '
          'player aceita.',
        ),
        _ExternalPlayerStatus(),
        const SizedBox(height: 16),
        _fieldLabel('Motor interno'),
        SegmentedButton<InternalPlayerEngineMode>(
          segments: const [
            ButtonSegment(
              value: InternalPlayerEngineMode.auto,
              icon: Icon(Icons.auto_awesome_outlined),
              label: Text('Automático'),
            ),
            ButtonSegment(
              value: InternalPlayerEngineMode.media3,
              icon: Icon(Icons.tv_outlined),
              label: Text('Media3'),
            ),
            ButtonSegment(
              value: InternalPlayerEngineMode.libmpv,
              icon: Icon(Icons.movie_outlined),
              label: Text('libmpv'),
            ),
          ],
          selected: {appSettings.internalPlayerEngineMode},
          onSelectionChanged: (v) =>
              appSettings.setInternalPlayerEngineMode(v.first),
        ),
        const SizedBox(height: 8),
        const Text(
          'Automático usa Media3/ExoPlayer na TV Android — o vídeo '
          'vai direto pra tela, sem passar pela interface, que é o '
          'que congestionava TV fraca — e libmpv no PC/celular. Se '
          'o Media3 não abrir uma fonte, o libmpv tenta a mesma '
          'fonte na mesma posição. Media3 forçado só vale no Android.',
        ),
        const SizedBox(height: 16),
        _fieldLabel('Decodificador de vídeo'),
        SegmentedButton<DecoderMode>(
          segments: const [
            ButtonSegment(
              value: DecoderMode.gpuSafe,
              icon: Icon(Icons.memory_outlined),
              label: Text('Placa de vídeo'),
            ),
            ButtonSegment(
              value: DecoderMode.gpuAuto,
              icon: Icon(Icons.bolt_outlined),
              label: Text('Placa (auto)'),
            ),
            ButtonSegment(
              value: DecoderMode.cpu,
              icon: Icon(Icons.developer_board_outlined),
              label: Text('Processador'),
            ),
          ],
          selected: {appSettings.decoder},
          onSelectionChanged: (v) => appSettings.setDecoder(v.first),
        ),
        const SizedBox(height: 8),
        const Text(
          'Placa de vídeo (recomendado) decodifica na GPU no modo '
          'que fica fluido com o vídeo embutido. Placa (auto) tenta '
          'o caminho direto e pode picotar. Processador só se o '
          'vídeo der artefato ou tela preta.',
        ),
        const SizedBox(height: 16),
        _fieldLabel('Qualidade de reprodução'),
        SegmentedButton<VideoQuality>(
          segments: const [
            ButtonSegment(
              value: VideoQuality.auto,
              icon: Icon(Icons.auto_awesome_outlined),
              label: Text('Automática'),
            ),
            ButtonSegment(
              value: VideoQuality.alta,
              icon: Icon(Icons.high_quality_outlined),
              label: Text('Alta'),
            ),
            ButtonSegment(
              value: VideoQuality.leve,
              icon: Icon(Icons.speed_outlined),
              label: Text('Leve'),
            ),
          ],
          selected: {appSettings.videoQuality},
          onSelectionChanged: (v) => appSettings.setVideoQuality(v.first),
        ),
        const SizedBox(height: 8),
        const Text(
          'Leve reduz escala e filtros — use se travar mesmo na placa de vídeo.',
        ),
        const SizedBox(height: 16),
        _fieldLabel('Cache de rede'),
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 30, label: Text('30s')),
            ButtonSegment(value: 120, label: Text('2 min')),
            ButtonSegment(value: 300, label: Text('5 min')),
          ],
          selected: {appSettings.cacheSecs},
          onSelectionChanged: (v) => appSettings.setCacheSecs(v.first),
        ),
        const SizedBox(height: 8),
        const Text(
          'Cache maior segura travadas de rede, mas demora mais pra começar e usa mais memória.',
        ),
        const SizedBox(height: 16),
        _fieldLabel('Sincronia de vídeo'),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'audio', label: Text('Áudio (padrão)')),
            ButtonSegment(value: 'display-resample', label: Text('Tela suave')),
            ButtonSegment(value: 'display-adrop', label: Text('Tela firme')),
          ],
          selected: {appSettings.videoSync},
          onSelectionChanged: (v) => appSettings.setVideoSync(v.first),
        ),
        const SizedBox(height: 8),
        const Text(
          'Áudio é o padrão do MPV. Se o vídeo picotar mesmo com '
          'fps certo no diagnóstico, testa Tela suave ou firme.',
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Diagnóstico de reprodução'),
          subtitle: const Text(
            'Mostra codec, decodificador real, fps e frames '
            'descartados sobre o vídeo. O último resumo fica em '
            'Configurações → Sobre.',
          ),
          value: appSettings.playbackDiagnostic,
          onChanged: appSettings.setPlaybackDiagnostic,
        ),
        const SizedBox(height: 24),
        _sectionHeader(
          Icons.subtitles_outlined,
          'Legendas',
          subtitle:
              'Tamanho, fonte, cor e fundo. Idiomas de áudio e '
              'legenda ficam em Localização.',
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Tamanho da legenda'),
          subtitle: TvSafeSlider(
            value: appSettings.subSize,
            min: 30,
            max: 90,
            divisions: 12,
            label: '${appSettings.subSize.round()}',
            onChanged: appSettings.setSubSize,
          ),
          trailing: Text('${appSettings.subSize.round()}'),
        ),
        _fieldLabel('Fonte da legenda'),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'sans-serif', label: Text('Sem serifa')),
            ButtonSegment(value: 'serif', label: Text('Com serifa')),
            ButtonSegment(value: 'monospace', label: Text('Mono')),
          ],
          selected: {appSettings.subFont},
          onSelectionChanged: (v) => appSettings.setSubFont(v.first),
        ),
        const SizedBox(height: 12),
        _fieldLabel('Cor da legenda'),
        Wrap(
          spacing: 8,
          children: [
            for (final (hex, nome) in const [
              ('#FFFFFF', 'Branco'),
              ('#FFFF00', 'Amarelo'),
              ('#00FFFF', 'Ciano'),
              ('#00FF88', 'Verde'),
            ])
              ChoiceChip(
                label: Text(nome),
                selected: appSettings.subColor == hex,
                onSelected: (_) => appSettings.setSubColor(hex),
              ),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Fundo escuro atrás da legenda'),
          value: appSettings.subBackground,
          onChanged: appSettings.setSubBackground,
        ),
        const SizedBox(height: 24),
        _sectionHeader(
          Icons.skip_next_outlined,
          'Comportamento',
          subtitle:
              'Pular abertura/encerramento e continuar de onde '
              'parou.',
        ),
        _fieldLabel('Pular abertura e encerramento'),
        SegmentedButton<SkipMode>(
          segments: const [
            ButtonSegment(
              value: SkipMode.auto,
              icon: Icon(Icons.fast_forward_outlined),
              label: Text('Automático'),
            ),
            ButtonSegment(
              value: SkipMode.button,
              icon: Icon(Icons.skip_next_outlined),
              label: Text('Botão'),
            ),
            ButtonSegment(
              value: SkipMode.off,
              icon: Icon(Icons.block_outlined),
              label: Text('Desligado'),
            ),
          ],
          selected: {appSettings.skipMode},
          onSelectionChanged: (v) => appSettings.setSkipMode(v.first),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Continuar de onde parou'),
          subtitle: const Text('Retoma o vídeo no ponto em que você saiu.'),
          value: appSettings.resumePlayback,
          onChanged: appSettings.setResumePlayback,
        ),
        _fieldLabel('Ao reabrir um vídeo começado'),
        SegmentedButton<ResumeAskMode>(
          segments: [
            for (final m in ResumeAskMode.values)
              ButtonSegment(value: m, label: Text(m.label)),
          ],
          selected: {appSettings.resumeAskMode},
          onSelectionChanged: appSettings.resumePlayback
              ? (v) => appSettings.setResumeAskMode(v.first)
              : null,
        ),
        const SizedBox(height: 8),
        Text(
          appSettings.resumePlayback
              ? 'A pergunta aparece dentro do player, antes de '
                    'começar, quando há progresso de verdade.'
              : 'Ligue Continuar de onde parou pra usar esta escolha.',
          style: const TextStyle(fontSize: 12),
        ),
        const SizedBox(height: 16),
        _fieldLabel('Quando marca assistido'),
        Text(
          'Ao atingir ${appSettings.watchedPercent}%'
          '${appSettings.watchedRemainingMinutes > 0 ? ' ou faltar ${appSettings.watchedRemainingMinutes} min' : ''}, '
          'o que vier primeiro.',
        ),
        TvSafeSlider(
          value: appSettings.watchedPercent.toDouble(),
          min: 50,
          max: 100,
          divisions: 50,
          label: '${appSettings.watchedPercent}%',
          onChanged: (v) => appSettings.setWatchedPercent(v.round()),
        ),
        Text(
          appSettings.watchedRemainingMinutes == 0
              ? 'Minutos restantes: desligado (só porcentagem)'
              : 'Ou faltando ${appSettings.watchedRemainingMinutes} min',
        ),
        TvSafeSlider(
          value: appSettings.watchedRemainingMinutes.toDouble(),
          min: 0,
          max: 60,
          divisions: 60,
          label: '${appSettings.watchedRemainingMinutes} min',
          onChanged: (v) => appSettings.setWatchedRemainingMinutes(v.round()),
        ),
      ],
    );
  }

  String _titleLangLabel(String v) => switch (v) {
    'device' => 'Idioma do aparelho (${deviceLocale.toLanguageTag()})',
    'romaji' => 'Romaji',
    'original' => 'Original',
    _ => '${languageName(v)} ($v)',
  };

  Widget _choiceTile({
    required String label,
    required String value,
    required String shown,
    required List<(String, String)> options,
    required ValueChanged<String> onChanged,
    IconData icon = Icons.tune_outlined,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: scheme.secondaryContainer,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Icon(icon, size: 20, color: scheme.onSecondaryContainer),
      ),
      title: Text(label),
      subtitle: Text(shown),
      trailing: const Icon(Icons.chevron_right),
      onTap: () async {
        var selected = value;
        final chosen = await showDialog<String>(
          context: context,
          builder: (context) => StatefulBuilder(
            builder: (context, setDialogState) => AlertDialog(
              title: Text(label),
              content: SingleChildScrollView(
                child: RadioGroup<String>(
                  groupValue: selected,
                  onChanged: (next) {
                    if (next != null) {
                      setDialogState(() => selected = next);
                    }
                  },
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final (v, name) in options)
                        RadioListTile<String>(
                          value: v,
                          autofocus: v == value,
                          title: Text(name),
                        ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, selected),
                  child: const Text('OK'),
                ),
              ],
            ),
          ),
        );
        if (chosen != null) onChanged(chosen);
      },
    );
  }

  Widget _localizationContent(BuildContext context) {
    final titleOptions = <(String, String)>[
      ('device', _titleLangLabel('device')),
      ('pt', 'Português (pt)'),
      ('en', 'Inglês (en)'),
      ('ja', 'Japonês (ja)'),
      ('es', 'Espanhol (es)'),
      ('original', 'Original'),
      for (final l in appLanguages)
        if (!['pt', 'en', 'ja', 'es'].contains(l.code))
          (l.code, '${l.name} (${l.code})'),
    ];
    final animeOptions = <(String, String)>[
      ('device', _titleLangLabel('device')),
      ('romaji', 'Romaji'),
      ('en', 'Inglês (en)'),
      ('pt', 'Português (pt)'),
      ('ja', 'Japonês (ja)'),
      ('original', 'Original'),
      for (final l in appLanguages)
        if (!['pt', 'en', 'ja', 'es'].contains(l.code))
          (l.code, '${l.name} (${l.code})'),
    ];
    const localeOptions = <(String, String)>[
      ('device', 'País/idioma do aparelho'),
      ('pt-BR', 'Português · Brasil (pt-BR)'),
      ('pt-PT', 'Português · Portugal (pt-PT)'),
      ('en-US', 'Inglês · Estados Unidos (en-US)'),
      ('en-GB', 'Inglês · Reino Unido (en-GB)'),
      ('es-ES', 'Espanhol · Espanha (es-ES)'),
      ('es-MX', 'Espanhol · México (es-MX)'),
      ('ja-JP', 'Japonês · Japão (ja-JP)'),
      ('ko-KR', 'Coreano · Coreia do Sul (ko-KR)'),
      ('fr-FR', 'Francês · França (fr-FR)'),
      ('de-DE', 'Alemão · Alemanha (de-DE)'),
      ('it-IT', 'Italiano · Itália (it-IT)'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          Icons.language_outlined,
          'Títulos e sinopse',
          subtitle: 'O mesmo título no card, no Detalhe e em todo o app.',
        ),
        _choiceTile(
          label: 'Idioma da sinopse (TMDB)',
          value: overviewLangNotifier.value,
          shown: overviewLangNotifier.value == 'auto'
              ? 'Automático ($tmdbLanguage)'
              : '${languageByCode(overviewLangNotifier.value)?.name ?? overviewLangNotifier.value} (${overviewLangNotifier.value})',
          options: [
            ('auto', 'Automático (idioma do app)'),
            for (final l in appLanguages) (l.code, '${l.name} (${l.code})'),
          ],
          onChanged: (v) async {
            overviewLangNotifier.value = v;
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString('overview_lang', v);
            if (mounted) setState(() {});
          },
        ),
        const SizedBox(height: 8),
        const Text(
          'A sinopse é separada do título: dá pra sinopse em '
          'português com título de anime em romaji, por exemplo.',
          style: TextStyle(fontSize: 12),
        ),
        _choiceTile(
          label: 'Títulos de filmes e séries',
          value: appSettings.titleLangMoviesSeries,
          shown: _titleLangLabel(appSettings.titleLangMoviesSeries),
          options: titleOptions,
          onChanged: appSettings.setTitleLangMoviesSeries,
        ),
        _choiceTile(
          label: 'Títulos de animes',
          value: appSettings.titleLangAnime,
          shown: _titleLangLabel(appSettings.titleLangAnime),
          options: animeOptions,
          onChanged: appSettings.setTitleLangAnime,
        ),
        const Text(
          'Busca por nomes alternativos continua funcionando, '
          'mesmo exibindo outro idioma.',
          style: TextStyle(fontSize: 12),
        ),
        const SizedBox(height: 24),
        _sectionHeader(
          Icons.public_outlined,
          'País/idioma de localização',
          subtitle: 'Alvo do filtro Localizado do Descobrir.',
        ),
        _choiceTile(
          label: 'Localização',
          value: appSettings.localizationLocale,
          shown: appSettings.localizationLocale == 'device'
              ? 'Aparelho (${localizationTarget.tag})'
              : appSettings.localizationLocale,
          options: localeOptions,
          onChanged: appSettings.setLocalizationLocale,
        ),
        const Text(
          'Localizado quer dizer título localizado pra esse '
          'país/idioma. É uma pista de localização, não garantia '
          'de dublagem nem de legenda.',
          style: TextStyle(fontSize: 12),
        ),
        const SizedBox(height: 24),
        _sectionHeader(
          Icons.record_voice_over_outlined,
          'Dublagem/áudio e legendas',
          subtitle: 'Idiomas preferidos das faixas e da ordem das fontes.',
        ),
        const Text(
          'O player tenta o primário; se não houver essa faixa, '
          'tenta o secundário. Na ordem das fontes, o idioma é '
          'inferido do texto da fonte/extensão.',
          style: TextStyle(fontSize: 12),
        ),
        _LanguageTile(
          label: 'Áudio primário',
          code: appSettings.audioPrimary,
          onChanged: appSettings.setAudioPrimary,
        ),
        _LanguageTile(
          label: 'Áudio secundário',
          code: appSettings.audioSecondary,
          onChanged: appSettings.setAudioSecondary,
        ),
        _LanguageTile(
          label: 'Legenda primária',
          code: appSettings.subPrimary,
          onChanged: appSettings.setSubPrimary,
        ),
        _LanguageTile(
          label: 'Legenda secundária',
          code: appSettings.subSecondary,
          onChanged: appSettings.setSubSecondary,
        ),
      ],
    );
  }

  Widget _channelsContent(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.live_tv_outlined),
          title: const Text('Canais'),
          subtitle: const Text(
            'Desativado, o ícone de Canais some do cabeçalho/coluna '
            'neste perfil. Nada é apagado: listas, favoritos e '
            'numeração continuam aqui pra quando religar.',
          ),
          value: appSettings.channelsEnabled,
          onChanged: appSettings.setChannelsEnabled,
        ),
        _choiceTile(
          label: 'Estilo de visualização dos canais',
          value: appSettings.channelsViewMode.name,
          shown: appSettings.channelsViewMode.label,
          options: [for (final m in ChannelsViewMode.values) (m.name, m.label)],
          onChanged: (v) => appSettings.setChannelsViewMode(
            ChannelsViewMode.values.firstWhere((m) => m.name == v),
          ),
        ),
        const SizedBox(height: 16),
        _sectionHeader(
          Icons.playlist_play_outlined,
          'Listas de canais',
          subtitle: 'Ordem aqui é a ordem na aba Canais.',
        ),
        if (channelStore.playlists.isEmpty)
          const Text('Nenhuma lista ainda. Adicione uma lista abaixo.'),
        for (var i = 0; i < channelStore.playlists.length; i++)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.playlist_play_outlined),
            title: Text(channelStore.playlists[i].name),
            subtitle: Text(
              '${channelStore.playlists[i].channels.length} canais · '
              '${channelStore.playlists[i].originLabel}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.arrow_upward, size: 18),
                  tooltip: 'Subir',
                  onPressed: i == 0
                      ? null
                      : () => channelStore.movePlaylist(i, -1),
                ),
                IconButton(
                  icon: const Icon(Icons.arrow_downward, size: 18),
                  tooltip: 'Descer',
                  onPressed: i == channelStore.playlists.length - 1
                      ? null
                      : () => channelStore.movePlaylist(i, 1),
                ),
                IconButton(
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  tooltip: 'Editar lista',
                  onPressed: () => showPlaylistForm(
                    context,
                    channelStore,
                    existing: channelStore.playlists[i],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline, size: 18),
                  tooltip: 'Remover lista',
                  onPressed: () =>
                      channelStore.removePlaylist(channelStore.playlists[i]),
                ),
              ],
            ),
          ),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            icon: const Icon(Icons.playlist_add, size: 18),
            label: const Text('Adicionar lista (M3U, Xtream ou Stalker)'),
            onPressed: () => showPlaylistForm(context, channelStore),
          ),
        ),
      ],
    );
  }

  static const _simklRowLabels = {
    'simkl:history': 'Continuar assistindo',
    'simkl:library': 'Minha Lista',
    'simkl:anime': 'Simkl · Em alta Anime',
    'simkl:movies': 'Simkl · Em alta Filmes',
    'simkl:tv': 'Simkl · Em alta Séries',
    'simkl:calendar': 'Simkl · Calendário da semana',
  };

  String _homeRowLabel(String row) {
    if (_simklRowLabels.containsKey(row)) return _simklRowLabels[row]!;
    if (tmdbRowLabels.containsKey(row)) return tmdbRowLabels[row]!;
    if (row.startsWith('ext:')) {
      final parts = row.substring(4).split('|');
      for (final addon in addonStore.addons) {
        if (addon.manifest.id == parts.first) {
          return '${addon.manifest.name} · ${parts.length > 2 ? parts[2] : ''}';
        }
      }
      return 'Extensão · ${row.substring(4)}';
    }
    return row;
  }

  /// (chave ext, rótulo, fileira padrão equivalente) dos
  /// catálogos deduplicados por sinônimo.
  List<(String, String, String)> _duplicateExtensionRows() {
    final out = <(String, String, String)>[];
    for (final addon in addonStore.enabled) {
      for (final catalog in addon.manifest.catalogs) {
        if (catalogIsAddonStore(catalog)) continue;
        final concept = catalogConcept(catalog);
        if (concept == null) continue;
        final simklRow = simklRowConcepts.entries
            .where((e) => e.value == concept)
            .map((e) => e.key)
            .firstOrNull;
        if (simklRow == null || !appSettings.homeRows.contains(simklRow)) {
          continue;
        }
        out.add((
          'ext:${AppSettings.catalogKey(addon.manifest.id, catalog.type, catalog.id)}',
          '${addon.manifest.name} · ${catalog.name ?? catalog.id}',
          simklRow,
        ));
      }
    }
    // Populares do TMDB repetem o conceito das Em alta do
    // Simkl: trocar fileira continua valendo aqui também.
    for (final e in tmdbRowConcepts.entries) {
      final simklRow = simklRowConcepts.entries
          .where((x) => x.value == e.value)
          .map((x) => x.key)
          .firstOrNull;
      if (simklRow != null && appSettings.homeRows.contains(simklRow)) {
        out.add((e.key, tmdbRowLabels[e.key]!, simklRow));
      }
    }
    return out;
  }

  Widget _homeContent(BuildContext context) {
    final effectiveAll = effectiveHomeRows();
    final query = _homeRowSearch.trim().toLowerCase();
    final effective = query.isEmpty
        ? effectiveAll
        : effectiveAll
              .where((r) => _homeRowLabel(r).toLowerCase().contains(query))
              .toList();
    final duplicates = {for (final d in _duplicateExtensionRows()) d.$1: d};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          Icons.auto_awesome_outlined,
          'Regras automáticas',
          subtitle:
              'Catálogos de extensão entrando sozinhos e esporte '
              'ao vivo depois das fixas.',
        ),
        const Text(
          'Continuar assistindo e Minha Lista nascem fixados em '
          '1º e 2º. Pinada fica na posição; as livres seguem a '
          'organização dinâmica: abertura pela fileira + o que '
          'você assiste (anime, filme, série, esporte, ao vivo) '
          'sobem as fileiras daquele tipo, ordem manual '
          'desempata. A Home não pula: reorganiza ao sair e '
          'voltar.',
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Cabeçalho lateral dos carrosséis'),
          subtitle: const Text(
            'Na Home larga, o título fica numa coluna à esquerda: '
            'OK abre a grade completa e opções oculta, move ou '
            'fixa. Desligado, o título volta pra cima.',
          ),
          value: appSettings.homeSideHeader,
          onChanged: appSettings.setHomeSideHeader,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Catálogos de extensão automáticos'),
          subtitle: const Text(
            'Entram sozinhos, deduplicados por sinônimo — '
            'prioridade às fileiras padrão do app.',
          ),
          value: appSettings.homeAutoExtensionRows,
          onChanged: appSettings.setHomeAutoExtensionRows,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Esporte/ao vivo primeiro'),
          subtitle: const Text(
            'Entre as livres, esporte logo depois das fixas do topo.',
          ),
          value: appSettings.homeSportsFirst,
          onChanged: appSettings.setHomeSportsFirst,
        ),
        const SizedBox(height: 16),
        _sectionHeader(
          Icons.view_carousel_outlined,
          'Carrosséis ativos',
          subtitle:
              'Só os ativados, na ordem dinâmica de agora. Arraste '
              'pela alça de 6 pontinhos; no controle, foque a alça, '
              'OK levanta, setas movem e OK solta.',
        ),
        Row(
          children: [
            Expanded(
              child: TvTextField(
                controller: _homeRowSearchController,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search, size: 20),
                  hintText: 'Buscar carrossel ativo…',
                  isDense: true,
                  suffixIcon: _homeRowSearch.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          tooltip: 'Limpar busca',
                          onPressed: () {
                            _homeRowSearchController.clear();
                            setState(() => _homeRowSearch = '');
                          },
                        ),
                ),
                onChanged: (v) => setState(() => _homeRowSearch = v),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Adicionar catálogo'),
              onPressed: () async {
                final all = <(String, String)>[
                  for (final e in _simklRowLabels.entries)
                    if (!pinnedHomeRows.contains(e.key)) (e.key, e.value),
                  // TMDB só com chave: sem chave nem aparece
                  // (opção morta não entra — regra do app).
                  if (tmdbAvailable)
                    for (final e in tmdbRowLabels.entries) (e.key, e.value),
                  for (final addon in addonStore.enabled)
                    for (final catalog in addon.manifest.catalogs)
                      if (!catalogIsAddonStore(catalog))
                        (
                          'ext:${AppSettings.catalogKey(addon.manifest.id, catalog.type, catalog.id)}',
                          '${addon.manifest.name} · ${catalog.name ?? catalog.id}',
                        ),
                ];
                var catalogQuery = '';
                await showDialog<void>(
                  context: context,
                  builder: (context) => StatefulBuilder(
                    builder: (context, setDialogState) => SimpleDialog(
                      title: const Text('Adicionar catálogo'),
                      children: [
                        const Padding(
                          padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
                          child: Text(
                            'Ative ou desative aqui. Ocultos voltam '
                            'ao ativar.',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                          child: TvTextField(
                            autofocus: true,
                            decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.search, size: 20),
                              hintText: 'Buscar catálogo…',
                              isDense: true,
                            ),
                            onChanged: (v) =>
                                setDialogState(() => catalogQuery = v),
                          ),
                        ),
                        if (all.every(
                          (e) => !e.$2.toLowerCase().contains(
                            catalogQuery.trim().toLowerCase(),
                          ),
                        ))
                          const Padding(
                            padding: EdgeInsets.fromLTRB(24, 8, 24, 8),
                            child: Text('Nenhum catálogo com esse nome.'),
                          ),
                        for (final (key, label) in all.where(
                          (e) => e.$2.toLowerCase().contains(
                            catalogQuery.trim().toLowerCase(),
                          ),
                        ))
                          Builder(
                            builder: (context) {
                              final active = effectiveHomeRows().contains(key);
                              final dup = duplicates[key];
                              return SwitchListTile(
                                title: Text(label),
                                subtitle: Text(
                                  active
                                      ? 'Ativo na tela inicial'
                                      : dup != null
                                      ? 'Parece repetir uma fileira padrão'
                                      : 'Desativado',
                                ),
                                // Sem check redundante: a chave já
                                // diz ativo/desativado (Leandro).
                                // Espaço reservado mesmo sem trocar:
                                // texto de todas as linhas alinhado
                                // (Leandro, 18/12/2026).
                                secondary: dup == null
                                    ? const SizedBox(width: 48)
                                    : IconButton(
                                        icon: const Icon(Icons.swap_horiz),
                                        tooltip: 'Trocar pela fileira padrão',
                                        onPressed: () {
                                          appSettings.swapHomeRow(
                                            dup.$3,
                                            dup.$1,
                                          );
                                          setDialogState(() {});
                                        },
                                      ),
                                value: active,
                                onChanged: (v) {
                                  if (v) {
                                    appSettings.addHomeRow(key);
                                  } else {
                                    appSettings.hideHomeRow(key);
                                    appSettings.removeHomeRow(key);
                                  }
                                  setDialogState(() {});
                                },
                              );
                            },
                          ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('Fechar'),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
                if (mounted) setState(() {});
              },
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (effective.isEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text('Nenhum carrossel ativo com esse nome.'),
          ),
        ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          itemCount: effective.length,
          onReorderItem: (oldIndex, newIndex) {
            final row = effective[oldIndex];
            if (pinnedHomeRows.contains(row)) return;
            final next = [...effectiveAll];
            next.remove(row);
            final targetRow = newIndex < effective.length
                ? effective[newIndex]
                : null;
            final insertAt = targetRow == null
                ? next.length
                : next.indexOf(targetRow);
            next.insert(insertAt < 0 ? next.length : insertAt, row);
            // Não deixa arrastar pra cima das duas fixas do topo.
            if (next.indexOf(row) < 2) return;
            appSettings.setHomeRowsOrder(next);
            if (appSettings.isHomeRowPinned(row)) {
              appSettings.setHomeRowPinned(row, true, next);
            }
          },
          itemBuilder: (context, i) {
            final row = effective[i];
            final fixed = pinnedHomeRows.contains(row);
            final pinned = appSettings.isHomeRowPinned(row);
            final lifted = _liftedHomeRow == row;
            return Card(
              key: ValueKey('home-row-$row'),
              margin: const EdgeInsets.only(bottom: 8),
              color: lifted
                  ? Theme.of(context).colorScheme.primaryContainer
                  : null,
              child: ListTile(
                leading: fixed
                    ? const Icon(Icons.push_pin)
                    : Focus(
                        debugLabel: 'home-row-handle-$row',
                        onKeyEvent: (node, event) {
                          if (event is! KeyDownEvent &&
                              event is! KeyRepeatEvent) {
                            return KeyEventResult.ignored;
                          }
                          final key = event.logicalKey;
                          if (key == LogicalKeyboardKey.enter ||
                              key == LogicalKeyboardKey.select ||
                              key == LogicalKeyboardKey.gameButtonA ||
                              key == LogicalKeyboardKey.space) {
                            if (event is KeyDownEvent) {
                              setState(
                                () => _liftedHomeRow = lifted ? null : row,
                              );
                            }
                            return KeyEventResult.handled;
                          }
                          if (lifted && key == LogicalKeyboardKey.arrowUp) {
                            moveHomeRowInEffective(row, -1);
                            return KeyEventResult.handled;
                          }
                          if (lifted && key == LogicalKeyboardKey.arrowDown) {
                            moveHomeRowInEffective(row, 1);
                            return KeyEventResult.handled;
                          }
                          if (key == LogicalKeyboardKey.escape && lifted) {
                            setState(() => _liftedHomeRow = null);
                            return KeyEventResult.handled;
                          }
                          return KeyEventResult.ignored;
                        },
                        child: ReorderableDragStartListener(
                          index: i,
                          child: Semantics(
                            button: true,
                            label:
                                'Alça para mover ${_homeRowLabel(row)}. '
                                'OK levanta, setas movem, OK solta.',
                            child: const Icon(Icons.drag_indicator),
                          ),
                        ),
                      ),
                title: Text(
                  '${effectiveAll.indexOf(row) + 1}. ${_homeRowLabel(row)}',
                ),
                subtitle: Text(
                  fixed
                      ? 'Fixado no topo (posição ${i + 1})'
                      : pinned
                      ? 'Fixado na posição ${i + 1}'
                      : 'Livre · organização dinâmica'
                            '${lifted ? ' · levantado: setas movem, OK solta' : ''}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: Icon(
                        pinned ? Icons.push_pin : Icons.push_pin_outlined,
                        size: 18,
                      ),
                      tooltip: fixed
                          ? 'Fixado no topo'
                          : pinned
                          ? 'Desfixar'
                          : 'Fixar nesta posição',
                      onPressed: fixed
                          ? null
                          : () => appSettings.setHomeRowPinned(
                              row,
                              !pinned,
                              effectiveHomeRows(),
                            ),
                    ),
                    if (!fixed)
                      IconButton(
                        icon: const Icon(
                          Icons.visibility_off_outlined,
                          size: 18,
                        ),
                        tooltip: 'Ocultar da tela inicial',
                        onPressed: () => appSettings.hideHomeRow(row),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _extensionsContent(BuildContext context) {
    // Gerenciar direto aqui, sem camada de botão: a categoria já
    // é a tela de extensões (lista, hierarquia, instalar, loja).
    return const ExtensionsManager();
  }

  Widget _tmdbSection(BuildContext context) {
    final features = tmdbFeaturesNotifier.value;
    final hasKey = tmdbAvailable;
    Future<void> update(TmdbFeatures f) async {
      tmdbFeaturesNotifier.value = f;
      await f.save();
    }

    Widget toggle({
      required String title,
      required String subtitle,
      required bool value,
      required ValueChanged<bool> onChanged,
    }) => SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: Text(subtitle),
      value: value,
      onChanged: hasKey ? onChanged : null,
    );

    final stored = tmdbKeySharing.hasStoredKey;
    final mine = tmdbKeySharing.ownedByActive;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Chave gratuita do TMDB: sinopse/títulos no seu idioma, '
          'elenco, onde assistir e busca ampliada. Sem chave, o '
          'app segue só com o Simkl.',
          style: TextStyle(fontSize: 12),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () =>
                openExternalUrl('https://www.themoviedb.org/settings/api'),
            icon: const Icon(Icons.open_in_new, size: 16),
            label: const Text('Pegar meu token no TMDB'),
          ),
        ),
        const Text(
          'Entre na conta, peça uma chave de API (grátis) e cole '
          'o token de leitura aqui embaixo.',
          style: TextStyle(fontSize: 12),
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 280),
                child: TvTextField(
                  controller: _tmdbController,
                  obscureText: true,
                  // Colar pra salvar funciona (Ctrl+V e menu);
                  // segurança é não copiar/visualizar o salvo:
                  // campo nasce vazio e o menu só oferece Colar.
                  enableInteractiveSelection: true,
                  contextMenuBuilder: (context, state) {
                    // Só Colar, sempre oferecido: copiar/recortar
                    // o token não entra, colar pra salvar sim.
                    return AdaptiveTextSelectionToolbar.buttonItems(
                      anchors: state.contextMenuAnchors,
                      buttonItems: [
                        ContextMenuButtonItem(
                          type: ContextMenuButtonType.paste,
                          onPressed: () {
                            state.pasteText(SelectionChangedCause.toolbar);
                            state.hideToolbar();
                          },
                        ),
                      ],
                    );
                  },
                  decoration: InputDecoration(
                    labelText: stored
                        ? 'Token salvo (cole outro pra trocar)'
                        : 'Token do TMDB',
                    isDense: true,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              focusNode: _tmdbSaveFocusNode,
              onPressed: () async {
                final value = _tmdbController.text.trim();
                if (value.isEmpty) return;
                await tmdbKeySharing.save(value, share: tmdbKeySharing.shared);
                _tmdbController.clear();
                if (context.mounted) {
                  setState(() {});
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Token do TMDB salvo neste aparelho.'),
                    ),
                  );
                }
              },
              child: const Text('Salvar'),
            ),
            if (stored)
              IconButton(
                tooltip: mine ? 'Apagar token' : 'Remover só deste perfil',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('Apagar o token do TMDB?'),
                      content: Text(
                        mine
                            ? 'Ele some de verdade deste aparelho. Se '
                                  'você perder a conta do TMDB, este '
                                  'token salvo pode ser o que resta — '
                                  'apague só se tiver certeza.'
                            : 'Ele some só deste perfil; o dono '
                                  'continua com o token.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: const Text('Cancelar'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: const Text('Apagar'),
                        ),
                      ],
                    ),
                  );
                  if (ok != true) return;
                  await tmdbKeySharing.deleteForActive();
                  if (context.mounted) setState(() {});
                },
              ),
          ],
        ),
        if (stored && mine)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: ShareWithProfilesChip(
              shared: tmdbKeySharing.shared,
              onChanged: (v) async {
                await tmdbKeySharing.setShared(v);
                if (mounted) setState(() {});
              },
            ),
          )
        else if (stored)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Token compartilhado por outro perfil.',
              style: TextStyle(fontSize: 12),
            ),
          ),
        const SizedBox(height: 16),
        _fieldLabel('Usar do TMDB'),
        if (!hasKey)
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text(
              'Salve uma chave para ativar. Por padrão, tudo ligado.',
            ),
          ),
        toggle(
          title: 'Sinopse localizada',
          subtitle: 'Sinopse no idioma escolhido em Localização',
          value: features.overview,
          onChanged: (v) => update(features.copyWith(overview: v)),
        ),
        toggle(
          title: 'Títulos localizados do TMDB',
          subtitle:
              'Usar o título do TMDB no idioma de Localização; '
              'desligado, vale o título do Simkl',
          value: features.localizedTitles,
          onChanged: (v) => update(features.copyWith(localizedTitles: v)),
        ),
        toggle(
          title: 'Elenco e filmografia',
          subtitle: 'Elenco com foto e página de cada pessoa',
          value: features.cast,
          onChanged: (v) => update(features.copyWith(cast: v)),
        ),
        toggle(
          title: 'Extras do Detalhe',
          subtitle:
              'Onde assistir no Brasil, criação, coleção e palavras-chave',
          value: features.extras,
          onChanged: (v) => update(features.copyWith(extras: v)),
        ),
        toggle(
          title: 'Busca ampliada',
          subtitle: 'Pessoas, estúdios, coleções e palavras-chave na Busca',
          value: features.search,
          onChanged: (v) => update(features.copyWith(search: v)),
        ),
      ],
    );
  }

  String _mb(int bytes) =>
      '${(bytes / (1024 * 1024)).toStringAsFixed(bytes < 10 * 1024 * 1024 ? 1 : 0)} MB';

  Future<void> _setDiskCache(DiskCacheConfig config) async {
    diskCacheConfigNotifier.value = config;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('disk_cache_percent', config.percent);
    await prefs.setInt('disk_cache_cap_mb', config.capMb);
    await diskCache.trim();
    if (mounted) setState(() {});
  }

  /// Armazenamento: cache em disco (busca/descobrir) com limite
  /// percentual do espaço livre, teto máximo e reserva — nunca
  /// ocupa tudo nem deixa o aparelho sem espaço.
  Widget _storageContent(BuildContext context) {
    final config = diskCacheConfigNotifier.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          Icons.storage_outlined,
          'Cache em disco',
          subtitle: 'Busca e Descobrir guardados no aparelho.',
        ),
        const Text(
          'Resultados de busca e do Descobrir ficam guardados no '
          'aparelho: repetir a consulta não volta ao Simkl (menos '
          'limite de consultas) e, se ele pedir uma pausa, o salvo '
          'segura a tela. O limite é um percentual do espaço livre, '
          'com teto máximo e uma reserva que nunca é ocupada; o '
          'menos usado sai primeiro.',
        ),
        const SizedBox(height: 16),
        _fieldLabel('Percentual do espaço livre'),
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 0, label: Text('Desligado')),
            ButtonSegment(value: 2, label: Text('2%')),
            ButtonSegment(value: 5, label: Text('5%')),
            ButtonSegment(value: 10, label: Text('10%')),
          ],
          selected: {config.percent},
          onSelectionChanged: (v) =>
              _setDiskCache(config.copyWith(percent: v.first)),
        ),
        const SizedBox(height: 16),
        _fieldLabel('Teto máximo'),
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 10, label: Text('10 MB')),
            ButtonSegment(value: 25, label: Text('25 MB')),
            ButtonSegment(value: 50, label: Text('50 MB')),
            ButtonSegment(value: 100, label: Text('100 MB')),
          ],
          selected: {config.capMb},
          onSelectionChanged: config.enabled
              ? (v) => _setDiskCache(config.copyWith(capMb: v.first))
              : null,
        ),
        const SizedBox(height: 16),
        FutureBuilder<(int, int, int?)>(
          future: diskCache.usage(),
          builder: (context, snap) {
            final (used, limit, free) = snap.data ?? (0, 0, null);
            return Text(
              snap.hasData
                  ? 'Usando ${_mb(used)} de ${_mb(limit)}'
                        '${free == null ? '' : ' · ${_mb(free)} livres no aparelho'}'
                  : 'Calculando…',
            );
          },
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () async {
            await diskCache.clear();
            if (mounted) setState(() {});
          },
          icon: const Icon(Icons.cleaning_services_outlined),
          label: const Text('Limpar cache em disco'),
        ),
      ],
    );
  }

  Widget _aboutContent(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Image.asset('assets/logo.png', width: 220),
        const SizedBox(height: 12),
        const Text(
          'PotePlay $appVersion (beta) — da Taverna do Pote. Catálogo pelo Simkl, '
          'player libmpv. Feito para ser leve: '
          'pôsteres pequenos e cache limitado, '
          'pensando numa TV com 1 GB de RAM.',
        ),
        const SizedBox(height: 16),
        _sectionHeader(
          Icons.monitor_heart_outlined,
          'Diagnóstico',
          subtitle:
              'Motor de vídeo, última reprodução e cota do Simkl '
              '— pra relatar problema colando isso.',
        ),
        const _DiagnosticSection(),
        const SizedBox(height: 16),
        _sectionHeader(
          Icons.system_update_outlined,
          'Atualizações',
          subtitle:
              'Estável é a beta fechada; instável é acesso '
              'antecipado, com mais novidade e mais bug.',
        ),
        const _UpdateSection(),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            icon: const Icon(Icons.history_outlined),
            label: const Text('Novidades por versão'),
            onPressed: () => showChangelogWindow(context),
          ),
        ),
        const SizedBox(height: 16),
        _sectionHeader(Icons.code_outlined, 'Licença e código-fonte'),
        const Text('Licença: GNU GPL v3 (código aberto).'),
        const SizedBox(height: 4),
        const SelectableText('github.com/tavernadopote/PotePlay'),
      ],
    );
  }
}

/// Janela de changelogs (0.1.4): versões da mais nova pra
/// mais antiga, com marcador na versão instalada.
Future<void> showChangelogWindow(BuildContext context) async {
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Novidades por versão'),
      content: SizedBox(
        width: 560,
        child: FutureBuilder<List<ReleaseChangelog>>(
          future: fetchReleaseChangelogs(),
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final items = snap.data ?? const <ReleaseChangelog>[];
            if (items.isEmpty) {
              return const Text(
                'Não consegui buscar as novidades agora '
                '(sem internet ou limite do GitHub).',
              );
            }
            return ListView.separated(
              shrinkWrap: true,
              itemCount: items.length,
              separatorBuilder: (_, _) => const Divider(height: 24),
              itemBuilder: (context, i) {
                final r = items[i];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'PotePlay ${r.version}'
                          '${r.unstable ? ' (instável)' : ''}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        if (r.isCurrent) ...[
                          const SizedBox(width: 8),
                          Chip(
                            label: const Text('versão atual'),
                            visualDensity: VisualDensity.compact,
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .primaryContainer,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    SelectableText(
                      r.notes.isEmpty
                          ? 'Sem texto de novidades nesta versão.'
                          : r.notes,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Fechar'),
        ),
      ],
    ),
  );
}

/// Atualizações (Configurações → Sobre): interruptor de
/// instáveis (aparelho, não perfil), verificação manual e
/// download do arquivo certo da plataforma.
class _UpdateSection extends StatefulWidget {
  const _UpdateSection();

  @override
  State<_UpdateSection> createState() => _UpdateSectionState();
}

class _UpdateSectionState extends State<_UpdateSection> {
  bool _checking = false;
  String? _status;
  AvailableUpdate? _update;
  String? _androidArch;

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _status = null;
    });
    final result = await checkForUpdate(
      includeUnstable: appSettings.receiveUnstableUpdates,
    );
    final arch = await currentAndroidArch();
    if (!mounted) return;
    setState(() {
      _androidArch = arch;
      _checking = false;
      _update = result.update;
      _status = switch (result.status) {
        UpdateCheckStatus.updateAvailable =>
          'Versão ${result.update!.version.label}'
              '${result.update!.unstable ? ' (instável)' : ''} disponível.',
        UpdateCheckStatus.upToDate =>
          'Você já está na versão mais nova'
              '${appSettings.receiveUnstableUpdates ? ' (incluindo instáveis)' : ''}.',
        UpdateCheckStatus.failed =>
          'Não consegui consultar agora (sem internet ou '
              'limite do GitHub). Tente de novo mais tarde.',
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final asset = _update?.assetFor(arch: _androidArch);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Incluir atualizações instáveis'),
          subtitle: const Text(
            'Acesso antecipado às modificações novas, antes da '
            'estável fechar. Pode trazer mais bugs.',
          ),
          value: appSettings.receiveUnstableUpdates,
          onChanged: (v) {
            appSettings.setReceiveUnstableUpdates(v);
            setState(() {});
          },
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            FilledButton.tonalIcon(
              onPressed: _checking ? null : _check,
              icon: _checking
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
              label: const Text('Verificar agora'),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _status ?? 'Versão atual: $appVersion.',
                style: const TextStyle(fontSize: 13),
              ),
            ),
          ],
        ),
        if (_update != null && _update!.notes.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text(
            'O que mudou',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          SelectableText(
            _update!.notes.length > 1200
                ? '${_update!.notes.substring(0, 1200)}…'
                : _update!.notes,
            style: const TextStyle(fontSize: 13),
          ),
        ],
        if (_update != null) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (asset != null)
                FilledButton.icon(
                  onPressed: () => performUpdate(context, _update!),
                  icon: const Icon(Icons.download_outlined),
                  label: Text(
                    Platform.isAndroid ? 'Baixar e instalar' : 'Ver release',
                  ),
                ),
              if (_update!.pageUrl.isNotEmpty)
                OutlinedButton.icon(
                  onPressed: () => openExternalUrl(_update!.pageUrl),
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Página da versão'),
                ),
            ],
          ),
          if (asset == null)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Esta versão ainda não tem arquivo pra esta '
                'plataforma; a página da versão mostra o que saiu.',
                style: TextStyle(fontSize: 13),
              ),
            ),
        ],
      ],
    );
  }
}

/// Aviso de MPV/VLC instalados ou faltando (Configurações → Player).
class _ExternalPlayerStatus extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final engine = appSettings.playerEngine;
    if (engine != PlayerEngine.mpvSystem && engine != PlayerEngine.vlc) {
      return const SizedBox.shrink();
    }
    final name = engine == PlayerEngine.mpvSystem ? 'mpv' : 'vlc';
    return FutureBuilder<bool>(
      future: executableInstalled(name),
      builder: (context, snapshot) {
        if (snapshot.data == null) return const SizedBox.shrink();
        final found = snapshot.data!;
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            children: [
              Icon(
                found ? Icons.check_circle_outline : Icons.error_outline,
                size: 16,
                color: found ? Colors.green : Colors.redAccent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  found
                      ? '$name encontrado neste sistema.'
                      : '$name NÃO está instalado — instale ele ou '
                            'volte pro player interno.',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Diagnóstico (Configurações → Sobre): versões de libmpv/ffmpeg
/// que o app realmente carregou, última reprodução e botão pra
/// copiar tudo junto — vídeo travando se relata colando isso.
class _DiagnosticSection extends StatefulWidget {
  const _DiagnosticSection();

  @override
  State<_DiagnosticSection> createState() => _DiagnosticSectionState();
}

class _DiagnosticSectionState extends State<_DiagnosticSection> {
  late final Future<String> _info = _load();

  @override
  void initState() {
    super.initState();
    // Contador de cota salvo da última chamada autenticada.
    SimklApi.loadPersistedRateLimit();
  }

  String _quotaText((int?, int?, DateTime?) q) {
    final (remaining, limit, at) = q;
    if (remaining == null) {
      return 'Consultas ao Simkl hoje: ainda sem leitura — '
          'aparece depois da primeira consulta com login.';
    }
    final when = at == null
        ? ''
        : ' (lido às ${at.hour.toString().padLeft(2, '0')}:'
              '${at.minute.toString().padLeft(2, '0')})';
    return 'Consultas ao Simkl hoje: restam $remaining'
        '${limit == null ? '' : ' de $limit'}$when. '
        'A cota é da conta e vale pra todos os apps conectados; '
        'libera à meia-noite do leste dos EUA.';
  }

  bool _copied = false;
  Timer? _copiedTimer;

  Future<String> _load() async {
    Player? player;
    try {
      player = Player();
      final platform = player.platform;
      if (platform is NativePlayer) {
        final mpv = await platform.getProperty('mpv-version');
        final ffmpeg = await platform.getProperty('ffmpeg-version');
        return 'Motor de vídeo: libmpv $mpv · ffmpeg $ffmpeg';
      }
      return 'Motor de vídeo: libmpv (versão indisponível nesta plataforma)';
    } catch (e) {
      return 'Motor de vídeo: erro ao carregar libmpv ($e)';
    } finally {
      await player?.dispose();
    }
  }

  Future<void> _copy() async {
    // Espera a detecção do motor pra cópia ir completa.
    final engineInfo = await _info;
    await Clipboard.setData(
      ClipboardData(
        text:
            '${appSettings.diagnosticReport(engineInfo)}\n'
            '${_quotaText(SimklApi.rateLimitNotifier.value)}',
      ),
    );
    if (!mounted) return;
    setState(() => _copied = true);
    _copiedTimer?.cancel();
    _copiedTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Diagnóstico copiado.')));
  }

  /// Relatório opt-in: prévia exata, issue pré-preenchida no
  /// navegador ou QR pro celular na TV. Nada sai daqui sem a
  /// pessoa tocar e confirmar no GitHub com a própria conta.
  Future<void> _report() async {
    final engineInfo = await _info;
    final device = await DeviceBridge.deviceInfo();
    if (!mounted) return;
    await showErrorReportDialog(
      context,
      appVersion: appVersion,
      device: device,
      layout: appSettings.isTvLayout ? 'TV (controle)' : 'toque/mouse',
      diagnostic: appSettings.diagnosticReport(engineInfo),
      preferQr: appSettings.isTvLayout,
    );
  }

  @override
  void dispose() {
    _copiedTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FutureBuilder<String>(
          future: _info,
          builder: (context, snapshot) =>
              SelectableText(snapshot.data ?? 'Motor de vídeo: detectando…'),
        ),
        const SizedBox(height: 8),
        ValueListenableBuilder<(int?, int?, DateTime?)>(
          valueListenable: SimklApi.rateLimitNotifier,
          builder: (context, quota, _) => SelectableText(_quotaText(quota)),
        ),
        const SizedBox(height: 8),
        ListenableBuilder(
          listenable: appSettings,
          builder: (context, _) => SelectableText(
            'Última reprodução: '
            '${appSettings.lastPlaybackDiagnostic ?? 'nenhuma ainda — '
                    'toque algo no player interno e volte aqui.'}',
          ),
        ),
        const SizedBox(height: 12),
        ListenableBuilder(
          listenable: appSettings,
          builder: (context, _) => Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                onPressed: _copy,
                icon: Icon(
                  _copied ? Icons.check : Icons.copy_outlined,
                  size: 18,
                ),
                label: Text(_copied ? 'Copiado!' : 'Copiar diagnóstico'),
              ),
              if (appSettings.errorReportsEnabled)
                FilledButton.tonalIcon(
                  onPressed: _report,
                  icon: const Icon(Icons.bug_report_outlined, size: 18),
                  label: const Text('Relatar no GitHub'),
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Junta versão do app, motor libmpv/ffmpeg, última '
          'reprodução e configurações do player — é só colar '
          'onde for pedir ajuda com vídeo travando.',
          style: TextStyle(fontSize: 12),
        ),
        const SizedBox(height: 8),
        ListenableBuilder(
          listenable: appSettings,
          builder: (context, _) => SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Ajudar a melhorar o PotePlay (relatórios de erro)',
            ),
            subtitle: const Text(errorReportConsentText),
            value: appSettings.errorReportsEnabled,
            onChanged: appSettings.setErrorReportsEnabled,
          ),
        ),
      ],
    );
  }
}

/// Carrossel horizontal com setas nos cantos (janela larga/PC),
/// igual aos carrosséis da Home.
class ArrowCarousel extends StatefulWidget {
  const ArrowCarousel({super.key, required this.height, required this.child});
  final double height;
  final Widget Function(ScrollController controller) child;
  @override
  State<ArrowCarousel> createState() => _ArrowCarouselState();
}

class _ArrowCarouselState extends State<ArrowCarousel> {
  final _controller = ScrollController();
  bool _hover = false;
  bool _canLeft = false;
  bool _canRight = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_updateArrows);
  }

  void _updateArrows() {
    if (!_controller.hasClients) return;
    final pos = _controller.position;
    final left = pos.pixels > 4;
    final right = pos.pixels < pos.maxScrollExtent - 4;
    if (left != _canLeft || right != _canRight) {
      setState(() {
        _canLeft = left;
        _canRight = right;
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _scroll(double direction) {
    if (!_controller.hasClients) return;
    final pos = _controller.position;
    final target = (pos.pixels + direction * pos.viewportDimension * 0.8).clamp(
      0.0,
      pos.maxScrollExtent,
    );
    if (appSettings.effectiveSmoothScroll) {
      _controller.animateTo(
        target,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
      );
    } else {
      _controller.jumpTo(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Setas de mouse só no PC: na TV elas virariam paradas de
    // foco extras entre os cards (controle é direcional + OK)
    // e no celular o dedo rola. Visíveis quando há pra onde
    // rolar; esquerda some no início, direita some no fim
    // (Leandro, 18/12/2026 — faltavam em similares/
    // recomendados da página da mídia).
    final pcMode = switch (appSettings.effectiveLayout) {
      LayoutMode.pc => true,
      LayoutMode.tv || LayoutMode.phone => false,
      LayoutMode.auto => MediaQuery.sizeOf(context).width >= 720,
    };
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateArrows());
    Widget arrow({required bool left}) => Positioned(
      left: left ? 4 : null,
      right: left ? null : 4,
      top: 0,
      bottom: 0,
      child: Center(
        child: Opacity(
          opacity: _hover ? 1 : 0.75,
          child: ExcludeFocus(
            child: IconButton.filledTonal(
              tooltip: left ? 'Voltar' : 'Avançar',
              icon: Icon(left ? Icons.chevron_left : Icons.chevron_right),
              onPressed: () => _scroll(left ? -1 : 1),
            ),
          ),
        ),
      ),
    );
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Stack(
        children: [
          SizedBox(height: widget.height, child: widget.child(_controller)),
          if (pcMode && _canLeft) arrow(left: true),
          if (pcMode && _canRight) arrow(left: false),
        ],
      ),
    );
  }
}

/// Chips com limite: mostra os primeiros e um botão com seta pra
/// expandir/recolher o resto (emissoras/gêneros não inundam a tela).
/// Com [estimatedChipWidth], o recolhido mostra ~2,5 linhas
/// (Leandro, 20/12/2026: títulos alternativos/canais/palavras
/// exageravam e tomavam a tela; meia linha é a seta de expandir).
class _CollapsibleChips extends StatefulWidget {
  const _CollapsibleChips({required this.chips, this.estimatedChipWidth});
  final List<Widget> chips;
  final double? estimatedChipWidth;
  static const int limit = 6;
  @override
  State<_CollapsibleChips> createState() => _CollapsibleChipsState();
}

class _CollapsibleChipsState extends State<_CollapsibleChips> {
  bool _expanded = false;

  int _visibleLimit(double width) {
    final est = widget.estimatedChipWidth;
    if (est == null || width <= 0) return _CollapsibleChips.limit;
    final perRow = ((width + 8) / (est + 8)).floor().clamp(1, 12);
    // 2 linhas cheias + meia linha (a seta mora nela).
    return perRow * 2 + (perRow / 2).ceil();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final limit = _visibleLimit(constraints.maxWidth);
        final total = widget.chips.length;
        final hidden = total - limit;
        final shown = (_expanded || hidden <= 0)
            ? widget.chips
            : widget.chips.take(limit).toList();
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            // Moldura de foco em todo chip do Detalhe
            // (gênero/tag/onde assistir/criação/palavra-chave):
            // chip do tema não acende sozinho no controle.
            for (final chip in shown)
              TvFocusFrame(
                radius: appSettings.geometry.radii.chip,
                child: chip,
              ),
            if (hidden > 0)
              TvFocusFrame(
                radius: appSettings.geometry.radii.chip,
                child: ActionChip(
                  avatar: Icon(
                    _expanded ? Icons.expand_less : Icons.expand_more,
                    size: 14,
                  ),
                  label: Text(
                    _expanded ? 'Mostrar menos' : 'Mais $hidden',
                    style: const TextStyle(fontSize: 12),
                  ),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => _expanded = !_expanded),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Bloco longo do Detalhe recolhido em ~2,5 linhas com seta
/// pra expandir (onde assistir com muitos canais/provedores).
/// Recolhido, o conteúdo cortado sai do foco do controle.
class _CollapsibleBlock extends StatefulWidget {
  const _CollapsibleBlock({required this.child, required this.itemCount});
  final Widget child;
  final int itemCount;
  @override
  State<_CollapsibleBlock> createState() => _CollapsibleBlockState();
}

class _CollapsibleBlockState extends State<_CollapsibleBlock> {
  bool _expanded = false;
  @override
  Widget build(BuildContext context) {
    if (widget.itemCount <= 8) return widget.child;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_expanded)
          widget.child
        else
          Stack(
            children: [
              ClipRect(
                child: SizedBox(
                  height: 96,
                  child: OverflowBox(
                    alignment: Alignment.topLeft,
                    maxHeight: double.infinity,
                    child: ExcludeFocus(child: widget.child),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 40,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        scheme.surface.withValues(alpha: 0),
                        scheme.surface,
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: ActionChip(
            avatar: Icon(
              _expanded ? Icons.expand_less : Icons.expand_more,
              size: 14,
            ),
            label: Text(
              _expanded ? 'Mostrar menos' : 'Mostrar tudo',
              style: const TextStyle(fontSize: 12),
            ),
            visualDensity: VisualDensity.compact,
            onPressed: () => setState(() => _expanded = !_expanded),
          ),
        ),
      ],
    );
  }
}

/// Episódio TMDB -> episódio do app (Detalhe sem Simkl).
EpisodeItem episodeItemOfTmdb(TmdbEpisodeInfo e) => EpisodeItem(
  number: e.episode,
  season: e.season,
  title: e.name,
  description: e.overview,
  runtime: e.runtime,
  date: e.airDate,
  imgPath: e.stillUrl,
  isSpecial: e.season == 0,
  aired: e.airDate == null || !e.airDate!.isAfter(DateTime.now()),
);

/// Limpa HTML cru que algumas sinopses trazem (`<br>`, `<p>`,
/// entidades) pra mostrar texto limpo (Leandro, 20/12/2026).
String cleanSynopsisText(String raw) {
  var text = raw
      .replaceAll(RegExp(r'<\s*br\s*/?\s*>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</?\s*p\s*>', caseSensitive: false), '\n\n')
      .replaceAll(RegExp(r'<[^>]+>'), ' ');
  const entities = {
    '&amp;': '&',
    '&lt;': '<',
    '&gt;': '>',
    '&quot;': '"',
    '&#39;': "'",
    '&apos;': "'",
    '&nbsp;': ' ',
  };
  entities.forEach((k, v) => text = text.replaceAll(k, v));
  text = text.replaceAllMapped(RegExp(r'&#(\d+);'), (m) {
    final code = int.tryParse(m.group(1)!);
    return code == null ? ' ' : String.fromCharCode(code);
  });
  return text
      .split('\n')
      .map((line) => line.replaceAll(RegExp(r'[ \t]+'), ' ').trim())
      .join('\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}

class DetailPage extends StatefulWidget {
  const DetailPage({
    super.key,
    required this.item,
    this.initialEpisodes = const [],
    this.initialExtras,
    this.initialWatched = const {},
  });
  final MediaItem item;

  /// Semeadura p/ testes visuais (sem rede): produção usa vazio
  /// e carrega do Simkl/TMDB no initState.
  final List<EpisodeItem> initialEpisodes;
  final TmdbExtras? initialExtras;
  final Set<String> initialWatched;
  @override
  State<DetailPage> createState() => _DetailPageState();
}

/// Mescla recomendados/similares Simkl+TMDB sem duplicar:
/// Simkl primeiro (comunidade dele), TMDB completa; o próprio
/// título e repetições por id Simkl/TMDB/título+ano saem.
List<MediaItem> mergeRelatedTitles(
  List<MediaItem> simkl,
  List<MediaItem> tmdb,
  MediaItem self,
) {
  String keyOf(MediaItem i) {
    if (i.simklId != null) return 'simkl|${i.endpointType}|${i.simklId}';
    if (i.tmdbId != null) return 'tmdb|${i.endpointType}|${i.tmdbId}';
    return 'title|${i.endpointType}|${i.title.toLowerCase()}|${i.year}';
  }

  final seen = <String>{keyOf(self)};
  // O próprio título também pelo outro id (Simkl x TMDB).
  if (self.tmdbId != null) {
    seen.add('tmdb|${self.endpointType}|${self.tmdbId}');
  }
  if (self.simklId != null) {
    seen.add('simkl|${self.endpointType}|${self.simklId}');
  }
  final out = <MediaItem>[];
  for (final item in [...simkl, ...tmdb]) {
    if (seen.add(keyOf(item))) out.add(item);
  }
  return out;
}

class _DetailPageState extends State<DetailPage> {
  late MediaItem _item = widget.item;
  bool _loading = false;

  /// Detalhe completo do Simkl não veio (cota/rede): relacionados/
  /// recomendados/similares moram nele — sem este aviso a seção
  /// sumia em silêncio e parecia removida (Leandro, 16/12/2026).
  bool _detailFailed = false;
  late List<EpisodeItem> _episodes = widget.initialEpisodes;
  bool _loadingEps = false;
  String? _epsError;
  String? _listStatus;
  late Set<String> _watched = {...widget.initialWatched};
  final Set<String> _busyEps = {};
  bool _busyList = false;
  late TmdbExtras? _extras = widget.initialExtras;
  String? _season; // temporada selecionada no carrossel de episódios
  final TextEditingController _countController = TextEditingController();
  bool _busyCount = false;
  Timer? _countDebounce;
  Map<String, double> _episodeFractions = const {};

  /// Fração do filme parado no meio (botão Continuar).
  double? _movieFraction;
  int _playGeneration = 0;

  /// Nota do usuário (Simkl/local/fila), recomendados do TMDB
  /// p/ mesclar e foto/sinopse de episódio do TMDB por
  /// temporada|número (numeração/marcação seguem Simkl).
  int? _userRating;
  bool _busyRating = false;
  List<MediaItem> _tmdbRecommendations = const [];
  List<MediaItem> _tmdbSimilar = const [];
  Map<String, TmdbEpisodeInfo> _episodeEnrichment = const {};

  /// Nós de foco dos carrosséis de baixo (relacionados/
  /// recomendados/similares) por seção: subir de Similares/
  /// Recomendados passa SEMPRE pela linha de Relacionados
  /// antes do elenco, mesmo num item afastado — a travessia
  /// direcional sozinha pulava a linha quando o relacionado
  /// era um só, lá na esquerda (Leandro, 18/12/2026).
  final Map<String, List<FocusNode>> _belowCarouselNodes = {};
  final _detailScrollController = ScrollController();

  /// Linhas de chips abaixo dos carrosséis (títulos
  /// alternativos, onde assistir/TV emissora, criação,
  /// palavras-chave): ↓ de Similares cai na PRIMEIRA linha
  /// delas, sem pular pra emissora pela coluna (Leandro,
  /// 21/12/2026 — linha por linha, coluna por coluna).
  final _belowRowsKey = GlobalKey();
  static const _belowSections = ['relacionados', 'recomendados', 'similares'];

  List<FocusNode> _nodesFor(String section, int count) {
    final nodes = _belowCarouselNodes.putIfAbsent(section, () => []);
    while (nodes.length < count) {
      nodes.add(FocusNode(debugLabel: 'detail-$section-${nodes.length}'));
    }
    return nodes;
  }

  /// Foca a linha de uma seção de carrossel (item mais
  /// perto na horizontal). True se havia pra onde ir.
  bool _focusSectionRow(String section, double fromX) {
    final nodes = _belowCarouselNodes[section] ?? const [];
    FocusNode? best;
    var bestDist = double.infinity;
    for (final n in nodes) {
      final ctx = n.context;
      if (ctx == null || !n.canRequestFocus) continue;
      final box = ctx.findRenderObject();
      if (box is! RenderBox || !box.hasSize) continue;
      final center = box.localToGlobal(box.size.center(Offset.zero)).dx;
      final dist = (center - fromX).abs();
      if (dist < bestDist) {
        bestDist = dist;
        best = n;
      }
    }
    if (best == null) return false;
    best.requestFocus();
    final ctx = best.context;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx, alignment: 0.5, duration: Duration.zero);
    }
    return true;
  }

  bool _focusNeighborSection(
    String section,
    double fromX, {
    required bool down,
  }) {
    final i = _belowSections.indexOf(section);
    final order = down
        ? _belowSections.skip(i + 1)
        : _belowSections.take(i).toList().reversed;
    for (final next in order) {
      if (_focusSectionRow(next, fromX)) return true;
    }
    return false;
  }

  /// Primeira linha de chips abaixo dos carrosséis.
  bool _focusBelowFirstRow(double fromX) {
    final root = _belowRowsKey.currentContext;
    if (root == null) return false;
    final all = tvFocusableRects(root as Element);
    if (all.isEmpty) return false;
    final top = all.map((e) => e.$2.top).reduce((a, b) => a < b ? a : b);
    final firstRow =
        [
          for (final e in all)
            if (e.$2.top < top + e.$2.height) e,
        ]..sort(
          (a, b) => (a.$2.center.dx - fromX).abs().compareTo(
            (b.$2.center.dx - fromX).abs(),
          ),
        );
    firstRow.first.$1.requestFocus();
    Scrollable.ensureVisible(
      firstRow.first.$1.context!,
      alignment: 0.5,
      duration: Duration.zero,
    );
    return true;
  }

  /// Campo de episódios assistidos: setas pra cima/baixo saem
  /// do campo no controle (mesma armadilha da barra de busca).
  late final _countFocusNode = FocusNode(
    debugLabel: 'detail-count',
    onKeyEvent: (node, event) {
      if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
        return KeyEventResult.ignored;
      }
      final direction = switch (event.logicalKey) {
        LogicalKeyboardKey.arrowDown => TraversalDirection.down,
        LogicalKeyboardKey.arrowUp => TraversalDirection.up,
        _ => null,
      };
      if (direction == null) return KeyEventResult.ignored;
      FocusScope.of(context).focusInDirection(direction);
      return KeyEventResult.handled;
    },
  );

  /// Colunas abaixo do elenco ativas neste build (modo TV
  /// largo): relacionados à esquerda, notas/informações à
  /// direita, sem repetir as seções.
  bool _tvInfoColumns = false;

  @override
  void dispose() {
    _countDebounce?.cancel();
    _countController.dispose();
    _countFocusNode.dispose();
    _detailScrollController.dispose();
    for (final nodes in _belowCarouselNodes.values) {
      for (final n in nodes) {
        n.dispose();
      }
    }
    super.dispose();
  }

  bool get _isSeries => _item.endpointType != 'movies';
  bool get _loggedIn => simklAuth.isLoggedIn;

  @override
  void initState() {
    super.initState();
    _userRating = _item.userRating;
    _load();
  }

  Future<void> _load() async {
    final a = api;
    // Item vindo do TMDB: resolve no Simkl pelo id + tipo +
    // ano (id TMDB sozinho é ambíguo entre filme e série —
    // sem isso a série abria o filme de mesmo número).
    if (_item.simklId == null && _item.tmdbId != null) {
      final resolved = await a.byTmdbId(
        _item.tmdbId!,
        endpointType: _item.endpointType,
        year: _item.year,
      );
      if (!mounted) return;
      if (resolved != null) {
        setState(() => _item = _item.mergedWith(resolved));
      }
    }
    // Anime: AniList é a base de metadado, Simkl o rastreio.
    // Pareamento por cache local primeiro, depois ID exato
    // (mal, depois anilist direto); resolvido grava o par
    // pra nunca parear o mesmo título duas vezes.
    if (_item.endpointType == 'anime' && _item.simklId == null) {
      final anilistId = _item.ids['anilist'];
      final cached = await animePairingCache.lookup(
        anilistId: anilistId,
        malId: _item.malId,
      );
      if (!mounted) return;
      MediaItem? resolved;
      if (cached != null && !cached.negative && cached.simklId != null) {
        resolved = MediaItem(
          title: _item.title,
          simklId: cached.simklId,
          endpointType: 'anime',
          ids: {
            if (cached.anilistId != null) 'anilist': cached.anilistId!,
            if (cached.malId != null) 'mal': cached.malId!,
          },
        );
      } else if (cached == null) {
        if (_item.malId != null) {
          resolved = await a.byExternalId('mal', _item.malId!);
        }
        if (resolved == null && anilistId != null) {
          resolved = await a.byExternalId('anilist', anilistId);
        }
        if (!mounted) return;
        if (resolved == null) {
          await animePairingCache.recordNegative(
            anilistId: anilistId,
            malId: _item.malId,
          );
        }
      }
      if (!mounted) return;
      if (resolved != null) {
        setState(() => _item = _item.mergedWith(resolved!));
        await animePairingCache.recordFromItem(_item);
      }
    }
    if (!mounted) return;
    if (_item.simklId != null) await _loadDetail();
    if (!mounted) return;
    // Metadado de anime preferido da AniList por cima do
    // detalhe Simkl (identidade/rastreio intactos). Falha
    // ou sem pareamento: fica o Simkl puro.
    if (aniListAnimeBaseEnabled &&
        _item.endpointType == 'anime' &&
        (_item.ids['anilist'] != null || _item.malId != null)) {
      try {
        final detail = await AniListApi().mediaDetail(
          anilistId: _item.ids['anilist'],
          malId: _item.malId,
        );
        if (!mounted) return;
        if (detail != null) {
          setState(() => _item = preferAniListMetadata(_item, detail));
          await animePairingCache.recordFromItem(_item);
        }
      } catch (_) {}
    }
    if (!mounted) return;
    // Rastreio de anime conectado é AniList: estado dela
    // manda na tela (status, progresso, nota).
    if (animeTracksOnAniList(_item)) {
      try {
        final entry = await AniListApi(token: aniListAuth.token)
            .entryOf(int.parse(_item.ids['anilist']!));
        if (!mounted) return;
        if (entry != null) {
          setState(() {
            _listStatus = appStatusOfAniList(entry.status) ?? _listStatus;
            if (entry.progress > 0) {
              _watched = {for (var n = 1; n <= entry.progress; n++) '1:$n'};
              _countController.text = '${entry.progress}';
            }
            if (entry.score != null && entry.score! > 0) {
              _userRating = (entry.score! / 10).round().clamp(1, 10);
            }
          });
        }
      } catch (_) {}
    }
    if (!mounted) return;
    try {
      final known = await api.userRatingOf(_item);
      if (mounted && known != null && !animeTracksOnAniList(_item)) {
        setState(() => _userRating = known);
      }
    } catch (_) {}
    if (!mounted) return;
    // Sinopse localizada + elenco via TMDB (chave do usuário; sem
    // chave ou sem id tmdb, fica a sinopse em inglês do Simkl).
    final tmdbKey = tmdbKeyNotifier.value.trim();
    final tf = tmdbFeaturesNotifier.value;
    final wantTmdb =
        tf.overview || tf.cast || tf.extras || tf.localizedTitles || tf.search;
    if (tmdbKey.isNotEmpty && _item.tmdbId != null && wantTmdb) {
      try {
        final extras = await TmdbApi(tmdbKey).extras(
          _item.endpointType,
          _item.tmdbId!,
          language: tmdbLanguage,
          animeType: _item.animeType,
        );
        if (mounted && extras != null) setState(() => _extras = extras);
      } catch (_) {}
      // Recomendados/similares do TMDB p/ mesclar com os do
      // Simkl sem duplicar (mesclagem híbrida aprofundada).
      try {
        final tmdb = TmdbApi(tmdbKey);
        final results = await Future.wait([
          tmdb.recommendations(
            _item.endpointType,
            _item.tmdbId!,
            language: titleTmdbLanguage,
            animeType: _item.animeType,
          ),
          tmdb.similar(
            _item.endpointType,
            _item.tmdbId!,
            language: titleTmdbLanguage,
            animeType: _item.animeType,
          ),
        ]);
        if (mounted) {
          setState(() {
            _tmdbRecommendations = results[0].titles
                .map(mediaItemOfTmdbTitle)
                .toList();
            _tmdbSimilar = results[1].titles.map(mediaItemOfTmdbTitle).toList();
          });
        }
      } catch (_) {}
    }
    if (!mounted) return;
    if (_isSeries && _item.simklId != null) {
      setState(() => _loadingEps = true);
      try {
        final eps = await a.episodes(_item);
        if (mounted) setState(() => _episodes = eps);
      } catch (e) {
        if (mounted) setState(() => _epsError = e.toString());
      }
      if (mounted) setState(() => _loadingEps = false);
      await _enrichEpisodes();
    }
    // Sem episódios do Simkl (origem TMDB/extensão sem ponte,
    // JoJo/Dr. House 19/12/2026): puxa da extensão e/ou do
    // TMDB. Rastreio continua pela ponte Simkl quando ela
    // resolve; sem ela, episódio aparece e marca local.
    if (_isSeries && _episodes.isEmpty && widget.initialEpisodes.isEmpty) {
      setState(() => _loadingEps = true);
      try {
        final eps = await _fallbackEpisodes();
        if (mounted && eps.isNotEmpty) {
          setState(() {
            _episodes = eps;
            _epsError = null;
          });
        }
      } catch (_) {}
      if (mounted) setState(() => _loadingEps = false);
      await _refreshEpisodeFractions();
    }
    // Título no idioma escolhido (separado da sinopse): enriquece
    // o próprio item para card e Detalhe usarem a mesma fonte.
    try {
      final enriched = await enrichLocalizedTitles([_item]);
      if (mounted && enriched.isNotEmpty) {
        setState(() => _item = _item.mergedWith(enriched.first));
      }
    } catch (_) {}
    if (!mounted) return;
    {
      try {
        final state = await a.watchState(_item);
        if (mounted &&
            (state.list != null ||
                state.watchedEpisodes.isNotEmpty ||
                _loggedIn ||
                _item.simklId != null)) {
          setState(() {
            _listStatus = state.list;
            _watched = state.watchedEpisodes;
            _countController.text = '${_watchedRegularCount()}';
          });
        }
      } catch (_) {}
    }
    await _refreshEpisodeFractions();
  }

  Future<List<EpisodeItem>> _fallbackEpisodes() async {
    final fromExtension =
        _item.effectiveSources.contains('extension') || _item.sourceId != null;
    Future<List<EpisodeItem>> fromExt() async {
      final type = _item.sourceType ?? 'series';
      final ids = <String>[
        ?_item.sourceId,
        ?_item.imdbId,
        if (_item.kitsuId != null) 'kitsu:${_item.kitsuId}',
        if (_item.malId != null) 'mal:${_item.malId}',
      ];
      for (final addon in addonStore.enabled) {
        if (!addon.manifest.resources.any((r) => r.name == 'meta')) {
          continue;
        }
        for (final id in ids) {
          try {
            final meta = await StremioClient().meta(addon, type, id);
            if (meta == null) continue;
            final eps = episodesFromMeta(meta);
            if (eps.isNotEmpty) return eps;
          } catch (_) {}
        }
      }
      return const [];
    }

    Future<List<EpisodeItem>> fromTmdb() async {
      if (_item.tmdbId == null || !tmdbAvailable) return const [];
      final eps = await TmdbApi(tmdbKeyNotifier.value.trim())
          .allEpisodes(_item.tmdbId!, language: tmdbLanguage);
      return [for (final e in eps) episodeItemOfTmdb(e)];
    }

    final order = fromExtension ? [fromExt, fromTmdb] : [fromTmdb, fromExt];
    for (final load in order) {
      try {
        final eps = await load();
        if (eps.isNotEmpty) return eps;
      } catch (_) {}
    }
    return const [];
  }

  /// Foto/sinopse do episódio via TMDB sobre a lista Simkl.
  /// Só série de TV (anime: temporada TMDB não casa com a
  /// numeração AniDB/Simkl — não adivinhar). Falha = fica Simkl.
  Future<void> _enrichEpisodes() async {
    if (_item.endpointType != 'tv' ||
        _item.tmdbId == null ||
        !tmdbAvailable ||
        _episodes.isEmpty) {
      return;
    }
    final seasons = <int>{
      for (final e in _episodes)
        if (!e.isSpecial) e.season ?? 1,
    };
    try {
      final tmdb = TmdbApi(tmdbKeyNotifier.value.trim());
      final byKey = <String, TmdbEpisodeInfo>{};
      for (final season in seasons) {
        final eps = await tmdb.seasonEpisodes(
          _item.tmdbId!,
          season,
          language: tmdbLanguage,
        );
        for (final e in eps) {
          byKey['${e.season}|${e.episode}'] = e;
        }
      }
      if (mounted && byKey.isNotEmpty) {
        setState(() => _episodeEnrichment = byKey);
      }
    } catch (_) {}
  }

  TmdbEpisodeInfo? _enrichmentOf(EpisodeItem ep) =>
      _episodeEnrichment['${ep.season ?? 1}|${ep.number}'];

  Future<void> _setUserRating(int? rating) async {
    setState(() => _busyRating = true);
    try {
      await api.setUserRating(_item, rating, syncToSimkl: _tabSyncsSimkl);
      if (_tab == TrackerKind.anilist) {
        await syncAnimeToAniList(
          _item,
          rating: rating,
          clearRating: rating == null,
        );
      } else if (_tab == TrackerKind.trakt) {
        await _traktApi.setRating(_item, rating);
      }
      if (mounted) {
        setState(() => _userRating = rating);
        _snack(
          rating == null
              ? 'Nota removida.'
              : 'Sua nota: $rating/10 (salva no ${_tab.label}).',
        );
      }
    } catch (e) {
      _snack(e.toString());
    } finally {
      if (mounted) setState(() => _busyRating = false);
    }
  }

  Future<void> _showRatingDialog() async {
    var picked = _userRating ?? 0;
    final result = await showDialog<int?>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Sua nota'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                picked == 0 ? 'Toque numa estrela' : '$picked de 10',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.center,
                children: [
                  for (var i = 1; i <= 10; i++)
                    IconButton(
                      tooltip: 'Nota $i',
                      icon: Icon(
                        i <= picked ? Icons.star : Icons.star_border,
                        color: i <= picked
                            ? Theme.of(context).colorScheme.primary
                            : null,
                      ),
                      onPressed: () => setDialogState(() => picked = i),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Salva no Simkl; sem login ou com o Simkl fora, '
                'fica guardada aqui e sincroniza depois.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
          actions: [
            if (_userRating != null)
              TextButton(
                onPressed: () => Navigator.of(context).pop(-1),
                child: const Text('Remover nota'),
              ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: picked == 0
                  ? null
                  : () => Navigator.of(context).pop(picked),
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;
    await _setUserRating(result == -1 ? null : result);
  }

  /// Estrelinha compacta ao lado do Salvar (Leandro,
  /// 19/12/2026): apagada sem nota, acesa com a nota.
  Widget _ratingStar(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: _userRating == null ? 'Dar nota' : 'Sua nota: $_userRating/10',
      child: TextButton.icon(
        key: const ValueKey('detail-rating-star'),
        onPressed: _busyRating ? null : _showRatingDialog,
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          foregroundColor: _userRating == null
              ? theme.colorScheme.onSurfaceVariant
              : theme.colorScheme.primary,
        ),
        icon: _busyRating
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(
                _userRating == null ? Icons.star_border : Icons.star,
                size: 20,
              ),
        label: Text(_userRating == null ? '—' : '$_userRating'),
      ),
    );
  }

  Future<void> _refreshMovieFraction() async {
    if (_isSeries) return;
    try {
      final f = await PlaybackProgress.loadFraction(_item, null);
      if (mounted) setState(() => _movieFraction = f);
    } catch (_) {}
  }

  Future<void> _refreshEpisodeFractions() async {
    await _refreshMovieFraction();
    if (_episodes.isEmpty) return;
    try {
      final fractions = await PlaybackProgress.loadEpisodeFractions(
        _item,
        _episodes,
        _watched,
      );
      if (mounted) setState(() => _episodeFractions = fractions);
    } catch (_) {}
  }

  Future<void> _refreshAfterPlayer() async {
    {
      try {
        final state = await api.watchState(_item);
        if (mounted &&
            (state.list != null ||
                state.watchedEpisodes.isNotEmpty ||
                _loggedIn ||
                _item.simklId != null)) {
          setState(() {
            _listStatus = state.list;
            _watched = state.watchedEpisodes;
            _countController.text = '${_watchedRegularCount()}';
          });
        }
      } catch (_) {}
    }
    await _refreshEpisodeFractions();
  }

  /// Detalhe completo (notas, relacionados, recomendados,
  /// similares...). Falha marca [_detailFailed] pra seção
  /// avisar e oferecer tentar de novo, em vez de sumir.
  Future<void> _loadDetail() async {
    // Chamado depois de await do _load: se a tela já saiu,
    // setState aqui lançava "setState() called after dispose()".
    if (!mounted || _item.simklId == null) return;
    setState(() {
      _loading = true;
      _detailFailed = false;
    });
    try {
      final full = await api.detail(_item);
      if (full != null) unawaited(localBase.remember([full]));
      if (mounted) {
        setState(() {
          if (full != null) _item = _item.mergedWith(full);
          _detailFailed = full == null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _detailFailed = true);
    }
    if (mounted) setState(() => _loading = false);
  }

  void _snack(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  bool get _onAniList => animeTracksOnAniList(_item);

  /// Aba escolhida na caixa de rastreio (null = padrão da
  /// prioridade). Edição na caixa vai pra aba; marcar
  /// episódio na lista/player segue a prioridade.
  TrackerKind? _trackerTab;

  List<TrackerKind> get _trackerTabs => trackingTabsFor(
    _item,
    simklConnected: simklAuth.isLoggedIn,
    traktConnected: traktAuth.isConnected,
    anilistConnected: aniListAuth.isConnected,
  );

  TrackerKind get _tab {
    final tabs = _trackerTabs;
    if (_trackerTab != null && tabs.contains(_trackerTab)) {
      return _trackerTab!;
    }
    return defaultTrackerFor(
      _item,
      simklConnected: simklAuth.isLoggedIn,
      traktConnected: traktAuth.isConnected,
      anilistConnected: aniListAuth.isConnected,
    );
  }

  TraktApi get _traktApi =>
      TraktApi(effectiveTraktClientId, accessToken: traktAuth.accessToken);

  /// Anime com AniList conectada: progresso/status sobem pra
  /// ela (Simkl não recebe); sem conexão, Simkl como antes.
  Future<void> _syncAniList({int? progress, String? status}) async {
    if (!_onAniList) return;
    await syncAnimeToAniList(_item, progress: progress, appStatus: status);
  }

  /// Edição na caixa vai pra aba escolhida: Local só aparelho,
  /// Simkl/AniList/Trakt cada um o seu. Sem ponte de ID, a
  /// aba avisa em vez de fingir que salvou lá.
  Future<void> _syncTab({
    int? progress,
    String? status,
    List<EpisodeItem> episodes = const [],
    bool episodesWatched = true,
  }) async {
    final tab = _tab;
    final reason = cannotTrackReason(tab, _item);
    if (reason != null) throw StateError(reason);
    switch (tab) {
      case TrackerKind.local:
      case TrackerKind.simkl:
        break; // local/Simkl já gravados por quem chamou
      case TrackerKind.anilist:
        await syncAnimeToAniList(_item, progress: progress, appStatus: status);
      case TrackerKind.trakt:
        if (episodes.isNotEmpty) {
          await _traktApi.setEpisodesWatched(_item, [
            for (final e in episodes)
              (season: e.season ?? 1, episode: e.number),
          ], episodesWatched);
        }
        if (status != null) await _traktApi.setStatus(_item, status);
    }
  }

  bool get _tabSyncsSimkl => _tab == TrackerKind.simkl;

  Future<void> _toggleEpisode(EpisodeItem ep) async {
    // Sem login marca na biblioteca local; pareia ao conectar.
    final target = !_watched.contains(ep.key);
    setState(() => _busyEps.add(ep.key));
    try {
      final moved = await api.setEpisodeWatched(
        _item,
        ep,
        target,
        syncToSimkl: !_onAniList,
      );
      await _syncAniList(
        progress: target ? ep.number : ep.number - 1,
        status: target ? 'watching' : null,
      );
      if (target) appSettings.recordWatchedType(watchedTypeOfItem(_item));
      if (mounted) {
        setState(() {
          target ? _watched.add(ep.key) : _watched.remove(ep.key);
          if (moved) _listStatus = 'watching';
          _countController.text = '${_watchedRegularCount()}';
        });
      }
      await _refreshEpisodeFractions();
    } catch (e) {
      _snack(e.toString());
    } finally {
      if (mounted) setState(() => _busyEps.remove(ep.key));
    }
  }

  bool _episodeMenuOpen = false;

  /// Segurar OK/opções (TV) ou toque longo num episódio: menu
  /// completo sem precisar caçar botãozinho de marcar.
  Future<void> _episodeMenu(
    EpisodeItem ep, {
    Offset? anchorPoint,
    Rect? anchor,
  }) async {
    if (_episodeMenuOpen) return;
    _episodeMenuOpen = true;
    try {
      await _episodeMenuInner(ep, anchorPoint: anchorPoint, anchor: anchor);
    } finally {
      _episodeMenuOpen = false;
    }
  }

  Future<void> _episodeMenuInner(
    EpisodeItem ep, {
    Offset? anchorPoint,
    Rect? anchor,
  }) async {
    final watched = _watched.contains(ep.key);
    // Menu flutuante ancorado no episódio clicado/focado
    // (fora bottom sheet, Leandro 18/12/2026).
    final choice = await showAnchoredOptions<String>(
      context,
      anchor: anchor,
      anchorPoint: anchorPoint,
      options: [
        if (showSourceButtons)
          AnchoredOption(
            value: 'play',
            label: 'Assistir este episódio',
            icon: Icons.play_arrow,
            enabled: ep.aired,
          ),
        if (showSourceButtons)
          AnchoredOption(
            value: 'sources',
            label: 'Fontes deste episódio',
            icon: Icons.list,
            enabled: ep.aired,
          ),
        AnchoredOption(
          value: 'toggle',
          label: watched
              ? 'Desmarcar este episódio'
              : 'Marcar este episódio como assistido',
          icon: watched ? Icons.remove_done : Icons.check_circle_outline,
          enabled: ep.aired,
        ),
        AnchoredOption(
          value: 'previous',
          label: 'Marcar este e todos os anteriores como assistidos',
          icon: Icons.done_all,
          enabled: ep.aired,
        ),
      ],
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'play':
        await _play(ep);
      case 'sources':
        await _showSources(ep);
      case 'toggle':
        await _toggleEpisode(ep);
      case 'previous':
        await _markUpTo(ep);
    }
  }

  /// Marca [ep] e todos os regulares anteriores (ordem da lista)
  /// como assistidos, em lote no Simkl.
  Future<void> _markUpTo(EpisodeItem ep) async {
    final regular = _regularEpisodes;
    final idx = regular.indexWhere((e) => e.key == ep.key);
    if (idx < 0) return;
    final target = regular.take(idx + 1).where((e) => e.aired).toList();
    final toAdd = target.where((e) => !_watched.contains(e.key)).toList();
    setState(() => _busyEps.add(ep.key));
    try {
      final moved = await api.setEpisodesWatched(
        _item,
        toAdd,
        true,
        syncToSimkl: !_onAniList,
      );
      await _syncAniList(progress: ep.number, status: 'watching');
      if (mounted) {
        setState(() {
          _watched = {..._watched, ...target.map((e) => e.key)};
          if (moved) _listStatus = 'watching';
          _countController.text = '${_watchedRegularCount()}';
        });
      }
      await _refreshEpisodeFractions();
      _snack('Marcados até o episódio ${ep.number}.');
    } catch (e) {
      _snack(e.toString());
    } finally {
      if (mounted) setState(() => _busyEps.remove(ep.key));
    }
  }

  Future<void> _setStatus(String status, String label) async {
    // Sem login vai pra biblioteca local; pareia ao conectar.
    setState(() => _busyList = true);
    try {
      if (!_isSeries && status == 'completed') {
        if (_tab == TrackerKind.simkl || _tab == TrackerKind.local) {
          await api.setMovieWatched(_item, true);
        } else {
          await api.setListStatus(_item, status, syncToSimkl: false);
          await _syncTab(status: status);
        }
      } else if (_isSeries && status == 'completed') {
        // Assistido = todos os episódios exibidos marcados
        // (Leandro, 19/12/2026), local primeiro.
        final all = _regularEpisodes.where((e) => e.aired).toList();
        await api.setEpisodesWatched(
          _item,
          all.where((e) => !_watched.contains(e.key)).toList(),
          true,
          syncToSimkl: _tabSyncsSimkl,
        );
        await api.setListStatus(_item, status, syncToSimkl: _tabSyncsSimkl);
        await _syncTab(progress: all.length, status: status, episodes: all);
        if (mounted) {
          setState(() {
            _watched = {..._watched, ...all.map((e) => e.key)};
            _countController.text = '${_watchedRegularCount()}';
          });
        }
      } else {
        await api.setListStatus(_item, status, syncToSimkl: _tabSyncsSimkl);
        await _syncTab(status: status);
      }
      if (mounted) setState(() => _listStatus = status);
      _snack(
        _loggedIn
            ? 'Marcado como $label.'
            : 'Marcado como $label na biblioteca local.',
      );
    } catch (e) {
      _snack(e.toString());
    } finally {
      if (mounted) setState(() => _busyList = false);
    }
  }

  List<EpisodeItem> get _regularEpisodes =>
      _episodes.where((e) => !e.isSpecial).toList();

  int _watchedRegularCount() =>
      _regularEpisodes.where((e) => _watched.contains(e.key)).length;

  /// Caixa editável "quantos episódios já assisti": marca os
  /// primeiros N e desmarca o resto, sincronizando no Simkl.
  Future<bool> _applyWatchedCount(int target) async {
    // Sem login registra na biblioteca local.
    final regular = _regularEpisodes;
    if (regular.isEmpty) return false;
    final n = target.clamp(0, regular.length);
    final desired = regular.take(n).map((e) => e.key).toSet();
    final toAdd = regular
        .where((e) => desired.contains(e.key) && !_watched.contains(e.key))
        .toList();
    final toRemove = regular
        .where((e) => !desired.contains(e.key) && _watched.contains(e.key))
        .toList();
    setState(() => _busyCount = true);
    try {
      final moved = await api.setEpisodesWatched(
        _item,
        toAdd,
        true,
        syncToSimkl: _tabSyncsSimkl,
      );
      await api.setEpisodesWatched(
        _item,
        toRemove,
        false,
        syncToSimkl: _tabSyncsSimkl,
      );
      if (mounted) {
        setState(() {
          _watched = {..._watched, ...desired}
            ..removeWhere(
              (k) => regular.any((e) => e.key == k) && !desired.contains(k),
            );
          _countController.text = '$n';
        });
      }
      // Contagem manual é escolha explícita de progresso, mas
      // Em pausa/Abandonado não são atropelados num progresso
      // parcial; concluir tudo marca Concluído.
      final status = n == 0
          ? _listStatus
          : n >= regular.length
          ? 'completed'
          : (_listStatus == 'hold' || _listStatus == 'dropped')
          ? _listStatus
          : 'watching';
      if (moved && status == 'watching' && mounted) {
        setState(() => _listStatus = 'watching');
      }
      if (status != null && status != _listStatus) {
        await api.setListStatus(_item, status, syncToSimkl: _tabSyncsSimkl);
        if (mounted) setState(() => _listStatus = status);
      }
      await _syncTab(progress: n, status: status, episodes: toAdd);
      await _refreshEpisodeFractions();
      _snack('Progresso salvo: $n de ${regular.length} episódios.');
      return true;
    } catch (e) {
      _snack(e.toString());
      return false;
    } finally {
      if (mounted) setState(() => _busyCount = false);
    }
  }

  void _searchFor(String term, {String mode = 'titles'}) =>
      Navigator.of(context).push(
        fadeSlideRoute(
          builder: (_) => DiscoverPage(initialQuery: term, initialMode: mode),
        ),
      );

  /// Clique numa referência TMDB (emissora/estúdio/coleção/
  /// palavra-chave): abre a lista certa; sem id ou sem busca
  /// ampliada, cai na busca pelo nome no modo correspondente.
  void _openRef(String kind, TmdbRef? ref, String fallbackName) {
    final canTmdb = tmdbAvailable && tmdbFeaturesNotifier.value.search;
    if (canTmdb && ref != null) {
      Navigator.of(context).push(
        fadeSlideRoute(
          builder: (_) => TmdbRefPage(kind: kind, ref: ref),
        ),
      );
    } else {
      _searchFor(
        fallbackName,
        mode: canTmdb ? (kind == 'networks' ? 'companies' : kind) : 'titles',
      );
    }
  }

  void _openPerson(String name, TmdbRef? ref) {
    final canTmdb = tmdbAvailable && tmdbFeaturesNotifier.value.search;
    if (canTmdb && ref != null) {
      Navigator.of(context).push(
        fadeSlideRoute(
          builder: (_) => PersonPage(
            member: CastMember(name: ref.name, id: ref.id),
          ),
        ),
      );
    } else {
      _searchFor(name, mode: canTmdb ? 'people' : 'titles');
    }
  }

  TmdbRef? _refNamed(List<TmdbRef>? refs, String name) {
    for (final r in refs ?? const <TmdbRef>[]) {
      if (r.name.toLowerCase() == name.toLowerCase()) return r;
    }
    return null;
  }

  /// Título exibido: mesma fonte do card (displayTitleOf),
  /// no idioma de títulos escolhido — nunca o idioma da sinopse.
  String get _displayTitle => displayTitleOf(_item);

  bool _busyPlay = false;

  /// Fontes com a lista de episódios junto: o player aberto
  /// daqui ganha botão Próximo e painel Episódios, e o
  /// episódio escolhido lá volta pra tocar pelo _play.
  Future<void> _ensureSourceIds() async {
    var resolved = await api.resolveIdsForSources(_item);
    // Simkl sem imdb/kitsu/mal (ex.: O Mentalista): pergunta
    // ao TMDB pelos external_ids antes de desistir.
    final semId =
        (resolved.imdbId ?? '').isEmpty &&
        (resolved.kitsuId ?? '').isEmpty &&
        (resolved.malId ?? '').isEmpty;
    if (semId && resolved.tmdbId != null && tmdbAvailable) {
      try {
        final ext = await TmdbApi(tmdbKeyNotifier.value.trim()).externalIds(
          resolved.endpointType,
          resolved.tmdbId!,
          animeType: resolved.animeType,
        );
        if (ext.isNotEmpty) resolved = resolved.withIds(ext);
      } catch (_) {}
    }
    if (mounted && !identical(resolved, _item)) {
      setState(() => _item = _item.mergedWith(resolved));
    }
  }

  Future<void> _showSources(EpisodeItem? episode) async {
    await _ensureSourceIds();
    if (!mounted) return;
    final source = await showSourcesSheet(context, _item, episode);
    if (source == null || !mounted) return;
    final next = await openPlayer(
      context,
      _item,
      source,
      episode,
      episodes: _episodes,
      watchedEpisodes: _watched,
    );
    await _refreshAfterPlayer();
    if (next != null && mounted) unawaited(_play(next));
  }

  /// Botão Trailer: popup estilo Fontes com o carrossel de
  /// trailers/vídeos (a linha própria no Detalhe saiu — Leandro,
  /// 16/12/2026). Tocar num trailer toca DENTRO do app.
  Future<void> _showTrailers() async {
    final trailer = await showTrailersSheet(context, _item);
    if (trailer == null || !mounted) return;
    if (!PlayerGate.tryEnter()) return;
    final navigator = Navigator.of(context);
    final loadingRoute = fadeSlideRoute<void>(
      builder: (_) => PlayLoadingPage(
        item: _item,
        episode: null,
        displayTitle: _displayTitle,
      ),
    );
    // Mesmo padrão do _play: Voltar/Cancelar na tela de
    // carregamento desiste — a resolução termina atrás, mas
    // o resultado é descartado (antes o player abria mesmo
    // depois de cancelar).
    var userCancelled = false;
    var settledByUs = false;
    unawaited(
      navigator.push(loadingRoute).then((_) {
        if (!settledByUs) userCancelled = true;
      }),
    );
    void closeLoading() {
      settledByUs = true;
      if (loadingRoute.isActive) navigator.removeRoute(loadingRoute);
    }

    try {
      final source = await resolveTrailerSource(trailer);
      closeLoading();
      if (!mounted || userCancelled) return;
      if (source == null) {
        _snack(
          'Não consegui pegar o stream deste trailer agora — '
          'o YouTube barrou a resolução'
          '${lastTrailerError == null ? '' : ' (${lastTrailerError!.split('\n').first})'}'
          '. Tenta de novo daqui a pouco.',
        );
        return;
      }
      await Navigator.of(context).push(
        fadeSlideRoute<void>(
          builder: (_) => PlayerPage(
            item: _item,
            source: source,
            ephemeral: true,
            titleOverride: trailer.name,
            onOpenShortcutSettings: () => openShortcutSettings(context),
            onPrefetchNextEpisode: _item.isLive
                ? null
                : (next) => _sourcesEntryFor(_item, next).load(),
          ),
        ),
      );
    } finally {
      closeLoading();
      PlayerGate.leave();
    }
  }

  /// Episódio alvo dos botões do topo: próximo não assistido que já
  /// saiu; sem histórico, o primeiro.
  /// Rótulo Continuar (0.1.4): filme parado no meio ou série
  /// já começada mostra o episódio alvo (Continuar T1:E4).
  String? get _continueLabel {
    if (!_isSeries) return _movieFraction != null ? 'Continuar' : null;
    final target = _targetEpisode;
    if (target == null) return null;
    final started =
        _watched.isNotEmpty || (_episodeFractions[target.key] ?? 0) > 0;
    if (!started) return null;
    return 'Continuar T${target.season ?? 1}:E${target.number}';
  }

  EpisodeItem? get _targetEpisode {
    if (!_isSeries || _episodes.isEmpty) return null;
    for (final ep in _episodes) {
      if (ep.aired && !ep.isSpecial && !_watched.contains(ep.key)) return ep;
    }
    return _episodes.first;
  }

  /// Assistir: automático — primeira fonte HTTP depois do filtro
  /// de qualidade e da prioridade das configurações. Se o filtro
  /// esconder todas, usa a melhor disponível avisando (a pessoa
  /// desligou as qualidades, mas não fica sem assistir).
  Future<void> _play([EpisodeItem? episode]) async {
    // Trava de reentrada: a busca de fontes leva segundos e o
    // toque no episódio não mostrava nada acontecendo — cada
    // clique repetido disparava outro _play e empilhava um
    // player tocando por cima do outro (bug 16/12/2026).
    // Agora o clique abre na hora a tela de carregamento
    // (PlayLoadingPage); a trava continua valendo por baixo —
    // clique repetido não gera outra busca nem outro player.
    if (_busyPlay) {
      _snack('Já estou abrindo — um instante.');
      return;
    }
    final target = episode ?? _targetEpisode;
    final generation = ++_playGeneration;
    setState(() => _busyPlay = true);
    // Sem extensão não há busca pra esperar: a folha de Fontes
    // já é o retorno imediato, sem piscar tela de carregamento.
    if (addonStore.enabled.isEmpty) {
      try {
        await _showSources(target);
      } finally {
        if (mounted && generation == _playGeneration) {
          setState(() => _busyPlay = false);
        }
      }
      return;
    }
    final navigator = Navigator.of(context);
    final loadingRoute = fadeSlideRoute<void>(
      builder: (_) => PlayLoadingPage(
        item: _item,
        episode: target,
        displayTitle: _displayTitle,
      ),
    );
    // Voltar/Cancelar na tela de carregamento desiste da
    // abertura: a busca em andamento termina em segundo plano
    // (não dá pra abortar a extensão), mas o resultado é
    // descartado e nenhum player/folha abre depois. Cancelar
    // solta o botão na hora (spinner fantasma corrigido): a
    // geração invalida o resultado tardio e um novo clique
    // pode começar outra busca sem a antiga abrir player.
    var userCancelled = false;
    var settledByUs = false;
    unawaited(
      navigator.push(loadingRoute).then((_) {
        if (!settledByUs) {
          userCancelled = true;
          if (generation == _playGeneration) {
            _playGeneration++;
            if (mounted) setState(() => _busyPlay = false);
          }
        }
      }),
    );
    void closeLoading() {
      settledByUs = true;
      if (loadingRoute.isActive) navigator.removeRoute(loadingRoute);
    }

    EpisodeItem? nextFromPlayer;
    try {
      // Reusar o último link do MESMO episódio (fresco): retomar
      // sem buscar de novo. Se o link morreu, a tela de erro do
      // player oferece Fontes pra trocar.
      // Cache local não pode segurar a busca: se demorar, segue
      // sem reuso (a busca normal resolve).
      await lastSourceCache.load().timeout(
        const Duration(milliseconds: 300),
        onTimeout: () {},
      );
      final lastChoice = lastSourceCache.lookupFor(_item, episode: target);
      final exactChoice = lastSourceCache.lookupExact(_item, episode: target);
      if (exactChoice != null &&
          identical(exactChoice, lastChoice) &&
          exactChoice.playable &&
          exactChoice.url != null &&
          exactChoice.isFresh(const Duration(hours: 2))) {
        if (userCancelled || generation != _playGeneration) return;
        closeLoading();
        if (!mounted) return;
        nextFromPlayer = await openPlayer(
          context,
          _item,
          exactChoice.toSource(),
          target,
          episodes: _episodes,
          watchedEpisodes: _watched,
        );
        if (nextFromPlayer != null && mounted) {
          final next = nextFromPlayer;
          // Depois do finally soltar a trava de abertura.
          scheduleMicrotask(() {
            if (mounted) unawaited(_play(next));
          });
        }
        return;
      }
      await _ensureSourceIds();
      if (!mounted || userCancelled || generation != _playGeneration) return;
      final prefetched =
          _sourcesCache['${_item.endpointType}|${_item.simklId ?? _item.title}|${target?.key ?? ''}'];
      final result = prefetched != null && prefetched.sources.isNotEmpty
          ? SourcesResult(
              sources: List<StreamSource>.of(prefetched.sources),
              errors: const {},
            )
          : await addonStore.fetchSources(
              _item,
              target,
              appSettings.effectiveSourceMode,
            );
      if (!mounted || userCancelled || generation != _playGeneration) return;
      if (result.sources.isEmpty) {
        closeLoading();
        _snack('Nenhuma fonte encontrada nas extensões instaladas.');
        await _showSources(target);
      } else {
        final http = result.sources.where((s) => !s.isP2p).toList();
        if (http.isEmpty) {
          closeLoading();
          _snack(
            appSettings.torrentEnabled
                ? 'Só fontes P2P aqui — escolha uma na mão em Fontes '
                      '(o automático nunca escolhe P2P sozinho).'
                : 'Só fontes P2P aqui e Torrent/P2P está desligado. '
                      'Ligue em Configurações → Torrent/P2P se quiser usar.',
          );
          if (appSettings.torrentEnabled) await _showSources(target);
        } else {
          var ordered = filterAndSortSources(
            http,
            allowed: appSettings.allowedQualities,
            hierarchy: appSettings.sourceHierarchy,
            languagePrimary: appSettings.audioPrimary,
            languageSecondary:
                appSettings.audioSecondary ?? appSettings.subPrimary,
          );
          if (ordered.visible.isEmpty) {
            ordered = filterAndSortSources(
              http,
              allowed: appSettings.allowedQualities,
              hierarchy: appSettings.sourceHierarchy,
              languagePrimary: appSettings.audioPrimary,
              languageSecondary:
                  appSettings.audioSecondary ?? appSettings.subPrimary,
              showHidden: true,
            );
            _snack(
              'Seu filtro de qualidade escondeu todas as fontes — '
              'usando a melhor disponível (${pickNextEpisodeSource(ordered.visible, last: lastChoice) ?? ordered.visible.first.quality.label}).',
            );
          }
          final autoVisible = AppSettings.deviceIsTv
              ? capSourcesForWeakTv(ordered.visible)
              : ordered.visible;
          final chosen =
              pickNextEpisodeSource(autoVisible, last: lastChoice) ??
              autoVisible.first;
          // Fila de tentativas por pontos da hierarquia: se a
          // escolhida cair, o player desce sozinho mantendo a
          // posição. Sem teste prévio em segundo plano de
          // propósito: HEAD/GET leve pode queimar link assinado
          // ou contar visualização — a tentativa de verdade é
          // o teste, e fonte morta fica marcada na sessão.
          final attempts = orderSourceAttempts(
            autoVisible.where((s) => !identical(s, chosen)).toList(),
            hierarchy: appSettings.sourceHierarchy,
            languagePrimary: appSettings.audioPrimary,
            languageSecondary:
                appSettings.audioSecondary ?? appSettings.subPrimary,
          );
          if (appSettings.playerEngine != PlayerEngine.internal) {
            // Player externo abre janela própria: a tela de
            // carregamento sai antes, sem rota pra substituir.
            closeLoading();
            nextFromPlayer = await openPlayer(
              context,
              _item,
              chosen,
              target,
              episodes: _episodes,
              watchedEpisodes: _watched,
            );
          } else {
            // O player substitui a tela de carregamento na
            // pilha: voltar do vídeo cai no Detalhe, nunca
            // numa tela de carregamento órfã.
            settledByUs = true;
            nextFromPlayer = await openPlayer(
              context,
              _item,
              chosen,
              target,
              fallbackSources: attempts,
              replaceCurrent: true,
              episodes: _episodes,
              watchedEpisodes: _watched,
            );
          }
        }
      }
    } finally {
      closeLoading();
      if (mounted && generation == _playGeneration) {
        setState(() => _busyPlay = false);
      }
    }
    if (generation == _playGeneration) await _refreshAfterPlayer();
    // Próximo episódio / lista do player: toca o escolhido
    // (a trava já soltou, então não cai no "já estou abrindo").
    if (nextFromPlayer != null && mounted) {
      unawaited(_play(nextFromPlayer));
    }
  }

  String get _statusLabel => switch (_item.status) {
    'ended' => 'Finalizado',
    'airing' || 'returning series' => 'Em exibição',
    'upcoming' => 'Em breve',
    final s => s ?? '',
  };

  @override
  Widget build(BuildContext context) {
    // Escuta as configurações: trocar coluna <-> cabeçalho ou
    // o layout reflete aqui na hora, sem sair da página.
    return ListenableBuilder(
      listenable: appSettings,
      builder: (context, _) => _buildDetail(context),
    );
  }

  Widget _buildDetail(BuildContext context) {
    final wide = switch (appSettings.effectiveLayout) {
      LayoutMode.pc || LayoutMode.tv => true,
      LayoutMode.phone => false,
      LayoutMode.auto => MediaQuery.sizeOf(context).width >= 720,
    };
    final bg = Theme.of(context).scaffoldBackgroundColor;
    // Detalhe sem outdoor/banner (decisão do Leandro,
    // 15/12/2026): padrão limpo sobre o fundo do tema.
    // Pôster à esquerda; título/meta e, logo abaixo,
    // emissoras/estúdios/diretor e gêneros aproveitando o
    // espaço ao lado do pôster.
    // Modo PC (decisão 15/12/2026): episódios em lista na
    // coluna direita, aproveitando o espaço ao lado da
    // sinopse/elenco. Compacto e TV seguem com o carrossel
    // embaixo. TV (LayoutMode.tv) também usa o carrossel:
    // coluna direita é só do PC com mouse.
    final width = MediaQuery.sizeOf(context).width;
    final pcEpisodes =
        _isSeries &&
        width >= 900 &&
        switch (appSettings.effectiveLayout) {
          LayoutMode.pc => true,
          LayoutMode.phone || LayoutMode.tv => false,
          LayoutMode.auto =>
            Platform.isLinux || Platform.isWindows || Platform.isMacOS,
        };
    final tvLayout = appSettings.effectiveLayout == LayoutMode.tv;
    // 16:9: abaixo do elenco, relacionados/similares à
    // esquerda e notas/informações em coluna à direita — só
    // com largura pra coluna sem apertar os carrosséis.
    _tvInfoColumns = tvLayout && width >= 1100;
    final mainScroll = CustomScrollView(
      controller: _detailScrollController,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              wide ? 24 : 16,
              wide ? 24 : 16,
              wide ? 24 : 16,
              0,
            ),
            child: _posterTitle(context, wide),
          ),
        ),
        SliverToBoxAdapter(child: _header(context, wide)),
        // Episódios moram dentro do _header, logo abaixo da
        // descrição (celular e TV; PC usa coluna direita).
        const SliverToBoxAdapter(child: SizedBox(height: 32)),
      ],
    );
    final scaffold = Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, size: 20),
          tooltip: 'Voltar',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          _displayTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      // Proporção cheia (Leandro, 15/12/2026): conteúdo +
      // coluna ocupam a largura toda com margem de 24 —
      // sem vazio dos lados (teto de 1320 da 0.0.29) e sem
      // buraco no meio (0.0.28). Coluna proporcional:
      // 28% da janela, entre 400 e 540.
      body: pcEpisodes
          ? Padding(
              padding: const EdgeInsets.only(right: 24),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: mainScroll),
                  const VerticalDivider(width: 1),
                  SizedBox(
                    width: (width * 0.28).clamp(400.0, 540.0),
                    child: DetailEpisodeColumn(
                      episodes: _episodes,
                      loading: _loadingEps,
                      error: _epsError,
                      watched: _watched,
                      busy: _busyEps,
                      loggedIn: _loggedIn,
                      onTapEpisode: (ep, [point, anchor]) => !showSourceButtons
                          ? _episodeMenu(ep, anchorPoint: point, anchor: anchor)
                          : _showSources(ep),
                      onToggleEpisode: _toggleEpisode,
                      onLongPressEpisode: (ep, point) =>
                          _episodeMenu(ep, anchorPoint: point),
                      fractions: _episodeFractions,
                    ),
                  ),
                ],
              ),
            )
          : mainScroll,
    );
    // Cabeçalho persiste na página do título (Leandro,
    // 16/12/2026): com navegação no topo (PC ou TV), ele não
    // some ao abrir um título. Tocar num destino volta pra
    // aba dele no Shell; perfil abre por cima, como lá.
    if (!wide || appSettings.navPlacement != NavPlacement.top) {
      return scaffold;
    }
    return ColoredBox(
      color: bg,
      child: Column(
        children: [
          TvTopNavBar(
            visibleIndices: [
              for (final t in appSettings.visibleTabsOrdered) t.shellIndex,
            ],
            selectedIndex: shellTabNotifier.value,
            onSelect: (i) {
              if (i == shellTabNotifier.value) {
                if (i == 0) homeRefreshTick.value++;
                if (i == 3) calendarRefreshTick.value++;
              }
              shellTabNotifier.value = i;
              Navigator.of(context).popUntil((r) => r.isFirst);
            },
            onProfile: () =>
                Navigator.of(context)
                    .push(fadeSlideRoute(builder: (_) => const ProfilesPage())),
          ),
          const Divider(height: 1),
          Expanded(child: scaffold),
        ],
      ),
    );
  }

  /// Pôster + título + meta + emissoras/gêneros ao lado do
  /// pôster, aproveitando o espaço vazio (sem outdoor).
  Widget _posterTitle(BuildContext context, bool wide) {
    final url = _item.posterUrl;
    final size = MediaQuery.sizeOf(context);
    final w = size.width;
    final tv = appSettings.effectiveLayout == LayoutMode.tv;
    // Cartão largo só no celular em pé (Leandro, 20/12/2026):
    // PC/TV mantêm o cartão compacto de antes.
    final mobilePortrait =
        !wide &&
        size.height > size.width &&
        appSettings.effectiveLayout != LayoutMode.pc &&
        !tv &&
        (Platform.isAndroid || appSettings.effectiveLayout == LayoutMode.phone);
    final posterW = !wide
        ? 96.0
        : tv
        ? (w >= 1600 ? 184.0 : 160.0)
        : w >= 1600
        ? 208.0
        : w >= 1200
        ? 184.0
        : 152.0;
    final center = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _displayTitle,
          style: wide
              ? Theme.of(context).textTheme.headlineSmall
              : Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Text(
          [
            if (_item.year != null) '${_item.year}',
            _item.typeLabel,
            if (_item.rating != null) '★ ${_item.rating!.toStringAsFixed(1)}',
            if (_item.epCount != null) '${_item.epCount} episódios',
            if (_item.runtime != null)
              _isSeries
                  ? '${_item.runtime} min/ep'
                  : _fmtRuntime(_item.runtime!),
            if (_item.certification != null) _item.certification!,
            if (_statusLabel.isNotEmpty) _statusLabel,
            if (_listStatus != null)
              'Na sua lista: ${_listLabel(_listStatus!)}',
            if (_item.isSample) 'exemplo',
          ].join(' · '),
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: wide ? 14 : 12,
          ),
        ),
        if (tv) ...[
          const SizedBox(height: 16),
          // Assistir/Fontes/Trailer + Minha lista (split +
          // stepper) na mesma linha, só botões, sem caixa
          // grande (Leandro, 16/12/2026): do Assistir, direita
          // anda pelos botões e baixo cai nos episódios.
          // Foco voltando pras ações rola até o topo: a capa
          // aparece inteira, sem o Trailer travado no topo
          // cortando o pôster (Leandro, 21/12/2026).
          Focus(
            canRequestFocus: false,
            onFocusChange: (f) {
              if (f && _detailScrollController.hasClients) {
                _detailScrollController.jumpTo(0);
              }
            },
            child: _actionsRow(context),
          ),
          const SizedBox(height: 16),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: _synopsis(context, wide),
          ),
        ],
        // TV: emissoras/gêneros moram abaixo dos episódios
        // (Leandro, 16/12/2026) — no topo eles custavam
        // cliques de controle até o episódio. Minha lista
        // subiu pra linha das ações. Outros modos mantêm aqui.
        if (!tv) ...[
          ..._detailChips(context),
          // Minha lista no espaço vazio abaixo dos gêneros,
          // ao lado do pôster (Leandro, 15/12/2026): card
          // compacto com largura máxima, sem ocupar a faixa
          // inteira da tela como antes.
          if (!mobilePortrait) ...[
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: _trackingCard(context),
            ),
          ],
        ],
      ],
    );
    final posterRow = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(appSettings.geoRadius(10)),
          child: Container(
            key: const ValueKey('detail-poster'),
            width: posterW,
            height: posterW * 1.5,
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            child: url == null
                ? const Center(child: Icon(Icons.movie_outlined, size: 48))
                : Image.network(
                    url,
                    fit: BoxFit.cover,
                    cacheWidth: 320,
                    errorBuilder: (_, _, _) => const Center(
                      child: Icon(Icons.image_not_supported_outlined),
                    ),
                  ),
          ),
        ),
        SizedBox(width: wide ? 24 : 16),
        Expanded(
          child: tv
              ? Align(
                  alignment: Alignment.topLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1200),
                    child: center,
                  ),
                )
              : center,
        ),
      ],
    );
    if (!mobilePortrait) return posterRow;
    // Celular em pé: cartão abaixo do pôster/título,
    // largura inteira da tela (Leandro, 20/12/2026).
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        posterRow,
        const SizedBox(height: 12),
        _trackingCard(context, fullWidth: true),
      ],
    );
  }

  /// Emissoras/estúdios/diretor e gêneros, logo abaixo do
  /// nome/meta, ao lado do pôster.
  /// Topo do Detalhe: só gênero (e tags) numa linha.
  /// Emissora/estúdio/diretor desceram pra seção unificada
  /// "Onde assistir" embaixo (Leandro, 19/12/2026: chips de
  /// emissora no topo duplicavam o onde assistir e abriam
  /// página diferente).
  List<Widget> _detailChips(BuildContext context) {
    return [
      // Tags do Simkl (anime): descobrir pelo tema, não só
      // pelo nome (Leandro, 19/12/2026). Tag adulta não
      // aparece em perfil infantil; em perfil adulto o clique
      // é o opt-in da página, mesmo com ocultar adulto ligado.
      if (_item.tags.isNotEmpty) ...[
        const SizedBox(height: 8),
        _CollapsibleChips(
          chips: [
            for (final t in _item.tags)
              if (!(profileStore.active.kid && isAdultChipLabel(t)))
                ActionChip(
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  key: ValueKey('detail-tag-$t'),
                  avatar: const Icon(Icons.label_outline, size: 14),
                  label: Text(
                    t,
                    style: TextStyle(
                      fontSize: MediaQuery.sizeOf(context).width >= 900
                          ? 13
                          : 12,
                    ),
                  ),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => Navigator.of(context).push(
                    fadeSlideRoute(
                      builder: (_) => DiscoverPage(
                        initialFilters: detailChipDiscoverFilters(
                          'anime',
                          t,
                          supportedGenreSlugs: {
                            for (final g
                                in _DiscoverPageState._genres['anime']!)
                              g.$1,
                          },
                        ),
                      ),
                    ),
                  ),
                ),
          ],
        ),
      ],
      if (_item.genres.isNotEmpty) ...[
        const SizedBox(height: 8),
        _CollapsibleChips(
          chips: [
            for (final g in _item.genres)
              if (!(profileStore.active.kid && isAdultChipLabel(g)))
                ActionChip(
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  label: Text(
                    g,
                    style: TextStyle(
                      fontSize: MediaQuery.sizeOf(context).width >= 900
                          ? 13
                          : 12,
                    ),
                  ),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => Navigator.of(context).push(
                    fadeSlideRoute(
                      builder: (_) => DiscoverPage(
                        initialFilters: detailChipDiscoverFilters(
                          _item.endpointType == 'movies'
                              ? 'movie'
                              : _item.endpointType,
                          g,
                          supportedGenreSlugs: {
                            for (final option
                                in _DiscoverPageState
                                    ._genres[_item.endpointType == 'movies'
                                    ? 'movie'
                                    : _item.endpointType]!)
                              option.$1,
                          },
                        ),
                      ),
                    ),
                  ),
                ),
          ],
        ),
      ],
    ];
  }

  /// Assistir/Fontes/Trailer. No modo TV mora na coluna
  /// central do topo, com Assistir recebendo o foco inicial:
  /// a ação principal é a primeira parada do controle.
  Widget _actionsRow(BuildContext context) {
    final tv = appSettings.effectiveLayout == LayoutMode.tv;
    final compact = !tv && MediaQuery.sizeOf(context).width < 560;
    final assistW = compact ? 118.0 : 168.0;
    final tvButtonStyle = tv
        ? FilledButton.styleFrom(minimumSize: const Size(0, 48))
        : null;
    final buttons = <Widget>[
      if (showSourceButtons) ...[
        Semantics(
          button: true,
          label: _continueLabel != null
              ? '$_continueLabel $_displayTitle'
              : 'Assistir $_displayTitle',
          child: SizedBox(
            // Tamanho fixo nos dois estados: Assistir e
            // Continuar ocupam o mesmo lugar, sem quebrar o
            // layout (Leandro, 18/12/2026).
            width: compact ? null : assistW,
            child: Stack(
              children: [
                FilledButton.icon(
                  autofocus: tv,
                  style: (tvButtonStyle ?? const ButtonStyle()).copyWith(
                    minimumSize: WidgetStatePropertyAll(
                      Size(assistW, tv ? 48 : (compact ? 44 : 40)),
                    ),
                    maximumSize: WidgetStatePropertyAll(
                      Size(assistW, tv ? 48 : (compact ? 44 : 40)),
                    ),
                  ),
                  onPressed: _busyPlay ? null : () => _play(),
                  icon: _busyPlay
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.play_arrow, size: 18),
                  label: Text(
                    _busyPlay ? 'Procurando…' : (_continueLabel ?? 'Assistir'),
                  ),
                ),
                // Barrinha de onde parou, embutida no botão.
                if (!_isSeries && _movieFraction != null)
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 4,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: EpisodeProgressBar(
                        key: const ValueKey('movie-progress'),
                        fraction: _movieFraction!,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Semantics(
          button: true,
          label: 'Ver fontes de $_displayTitle',
          child: FilledButton.tonalIcon(
            style:
                tvButtonStyle ??
                (compact
                    ? FilledButton.styleFrom(
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        textStyle: const TextStyle(fontSize: 13),
                      )
                    : null),
            onPressed: () => _showSources(_targetEpisode),
            icon: const Icon(Icons.list, size: 18),
            label: const Text(
              'Fontes',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ],
      if (_item.trailers.isNotEmpty)
        OutlinedButton.icon(
          style: tv
              ? OutlinedButton.styleFrom(minimumSize: const Size(0, 48))
              : compact
              ? OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  textStyle: const TextStyle(fontSize: 13),
                )
              : null,
          onPressed: () => _showTrailers(),
          icon: const Icon(Icons.smart_display_outlined, size: 18),
          label: const Text(
            'Trailer',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      if (tv) ..._tvTrackingControls(context),
    ];
    if (compact) {
      // Uma linha só, proporcional: nada cai pra baixo.
      return Row(
        children: [
          for (final (i, b) in buttons.indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: b),
          ],
        ],
      );
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: buttons,
    );
  }

  /// Minha lista no modo TV: split button + stepper de
  /// episódios como botões soltos na linha das ações, sem o
  /// card/caixa grande de antes (Leandro, 16/12/2026).
  List<Widget> _tvTrackingControls(BuildContext context) {
    final regular = _regularEpisodes;
    final total = regular.isNotEmpty ? regular.length : (_item.epCount ?? 0);
    final watched = _isSeries ? _watchedRegularCount() : 0;
    return [
      _trackerTabsRow(context),
      _listSplitButton(context),
      _ratingStar(context),
      if (_isSeries) _tvEpisodeStepper(context, watched, total),
    ];
  }

  Widget _synopsis(BuildContext context, bool wide) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        Text(
          cleanSynopsisText(
            (tmdbFeaturesNotifier.value.overview ? _extras?.overview : null) ??
                _item.overview ??
                'Sem sinopse por aqui ainda.',
          ),
          style: wide
              ? Theme.of(context).textTheme.bodyLarge
              : Theme.of(context).textTheme.bodyMedium,
        ),
      ],
    );
  }

  Widget _header(BuildContext context, bool wide) {
    final tv = appSettings.effectiveLayout == LayoutMode.tv;
    return Padding(
      padding: EdgeInsets.fromLTRB(wide ? 24 : 16, 12, wide ? 24 : 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // No modo TV ações e sinopse já estão na coluna
          // central do topo (16:9): aqui começa nos episódios.
          if (!tv) ...[
            const SizedBox(height: 16),
            _actionsRow(context),
            const SizedBox(height: 16),
            _synopsis(context, wide),
            if (_isSeries && !_pcEpisodeColumn(context))
              ..._episodeSection(context),
          ],
          // TV: temporadas + episódios logo abaixo da descrição
          // e acima do elenco/restante — descer no controle cai
          // neles antes de qualquer informação secundária.
          if (appSettings.effectiveLayout == LayoutMode.tv && _isSeries) ...[
            const SizedBox(height: 24),
            if (_loadingEps)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_epsError != null)
              Text(_epsError!, style: const TextStyle(color: Colors.redAccent))
            else if (_episodes.isNotEmpty)
              DetailTvEpisodes(
                episodes: _episodes,
                watched: _watched,
                busy: _busyEps,
                loggedIn: _loggedIn,
                selectedSeason: _season,
                onSeason: (name) => setState(() => _season = name),
                autoPlay: appSettings.autoPlayEpisode,
                // OK rápido: assistir automático reproduz direto
                // (fonte pelas configurações); senão, Fontes.
                onTapEpisode: (ep, [point, anchor]) => !showSourceButtons
                    ? _episodeMenu(ep, anchorPoint: point, anchor: anchor)
                    : appSettings.autoPlayEpisode
                    ? _play(ep)
                    : _showSources(ep),
                onMenuEpisode: (ep, point, anchor) =>
                    _episodeMenu(ep, anchorPoint: point, anchor: anchor),
                fractions: _episodeFractions,
                enrichment: _episodeEnrichment,
              ),
          ],
          if (tv) ..._detailChips(context),
          if (tmdbFeaturesNotifier.value.cast &&
              _extras != null &&
              _extras!.cast.isNotEmpty) ...[
            const SizedBox(height: 24),
            _castSection(context),
          ],
          // TV: abaixo do elenco, relacionados/similares à
          // esquerda e notas/comunidade/informações em coluna
          // à direita (Leandro, 16/12/2026). Outros modos:
          // seções empilhadas como antes.
          if (tv)
            _tvBelowCast(context)
          else ...[
            ..._simklSections(context),
            ..._tmdbBottomSection(context),
          ],
        ],
      ),
    );
  }

  // --- Rastreio (Minha lista: botão dividido) ---

  static const _listOptions = [
    ('plantowatch', 'Quero assistir'),
    ('watching', 'Assistindo'),
    ('completed', 'Assistido'),
    ('hold', 'Em pausa'),
    ('dropped', 'Abandonado'),
  ];

  Future<void> _removeFromLibrary() async {
    // Sem login remove da biblioteca local.
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remover da lista?'),
        content: const Text(
          'O título sai da sua lista e do histórico no Simkl '
          '(episódios marcados e nota também são limpos).',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remover'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    setState(() => _busyList = true);
    try {
      await api.removeFromLibrary(_item, syncToSimkl: !_onAniList);
      if (_onAniList) {
        await AniListApi(token: aniListAuth.token)
            .deleteEntry(int.parse(_item.ids['anilist']!));
      }
      if (mounted) {
        setState(() {
          _listStatus = null;
          _watched = {};
          _countController.text = '0';
        });
      }
      _snack('Removido da lista e do histórico.');
    } catch (e) {
      _snack(e.toString());
    } finally {
      if (mounted) setState(() => _busyList = false);
    }
  }

  bool _listButtonFocused = false;

  /// Botão dividido: esquerda mostra o estado atual, direita
  /// (seta pra baixo) abre as opções de escolha única, com
  /// 'Não adicionado' pra remover da lista/histórico.
  Widget _listStatusButton(ThemeData theme, String label, double radius) {
    return FilledButton.tonalIcon(
      onPressed: null,
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.horizontal(left: Radius.circular(radius)),
        ),
        disabledBackgroundColor: theme.colorScheme.secondaryContainer,
        disabledForegroundColor: theme.colorScheme.onSecondaryContainer,
      ),
      icon: _busyList
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.bookmark_outline, size: 18),
      label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
  }

  Widget _listSplitButton(BuildContext context, {bool fullWidth = false}) {
    final theme = Theme.of(context);
    final label = _listStatus == null
        ? 'Não adicionado'
        : _listLabel(_listStatus!);
    final radius = appSettings.geoRadius(20);
    PopupMenuItem<String> item(String value, String text) =>
        PopupMenuItem<String>(
          value: value,
          child: Row(
            children: [
              Icon(
                (_listStatus ?? 'none') == value ? Icons.check : Icons.check,
                size: 18,
                color: (_listStatus ?? 'none') == value
                    ? theme.colorScheme.primary
                    : Colors.transparent,
              ),
              const SizedBox(width: 8),
              Text(text),
            ],
          ),
        );
    // Foco visível na TV: os dois FilledButton internos são
    // desabilitados (só desenho) e cobrem o realce de foco do
    // PopupMenuButton — sem a borda, o controle pousava aqui
    // sem nada acender. O Focus ancestral só observa.
    return Focus(
      canRequestFocus: false,
      onFocusChange: (f) {
        if (mounted && f != _listButtonFocused) {
          setState(() => _listButtonFocused = f);
        }
      },
      child: Stack(
        children: [
          // Recorta o realce do PopupMenuButton no raio da
          // pílula: sem isso a sombra de hover/foco sai quadrada
          // atrás do botão arredondado (Leandro, 18/12/2026).
          ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: PopupMenuButton<String>(
              tooltip: 'Escolher estado da lista',
              enabled: !_busyList,
              onSelected: (v) {
                if (v == 'none') {
                  if (_listStatus != null) _removeFromLibrary();
                } else {
                  _setStatus(v, _listLabel(v));
                }
              },
              itemBuilder: (context) => [
                item('none', 'Não adicionado'),
                const PopupMenuDivider(),
                for (final st in _listOptions) item(st.$1, st.$2),
              ],
              child: Semantics(
                button: true,
                label: 'Minha lista: $label. Abrir opções da lista',
                child: Row(
                  mainAxisSize: fullWidth ? MainAxisSize.max : MainAxisSize.min,
                  children: [
                    // Esquerda: estado atual. Largo igual à
                    // caixa quando fullWidth (celular).
                    if (fullWidth)
                      Expanded(child: _listStatusButton(theme, label, radius))
                    else
                      // Flexible: em coluna estreita (janela PC
                      // pequena/teste 400px) o rótulo encolhe com
                      // reticências em vez de estourar a Row.
                      Flexible(child: _listStatusButton(theme, label, radius)),
                    const SizedBox(width: 2),
                    // Direita: seta pra baixo abre as opções.
                    FilledButton.tonal(
                      onPressed: null,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.horizontal(
                            right: Radius.circular(radius),
                          ),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        disabledBackgroundColor:
                            theme.colorScheme.secondaryContainer,
                        disabledForegroundColor:
                            theme.colorScheme.onSecondaryContainer,
                      ),
                      child: const Icon(Icons.arrow_drop_down),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_listButtonFocused)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  key: const ValueKey('detail-list-split-focus-overlay'),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(radius),
                    // Só clareia (0.1.8), sem borda antiga.
                    color: theme.colorScheme.primary.withValues(alpha: 0.34),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Stepper de episódios pensado pro controle (TV 16:9):
  /// a pílula é dois botões de verdade — − e + focáveis
  /// separadamente (Leandro, 16/12/2026), contagem no meio
  /// sem ser parada de foco. OK num botão aplica na hora
  /// (a fila local segura se o Simkl estiver fora), sem
  /// campo de texto nem etapa de salvar.
  Widget _tvEpisodeStepper(BuildContext context, int watched, int total) {
    final theme = Theme.of(context);

    Widget stepButton({
      required Key key,
      required IconData icon,
      required String tooltip,
      required bool enabled,
      required VoidCallback onPressed,
    }) {
      return IconButton(
        key: key,
        tooltip: tooltip,
        onPressed: enabled ? onPressed : null,
        icon: Icon(icon),
        style: IconButton.styleFrom(
          minimumSize: const Size(48, 48),
          foregroundColor: theme.colorScheme.onSurface,
          focusColor: theme.colorScheme.primary.withValues(alpha: 0.28),
          hoverColor: theme.colorScheme.primary.withValues(alpha: 0.14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(appSettings.geoRadius(24)),
          ),
        ),
      );
    }

    return Semantics(
      label: 'Episódios assistidos: $watched de $total',
      child: Container(
        key: const ValueKey('detail-tv-stepper-pill'),
        height: 48,
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(appSettings.geoRadius(24)),
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            stepButton(
              key: const ValueKey('detail-tv-stepper-minus'),
              icon: Icons.remove,
              tooltip: 'Um episódio a menos',
              enabled: !_busyCount && watched > 0,
              onPressed: () => _applyWatchedCount(watched - 1),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 72),
              child: _busyCount
                  ? const Center(
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : Text(
                      total > 0 ? '$watched de $total' : '$watched',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
            stepButton(
              key: const ValueKey('detail-tv-stepper-plus'),
              icon: Icons.add,
              tooltip: 'Um episódio a mais',
              enabled: !_busyCount && (total <= 0 || watched < total),
              onPressed: () => _applyWatchedCount(watched + 1),
            ),
          ],
        ),
      ),
    );
  }

  /// Card de rastreio dos modos PC/celular. No TV, Minha
  /// lista mora na linha das ações, sem caixa (ver
  /// `_tvTrackingControls`).

  /// Abas dinâmicas da caixa de rastreio: Local sempre,
  /// conectados entram, AniList só anime. Aba sem ponte de
  /// ID mostra o motivo embaixo (título de extensão Stremio
  /// sem ID conhecido fica no Local até parear).
  Widget _trackerTabsRow(BuildContext context) {
    final tabs = _trackerTabs;
    if (tabs.length < 2) return const SizedBox.shrink();
    final reason = cannotTrackReason(_tab, _item);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final tab in tabs)
              ChoiceChip(
                key: ValueKey('tracker-tab-${tab.name}'),
                label: Text(tab.label),
                selected: _tab == tab,
                onSelected: (_) => setState(() => _trackerTab = tab),
              ),
          ],
        ),
        if (reason != null) ...[
          const SizedBox(height: 6),
          Text(
            reason,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: 10),
      ],
    );
  }

  Widget _trackingCard(BuildContext context, {bool fullWidth = false}) {
    final theme = Theme.of(context);
    final regular = _regularEpisodes;
    final total = regular.isNotEmpty ? regular.length : (_item.epCount ?? 0);
    final watched = _isSeries ? _watchedRegularCount() : 0;
    if (_countController.text.isEmpty && _isSeries) {
      _countController.text = '$watched';
    }

    // Respiro padronizado (grade 4/8): sem gap, "de 10" colava
    // no Salvar e série de 3 dígitos colidia (Leandro,
    // 18/12/2026). Campo cresce com os dígitos do total.
    final stepper = <Widget>[
      const Text('Episódios:', style: TextStyle(fontSize: 13)),
      const SizedBox(width: 8),
      IconButton(
        tooltip: 'Um a menos',
        visualDensity: VisualDensity.compact,
        onPressed: _busyCount || watched <= 0
            ? null
            : () => _applyWatchedCount(watched - 1),
        icon: const Icon(Icons.remove_circle_outline),
      ),
      const SizedBox(width: 4),
      SizedBox(
        width: total >= 100 ? 68 : 56,
        child: TvTextField(
          controller: _countController,
          focusNode: _countFocusNode,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          decoration: const InputDecoration(isDense: true),
          // Salvamento automático (Leandro, 19/12/2026): sem
          // botão Salvar — digitar e parar salva sozinho.
          onChanged: (v) {
            _countDebounce?.cancel();
            _countDebounce = Timer(const Duration(milliseconds: 700), () {
              final n = int.tryParse(v.trim());
              if (n != null && mounted) _applyWatchedCount(n);
            });
          },
          onSubmitted: (v) {
            _countDebounce?.cancel();
            final n = int.tryParse(v.trim());
            if (n != null) _applyWatchedCount(n);
          },
        ),
      ),
      const SizedBox(width: 4),
      IconButton(
        tooltip: 'Um a mais',
        visualDensity: VisualDensity.compact,
        onPressed: _busyCount || (total > 0 && watched >= total)
            ? null
            : () => _applyWatchedCount(watched + 1),
        icon: const Icon(Icons.add_circle_outline),
      ),
      if (total > 0) ...[
        const SizedBox(width: 8),
        Text('de $total'),
        const SizedBox(width: 12),
      ],
      const SizedBox(width: 4),
      _ratingStar(context),
    ];

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: fullWidth
              ? CrossAxisAlignment.stretch
              : CrossAxisAlignment.start,
          children: [
            _trackerTabsRow(context),
            if (!fullWidth)
              LayoutBuilder(
                builder: (context, c) {
                  final split = _listSplitButton(context);
                  if (!_isSeries) {
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        split,
                        const SizedBox(width: 4),
                        _ratingStar(context),
                      ],
                    );
                  }
                  if (c.maxWidth < 430) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        split,
                        const SizedBox(height: 8),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(children: [for (final w in stepper) w]),
                        ),
                      ],
                    );
                  }
                  return FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [split, const SizedBox(width: 12), ...stepper],
                    ),
                  );
                },
              )
            else ...[
              // Status sozinho na linha de cima, largo igual à
              // caixa; episódios + nota embaixo (Leandro,
              // 20/12/2026, celular). Tags/gênero não mudam.
              SizedBox(
                width: double.infinity,
                child: _listSplitButton(context, fullWidth: true),
              ),
              const SizedBox(height: 8),
              if (_isSeries)
                Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(children: [for (final w in stepper) w]),
                      ),
                    ),
                  ],
                )
              else
                Align(
                  alignment: Alignment.centerLeft,
                  child: _ratingStar(context),
                ),
            ],
            if (_isSeries && total > 0) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: (watched / total).clamp(0.0, 1.0),
                minHeight: 4,
                borderRadius: BorderRadius.circular(appSettings.geoRadius(3)),
              ),
            ],
            if (!_loggedIn) ...[
              const SizedBox(height: 8),
              Text(
                'Salvo neste aparelho. Conecte ao Simkl para '
                'salvar na nuvem e sincronizar entre aparelhos.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: simklAuth.busy ? null : () => loginSimkl(context),
                  icon: const Icon(Icons.key_outlined, size: 16),
                  label: Text(simklAuth.busy ? 'Abrindo…' : 'Entrar no Simkl'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // --- Seções do Simkl (tudo que a API entrega) ---

  String _fmtRuntime(int min) =>
      min >= 60 ? '${min ~/ 60}h ${min % 60}min' : '$min min';

  String _fmtCount(int n) {
    if (n >= 1000000) {
      return '${(n / 1000000).toStringAsFixed(1).replaceAll('.', ',')} mi';
    }
    if (n >= 1000) {
      return '${(n / 1000).toStringAsFixed(1).replaceAll('.', ',')} mil';
    }
    return '$n';
  }

  String _fmtMoney(int n) => 'US\$ ${_fmtCount(n)}';

  String _fmtDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  String _countryName(String? code) => switch (code?.toUpperCase()) {
    'US' => 'Estados Unidos',
    'JP' => 'Japão',
    'BR' => 'Brasil',
    'GB' => 'Reino Unido',
    'KR' => 'Coreia do Sul',
    'CN' => 'China',
    'TW' => 'Taiwan',
    'HK' => 'Hong Kong',
    'FR' => 'França',
    'DE' => 'Alemanha',
    'ES' => 'Espanha',
    'IT' => 'Itália',
    'CA' => 'Canadá',
    'AU' => 'Austrália',
    'IN' => 'Índia',
    'MX' => 'México',
    final c => c ?? '',
  };

  String _languageName(String? code) => switch (code?.toLowerCase()) {
    'en' => 'Inglês',
    'ja' => 'Japonês',
    'pt' => 'Português',
    'ko' => 'Coreano',
    'zh' => 'Chinês',
    'es' => 'Espanhol',
    'fr' => 'Francês',
    'de' => 'Alemão',
    'it' => 'Italiano',
    'hi' => 'Hindi',
    final c => c?.toUpperCase() ?? '',
  };

  String _weekdayPt(String? day) => switch (day) {
    'Monday' => 'segunda-feira',
    'Tuesday' => 'terça-feira',
    'Wednesday' => 'quarta-feira',
    'Thursday' => 'quinta-feira',
    'Friday' => 'sexta-feira',
    'Saturday' => 'sábado',
    'Sunday' => 'domingo',
    final d => d ?? '',
  };

  Widget _sectionTitle(BuildContext context, String title) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 12),
    child: Text(
      title,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
    ),
  );

  /// Linhas da seção Informações (painel lateral TV e seção
  /// de baixo usam as mesmas, sem duplicar regra).
  List<(String, String)> _infoRows() {
    final item = _item;
    final brDates = item.releaseDates.where((d) => d.country == 'BR').toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    return [
      if (item.enTitle != null && item.enTitle != item.title)
        ('Título em inglês', item.enTitle!),
      if (item.runtime != null)
        (
          _isSeries ? 'Duração por episódio' : 'Duração',
          _fmtRuntime(item.runtime!),
        ),
      if (item.certification != null)
        ('Classificação etária', item.certification!),
      if (item.country != null) ('País', _countryName(item.country)),
      if (item.originalLanguage != null)
        ('Idioma original', _languageName(item.originalLanguage)),
      if (_statusLabel.isNotEmpty) ('Status', _statusLabel),
      if (item.statusAdditional != null)
        ('Status adicional', item.statusAdditional!),
      if (item.yearStartEnd != null) ('Anos', item.yearStartEnd!),
      if (item.seasonNameYear != null) ('Temporada', item.seasonNameYear!),
      if (item.firstAired != null) ('Estreia', _fmtDate(item.firstAired!)),
      if (item.lastAired != null)
        ('Último episódio', _fmtDate(item.lastAired!)),
      if (item.released != null) ('Lançamento', _fmtDate(item.released!)),
      for (final d in brDates) ('Brasil · ${d.typeLabel}', _fmtDate(d.date)),
      if (item.airsDay != null)
        (
          'Exibição',
          '${_weekdayPt(item.airsDay)}'
              '${item.airsTime != null ? ' às ${item.airsTime}' : ''}'
              '${item.airsTimezone != null ? ' (${item.airsTimezone})' : ''}',
        ),
      if (item.budget != null) ('Orçamento', _fmtMoney(item.budget!)),
      if (item.revenue != null) ('Bilheteria', _fmtMoney(item.revenue!)),
    ];
  }

  bool get _hasTvPanelData =>
      _item.ratings.isNotEmpty ||
      _item.usersStats.isNotEmpty ||
      _item.rank != null ||
      _infoRows().isNotEmpty;

  Widget _panelRow(BuildContext context, String label, String value) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 116,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodyMedium,
              softWrap: true,
            ),
          ),
        ],
      ),
    );
  }

  /// Caixa de notas/comunidade + informações do Detalhe TV:
  /// mora na coluna da direita abaixo do elenco (Leandro,
  /// 16/12/2026; o layout da caixa ele aprovou). SEM parada de
  /// foco: é só leitura, o direcional pula direto pros
  /// elementos clicáveis (títulos alternativos, relacionados).
  Widget _tvInfoPanel(BuildContext context) {
    final item = _item;
    final theme = Theme.of(context);
    const ratingLabels = {
      'simkl': 'Simkl',
      'imdb': 'IMDb',
      'mal': 'MyAnimeList',
    };
    const statLabels = {
      'watching': 'Assistindo',
      'plan_to_watch': 'Querem assistir',
      'completed': 'Assistiram',
      'hold': 'Em pausa',
      'dropped': 'Abandonaram',
      'total': 'Total no Simkl',
    };
    final info = _infoRows();
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(appSettings.geoRadius(16)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (item.ratings.isNotEmpty ||
              item.usersStats.isNotEmpty ||
              item.rank != null) ...[
            _sectionTitle(context, 'Notas e comunidade'),
            for (final e in item.ratings.entries)
              _panelRow(
                context,
                ratingLabels[e.key] ?? e.key.toUpperCase(),
                '★ ${e.value.rating.toStringAsFixed(1)}'
                '${e.value.votes != null ? ' · ${_fmtCount(e.value.votes!)} votos' : ''}',
              ),
            if (item.rank != null)
              _panelRow(context, 'Rank Simkl', '#${item.rank}'),
            if (item.droprate != null)
              _panelRow(context, 'Taxa de abandono', item.droprate!),
            for (final e in statLabels.entries)
              if (item.usersStats[e.key] != null)
                _panelRow(context, e.value, _fmtCount(item.usersStats[e.key]!)),
          ],
          if (info.isNotEmpty) ...[
            _sectionTitle(context, 'Informações'),
            for (final row in info) _panelRow(context, row.$1, row.$2),
          ],
        ],
      ),
    );
  }

  /// Abaixo do elenco no modo TV (Leandro, 16/12/2026):
  /// relacionados/recomendados/similares primeiro, na coluna
  /// da esquerda; notas/comunidade/informações e os extras do
  /// TMDB (onde assistir, criação, palavras-chave) na coluna
  /// da direita. Empilhado segue a mesma ordem — o importante
  /// (relacionados) nunca fica atrás da informação nem some:
  /// carregando/falha do detalhe viram aviso com tentar de novo.
  Widget _tvBelowCast(BuildContext context) {
    final related = _simklSections(context, relatedOnly: true);
    final tmdb = _tmdbBottomSection(context);
    final infoWidgets = _simklSections(
      context,
      infoOnly: true,
      suppressPanelData: true,
    );
    // Títulos alternativos + Mais do TMDB saem da coluna
    // direita longa e vão pra baixo, largura cheia, em linhas
    // horizontais (Leandro, 18/12/2026): a coluna só com o
    // painel de informações, sem buraco à esquerda. Ordem
    // econômica pro controle: relacionados/similares, painel
    // ao lado, depois as linhas de chips descendo.
    final belowRows = <Widget>[
      if (infoWidgets.isNotEmpty) ...infoWidgets,
      ...tmdb,
    ];
    final panel = _hasTvPanelData ? _tvInfoPanel(context) : null;
    if (related.isEmpty && panel == null && belowRows.isEmpty) {
      return const SizedBox.shrink();
    }
    if (_tvInfoColumns && related.isNotEmpty && panel != null) {
      final width = MediaQuery.sizeOf(context).width;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: related,
                ),
              ),
              const SizedBox(width: 24),
              SizedBox(width: width >= 1600 ? 400 : 344, child: panel),
            ],
          ),
          if (belowRows.isNotEmpty) _belowRowsTraversal(belowRows),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ...related,
        if (panel != null) ...[const SizedBox(height: 16), panel],
        if (belowRows.isNotEmpty) _belowRowsTraversal(belowRows),
      ],
    );
  }

  Widget _belowRowsTraversal(List<Widget> belowRows) {
    return TvRowTraversal(
      onExitUp: (fromX) {
        for (final section in _belowSections.reversed) {
          if (_focusSectionRow(section, fromX)) return true;
        }
        return false;
      },
      child: Column(
        key: _belowRowsKey,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: belowRows,
      ),
    );
  }

  List<Widget> _simklSections(
    BuildContext context, {
    bool infoOnly = false,
    bool relatedOnly = false,
    bool suppressPanelData = false,
  }) {
    final item = _item;
    final theme = Theme.of(context);
    final out = <Widget>[];
    // Seção só de informação NÃO é parada de foco (Leandro,
    // 16/12/2026): notas/informações/onde assistir são leitura;
    // o controle vai direto pros clicáveis.
    void addSection(String label, List<Widget> widgets) {
      out.addAll(widgets);
    }

    // Notas com votos + rank/abandono + estatísticas da comunidade.
    if (!relatedOnly &&
        !suppressPanelData &&
        (item.ratings.isNotEmpty ||
            item.usersStats.isNotEmpty ||
            item.rank != null)) {
      final notas = <Widget>[_sectionTitle(context, 'Notas e comunidade')];
      const labels = {'simkl': 'Simkl', 'imdb': 'IMDb', 'mal': 'MyAnimeList'};
      notas.add(
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final e in item.ratings.entries)
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        labels[e.key] ?? e.key.toUpperCase(),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        '★ ${e.value.rating.toStringAsFixed(1)}',
                        style: theme.textTheme.titleLarge,
                      ),
                      if (e.value.votes != null)
                        Text(
                          '${_fmtCount(e.value.votes!)} votos',
                          style: theme.textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
              ),
            if (item.rank != null)
              _statBox(context, 'Rank Simkl', '#${item.rank}'),
            if (item.droprate != null)
              _statBox(context, 'Taxa de abandono', item.droprate!),
          ],
        ),
      );
      if (item.usersStats.isNotEmpty) {
        const statLabels = {
          'watching': 'Assistindo',
          'plan_to_watch': 'Querem assistir',
          'completed': 'Assistiram',
          'hold': 'Em pausa',
          'dropped': 'Abandonaram',
          'total': 'Total no Simkl',
        };
        notas.add(const SizedBox(height: 12));
        notas.add(
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final e in statLabels.entries)
                if (item.usersStats[e.key] != null)
                  _statBox(
                    context,
                    e.value,
                    _fmtCount(item.usersStats[e.key]!),
                  ),
            ],
          ),
        );
      }
      addSection('Notas e comunidade', notas);
    }

    // Informações completas.
    final brDates = item.releaseDates.where((d) => d.country == 'BR').toList();
    final info = (relatedOnly || suppressPanelData)
        ? const <(String, String)>[]
        : _infoRows();
    if (!relatedOnly &&
        (info.isNotEmpty ||
            item.altTitles.isNotEmpty ||
            item.releaseDates.length > brDates.length)) {
      final infoSection = <Widget>[
        if (!suppressPanelData) _sectionTitle(context, 'Informações'),
      ];
      if (info.isNotEmpty) {
        infoSection.add(
          Column(
            children: [
              for (final row in info)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: MediaQuery.sizeOf(context).width >= 720
                            ? 200
                            : 140,
                        child: Text(
                          row.$1,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(row.$2, style: theme.textTheme.bodyMedium),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      }
      addSection('Informações', infoSection);
      if (item.altTitles.isNotEmpty) {
        out.add(const SizedBox(height: 12));
        out.add(
          Text('Títulos alternativos', style: theme.textTheme.titleSmall),
        );
        out.add(const SizedBox(height: 8));
        out.add(
          _CollapsibleChips(
            estimatedChipWidth: 260,
            chips: [
              for (final t in item.altTitles)
                // Clicável: busca pelo título alternativo como ele
                // é (romaji, original, outro idioma) — Simkl e TMDB
                // casam busca por título alternativo, então dá pra
                // achar a obra pelo nome em outro idioma.
                ActionChip(
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  avatar: const Icon(Icons.search, size: 14),
                  label: Text(
                    t.type == null ? t.name : '${t.name} (${t.type})',
                    style: const TextStyle(fontSize: 12),
                  ),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => Navigator.of(context).push(
                    fadeSlideRoute(
                      builder: (_) => DiscoverPage(initialQuery: t.name),
                    ),
                  ),
                ),
            ],
          ),
        );
      }
      if (item.releaseDates.length > brDates.length) {
        final all = [...item.releaseDates]
          ..sort((a, b) => a.date.compareTo(b.date));
        out.add(
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(
              'Datas de lançamento por região (${all.length})',
              style: theme.textTheme.titleSmall,
            ),
            children: [
              for (final d in all)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text('${_countryName(d.country)} · ${d.typeLabel}'),
                  trailing: Text(_fmtDate(d.date)),
                ),
            ],
          ),
        );
      }
    }

    // Relacionados ainda não vieram: carregando ou falha do
    // detalhe completo avisa em vez de a seção sumir em
    // silêncio (parecia removida no modo TV).
    if (!infoOnly &&
        item.relations.isEmpty &&
        item.recommendations.isEmpty &&
        item.similar.isEmpty &&
        _tmdbRecommendations.isEmpty &&
        _tmdbSimilar.isEmpty &&
        (_loading || _detailFailed)) {
      out.add(_sectionTitle(context, 'Relacionados e similares'));
      if (_loading) {
        out.add(
          const Row(
            children: [
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              SizedBox(width: 12),
              Text('Carregando do Simkl…'),
            ],
          ),
        );
      } else {
        out.add(
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'Não deu para carregar agora (Simkl indisponível '
                'ou cota do dia).',
              ),
              FilledButton.tonalIcon(
                onPressed: _loadDetail,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Tentar de novo'),
              ),
            ],
          ),
        );
      }
    }

    // Relacionados / recomendados / similares.
    if (!infoOnly && item.relations.isNotEmpty) {
      out.add(_sectionTitle(context, 'Relacionados'));
      out.add(
        _relatedCarousel(context, item.relations, section: 'relacionados'),
      );
    }
    final mergedRecs = mergeRelatedTitles(
      item.recommendations,
      _tmdbRecommendations,
      item,
    );
    if (!infoOnly && mergedRecs.isNotEmpty) {
      out.add(_sectionTitle(context, 'Recomendados pela comunidade'));
      out.add(_relatedCarousel(context, mergedRecs, section: 'recomendados'));
    }
    final mergedSimilar = mergeRelatedTitles(item.similar, _tmdbSimilar, item);
    if (!infoOnly && mergedSimilar.isNotEmpty) {
      out.add(_sectionTitle(context, 'Similares'));
      out.add(_relatedCarousel(context, mergedSimilar, section: 'similares'));
    }
    return out;
  }

  Widget _statBox(BuildContext context, String label, String value) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            Text(value, style: theme.textTheme.titleLarge),
          ],
        ),
      ),
    );
  }

  String _relationLabel(String? type) => switch (type) {
    'sequel' => 'Continuação',
    'prequel' => 'Anterior',
    'summary' => 'Resumo',
    'side_story' => 'História paralela',
    'spin_off' => 'Spin-off',
    'alternative_version' => 'Versão alternativa',
    'alternative_setting' => 'Cenário alternativo',
    'parent_story' => 'História principal',
    'full_story' => 'História completa',
    'character' => 'Personagem',
    'other' => 'Relacionado',
    final t => t ?? '',
  };

  Widget _relatedCarousel(
    BuildContext context,
    List<MediaItem> items, {
    required String section,
  }) {
    final nodes = _nodesFor(section, items.length);
    return TvRowTraversal(
      // Linha por linha entre seções: ↓ de Relacionados vai
      // pra Recomendados, depois Similares, depois primeira
      // linha de chips (títulos alternativos) — nunca pula
      // pra TV/emissora pela coluna. ↑ o caminho inverso.
      onExitDown: (fromX) =>
          _focusNeighborSection(section, fromX, down: true) ||
          _focusBelowFirstRow(fromX),
      onExitUp: (fromX) => _focusNeighborSection(section, fromX, down: false),
      child: ArrowCarousel(
        height: 262,
        child: (controller) => ListView.separated(
          controller: controller,
          scrollDirection: Axis.horizontal,
          // Respiro nas pontas: primeiro card não nasce cortado
          // na borda nem o foco encosta no limite da lista.
          padding: const EdgeInsets.symmetric(horizontal: 4),
          itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(width: 12),
          itemBuilder: (context, i) {
            final m = items[i];
            return CarouselEndStop(
              isFirst: i == 0,
              isLast: i == items.length - 1,
              child: TvFocusFrame(
                radius: 12,
                child: InkWell(
                  key: ValueKey('detail-$section-$i'),
                  focusColor: Colors.transparent,
                  hoverColor: Theme.of(context).colorScheme.primary
                      .withValues(alpha: 0.12),
                  focusNode: nodes[i],
                  borderRadius: BorderRadius.circular(
                    appSettings.geoRadius(12),
                  ),
                  onLongPress: () => showMediaOptionsMenu(
                    context,
                    m,
                    anchor: anchorRectOf(context),
                  ),
                  onSecondaryTapDown: (d) => showMediaOptionsMenu(
                    context,
                    m,
                    anchorPoint: d.globalPosition,
                  ),
                  onTap: () => Navigator.of(
                    context,
                  ).push(fadeSlideRoute(builder: (_) => DetailPage(item: m))),
                  // Cartão com fundo/borda no mesmo raio da
                  // moldura: anel cola no cartão inteiro, capa
                  // não vaza nos cantos.
                  child: Container(
                    width: 132,
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerLow
                          .withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(
                        appSettings.geoRadius(12),
                      ),
                      border: Border.all(
                        color: Theme.of(context).colorScheme.outlineVariant
                            .withValues(alpha: 0.45),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(
                            appSettings.geoRadius(10),
                          ),
                          child: Container(
                            width: 120,
                            height: 180,
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest,
                            child: m.posterUrl == null
                                ? const Center(
                                    child: Icon(Icons.movie_outlined, size: 36),
                                  )
                                : Image.network(
                                    m.posterUrl!,
                                    fit: BoxFit.cover,
                                    cacheWidth: 240,
                                    errorBuilder: (_, _, _) => const Center(
                                      child: Icon(
                                        Icons.movie_outlined,
                                        size: 36,
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          displayTitleOf(m),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          [
                            if (m.year != null) '${m.year}',
                            if (m.relationType != null)
                              _relationLabel(m.relationType),
                            if (m.usersPercent != null)
                              '${m.usersPercent} recomendam',
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  // --- TMDB embaixo: só o que o Simkl não entrega ---

  List<Widget> _tmdbBottomSection(BuildContext context) {
    final ex = _extras;
    final networks = <String>{
      if (_item.network != null) _item.network!,
      ...?ex?.networks,
    };
    if ((!tmdbFeaturesNotifier.value.extras ||
            ex == null ||
            !ex.hasBottomExtras) &&
        networks.isEmpty &&
        _item.studios.isEmpty &&
        _item.director == null) {
      return const [];
    }
    final theme = Theme.of(context);
    final out = <Widget>[];
    final infoOnly = <Widget>[_sectionTitle(context, 'Mais do TMDB')];
    if (ex?.tagline != null) {
      infoOnly.add(
        Text(
          '“${ex!.tagline}”',
          style: theme.textTheme.bodyLarge?.copyWith(
            fontStyle: FontStyle.italic,
          ),
        ),
      );
      infoOnly.add(const SizedBox(height: 12));
    }
    final providerNames = {
      for (final p in ex?.providersBr ?? const <WatchProviderInfo>[])
        p.name.toLowerCase(),
    };
    final extraNetworks = [
      for (final n in networks)
        if (!providerNames.contains(n.toLowerCase())) n,
    ];
    if ((ex?.providersBr.isNotEmpty ?? false) || extraNetworks.isNotEmpty) {
      infoOnly.add(Text('Onde assistir', style: theme.textTheme.titleSmall));
      infoOnly.add(const SizedBox(height: 8));
      for (final kind in const ['flatrate', 'free', 'ads', 'rent', 'buy']) {
        final list = (ex?.providersBr ?? const <WatchProviderInfo>[])
            .where((p) => p.kind == kind)
            .toList();
        if (list.isEmpty) continue;
        infoOnly.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _CollapsibleChips(
              estimatedChipWidth: 170,
              chips: [
                SizedBox(
                  width: 140,
                  child: Text(
                    list.first.kindLabel,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                for (final p in list)
                  ActionChip(
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    avatar: p.logoUrl == null
                        ? null
                        : SmartLogo(
                            url: p.logoUrl,
                            width: 24,
                            height: 24,
                            radius: 12,
                            padding: 2,
                            fallback: const Icon(Icons.tv_outlined, size: 14),
                          ),
                    label: Text(p.name, style: const TextStyle(fontSize: 12)),
                    visualDensity: VisualDensity.compact,
                    onPressed: p.providerId == null
                        ? null
                        : () => Navigator.of(context).push(
                            fadeSlideRoute(
                              builder: (_) => ProviderPage(provider: p),
                            ),
                          ),
                  ),
              ],
            ),
          ),
        );
      }
    }
    if (extraNetworks.isNotEmpty) {
      infoOnly.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _CollapsibleChips(
            estimatedChipWidth: 170,
            chips: [
              SizedBox(
                width: 140,
                child: Text(
                  'TV / emissora',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              for (final n in extraNetworks)
                ActionChip(
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  key: ValueKey('where-network-$n'),
                  avatar: const Icon(Icons.tv, size: 14),
                  label: Text(n, style: const TextStyle(fontSize: 12)),
                  visualDensity: VisualDensity.compact,
                  onPressed: () =>
                      _openRef('networks', _refNamed(ex?.networkRefs, n), n),
                ),
            ],
          ),
        ),
      );
    }
    if (_item.studios.isNotEmpty || _item.director != null) {
      infoOnly.add(const SizedBox(height: 8));
      infoOnly.add(
        _CollapsibleChips(
          estimatedChipWidth: 200,
          chips: [
            for (final st in _item.studios)
              ActionChip(
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                avatar: const Icon(Icons.business_outlined, size: 14),
                label: Text(st, style: const TextStyle(fontSize: 12)),
                visualDensity: VisualDensity.compact,
                onPressed: () =>
                    _openRef('companies', _refNamed(ex?.companyRefs, st), st),
              ),
            if (_item.director != null)
              ActionChip(
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                avatar: const Icon(Icons.movie_outlined, size: 14),
                label: Text(
                  _item.director!,
                  style: const TextStyle(fontSize: 12),
                ),
                visualDensity: VisualDensity.compact,
                onPressed: () => _openPerson(
                  _item.director!,
                  _refNamed(ex?.directorRefs, _item.director!),
                ),
              ),
          ],
        ),
      );
    }
    out.addAll(infoOnly);
    if (ex != null && ex.creators.isNotEmpty) {
      out.add(const SizedBox(height: 8));
      out.add(Text('Criação', style: theme.textTheme.titleSmall));
      out.add(const SizedBox(height: 8));
      out.add(
        _CollapsibleChips(
          estimatedChipWidth: 190,
          chips: [
            for (final c in ex.creators)
              ActionChip(
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                avatar: const Icon(Icons.person_outline, size: 14),
                label: Text(c, style: const TextStyle(fontSize: 12)),
                visualDensity: VisualDensity.compact,
                onPressed: () => _openPerson(c, _refNamed(ex.creatorRefs, c)),
              ),
          ],
        ),
      );
    }
    if (ex != null && ex.collection != null) {
      out.add(const SizedBox(height: 12));
      out.add(
        Row(
          children: [
            Text('Coleção: ', style: theme.textTheme.titleSmall),
            TvFocusFrame(
              radius: appSettings.geometry.radii.chip,
              child: ActionChip(
                avatar: const Icon(
                  Icons.collections_bookmark_outlined,
                  size: 14,
                ),
                label: Text(
                  ex.collection!,
                  style: const TextStyle(fontSize: 12),
                ),
                visualDensity: VisualDensity.compact,
                onPressed: () =>
                    _openRef('collections', ex.collectionRef, ex.collection!),
              ),
            ),
          ],
        ),
      );
    }
    if (ex != null && ex.keywords.isNotEmpty) {
      out.add(const SizedBox(height: 12));
      out.add(Text('Palavras-chave', style: theme.textTheme.titleSmall));
      out.add(const SizedBox(height: 8));
      out.add(
        _CollapsibleChips(
          estimatedChipWidth: 150,
          chips: [
            for (final k in ex.keywords)
              ActionChip(
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                label: Text(k, style: const TextStyle(fontSize: 12)),
                visualDensity: VisualDensity.compact,
                onPressed: () =>
                    _openRef('keywords', _refNamed(ex.keywordRefs, k), k),
              ),
          ],
        ),
      );
    }
    return out;
  }

  /// Elenco, sobre o fundo do tema.
  Widget _castSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Elenco',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 12),
        ArrowCarousel(
          height: MediaQuery.sizeOf(context).width >= 1200 ? 196 : 148,
          child: (controller) => ListView.separated(
            controller: controller,
            scrollDirection: Axis.horizontal,
            itemCount: _extras!.cast.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, i) {
              final c = _extras!.cast[i];
              return CarouselEndStop(
                isFirst: i == 0,
                isLast: i == _extras!.cast.length - 1,
                child: TvFocusFrame(
                  radius: 12,
                  child: InkWell(
                    focusColor: Colors.transparent,
                    hoverColor: Theme.of(context).colorScheme.primary
                        .withValues(alpha: 0.12),
                    onTap: () => Navigator.of(context).push(
                      fadeSlideRoute(builder: (_) => PersonPage(member: c)),
                    ),
                    borderRadius: BorderRadius.circular(
                      appSettings.geoRadius(12),
                    ),
                    child: Container(
                      width: MediaQuery.sizeOf(context).width >= 1200
                          ? 124
                          : 96,
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surfaceContainerLow
                            .withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(
                          appSettings.geoRadius(12),
                        ),
                        border: Border.all(
                          color: Theme.of(context).colorScheme.outlineVariant
                              .withValues(alpha: 0.45),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(
                              appSettings.geoRadius(8),
                            ),
                            child: Container(
                              width: MediaQuery.sizeOf(context).width >= 1200
                                  ? 112
                                  : 84,
                              height: MediaQuery.sizeOf(context).width >= 1200
                                  ? 112
                                  : 84,
                              color: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest,
                              child: c.photoUrl == null
                                  ? const Center(
                                      child: Icon(
                                        Icons.person_outline,
                                        size: 36,
                                      ),
                                    )
                                  : Image.network(
                                      c.photoUrl!,
                                      fit: BoxFit.cover,
                                      cacheWidth: 185,
                                      errorBuilder: (_, _, _) => const Center(
                                        child: Icon(
                                          Icons.person_outline,
                                          size: 36,
                                        ),
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            c.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12),
                          ),
                          if (c.character != null)
                            Text(
                              c.character!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: Theme.of(context).colorScheme.onSurface
                                    .withValues(alpha: 0.62),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Color bgOf(BuildContext context) => Theme.of(context).scaffoldBackgroundColor;

  String _listLabel(String s) => switch (s) {
    'plantowatch' => 'Quero assistir',
    'watching' => 'Assistindo',
    'completed' => 'Assistido',
    'hold' => 'Em pausa',
    'dropped' => 'Abandonado',
    _ => s,
  };

  /// Episódios somente em carrossel horizontal de cards maiores,
  /// com seletor de temporada (decisão do Leandro testando).
  bool _pcEpisodeColumn(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= 900 &&
      switch (appSettings.effectiveLayout) {
        LayoutMode.pc => true,
        LayoutMode.phone || LayoutMode.tv => false,
        LayoutMode.auto =>
          Platform.isLinux || Platform.isWindows || Platform.isMacOS,
      };

  List<Widget> _episodeSection(BuildContext context) {
    if (_loadingEps) {
      return const [
        Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (_epsError != null) {
      return [
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Text(
            _epsError!,
            style: const TextStyle(color: Colors.redAccent),
          ),
        ),
      ];
    }
    if (_episodes.isEmpty) return const [];
    final groups = episodeSeasonGroups(_episodes);
    final selected = groups.containsKey(_season) ? _season! : groups.keys.first;
    final eps = groups[selected]!;
    final watchedCount = _episodes
        .where((e) => _watched.contains(e.key))
        .length;
    final wide = switch (appSettings.effectiveLayout) {
      LayoutMode.pc || LayoutMode.tv => true,
      LayoutMode.phone => false,
      LayoutMode.auto => MediaQuery.sizeOf(context).width >= 720,
    };
    final cardW = wide ? 280.0 : 200.0;
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(0, 24, 0, 8),
        child: Text(
          _loggedIn
              ? 'Episódios · $watchedCount de ${_episodes.length} assistidos'
              : 'Episódios',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      if (groups.length > 1)
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.zero,
            children: [
              for (final (i, name) in groups.keys.indexed)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: CarouselEndStop(
                    isFirst: i == 0,
                    isLast: i == groups.length - 1,
                    child: ChoiceChip(
                      label: Text(name, style: const TextStyle(fontSize: 12)),
                      visualDensity: VisualDensity.compact,
                      selected: name == selected,
                      onSelected: (_) => setState(() => _season = name),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ArrowCarousel(
        height: cardW * 9 / 16 + 86,
        child: (controller) => ListView.separated(
          controller: controller,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(0, 10, 0, 4),
          itemCount: eps.length,
          separatorBuilder: (_, _) => const SizedBox(width: 12),
          itemBuilder: (context, i) => CarouselEndStop(
            isFirst: i == 0,
            isLast: i == eps.length - 1,
            child: _episodeCard(context, eps[i], cardW),
          ),
        ),
      ),
    ];
  }

  Widget _episodeCard(BuildContext context, EpisodeItem ep, double cardW) {
    final watched = _watched.contains(ep.key);
    final busy = _busyEps.contains(ep.key);
    final date = ep.date;
    final enrich = _enrichmentOf(ep);
    final imgUrl = ep.imgUrl ?? enrich?.stillUrl;
    final overview = (ep.description?.trim().isNotEmpty ?? false)
        ? ep.description
        : enrich?.overview;
    final primary = Theme.of(context).colorScheme.primary;
    return Semantics(
      button: true,
      label: 'Episódio ${ep.number}, ver fontes',
      child: InkWell(
        borderRadius: BorderRadius.circular(appSettings.geoRadius(10)),
        focusColor: primary.withValues(alpha: 0.22),
        onTap: ep.aired
            ? () =>
                  !showSourceButtons ||
                      (appSettings.effectiveLayout == LayoutMode.phone &&
                          appSettings.episodeTapOpensMenu)
                  // Popup central no celular (0.1.4, ligável):
                  // assistir/fontes/marcar sem reproduzir direto.
                  ? _episodeMenu(ep)
                  : _showSources(ep)
            : null,
        onLongPress: ep.aired
            ? () => _episodeMenu(ep, anchor: anchorRectOf(context))
            : null,
        onSecondaryTapDown: ep.aired
            ? (d) => _episodeMenu(ep, anchorPoint: d.globalPosition)
            : null,
        child: Container(
          width: cardW,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerLow
                .withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(appSettings.geoRadius(12)),
            border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant
                  .withValues(alpha: 0.45),
            ),
            boxShadow: appSettings.cardShadows && !appSettings.isTvLayout
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.18),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(
                      appSettings.geoRadius(10),
                    ),
                    child: Container(
                      width: cardW,
                      height: cardW * 9 / 16,
                      color: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest,
                      child: imgUrl == null
                          ? Center(
                              child: Text(
                                '${ep.number}',
                                style: TextStyle(color: primary, fontSize: 28),
                              ),
                            )
                          : Image.network(
                              imgUrl,
                              fit: BoxFit.cover,
                              cacheWidth: 420,
                              errorBuilder: (_, _, _) =>
                                  Center(child: Text('${ep.number}')),
                            ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: EpisodeProgressBar(
                      fraction:
                          _episodeFractions[ep.key] ?? (watched ? 1.0 : 0),
                    ),
                  ),
                  Positioned(
                    right: 6,
                    bottom: 6,
                    child: Material(
                      color: Colors.black54,
                      shape: const CircleBorder(),
                      child: busy
                          ? const Padding(
                              padding: EdgeInsets.all(8),
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            )
                          : IconButton(
                              visualDensity: VisualDensity.compact,
                              tooltip: watched
                                  ? 'Desmarcar assistido'
                                  : 'Marcar assistido',
                              icon: Icon(
                                watched
                                    ? Icons.check_circle
                                    : Icons.check_circle_outline,
                                color: watched ? primary : Colors.white,
                              ),
                              onPressed: ep.aired
                                  ? () => _toggleEpisode(ep)
                                  : null,
                            ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '${ep.number}. ${ep.title ?? 'Episódio ${ep.number}'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: watched
                      ? Theme.of(context).colorScheme.onSurface
                            .withValues(alpha: 0.62)
                      : null,
                ),
              ),
              Text(
                [
                  if (!ep.aired) 'Ainda não saiu',
                  if (date != null)
                    '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}',
                  if (ep.runtime != null) '${ep.runtime} min',
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.onSurface
                      .withValues(alpha: 0.62),
                ),
              ),
              if (overview != null && overview.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  cleanSynopsisText(overview),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context).colorScheme.onSurface
                        .withValues(alpha: 0.75),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Episódios no layout TV (decisão do Leandro, 16/12/2026):
/// linha de temporadas (carrossel) + linha de episódios da
/// temporada, logo abaixo da descrição e acima do elenco.
/// Foco só nos episódios — o ícone de assistido é só indicador,
/// nunca parada de foco; segurar OK ou botão de opções abre o
/// menu do episódio (assistir/fontes/marcar/anteriores).
class DetailTvEpisodes extends StatelessWidget {
  const DetailTvEpisodes({
    super.key,
    required this.episodes,
    required this.watched,
    required this.busy,
    required this.loggedIn,
    required this.selectedSeason,
    required this.onSeason,
    required this.autoPlay,
    required this.onTapEpisode,
    required this.onMenuEpisode,
    this.fractions = const {},
    this.enrichment = const {},
  });

  final List<EpisodeItem> episodes;
  final Set<String> watched;
  final Set<String> busy;
  final bool loggedIn;
  final String? selectedSeason;
  final void Function(String season) onSeason;

  /// OK rápido reproduz direto (true) ou abre Fontes (false).
  final bool autoPlay;
  final void Function(EpisodeItem ep, [Offset? point, Rect? anchor])
  onTapEpisode;
  final void Function(EpisodeItem ep, Offset? point, Rect? anchor)
  onMenuEpisode;
  final Map<String, double> fractions;

  /// Foto/sinopse TMDB por temporada|número sobre a lista Simkl.
  final Map<String, TmdbEpisodeInfo> enrichment;

  @override
  Widget build(BuildContext context) {
    final groups = episodeSeasonGroups(episodes);
    if (groups.isEmpty) return const SizedBox.shrink();
    final selected = groups.containsKey(selectedSeason)
        ? selectedSeason!
        : groups.keys.first;
    final eps = groups[selected]!;
    final watchedCount = episodes.where((e) => watched.contains(e.key)).length;
    const cardW = 280.0;
    return Column(
      key: const ValueKey('detail-tv-episodes'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          loggedIn
              ? 'Episódios · $watchedCount de ${episodes.length} assistidos'
              : 'Episódios',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        // Linha de temporadas: sempre visível (pelo menos
        // Temporada 1), carrossel horizontal.
        SizedBox(
          height: 40,
          child: ListView.separated(
            key: const ValueKey('detail-tv-seasons'),
            scrollDirection: Axis.horizontal,
            itemCount: groups.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final name = groups.keys.elementAt(i);
              return Focus(
                canRequestFocus: false,
                onKeyEvent: (node, event) => _stopAtCarouselEnd(
                  event,
                  isFirst: i == 0,
                  isLast: i == groups.length - 1,
                ),
                child: TvFocusFrame(
                  exactRadius: appSettings.geometry.radii.chip,
                  child: ChoiceChip(
                    label: Text(name),
                    selected: name == selected,
                    onSelected: (_) => onSeason(name),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        // Linha de episódios da temporada selecionada.
        SizedBox(
          height: cardW * 9 / 16 + 118,
          child: ListView.separated(
            key: const ValueKey('detail-tv-episode-row'),
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(vertical: 4),
            itemCount: eps.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, i) =>
                _card(context, eps[i], cardW, i, eps.length),
          ),
        ),
      ],
    );
  }

  Widget _card(
    BuildContext context,
    EpisodeItem ep,
    double cardW,
    int index,
    int count,
  ) {
    final isWatched = watched.contains(ep.key);
    final isBusy = busy.contains(ep.key);
    final primary = Theme.of(context).colorScheme.primary;
    final date = ep.date;
    final enrich = enrichment['${ep.season ?? 1}|${ep.number}'];
    final imgUrl = ep.imgUrl ?? enrich?.stillUrl;
    final overview = (ep.description?.trim().isNotEmpty ?? false)
        ? ep.description
        : enrich?.overview;
    return _TvEpisodeFocus(
      key: ValueKey('tv-episode-${ep.key}'),
      isFirst: index == 0,
      isLast: index == count - 1,
      onTap: ep.aired
          ? () => onTapEpisode(ep, null, anchorRectOf(context))
          : null,
      onMenu: () => onMenuEpisode(ep, null, anchorRectOf(context)),
      child: Semantics(
        button: true,
        label:
            'Episódio ${ep.number}'
            '${isWatched ? ', assistido' : ''}. '
            '${autoPlay ? 'OK reproduz direto' : 'OK abre as fontes'}; '
            'segurar OK abre o menu.',
        child: InkWell(
          // Foco é do _TvEpisodeFocus: uma parada só por episódio.
          canRequestFocus: false,
          borderRadius: BorderRadius.circular(appSettings.geoRadius(10)),
          onTap: ep.aired
              ? () => onTapEpisode(ep, null, anchorRectOf(context))
              : null,
          onLongPress: () => onMenuEpisode(ep, null, anchorRectOf(context)),
          onSecondaryTapDown: (d) => onMenuEpisode(ep, d.globalPosition, null),
          child: SizedBox(
            width: cardW,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(
                        appSettings.geoRadius(10),
                      ),
                      child: Container(
                        width: cardW,
                        height: cardW * 9 / 16,
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        child: imgUrl == null
                            ? Center(
                                child: Text(
                                  '${ep.number}',
                                  style: TextStyle(
                                    color: primary,
                                    fontSize: 28,
                                  ),
                                ),
                              )
                            : Image.network(
                                imgUrl,
                                fit: BoxFit.cover,
                                cacheWidth: 420,
                                errorBuilder: (_, _, _) =>
                                    Center(child: Text('${ep.number}')),
                              ),
                      ),
                    ),
                    // Indicador de assistido: só visual, sem foco
                    // nem toque próprio (menu cuida de marcar).
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: EpisodeProgressBar(
                        fraction: fractions[ep.key] ?? (isWatched ? 1.0 : 0),
                      ),
                    ),
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: IgnorePointer(
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: const BoxDecoration(
                            color: Colors.black54,
                            shape: BoxShape.circle,
                          ),
                          child: isBusy
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Icon(
                                  isWatched
                                      ? Icons.check_circle
                                      : Icons.check_circle_outline,
                                  size: 20,
                                  color: isWatched ? primary : Colors.white,
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '${ep.number}. ${ep.title ?? 'Episódio ${ep.number}'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: isWatched
                        ? Theme.of(context).colorScheme.onSurface
                              .withValues(alpha: 0.62)
                        : null,
                  ),
                ),
                Text(
                  [
                    if (!ep.aired) 'Ainda não saiu',
                    if (date != null)
                      '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}',
                    if (ep.runtime != null) '${ep.runtime} min',
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurface
                        .withValues(alpha: 0.62),
                  ),
                ),
                if (overview != null && overview.trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    cleanSynopsisText(overview),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurface
                          .withValues(alpha: 0.75),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Ponta do carrossel TV: segurar ←/→ no primeiro/último
/// item para ali — sem isso a travessia direcional vazava
/// pra baixo (elenco) ou pra cima ao segurar a seta
/// (Leandro, 16/12/2026). Descer continua sendo ↓.
KeyEventResult _stopAtCarouselEnd(
  KeyEvent event, {
  required bool isFirst,
  required bool isLast,
}) {
  if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
    return KeyEventResult.ignored;
  }
  final atEnd =
      (event.logicalKey == LogicalKeyboardKey.arrowLeft && isFirst) ||
      (event.logicalKey == LogicalKeyboardKey.arrowRight && isLast);
  return atEnd ? KeyEventResult.handled : KeyEventResult.ignored;
}

/// Uma parada de foco por episódio na TV: OK curto = fontes,
/// segurar OK ou botão de opções/menu = menu do episódio.
/// Sobreposição clareada exata quando focado (controle à distância).
class _TvEpisodeFocus extends StatefulWidget {
  const _TvEpisodeFocus({
    super.key,
    required this.onTap,
    required this.onMenu,
    required this.child,
    this.isFirst = false,
    this.isLast = false,
  });

  final bool isFirst;
  final bool isLast;
  final VoidCallback? onTap;
  final VoidCallback onMenu;
  final Widget child;

  @override
  State<_TvEpisodeFocus> createState() => _TvEpisodeFocusState();
}

class _TvEpisodeFocusState extends State<_TvEpisodeFocus> {
  bool _focused = false;
  Timer? _longTimer;
  bool _menuFired = false;
  final _node = FocusNode(debugLabel: 'tv-episode-focus');

  @override
  void dispose() {
    _longTimer?.cancel();
    _node.dispose();
    super.dispose();
  }

  static const _longPress = Duration(milliseconds: 450);

  bool _isSelect(LogicalKeyboardKey key) =>
      key == LogicalKeyboardKey.enter ||
      key == LogicalKeyboardKey.numpadEnter ||
      key == LogicalKeyboardKey.select ||
      key == LogicalKeyboardKey.gameButtonA ||
      key == LogicalKeyboardKey.space;

  bool _isMenu(LogicalKeyboardKey key) =>
      key == LogicalKeyboardKey.contextMenu ||
      key == LogicalKeyboardKey.gameButtonStart;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (_stopAtCarouselEnd(
          event,
          isFirst: widget.isFirst,
          isLast: widget.isLast,
        ) ==
        KeyEventResult.handled) {
      return KeyEventResult.handled;
    }
    if (_isMenu(event.logicalKey)) {
      if (event is KeyDownEvent) widget.onMenu();
      return KeyEventResult.handled;
    }
    if (!_isSelect(event.logicalKey)) return KeyEventResult.ignored;
    if (event is KeyDownEvent) {
      _menuFired = false;
      _longTimer?.cancel();
      // Segurar OK só marca o toque longo; o menu abre ao
      // SOLTAR. Abrir com o botão apertado fazia o soltar
      // cair como OK na primeira opção do menu, e o próximo
      // comando nunca esperava a soltura (Leandro, 21/12/2026).
      _longTimer = Timer(_longPress, () {
        _menuFired = true;
      });
      return KeyEventResult.handled;
    }
    if (event is KeyRepeatEvent) return KeyEventResult.handled;
    if (event is KeyUpEvent) {
      _longTimer?.cancel();
      if (_menuFired) {
        widget.onMenu();
      } else {
        widget.onTap?.call();
      }
      _menuFired = false;
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Focus(
      debugLabel: 'tv-episode-focus',
      focusNode: _node,
      onFocusChange: (v) => setState(() => _focused = v),
      onKeyEvent: _onKey,
      // Toque/clique também foca o episódio (senão o direcional
      // seguinte partiria de outro lugar).
      child: Listener(
        onPointerDown: (_) => _node.requestFocus(),
        child: AnimatedContainer(
          duration: Duration.zero,
          // Sem respiro: a sobreposição é exatamente o card
          // (280 de largura, raio da capa), não um campo maior
          // e mais redondo ao redor dele (0.1.8).
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(appSettings.geoRadius(10)),
            color: _focused
                ? primary.withValues(alpha: 0.34)
                : Colors.transparent,
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Agrupa episódios por temporada em ordem crescente
/// (Especiais por último). Anime regular é Temporada 1 —
/// sempre existe pelo menos ela (decisão do Leandro).
Map<String, List<EpisodeItem>> episodeSeasonGroups(List<EpisodeItem> episodes) {
  final bySeason = <int, List<EpisodeItem>>{};
  final specials = <EpisodeItem>[];
  for (final ep in episodes) {
    if (ep.isSpecial) {
      specials.add(ep);
    } else {
      bySeason.putIfAbsent(ep.season ?? 1, () => []).add(ep);
    }
  }
  final seasons = bySeason.keys.toList()..sort();
  return {
    for (final n in seasons) 'Temporada $n': bySeason[n]!,
    if (specials.isNotEmpty) 'Especiais': specials,
  };
}

/// Quantos chips de temporada cabem em 2 linhas na largura
/// dada, reservando espaço pro chip "Mostrar mais" quando
/// sobra temporada escondida. Largura estimada pelo texto.
int visibleSeasonChips(List<String> labels, double width) {
  double chipW(String t) => 34 + t.length * 6.5;
  bool fits(int count, bool withMore) {
    var lines = 1;
    var x = 0.0;
    final items = [
      for (var i = 0; i < count; i++) labels[i],
      if (withMore) 'Mostrar mais',
    ];
    for (final t in items) {
      final w = chipW(t);
      if (x > 0 && x + 8 + w > width) {
        lines++;
        x = w;
      } else {
        x += (x > 0 ? 8 : 0) + w;
      }
      if (lines > 2) return false;
    }
    return true;
  }

  if (fits(labels.length, false)) return labels.length;
  var count = 0;
  while (count < labels.length && fits(count + 1, true)) {
    count++;
  }
  return count == 0 ? 1 : count;
}

/// Coluna direita de episódios do Detalhe no modo PC:
/// cabeçalho com botões arredondados de temporada (filtro,
/// sempre pelo menos Temporada 1, até 2 linhas recolhido,
/// Mostrar mais/menos, busca só com muitas temporadas) e
/// lista rolável dos episódios da temporada selecionada.
class DetailEpisodeColumn extends StatefulWidget {
  const DetailEpisodeColumn({
    super.key,
    required this.episodes,
    required this.watched,
    required this.busy,
    required this.loggedIn,
    required this.onTapEpisode,
    required this.onToggleEpisode,
    this.onLongPressEpisode,
    this.fractions = const {},
    this.loading = false,
    this.error,
  });

  final List<EpisodeItem> episodes;
  final Set<String> watched;
  final Set<String> busy;
  final bool loggedIn;
  final bool loading;
  final String? error;
  final void Function(EpisodeItem, [Offset? point, Rect? anchor]) onTapEpisode;
  final void Function(EpisodeItem) onToggleEpisode;
  final void Function(EpisodeItem, Offset? point)? onLongPressEpisode;
  final Map<String, double> fractions;

  @override
  State<DetailEpisodeColumn> createState() => _DetailEpisodeColumnState();
}

class _DetailEpisodeColumnState extends State<DetailEpisodeColumn> {
  Offset? _tapPoint;
  String? _season;
  bool _expanded = false;
  bool _searching = false;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final groups = episodeSeasonGroups(widget.episodes);
    final labels = groups.isEmpty
        ? const ['Temporada 1']
        : groups.keys.toList();
    final selected = labels.contains(_season) ? _season! : labels.first;
    final eps = groups[selected] ?? const <EpisodeItem>[];
    final watchedCount = widget.episodes
        .where((e) => widget.watched.contains(e.key))
        .length;
    final manySeasons = labels.length > 12;
    final shown = _searching && _query.isNotEmpty
        ? labels
              .where((l) => l.toLowerCase().contains(_query.toLowerCase()))
              .toList()
        : labels;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.loggedIn && widget.episodes.isNotEmpty
                      ? 'Episódios · $watchedCount de '
                            '${widget.episodes.length} assistidos'
                      : 'Episódios',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (manySeasons)
                IconButton(
                  tooltip: 'Buscar temporada',
                  icon: Icon(
                    _searching ? Icons.search_off : Icons.search,
                    size: 20,
                  ),
                  onPressed: () => setState(() {
                    _searching = !_searching;
                    _query = '';
                    if (_searching) _expanded = true;
                  }),
                ),
            ],
          ),
        ),
        if (_searching)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TvTextField(
              autofocus: true,
              decoration: const InputDecoration(
                isDense: true,
                hintText: 'Temporada…',
                prefixIcon: Icon(Icons.search, size: 18),
              ),
              onChanged: (v) => setState(() => _query = v.trim()),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final visible = _expanded || _searching
                  ? shown.length
                  : visibleSeasonChips(shown, constraints.maxWidth);
              final overflow = visible < shown.length;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final name in shown.take(visible))
                    ChoiceChip(
                      label: Text(name, style: const TextStyle(fontSize: 12)),
                      visualDensity: VisualDensity.compact,
                      selected: name == selected,
                      onSelected: groups.isEmpty
                          ? null
                          : (_) => setState(() {
                              _season = name;
                              // Selecionar recolhe sozinho.
                              _expanded = false;
                              _searching = false;
                              _query = '';
                            }),
                    ),
                  if (overflow)
                    ActionChip(
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      label: const Text(
                        'Mostrar mais',
                        style: TextStyle(fontSize: 12),
                      ),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _expanded = true),
                    ),
                  if (_expanded && !_searching)
                    ActionChip(
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      label: const Text(
                        'Mostrar menos',
                        style: TextStyle(fontSize: 12),
                      ),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _expanded = false),
                    ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Expanded(child: _episodeList(context, eps)),
      ],
    );
  }

  Widget _episodeList(BuildContext context, List<EpisodeItem> eps) {
    if (widget.loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (widget.error != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          widget.error!,
          style: const TextStyle(color: Colors.redAccent),
        ),
      );
    }
    if (eps.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text('Sem episódios por aqui ainda.'),
      );
    }
    final primary = Theme.of(context).colorScheme.primary;
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
      itemCount: eps.length,
      separatorBuilder: (_, _) => const SizedBox(height: 4),
      itemBuilder: (context, i) {
        final ep = eps[i];
        final watched = widget.watched.contains(ep.key);
        final busy = widget.busy.contains(ep.key);
        final date = ep.date;
        return Semantics(
          button: true,
          label: 'Episódio ${ep.number}, ver fontes',
          child: InkWell(
            borderRadius: BorderRadius.circular(appSettings.geoRadius(10)),
            focusColor: primary.withValues(alpha: 0.22),
            onTapDown: (d) => _tapPoint = d.globalPosition,
            onTap: ep.aired
                ? () =>
                      widget.onTapEpisode(ep, _tapPoint, anchorRectOf(context))
                : null,
            onLongPress: ep.aired && widget.onLongPressEpisode != null
                ? () => widget.onLongPressEpisode!(
                    ep,
                    anchorRectOf(context)?.center,
                  )
                : null,
            onSecondaryTapDown: ep.aired && widget.onLongPressEpisode != null
                ? (d) => widget.onLongPressEpisode!(ep, d.globalPosition)
                : null,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(
                      appSettings.geoRadius(8),
                    ),
                    child: Container(
                      width: 128,
                      height: 128 * 9 / 16,
                      color: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest,
                      child: ep.imgUrl == null
                          ? Center(
                              child: Text(
                                '${ep.number}',
                                style: TextStyle(color: primary, fontSize: 22),
                              ),
                            )
                          : Image.network(
                              ep.imgUrl!,
                              fit: BoxFit.cover,
                              cacheWidth: 260,
                              errorBuilder: (_, _, _) =>
                                  Center(child: Text('${ep.number}')),
                            ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${ep.number}. ${ep.title ?? 'Episódio ${ep.number}'}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: watched
                                ? Theme.of(context).colorScheme.onSurface
                                      .withValues(alpha: 0.62)
                                : null,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          [
                            if (!ep.aired) 'Ainda não saiu',
                            if (date != null)
                              '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}',
                            if (ep.runtime != null) '${ep.runtime} min',
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: Theme.of(context).colorScheme.onSurface
                                .withValues(alpha: 0.62),
                          ),
                        ),
                        const SizedBox(height: 8),
                        EpisodeProgressBar(
                          fraction:
                              widget.fractions[ep.key] ?? (watched ? 1.0 : 0),
                        ),
                      ],
                    ),
                  ),
                  busy
                      ? const Padding(
                          padding: EdgeInsets.all(10),
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: watched
                              ? 'Desmarcar assistido'
                              : 'Marcar assistido',
                          icon: Icon(
                            watched
                                ? Icons.check_circle
                                : Icons.check_circle_outline,
                            size: 20,
                            color: watched ? primary : Colors.white,
                          ),
                          onPressed: ep.aired
                              ? () => widget.onToggleEpisode(ep)
                              : null,
                        ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Extensões Stremio: instalar por endereço, listar, ligar/desligar,
/// hierarquia, configurar, remover e loja (só via extensão de loja
/// que o usuário instalar). Nenhuma vem embutida (decisão do
/// projeto). É uma Column sem Scaffold pra morar direto em
/// Configurações → Extensões; [ExtensionsPage] é só a casca pra
/// quem chega de fora das configurações (ex.: folha de Fontes).
class ExtensionsManager extends StatefulWidget {
  const ExtensionsManager({super.key});
  @override
  State<ExtensionsManager> createState() => _ExtensionsManagerState();
}

/// Casca de página cheia do [ExtensionsManager].
/// Compartilhar com outros perfis, compacto (Leandro,
/// 19/12/2026): chip pequeno na linha das ações, visual
/// diferente do liga/desliga pra não confundir dois
/// interruptores. Ícone de pessoas + estado por extenso.
class ShareWithProfilesChip extends StatelessWidget {
  const ShareWithProfilesChip({
    super.key,
    required this.shared,
    required this.onChanged,
  });
  final bool shared;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: shared
          ? 'Compartilhado com os outros perfis. Quem recebe e '
                'remove, remove só pra si.'
          : 'Só neste perfil. Toque pra compartilhar com os outros.',
      child: OutlinedButton.icon(
        key: const ValueKey('share-with-profiles'),
        style: OutlinedButton.styleFrom(
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.symmetric(horizontal: 6),
        ),
        onPressed: () => onChanged(!shared),
        icon: Icon(
          shared ? Icons.people_outline : Icons.person_outline,
          size: 16,
        ),
        label: Text(shared ? 'Compartilhado' : 'Só meu'),
      ),
    );
  }
}

class ExtensionsPage extends StatelessWidget {
  const ExtensionsPage({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Extensões')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: const [ExtensionsManager()],
      ),
    );
  }
}

class _ExtensionsManagerState extends State<ExtensionsManager> {
  final _controller = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _install({String? fromUrl, bool confirm = false}) async {
    final url = (fromUrl ?? _controller.text).trim();
    if (url.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final prepared = await addonStore.prepareInstall(url);
      if (!mounted) return;
      if (confirm && prepared.existing == null) {
        // Link veio do celular: confirma na TV antes de
        // instalar (nome + host, sem mostrar config/token).
        final host = Uri.tryParse(prepared.url)?.host ?? '';
        final ok = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Instalar extensão?'),
            content: Text(
              '${prepared.manifest.name}'
              '${prepared.manifest.version != null ? ' v${prepared.manifest.version}' : ''}'
              '${host.isNotEmpty ? '\nOrigem: $host' : ''}',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                autofocus: true,
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Instalar'),
              ),
            ],
          ),
        );
        if (ok != true || !mounted) return;
      }
      if (prepared.existing != null) {
        final update = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Extensão já instalada'),
            content: Text(
              '${prepared.manifest.name} já está instalada'
              '${prepared.existing!.manifest.version != null ? ' (v${prepared.existing!.manifest.version})' : ''}. '
              'Quer atualizar para '
              '${prepared.manifest.version != null ? 'v${prepared.manifest.version}' : 'a versão do endereço'}, '
              'mantendo a posição na hierarquia e as configurações?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Atualizar'),
              ),
            ],
          ),
        );
        if (update != true) return;
      }
      final result = await addonStore.installPrepared(
        prepared.url,
        prepared.manifest,
      );
      _controller.clear();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result.updated
                  ? 'Extensão ${result.addon.manifest.name} atualizada.'
                  : 'Extensão ${result.addon.manifest.name} instalada.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: addonStore,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Resumo + Loja no topo, sempre visível.
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      addonStore.addons.isEmpty
                          ? 'Nenhuma extensão instalada'
                          : '${addonStore.addons.length} extensão(ões), '
                                '${addonStore.enabled.length} ligada(s)',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Fontes de vídeo vêm das extensões que você '
                      'instalar pelo endereço. Sem loja embutida.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              FilledButton.icon(
                // Loja é tela própria: repositórios moram lá dentro,
                // não aqui ocupando a administração das extensões.
                onPressed: () => Navigator.of(
                  context,
                ).push(fadeSlideRoute(builder: (_) => const AddonStorePage())),
                icon: const Icon(Icons.storefront_outlined, size: 18),
                label: const Text('Loja'),
              ),
            ],
          ),
          const SizedBox(height: 24),
          const Text(
            'Cole o endereço de uma extensão (o manifest.json dela). '
            'O PotePlay não traz nenhuma embutida: as fontes de '
            'vídeo vêm só das extensões que você instalar.',
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TvTextField(
                  controller: _controller,
                  keyboardType: TextInputType.url,
                  onSubmitted: (_) => _install(),
                  decoration: InputDecoration(
                    labelText: 'Endereço da extensão',
                    hintText: 'https://…/manifest.json',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: _busy ? null : _install,
                icon: _busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.add, size: 18),
                label: const Text('Instalar'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const ValueKey('add-extension-qr'),
              onPressed: _busy
                  ? null
                  : () async {
                      final link = await showTvAddExtensionDialog(context);
                      if (link != null && mounted) {
                        await _install(fromUrl: link, confirm: true);
                      }
                    },
              icon: const Icon(Icons.qr_code_2, size: 18),
              label: const Text('Adicionar pelo celular (QR)'),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: const TextStyle(color: Colors.redAccent, fontSize: 12),
            ),
          ],
          const SizedBox(height: 24),
          if (addonStore.visible.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Nenhuma extensão instalada ainda. Sem extensão, '
                  'os botões Assistir e Fontes não têm de onde tirar '
                  'o vídeo — o catálogo do Simkl continua normal.',
                ),
              ),
            ),
          for (final addon in addonStore.visible)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        SmartLogo(
                          url: addon.manifest.logo,
                          width: 36,
                          height: 36,
                          radius: appSettings.geoRadius(9),
                          padding: 3,
                          fallback: const Icon(
                            Icons.extension_outlined,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          '${addonStore.addons.indexOf(addon) + 1}. ',
                          style: TextStyle(
                            fontSize: 13,
                            color: Theme.of(context).colorScheme.onSurface
                                .withValues(alpha: 0.62),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            addon.manifest.name,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.arrow_upward, size: 16),
                          tooltip: 'Subir na prioridade',
                          visualDensity: VisualDensity.compact,
                          onPressed: addonStore.addons.first == addon
                              ? null
                              : () => addonStore.move(addon, -1),
                        ),
                        IconButton(
                          icon: const Icon(Icons.arrow_downward, size: 16),
                          tooltip: 'Descer na prioridade',
                          visualDensity: VisualDensity.compact,
                          onPressed: addonStore.addons.last == addon
                              ? null
                              : () => addonStore.move(addon, 1),
                        ),
                        Switch(
                          value: addon.enabled,
                          onChanged: (v) => addonStore.setEnabled(addon, v),
                        ),
                      ],
                    ),
                    Text(
                      [
                        if (addon.manifest.version != null)
                          'v${addon.manifest.version}',
                        addon.manifest.types.join(', '),
                        '${addon.manifest.catalogs.length} catálogos',
                        addon.manifest.resources.map((r) => r.name).join(', '),
                      ].where((e) => e.isNotEmpty).join(' · '),
                      style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.onSurface
                            .withValues(alpha: 0.62),
                      ),
                    ),
                    if (addon.manifest.description != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        addon.manifest.description!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                    if (!addon.ownedBy(profileStore.activeId))
                      const Padding(
                        padding: EdgeInsets.only(top: 6),
                        child: Text(
                          'Compartilhada por outro perfil.',
                          style: TextStyle(fontSize: 11),
                        ),
                      ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (addon.ownedBy(profileStore.activeId))
                          ShareWithProfilesChip(
                            shared: addon.shared,
                            onChanged: (v) => addonStore.setShared(addon, v),
                          ),
                        if (addon.manifest.configurable) ...[
                          TextButton.icon(
                            onPressed: () =>
                                openExternalUrl(addon.configureUrl),
                            icon: const Icon(Icons.tune_outlined, size: 16),
                            label: const Text('Configurar'),
                          ),
                          // QR da configuração ao lado do botão
                          // (Leandro, 19/12/2026): escanear no
                          // celular, configurar lá e colar o
                          // link de volta — o app reconhece a
                          // mesma extensão e pergunta se atualiza.
                          IconButton(
                            tooltip: 'QR da configuração',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(
                              Icons.qr_code_2_outlined,
                              size: 20,
                            ),
                            onPressed: () => showQrTextDialog(
                              context,
                              title:
                                  'Configurar ${addon.manifest.name} '
                                  'pelo celular',
                              text: addon.configureUrl,
                            ),
                          ),
                        ],
                        TextButton.icon(
                          onPressed: () async {
                            try {
                              await addonStore.refresh(addon);
                            } catch (e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(e.toString())),
                                );
                              }
                            }
                          },
                          icon: const Icon(Icons.refresh, size: 16),
                          label: const Text('Atualizar'),
                        ),
                        TextButton.icon(
                          onPressed: () async {
                            final mine = addon.ownedBy(profileStore.activeId);
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (context) => AlertDialog(
                                title: Text('Remover ${addon.manifest.name}?'),
                                content: Text(
                                  mine
                                      ? 'A extensão some de verdade '
                                            'deste aparelho.'
                                      : 'Ela some só deste perfil; '
                                            'o dono continua com ela.',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.pop(context, false),
                                    child: const Text('Cancelar'),
                                  ),
                                  FilledButton(
                                    onPressed: () =>
                                        Navigator.pop(context, true),
                                    child: const Text('Remover'),
                                  ),
                                ],
                              ),
                            );
                            if (ok == true) {
                              await addonStore.remove(addon);
                            }
                          },
                          icon: const Icon(Icons.delete_outline, size: 16),
                          label: const Text('Remover'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 12),
          const Text(
            'Catálogos na tela inicial ficam em Configurações → '
            'Tela inicial.',
            style: TextStyle(fontSize: 11),
          ),
        ],
      ),
    );
  }
}

/// Loja em tela própria: junta os addons dos catálogos das
/// extensões de loja instaladas E os repositórios do usuário
/// (repositório mora aqui dentro, não na tela de Extensões).
/// Categorias filtráveis + busca. O PotePlay não tem loja
/// embutida: sem loja/repositório configurado, o campo de
/// adicionar aparece aqui mesmo.
class AddonStorePage extends StatefulWidget {
  const AddonStorePage({super.key});
  @override
  State<AddonStorePage> createState() => _AddonStorePageState();
}

/// Item unificado da lojinha (catálogo de loja ou repositório).
class _StoreItem {
  const _StoreItem({
    required this.name,
    required this.manifestUrl,
    required this.categories,
    this.description,
    this.logo,
  });
  final String name;
  final String manifestUrl;

  /// Categorias do item (HTTP, Anime, P2P...): as declaradas pela
  /// fonte ou derivadas dos metadados. Vazia = só a origem.
  final List<String> categories;
  final String? description;
  final String? logo;
}

class _AddonStorePageState extends State<AddonStorePage> {
  final List<_StoreItem> _catalogItems = [];
  bool _loading = true;
  String? _error;
  final Set<String> _busy = {};
  String _query = '';
  String? _category; // null = todas
  final _addController = TextEditingController();
  bool _addBusy = false;
  bool _showAdd = false;

  bool get _hasStore => addonStore.addons.any(
    (a) => a.manifest.catalogs.any(catalogIsAddonStore),
  );
  bool get _configured => _hasStore || addonStore.repositories.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _addController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final errors = <String>[];
    for (final addon in addonStore.addons) {
      for (final catalog in addon.manifest.catalogs) {
        // Loja de verdade: catálogo de addons. Catálogo de mídia
        // comum (filmes/séries) nunca entra aqui.
        if (!catalogIsAddonStore(catalog)) continue;
        try {
          final metas = await addonStore.client.catalog(
            addon,
            catalog.type,
            catalog.id,
          );
          if (!mounted) return;
          setState(() {
            for (final meta in storeMetasOnly(metas)) {
              final url = _manifestUrlOf(meta);
              if (url == null) continue;
              final itemName = '${meta['name'] ?? 'Extensão'}';
              final description = meta['description']?.toString();
              _catalogItems.add(
                _StoreItem(
                  name: itemName,
                  manifestUrl: url,
                  // Categorias que a loja declara (genres/tags/
                  // types...); sem declaração, deriva do texto.
                  // Sem nada, a origem vira a categoria.
                  categories: () {
                    final cats = addonCategoriesOf(
                      meta,
                      name: itemName,
                      description: description,
                    );
                    return cats.isEmpty ? [addon.manifest.name] : cats;
                  }(),
                  description: description,
                  logo: meta['poster']?.toString() ?? meta['logo']?.toString(),
                ),
              );
            }
          });
        } catch (e) {
          errors.add('${addon.manifest.name}: $e');
        }
      }
    }
    if (mounted) {
      setState(() {
        _loading = false;
        if (_catalogItems.isEmpty && errors.isNotEmpty) {
          _error = errors.join('\n');
        }
      });
    }
  }

  /// Endereço do manifest dentro de um item do catálogo, nos
  /// campos que as lojas do protocolo usam.
  String? _manifestUrlOf(Map<String, dynamic> meta) {
    final hints = (meta['behaviorHints'] as Map?)?.cast<String, dynamic>();
    for (final v in [
      meta['manifestUrl'],
      meta['transportUrl'],
      hints?['manifestUrl'],
      hints?['transportUrl'],
      meta['url'],
    ]) {
      if (v is String && v.contains('manifest')) return v;
    }
    return null;
  }

  /// Todos os itens: catálogos de loja + repositórios.
  List<_StoreItem> get _allItems => [
    ..._catalogItems,
    for (final repo in addonStore.repositories)
      for (final entry in repo.addons)
        _StoreItem(
          name: entry.name,
          manifestUrl: entry.manifestUrl,
          // Categorias do repositório (ou derivadas na leitura);
          // repositório antigo salvo sem categorias deriva aqui do
          // nome/descrição, e sem nada a origem vira a categoria.
          categories: entry.categories.isNotEmpty
              ? entry.categories
              : () {
                  final cats = deriveAddonCategories(
                    entry.name,
                    entry.description,
                  );
                  return cats.isEmpty ? [repo.name] : cats;
                }(),
          description: entry.description,
          logo: entry.logo,
        ),
  ];

  /// Categorias presentes com quantos itens cada uma tem, pra
  /// montar os chips de filtro da lojinha.
  Map<String, int> get _categoryCounts {
    final counts = <String, int>{};
    for (final item in _allItems) {
      for (final cat in item.categories) {
        counts[cat] = (counts[cat] ?? 0) + 1;
      }
    }
    return counts;
  }

  List<String> get _categories => _categoryCounts.keys.toList()..sort();

  List<_StoreItem> get _visible {
    final q = _query.trim().toLowerCase();
    return _allItems.where((item) {
      if (_category != null && !item.categories.contains(_category)) {
        return false;
      }
      if (q.isEmpty) return true;
      return item.name.toLowerCase().contains(q) ||
          (item.description ?? '').toLowerCase().contains(q);
    }).toList();
  }

  /// Adiciona loja ou repositório pelo campo da própria loja:
  /// tenta manifest de extensão de loja, senão repositório.
  Future<void> _addStoreOrRepo() async {
    final url = _addController.text.trim();
    if (url.isEmpty) return;
    setState(() => _addBusy = true);
    try {
      try {
        final prepared = await addonStore.prepareInstall(url);
        if (!mounted) return;
        if (prepared.existing != null) {
          final update = await _confirmUpdate(prepared.manifest.name);
          if (update != true) return;
        }
        final result = await addonStore.installPrepared(
          prepared.url,
          prepared.manifest,
        );
        _addController.clear();
        if (mounted) {
          _snack(
            result.updated
                ? '${result.addon.manifest.name} atualizada.'
                : '${result.addon.manifest.name} instalada.',
          );
          setState(() => _showAdd = false);
          await _load();
        }
        return;
      } catch (_) {
        // Não era manifest: tenta como repositório abaixo.
      }
      final repo = await addonStore.addRepository(url);
      _addController.clear();
      if (mounted) {
        _snack('Repositório ${repo.name}: ${repo.addons.length} extensões.');
        setState(() => _showAdd = false);
      }
    } catch (e) {
      if (mounted) {
        _snack(
          'Não consegui adicionar desse endereço. Confira se é o '
          'manifest de uma extensão de loja ou um repositório. ($e)',
        );
      }
    } finally {
      if (mounted) setState(() => _addBusy = false);
    }
  }

  Future<bool?> _confirmUpdate(String name) => showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Extensão já instalada'),
      content: Text(
        '$name já está instalada. Atualizar mantendo posição e '
        'configurações?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Atualizar'),
        ),
      ],
    ),
  );

  void _snack(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  Future<void> _install(_StoreItem item) async {
    setState(() => _busy.add(item.manifestUrl));
    try {
      final prepared = await addonStore.prepareInstall(item.manifestUrl);
      if (!mounted) return;
      if (prepared.existing != null) {
        final update = await _confirmUpdate(prepared.manifest.name);
        if (update != true) return;
      }
      final result = await addonStore.installPrepared(
        prepared.url,
        prepared.manifest,
      );
      if (mounted) {
        _snack(
          result.updated
              ? '${result.addon.manifest.name} atualizada.'
              : '${result.addon.manifest.name} instalada.',
        );
        setState(() {});
      }
    } catch (e) {
      if (mounted) _snack(e.toString());
    } finally {
      if (mounted) setState(() => _busy.remove(item.manifestUrl));
    }
  }

  Widget _addField() {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.storefront_outlined, size: 20),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Nenhuma loja ou repositório configurado',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'O PotePlay não tem loja embutida: a lojinha vem de '
              'uma extensão de loja ou de um repositório que você '
              'adiciona. Cole o endereço abaixo.',
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TvTextField(
                    controller: _addController,
                    keyboardType: TextInputType.url,
                    onSubmitted: (_) => _addStoreOrRepo(),
                    decoration: InputDecoration(
                      labelText: 'Endereço da loja ou do repositório',
                      hintText: 'https://…/manifest.json',
                      isDense: true,
                      suffixIcon: qrIconButton(
                        context,
                        title: 'Endereço da loja em QR',
                        textOf: () => _addController.text,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _addBusy ? null : _addStoreOrRepo,
                  icon: _addBusy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.add, size: 18),
                  label: const Text('Adicionar'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Loja'),
        actions: [
          if (_configured)
            IconButton(
              icon: const Icon(Icons.add),
              tooltip: 'Adicionar loja ou repositório',
              onPressed: () => setState(() => _showAdd = !_showAdd),
            ),
        ],
      ),
      body: ListenableBuilder(
        listenable: addonStore,
        builder: (context, _) {
          final items = _visible;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!_configured || _showAdd) _addField(),
                    TvTextField(
                      onChanged: (v) => setState(() => _query = v),
                      decoration: const InputDecoration(
                        labelText: 'Buscar na loja',
                        prefixIcon: Icon(Icons.search, size: 18),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          ChoiceChip(
                            label: const Text('Todas'),
                            selected: _category == null,
                            onSelected: (_) => setState(() => _category = null),
                          ),
                          for (final cat in _categories) ...[
                            const SizedBox(width: 8),
                            ChoiceChip(
                              label: Text('$cat (${_categoryCounts[cat]})'),
                              selected: _category == cat,
                              onSelected: (on) =>
                                  setState(() => _category = on ? cat : null),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _loading && items.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : items.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            _error ??
                                (_configured
                                    ? 'Nada por aqui com esse filtro.'
                                    : 'Adicione uma loja ou repositório '
                                          'acima pra ver as extensões.'),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, i) {
                          final item = items[i];
                          final installed = addonStore.addons.any(
                            (a) =>
                                a.manifestUrl ==
                                StremioClient.normalizeManifestUrl(
                                  item.manifestUrl,
                                ),
                          );
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: SmartLogo(
                              url: item.logo,
                              width: 40,
                              height: 40,
                              radius: appSettings.geoRadius(6),
                              padding: 3,
                              fallback: const Icon(Icons.extension_outlined),
                            ),
                            title: Text(item.name),
                            subtitle: Text(
                              [
                                item.categories.join(', '),
                                if (item.description != null) item.description!,
                              ].join(' · '),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11),
                            ),
                            trailing: FilledButton.tonal(
                              onPressed: _busy.contains(item.manifestUrl)
                                  ? null
                                  : () => _install(item),
                              child: Text(installed ? 'Atualizar' : 'Instalar'),
                            ),
                          );
                        },
                      ),
              ),
              if (addonStore.repositories.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Divider(),
                      const Text(
                        'Repositórios configurados',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      for (final repo in addonStore.repositories)
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${repo.name} · ${repo.addons.length} '
                                'extensões',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                            TextButton.icon(
                              onPressed: () =>
                                  addonStore.removeRepository(repo),
                              icon: const Icon(Icons.delete_outline, size: 16),
                              label: const Text('Remover'),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Fontes já buscadas, por título/episódio. Abrir Fontes de novo
/// (no Detalhe ou dentro do player) reutiliza o que já voltou das
/// extensões — buscar de novo só pelo botão Recarregar, quando o
/// Leandro pedir. A busca continua em segundo plano se o painel
/// fechar no meio, e o resultado fica guardado aqui.
class _SourcesCacheEntry extends ChangeNotifier {
  _SourcesCacheEntry(this.item, this.episode);

  final MediaItem item;
  final EpisodeItem? episode;
  final List<StreamSource> sources = [];
  final Map<String, String> errors = {};
  final Map<String, String> status = {}; // addonId -> ok/erro
  bool searching = false;
  bool _fetched = false;
  int done = 0;
  int total = 0;
  StreamSubscription<SourceBatch>? _sub;

  /// Busca nas extensões. Sem [force], só busca na primeira vez;
  /// com [force] (botão Recarregar) limpa e pergunta de novo.
  void load({bool force = false}) {
    if (searching) return;
    if (_fetched && !force) return;
    _fetched = true;
    searching = true;
    done = 0;
    total = 0;
    if (force) {
      sources.clear();
      errors.clear();
      status.clear();
    }
    notifyListeners();
    _sub = addonStore
        .fetchSourcesStream(item, episode, appSettings.effectiveSourceMode)
        .listen(
          (batch) {
            done = batch.done;
            total = batch.total;
            sources.addAll(batch.sources);
            status[batch.addon.manifest.id] = batch.error != null
                ? 'erro'
                : '${batch.sources.length} fonte(s)';
            if (batch.error != null) {
              errors[batch.addon.manifest.name] = batch.error!;
            }
            notifyListeners();
          },
          onDone: () {
            searching = false;
            notifyListeners();
          },
          onError: (Object e) {
            searching = false;
            errors['PotePlay'] = '$e';
            notifyListeners();
          },
        );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}

final Map<String, _SourcesCacheEntry> _sourcesCache = {};

_SourcesCacheEntry _sourcesEntryFor(MediaItem item, EpisodeItem? episode) {
  final key =
      '${item.endpointType}|${item.simklId ?? item.title}|${episode?.key ?? ''}';
  final existing = _sourcesCache[key];
  if (existing != null) return existing;
  // Cache enxuto (TV fraca): guarda só os últimos títulos.
  while (_sourcesCache.length >= 6) {
    final oldest = _sourcesCache.keys.first;
    _sourcesCache.remove(oldest)?.dispose();
  }
  final entry = _SourcesCacheEntry(item, episode);
  _sourcesCache[key] = entry;
  return entry;
}

/// Janela de fontes do Detalhe: folha com o painel de fontes.
/// Tocar numa fonte HTTP abre o player. Dentro do player o mesmo
/// painel sobe compacto do canto da barra (ver player.dart).
bool _sourcesSheetOpen = false;

Future<StreamSource?> showSourcesSheet(
  BuildContext context,
  MediaItem item,
  EpisodeItem? episode,
) async {
  // Uma folha de Fontes por vez: toque repetido no episódio não
  // empilha folhas (mesma família do bug dos players empilhados).
  if (_sourcesSheetOpen) return null;
  _sourcesSheetOpen = true;
  try {
    // Compacto/celular: tela própria (sem aba deslizante); largo:
    // folha como antes. Dentro do player o painel lateral não muda.
    final compact = switch (appSettings.effectiveLayout) {
      LayoutMode.phone => true,
      LayoutMode.pc || LayoutMode.tv => false,
      LayoutMode.auto => MediaQuery.sizeOf(context).width < 720,
    };
    if (compact) {
      return await Navigator.of(context).push<StreamSource>(
        fadeSlideRoute(
          builder: (_) => SourcesPage(item: item, episode: episode),
        ),
      );
    }
    // Janela flutuante centralizada, sem encostar na janela
    // (fora bottom sheet, Leandro 18/12/2026).
    return await showCenteredFloating<StreamSource>(
      context,
      maxWidth: 720,
      builder: (_) => SourcesPanel(item: item, episode: episode),
    );
  } finally {
    _sourcesSheetOpen = false;
  }
}

/// Popup de trailers, estilo Fontes: compacto vira tela própria,
/// largo vira folha embaixo. Devolve o trailer tocado; quem chama
/// resolve o stream e toca dentro do app.
bool _trailersSheetOpen = false;

Future<TrailerInfo?> showTrailersSheet(
  BuildContext context,
  MediaItem item,
) async {
  if (_trailersSheetOpen) return null;
  _trailersSheetOpen = true;
  try {
    final compact = switch (appSettings.effectiveLayout) {
      LayoutMode.phone => true,
      LayoutMode.pc || LayoutMode.tv => false,
      LayoutMode.auto => MediaQuery.sizeOf(context).width < 720,
    };
    if (compact) {
      return await Navigator.of(context).push<TrailerInfo>(
        fadeSlideRoute(builder: (_) => TrailersPage(item: item)),
      );
    }
    return await showCenteredFloating<TrailerInfo>(
      context,
      maxWidth: 760,
      builder: (_) => TrailersPanel(item: item),
    );
  } finally {
    _trailersSheetOpen = false;
  }
}

class TrailersPage extends StatelessWidget {
  const TrailersPage({super.key, required this.item});
  final MediaItem item;
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Trailers e vídeos')),
      body: TrailersPanel(item: item, fill: true),
    );
  }
}

/// Carrossel de trailers/vídeos do popup: miniatura + nome +
/// tipo/qualidade; tocar devolve o trailer pra tocar no app.
class TrailersPanel extends StatelessWidget {
  const TrailersPanel({super.key, required this.item, this.fill = false});
  final MediaItem item;
  final bool fill;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!fill) ...[
            Text('Trailers e vídeos', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              displayTitleOf(item),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
          ],
          ArrowCarousel(
            height: 168,
            child: (controller) => ListView.separated(
              controller: controller,
              scrollDirection: Axis.horizontal,
              itemCount: item.trailers.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, i) {
                final t = item.trailers[i];
                return CarouselEndStop(
                  isFirst: i == 0,
                  isLast: i == item.trailers.length - 1,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(
                      appSettings.geoRadius(10),
                    ),
                    autofocus:
                        i == 0 && appSettings.effectiveLayout == LayoutMode.tv,
                    onTap: () => Navigator.of(context).pop(t),
                    child: SizedBox(
                      width: 220,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(
                              appSettings.geoRadius(10),
                            ),
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Image.network(
                                  t.thumbUrl,
                                  width: 220,
                                  height: 110,
                                  fit: BoxFit.cover,
                                  cacheWidth: 360,
                                  errorBuilder: (_, _, _) => Container(
                                    width: 220,
                                    height: 110,
                                    color: theme
                                        .colorScheme
                                        .surfaceContainerHighest,
                                  ),
                                ),
                                const Icon(
                                  Icons.play_circle_fill,
                                  size: 44,
                                  color: Colors.white,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            t.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            [
                              if (t.type != null) t.type!,
                              if (t.size != null) '${t.size}p',
                            ].join(' · '),
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Fontes em tela própria (modo compacto): filtros em cima, lista
/// rolando embaixo, voltar no topo.
class SourcesPage extends StatelessWidget {
  const SourcesPage({super.key, required this.item, this.episode});
  final MediaItem item;
  final EpisodeItem? episode;
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Fontes')),
      body: SourcesPanel(item: item, episode: episode, fill: true),
    );
  }
}

/// Painel de fontes: lista o que as extensões devolveram, com
/// filtro por extensão, filtro de qualidade e botão Recarregar.
/// Reutiliza a busca já feita (cache acima); só busca de novo no
/// Recarregar. [current] é a fonte tocando agora, marcada na
/// lista; [onChosen] recebe a fonte tocada quando o painel está
/// embutido no player (sem ele, tocar abre o player). [onClose]
/// mostra o botão de fechar do painel compacto.
class SourcesPanel extends StatefulWidget {
  const SourcesPanel({
    super.key,
    required this.item,
    this.episode,
    this.current,
    this.onChosen,
    this.onClose,
    this.fill = false,
  });
  final MediaItem item;
  final EpisodeItem? episode;
  final StreamSource? current;
  final void Function(StreamSource source)? onChosen;
  final VoidCallback? onClose;

  /// Tela própria: ocupa a altura toda, lista expandida.
  final bool fill;
  @override
  State<SourcesPanel> createState() => _SourcesPanelState();
}

/// Ordenação rápida dentro da janela de Fontes (não mexe no
/// Assistir automático, que segue a hierarquia configurada).
enum _SourceSort { hierarchy, quality, size, signal }

class _SourcesPanelState extends State<SourcesPanel> {
  late _SourcesCacheEntry _entry;
  String? _filter; // addonId; null = todas
  bool _showHidden = false; // mostrar também as fora do filtro
  bool _tapHandled = false; // primeiro toque que sai do painel vale

  // Filtros rápidos da janela (idioma/qualidade) + ordenação:
  // acesso rápido sem interferir no Assistir automático.
  final Set<String> _langFilter = {};
  final Set<SourceQuality> _qualityFilter = {};
  _SourceSort _sort = _SourceSort.hierarchy;
  bool _filtersOpen = false;
  LastSourceChoice? _lastUsed;

  @override
  void initState() {
    super.initState();
    _entry = _sourcesEntryFor(widget.item, widget.episode)..load();
    // Última fonte usada neste episódio (selo na lista).
    lastSourceCache.load().then((_) {
      if (!mounted) return;
      setState(
        () => _lastUsed = lastSourceCache.lookupFor(
          widget.item,
          episode: widget.episode,
        ),
      );
    });
  }

  @override
  void didUpdateWidget(SourcesPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final entry = _sourcesEntryFor(widget.item, widget.episode);
    if (!identical(entry, _entry)) {
      _entry = entry..load();
      _filter = null;
    }
  }

  String get _title {
    final ep = widget.episode;
    if (ep == null) return displayTitleOf(widget.item);
    return '${displayTitleOf(widget.item)} · Episódio ${ep.number}';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _entry,
      builder: (context, _) => _buildPanel(context),
    );
  }

  Widget _buildPanel(BuildContext context) {
    // Torrent/P2P desligado: fonte P2P nem aparece (nem na
    // contagem/filtro). Ligado e pronto, aparece pra escolha
    // manual — o automático continua só HTTP.
    final sources = appSettings.torrentEnabled
        ? _entry.sources
        : _entry.sources.where((src) => !src.isP2p).toList();
    final searching = _entry.searching;
    final doneCount = _entry.done;
    final totalCount = _entry.total;
    final statusByAddon = _entry.status;
    final errorsByAddon = _entry.errors;
    final byAddon = _filter == null
        ? sources
        : sources.where((s) => s.addonId == _filter).toList();
    // Filtro de qualidade + prioridade das configurações, ao vivo
    // conforme as extensões respondem.
    final ordered = filterAndSortSources(
      byAddon,
      allowed: appSettings.allowedQualities,
      hierarchy: appSettings.sourceHierarchy,
      languagePrimary: appSettings.audioPrimary,
      languageSecondary: appSettings.audioSecondary ?? appSettings.subPrimary,
      showHidden: _showHidden,
    );
    var visible = ordered.visible;
    final hidden = ordered.hidden;
    // Filtros rápidos da janela por cima da ordem configurada.
    if (_langFilter.isNotEmpty) {
      visible = [
        for (final s in visible)
          if (s.languageCodes.intersection(_langFilter).isNotEmpty) s,
      ];
    }
    if (_qualityFilter.isNotEmpty) {
      visible = [
        for (final s in visible)
          if (_qualityFilter.contains(s.quality)) s,
      ];
    }
    visible = switch (_sort) {
      _SourceSort.hierarchy => visible,
      _SourceSort.quality => [
        ...visible,
      ]..sort((a, b) => b.quality.rank.compareTo(a.quality.rank)),
      _SourceSort.size =>
        [...visible]..sort(
          (a, b) => (a.sizeBytes ?? 1 << 62).compareTo(b.sizeBytes ?? 1 << 62),
        ),
      _SourceSort.signal =>
        [...visible]..sort((a, b) {
          if (a.isP2p != b.isP2p) return a.isP2p ? 1 : -1;
          return (b.seeders ?? -1).compareTo(a.seeders ?? -1);
        }),
    };
    final langOptions = <String>{
      for (final s in sources) ...s.languageCodes,
    }.toList()..sort();
    final qualityOptions = <SourceQuality>{
      for (final s in sources) s.quality,
    }.toList()..sort((a, b) => b.rank.compareTo(a.rank));
    // Rolagem inteira: título, chips e filtros rolam junto
    // com as fontes (Leandro, 20/12/2026).
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Fontes · $_title',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              // Recarregar: única forma de buscar de novo nas
              // extensões; abrir o painel reutiliza o cache.
              IconButton(
                icon: searching
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh, size: 18),
                tooltip: 'Recarregar fontes',
                visualDensity: VisualDensity.compact,
                onPressed: searching ? null : () => _entry.load(force: true),
              ),
              if (widget.onClose != null)
                IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  tooltip: 'Fechar',
                  visualDensity: VisualDensity.compact,
                  onPressed: widget.onClose,
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (addonStore.enabled.isEmpty) ...[
            const Text(
              'Nenhuma extensão instalada. Instale uma para o '
              'PotePlay ter de onde tirar as fontes.',
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () {
                if (widget.onClose != null) {
                  widget.onClose!();
                } else {
                  Navigator.of(context).pop();
                }
                Navigator.of(
                  context,
                ).push(fadeSlideRoute(builder: (_) => const ExtensionsPage()));
              },
              icon: const Icon(Icons.extension_outlined, size: 18),
              label: const Text('Instalar extensão'),
            ),
          ] else ...[
            if (searching)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        totalCount == 0
                            ? 'Perguntando às extensões…'
                            : 'Buscando fontes… $doneCount de $totalCount '
                                  'extensões responderam',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            // Uma fileira só: status da extensão E filtro ao
            // mesmo tempo (antes eram duas fileiras repetidas
            // gastando espaço — Leandro, 18/12/2026).
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text('Todas (${sources.length})'),
                      selected: _filter == null,
                      onSelected: (_) => setState(() => _filter = null),
                    ),
                  ),
                  for (final addon in addonStore.enabled)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        avatar: Icon(
                          statusByAddon[addon.manifest.id] == null
                              ? Icons.hourglass_empty
                              : statusByAddon[addon.manifest.id] == 'erro'
                              ? Icons.error_outline
                              : Icons.check,
                          size: 14,
                        ),
                        label: Text(
                          '${addon.manifest.name}'
                          '${sources.any((s) => s.addonId == addon.manifest.id)
                              ? ' (${sources.where((s) => s.addonId == addon.manifest.id).length})'
                              : statusByAddon[addon.manifest.id] != null
                              ? ' · ${statusByAddon[addon.manifest.id]}'
                              : ''}',
                        ),
                        selected: _filter == addon.manifest.id,
                        onSelected: (_) =>
                            setState(() => _filter = addon.manifest.id),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => _filtersOpen = !_filtersOpen),
                icon: Icon(
                  _filtersOpen ? Icons.expand_less : Icons.tune,
                  size: 16,
                ),
                label: Text(
                  'Filtros'
                  '${_langFilter.length + _qualityFilter.length > 0 ? ' (${_langFilter.length + _qualityFilter.length})' : ''}',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ),
            // Filtros rápidos colapsados por padrão: a lista
            // de fontes fica com a maior parte da altura.
            if (_filtersOpen)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    PopupMenuButton<_SourceSort>(
                      tooltip: 'Ordenar fontes',
                      initialValue: _sort,
                      onSelected: (v) => setState(() => _sort = v),
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: _SourceSort.hierarchy,
                          child: Text('Minha hierarquia'),
                        ),
                        PopupMenuItem(
                          value: _SourceSort.quality,
                          child: Text('Qualidade'),
                        ),
                        PopupMenuItem(
                          value: _SourceSort.size,
                          child: Text('Menor tamanho'),
                        ),
                        PopupMenuItem(
                          value: _SourceSort.signal,
                          child: Text('Melhor sinal'),
                        ),
                      ],
                      child: Chip(
                        avatar: const Icon(Icons.sort, size: 14),
                        label: Text(switch (_sort) {
                          _SourceSort.hierarchy => 'Hierarquia',
                          _SourceSort.quality => 'Qualidade',
                          _SourceSort.size => 'Menor tamanho',
                          _SourceSort.signal => 'Melhor sinal',
                        }, style: const TextStyle(fontSize: 11)),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                    for (final code in langOptions)
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: FilterChip(
                          label: Text(
                            languageByCode(code)?.name ?? code,
                            style: const TextStyle(fontSize: 11),
                          ),
                          visualDensity: VisualDensity.compact,
                          selected: _langFilter.contains(code),
                          onSelected: (sel) => setState(
                            () => sel
                                ? _langFilter.add(code)
                                : _langFilter.remove(code),
                          ),
                        ),
                      ),
                    for (final q in qualityOptions)
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: FilterChip(
                          label: Text(
                            q.label,
                            style: const TextStyle(fontSize: 11),
                          ),
                          visualDensity: VisualDensity.compact,
                          selected: _qualityFilter.contains(q),
                          onSelected: (sel) => setState(
                            () => sel
                                ? _qualityFilter.add(q)
                                : _qualityFilter.remove(q),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            if (hidden > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    const Icon(Icons.filter_alt_outlined, size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _showHidden
                            ? '$hidden fonte(s) fora do seu filtro de '
                                  'qualidade, mostradas mesmo assim.'
                            : '$hidden fonte(s) escondida(s) pelo seu '
                                  'filtro de qualidade.',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    TextButton(
                      onPressed: () =>
                          setState(() => _showHidden = !_showHidden),
                      child: Text(
                        _showHidden
                            ? 'Esconder de novo'
                            : 'Mostrar mesmo assim',
                      ),
                    ),
                  ],
                ),
              ),
            if (visible.isEmpty &&
                !searching &&
                sources.isNotEmpty &&
                (_langFilter.isNotEmpty || _qualityFilter.isNotEmpty))
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Text(
                  'Nenhuma fonte passa nesses filtros — '
                  'desmarque algum pra ver mais.',
                ),
              )
            else if (visible.isEmpty && !searching && hidden == 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Text(
                  streamIdCandidates(widget.item, widget.episode).isEmpty
                      ? 'Este título não tem ID imdb/kitsu no Simkl, '
                            'então não dá pra pedir fontes às extensões.'
                      : 'Nenhuma fonte encontrada nas extensões '
                            'instaladas. Toque em Recarregar pra '
                            'perguntar de novo.',
                ),
              )
            else if (visible.isNotEmpty)
              for (var i = 0; i < visible.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                _sourceTile(context, visible[i]),
              ],
            if (errorsByAddon.isNotEmpty) ...[
              const SizedBox(height: 12),
              for (final e in errorsByAddon.entries)
                Text(
                  '${e.key}: ${e.value}',
                  style: const TextStyle(fontSize: 11, color: Colors.redAccent),
                ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _sourceTile(BuildContext context, StreamSource s) {
    final scheme = Theme.of(context).colorScheme;
    // Tudo que a extensão entregou, sem cortar linha nem repetir:
    // título completo no título; os outros campos embaixo.
    final shown = <String>{s.fullTitle};
    final extraLines = <String>[
      for (final line in [s.name, s.description, s.filename])
        if (line != null && line.trim().isNotEmpty && shown.add(line.trim()))
          line.trim(),
    ];
    final isCurrent =
        widget.current != null &&
        s.url == widget.current!.url &&
        s.addonId == widget.current!.addonId;
    final isLastUsed = _lastUsed?.matches(s) ?? false;
    final meta = [
      if (isCurrent) '▶ tocando agora',
      if (isLastUsed && !isCurrent) '↩ última fonte usada',
      s.addonName,
      s.quality.label,
      s.isP2p ? 'P2P · ${appSettings.torrentMode.label}' : 'HTTP',
      // Seeders só em P2P; fonte HTTP não mostra.
      if (s.isP2p && s.seeders != null) '👤 ${s.seeders} seeders',
      if (s.sizeLabel != null) s.sizeLabel!,
      ...s.languageLabels,
      if (s.fileIdx != null) 'arquivo #${s.fileIdx}',
      if (s.subtitleLangs.isNotEmpty)
        'legendas da fonte: ${s.subtitleLangs.join(', ')}',
    ].join(' · ');
    return Semantics(
      button: true,
      label: 'Fonte ${s.displayTitle}, de ${s.addonName}, ${s.quality.label}',
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        // Logo da extensão quando o manifesto tem; senão genérico.
        // Logo com contraste automático (placa ajustada).
        leading: SizedBox(
          width: 36,
          height: 36,
          child: SmartLogo(
            url: s.addonLogo,
            radius: appSettings.geoRadius(8),
            fallback: Icon(
              s.isP2p ? Icons.hub_outlined : Icons.link,
              color: scheme.primary,
            ),
          ),
        ),
        title: Text(s.fullTitle, style: const TextStyle(fontSize: 13)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(meta, style: const TextStyle(fontSize: 11)),
            for (final line in extraLines)
              Text(
                line,
                style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
              ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isCurrent) Icon(Icons.check, color: scheme.primary, size: 20),
            if (isLastUsed && !isCurrent)
              Icon(Icons.history, color: scheme.primary, size: 18),
            // Download offline: só celular (Android fora da TV) e
            // só fonte HTTP direta — P2P não baixa aqui.
            if (!s.isP2p &&
                s.url != null &&
                isDownloadSupported(
                  isAndroid: Platform.isAndroid,
                  isTvLayout: appSettings.effectiveLayout == LayoutMode.tv,
                ))
              IconButton(
                icon: const Icon(Icons.download_outlined, size: 18),
                tooltip: 'Baixar pra assistir offline',
                onPressed: () => downloadSourceOffline(
                  context,
                  item: widget.item,
                  source: s,
                  episode: widget.episode,
                ),
              ),
            IconButton(
              icon: const Icon(Icons.info_outline, size: 18),
              tooltip: 'Ver todos os dados da fonte',
              onPressed: () => showSourceData(context, s),
            ),
          ],
        ),
        onTap: () {
          if (s.isP2p && !appSettings.torrentEnabled) {
            showSourceData(context, s);
          } else if (_tapHandled) {
            // Clique duplo/repetido não abre dois players.
            return;
          } else if (widget.onChosen != null) {
            _tapHandled = true;
            // Dentro do player: troca sem sair do vídeo.
            widget.onChosen!(s);
          } else {
            _tapHandled = true;
            // Devolve a fonte: quem chamou abre o player (com
            // episódios/próximo) e trata o retorno dele.
            Navigator.of(context).pop(s);
          }
        },
      ),
    );
  }
}

/// Abre o player numa fonte HTTP. Ao passar de ~90%, marca
/// assistido no Simkl se estiver logado. Um player por vez:
/// com um já aberto/abrindo, a chamada é ignorada (PlayerGate).
/// [replaceCurrent] troca a rota do topo (a tela de
/// Engrenagem do player: pula direto pra tela de atalhos e
/// gestos; Voltar retorna ao vídeo (Leandro, 19/12/2026).
void openShortcutSettings(BuildContext context) {
  Navigator.of(context)
      .push(fadeSlideRoute(builder: (_) => const ShortcutSettingsPage()));
}

/// carregamento do _play) pelo player, sem empilhar.
Future<EpisodeItem?> openPlayer(
  BuildContext context,
  MediaItem item,
  StreamSource source,
  EpisodeItem? episode, {
  bool replaceCurrent = false,
  List<EpisodeItem> episodes = const [],
  Set<String> watchedEpisodes = const {},

  /// Quem chamou já pegou o PlayerGate (resolveu a fonte atrás
  /// da tela de carregamento, ex.: canal de extensão): não pega
  /// nem devolve aqui — a trava é de quem chamou, do clique ao
  /// fechamento do player.
  bool gateAlreadyHeld = false,

  /// Próximas fontes da fila automática (pontos da
  /// hierarquia): se a atual cair, o player desce sozinho.
  List<StreamSource> fallbackSources = const [],
}) async {
  if (!gateAlreadyHeld && !PlayerGate.tryEnter()) return null;
  // Treina a relevância dinâmica pelo que assiste (fundo;
  // Home reorganiza só ao sair e voltar).
  appSettings.recordWatchedType(watchedTypeOfItem(item));
  try {
    return await _openPlayerInner(
      context,
      item,
      source,
      episode,
      replaceCurrent: replaceCurrent,
      episodes: episodes,
      watchedEpisodes: watchedEpisodes,
      fallbackSources: fallbackSources,
    );
  } finally {
    if (!gateAlreadyHeld) PlayerGate.leave();
  }
}

Future<EpisodeItem?> _openPlayerInner(
  BuildContext context,
  MediaItem item,
  StreamSource source,
  EpisodeItem? episode, {
  bool replaceCurrent = false,
  List<EpisodeItem> episodes = const [],
  Set<String> watchedEpisodes = const {},
  List<StreamSource> fallbackSources = const [],
}) async {
  // Player externo escolhido: abre em janela própria (MPV/VLC do
  // sistema ou player do aparelho). Ao voltar, progresso só por
  // estimativa do tempo decorrido — perguntamos, sem fingir que
  // sabemos onde ele parou lá dentro.
  if (appSettings.playerEngine != PlayerEngine.internal) {
    // P2P manual com player externo: resolve pra HTTP antes
    // (debrid/servidor/motor local) e mantém a sessão viva
    // enquanto o player de fora toca.
    TorrentResolution? torrentResolution;
    var externalSource = source;
    if (source.isP2p && (source.url == null || source.url!.isEmpty)) {
      if (!appSettings.torrentEnabled) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Torrent/P2P está desligado. Ligue em Configurações '
                '→ Torrent/P2P se quiser usar esta fonte.',
              ),
            ),
          );
        }
        return null;
      }
      final progress = ValueNotifier<String>('Preparando fonte P2P…');
      if (context.mounted) {
        unawaited(
          showDialog<void>(
            context: context,
            barrierDismissible: false,
            builder: (_) => AlertDialog(
              content: Row(
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(width: 16),
                  Expanded(
                    child: ValueListenableBuilder<String>(
                      valueListenable: progress,
                      builder: (_, message, _) => Text(message),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      try {
        torrentResolution = await TorrentResolver(settings: appSettings)
            .resolve(source, onProgress: (m) => progress.value = m);
        externalSource = torrentResolution.source;
      } catch (e) {
        if (context.mounted) {
          Navigator.of(context, rootNavigator: true).pop();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                e is TorrentException
                    ? e.message
                    : 'Não consegui preparar esta fonte P2P.',
              ),
            ),
          );
        }
        return null;
      }
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }
    }
    final start = item.isLive || !appSettings.resumePlayback
        ? null
        : await PlaybackProgress.load(item, episode);
    final session = await launchExternalPlayer(
      engine: appSettings.playerEngine,
      source: externalSource,
      title: displayTitleOf(item),
      start: start,
    );
    await torrentResolution?.dispose?.call();
    if (!context.mounted) return null;
    if (session.error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(session.error!)));
      return null;
    }
    if (item.isLive || session.elapsed < const Duration(seconds: 30)) {
      return null;
    }
    final estimated = (start ?? Duration.zero) + session.elapsed;
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Voltou do player externo'),
        content: Text(
          'Você ficou ~${session.elapsed.inMinutes} min lá fora. '
          'Não tenho como saber exatamente onde parou — pela '
          'estimativa, seria por volta de ${estimated.inMinutes} min. '
          'O que faço com isso?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop('nada'),
            child: const Text('Não salvar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop('progresso'),
            child: const Text('Salvar estimativa'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop('assistido'),
            child: const Text('Marcar assistido'),
          ),
        ],
      ),
    );
    if (choice == 'progresso') {
      await PlaybackProgress.save(item, episode, estimated, Duration.zero);
    } else if (choice == 'assistido') {
      try {
        if (episode != null) {
          await api.setEpisodeWatched(
            item,
            episode,
            true,
            syncToSimkl: !animeTracksOnAniList(item),
          );
          await syncAnimeToAniList(
            item,
            progress: episode.number,
            appStatus: 'watching',
          );
        } else {
          await api.setMovieWatched(item, true);
        }
      } catch (_) {}
    }
    return null;
  }
  if (!context.mounted) return null;
  // Última fonte guardada: próximo episódio prefere a mesma
  // (bingeGroup) e o mesmo episódio pode reusar o link.
  if (!source.isP2p) {
    unawaited(lastSourceCache.rememberFor(item, source, episode: episode));
  }
  final seriesKey = lastSourceTitleKey(item);
  final remembered = appSettings.seriesTrackPreference(seriesKey);
  final route = fadeSlideRoute<EpisodeItem>(
    builder: (_) => PlayerPage(
      item: item,
      source: source,
      fallbackSources: fallbackSources,
      // Fila vazia (link reusado/escolha manual): se cair, o
      // player busca alternativas na hora e desce a hierarquia
      // sozinho mantendo a posição (Leandro, 19/12/2026).
      fallbackLoader: item.isLive
          ? null
          : () async {
              final result = await addonStore.fetchSources(
                item,
                episode,
                appSettings.effectiveSourceMode,
              );
              final http = result.sources.where((src) => !src.isP2p).toList();
              final ordered = filterAndSortSources(
                http,
                allowed: appSettings.allowedQualities,
                hierarchy: appSettings.sourceHierarchy,
                languagePrimary: appSettings.audioPrimary,
                languageSecondary:
                    appSettings.audioSecondary ?? appSettings.subPrimary,
                showHidden: true,
              ).visible;
              return orderSourceAttempts(
                AppSettings.deviceIsTv ? capSourcesForWeakTv(ordered) : ordered,
                hierarchy: appSettings.sourceHierarchy,
                languagePrimary: appSettings.audioPrimary,
                languageSecondary:
                    appSettings.audioSecondary ?? appSettings.subPrimary,
              );
            },
      onSourceChanged: (chosen) {
        if (!chosen.isP2p) {
          unawaited(
            lastSourceCache.rememberFor(item, chosen, episode: episode),
          );
        }
      },
      displayTitle: displayTitleOf(item),
      onOpenShortcutSettings: () => openShortcutSettings(context),
      episode: episode,
      episodes: episodes,
      watchedEpisodes: watchedEpisodes,
      // Abertura/recap/encerramento por base (AniSkip/IntroDB):
      // busca atrás, player abre sem esperar a rede.
      skipSegmentsFuture: item.isLive
          ? null
          : skipSegmentsClient.fetch(
              malId: int.tryParse(item.malId ?? ''),
              episode: episode?.number,
              imdbId: item.imdbId,
              season: episode?.tvdbSeason ?? episode?.season,
            ),
      trackPreference: remembered == null
          ? null
          : PlayerTrackPreference(
              audioLanguage: remembered.audioLanguage,
              audioTitle: remembered.audioTitle,
              subtitleLanguage: remembered.subtitleLanguage,
              subtitleTitle: remembered.subtitleTitle,
              subtitlesOff: remembered.subtitleOff,
            ),
      onTracksChosen: (pref) {
        appSettings.rememberSeriesAudio(
          seriesKey,
          language: pref.audioLanguage,
          title: pref.audioTitle,
        );
        appSettings.rememberSeriesSubtitle(
          seriesKey,
          language: pref.subtitleLanguage,
          title: pref.subtitleTitle,
          off: pref.subtitlesOff,
        );
      },
      subtitlesSearch: item.isLive
          ? null
          : (current) => addonStore.fetchSubtitles(item, episode, current),
      torrentResolver: item.isLive || !appSettings.torrentEnabled
          ? null
          : (source, onProgress) =>
                TorrentResolver(settings: appSettings)
                    .resolve(source, onProgress: onProgress),
      sourcesPanelBuilder: (ctx, current, onChosen, onClose) => SourcesPanel(
        item: item,
        episode: episode,
        current: current,
        onChosen: onChosen,
        onClose: onClose,
        fill: true,
      ),
      onPlaybackPosition: (position, duration) async {
        if (!appSettings.resumePlayback) return;
        await api.savePlaybackPosition(item, episode, position, duration);
      },
      simklResumePercent: item.isLive || !appSettings.resumePlayback
          ? null
          : api.playbackPercent(item, episode),
      onWatched: () async {
        try {
          if (episode != null) {
            await api.setEpisodeWatched(
              item,
              episode,
              true,
              syncToSimkl: !animeTracksOnAniList(item),
            );
            await syncAnimeToAniList(
              item,
              progress: episode.number,
              appStatus: 'watching',
            );
          } else {
            await api.setMovieWatched(item, true);
          }
        } catch (_) {
          // Marcar assistido é best-effort; não interrompe o filme.
        }
      },
    ),
  );
  final navigator = Navigator.of(context);
  if (replaceCurrent) {
    return navigator.pushReplacement(route);
  } else {
    return navigator.push(route);
  }
}

/// Item ao vivo de extensão (canal/esporte): toca DIRETO, sem
/// página de Detalhe vazia de filme/série (Leandro, 17/12/2026).
/// Busca as fontes nas extensões ligadas pelo tipo/id do item e
/// abre a primeira HTTP; sem fonte, avisa sem fingir.
Future<void> openLiveExtensionItem(BuildContext context, MediaItem item) async {
  // Mesmo gate + tela de carregamento do Assistir/canal: a
  // busca da fonte leva segundos e clique repetido (Home,
  // Esportes) disparava várias buscas e empilhava player — a
  // trava só existia no fim, no openPlayer. Agora vale do
  // clique ao fechamento; Voltar/Cancelar descarta o resultado.
  if (!PlayerGate.tryEnter()) return;
  final navigator = Navigator.of(context);
  final loadingRoute = fadeSlideRoute<void>(
    builder: (_) => PlayLoadingPage(
      item: item,
      message: 'Abrindo o canal…',
      displayTitle: displayTitleOf(item),
    ),
  );
  var userCancelled = false;
  var settledByUs = false;
  unawaited(
    navigator.push(loadingRoute).then((_) {
      if (!settledByUs) userCancelled = true;
    }),
  );
  void closeLoading() {
    settledByUs = true;
    if (loadingRoute.isActive) navigator.removeRoute(loadingRoute);
  }

  try {
    final type = item.sourceType ?? 'tv';
    final id = item.sourceId ?? '';
    final all = <StreamSource>[];
    for (final addon in addonStore.enabled) {
      try {
        final sources = await addonStore.client.streams(addon, type, id);
        all.addAll(
          sources.where((s) => !s.isP2p && s.url != null && s.url!.isNotEmpty),
        );
      } catch (_) {}
    }
    final ordered = filterAndSortSources(
      all,
      allowed: appSettings.allowedQualities,
      hierarchy: appSettings.sourceHierarchy,
      languagePrimary: appSettings.audioPrimary,
      languageSecondary: appSettings.audioSecondary ?? appSettings.subPrimary,
      showHidden: true,
    ).visible;
    final autoOrdered = AppSettings.deviceIsTv
        ? capSourcesForWeakTv(ordered)
        : ordered;
    final chosen = autoOrdered.isEmpty ? null : autoOrdered.first;
    closeLoading();
    if (!context.mounted || userCancelled) return;
    if (chosen == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('A extensão não entregou fonte pra este canal agora.'),
        ),
      );
      return;
    }
    await openPlayer(
      context,
      item,
      chosen,
      null,
      gateAlreadyHeld: true,
      fallbackSources: orderSourceAttempts(
        autoOrdered.where((s) => !identical(s, chosen)).toList(),
        hierarchy: appSettings.sourceHierarchy,
        languagePrimary: appSettings.audioPrimary,
        languageSecondary: appSettings.audioSecondary ?? appSettings.subPrimary,
      ),
    );
  } finally {
    closeLoading();
    PlayerGate.leave();
  }
}

/// Todos os dados que a extensão entregou sobre a fonte (botão de
/// informações na folha de Fontes; tocar numa P2P também abre aqui,
/// porque torrent é etapa própria). Valores de headers não são
/// mostrados — podem carregar token.
Future<void> showSourceData(BuildContext context, StreamSource s) {
  final lines = <(String, String)>[
    ('Extensão', s.addonName),
    ('Qualidade detectada', s.quality.label),
    ('Tipo', s.isP2p ? 'P2P (torrent)' : 'HTTP'),
    if (s.isP2p)
      (
        'Torrent/P2P',
        appSettings.torrentEnabled
            ? '${appSettings.torrentMode.label} · escolha manual'
            : 'desligado — ligue em Configurações → Torrent/P2P',
      ),
    if (s.name != null && s.name!.trim().isNotEmpty) ('Nome', s.name!.trim()),
    if (s.title != null && s.title!.trim().isNotEmpty)
      ('Título', s.title!.trim()),
    if (s.description != null && s.description!.trim().isNotEmpty)
      ('Descrição', s.description!.trim()),
    if (s.filename != null && s.filename!.trim().isNotEmpty)
      ('Arquivo', s.filename!.trim()),
    if (s.languageLabels.isNotEmpty)
      ('Áudio/legenda no texto', s.languageLabels.join(', ')),
    if (s.sizeLabel != null) ('Tamanho', s.sizeLabel!),
    if (s.videoSizeBytes != null)
      ('Tamanho exato', '${s.videoSizeBytes} bytes'),
    if (s.isP2p && s.seeders != null) ('Seeders', '${s.seeders}'),
    if (s.fileIdx != null) ('fileIdx', '${s.fileIdx}'),
    if (s.subtitleLangs.isNotEmpty)
      ('Legendas da fonte', s.subtitleLangs.join(', ')),
    if (s.bingeGroup != null) ('Grupo de maratona', s.bingeGroup!),
    if (s.notWebReady)
      (
        'Aviso da extensão',
        'arquivo pode precisar de conversão em player web (notWebReady)',
      ),
    if (s.trackerSources.isNotEmpty) ('Trackers', s.trackerSources.join('\n')),
    if (s.httpHeaders.isNotEmpty)
      ('Headers exigidos', s.httpHeaders.keys.join(', ')),
    if (s.url != null) ('URL', s.url!),
    if (s.infoHash != null) ('infoHash', s.infoHash!),
  ];
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Dados da fonte'),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(s.fullTitle),
            if (s.isP2p) ...[
              const SizedBox(height: 8),
              const Text(
                'Fonte P2P (torrent) entra numa etapa própria; '
                'por ora, os dados dela:',
                style: TextStyle(fontSize: 12),
              ),
            ],
            const SizedBox(height: 12),
            for (final (label, value) in lines) ...[
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
              SelectableText(value, style: const TextStyle(fontSize: 12)),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Fechar'),
        ),
      ],
    ),
  );
}

/// Tela de perfis: limpa, só os cards de usuário (e o de adicionar).
/// Toque troca de perfil (PIN se houver); segurar ou lápis edita.
class ProfilesPage extends StatefulWidget {
  const ProfilesPage({super.key, this.initial = false});

  /// Abertura do app (ou reabertura por ociosidade na TV):
  /// sem botão voltar — ainda não há usuário escolhido pra
  /// onde voltar (Leandro, 22/12/2026). Aberta de dentro do
  /// app, o voltar continua existindo.
  final bool initial;
  @override
  State<ProfilesPage> createState() => _ProfilesPageState();
}

class _ProfilesPageState extends State<ProfilesPage> {
  // Modo editar separado (Leandro, 21/12/2026): um botão só
  // liga o modo; aí tocar num perfil edita aquele perfil.
  // Sem lápis por perfil no caminho das setas do controle.
  bool _editing = false;

  /// Editar (e, dentro da edição, excluir) perfil com PIN
  /// pede o PIN antes: sem isso o lápis/segurar contornava
  /// o PIN — dava pra trocar/remover o PIN e excluir o
  /// perfil de outra pessoa sem saber o código.
  Future<void> _edit(BuildContext context, Profile profile) async {
    if (profile.hasPin) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (_) => PinDialog(profile: profile),
      );
      if (ok != true || !context.mounted) return;
    }
    await showEditProfileDialog(context, profile);
  }

  Future<void> _select(BuildContext context, Profile profile) async {
    if (profile.id == profileStore.activeId) {
      Navigator.of(context).pop();
      return;
    }
    if (profile.hasPin) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (_) => PinDialog(profile: profile),
      );
      if (ok != true || !context.mounted) return;
    }
    await switchProfile(profile.id);
    if (context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final firstRun = profileStore.needsFirstProfile;
    // App zerado: sem voltar pra usuário que não foi criado
    // (Leandro, 19/12/2026) — nem seta, nem voltar do sistema.
    return PopScope(
      canPop: !firstRun && !widget.initial,
      child: Scaffold(
        // Sem título duplicado: o "Quem vai assistir?" é o
        // título central; a barra só carrega o voltar (e no
        // app zerado nem barra tem).
        appBar: firstRun || widget.initial
            ? null
            : AppBar(automaticallyImplyLeading: true),
        body: ListenableBuilder(
          listenable: profileStore,
          builder: (context, _) => Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Quem vai assistir?',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 32),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 24,
                    runSpacing: 24,
                    children: [
                      if (!profileStore.needsFirstProfile)
                        for (final profile in profileStore.profiles)
                          _ProfileCard(
                            emoji: profile.emoji,
                            name: profile.name,
                            subtitle: profile.ageLabel,
                            selected: profile.id == profileStore.activeId,
                            hasPin: profile.hasPin,
                            onTap: () => _editing
                                ? _edit(context, profile)
                                : _select(context, profile),
                          ),
                      _ProfileCard(
                        emoji: '➕',
                        name: 'Novo usuário',
                        subtitle: '',
                        selected: false,
                        onTap: () async {
                          final created = await showCreateProfileDialog(
                            context,
                          );
                          if (created != null && context.mounted) {
                            await switchProfile(created.id);
                            if (context.mounted) Navigator.of(context).pop();
                          }
                        },
                      ),
                    ],
                  ),
                  if (!profileStore.needsFirstProfile) ...[
                    const SizedBox(height: 32),
                    OutlinedButton.icon(
                      onPressed: () => setState(() => _editing = !_editing),
                      icon: Icon(_editing ? Icons.check : Icons.edit_outlined),
                      label: Text(_editing ? 'Pronto' : 'Editar perfis'),
                    ),
                    if (_editing)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text('Toque num perfil para editar.'),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileCard extends StatefulWidget {
  const _ProfileCard({
    required this.emoji,
    required this.name,
    required this.subtitle,
    required this.selected,
    required this.onTap,
    this.hasPin = false,
  });
  final String emoji;
  final String name;
  final String subtitle;
  final bool selected;
  final bool hasPin;
  final VoidCallback onTap;

  @override
  State<_ProfileCard> createState() => _ProfileCardState();
}

class _ProfileCardState extends State<_ProfileCard> {
  bool _highlight = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = appSettings.geoRadius(16);
    // TV (Leandro, 21/12/2026): sem lápis/botão de editar no card
    // (entrava no caminho das setas); editar é o modo separado
    // "Editar perfis". Pros lados anda só entre usuários.
    return SizedBox(
      width: 150,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            children: [
              // Uma fonte só de foco (0.1.8): overlay clareado
              // exato da moldura; a borda antiga de foco saiu
              // (aparecia círculo clareado + borda ao mesmo
              // tempo). Borda só marca o perfil ativo quando
              // ele NÃO está focado. Sem escala na TV.
              AnimatedScale(
                scale: _highlight && !appSettings.isTvLayout ? 1.05 : 1,
                duration: appSettings.isTvLayout
                    ? Duration.zero
                    : const Duration(milliseconds: 150),
                child: TvFocusFrame(
                  exactRadius: radius,
                  child: Card(
                    margin: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(radius),
                      side: widget.selected && !_highlight
                          ? BorderSide(color: scheme.primary, width: 2)
                          : BorderSide.none,
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(radius),
                      // InkWell transparente: quem clareia é a
                      // moldura, sem segundo destaque por cima.
                      focusColor: Colors.transparent,
                      hoverColor: Colors.transparent,
                      splashColor: Colors.transparent,
                      highlightColor: Colors.transparent,
                      onTap: widget.onTap,
                      onHover: (v) => setState(() => _highlight = v),
                      onFocusChange: (v) => setState(() => _highlight = v),
                      child: SizedBox(
                        width: 150,
                        height: 150,
                        child: Center(
                          child: Text(
                            widget.emoji,
                            style: const TextStyle(fontSize: 64),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  widget.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (widget.hasPin) ...[
                const SizedBox(width: 4),
                const Icon(Icons.lock_outline, size: 16),
              ],
            ],
          ),
          if (widget.subtitle.isNotEmpty)
            Text(
              widget.subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12),
            ),
        ],
      ),
    );
  }
}

class PinDialog extends StatefulWidget {
  const PinDialog({super.key, required this.profile});
  final Profile profile;
  @override
  State<PinDialog> createState() => PinDialogState();
}

class PinDialogState extends State<PinDialog> {
  String _pin = '';
  bool _error = false;

  void _digit(String d) {
    if (_pin.length >= 8) return;
    setState(() {
      _pin += d;
      _error = false;
    });
  }

  void _backspace() {
    if (_pin.isEmpty) return;
    setState(() {
      _pin = _pin.substring(0, _pin.length - 1);
      _error = false;
    });
  }

  void _confirm() {
    if (widget.profile.checkPin(_pin)) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _error = true;
        _pin = '';
      });
    }
  }

  Widget _key(String label, VoidCallback? onPressed, {IconData? icon}) {
    return SizedBox(
      width: 72,
      height: 56,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(appSettings.geoRadius(12)),
          ),
        ),
        child: icon != null
            ? Icon(icon, size: 22)
            : Text(label, style: const TextStyle(fontSize: 22)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(
        '${widget.profile.emoji} ${widget.profile.name}',
        textAlign: TextAlign.center,
      ),
      content: Focus(
        autofocus: true,
        onKeyEvent: (node, event) {
          if (event is! KeyDownEvent) return KeyEventResult.ignored;
          final key = event.logicalKey;
          final label = key.keyLabel;
          if (label.length == 1 && '0123456789'.contains(label)) {
            _digit(label);
            return KeyEventResult.handled;
          }
          if (key == LogicalKeyboardKey.backspace ||
              key == LogicalKeyboardKey.delete) {
            _backspace();
            return KeyEventResult.handled;
          }
          if (key == LogicalKeyboardKey.enter ||
              key == LogicalKeyboardKey.numpadEnter) {
            _confirm();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('PIN do perfil', style: theme.textTheme.bodyMedium),
            const SizedBox(height: 16),
            // Bolinhas do PIN digitado (sem campo de texto:
            // o teclado da TV nunca abre).
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < 8; i++)
                  Container(
                    width: 14,
                    height: 14,
                    margin: const EdgeInsets.symmetric(horizontal: 5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < _pin.length
                          ? theme.colorScheme.primary
                          : theme.colorScheme.surfaceContainerHighest,
                      border: Border.all(
                        color: theme.colorScheme.outlineVariant,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 20,
              child: _error
                  ? Text(
                      'PIN incorreto',
                      style: TextStyle(color: theme.colorScheme.error),
                    )
                  : null,
            ),
            const SizedBox(height: 8),
            for (final row in const [
              ['1', '2', '3'],
              ['4', '5', '6'],
              ['7', '8', '9'],
            ]) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final d in row) ...[
                    _key(d, () => _digit(d)),
                    if (d != row.last) const SizedBox(width: 12),
                  ],
                ],
              ),
              const SizedBox(height: 12),
            ],
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _key('', _backspace, icon: Icons.backspace_outlined),
                const SizedBox(width: 12),
                _key('0', () => _digit('0')),
                const SizedBox(width: 12),
                _key('', _pin.isEmpty ? null : _confirm, icon: Icons.check),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
      ],
    );
  }
}

/// MODELO: FormularioDePerfil — criar usuário e editar
/// perfil são a MESMA janela flutuante compacta (Leandro,
/// 19/12/2026: a tela de novo usuário ficou muito boa, a de
/// editar antiga descarta). Sem linha de título: o botão diz
/// Criar usuário ou Salvar. Conectar o Simkl fica em destaque
/// acima do nome e puxa nome + maioridade da conta. Na
/// criação o login fica num prefixo temporário e só vira do
/// perfil novo ao salvar — cancelar não deixa token solto.
Future<Profile?> showCreateProfileDialog(BuildContext context) {
  return showDialog<Profile>(
    context: context,
    builder: (_) => const ProfileEditPage(),
  );
}

Future<Profile?> showEditProfileDialog(BuildContext context, Profile profile) {
  return showDialog<Profile>(
    context: context,
    builder: (_) => ProfileEditPage(profile: profile),
  );
}

class ProfileEditPage extends StatefulWidget {
  const ProfileEditPage({super.key, this.profile});
  final Profile? profile;
  @override
  State<ProfileEditPage> createState() => _ProfileEditPageState();
}

class _ProfileEditPageState extends State<ProfileEditPage> {
  static const _pendingPrefix = 'pending_profile_';
  late final _name = TextEditingController(text: widget.profile?.name ?? '');
  final _pin = TextEditingController();
  late String _emoji = widget.profile?.emoji ?? '🍺';
  late bool _kid = widget.profile?.kid ?? false;
  late int _ageCeiling = widget.profile?.ageCeiling ?? 0;
  late bool _hideAdult = widget.profile?.hideAdult ?? true;
  late bool _usePin = widget.profile?.hasPin ?? false;
  String? _pinError;
  bool _connecting = false;
  bool _connected = false;
  String? _connectError;

  /// Grupo de rostinhos aberto (null = minimizado, só os dois
  /// rostos base). Editando perfil que já usa rostinho, abre
  /// no grupo dele pra seleção aparecer.
  late String? _faceGroup = profileFacesMale.contains(_emoji)
      ? 'm'
      : profileFacesFemale.contains(_emoji)
      ? 'f'
      : null;

  bool get _editing => widget.profile != null;

  /// TV fraca: grade de emojis nasce recolhida (20 emojis
  /// coloridos + teclado do sistema estouravam a memória da
  /// TCL e o app reiniciava na criação, 21/12/2026).
  bool _iconsOpen = false;

  @override
  void initState() {
    super.initState();
    if (appSettings.isTvLayout) {
      // Libera capas decodificadas antes do diálogo/teclado.
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _pin.dispose();
    super.dispose();
  }

  Future<void> _restoreAuth() =>
      simklAuth.loadForProfile(profileStore.activeId);

  Future<void> _clearPending() async {
    final prefs = await SharedPreferences.getInstance();
    for (final k in [
      'simkl_access_token',
      'simkl_refresh_token',
      'simkl_token_expires_at',
    ]) {
      await prefs.remove('$_pendingPrefix$k');
    }
  }

  Future<void> _connectSimkl() async {
    setState(() {
      _connecting = true;
      _connectError = null;
    });
    try {
      if (!_editing) await _clearPending();
      // Criando: prefixo temporário. Editando: direto no
      // prefixo deste perfil (é a conta dele).
      simklAuth.keyPrefix = _editing
          ? (widget.profile!.id == ProfileStore.defaultId
                ? ''
                : 'profile_${widget.profile!.id}_')
          : _pendingPrefix;
      await simklAuth.load();
      if (!mounted) return;
      await loginSimklQrOrBrowser(context);
      final info = await api.userAccountInfo();
      if (!mounted) return;
      setState(() {
        _connected = true;
        final name = info?.name;
        if (name != null && _name.text.trim().isEmpty) _name.text = name;
        // Maioridade da conta aplica sozinha quando conhecida.
        if (info?.adult == true) {
          _kid = false;
        } else if (info?.adult == false) {
          _kid = true;
          final age = info?.age;
          _ageCeiling = age == null
              ? 16
              : age >= 16
              ? 16
              : age >= 14
              ? 14
              : age >= 12
              ? 12
              : age >= 10
              ? 10
              : 0;
        }
      });
    } catch (e) {
      if (!_editing) await _clearPending();
      if (mounted) setState(() => _connectError = e.toString());
    } finally {
      await _restoreAuth();
      if (mounted) setState(() => _connecting = false);
    }
  }

  Future<void> _cancel() async {
    if (!_editing) await _clearPending();
    await _restoreAuth();
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _save() async {
    final pinText = _pin.text.trim();
    final existing = widget.profile;
    final keepsCurrentPin =
        existing != null && existing.hasPin && pinText.isEmpty;
    if (_usePin && !keepsCurrentPin && !isValidProfilePin(pinText)) {
      setState(() => _pinError = 'PIN precisa ter de 4 a 8 números.');
      return;
    }
    final Profile profile;
    if (existing == null) {
      profile = await profileStore.create(
        name: _name.text,
        emoji: _emoji,
        kid: _kid,
        ageCeiling: _ageCeiling,
        pin: _usePin ? pinText : null,
        hideAdult: _hideAdult,
      );
      if (_connected) {
        // Token temporário vira do perfil novo.
        final prefs = await SharedPreferences.getInstance();
        final prefix = profile.id == ProfileStore.defaultId
            ? ''
            : 'profile_${profile.id}_';
        for (final k in [
          'simkl_access_token',
          'simkl_refresh_token',
          'simkl_token_expires_at',
        ]) {
          final v = prefs.get('$_pendingPrefix$k');
          if (v is String) await prefs.setString('$prefix$k', v);
          if (v is int) await prefs.setInt('$prefix$k', v);
        }
        await _clearPending();
      }
    } else {
      profile = existing.copyWith(
        name: _name.text.trim().isEmpty ? existing.name : _name.text.trim(),
        emoji: _emoji,
        kid: _kid,
        ageCeiling: _kid ? _ageCeiling : null,
        clearAgeCeiling: !_kid,
        pinHash: _usePin && pinText.isNotEmpty
            ? Profile.hashPin(existing.id, pinText)
            : null,
        clearPin: !_usePin,
        hideAdult: _hideAdult,
      );
      await profileStore.update(profile);
    }
    await _restoreAuth();
    if (mounted) Navigator.of(context).pop(profile);
  }

  Future<void> _delete() async {
    final profile = widget.profile!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Excluir ${profile.name}?'),
        content: const Text(
          'O perfil, o tema dele e o login Simkl dele somem deste aparelho.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final wasActive = profile.id == profileStore.activeId;
    final deleted = await profileStore.delete(profile.id);
    if (deleted && wasActive) await switchProfile(profileStore.activeId);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final width = (MediaQuery.sizeOf(context).width - 48).clamp(280.0, 400.0);
    return AlertDialog(
      content: SizedBox(
        width: width,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: Text(_emoji, style: const TextStyle(fontSize: 44))),
              const SizedBox(height: 8),
              if (appSettings.isTvLayout)
                Center(
                  child: TextButton.icon(
                    key: const ValueKey('profile-icons-toggle'),
                    onPressed: () => setState(() => _iconsOpen = !_iconsOpen),
                    icon: Icon(
                      _iconsOpen ? Icons.expand_less : Icons.expand_more,
                    ),
                    label: Text(
                      _iconsOpen ? 'Fechar ícones' : 'Escolher ícone',
                    ),
                  ),
                ),
              if (!appSettings.isTvLayout || _iconsOpen) ...[
                // Ícones em círculos; selecionado = borda verde
                // destacada, sem setinha (Leandro, 19/12/2026).
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final e in profileEmojis)
                      Semantics(
                        button: true,
                        selected: _emoji == e,
                        label: 'Ícone $e',
                        child: TvFocusFrame(
                          exactRadius: appSettings.geoRadius(999),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => setState(() => _emoji = e),
                            child: Container(
                              key: ValueKey('profile-emoji-$e'),
                              width: 44,
                              height: 44,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: _emoji == e
                                    ? scheme.primaryContainer
                                    : scheme.surfaceContainerHighest,
                                border: Border.all(
                                  color: _emoji == e
                                      ? scheme.primary
                                      : Colors.transparent,
                                  width: 3,
                                ),
                              ),
                              child: Text(
                                e,
                                style: const TextStyle(fontSize: 19),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              // Dois rostos base; clicar abre as variações de
              // idade/cor daquele grupo (minimizado por padrão).
              Row(
                children: [
                  for (final (group, face, label) in [
                    ('m', '👨', 'Masculino'),
                    ('f', '👩', 'Feminino'),
                  ]) ...[
                    Expanded(
                      child: OutlinedButton.icon(
                        key: ValueKey('profile-face-base-$group'),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          side: _faceGroup == group
                              ? BorderSide(color: scheme.primary, width: 2)
                              : null,
                        ),
                        onPressed: () => setState(
                          () => _faceGroup = _faceGroup == group ? null : group,
                        ),
                        icon: Text(face, style: const TextStyle(fontSize: 18)),
                        label: Text(label),
                      ),
                    ),
                    if (group == 'm') const SizedBox(width: 8),
                  ],
                ],
              ),
              if (_faceGroup != null) ...[
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final e
                        in _faceGroup == 'm'
                            ? profileFacesMale
                            : profileFacesFemale)
                      Semantics(
                        button: true,
                        selected: _emoji == e,
                        label: 'Rostinho $e',
                        child: TvFocusFrame(
                          exactRadius: appSettings.geoRadius(999),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => setState(() => _emoji = e),
                            child: Container(
                              key: ValueKey('profile-face-$e'),
                              width: 44,
                              height: 44,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: _emoji == e
                                    ? scheme.primaryContainer
                                    : scheme.surfaceContainerHighest,
                                border: Border.all(
                                  color: _emoji == e
                                      ? scheme.primary
                                      : Colors.transparent,
                                  width: 3,
                                ),
                              ),
                              child: Text(
                                e,
                                style: const TextStyle(fontSize: 19),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              // Simkl em destaque, acima do nome: é um app de
              // rastrear com a conta, não um extra no fim.
              SizedBox(
                width: double.infinity,
                height: 52,
                child: _connected
                    ? OutlinedButton.icon(
                        onPressed: null,
                        icon: const Icon(Icons.check_circle_outline, size: 20),
                        label: const Text('Simkl conectado'),
                      )
                    : FilledButton.tonalIcon(
                        key: const ValueKey('profile-connect-simkl'),
                        onPressed: _connecting ? null : _connectSimkl,
                        icon: _connecting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.key_outlined, size: 20),
                        label: Text(
                          _connecting
                              ? 'Abrindo o navegador…'
                              : _editing
                              ? 'Conectar Simkl neste perfil'
                              : 'Conectar Simkl já na criação',
                        ),
                      ),
              ),
              if (_connectError != null) ...[
                const SizedBox(height: 8),
                Text(
                  _connectError!,
                  style: TextStyle(fontSize: 12, color: scheme.error),
                ),
              ],
              const SizedBox(height: 12),
              TvTextField(
                controller: _name,
                autofocus: !_editing && !appSettings.isTvLayout,
                decoration: const InputDecoration(
                  labelText: 'Nome',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Adulto')),
                    ButtonSegment(value: true, label: Text('Infantil')),
                  ],
                  selected: {_kid},
                  onSelectionChanged: (v) => setState(() => _kid = v.first),
                ),
              ),
              if (_kid) ...[
                const SizedBox(height: 8),
                // Idades numa linha só (só números, Livre por
                // extenso) — nada quebrando pra baixo.
                Row(
                  children: [
                    for (final age in [0, 10, 12, 14, 16]) ...[
                      Expanded(
                        child: ChoiceChip(
                          label: SizedBox(
                            width: double.infinity,
                            child: Text(
                              age == 0 ? 'Livre' : '$age',
                              textAlign: TextAlign.center,
                            ),
                          ),
                          selected: _ageCeiling == age,
                          visualDensity: VisualDensity.compact,
                          showCheckmark: false,
                          onSelected: (_) => setState(() => _ageCeiling = age),
                        ),
                      ),
                      if (age != 16) const SizedBox(width: 6),
                    ],
                  ],
                ),
              ],
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text(
                  'Esconder conteúdo adulto das recomendações',
                  style: TextStyle(fontSize: 13),
                ),
                value: _kid || _hideAdult,
                onChanged: _kid ? null : (v) => setState(() => _hideAdult = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text(
                  'PIN para entrar neste perfil',
                  style: TextStyle(fontSize: 13),
                ),
                value: _usePin,
                onChanged: (v) => setState(() => _usePin = v),
              ),
              if (_usePin)
                TvTextField(
                  controller: _pin,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  maxLength: 8,
                  onChanged: (_) {
                    if (_pinError != null) setState(() => _pinError = null);
                  },
                  decoration: InputDecoration(
                    labelText: _editing && widget.profile!.hasPin
                        ? 'Novo PIN (vazio mantém o atual)'
                        : 'PIN (4 a 8 números)',
                    errorText: _pinError,
                    isDense: true,
                  ),
                ),
              if (_editing && profileStore.profiles.length > 1) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _delete,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Excluir perfil'),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _cancel, child: const Text('Cancelar')),
        FilledButton(
          onPressed: _save,
          child: Text(_editing ? 'Salvar' : 'Criar usuário'),
        ),
      ],
    );
  }
}

/// Carrosséis de catálogo de extensão ligados neste perfil
/// (Configurações → Extensões). Esporte vira card horizontal com
/// capa dividida, escudos, placar (se a extensão mandar) e AO VIVO.
/// Um carrossel de catálogo de extensão na Home (opt-in por
/// perfil, na ordem do gerenciador da tela inicial).

/// Altura reservada de fileira carregando (Home estática:
/// nada pula quando o dado chega).
enum HomeRowKind { carousel, streaming, sports }

/// Altura reservada EXATA da fileira carregada (0.0.63):
/// placeholder maior/menor fazia a Home pular sobe/desce em
/// loop ao rolar — fileira fora da tela voltava como reserva
/// e encolhia/crescia ao carregar (streaming/esporte).
double homeRowPlaceholderHeight(
  BuildContext context, {
  HomeRowKind kind = HomeRowKind.carousel,
}) {
  final wide = switch (appSettings.effectiveLayout) {
    LayoutMode.pc || LayoutMode.tv => true,
    LayoutMode.phone => false,
    LayoutMode.auto => MediaQuery.sizeOf(context).width >= 720,
  };
  final sideHeader = wide && appSettings.homeSideHeader;
  final cardW = wide ? 150.0 : 118.0;
  final body = switch (kind) {
    HomeRowKind.carousel => posterCardHeight(
      cardW,
      CardImageFormat.poster,
      compact: appSettings.compactCard,
    ),
    HomeRowKind.streaming => 132.0,
    HomeRowKind.sports => 168.0,
  };
  // Cabeçalho lateral: só respiro de cima. Sem ele: título
  // (18 + linha ~24 + 8) acima da lista.
  return body + (sideHeader ? 14 : 50);
}

/// Carrossel de serviços de streaming da Home: logos do onde
/// assistir (TMDB, Brasil), favoritos primeiro (teto 20),
/// tag lateral igual aos demais carrosséis; clicar no título
/// ou "abrir grade completa" abre a grade com TODOS.
class _StreamingRow extends StatefulWidget {
  const _StreamingRow({super.key});
  @override
  State<_StreamingRow> createState() => _StreamingRowState();
}

class _StreamingRowState extends State<_StreamingRow>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  List<WatchProviderInfo>? _providers;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final cache = await loadHomeRowCache('tmdb:streaming');
    final cached = decodeProviders(cache.raw);
    if (mounted && cached.isNotEmpty) {
      setState(() {
        _providers = cached;
        _done = true;
      });
    }
    if (!homeRowCacheStale(cache.at) && cached.isNotEmpty) return;
    if (!tmdbAvailable) {
      if (mounted) setState(() => _done = true);
      return;
    }
    try {
      final providers = await TmdbApi(tmdbKeyNotifier.value.trim())
          .watchProviders(language: titleTmdbLanguage);
      final all = providers.where((p) => p.providerId != null).toList();
      if (all.isNotEmpty) {
        unawaited(saveHomeRowCache('tmdb:streaming', encodeProviders(all)));
      }
      if (mounted) {
        setState(() {
          if (all.isNotEmpty) _providers = all;
          _done = true;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _done = true);
    }
  }

  void _openGrid() {
    final all = _providers ?? const <WatchProviderInfo>[];
    Navigator.of(
      context,
    ).push(fadeSlideRoute(builder: (_) => StreamingGridPage(providers: all)));
  }

  void _openMenu([Offset? point, Rect? anchor]) => showCarouselMenu(
    context,
    rowKey: 'tmdb:streaming',
    title: 'Serviços de streaming',
    items: const [],
    anchorPoint: point,
    anchor: anchor,
    onOpenGrid: _openGrid,
  );

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final providers = _providers;
    if (providers == null) {
      return _done
          ? const SizedBox.shrink()
          : SizedBox(
              height: homeRowPlaceholderHeight(
                context,
                kind: HomeRowKind.streaming,
              ),
            );
    }
    if (providers.isEmpty) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: appSettings,
      builder: (context, _) {
        final shown = orderProvidersForHome(
          providers,
          appSettings.favoriteProviders,
        );
        final wide = switch (appSettings.effectiveLayout) {
          LayoutMode.pc || LayoutMode.tv => true,
          LayoutMode.phone => false,
          LayoutMode.auto => MediaQuery.sizeOf(context).width >= 720,
        };
        final sideHeader = wide && appSettings.homeSideHeader;
        final list = SizedBox(
          height: 132,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: sideHeader ? 4 : 12),
            itemCount: shown.length + (providers.length > shown.length ? 1 : 0),
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              if (i >= shown.length) {
                return SizedBox(
                  width: 104,
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Material(
                      color: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(
                        appSettings.geoRadius(12),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        key: const ValueKey('streaming-see-all'),
                        onTap: _openGrid,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.grid_view_outlined,
                              size: 28,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Ver tudo',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            Text(
                              '${providers.length} serviços',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }
              return ProviderTile(provider: shown[i]);
            },
          ),
        );
        if (sideHeader) {
          return Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                CarouselSideHeader(
                  title: 'Serviços de streaming',
                  count: providers.length,
                  pinned: appSettings.isHomeRowPinned('tmdb:streaming'),
                  onOpen: _openGrid,
                  onOptions: _openMenu,
                ),
                Expanded(child: list),
              ],
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 18, 12, 8),
              child: InkWell(
                onTap: _openGrid,
                onLongPress: () => _openMenu(null, anchorRectOf(context)),
                onSecondaryTapDown: (d) => _openMenu(d.globalPosition),
                borderRadius: BorderRadius.circular(appSettings.geoRadius(6)),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Serviços de streaming',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Icon(Icons.chevron_right, size: 18),
                  ],
                ),
              ),
            ),
            list,
          ],
        );
      },
    );
  }
}

/// Fileira de títulos via TMDB (Populares): mesmo molde das
/// de extensão, título padronizado, só com chave.

class _TmdbCatalogRow extends StatefulWidget {
  const _TmdbCatalogRow({super.key, required this.rowKey, required this.kind});
  final String rowKey;
  final String kind; // movie | tv
  @override
  State<_TmdbCatalogRow> createState() => _TmdbCatalogRowState();
}

class _TmdbCatalogRowState extends State<_TmdbCatalogRow>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  List<MediaItem>? _items;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final cache = await loadHomeRowCache(widget.rowKey);
    final cached = decodeHomeRowItems(cache.raw);
    if (mounted && cached.isNotEmpty) {
      setState(() {
        _items = cached;
        _done = true;
      });
    }
    if (!homeRowCacheStale(cache.at) && cached.isNotEmpty) return;
    if (!tmdbAvailable) {
      if (mounted) setState(() => _done = true);
      return;
    }
    try {
      final r = await TmdbApi(tmdbKeyNotifier.value.trim())
          .discoverPopular(widget.kind, language: titleTmdbLanguage);
      final items = r.titles.map(mediaItemOfTmdbTitle).take(30).toList();
      if (items.isNotEmpty) {
        unawaited(saveHomeRowCache(widget.rowKey, encodeHomeRowItems(items)));
        unawaited(localBase.remember(items));
      }
      if (mounted) {
        setState(() {
          if (items.isNotEmpty) _items = items;
          _done = true;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _done = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final items = _items;
    if (items == null) {
      return _done
          ? const SizedBox.shrink()
          : SizedBox(height: homeRowPlaceholderHeight(context));
    }
    final visible = items.where(profileStore.active.allowsItem).toList();
    if (visible.isEmpty) return const SizedBox.shrink();
    return _Carousel(
      title: tmdbRowLabels[widget.rowKey] ?? widget.rowKey,
      rowKey: widget.rowKey,
      items: visible,
    );
  }
}

class _ExtensionCatalogRow extends StatefulWidget {
  const _ExtensionCatalogRow({super.key, required this.rowKey});
  final String rowKey; // addonId|tipo|catalogo
  @override
  State<_ExtensionCatalogRow> createState() => _ExtensionCatalogRowState();
}

class _ExtensionCatalogRowState extends State<_ExtensionCatalogRow>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  ({String title, bool sports, List<MediaItem> items})? _row;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    // Salvo localmente primeiro: voltar pra Home mostra na
    // hora; a renovação roda pelo fundo e só troca o conteúdo
    // quando chega — nunca esvazia a fileira.
    final cache = await loadHomeRowCache('ext:${widget.rowKey}');
    final cachedItems = decodeHomeRowItems(cache.raw);
    final parts = widget.rowKey.split('|');
    if (parts.length != 3) {
      if (mounted) setState(() => _done = true);
      return;
    }
    for (final addon in addonStore.enabled) {
      if (addon.manifest.id != parts[0]) continue;
      for (final catalog in addon.manifest.catalogs) {
        if (catalog.type != parts[1] || catalog.id != parts[2]) continue;
        final title = '${addon.manifest.name} · ${catalog.name ?? catalog.id}';
        final sports = isSportsCatalog(catalog);
        if (mounted && cachedItems.isNotEmpty) {
          setState(() {
            _row = (title: title, sports: sports, items: cachedItems);
            _done = true;
          });
        }
        if (!homeRowCacheStale(cache.at) && cachedItems.isNotEmpty) return;
        try {
          final metas = await addonStore.client.catalog(
            addon,
            catalog.type,
            catalog.id,
          );
          final items = metas
              .map(
                (m) => mediaItemFromMeta(
                  m,
                  sports: sports,
                  liveCatalog: isLiveCatalog(catalog),
                ),
              )
              .where((i) => i.title.isNotEmpty)
              .take(30)
              .toList();
          if (items.isNotEmpty) {
            unawaited(
              saveHomeRowCache(
                'ext:${widget.rowKey}',
                encodeHomeRowItems(items),
              ),
            );
          }
          if (mounted) {
            setState(() {
              if (items.isNotEmpty) {
                _row = (title: title, sports: sports, items: items);
              }
              _done = true;
            });
          }
        } catch (_) {
          // Catálogo fora do ar: fica o salvo localmente.
          if (mounted) setState(() => _done = true);
        }
        return;
      }
    }
    if (mounted) setState(() => _done = true);
  }

  bool _isSportsRow() {
    final parts = widget.rowKey.split('|');
    if (parts.length != 3) return false;
    for (final addon in addonStore.enabled) {
      if (addon.manifest.id != parts[0]) continue;
      for (final catalog in addon.manifest.catalogs) {
        if (catalog.type == parts[1] && catalog.id == parts[2]) {
          return isSportsCatalog(catalog);
        }
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final row = _row;
    if (row == null) {
      return _done
          ? const SizedBox.shrink()
          : SizedBox(
              height: homeRowPlaceholderHeight(
                context,
                kind: _isSportsRow()
                    ? HomeRowKind.sports
                    : HomeRowKind.carousel,
              ),
            );
    }
    return row.sports
        ? _SportsCarousel(
            title: row.title,
            items: row.items,
            rowKey: 'ext:${widget.rowKey}',
          )
        : _Carousel(
            title: row.title,
            items: row.items,
            rowKey: 'ext:${widget.rowKey}',
          );
  }
}

class _SportsCarousel extends StatelessWidget {
  const _SportsCarousel({
    required this.title,
    required this.items,
    this.rowKey,
  });
  final String title;
  final List<MediaItem> items;
  final String? rowKey;

  @override
  Widget build(BuildContext context) {
    final wide = switch (appSettings.effectiveLayout) {
      LayoutMode.pc || LayoutMode.tv => true,
      LayoutMode.phone => false,
      LayoutMode.auto => MediaQuery.sizeOf(context).width >= 720,
    };
    final sideHeader = wide && appSettings.homeSideHeader;
    void openGrid() => Navigator.of(context).push(
      fadeSlideRoute(
        builder: (_) => CarouselGridPage(title: title, items: items),
      ),
    );
    void openMenu([Offset? anchorPoint, Rect? anchor]) {
      if (rowKey == null) return;
      showCarouselMenu(
        context,
        rowKey: rowKey!,
        title: title,
        items: items,
        anchorPoint: anchorPoint,
        anchor: anchor,
      );
    }

    // Mesmo limite da Home: 20 + card "Ver tudo" no fim.
    final shown = items.length > 20 ? 20 : items.length;
    final hasMore = items.length > 20;
    final list = ArrowCarousel(
      height: 168,
      child: (controller) => ListView.separated(
        controller: controller,
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: sideHeader ? 4 : 12),
        itemCount: shown + (hasMore ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, i) => CarouselEndStop(
          isFirst: i == 0 && !sideHeader,
          isLast: i == shown + (hasMore ? 1 : 0) - 1,
          child: i >= shown
              ? SizedBox(
                  width: 260,
                  child: Material(
                    color: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(
                      appSettings.geoRadius(12),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: const ValueKey('carousel-see-all'),
                      onTap: openGrid,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.grid_view_outlined,
                            size: 32,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Ver tudo',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text('${items.length} itens'),
                        ],
                      ),
                    ),
                  ),
                )
              : _SportsCard(item: items[i], rowKey: rowKey),
        ),
      ),
    );
    if (sideHeader) {
      return Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            CarouselSideHeader(
              title: title,
              count: items.length,
              pinned: rowKey != null && appSettings.isHomeRowPinned(rowKey!),
              onOpen: openGrid,
              onOptions: rowKey == null ? null : openMenu,
            ),
            Expanded(child: list),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 18, 12, 8),
          child: InkWell(
            onTap: openGrid,
            onLongPress: rowKey == null
                ? null
                : () => openMenu(null, anchorRectOf(context)),
            onSecondaryTapDown: rowKey == null
                ? null
                : (d) => openMenu(d.globalPosition),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Icon(Icons.chevron_right, size: 18),
              ],
            ),
          ),
        ),
        list,
      ],
    );
  }
}

/// Card de esporte: capa horizontal dividida na diagonal nas cores
/// dos times (quando a extensão entrega), escudos nas pontas,
/// placar no centro e selo AO VIVO. Sem dados, capa e título só.
class _SportsCard extends StatelessWidget {
  const _SportsCard({required this.item, this.rowKey});
  final MediaItem item;
  final String? rowKey;

  @override
  Widget build(BuildContext context) {
    final cover = item.fanartUrl ?? item.posterUrl;
    return SizedBox(
      width: 260,
      child: InkWell(
        borderRadius: BorderRadius.circular(appSettings.geoRadius(12)),
        onTap: () {
          if (rowKey != null) appSettings.recordHomeRowUse(rowKey!);
          openLiveExtensionItem(context, item);
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(appSettings.geoRadius(12)),
              child: SizedBox(
                height: 128,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (item.homeColor != null || item.awayColor != null)
                      CustomPaint(
                        painter: _DiagonalPainter(
                          Color(item.homeColor ?? 0xFF1B5E20),
                          Color(item.awayColor ?? 0xFF263238),
                        ),
                      )
                    else if (cover != null)
                      // Sem fanart, a "capa" é o logo do canal:
                      // formato original contido sobre fundo
                      // neutro, sem cortar. Fanart recorta.
                      ColoredBox(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        child: Padding(
                          padding: EdgeInsets.all(
                            item.fanartUrl == null ? 12 : 0,
                          ),
                          child: Image.network(
                            cover,
                            fit: item.fanartUrl == null
                                ? BoxFit.contain
                                : BoxFit.cover,
                            cacheWidth: 520,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                      )
                    else
                      ColoredBox(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                      ),
                    if (cover != null &&
                        (item.homeColor != null || item.awayColor != null))
                      Opacity(
                        opacity: 0.35,
                        child: Image.network(
                          cover,
                          fit: BoxFit.cover,
                          cacheWidth: 520,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                    if (item.homeCrest != null)
                      Positioned(
                        left: 12,
                        top: 34,
                        child: _crest(item.homeCrest!),
                      ),
                    if (item.awayCrest != null)
                      Positioned(
                        right: 12,
                        top: 34,
                        child: _crest(item.awayCrest!),
                      ),
                    if (item.liveScore != null)
                      Center(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(
                              appSettings.geoRadius(8),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            child: Text(
                              item.liveScore!,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (item.isLive)
                      Positioned(
                        left: 8,
                        top: 8,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Colors.red.shade700,
                            borderRadius: BorderRadius.circular(
                              appSettings.geoRadius(4),
                            ),
                          ),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            child: Text(
                              'AO VIVO',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              displayTitleOf(item),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }

  Widget _crest(String url) => Image.network(
    url,
    width: 48,
    height: 48,
    cacheWidth: 96,
    errorBuilder: (_, _, _) => const SizedBox.shrink(),
  );
}

class _DiagonalPainter extends CustomPainter {
  const _DiagonalPainter(this.left, this.right);
  final Color left;
  final Color right;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = left;
    canvas.drawRect(Offset.zero & size, paint);
    paint.color = right;
    final path = Path()
      ..moveTo(size.width * 0.62, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(size.width * 0.38, size.height)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_DiagonalPainter old) =>
      old.left != left || old.right != right;
}

/// Seletor de idioma: abre lista grande rolável com busca.
class _LanguageTile extends StatelessWidget {
  const _LanguageTile({
    required this.label,
    required this.code,
    required this.onChanged,
  });
  final String label;
  final String? code;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      subtitle: Text(code == null ? 'Nenhum' : '${languageName(code)} ($code)'),
      trailing: const Icon(Icons.arrow_drop_down),
      onTap: () async {
        final chosen = await showDialog<String?>(
          context: context,
          builder: (_) => _LanguagePickerDialog(title: label, current: code),
        );
        if (chosen != null) onChanged(chosen.isEmpty ? null : chosen);
      },
    );
  }
}

class _LanguagePickerDialog extends StatefulWidget {
  const _LanguagePickerDialog({required this.title, required this.current});
  final String title;
  final String? current;
  @override
  State<_LanguagePickerDialog> createState() => _LanguagePickerDialogState();
}

class _LanguagePickerDialogState extends State<_LanguagePickerDialog> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.toLowerCase();
    final list = appLanguages
        .where(
          (l) =>
              q.isEmpty ||
              l.name.toLowerCase().contains(q) ||
              l.code.contains(q),
        )
        .toList();
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 360,
        height: 460,
        child: Column(
          children: [
            TvTextField(
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'Buscar idioma',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                itemCount: list.length + 1,
                itemBuilder: (context, i) {
                  if (i == 0) {
                    return ListTile(
                      leading: const Icon(Icons.block_outlined),
                      title: const Text('Nenhum'),
                      subtitle: const Text('Desativado'),
                      selected: widget.current == null,
                      onTap: () => Navigator.pop(context, ''),
                    );
                  }
                  final lang = list[i - 1];
                  return ListTile(
                    title: Text(lang.name),
                    subtitle: Text(lang.code),
                    selected: widget.current == lang.code,
                    trailing: widget.current == lang.code
                        ? const Icon(Icons.check)
                        : null,
                    onTap: () => Navigator.pop(context, lang.code),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Recomendações da auditoria (leva aberta): QR, exportar/importar
// configuração, arquivos locais/downloads e alertas de episódio.
// ---------------------------------------------------------------------------

/// Mostra um texto/URL como QR (digitar URL longa com controle da
/// TV é sofrimento; o celular lê e abre/copia). Texto grande demais
/// pro QR cai pra texto selecionável (o próprio QrTextView faz).
Future<void> showQrTextDialog(
  BuildContext context, {
  required String title,
  required String text,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 280,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            QrTextView(text: text, size: 240),
            const SizedBox(height: 12),
            SelectableText(
              text,
              style: const TextStyle(fontSize: 12),
              maxLines: 3,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: text));
            if (context.mounted) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('Copiado.')));
            }
          },
          child: const Text('Copiar'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fechar'),
        ),
      ],
    ),
  );
}

/// Botão de QR ao lado de campo de URL (extensão, lista, EPG).
Widget qrIconButton(
  BuildContext context, {
  required String title,
  required String Function() textOf,
}) {
  return IconButton(
    tooltip: 'Mostrar como QR',
    icon: const Icon(Icons.qr_code_2_outlined),
    onPressed: () {
      final text = textOf().trim();
      if (text.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Preencha a URL primeiro.')),
        );
        return;
      }
      showQrTextDialog(context, title: title, text: text);
    },
  );
}

/// Exportar configuração: JSON sem segredos (ver config_transfer),
/// copiar, salvar em arquivo ou mostrar QR quando couber.
Future<void> showExportConfigDialog(BuildContext context) async {
  String json;
  try {
    json = await exportConfigTransferJson(
      profileStore: profileStore,
      settings: appSettings,
    );
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Não deu pra exportar: $e')));
    }
    return;
  }
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Exportar configuração'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Perfis, ajustes, extensões e listas — sem PIN, sem '
                'token do Simkl, sem chave do TMDB e sem senha de '
                'lista. No outro aparelho, Importar lê este JSON.',
              ),
              const SizedBox(height: 12),
              SelectableText(
                json,
                style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () => showQrTextDialog(
            context,
            title: 'Configuração em QR',
            text: json,
          ),
          icon: const Icon(Icons.qr_code_2_outlined),
          label: const Text('QR'),
        ),
        TextButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: json));
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Configuração copiada.')),
              );
            }
          },
          icon: const Icon(Icons.copy_outlined),
          label: const Text('Copiar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fechar'),
        ),
      ],
    ),
  );
}

/// Importar configuração colando o JSON exportado. Depois recarrega
/// extensões/canais e avisa o que precisa reautenticar/reconfigurar.
Future<void> showImportConfigDialog(BuildContext context) async {
  final controller = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Importar configuração'),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Cole o JSON exportado de outro aparelho. Nada que já '
              'existe aqui é apagado: perfil de mesmo nome atualiza '
              'os ajustes (PIN e login ficam), extensão/lista que '
              'já existe não é sobrescrita.',
            ),
            const SizedBox(height: 12),
            TvTextField(
              controller: controller,
              minLines: 5,
              maxLines: 10,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: '{"format":"poteplay-config",…}',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Importar'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  try {
    final report = await applyConfigTransferJson(
      controller.text,
      profileStore: profileStore,
      settings: appSettings,
    );
    if (report.needsStoreReload) {
      await addonStore.load();
      await channelStore.load();
    }
    if (!context.mounted) return;
    final extra = [
      if (report.needsReauth.isNotEmpty)
        'Precisa entrar de novo (usuário/senha não viajam): '
            '${report.needsReauth.join(', ')}.',
      if (report.needsReconfigure.isNotEmpty)
        'Confira a URL (tinha segredo e foi cortada): '
            '${report.needsReconfigure.join(', ')}.',
    ].join('\n');
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Importação concluída'),
        content: Text(
          extra.isEmpty
              ? report.summaryPtBr
              : '${report.summaryPtBr}\n\n$extra',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Entendi'),
          ),
        ],
      ),
    );
  } on FormatException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Não deu pra importar: $e')));
    }
  }
}

/// Pasta dos downloads offline: filesDir no Android (fora do cache,
/// que o sistema pode limpar), dados do app no desktop.
Future<Directory?> downloadsDirectory() async {
  if (Platform.isAndroid) {
    try {
      final path = await const MethodChannel('poteplay/storage')
          .invokeMethod<String>('filesDir');
      if (path != null && path.isNotEmpty) {
        return Directory('$path/downloads');
      }
    } catch (_) {}
    return null;
  }
  final home = Platform.environment['HOME'];
  if (home != null && home.isNotEmpty) {
    return Directory('$home/.local/share/br.tavernadopote.poteplay/downloads');
  }
  return null;
}

/// Baixa uma fonte HTTP pra assistir offline (só celular: quem
/// chama confere [isDownloadSupported]). Progresso + cancelar na
/// folha; cancelar guarda o parcial pra retomar depois.
Future<void> downloadSourceOffline(
  BuildContext context, {
  required MediaItem item,
  required StreamSource source,
  EpisodeItem? episode,
}) async {
  final url = source.url;
  if (url == null || url.isEmpty) return;
  final dir = await downloadsDirectory();
  if (dir == null) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não achei a pasta de downloads neste aparelho.'),
        ),
      );
    }
    return;
  }
  if (!context.mounted) return;
  final shown = displayTitleOf(item);
  final title = episode == null ? shown : '$shown ${episode.key}';
  final token = DownloadCancelToken();
  final progress = ValueNotifier<double?>(null);
  var finished = false;
  final sheet = showCenteredFloating<void>(
    context,
    maxWidth: 520,
    barrierDismissible: false,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Baixando $title',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            ValueListenableBuilder<double?>(
              valueListenable: progress,
              builder: (context, value, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LinearProgressIndicator(value: value),
                  const SizedBox(height: 8),
                  Text(
                    value == null ? 'Preparando…' : '${(value * 100).round()}%',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () {
                  token.cancel();
                  Navigator.pop(context);
                },
                child: const Text('Cancelar (guarda pra retomar)'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  try {
    final downloader = OfflineDownloader(baseDir: dir);
    await downloader.download(
      url: Uri.parse(url),
      title: title,
      fileName: safeDownloadFileName(title),
      headers: source.httpHeaders,
      cancelToken: token,
      onProgress: (p) => progress.value = p.fraction,
    );
    finished = true;
  } catch (e) {
    if (context.mounted && !token.isCancelled) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Download falhou: $e')));
    }
  }
  if (context.mounted && !token.isCancelled) {
    Navigator.of(context, rootNavigator: true).maybePop();
  }
  await sheet;
  if (finished && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Download pronto: Configurações → Player e fontes → '
          'Arquivos locais e downloads.',
        ),
      ),
    );
  }
}

/// Arquivos locais (pasta do aparelho) + downloads offline.
/// Tocar reproduz no player interno como arquivo local.
class LocalMediaPage extends StatefulWidget {
  const LocalMediaPage({super.key});

  @override
  State<LocalMediaPage> createState() => _LocalMediaPageState();
}

class _LocalMediaPageState extends State<LocalMediaPage> {
  final _folderController = TextEditingController();
  List<LocalMediaFile> _local = const [];
  List<DownloadedMedia> _downloads = const [];
  bool _loading = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _loadDownloads();
  }

  @override
  void dispose() {
    _folderController.dispose();
    super.dispose();
  }

  Future<void> _loadDownloads() async {
    final dir = await downloadsDirectory();
    if (dir == null) return;
    final list = await OfflineDownloader(baseDir: dir).listDownloads();
    if (mounted) setState(() => _downloads = list);
  }

  Future<void> _scanFolder() async {
    final path = _folderController.text.trim();
    if (path.isEmpty) return;
    setState(() {
      _loading = true;
      _message = null;
    });
    final files = await listLocalVideos(Directory(path));
    if (!mounted) return;
    setState(() {
      _loading = false;
      _local = files;
      _message = files.isEmpty
          ? 'Nenhum vídeo achado nessa pasta (confere o caminho e '
                'a permissão de leitura).'
          : null;
    });
  }

  Future<void> _playFile(String path, String title) async {
    final item = MediaItem(title: title, endpointType: 'movies');
    final source = StreamSource(
      addonId: 'local',
      addonName: 'Arquivo local',
      name: 'Local',
      title: title,
      url: Uri.file(path).toString(),
    );
    await openPlayer(context, item, source, null);
  }

  String _sizeLabel(int bytes) {
    if (bytes >= 1 << 30) {
      return '${(bytes / (1 << 30)).toStringAsFixed(1)} GB';
    }
    if (bytes >= 1 << 20) {
      return '${(bytes / (1 << 20)).round()} MB';
    }
    return '${(bytes / 1024).round()} KB';
  }

  @override
  Widget build(BuildContext context) {
    final canDownload = isDownloadSupported(
      isAndroid: Platform.isAndroid,
      isTvLayout: appSettings.effectiveLayout == LayoutMode.tv,
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Arquivos locais e downloads')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Downloads offline',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            canDownload
                ? 'Baixe pela folha de Fontes de um título (botão de '
                      'download) e assista sem internet.'
                : 'Download offline é só no celular (na TV o espaço '
                      'é curto). Aqui ficam os vídeos do aparelho.',
            style: const TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 8),
          if (_downloads.isEmpty)
            const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.download_outlined),
              title: Text('Nenhum download ainda'),
            )
          else
            for (final d in _downloads)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.movie_outlined),
                title: Text(d.title),
                subtitle: Text(_sizeLabel(d.sizeBytes)),
                trailing: IconButton(
                  tooltip: 'Apagar download',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    final dir = await downloadsDirectory();
                    if (dir == null) return;
                    await OfflineDownloader(baseDir: dir).deleteDownload(d);
                    await _loadDownloads();
                  },
                ),
                onTap: () => _playFile(d.path, d.title),
              ),
          const Divider(height: 32),
          Text(
            'Vídeos de uma pasta do aparelho',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TvTextField(
                  controller: _folderController,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    labelText: 'Pasta',
                    hintText: '/storage/emulated/0/Movies',
                  ),
                  onSubmitted: (_) => _scanFolder(),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _loading ? null : _scanFolder,
                child: Text(_loading ? 'Procurando…' : 'Procurar'),
              ),
            ],
          ),
          if (_message != null) ...[const SizedBox(height: 8), Text(_message!)],
          const SizedBox(height: 8),
          for (final f in _local)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.play_circle_outline),
              title: Text(f.title),
              subtitle: Text('${f.name} · ${_sizeLabel(f.sizeBytes)}'),
              onTap: () => _playFile(f.path, f.title),
            ),
        ],
      ),
    );
  }
}
