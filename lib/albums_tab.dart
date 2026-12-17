import 'package:flutter/material.dart';
import 'albums_rated.dart';
import 'artist_catalog.dart';
import 'backdrops.dart';
import 'cifra_service.dart';
import 'deezer_service.dart';
import 'models.dart' show limparTitulo, partesDaFaixa;
import 'playlist_art.dart';
import 'screens.dart';
import 'state.dart';
import 'style_catalog.dart' show normText;

/// Caches só na memória: ao buscar o mesmo artista de novo, abre na hora.
final Map<int, List<DzAlbum>> _albumCache = {};
final Map<int, List<DzArtist>> _relatedCache = {};

Future<List<DzAlbum>> _loadAlbums(DzArtist a) async {
  var raw = _albumCache[a.id];
  if (raw == null) {
    raw = await DeezerService.albums(a.id);
    _albumCache[a.id] = raw;
  }
  // Agrupa as edições do mesmo álbum (Remastered, Deluxe, Expanded...) e
  // fica com a mais "original": tipo álbum antes de coletânea/single e a
  // data válida mais antiga. Mostra o título limpo e a data mais antiga.
  final groups = <String, List<DzAlbum>>{};
  for (final al in raw) {
    groups.putIfAbsent(normText(_cleanAlbum(al.title)), () => []).add(al);
  }
  bool validDate(String d) =>
      d.length >= 4 && !d.startsWith('0000') && d != '1900-01-01';
  int rank(String t) => switch (t) {
    'album' => 0,
    'ep' => 1,
    'compile' => 2,
    _ => 3,
  };
  final list = <DzAlbum>[];
  for (final g in groups.values) {
    final dates = g.map((e) => e.date).where(validDate).toList()..sort();
    final best = ([...g]..sort((x, y) {
      final r = rank(x.type).compareTo(rank(y.type));
      if (r != 0) return r;
      final xd = validDate(x.date) ? x.date : '9999';
      final yd = validDate(y.date) ? y.date : '9999';
      return xd.compareTo(yd);
    }))
        .first;
    list.add(DzAlbum(best.id, _cleanAlbum(best.title), best.cover,
        dates.isEmpty ? best.date : dates.first, best.type));
  }
  list.sort((x, y) {
    final xd = validDate(x.date) ? x.date : '9999';
    final yd = validDate(y.date) ? y.date : '9999';
    return xd.compareTo(yd);
  });
  return list;
}

/// Tira "(Remastered)", "(Deluxe Edition)", " - Remastered 2011" etc.
/// Mantém "(Live ...)", que é outro álbum de verdade.
String _cleanAlbum(String t) {
  const words = r'remaster|deluxe|expanded|edition|anniversary|bonus|'
      r'reissue|re-issue|version|mono|stereo|explicit|special|collector';
  var r = t
      .replaceAll(
      RegExp(r'\s*[\(\[][^\)\]]*(' + words + r')[^\)\]]*[\)\]]',
          caseSensitive: false),
      '')
      .replaceAll(
      RegExp(r'\s+-\s+[^-]*(' + words + r').*$', caseSensitive: false),
      '')
      .trim();
  return r.isEmpty ? t : r;
}

Future<List<DzArtist>> _loadRelated(DzArtist a) async {
  final c = _relatedCache[a.id];
  if (c != null) return c;
  try {
    final r = await DeezerService.related(a.id);
    _relatedCache[a.id] = r;
    return r;
  } catch (_) {
    return [];
  }
}

/// A nota é guardada por "artista + título do álbum", então continua valendo
/// mesmo se você buscar o artista outra vez.
String ratingKey(String artist, String title) =>
    '${normText(artist)}|${normText(title)}';

/// Tira "(Remastered)", " - Live" etc. para achar a cifra.
String _cleanTrack(String t) => t
    .replaceAll(RegExp(r'\s*[\(\[].*?[\)\]]'), '')
    .replaceAll(RegExp(r'\s+-\s+.*$'), '')
    .trim();

