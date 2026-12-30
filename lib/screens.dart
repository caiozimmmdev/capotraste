import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'albums_tab.dart';
import 'backdrops.dart';
import 'em_alta.dart' show emAltaId;
import 'home_tab.dart';
import 'marca_zimmmdev.dart';
import 'models.dart';
import 'playlist_dialogs.dart';
import 'playlist_art.dart';
import 'playlists_tab.dart';
import 'restore_backup.dart';
import 'search_tab.dart';
import 'settings_tab.dart';
import 'shared_playlists.dart';
import 'song_menu.dart';
import 'song_screen.dart';
import 'state.dart';
import 'style_catalog.dart';

/// Abre a cifra. Fecha o teclado antes (para ele não reaparecer ao voltar)
/// e registra em "Tocadas recentemente".
Future<void> openSong(BuildContext context, String id) {
  FocusManager.instance.primaryFocus?.unfocus();
  appState.markPlayed(id);
  // abre por cima de tudo: só na cifra a barra de baixo some
  return Navigator.of(context, rootNavigator: true)
      .push(MaterialPageRoute(builder: (_) => SongScreen(id)));
}

Future<String?> askText(BuildContext context, String title, String hint) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
          controller: c,
          autofocus: true,
          decoration: InputDecoration(hintText: hint)),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            child: const Text('Criar')),
      ],
    ),
  );
}

/// Lista completa de playlists, com busca (opção "Outras" do menu "+").
/// "Salvar em uma playlist" (como no Spotify): cada playlist com a capinha
/// antes do nome; tocar em qualquer parte da linha marca ou desmarca.
/// No fim, "Concluído" salva as mudanças (põe e tira de uma vez).
Future<void> pickPlaylistAndAdd(BuildContext context, String songId) async {
  // as últimas playlists usadas aparecem primeiro
  final idx = {
    for (var i = 0; i < appState.playlists.length; i++) appState.playlists[i].id: i
  };
  // só as playlists do usuário (as prontas não recebem músicas)
  final ordered = appState.playlists
      .where((p) => p.id != emAltaId && !appState.isNativa(p))
      .toList()
    ..sort((a, b) {
      final c = (b.usedAt ?? 0).compareTo(a.usedAt ?? 0);
      return c != 0 ? c : idx[a.id]!.compareTo(idx[b.id]!);
    });
  final antes = {
    for (final p in ordered)
      if (p.songIds.contains(songId)) p.id
  };
  final marcadas = {...antes};
  final busca = ValueNotifier<String>('');

  final acao = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SizedBox(
        height: MediaQuery.of(ctx).size.height * 0.8,
        child: StatefulBuilder(builder: (ctx, setSheet) {
          final cs = Theme.of(ctx).colorScheme;
          return Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(children: [
                Expanded(
                  child: Text('Salvar em uma playlist',
                      style: TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold)),
                ),
                FilledButton.tonalIcon(
                  icon: Icon(Icons.add),
                  label: Text('Nova'),
                  onPressed: () => Navigator.pop(ctx, '__new__'),
                ),
              ]),
            ),
            if (ordered.length > 8)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TextField(
                  decoration: InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Procurar playlist',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) => busca.value = v,
                ),
              ),
            Expanded(
              child: ValueListenableBuilder<String>(
                valueListenable: busca,
                builder: (_, texto, __) {
                  final t = normText(texto);
                  final lista = t.isEmpty
                      ? ordered
                      : ordered
                          .where((p) => normText(p.name).contains(t))
                          .toList();
                  if (lista.isEmpty) {
                    return Center(
                        child: Text('Nenhuma playlist com esse nome'));
                  }
                  return ListView.builder(
                    itemCount: lista.length,
                    itemBuilder: (_, i) {
                      final p = lista[i];
                      final on = marcadas.contains(p.id);
                      return ListTile(
                        leading: PlaylistArt(p, size: 48, radius: 6),
                        title: Text(p.name,
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text('${p.songIds.length} músicas'),
                        trailing: Icon(
                            on ? Icons.check_circle : Icons.circle_outlined,
                            color: on ? cs.primary : cs.outline),
                        onTap: () => setSheet(() =>
                            on ? marcadas.remove(p.id) : marcadas.add(p.id)),
                      );
                    },
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(ctx, '__ok__'),
                  child: Text('Concluído'),
                ),
              ),
            ),
          ]);
        }),
      ),
    ),
  );
  if (acao == null || !context.mounted) return;

  if (acao == '__new__') {
    final d = await showPlaylistEditor(context);
    if (d == null) return;
    final pid = await appState.createPlaylist(d.name,
        kind: d.kind, icon: d.icon, color: d.color, cover: d.cover);
    await appState.addToPlaylist(pid, songId);
    if (context.mounted) _aviso(context, 'Adicionada a "${d.name}"');
    return;
  }

  final novas = marcadas.difference(antes);
  final tiradas = antes.difference(marcadas);
  for (final pid in novas) {
    await appState.addToPlaylist(pid, songId);
  }
  for (final pid in tiradas) {
    await appState.removeFromPlaylist(pid, songId);
  }
  if (!context.mounted || (novas.isEmpty && tiradas.isEmpty)) return;
  String nome(String id) => appState.playlists.firstWhere((p) => p.id == id).name;
  _aviso(
      context,
      novas.length == 1 && tiradas.isEmpty
          ? 'Adicionada a "${nome(novas.first)}"'
          : tiradas.length == 1 && novas.isEmpty
              ? 'Tirada de "${nome(tiradas.first)}"'
              : 'Playlists atualizadas');
}

