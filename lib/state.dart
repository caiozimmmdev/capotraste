import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'builtin_playlists.dart';
import 'cifra_service.dart';
import 'em_alta.dart' show emAltaId, emAltaNome;
import 'models.dart';
import 'style_catalog.dart';

/// Versão do app (aparece em Configurações). Sobe a cada entrega.
const appVersion = '1.12.0';

/// Número da versão (o que vem depois do + no pubspec.yaml). Sobe 1 a cada
/// entrega: é ele que o aviso de atualização compara.
const appBuild = 22;

final appState = AppState();

class ArtistStat {
  final String name;
  final int songs;
  final int plays;
  ArtistStat(this.name, this.songs, this.plays);
}

class AppState extends ChangeNotifier {
  final Map<String, Song> songs = {};
  final List<Playlist> playlists = [];
  final Set<String> favs = {};

  /// Listas de músicas por artista, guardadas para abrir offline.
  /// slug -> {'name': String, 'hits': [[titulo, caminho], ...]}
  final Map<String, dynamic> artistCache = {};

  bool showTabs = false;

  /// Modo letra: esconde acordes e tablatura, só a letra (fonte proporcional).
  bool lyricsMode = false;

  /// Quando foi o último backup que deu certo (automático ou exportado). 0 = nunca.
  int lastBackupMs = 0;

  /// Primeira vez que o app abriu (ms). O aviso de backup só pode aparecer
  /// 7 dias depois disso, nunca logo após instalar.
  int firstRunMs = 0;

  /// Dia do último backup automático ("2026-12-14") e onde ele foi salvo.
  String lastAutoDay = '';
  String lastAutoPath = '';

  /// Versão das playlists prontas já colocadas no app (builtin_playlists.dart).
  int seededLists = 0;

  /// Playlist "Em alta hoje": dia em que foi montada ("2026-12-14") e o ano de
  /// lançamento já conferido de cada música (link -> ano; 0 = não achou).
  String emAltaDay = '';

  /// Versão (build) cujo aviso de atualização o usuário fechou no X.
  int avisoFechado = 0;
  final Map<String, int> emAltaYears = {};

  /// Só no modo letra: manter a tela ligada e contraste máximo.
  bool keepAwake = true;

  /// Primeira abertura depois de instalar (procura o backup para restaurar).
  bool freshInstall = false;

  /// Meu perfil: nome (para "Bom dia, Caio"), foto e instrumento.
  String profileName = '';
  String? profilePhoto; // arquivo dentro da pasta do app
  String instrument = 'Violão';
  bool highContrast = true;

  /// Cor dos acordes: 0 tradicional, 1 blocos coloridos.
  int chordStyle = 0;

  /// Tema das cifras: 0 acompanha o app, 1 sempre claro, 2 sempre escuro.
  int cifraTheme = 0;

  /// Tema: claro, escuro ou do sistema.
  final ValueNotifier<ThemeMode> themeMode = ValueNotifier(ThemeMode.dark);

  /// Atalhos do início (até 6): 'fav', 'random' ou o id de uma playlist.
  /// null = padrão (Favoritas, Surpreenda-me e as 4 primeiras playlists).
  List<String>? shortcuts;

  /// Últimas cifras abertas (a mais recente primeiro) e contagem de aberturas.
  final List<String> recentIds = [];
  final Map<String, int> plays = {};

  /// Quando cada música foi tocada pela última vez (link -> ms). Só conta
  /// depois de um tempinho com a cifra aberta (ver vitrine.dart).
  final Map<String, int> ultimaVez = {};

  /// Três pontinhos da Início: link -> {'m': marca, 'em': ms, 't': título,
  /// 'a': artista}. As marcas estão em vitrine.dart.
  final Map<String, Map<String, dynamic>> marcas = {};

  /// Quando cada música apareceu pela última vez na vitrine da Início e no
  /// "Em alta hoje" (link -> ms), para não repetir sempre as mesmas.
  final Map<String, int> vistas = {};
  final Map<String, int> emAltaVistas = {};

  /// A vitrine montada hoje (null = montar de novo).
  Map<String, dynamic>? vitrine;

  /// Dia da última busca de músicas dos seus artistas para a vitrine.
  String vitrineBusca = '';

  void marcarTocada(String id) {
    ultimaVez[id] = DateTime.now().millisecondsSinceEpoch;
    _changed();
  }

  void marcarMusica(String path, String marca, String title, String artist) {
    marcas[path] = {
      'm': marca,
      'em': DateTime.now().millisecondsSinceEpoch,
      't': title,
      'a': artist,
    };
    _changed();
  }

  void desmarcarMusica(String path) {
    marcas.remove(path);
    _changed();
  }

  void _lerInicio(Map<String, dynamic> j) {
    void mapa(String k, Map<String, int> destino) {
      final m = j[k];
      if (m is! Map) return;
      m.forEach((a, b) {
        final n = (b as num).toInt();
        if (n > (destino[a as String] ?? 0)) destino[a] = n;
      });
    }

    mapa('ultimaVez', ultimaVez);
    mapa('vistas', vistas);
    mapa('emAltaVistas', emAltaVistas);
    final mk = j['marcas'];
    if (mk is Map) {
      mk.forEach((k, v) {
        if (v is Map) {
          marcas.putIfAbsent(
              k as String, () => Map<String, dynamic>.from(v));
        }
      });
    }
  }