String _fmtRating(double r) {
  final s = r == r.roundToDouble() ? '${r.toInt()}' : '$r';
  return s.replaceAll('.', ',');
}

/// Abrir a cifra de uma faixa (usado pela aba e pela tela do artista).
mixin _TrackOpener<T extends StatefulWidget> on State<T> {
  bool busy = false;

  void snack(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> openHit(SearchHit h, String artist) async {
    setState(() => busy = true);
    try {
      if (!appState.songs.containsKey(h.path)) {
        final s = await CifraService.fetchSong(h.path,
            fallbackArtist: h.artist.isEmpty ? artist : h.artist);
        await appState.addSong(s);
      }
    } catch (e) {
      if (mounted) setState(() => busy = false);
      snack('Erro ao abrir a cifra: $e');
      return;
    }
    if (!mounted) return;
    setState(() => busy = false);
    await openSong(context, h.path);
    if (mounted) FocusManager.instance.primaryFocus?.unfocus();
  }

  Future<void> openTrack(String artist, String rawTitle) async {
    if (busy) return;
    final title = _cleanTrack(rawTitle);
    final na = normText(artist), nt = normText(title);
    final slugA = CifraService.slugify(artist);

    // 1) já está salva no celular? abre na hora (funciona offline)
    for (final s in appState.songs.values) {
      final sameArtist =
          normText(s.artist) == na || s.id.startsWith('/$slugA/');
      final semCifra = s.versions.isNotEmpty &&
          s.versions.every((v) => v.hasChords == false);
      if (sameArtist && normText(s.title) == nt && !semCifra) {
        await openSong(context, s.id);
        return;
      }
    }

    // 2) procura no Cifra Clube: "artista + título"
    setState(() => busy = true);
    var hits = <SearchHit>[];
    try {
      hits = await CifraService.searchSongs('$artist $title');
    } catch (_) {}
    if (!mounted) return;
    setState(() => busy = false);

    final mine = hits.where((h) => h.path.startsWith('/$slugA/')).toList();
    final exact = mine.where((h) => normText(h.title) == nt).toList();
    if (exact.length == 1) {
      await openHit(exact.first, artist);
      return;
    }
    if (exact.length > 1) {
      // várias páginas com o mesmo nome: abre a que tem cifra
      setState(() => busy = true);
      final p = await escolherVersaoComCifra(
          [for (final h in exact) h.path], artist);
      if (!mounted) return;
      setState(() => busy = false);
      if (p != null) {
        await openSong(context, p);
        return;
      }
    }
    final list = mine.isNotEmpty ? mine : hits;
    if (list.isEmpty) {
      snack('Não achei a cifra de "$title" no Cifra Clube.');
      return;
    }
    final pick = await showModalBottomSheet<SearchHit>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints:
          BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text('Não achei exatamente "$title". Qual dessas?',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold)),
            ),
            Flexible(
              child: ListView(shrinkWrap: true, children: [
                for (final h in list)
                  ListTile(
                    title: Text(h.title,
                        style: TextStyle(
                            color: Theme.of(ctx).colorScheme.primary,
                            fontWeight: FontWeight.w600)),
                    subtitle: Text(h.artist.isEmpty
                        ? CifraService.artistFromPath(h.path)
                        : h.artist),
                    onTap: () => Navigator.pop(ctx, h),
                  ),
              ]),
            ),
          ]),
        ),
      ),
    );
    if (pick != null && mounted) await openHit(pick, artist);
  }
}

