import 'package:flutter/material.dart';

import 'cifra_service.dart';
import 'deezer_service.dart';
import 'playlist_art.dart';
import 'song_menu.dart';
import 'state.dart';
import 'style_catalog.dart';
import 'web_fetcher.dart';

/// Página de um artista (aberta pela busca, por "Ver artista" ou pelos
/// artistas parecidos): cabeçalho com foto grande, abas "Mais acessadas" e
/// "Ordem alfabética", e "Artistas parecidos" no final.
class ArtistScreen extends StatefulWidget {
  final String name;
  final String? slug; // endereço no Cifra Club, ex: simply-red
  const ArtistScreen({super.key, required this.name, this.slug});

  @override
  State<ArtistScreen> createState() => _ArtistScreenState();
}

class _ArtistScreenState extends State<ArtistScreen> {
  late String _name = widget.name;
  late String _slug = widget.slug ?? CifraService.slugify(widget.name);
  List<SearchHit> _hits = []; // na ordem do site (mais acessadas primeiro)
  bool _alfabetica = false;
  bool _loading = false;
  String? _error;
  String? _progress;
  bool _cancel = false;
  List<DzArtist>? _parecidos;

  @override
  void initState() {
    super.initState();
    _load();
    _loadParecidos();
  }

  Future<void> _load({bool force = false}) async {
    final cached = appState.artistCache[_slug];
    var precisaBuscar = force || cached is! Map;
    if (cached is Map && !force) {
      _name = cached['name'] as String? ?? _name;
      _hits = (cached['hits'] as List).map((e) {
        final l = e as List;
        return SearchHit(CifraService.titleFor(l[0] as String, l[1] as String),
            l[1] as String, _name);
      }).toList();
      // lista antiga (guardada em ordem alfabética): atualiza por trás
      if (cached['pop'] != true) precisaBuscar = true;
      appState.ensureArtistImage(_name);
    }
    if (!precisaBuscar) {
      setState(() {});
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await CifraService.searchArtist(_name, slug: _slug);
      if (r.$2.isNotEmpty) {
        final data = r.$2.map((h) => [h.title, h.path]).toList();
        appState.cacheArtist(r.$3, r.$1, data);
        if (r.$3 != _slug) appState.cacheArtist(_slug, r.$1, data);
      }
      if (!mounted) return;
      setState(() {
        _name = r.$1;
        _slug = r.$3;
        _hits = r.$2;
        if (_hits.isEmpty) _error = 'Nenhuma música encontrada.';
      });
      appState.fetchArtistImage(r.$1, r.$4);
    } catch (e) {
      if (mounted && _hits.isEmpty) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadParecidos() async {
    try {
      final found = await DeezerService.searchArtists(widget.name);
      if (found.isEmpty) {
        if (mounted) setState(() => _parecidos = const []);
        return;
      }
      final want = normText(widget.name);
      final best = found.firstWhere((a) => normText(a.name) == want,
          orElse: () => found.first);
      final rel = await DeezerService.related(best.id);
      if (mounted) setState(() => _parecidos = rel);
    } catch (_) {
      if (mounted) setState(() => _parecidos = const []);
    }
  }

  Future<void> _saveAll() async {
    _cancel = false;
    final todo =
        _hits.where((h) => appState.songs[h.path]?.versions.any((v) => v.lines != null) != true).toList();
    for (var i = 0; i < todo.length && !_cancel; i++) {
      setState(() => _progress = 'Salvando ${i + 1}/${todo.length}…');
      try {
        final s = await CifraService.fetchSong(todo[i].path,
            fallbackArtist: _name);
        await appState.addSong(s);
      } catch (_) {}
    }
    if (mounted) setState(() => _progress = null);
  }

  @override
  Widget build(BuildContext context) {
    final list = _alfabetica
        ? ([..._hits]
          ..sort((a, b) => normText(a.title).compareTo(normText(b.title))))
        : _hits;
    final w = MediaQuery.of(context).size.width;

    final header = ListenableBuilder(
      listenable: appState,
      builder: (_, __) => CollectionHeader(
        cover: ArtistAvatar(_name, size: (w * 0.5).clamp(140, 220).toDouble()),
        title: _name,
        subtitle: _loading && _hits.isEmpty
            ? 'Carregando músicas…'
            : '${_hits.length} músicas',
        onShuffle: _hits.isEmpty
            ? null
            : () {
                final h = (_hits.toList()..shuffle()).first;
                abrirMusica(context, h.path, h.title, _name);
              },
        actions: [
          if (_progress != null)
            TextButton(
                onPressed: () => _cancel = true,
                child: Text('$_progress (parar)'))
          else
            IconButton(
              tooltip: 'Salvar todas no celular',
              icon: const Icon(Icons.download_for_offline_outlined),
              onPressed: _hits.isEmpty ? null : _saveAll,
            ),
          IconButton(
            tooltip: appState.isFavArtist(_name)
                ? 'Tirar dos artistas favoritos'
                : 'Favoritar artista',
            icon: Icon(
                appState.isFavArtist(_name)
                    ? Icons.favorite
                    : Icons.favorite_border,
                color: appState.isFavArtist(_name) ? Colors.redAccent : null),
            onPressed: () {
              final era = appState.isFavArtist(_name);
              appState.toggleFavArtist(_name, _slug);
              appState.ensureArtistImage(_name);
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(SnackBar(
                    duration: const Duration(seconds: 2),
                    content: Text(era
                        ? '$_name saiu dos artistas favoritos'
                        : '$_name entrou nos artistas favoritos (aparece no Início)')));
            },
          ),
          IconButton(
            tooltip: 'Atualizar lista do site',
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : () => _load(force: true),
          ),
        ],
      ),
    );

    final abas = Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: SegmentedButton<bool>(
        segments: const [
          ButtonSegment(value: false, label: Text('Mais acessadas')),
          ButtonSegment(value: true, label: Text('Ordem alfabética')),
        ],
        selected: {_alfabetica},
        showSelectedIcon: false,
        onSelectionChanged: (s) => setState(() => _alfabetica = s.first),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(_name, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: ListenableBuilder(
        listenable: appState,
        builder: (context, _) => ListView.builder(
          padding: const EdgeInsets.only(bottom: 24),
          itemCount: list.length + 4,
          itemBuilder: (context, i) {
            if (i == 0) return header;
            if (i == 1) return abas;
            if (i == 2) {
              if (_loading && _hits.isEmpty) {
                return const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()));
              }
              if (_error != null && _hits.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(children: [
                    Text(_error!),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.restart_alt),
                      label: const Text('Reiniciar conexão e tentar de novo'),
                      onPressed: () async {
                        await WebFetcher.reset();
                        if (mounted) _load(force: true);
                      },
                    ),
                  ]),
                );
              }
              return const SizedBox.shrink();
            }
            if (i == list.length + 3) return _parecidosView(w);
            final h = list[i - 3];
            return SongRow(
              path: h.path,
              title: h.title,
              artist: _name,
              showArtist: false,
              leading: _alfabetica
                  ? null
                  : SizedBox(
                      width: 22,
                      child: Text('${i - 2}',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                              color: Theme.of(context).hintColor,
                              fontSize: 13))),
              onTap: () => abrirMusica(context, h.path, h.title, _name),
            );
          },
        ),
      ),
    );
  }

  /// "Artistas parecidos": fotos redondas grandes (umas 2 e meia na tela),
  /// rolando para o lado.
  Widget _parecidosView(double w) {
    final p = _parecidos;
    if (p == null || p.isEmpty) return const SizedBox(height: 8);
    final size = (w - 32) / 2.5 - 12;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Padding(
        padding: EdgeInsets.fromLTRB(16, 24, 16, 12),
        child: Text('Artistas parecidos',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
      ),
      SizedBox(
        height: size + 44,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: p.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (context, i) {
            final a = p[i];
            return GestureDetector(
              onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => ArtistScreen(name: a.name))),
              child: SizedBox(
                width: size,
                child: Column(children: [
                  ClipOval(
                    child: a.picture.isEmpty
                        ? ArtistAvatar(a.name, size: size)
                        : Image.network(a.picture,
                            width: size,
                            height: size,
                            fit: BoxFit.cover,
                            cacheWidth: (size * 2).round(),
                            errorBuilder: (_, __, ___) =>
                                ArtistAvatar(a.name, size: size)),
                  ),
                  const SizedBox(height: 8),
                  Text(a.name,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                ]),
              ),
            );
          },
        ),
      ),
    ]);
  }
}