  /// "Meu tom": quantos semitons acima ou abaixo do original você gosta de
  /// tocar. A chave é o link da VERSÃO da cifra, porque cada versão pode
  /// estar escrita em um tom diferente.
  final Map<String, int> meusTons = {};

  /// Salva o seu tom de uma versão da cifra; null apaga.
  void setMeuTom(String versao, int? semitons) {
    if (semitons == null) {
      meusTons.remove(versao);
    } else {
      meusTons[versao] = semitons;
    }
    _changed();
  }

  late Directory _dir;
  late File _file;
  Timer? _saveTimer;

  /// Notas dos álbuns (0,5 a 5 estrelas). Chave = id do álbum no Deezer;
  /// valor = {'r': nota, 't': título, 'a': artista}.
  final Map<String, dynamic> albumRatings = {};

  double albumRating(String id) =>
      ((albumRatings[id] as Map?)?['r'] as num?)?.toDouble() ?? 0;

  /// Nota de um álbum. Guarda também a capa e o id do Deezer (para a
  /// grade de "Avaliados" e o carrossel da Início) e quando foi avaliado.
  void setAlbumRating(String id, String title, String artist, double r,
      {String? cover, int? albumId}) {
    if (r <= 0) {
      albumRatings.remove(id);
    } else {
      final old = albumRatings[id] is Map ? albumRatings[id] as Map : const {};
      albumRatings[id] = {
        'r': r,
        't': title,
        'a': artist,
        'c': cover ?? old['c'],
        'i': albumId ?? old['i'],
        'em': old['em'] ?? DateTime.now().millisecondsSinceEpoch,
        if (albumId != null) 'iv': 2 else if (old['iv'] != null) 'iv': old['iv'],
        if (albumId == null && old['cf3'] != null) 'cf3': old['cf3'],
        if (albumId == null && old['fx'] != null) 'fx': old['fx'],
      };
    }
    _changed();
  }

  /// Completa capa e id do Deezer de uma nota antiga (achados depois).
  void setAlbumInfo(String id, String cover, int albumId) {
    final m = albumRatings[id];
    if (m is! Map) return;
    if (m['i'] != albumId) {
      m.remove('cf3'); // álbum trocou: procura de novo
      m.remove('fx');
    }
    m['c'] = cover;
    m['i'] = albumId;
    m['iv'] = 2;
    _changed();
  }

  /// Guarda quais cifras um álbum tem (para não procurar de novo).
  void setAlbumCifras(String id, List<String> ids) {
    final m = albumRatings[id];
    if (m is! Map) return;
    m['cf3'] = ids; // 'cf3': já com faixas duplas separadas
    _changed();
  }

  /// Fotos dos artistas já baixadas: nome normalizado -> arquivo.
  final Map<String, String> artistImages = {};
  int _counter = 0;

  static const defaultMoods = [
    'Viagem',
    'Acampamento',
    'Momento triste',
    'Sozinho',
    'Animadas',
    'Punk rock',
    'Pop rock',
    'Samba',
    'Rock',
  ];

  /// Playlists que vêm com o app (humores, estilos prontos e "Em alta
  /// hoje"): não dá para renomear nem excluir. As suas ficam em
  /// "Suas playlists".
  bool isNativa(Playlist p) {
    if (p.id == 'em-alta-hoje') return true;
    final n = normText(p.name);
    return defaultMoods.any((m) => normText(m) == n) ||
        builtinPlaylists.any((b) => normText(b.name) == n);
  }

  String _newId() => '${DateTime.now().microsecondsSinceEpoch}-${_counter++}';