/// Cabeçalho do artista + "Artistas semelhantes" + lista de álbuns.
/// Usado pela aba Álbuns e pela tela de um artista semelhante.
List<Widget> _artistSection(
    BuildContext context, {
      required DzArtist artist,
      required List<DzAlbum> albums,
      required bool singles,
      required ValueChanged<bool> onSingles,
      required List<DzArtist> related,
      required ValueChanged<DzArtist> onRelated,
      required Future<void> Function(String title) onTrack,
      VoidCallback? onClose,
      List<DzArtist> didYouMean = const [],
      ValueChanged<DzArtist>? onPick,
    }) {
  final shown = albums.where((a) => singles || a.type != 'single').toList();
  final hint = Theme.of(context).hintColor;
  return [
    Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
      child: Row(children: [
        ListenableBuilder(
            listenable: appState,
            builder: (_, __) => ArtistAvatar(artist.name, size: 52)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(artist.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style:
                const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            Text('${shown.length} álbuns', style: TextStyle(color: hint)),
          ]),
        ),
        FilterChip(
          label: const Text('Singles'),
          selected: singles,
          onSelected: onSingles,
        ),
        if (onClose != null)
          IconButton(
              tooltip: 'Fechar artista',
              icon: const Icon(Icons.close),
              onPressed: onClose),
      ]),
    ),
    if (didYouMean.isNotEmpty && onPick != null)
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('Você quis dizer:', style: TextStyle(color: hint)),
          for (final c in didYouMean)
            ActionChip(
              visualDensity: VisualDensity.compact,
              label: Text(c.name),
              onPressed: () => onPick(c),
            ),
        ]),
      ),
    if (related.isNotEmpty) ...[
      const Padding(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 6),
        child: Text('Artistas semelhantes',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      ),
      SizedBox(
        height: 108,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: related.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (_, i) {
            final r = related[i];
            return InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => onRelated(r),
              child: SizedBox(
                width: 76,
                child: Column(children: [
                  CircleAvatar(
                    radius: 30,
                    backgroundImage:
                    r.picture.isEmpty ? null : NetworkImage(r.picture),
                    child: r.picture.isEmpty
                        ? Text(r.name.isEmpty ? '?' : r.name[0].toUpperCase())
                        : null,
                  ),
                  const SizedBox(height: 6),
                  Text(r.name,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12)),
                ]),
              ),
            );
          },
        ),
      ),
      const SizedBox(height: 8),
    ],
    for (final al in shown)
      _AlbumCard(
        key: ValueKey('${artist.id}-${al.id}'),
        album: al,
        artist: artist.name,
        onTrack: onTrack,
      ),
  ];
}

class AlbumsTab extends StatefulWidget {
  const AlbumsTab({super.key});
  @override
  State<AlbumsTab> createState() => _AlbumsTabState();
}

class _AlbumsTabState extends State<AlbumsTab> with _TrackOpener<AlbumsTab> {
  final _c = TextEditingController();
  bool _loading = false;
  bool _singles = false;
  bool _avaliados = false; // aba "Avaliados" aberta
  String? _error;
  List<DzArtist> _cands = [];
  DzArtist? _artist;
  List<DzAlbum> _albums = [];
  List<DzArtist> _related = [];

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  // sugestões enquanto digita (mesma lista da busca normal)
  List<ArtistSuggestion> _sugs = [];
  bool _showSugs = false;