void _aviso(BuildContext context, String t) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(t)));
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0; // começa na Home

  @override
  void initState() {
    super.initState();
    // instalação nova: traz o backup de volta sozinho
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) restaurarNaPrimeiraAbertura(context);
    });
  }

  // Cada aba tem a sua própria pilha de telas. Assim, ao abrir uma playlist
  // ou um artista, a barra de baixo continua aparecendo. Só a cifra abre
  // por cima de tudo (ver openSong).
  final _navs = List.generate(5, (_) => GlobalKey<NavigatorState>());

  static const _abas = <Widget>[
    HomeTab(),
    SearchTab(),
    AlbumsTab(),
    PlaylistsTab(),
    SettingsTab(),
  ];

  Widget _pilha(int i) => Navigator(
        key: _navs[i],
        onGenerateRoute: (settings) => MaterialPageRoute(
          settings: settings,
          builder: (_) => Material(
            type: MaterialType.transparency,
            child: _abas[i],
          ),
        ),
      );

  void _trocar(int i) {
    if (i == _tab) {
      // tocar de novo na aba atual volta para o começo dela
      _navs[i].currentState?.popUntil((r) => r.isFirst);
    } else {
      setState(() => _tab = i);
    }
  }

  /// O Z da ZimmmDev no canto direito da barra de baixo, que fica visível em
  /// todas as telas das abas.
  Widget _comZ(Widget barra) => Stack(children: [
        barra,
        Positioned(
          right: 12,
          bottom: (MediaQuery.viewPaddingOf(context).bottom - 4)
              .clamp(2.0, 100.0)
              .toDouble(),
          child: ZDoCanto(),
        ),
      ]);

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        final nav = _navs[_tab].currentState;
        if (nav != null && nav.canPop()) {
          nav.pop(); // volta uma tela dentro da aba
        } else if (_tab != 0) {
          setState(() => _tab = 0); // volta para o Início
        } else {
          SystemNavigator.pop(); // fecha o app
        }
      },
      child: Scaffold(
        // IndexedStack mantém cada aba viva: ao voltar para Buscar, o último
        // resultado continua lá.
        body: SafeArea(
          bottom: false,
          child: IndexedStack(
            index: _tab,
            children: [for (var i = 0; i < 5; i++) _pilha(i)],
          ),
        ),
        bottomNavigationBar: NavigationBarTheme(
          data: NavigationBarThemeData(
            labelTextStyle:
            const WidgetStatePropertyAll(TextStyle(fontSize: 11, letterSpacing: 0)),
          ),
          child: _comZ(NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: _trocar,
            destinations: const [
              NavigationDestination(icon: Icon(Icons.home), label: 'Início'),
              NavigationDestination(icon: Icon(Icons.search), label: 'Buscar'),
              NavigationDestination(icon: Icon(Icons.album), label: 'Álbuns'),
              NavigationDestination(
                  icon: Icon(Icons.queue_music), label: 'Playlists'),
              NavigationDestination(
                  icon: Icon(Icons.settings), label: 'Configurações'),
            ],
          )),
        ),
      ),
    );
  }
}

class PlaylistScreen extends StatefulWidget {
  final String title;
  final String? playlistId;

  /// Se for a tela de um artista, o nome dele (foto grande no cabeçalho).
  final String? artist;
  final List<String> Function() idsGetter;

  /// Capa de álbum (álbum aberto como playlist).
  final String? coverUrl;

  /// Texto de "procurando…" enquanto a lista ainda está carregando
  /// (null = terminou).
  final ValueListenable<String?>? status;
  const PlaylistScreen(
      {super.key,
        required this.title,
        required this.idsGetter,
        this.playlistId,
        this.artist,
        this.coverUrl,
        this.status});

