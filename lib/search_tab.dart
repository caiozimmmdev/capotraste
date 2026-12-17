import 'package:flutter/material.dart';

import 'albums_tab.dart';
import 'artist_catalog.dart';
import 'artist_screen.dart';
import 'backdrops.dart';
import 'cifra_service.dart';
import 'deezer_service.dart';
import 'models.dart';
import 'playlist_art.dart';
import 'screens.dart';
import 'song_menu.dart';
import 'state.dart';
import 'style_catalog.dart';

/// Aba Buscar: um campo só e, embaixo, os filtros Todos / Músicas /
/// Artistas / Álbuns / Listas. Antes de digitar mostra as buscas recentes;
/// enquanto digita, sugestões; ao buscar, os resultados.
class SearchTab extends StatefulWidget {
  const SearchTab({super.key});
  @override
  State<SearchTab> createState() => _SearchTabState();
}

const _filtros = ['Todos', 'Músicas', 'Artistas', 'Álbuns', 'Listas'];

class _SearchTabState extends State<SearchTab> {
  final _c = TextEditingController();
  final _focus = FocusNode();
  int _filtro = 0;

  String _feita = ''; // última busca feita (texto)
  bool _loading = false;
  String? _error;
  List<SearchHit> _songs = [];
  List<DzArtist> _artists = [];
  List<(DzAlbum, DzArtist)> _albums = [];