  List<ArtistSuggestion> _suggest(String q) {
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

  void _onChanged(String v) {
    setState(() {
      _showSugs = v.trim().length >= 2;
      _sugs = _showSugs ? _suggest(v) : [];
    });
  }

  Future<void> _search([String? q]) async {
    final text = (q ?? _c.text).trim();
    if (text.isEmpty) return;
    _c.text = text;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _showSugs = false;
      _sugs = [];
      _loading = true;
      _error = null;
    });
    try {
      final r = await DeezerService.searchArtists(text);
      if (r.isEmpty) {
        setState(() {
          _error = 'Não achei esse artista.';
          _cands = [];
          _artist = null;
          _albums = [];
          _related = [];
        });
        return;
      }
      final want = normText(text);
      final exact = r.where((a) => normText(a.name) == want).toList();
      final pick = exact.isNotEmpty ? exact.first : r.first;
      // se o nome não bateu exatamente, oferece os outros candidatos
      _cands = exact.isNotEmpty ? [] : r;
      await _load(pick);
    } catch (e) {
      if (mounted) {
        setState(() => _error =
        'Não consegui buscar os álbuns. Verifique a internet e tente de novo.\n($e)');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _load(DzArtist a) async {
    setState(() => _loading = true);
    final list = await _loadAlbums(a);
    final rel = await _loadRelated(a);
    if (!mounted) return;
    setState(() {
      _artist = a;
      _albums = list;
      _related = rel.where((r) => r.id != a.id).toList();
      _error = list.isEmpty ? 'Nenhum álbum encontrado para ${a.name}.' : null;
    });
    appState.ensureArtistImage(a.name);
  }

  /// Fecha o artista, mas mantém o texto digitado na busca.
  void _close() => setState(() {
    _artist = null;
    _albums = [];
    _related = [];
    _cands = [];
    _error = null;
  });

  @override
  Widget build(BuildContext context) {
    final a = _artist;
    final nAval = appState.albumRatings.length;
    return Scaffold(
      appBar: AppBar(title: const Text('Álbuns')),
      body: BrandBackground(
        show: a == null || _avaliados,
        child: Column(children: [
          // Discografia (busca por artista) | Avaliados (os que você deu nota)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                      value: false,
                      icon: Icon(Icons.library_music),
                      label: Text('Discografia')),
                  ButtonSegment(
                      value: true,
                      icon: Icon(Icons.star_rounded),
                      label: Text(nAval == 0 ? 'Avaliados' : 'Avaliados ($nAval)')),
                ],
                selected: {_avaliados},
                onSelectionChanged: (v) {
                  FocusManager.instance.primaryFocus?.unfocus();
                  setState(() => _avaliados = v.first);
                },
              ),
            ),
          ),
          if (_avaliados)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: RatedAlbumsView(onTrack: openTrack),
              ),
            ),
          if (!_avaliados) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: TextField(
              controller: _c,
              textInputAction: TextInputAction.search,
              onChanged: _onChanged,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                hintText: 'Nome da banda ou artista',
                border: const OutlineInputBorder(),
                suffixIcon: _c.text.isEmpty
                    ? IconButton(
                    icon: const Icon(Icons.search),
                    onPressed: () => _search())
                    : Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(() {
                      _c.clear();
                      _showSugs = false;
                      _sugs = [];
                    }),
                  ),
                  IconButton(
                      icon: const Icon(Icons.search),
                      onPressed: () => _search()),
                ]),
              ),
            ),
          ),
          if (_loading || busy) const LinearProgressIndicator(),
          Expanded(
            child: _showSugs
                ? ListView(
                keyboardDismissBehavior:
                ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  for (final s in _sugs)
                    ListTile(
                      leading: ArtistAvatar(s.name, size: 40),
                      title: Text(s.name),
                      subtitle: s.mine
                          ? const Text('Já buscado / na biblioteca')
                          : null,
                      onTap: () => _search(s.name),
                    ),
                  ListTile(
                    leading: const Icon(Icons.travel_explore),
                    title: Text('Buscar "${_c.text.trim()}"'),
                    subtitle:
                    const Text('Se o nome não estiver na lista'),
                    onTap: () => _search(),
                  ),
                ])
                : ListView(
              keyboardDismissBehavior:
              ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                if (_error != null)
                  Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(_error!)),
                if (a == null && _error == null && !_loading)
                  ListenableBuilder(
                    listenable: appState,
                    builder: (context, _) {
                      final mine = appState.topArtists(limit: 10);
                      return Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                  'Busque uma banda para ver os álbuns, abrir as '
                                      'cifras de cada faixa e dar suas notas.',
                                  style: TextStyle(
                                      color: Theme.of(context).hintColor)),
                              if (mine.isNotEmpty) ...[
                                const SizedBox(height: 16),
                                const Text('Seus artistas',
                                    style: TextStyle(
                                        fontWeight: FontWeight.bold)),
                                const SizedBox(height: 8),
                                Wrap(spacing: 8, runSpacing: 4, children: [
                                  for (final s in mine)
                                    ActionChip(
                                        label: Text(s.name),
                                        onPressed: () => _search(s.name)),
                                ]),
                              ],
                            ]),
                      );
                    },
                  ),
                if (a != null)
                  ..._artistSection(
                    context,
                    artist: a,
                    albums: _albums,
                    singles: _singles,
                    onSingles: (v) => setState(() => _singles = v),
                    related: _related,
                    // o semelhante abre numa tela separada: a busca
                    // original continua como estava
                    onRelated: (r) => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => ArtistAlbumsScreen(r))),
                    onTrack: (t) => openTrack(a.name, t),
                    onClose: _close,
                    didYouMean:
                    _cands.where((c) => c.id != a.id).toList(),
                    onPick: (c) async {
                      try {
                        await _load(c);
                      } catch (e) {
                        snack('Não consegui carregar: $e');
                      } finally {
                        if (mounted) setState(() => _loading = false);
                      }
                    },
                  ),
              ],
            ),
          ),
          ],
        ]),
      ),
    );
  }
}