  @override
  State<PlaylistScreen> createState() => _PlaylistScreenState();
}

/// Ordem da lista (botão "Classificar").
enum _Ordem { artista, titulo, recentes, tocadas }

const _nomesOrdem = {
  _Ordem.artista: 'Artista',
  _Ordem.titulo: 'Título',
  _Ordem.recentes: 'Adicionadas recentemente',
  _Ordem.tocadas: 'Mais tocadas',
};

class _PlaylistScreenState extends State<PlaylistScreen> {
  _Ordem _ordem = _Ordem.artista;
  bool _buscando = false;
  String _filtro = '';
  final _busca = TextEditingController();

  bool get _isFavs => widget.playlistId == null && widget.title == 'Favoritas';

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  Playlist? _playlist() {
    final id = widget.playlistId;
    if (id == null) return null;
    final i = appState.playlists.indexWhere((p) => p.id == id);
    return i < 0 ? null : appState.playlists[i];
  }

  PlaylistStyle _style() {
    final p = _playlist();
    if (p != null) return styleOf(p);
    if (widget.artist != null) {
      return styleFromKeys('note', null, widget.artist!);
    }
    if (_isFavs) {
      return const PlaylistStyle(
          Icons.favorite, [Color(0xFF450AF5), Color(0xFFC4EFD9)]);
    }
    return const PlaylistStyle(
        Icons.queue_music, [Color(0xFFFF8A00), Color(0xFFE91E63)]);
  }

  List<Song> _ordenar(List<Song> songs) {
    int t(Song a, Song b) =>
        normText(a.title).compareTo(normText(b.title));
    final l = [...songs];
    switch (_ordem) {
      case _Ordem.artista:
        l.sort((a, b) {
          final c = normText(a.artist).compareTo(normText(b.artist));
          return c != 0 ? c : t(a, b);
        });
      case _Ordem.titulo:
        l.sort(t);
      case _Ordem.recentes:
        return l.reversed.toList(); // a lista guarda na ordem em que entraram
      case _Ordem.tocadas:
        l.sort((a, b) {
          final c = (appState.plays[b.id] ?? 0).compareTo(appState.plays[a.id] ?? 0);
          return c != 0 ? c : t(a, b);
        });
    }
    return l;
  }