  Future<void> load() async {
    final dir = await getApplicationDocumentsDirectory();
    _dir = dir;
    _file = File('${dir.path}/cifras.json');
    if (await _file.exists()) {
      try {
        final j =
        jsonDecode(await _file.readAsString()) as Map<String, dynamic>;
        for (final s in (j['songs'] as List)) {
          final song = Song.fromJson(s as Map<String, dynamic>);
          song.title = CifraService.titleFor(song.title, song.id);
          songs[song.id] = song;
        }
        // conserta cifras salvas com "Menu principal" no lugar do artista
        for (final s in songs.values) {
          if (CifraService.badArtist(s.artist)) {
            final slug = s.id.split('/').where((e) => e.isNotEmpty).firstOrNull;
            final c = slug == null ? null : artistCache[slug];
            s.artist = (c is Map && c['name'] is String)
                ? c['name'] as String
                : CifraService.artistFromPath(s.id);
          }
        }
        for (final p in (j['playlists'] as List)) {
          playlists.add(Playlist.fromJson(p as Map<String, dynamic>));
        }
        favs.addAll((j['favs'] as List).cast<String>());
        showTabs = j['showTabs'] as bool? ?? false;
        lyricsMode = j['lyricsMode'] as bool? ?? false;
        lastBackupMs = (j['lastBackupMs'] as num?)?.toInt() ?? 0;
        firstRunMs = (j['firstRunMs'] as num?)?.toInt() ?? 0;
        lastAutoDay = j['lastAutoDay'] as String? ?? '';
        lastAutoPath = j['lastAutoPath'] as String? ?? '';
        seededLists = (j['seededLists'] as num?)?.toInt() ?? 0;
        emAltaDay = j['emAltaDay'] as String? ?? '';
        avisoFechado = (j['avisoFechado'] as num?)?.toInt() ?? 0;
        for (final e in (j['favArtists'] as List? ?? const [])) {
          if (e is List && e.length == 2) {
            favArtists.add(e.map((x) => '$x').toList());
          }
        }
        for (final e in (j['recentSearches'] as List? ?? const [])) {
          if (e is List && e.length == 3) {
            recentSearches.add(e.map((x) => '$x').toList());
          }
        }
        final ey = j['emAltaYears'];
        if (ey is Map) {
          ey.forEach((k, v) => emAltaYears[k as String] = (v as num).toInt());
        }
        keepAwake = j['keepAwake'] as bool? ?? true;
        profileName = j['profileName'] as String? ?? '';
        profilePhoto = j['profilePhoto'] as String?;
        instrument = j['instrument'] as String? ?? 'Violão';
        highContrast = j['highContrast'] as bool? ?? true;
        chordStyle = (j['chordStyle'] as num?)?.toInt() == 1 ? 1 : 0;
        cifraTheme = ((j['cifraTheme'] as num?)?.toInt() ?? 0).clamp(0, 2);
        final ac = j['artists'];
        if (ac is Map<String, dynamic>) artistCache.addAll(ac);
        // limpa títulos sujos das listas guardadas (uma vez, ao abrir)
        for (final v in artistCache.values) {
          if (v is Map && v['hits'] is List) {
            for (final e in (v['hits'] as List)) {
              final l = e as List;
              l[0] = CifraService.titleFor(l[0] as String, l[1] as String);
            }
          }
        }
        final th = j['theme'] as String?;
        themeMode.value = th == 'light'
            ? ThemeMode.light
            : th == 'system'
            ? ThemeMode.system
            : ThemeMode.dark;
        shortcuts = (j['shortcuts'] as List?)?.cast<String>().toList();
        recentIds.addAll((j['recent'] as List?)?.cast<String>() ?? const []);
        final pl = j['plays'];
        if (pl is Map) {
          pl.forEach((k, v) => plays[k as String] = (v as num).toInt());
        }
        final mt = j['meusTons'];
        if (mt is Map) {
          mt.forEach((k, v) => meusTons[k as String] = (v as num).toInt());
        }
        _lerInicio(j);
        final vt = j['vitrine'];
        if (vt is Map<String, dynamic>) vitrine = vt;
        vitrineBusca = j['vitrineBusca'] as String? ?? '';
        final ai = j['artistImages'];
        if (ai is Map) {
          ai.forEach((k, v) => artistImages[k as String] = v as String);
        }
        final ar = j['albumRatings'];
        if (ar is Map) {
          ar.forEach((k, v) {
            if (v is Map) albumRatings[k as String] = Map<String, dynamic>.from(v);
          });
        }
      } catch (_) {}
    }
    if (playlists.isEmpty) {
      for (final m in defaultMoods) {
        final pr = presets.firstWhere((p) => p.name == m);
        playlists.add(Playlist(_newId(), m, [],
            kind: pr.kind, icon: pr.icon, color: pr.color));
      }
    }
    // playlists antigas (sem tipo/ícone/cor) ganham valores automáticos
    for (final p in playlists) {
      final sg = suggestPreset(p.name);
      p.kind ??= sg?.kind ?? 'outra';
      p.icon ??= sg?.icon;
      p.color ??= sg?.color;
    }
    var dirty = false;
    // conta a partir de agora (também para quem só atualizou o app)
    if (firstRunMs == 0) {
      firstRunMs = DateTime.now().millisecondsSinceEpoch;
      dirty = true;
      // instalação nova (sem nenhuma cifra baixada): oferece o backup
      freshInstall = !songs.values.any((s) => s.versions.any((v) => v.lines != null));
    }
    if (seededLists < builtinListsVersion) {
      _seedBuiltin(seededLists);
      seededLists = builtinListsVersion;
      dirty = true;
    }
    if (dirty) _scheduleSave();
  }

  /// Coloca as playlists prontas (Punk rock, Rock Nacional anos 80, Samba
  /// Raiz, Pop rock). Cada música entra só com nome, artista e link; a cifra
  /// é baixada quando você abre. Se a playlist já existir, junta as músicas.
  void _seedBuiltin(int jaTinha) {
    for (final bl in builtinPlaylists) {
      if (bl.desde <= jaTinha) continue; // essa já entrou antes
      var p = playlists
          .where((x) => normText(x.name) == normText(bl.name))
          .firstOrNull;
      if (p == null) {
        final sg = suggestPreset(bl.name);
        p = Playlist(_newId(), bl.name, [],
            kind: sg?.kind ?? 'estilo', icon: sg?.icon, color: sg?.color);
        playlists.add(p);
      }
      for (final (title, artist, path) in bl.songs) {
        songs.putIfAbsent(
            path, () => Song(path, limparTitulo(title), artist, [SongVersion('Principal', path)]));
        if (!p.songIds.contains(path)) p.songIds.add(path);
      }
    }
  }