/// Álbuns de um artista semelhante, aberto por cima da busca.
class ArtistAlbumsScreen extends StatefulWidget {
  final DzArtist artist;
  const ArtistAlbumsScreen(this.artist, {super.key});
  @override
  State<ArtistAlbumsScreen> createState() => _ArtistAlbumsScreenState();
}

class _ArtistAlbumsScreenState extends State<ArtistAlbumsScreen>
    with _TrackOpener<ArtistAlbumsScreen> {
  bool _loading = true;
  bool _singles = false;
  String? _error;
  List<DzAlbum> _albums = [];
  List<DzArtist> _related = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await _loadAlbums(widget.artist);
      final rel = await _loadRelated(widget.artist);
      if (!mounted) return;
      setState(() {
        _albums = list;
        _related = rel.where((r) => r.id != widget.artist.id).toList();
        _error = list.isEmpty ? 'Nenhum álbum encontrado.' : null;
      });
      appState.ensureArtistImage(widget.artist.name);
    } catch (e) {
      if (mounted) {
        setState(() => _error =
        'Não consegui carregar os álbuns. Verifique a internet.\n($e)');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.artist;
    return Scaffold(
      appBar: AppBar(title: Text(a.name)),
      body: Column(children: [
        if (_loading || busy) const LinearProgressIndicator(),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              if (_error != null)
                Padding(
                    padding: const EdgeInsets.all(16), child: Text(_error!)),
              if (!_loading)
                ..._artistSection(
                  context,
                  artist: a,
                  albums: _albums,
                  singles: _singles,
                  onSingles: (v) => setState(() => _singles = v),
                  related: _related,
                  onRelated: (r) => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => ArtistAlbumsScreen(r))),
                  onTrack: (t) => openTrack(a.name, t),
                ),
            ],
          ),
        ),
      ]),
    );
  }
}

class _AlbumCard extends StatefulWidget {
  final DzAlbum album;
  final String artist;
  final Future<void> Function(String title) onTrack;
  const _AlbumCard(
      {super.key,
        required this.album,
        required this.artist,
        required this.onTrack});
  @override
  State<_AlbumCard> createState() => _AlbumCardState();
}