  Widget _capa(double size) {
    final p = _playlist();
    if (p != null) return PlaylistArt(p, size: size, radius: 8);
    final url = widget.coverUrl;
    if (url != null && url.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.network(url,
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (c, e, s) => SizedBox(
                width: size,
                height: size,
                child: Icon(Icons.album, size: size * 0.5))),
      );
    }
    if (widget.artist != null) return ArtistAvatar(widget.artist!, size: size);
    final st = _style();
    return PlaylistArtView(
        colors: st.colors, icon: st.icon, size: size, radius: 8);
  }

  Widget _linha(Song s) {
    final row = SongRow(
      path: s.id,
      title: s.title,
      artist: s.artist,
      playlistId: widget.playlistId,
      showArtist: widget.artist == null,
      onTap: () => openSong(context, s.id),
    );
    final pid = widget.playlistId;
    final pl = _playlist();
    // playlists prontas (humor, estilo, Em alta) não deixam remover músicas
    final podeRemover =
        (pid != null && pl != null && !appState.isNativa(pl)) || _isFavs;
    final fav = appState.favs.contains(s.id);
    return Dismissible(
      key: ValueKey('pl-${s.id}'),
      direction: podeRemover
          ? DismissDirection.horizontal
          : DismissDirection.startToEnd,
      // para a direita: favorita / desfavorita (continua na playlist)
      background: Container(
        color: fav ? Colors.grey.shade700 : Colors.redAccent,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(fav ? Icons.heart_broken : Icons.favorite, color: Colors.white),
          const SizedBox(width: 8),
          Text(fav ? 'Desfavoritar' : 'Favoritar',
              style: const TextStyle(color: Colors.white)),
        ]),
      ),
      // para a esquerda: remove (sempre pergunta antes)
      secondaryBackground: Container(
        color: Colors.red.shade900,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: const Row(mainAxisSize: MainAxisSize.min, children: [
          Text('Remover', style: TextStyle(color: Colors.white)),
          SizedBox(width: 8),
          Icon(Icons.delete_outline, color: Colors.white),
        ]),
      ),
      confirmDismiss: (dir) async {
        if (dir == DismissDirection.startToEnd) {
          await alternarFavorita(context, s.id, s.title, s.artist);
          return false; // a linha não some
        }
        if (_isFavs) {
          if (await confirmar(context, 'Tirar das Favoritas?',
              '"${s.title}" sai das Favoritas. A cifra continua no app.',
              'Tirar')) {
            await appState.toggleFav(s.id);
          }
          return false;
        }
        final p = _playlist();
        if (p == null) return false;
        if (await confirmar(context, 'Remover da playlist?',
            '"${s.title}" sai de "${p.name}". A cifra continua no app.',
            'Remover')) {
          await appState.removeFromPlaylist(p.id, s.id);
        }
        return false; // a lista se atualiza sozinha
      },
      child: row,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([appState, if (widget.status != null) widget.status!]),
      builder: (context, _) {
        final todas = widget.idsGetter()
            .map((id) => appState.songs[id])
            .whereType<Song>()
            .toList();
        final f = normText(_filtro);
        final songs = _ordenar(f.isEmpty
            ? todas
            : todas
                .where((s) =>
                    normText(s.title).contains(f) ||
                    normText(s.artist).contains(f))
                .toList());

        final st = _style();
        final p = _playlist();
        final artist = widget.artist;
        final w = MediaQuery.of(context).size.width;

        final header = CollectionHeader(
          cover: _capa((w * 0.55).clamp(140, 240).toDouble()),
          title: artist ?? widget.title,
          subtitle: p?.sharedCode == null
              ? (widget.status?.value != null
                  ? widget.status!.value!
                  : '${todas.length} músicas')
              : '${todas.length} músicas · em conjunto (${p!.sharedCode})',
          onShuffle: todas.isEmpty
              ? null
              : () {
                  final id = appState.randomSongId(todas.map((e) => e.id));
                  if (id != null) openSong(context, id);
                },
          actions: [
            if (p != null && !appState.isNativa(p))
              BotaoCompartilhar(playlist: p),
            IconButton(
              tooltip: 'Buscar nesta lista',
              icon: Icon(_buscando ? Icons.search_off : Icons.search),
              onPressed: () => setState(() {
                _buscando = !_buscando;
                if (!_buscando) {
                  _busca.clear();
                  _filtro = '';
                }
              }),
            ),
            PopupMenuButton<_Ordem>(
              tooltip: 'Classificar',
              initialValue: _ordem,
              onSelected: (o) => setState(() => _ordem = o),
              itemBuilder: (_) => [
                for (final o in _Ordem.values)
                  CheckedPopupMenuItem(
                      value: o, checked: o == _ordem, child: Text(_nomesOrdem[o]!)),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.swap_vert, size: 20),
                  const SizedBox(width: 4),
                  Text(_nomesOrdem[_ordem]!,
                      style: const TextStyle(fontSize: 13)),
                ]),
              ),
            ),
          ],
        );

        return TintBackdrop(
          colors: st.colors,
          icon: artist == null ? st.icon : null,
          image: p == null ? null : appState.coverFile(p),
          child: Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              scrolledUnderElevation: 0,
              title: Text(artist ?? widget.title,
                  maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            body: ListView.builder(
              padding: const EdgeInsets.only(bottom: 24),
              itemCount: songs.length + 2,
              itemBuilder: (context, i) {
                if (i == 0) return header;
                if (i == 1) {
                  if (_buscando) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                      child: TextField(
                        controller: _busca,
                        autofocus: true,
                        onChanged: (v) => setState(() => _filtro = v),
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.search),
                          hintText: 'Buscar música ou artista nesta lista',
                          isDense: true,
                          border: const OutlineInputBorder(),
                          suffixIcon: _filtro.isEmpty
                              ? null
                              : IconButton(
                                  icon: const Icon(Icons.close),
                                  onPressed: () => setState(() {
                                    _busca.clear();
                                    _filtro = '';
                                  }),
                                ),
                        ),
                      ),
                    );
                  }
                  if (todas.isEmpty && widget.status?.value != null) {
                    // álbum ainda procurando (ou deu erro): mostra o que está acontecendo
                    final procurando =
                        widget.status!.value!.startsWith('Procurando');
                    return Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(children: [
                        if (procurando) const CircularProgressIndicator(),
                        if (procurando) const SizedBox(height: 16),
                        Text(widget.status!.value!, textAlign: TextAlign.center),
                      ]),
                    );
                  }
                  if (todas.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.all(32),
                      child: Center(
                          child: Text(widget.coverUrl != null
                              ? 'Nenhuma cifra encontrada para este álbum'
                              : 'Vazia — use os três pontinhos de uma música para salvar aqui')),
                    );
                  }
                  if (songs.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: Text('Nada com esse nome aqui')),
                    );
                  }
                  return const SizedBox(height: 4);
                }
                return _linha(songs[i - 2]);
              },
            ),
          ),
        );
      },
    );
  }
}