  @override
  void dispose() {
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  String get _texto => _c.text.trim();
  bool get _mostrandoResultado => _feita.isNotEmpty && _texto == _feita;

  // ───────────── sugestões (só com o que já está no celular) ─────────────

  List<ArtistSuggestion> _sugArtistas(String q) {
    final mine = <ArtistSuggestion>[];
    appState.artistCache.forEach((slug, v) {
      if (v is Map && v['name'] is String) {
        mine.add(ArtistSuggestion(v['name'] as String, slug, true));
      }
    });
    final names = <String>{};
    for (final s in appState.songs.values) {
      if (s.artist.isNotEmpty && names.add(s.artist)) {
        mine.add(
            ArtistSuggestion(s.artist, CifraService.slugify(s.artist), true));
      }
    }
    return suggestArtists(q, mine: mine);
  }

  List<Playlist> _listas(String q) {
    final t = normText(q);
    if (t.isEmpty) return const [];
    return appState.playlists
        .where((p) => normText(p.name).contains(t))
        .toList();
  }

  // ───────────── ações ─────────────

  void _abrirArtista(String name, {String? slug}) {
    FocusManager.instance.primaryFocus?.unfocus();
    appState.addRecentSearch(name, 'artista', slug ?? '');
    Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => ArtistScreen(name: name, slug: slug)));
  }

  void _abrirMusica(SearchHit h) {
    FocusManager.instance.primaryFocus?.unfocus();
    appState.addRecentSearch(h.title, 'musica', '${h.path}|${h.artist}');
    abrirMusica(context, h.path, h.title, h.artist);
  }

  void _abrirLista(Playlist p) {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PlaylistScreen(
            title: p.name, playlistId: p.id, idsGetter: () => p.songIds),
      ),
    );
  }

  void _abrirAlbum(DzArtist a) {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.push(
        context, MaterialPageRoute(builder: (_) => ArtistAlbumsScreen(a)));
  }

  Future<T?> _semErro<T>(Future<T> f) async {
    try {
      return await f;
    } catch (_) {
      return null;
    }
  }

  Future<void> _buscar([String? texto]) async {
    if (texto != null) {
      _c.text = texto;
      _c.selection = TextSelection.collapsed(offset: texto.length);
    }
    final q = _texto;
    if (q.isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    appState.addRecentSearch(q, 'texto');
    setState(() {
      _feita = q;
      _loading = true;
      _error = null;
      _songs = [];
      _artists = [];
      _albums = [];
    });
    // as três buscas ao mesmo tempo
    final fSongs = _semErro(CifraService.searchSongs(q));
    final fArtists = _semErro(DeezerService.searchArtists(q));
    final fAlbums = _semErro(DeezerService.searchAlbums(q));
    final songs = await fSongs;
    final artists = await fArtists;
    final albums = await fAlbums;
    if (!mounted || _feita != q) return;
    setState(() {
      _songs = songs ?? [];
      _artists = artists ?? [];
      _albums = albums ?? [];
      _loading = false;
      if (_songs.isEmpty && _artists.isEmpty && _albums.isEmpty) {
        _error = 'Não achei nada com "$q". Confira a internet '
            'ou tente outro trecho do nome.';
      }
    });
  }

  void _usarRecente(int i) {
    final e = appState.recentSearches[i];
    switch (e[1]) {
      case 'artista':
        _abrirArtista(e[0], slug: e[2].isEmpty ? null : e[2]);
      case 'musica':
        final parts = e[2].split('|');
        _abrirMusica(
            SearchHit(e[0], parts[0], parts.length > 1 ? parts[1] : ''));
      default:
        _buscar(e[0]);
    }
  }

  // ───────────── pedaços da tela ─────────────

  Widget _titulo(String t, {VoidCallback? verTodos}) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 8, 6),
        child: Row(children: [
          Expanded(
            child: Text(t,
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ),
          if (verTodos != null)
            TextButton(onPressed: verTodos, child: const Text('Ver todos')),
        ]),
      );

  Widget _artistaTile(DzArtist a) => ListTile(
        leading: ClipOval(
          child: a.picture.isEmpty
              ? ArtistAvatar(a.name, size: 48)
              : Image.network(a.picture,
                  width: 48,
                  height: 48,
                  fit: BoxFit.cover,
                  cacheWidth: 144,
                  errorBuilder: (_, __, ___) => ArtistAvatar(a.name, size: 48)),
        ),
        title: Text(a.name),
        subtitle: const Text('Artista'),
        onTap: () => _abrirArtista(a.name),
      );

  Widget _albumTile((DzAlbum, DzArtist) x) => ListTile(
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: x.$1.cover.isEmpty
              ? const SizedBox(width: 48, height: 48, child: Icon(Icons.album))
              : Image.network(x.$1.cover,
                  width: 48,
                  height: 48,
                  fit: BoxFit.cover,
                  cacheWidth: 144,
                  errorBuilder: (_, __, ___) => const Icon(Icons.album)),
        ),
        title: Text(x.$1.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text('${x.$1.typeLabel} · ${x.$2.name}'),
        onTap: () => _abrirAlbum(x.$2),
      );

  Widget _listaTile(Playlist p) => ListTile(
        leading: PlaylistArt(p, size: 48, radius: 4),
        title: Text(p.name),
        subtitle: Text('Playlist · ${p.songIds.length} músicas'),
        onTap: () => _abrirLista(p),
      );

  Widget _musicaRow(SearchHit h) => SongRow(
        path: h.path,
        title: h.title,
        artist: h.artist,
        onTap: () => _abrirMusica(h),
      );

  String _subRecente(List<String> e) {
    if (e[1] == 'artista') return 'Artista';
    if (e[1] == 'musica') {
      final p = e[2].split('|');
      return p.length > 1 && p[1].isNotEmpty ? 'Música · ${p[1]}' : 'Música';
    }
    return 'Busca';
  }

  List<Widget> _recentes() {
    final r = appState.recentSearches;
    if (r.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            'Busque por música, artista, álbum ou pelas suas playlists.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Theme.of(context).hintColor),
          ),
        ),
      ];
    }
    return [
      _titulo('Buscas recentes'),
      for (var i = 0; i < r.length; i++)
        ListTile(
          leading: r[i][1] == 'artista'
              ? ArtistAvatar(r[i][0], size: 40)
              : Icon(r[i][1] == 'musica' ? Icons.music_note : Icons.history),
          title: Text(r[i][0], maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(_subRecente(r[i])),
          trailing: IconButton(
            tooltip: 'Tirar das recentes',
            icon: const Icon(Icons.close),
            onPressed: () => appState.removeRecentSearch(i),
          ),
          onTap: () => _usarRecente(i),
        ),
    ];
  }

  List<Widget> _sugestoes() {
    final q = _texto;
    final out = <Widget>[];
    bool mostra(int f) => _filtro == 0 || _filtro == f;
    if (mostra(2)) {
      for (final s in _sugArtistas(q).take(_filtro == 2 ? 15 : 4)) {
        out.add(ListTile(
          leading: ArtistAvatar(s.name, size: 40),
          title: Text(s.name),
          subtitle: Text(s.mine ? 'Artista · já buscado' : 'Artista'),
          onTap: () => _abrirArtista(s.name, slug: s.slug),
        ));
      }
    }
    if (mostra(1)) {
      for (final h
          in appState.localSongHits(q, limit: _filtro == 1 ? 15 : 5)) {
        out.add(_musicaRow(h));
      }
    }
    if (mostra(4)) {
      for (final p in _listas(q).take(_filtro == 4 ? 20 : 3)) {
        out.add(_listaTile(p));
      }
    }
    out.add(ListTile(
      leading: const Icon(Icons.travel_explore),
      title: Text('Buscar "$q"'),
      subtitle: const Text('Procura no Cifra Club e no Deezer'),
      onTap: () => _buscar(),
    ));
    return out;
  }

  Widget _vazio(String o) => Padding(
        padding: const EdgeInsets.all(24),
        child: Text('Nada encontrado em $o com esse nome.',
            style: TextStyle(color: Theme.of(context).hintColor)),
      );

  List<Widget> _resultados() {
    final out = <Widget>[];
    if (_loading) {
      out.add(const Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator())));
      return out;
    }
    final listas = _listas(_feita);
    if (_error != null && listas.isEmpty) {
      out.add(Padding(padding: const EdgeInsets.all(16), child: Text(_error!)));
      return out;
    }
    switch (_filtro) {
      case 1:
        out.addAll(_songs.map(_musicaRow));
        if (_songs.isEmpty) out.add(_vazio('Músicas'));
      case 2:
        out.addAll(_artists.map(_artistaTile));
        if (_artists.isEmpty) out.add(_vazio('Artistas'));
      case 3:
        out.addAll(_albums.map(_albumTile));
        if (_albums.isEmpty) out.add(_vazio('Álbuns'));
      case 4:
        out.addAll(listas.map(_listaTile));
        if (listas.isEmpty) out.add(_vazio('Listas'));
      default:
        if (_artists.isNotEmpty) {
          out.add(_titulo('Artistas',
              verTodos: _artists.length > 3
                  ? () => setState(() => _filtro = 2)
                  : null));
          out.addAll(_artists.take(3).map(_artistaTile));
        }
        if (_songs.isNotEmpty) {
          out.add(_titulo('Músicas',
              verTodos: _songs.length > 8
                  ? () => setState(() => _filtro = 1)
                  : null));
          out.addAll(_songs.take(8).map(_musicaRow));
        }
        if (_albums.isNotEmpty) {
          out.add(_titulo('Álbuns',
              verTodos: _albums.length > 4
                  ? () => setState(() => _filtro = 3)
                  : null));
          out.addAll(_albums.take(4).map(_albumTile));
        }
        if (listas.isNotEmpty) {
          out.add(_titulo('Suas playlists'));
          out.addAll(listas.map(_listaTile));
        }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final List<Widget> corpo;
        if (_texto.isEmpty) {
          corpo = _recentes();
        } else if (_mostrandoResultado) {
          corpo = _resultados();
        } else if (_texto.length >= 2) {
          corpo = _sugestoes();
        } else {
          corpo = const [];
        }
        return BrandBackground(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
              child: TextField(
                controller: _c,
                focusNode: _focus,
                textInputAction: TextInputAction.search,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _buscar(),
                decoration: InputDecoration(
                  hintText: 'O que você quer tocar?',
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(28),
                      borderSide: BorderSide.none),
                  suffixIcon: _c.text.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(() {
                            _c.clear();
                            _feita = '';
                            _error = null;
                          }),
                        ),
                ),
              ),
            ),
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: _filtros.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) => ChoiceChip(
                  label: Text(_filtros[i]),
                  selected: _filtro == i,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _filtro = i),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.only(bottom: 24),
                children: corpo,
              ),
            ),
          ]),
        );
      },
    );
  }
}