class _AlbumCardState extends State<_AlbumCard>
    with AutomaticKeepAliveClientMixin {
  bool _open = false;
  bool _loading = false;
  String? _err;
  List<DzTrack>? _tracks;
  late double _rating;

  String get _key => ratingKey(widget.artist, widget.album.title);

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _rating = appState.albumRating(_key);
  }

  Future<void> _toggle() async {
    setState(() => _open = !_open);
    if (_open && _tracks == null && !_loading) await _loadTracks();
  }

  Future<void> _loadTracks() async {
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      final t = await DeezerService.tracks(widget.album.id);
      if (mounted) setState(() => _tracks = t);
    } catch (e) {
      if (mounted) {
        setState(() => _err = 'Não consegui carregar as faixas. Toque para tentar de novo.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final al = widget.album;
    final cs = Theme.of(context).colorScheme;
    final info = [al.typeLabel, if (al.year.isNotEmpty) al.year].join(' · ');
    final big = (MediaQuery.of(context).size.width * 0.36).clamp(100.0, 150.0);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        InkWell(
          onTap: _toggle,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(children: [
              // a capa cresce suave quando o álbum abre e volta ao fechar
              AnimatedContainer(
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeInOutCubic,
                width: _open ? big : 72,
                height: _open ? big : 72,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(_open ? 12 : 8),
                  child: al.cover.isEmpty
                      ? const Icon(Icons.album, size: 40)
                      : Image.network(al.cover,
                      fit: BoxFit.cover,
                      cacheWidth: 420,
                      errorBuilder: (_, __, ___) =>
                      const Icon(Icons.album, size: 40)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(al.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 15)),
                      Text(info,
                          style: TextStyle(
                              color: Theme.of(context).hintColor,
                              fontSize: 12)),
                      const SizedBox(height: 4),
                      Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            StarRating(
                              value: _rating,
                              size: 26,
                              onChanged: (v) {
                                setState(() => _rating = v);
                                appState.setAlbumRating(
                                    _key, al.title, widget.artist, v,
                                    cover: al.cover, albumId: al.id);
                              },
                            ),
                            const SizedBox(width: 8),
                            if (_rating > 0)
                              Text(_fmtRating(_rating),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Colors.amber)),
                          ]),
                    ]),
              ),
              Icon(_open ? Icons.expand_less : Icons.expand_more),
            ]),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          alignment: Alignment.topCenter,
          child: !_open
              ? const SizedBox(width: double.infinity)
              : Column(children: [
            const Divider(height: 1),
            if (_loading)
              const Padding(
                  padding: EdgeInsets.all(16),
                  child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2))),
            if (_err != null)
              ListTile(
                  title: Text(_err!),
                  leading: const Icon(Icons.refresh),
                  onTap: _loadTracks),
            if (_tracks != null && _tracks!.isEmpty)
              const ListTile(title: Text('Sem faixas listadas.')),
            for (final t in _tracks ?? const <DzTrack>[])
              // "Holiday / Boulevard of Broken Dreams" vira duas linhas
              for (final nome in partesDaFaixa(t.title).length > 1
                  ? partesDaFaixa(t.title)
                  : [t.shortTitle])
              ListTile(
                dense: true,
                leading: SizedBox(
                    width: 24,
                    child: Text('${t.number}',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: Theme.of(context).hintColor))),
                title: Text(limparTitulo(nome),
                    style: TextStyle(
                        color: cs.primary, fontWeight: FontWeight.w600)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => widget.onTrack(nome),
              ),
          ]),
        ),
      ]),
    );
  }
}

/// Cinco estrelas com meia estrela: toque na metade esquerda da estrela para
/// 0,5, na direita para inteira, ou arraste o dedo para os lados. Tocar na
/// nota atual de novo remove a nota.
class StarRating extends StatelessWidget {
  final double value;
  final double size;
  final ValueChanged<double> onChanged;
  const StarRating(
      {super.key,
        required this.value,
        required this.onChanged,
        this.size = 28});

  double _at(double dx) => ((dx / size) * 2).ceil().clamp(0, 10) / 2;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (d) {
        final v = _at(d.localPosition.dx);
        onChanged(v == value ? 0 : v);
      },
      onHorizontalDragUpdate: (d) {
        final v = _at(d.localPosition.dx);
        if (v != value) onChanged(v);
      },
      child: SizedBox(
        width: size * 5,
        height: size,
        child: Row(children: [
          for (var i = 0; i < 5; i++)
            SizedBox(
              width: size,
              child: Icon(
                value >= i + 1
                    ? Icons.star_rounded
                    : value >= i + 0.5
                    ? Icons.star_half_rounded
                    : Icons.star_outline_rounded,
                size: size,
                color: Colors.amber,
              ),
            ),
        ]),
      ),
    );
  }
}