  /// Avisa a tela na hora e grava no disco logo depois (agrupa várias
  /// mudanças seguidas, o que deixa "Salvar todas" bem mais rápido).
  /// Avisa as telas que algo mudou (e salva).
  void mudou() => _changed();

  void _changed() {
    notifyListeners();
    _scheduleSave();
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 700), _write);
  }

  Future<void> _write() async {
    try {
      await _file.writeAsString(jsonEncode({
        'songs': songs.values.map((e) => e.toJson()).toList(),
        'playlists': playlists.map((e) => e.toJson()).toList(),
        'favs': favs.toList(),
        'showTabs': showTabs,
        'lyricsMode': lyricsMode,
        'lastBackupMs': lastBackupMs,
        'firstRunMs': firstRunMs,
        'lastAutoDay': lastAutoDay,
        'lastAutoPath': lastAutoPath,
        'seededLists': seededLists,
        'emAltaDay': emAltaDay,
        'avisoFechado': avisoFechado,
        'recentSearches': recentSearches,
        'favArtists': favArtists,
        'emAltaYears': emAltaYears,
        'keepAwake': keepAwake,
        'profileName': profileName,
        'profilePhoto': profilePhoto,
        'instrument': instrument,
        'highContrast': highContrast,
        'chordStyle': chordStyle,
        'cifraTheme': cifraTheme,
        'artists': artistCache,
        'theme': themeMode.value == ThemeMode.light
            ? 'light'
            : themeMode.value == ThemeMode.system
            ? 'system'
            : 'dark',
        'shortcuts': shortcuts,
        'recent': recentIds,
        'plays': plays,
        'meusTons': meusTons,
        'ultimaVez': ultimaVez,
        'marcas': marcas,
        'vistas': vistas,
        'emAltaVistas': emAltaVistas,
        'vitrine': vitrine,
        'vitrineBusca': vitrineBusca,
        'artistImages': artistImages,
        'albumRatings': albumRatings,
      }));
    } catch (_) {}
  }

  void cacheArtist(String slug, String name, List<List<String>> hits) {
    // 'pop': a lista está na ordem do Cifra Club (mais acessadas primeiro)
    artistCache[slug] = {'name': name, 'hits': hits, 'pop': true};
    _scheduleSave();
  }

  /// Registra que você abriu uma cifra (alimenta "Tocadas recentemente").
  void markPlayed(String id) {
    recentIds.remove(id);
    recentIds.insert(0, id);
    if (recentIds.length > 30) recentIds.removeRange(30, recentIds.length);
    plays[id] = (plays[id] ?? 0) + 1;
    _changed();
  }

  void fecharAvisoAtualizacao(int build) {
    avisoFechado = build;
    _changed();
  }

  void markBackup() {
    lastBackupMs = DateTime.now().millisecondsSinceEpoch;
    _changed();
  }

  /// O aviso de backup só aparece se o app passou 7 dias sem conseguir
  /// fazer nenhum backup (nem o automático), contando da instalação.
  bool get needsBackup {
    if (songs.isEmpty) return false;
    final ref = max(lastBackupMs, firstRunMs);
    if (ref == 0) return false;
    final days = DateTime.now()
        .difference(DateTime.fromMillisecondsSinceEpoch(ref))
        .inDays;
    return days >= 7;
  }

  /// Registra um backup automático que deu certo.
  /// Troca as músicas da playlist "Em alta hoje" pelas de hoje. Músicas da
  /// lista antiga que você nunca abriu e que não estão em outra playlist
  /// (nem nas favoritas) saem da biblioteca, para não acumular.
  void setEmAlta(String day, List<(String, String, String)> lista) {
    var p = playlists.where((x) => x.id == emAltaId).firstOrNull;
    final antigas = p?.songIds.toList() ?? const <String>[];
    if (p == null) {
      p = Playlist(emAltaId, emAltaNome, [],
          kind: 'estilo', icon: 'fire', color: 4);
      playlists.add(p);
    }
    final agora = DateTime.now().millisecondsSinceEpoch;
    for (final id in antigas) {
      emAltaVistas.putIfAbsent(id, () => agora);
    }
    p.songIds.clear();
    for (final (title, artist, path) in lista) {
      emAltaVistas[path] = agora;
      songs.putIfAbsent(
          path, () => Song(path, limparTitulo(title), artist, [SongVersion('Principal', path)]));
      p.songIds.add(path);
    }
    for (final id in antigas) {
      if (p.songIds.contains(id) || favs.contains(id)) continue;
      if (playlists.any((x) => x.id != emAltaId && x.songIds.contains(id))) {
        continue;
      }
      final s = songs[id];
      if (s != null && s.versions.every((v) => v.lines == null)) songs.remove(id);
    }
    emAltaDay = day;
    _changed();
  }

  void markAutoBackup(String day, String path) {
    lastAutoDay = day;
    lastAutoPath = path;
    lastBackupMs = DateTime.now().millisecondsSinceEpoch;
    _changed();
  }

  void setLyricsMode(bool v) {
    lyricsMode = v;
    _changed();
  }

  void setProfile({String? name, String? instrument, String? photo, bool removePhoto = false}) {
    if (name != null) profileName = name.trim();
    if (instrument != null) this.instrument = instrument;
    if (removePhoto) {
      profilePhoto = null;
    } else if (photo != null) {
      profilePhoto = photo;
    }
    _changed();
  }

  void setKeepAwake(bool v) {
    keepAwake = v;
    _changed();
  }

  void setHighContrast(bool v) {
    highContrast = v;
    _changed();
  }

  void setChordStyle(int v) {
    chordStyle = v == 1 ? 1 : 0;
    _changed();
  }

  void setCifraTheme(int v) {
    cifraTheme = v.clamp(0, 2);
    _changed();
  }

  void setTheme(ThemeMode m) {
    themeMode.value = m;
    _changed();
  }

  Future<void> setShortcuts(List<String>? ids) async {
    shortcuts = ids;
    _changed();
  }

  /// Garante que a música existe no app (pelo menos com nome, artista e
  /// link; a cifra é baixada quando abrir). Usado ao favoritar ou salvar
  /// numa playlist uma música que ainda não foi aberta.
  void ensurePending(String path, String title, String artist) {
    if (songs.containsKey(path)) return;
    songs[path] =
        Song(path, limparTitulo(title), artist, [SongVersion('Principal', path)]);
  }

  /// Artistas favoritos (coração na página do artista): [nome, endereço].
  final List<List<String>> favArtists = [];

  bool isFavArtist(String name) =>
      favArtists.any((e) => normText(e[0]) == normText(name));

  void toggleFavArtist(String name, String slug) {
    if (isFavArtist(name)) {
      favArtists.removeWhere((e) => normText(e[0]) == normText(name));
    } else {
      favArtists.insert(0, [name, slug]);
    }
    _changed();
  }

  /// Buscas recentes da aba Buscar (a mais nova primeiro).
  /// Cada uma: [texto, tipo, endereço] — tipo 'artista', 'musica' ou 'texto'.
  final List<List<String>> recentSearches = [];

  void addRecentSearch(String text, String kind, [String extra = '']) {
    recentSearches.removeWhere((e) => normText(e[0]) == normText(text) && e[1] == kind);
    recentSearches.insert(0, [text, kind, extra]);
    if (recentSearches.length > 15) recentSearches.removeLast();
    _changed();
  }

  void removeRecentSearch(int i) {
    if (i >= 0 && i < recentSearches.length) recentSearches.removeAt(i);
    _changed();
  }

  Future<void> addSong(Song s) async {
    s.title = limparTitulo(s.title);
    songs[s.id] = s;
    _changed();
  }

  Future<void> updateSong(Song s) async {
    s.title = limparTitulo(s.title);
    songs[s.id] = s;
    _changed();
  }

  Future<void> deleteSong(String id) async {
    for (final v in songs[id]?.versions ?? const <SongVersion>[]) {
      meusTons.remove(v.path);
    }
    songs.remove(id);
    favs.remove(id);
    recentIds.remove(id);
    plays.remove(id);
    ultimaVez.remove(id);
    for (final p in playlists) {
      p.songIds.remove(id);
    }
    _changed();
  }

  Future<void> toggleFav(String id) async {
    favs.contains(id) ? favs.remove(id) : favs.add(id);
    _changed();
  }

  Future<void> setShowTabs(bool v) async {
    showTabs = v;
    _changed();
  }

  Future<void> addToPlaylist(String pid, String sid) async {
    final p = playlists.firstWhere((e) => e.id == pid);
    if (!p.songIds.contains(sid)) p.songIds.add(sid);
    p.usedAt = DateTime.now().millisecondsSinceEpoch;
    _changed();
  }

  Future<void> removeFromPlaylist(String pid, String sid) async {
    playlists.firstWhere((e) => e.id == pid).songIds.remove(sid);
    _changed();
  }

  /// Playlist em conjunto: troca a lista inteira pela que veio da nuvem.
  void replacePlaylistSongs(String pid, List<String> ids) {
    final i = playlists.indexWhere((e) => e.id == pid);
    if (i < 0) return;
    final p = playlists[i];
    p.songIds
      ..clear()
      ..addAll(ids);
    _changed();
  }

  /// Liga (código) ou desliga (null) a playlist em conjunto.
  void setPlaylistShared(String pid, String? code) {
    final i = playlists.indexWhere((e) => e.id == pid);
    if (i < 0) return;
    playlists[i].sharedCode = code;
    _changed();
  }

  /// Cria a playlist local de quem entrou com um código.
  String addSharedPlaylist(String name, String code, List<String> ids) {
    final sg = suggestPreset(name);
    final p = Playlist(_newId(), name, ids.toList(),
        kind: 'outra', icon: sg?.icon, color: sg?.color, sharedCode: code);
    playlists.add(p);
    _changed();
    return p.id;
  }

  Future<String> createPlaylist(String name,
      {String? kind, String? icon, int? color, String? cover}) async {
    final sg = suggestPreset(name);
    final p = Playlist(_newId(), name, [],
        kind: kind ?? sg?.kind ?? 'outra',
        icon: icon ?? sg?.icon,
        color: color ?? sg?.color,
        cover: cover);
    playlists.add(p);
    _changed();
    return p.id;
  }

  Future<void> updatePlaylist(String pid,
      {required String name,
        required String kind,
        required String icon,
        required int color,
        String? cover}) async {
    final p = playlists.firstWhere((e) => e.id == pid);
    p.name = name;
    p.kind = kind;
    p.icon = icon;
    p.color = color;
    if (p.cover != cover) {
      _deleteFile(coversDir, p.cover);
      p.cover = cover;
    }
    _changed();
  }

  Future<void> deletePlaylist(String pid) async {
    final p = playlists.firstWhere((e) => e.id == pid);
    _deleteFile(coversDir, p.cover);
    playlists.removeWhere((e) => e.id == pid);
    _changed();
  }

  // ───────────── imagens (capas e fotos de artistas) ─────────────

  Directory get coversDir => Directory('${_dir.path}/covers');
  Directory get artistsDir => Directory('${_dir.path}/artists');

  void _deleteFile(Directory d, String? name) {
    if (name == null) return;
    try {
      final f = File('${d.path}/$name');
      if (f.existsSync()) f.deleteSync();
    } catch (_) {}
  }

  File? coverFile(Playlist p) {
    if (p.cover == null) return null;
    final f = File('${coversDir.path}/${p.cover}');
    return f.existsSync() ? f : null;
  }

  /// Copia a foto escolhida para a pasta do app e devolve o nome do arquivo.
  Future<String> saveCover(String sourcePath) async {
    await coversDir.create(recursive: true);
    final name = '${_newId()}.jpg';
    await File(sourcePath).copy('${coversDir.path}/$name');
    return name;
  }

  /// Apaga uma capa recém-escolhida que não chegou a ser usada.
  void discardCover(String? name) => _deleteFile(coversDir, name);

  String _key(String artist) => normText(artist).replaceAll(' ', '-');

  File? artistFile(String artist) {
    final n = artistImages[_key(artist)];
    if (n == null) return null;
    final f = File('${artistsDir.path}/$n');
    return f.existsSync() ? f : null;
  }

  /// Baixa a foto do artista (uma vez) e guarda no celular.
  Future<void> fetchArtistImage(String artist, String? url) =>
      ensureArtistImage(artist, url: url);

  final Set<String> _imgTried = {};

  /// Procura a foto do artista (uma tentativa por abertura do app):
  /// 1) Deezer (busca pelo nome), 2) foto do Cifra Clube, 3) Vagalume.
  Future<void> ensureArtistImage(String artist, {String? url}) async {
    if (artist.trim().isEmpty || badName(artist)) return;
    final key = _key(artist);
    if (artistFile(artist) != null || _imgTried.contains(key)) return;
    _imgTried.add(key);
    final urls = <String>[];
    final dz = await _deezerPhoto(artist);
    if (dz != null) urls.add(dz);
    if (url != null && url.isNotEmpty) urls.add(url);
    urls.add('https://www.vagalume.com.br/$key/images/profile.jpg');
    for (final u in urls) {
      if (await _downloadArtist(key, u)) return;
    }
  }

  static bool badName(String s) => CifraService.badArtist(s);

  Future<String?> _deezerPhoto(String artist) async {
    try {
      final res = await http
          .get(Uri.parse('https://api.deezer.com/search/artist'
          '?q=${Uri.encodeQueryComponent(artist)}&limit=5'))
          .timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return null;
      final data = (jsonDecode(res.body) as Map)['data'];
      if (data is! List || data.isEmpty) return null;
      final want = normText(artist);
      Map? pick;
      for (final e in data) {
        if (e is Map && normText('${e['name']}') == want) {
          pick = e;
          break;
        }
      }
      pick ??= data.first as Map;
      for (final k in ['picture_xl', 'picture_big', 'picture_medium']) {
        final u = pick[k];
        // foto padrão do Deezer (artista sem foto) tem "//" no caminho
        if (u is String && u.isNotEmpty && !u.contains('/artist//')) return u;
      }
    } catch (_) {}
    return null;
  }

  Future<bool> _downloadArtist(String key, String url) async {
    try {
      final res = await http.get(Uri.parse(url), headers: {
        'User-Agent':
        'Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 '
            '(KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
        if (url.contains('cifraclub')) 'Referer': 'https://www.cifraclub.com.br/',
      }).timeout(const Duration(seconds: 20));
      final type = res.headers['content-type'] ?? '';
      if (res.statusCode != 200 ||
          res.bodyBytes.length < 2500 ||
          !type.startsWith('image')) {
        return false;
      }
      await artistsDir.create(recursive: true);
      final name = '$key.img';
      await File('${artistsDir.path}/$name').writeAsBytes(res.bodyBytes);
      artistImages[key] = name;
      _changed();
      return true;
    } catch (_) {
      return false;
    }
  }

  // ───────────── mais tocados / sugestões locais ─────────────

  /// Artistas mais tocados por você: só quem você realmente abriu
  /// (as playlists prontas não contam). Vazio se ainda não abriu nada.
  List<ArtistStat> topArtists({int limit = 12}) {
    final byName = <String, List<Song>>{};
    for (final s in songs.values) {
      if (s.artist.isEmpty) continue;
      byName.putIfAbsent(s.artist, () => []).add(s);
    }
    final list = byName.entries.map((e) {
      final p = e.value.fold<int>(0, (a, s) => a + (plays[s.id] ?? 0));
      return ArtistStat(e.key, e.value.length, p);
    }).where((a) => a.plays > 0).toList()
      ..sort((a, b) {
        final c = b.plays.compareTo(a.plays);
        if (c != 0) return c;
        final d = b.songs.compareTo(a.songs);
        return d != 0 ? d : a.name.compareTo(b.name);
      });
    return list.take(limit).toList();
  }

  /// Músicas que combinam com o que você digitou, só com dados do celular
  /// (cifras salvas + listas dos artistas já buscados).
  List<SearchHit> localSongHits(String query, {int limit = 8}) {
    final words =
    normText(query).split(' ').where((w) => w.isNotEmpty).toList();
    if (words.isEmpty || normText(query).length < 2) return [];
    final out = <String, (int, SearchHit)>{};

    void consider(String title, String path, String artist, bool saved) {
      final t = normText(title);
      final tw = t.split(' ');
      var score = 9;
      if (t == words.join(' ')) {
        score = 0;
      } else if (t.startsWith(words.join(' '))) {
        score = 1;
      } else if (words.every((w) => tw.any((x) => x.startsWith(w)))) {
        score = 2;
      } else if (words.every((w) => t.contains(w))) {
        score = 3;
      } else {
        return;
      }
      if (!saved) score += 1;
      final cur = out[path];
      if (cur == null || score < cur.$1) {
        out[path] = (score, SearchHit(title, path, artist));
      }
    }

    for (final s in songs.values) {
      consider(s.title, s.id, s.artist, true);
    }
    for (final v in artistCache.values) {
      if (v is! Map || v['hits'] is! List) continue;
      final name = v['name'] as String? ?? '';
      for (final e in (v['hits'] as List)) {
        final l = e as List;
        consider(l[0] as String, l[1] as String, name, false);
      }
    }
    final list = out.values.toList()
      ..sort((a, b) {
        final c = a.$1.compareTo(b.$1);
        return c != 0 ? c : a.$2.title.compareTo(b.$2.title);
      });
    return list.take(limit).map((e) => e.$2).toList();
  }

  // ───────────── backup e compartilhamento ─────────────

  String _b64(File f) => base64Encode(f.readAsBytesSync());

  /// Tudo o que é seu, em um arquivo só.
  Map<String, dynamic> exportAll() {
    final covers = <String, String>{};
    for (final p in playlists) {
      final f = coverFile(p);
      if (f != null) covers[p.cover!] = _b64(f);
    }
    return {
      'app': 'palheta',
      'kind': 'backup',
      'v': 1,
      'songs': songs.values.map((e) => e.toJson()).toList(),
      'playlists': playlists.map((e) => e.toJson()).toList(),
      'favs': favs.toList(),
      'artists': artistCache,
      'theme': themeMode.value.name,
      'shortcuts': shortcuts,
      'recent': recentIds,
      'plays': plays,
      'meusTons': meusTons,
      'ultimaVez': ultimaVez,
      'marcas': marcas,
      'vistas': vistas,
      'emAltaVistas': emAltaVistas,
      'albumRatings': albumRatings,
      'covers': covers,
      'favArtists': favArtists,
      // todas as configurações (tablatura, modo letra, cores, contraste...)
      'settings': {
        'showTabs': showTabs,
        'lyricsMode': lyricsMode,
        'keepAwake': keepAwake,
        'highContrast': highContrast,
        'chordStyle': chordStyle,
        'cifraTheme': cifraTheme,
        'profileName': profileName,
        'instrument': instrument,
      },
    };
  }

  /// Uma playlist (com as cifras dela) para mandar a outro celular.
  Map<String, dynamic> exportPlaylist(Playlist p) {
    final f = coverFile(p);
    return {
      'app': 'palheta',
      'kind': 'playlist',
      'v': 1,
      'playlist': {...p.toJson(), 'songs': p.songIds},
      'songs': p.songIds
          .map((id) => songs[id])
          .whereType<Song>()
          .map((e) => e.toJson())
          .toList(),
      if (f != null) 'cover64': _b64(f),
    };
  }

  /// Lê um arquivo do Capotraste. Junta com o que você já tem (não apaga nada).
  /// Devolve uma mensagem para mostrar na tela.
  Future<String> importFile(String text) async {
    final Map<String, dynamic> j;
    try {
      j = jsonDecode(text) as Map<String, dynamic>;
    } catch (_) {
      return 'Esse arquivo não é do Capotraste.';
    }
    if (j['app'] != 'palheta' && j['app'] != 'capotraste') return 'Esse arquivo não é do Capotraste.';

    var newSongs = 0;
    bool downloaded(Song s) => s.versions.any((v) => v.lines != null);
    for (final e in (j['songs'] as List? ?? const [])) {
      final s = Song.fromJson(e as Map<String, dynamic>);
      final cur = songs[s.id];
      if (cur == null) newSongs++;
      // não troca uma cifra já baixada por uma que só tem nome e link
      if (cur != null && downloaded(cur) && !downloaded(s)) continue;
      s.title = limparTitulo(s.title);
      songs[s.id] = s;
    }

    if (j['kind'] == 'playlist') {
      final pj = j['playlist'] as Map<String, dynamic>;
      final old = Playlist.fromJson({...pj, 'songs': pj['songs']});
      String? cover;
      final c64 = j['cover64'] as String?;
      if (c64 != null) {
        await coversDir.create(recursive: true);
        cover = '${_newId()}.jpg';
        await File('${coversDir.path}/$cover').writeAsBytes(base64Decode(c64));
      }
      // já existe uma playlist com o mesmo nome? junta as músicas nela
      final same = playlists
          .where((x) => normText(x.name) == normText(old.name))
          .firstOrNull;
      if (same != null) {
        var added = 0;
        for (final id in old.songIds) {
          if (!same.songIds.contains(id)) {
            same.songIds.add(id);
            added++;
          }
        }
        if (cover != null && same.cover == null) same.cover = cover;
        _changed();
        return 'Playlist "${same.name}": $added músicas novas '
            '(agora tem ${same.songIds.length}).';
      }
      final sg = suggestPreset(old.name);
      final p = Playlist(_newId(), old.name, old.songIds.toList(),
          kind: old.kind ?? sg?.kind ?? 'outra',
          icon: old.icon ?? sg?.icon,
          color: old.color ?? sg?.color,
          cover: cover);
      playlists.add(p);
      _changed();
      return 'Playlist "${p.name}" importada: ${p.songIds.length} músicas.';
    }

    // backup completo
    final covers = j['covers'];
    if (covers is Map) {
      await coversDir.create(recursive: true);
      for (final en in covers.entries) {
        await File('${coversDir.path}/${en.key}')
            .writeAsBytes(base64Decode(en.value as String));
      }
    }
    var newPl = 0;
    for (final e in (j['playlists'] as List? ?? const [])) {
      final p = Playlist.fromJson(e as Map<String, dynamic>);
      final i = playlists.indexWhere((x) => x.id == p.id);
      if (i < 0) {
        playlists.add(p);
        newPl++;
      } else {
        final cur = playlists[i];
        for (final id in p.songIds) {
          if (!cur.songIds.contains(id)) cur.songIds.add(id);
        }
        cur.cover ??= p.cover;
      }
    }
    favs.addAll((j['favs'] as List? ?? const []).cast<String>());
    final ac = j['artists'];
    if (ac is Map<String, dynamic>) {
      ac.forEach((k, v) => artistCache.putIfAbsent(k, () => v));
    }
    final th = j['theme'] as String?;
    if (th != null) {
      themeMode.value = ThemeMode.values.firstWhere((m) => m.name == th,
          orElse: () => themeMode.value);
    }
    final sh = (j['shortcuts'] as List?)?.cast<String>();
    if (sh != null) shortcuts = sh;
    for (final e in (j['favArtists'] as List? ?? const [])) {
      if (e is List && e.length == 2 && !isFavArtist('${e[0]}')) {
        favArtists.add(['${e[0]}', '${e[1]}']);
      }
    }
    final st = j['settings'];
    if (st is Map) {
      showTabs = st['showTabs'] as bool? ?? showTabs;
      lyricsMode = st['lyricsMode'] as bool? ?? lyricsMode;
      keepAwake = st['keepAwake'] as bool? ?? keepAwake;
      profileName = st['profileName'] as String? ?? profileName;
      instrument = st['instrument'] as String? ?? instrument;
      highContrast = st['highContrast'] as bool? ?? highContrast;
      final cs = (st['chordStyle'] as num?)?.toInt();
      if (cs != null) chordStyle = cs == 1 ? 1 : 0;
      final ct = (st['cifraTheme'] as num?)?.toInt();
      if (ct != null) cifraTheme = ct.clamp(0, 2);
    }

    for (final id in (j['recent'] as List? ?? const []).cast<String>()) {
      if (!recentIds.contains(id)) recentIds.add(id);
    }
    final pl = j['plays'];
    if (pl is Map) {
      pl.forEach((k, v) {
        final n = (v as num).toInt();
        if (n > (plays[k as String] ?? 0)) plays[k] = n;
      });
    }
    _lerInicio(j);
    vitrine = null; // monta de novo, agora com o seu histórico
    final mt = j['meusTons'];
    if (mt is Map) {
      // o tom salvo neste celular vale mais que o do backup
      mt.forEach((k, v) =>
          meusTons.putIfAbsent(k as String, () => (v as num).toInt()));
    }
    final ar = j['albumRatings'];
    if (ar is Map) {
      ar.forEach((k, v) {
        if (v is Map) {
          albumRatings.putIfAbsent(
              k as String, () => Map<String, dynamic>.from(v));
        }
      });
    }
    _changed();
    return 'Backup importado: $newSongs cifras novas e $newPl playlists novas.';
  }

  /// Música aleatória (de uma lista de ids, ou da biblioteca toda).
  String? randomSongId([Iterable<String>? from]) {
    final ids = (from ?? songs.keys).where(songs.containsKey).toList();
    if (ids.isEmpty) return null;
    return ids[Random().nextInt(ids.length)];
  }
}