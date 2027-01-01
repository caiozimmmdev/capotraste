import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'profile_screen.dart';
import 'update_checker.dart';
import 'backdrops.dart';
import 'models.dart';
import 'playlist_art.dart';
import 'playlist_dialogs.dart';
import 'screens.dart';
import 'share_helpers.dart';
import 'splash_screen.dart' show AppLogo, AppWordmark;
import 'albums_rated.dart';
import 'artist_screen.dart';
import 'em_alta.dart';
import 'song_cover.dart';
import 'state.dart';
import 'style_catalog.dart';
import 'vitrine_widgets.dart';

const _favStyle =
PlaylistStyle(Icons.favorite, [Color(0xFF450AF5), Color(0xFFC4EFD9)]);
const _randomStyle =
PlaylistStyle(Icons.casino, [Color(0xFFFF512F), Color(0xFFDD2476)]);

/// Um atalho do topo da Home.
class _Shortcut {
  final String key; // 'fav' | 'random' | id da playlist
  final String title;
  final PlaylistStyle style;
  final VoidCallback onTap;
  _Shortcut(this.key, this.title, this.style, this.onTap);
}

class HomeTab extends StatelessWidget {
  const HomeTab({super.key});

  String _greeting() {
    final h = DateTime.now().hour;
    final s = h >= 5 && h < 12
        ? 'Bom dia'
        : h >= 12 && h < 18
            ? 'Boa tarde'
            : 'Boa noite';
    // só o primeiro nome
    final nome = appState.profileName.trim().split(' ').first;
    return nome.isEmpty ? s : '$s, $nome';
  }

  void _openPlaylist(BuildContext c, Playlist p) {
    Navigator.push(
      c,
      MaterialPageRoute(
        builder: (_) => PlaylistScreen(
            title: p.name, playlistId: p.id, idsGetter: () => p.songIds),
      ),
    );
  }

  void _openFavs(BuildContext c) {
    Navigator.push(
      c,
      MaterialPageRoute(
        builder: (_) => PlaylistScreen(
            title: 'Favoritas', idsGetter: () => appState.favs.toList()),
      ),
    );
  }

  void _surprise(BuildContext c) {
    final id = appState.randomSongId();
    if (id != null) {
      openSong(c, id);
    } else {
      ScaffoldMessenger.of(c).showSnackBar(
        const SnackBar(content: Text('Salve algumas cifras primeiro (aba Buscar)')),
      );
    }
  }

  Future<void> _create(BuildContext c, String kind) async {
    final d = await showPlaylistEditor(c, presetKind: kind);
    if (d != null) {
      await appState.createPlaylist(d.name,
          kind: d.kind, icon: d.icon, color: d.color, cover: d.cover);
    }
  }

  // ───── atalhos (os 6 primeiros widgets) ─────

  _Shortcut? _byKey(BuildContext c, String key) {
    if (key == 'fav') {
      return _Shortcut('fav', 'Favoritas', _favStyle, () => _openFavs(c));
    }
    if (key == 'random') {
      return _Shortcut(
          'random', 'Surpreenda-me', _randomStyle, () => _surprise(c));
    }
    for (final p in appState.playlists) {
      if (p.id == key) {
        return _Shortcut(
            p.id, p.name, styleOf(p), () => _openPlaylist(c, p));
      }
    }
    return null; // playlist apagada
  }

  List<String> _currentKeys() {
    final saved = appState.shortcuts;
    if (saved != null) {
      return saved.where((k) => _exists(k)).take(6).toList();
    }
    return [
      'fav',
      'random',
      ...appState.playlists.take(4).map((p) => p.id),
    ];
  }

  bool _exists(String key) =>
      key == 'fav' ||
          key == 'random' ||
          appState.playlists.any((p) => p.id == key);

  Future<void> _editShortcuts(BuildContext context) async {
    final chosen = [..._currentKeys()];
    final options = <(String, String, PlaylistStyle)>[
      ('fav', 'Favoritas', _favStyle),
      ('random', 'Surpreenda-me', _randomStyle),
      for (final p in appState.playlists) (p.id, p.name, styleOf(p)),
    ];
    final result = await showDialog<List<String>?>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('Atalhos do início (${chosen.length}/6)'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(shrinkWrap: true, children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text('Escolha até 6. Eles aparecem na ordem em que você marcar.'),
              ),
              for (final o in options)
                CheckboxListTile(
                  dense: true,
                  value: chosen.contains(o.$1),
                  onChanged: (v) => setS(() {
                    if (v == true) {
                      if (chosen.length < 6) chosen.add(o.$1);
                    } else {
                      chosen.remove(o.$1);
                    }
                  }),
                  title: Text(o.$2),
                  secondary: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      gradient: LinearGradient(colors: o.$3.colors),
                    ),
                    child: Icon(o.$3.icon, size: 20, color: Colors.white),
                  ),
                ),
            ]),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, <String>[]),
              child: const Text('Restaurar padrão'),
            ),
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancelar')),
            FilledButton(
              onPressed: chosen.isEmpty ? null : () => Navigator.pop(ctx, chosen),
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
    if (result == null) return;
    await appState.setShortcuts(result.isEmpty ? null : result);
  }

  // ───── tema ─────

  Widget _themeButton() => PopupMenuButton<ThemeMode>(
    tooltip: 'Tema',
    icon: ValueListenableBuilder<ThemeMode>(
      valueListenable: appState.themeMode,
      builder: (_, m, __) => Icon(m == ThemeMode.light
          ? Icons.light_mode
          : m == ThemeMode.system
          ? Icons.brightness_auto
          : Icons.dark_mode),
    ),
    onSelected: appState.setTheme,
    itemBuilder: (_) => const [
      PopupMenuItem(
          value: ThemeMode.dark,
          child: ListTile(
              leading: Icon(Icons.dark_mode),
              title: Text('Escuro'),
              dense: true)),
      PopupMenuItem(
          value: ThemeMode.light,
          child: ListTile(
              leading: Icon(Icons.light_mode),
              title: Text('Claro'),
              dense: true)),
      PopupMenuItem(
          value: ThemeMode.system,
          child: ListTile(
              leading: Icon(Icons.brightness_auto),
              title: Text('Igual ao celular'),
              dense: true)),
    ],
  );

  Widget _section(
      BuildContext c, String title, String kind, List<Playlist> list) {
    if (list.isEmpty && kind != 'outra') return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
          child: Text(title,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        ),
        SizedBox(
          height: 210,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            // só em "Suas playlists" dá para criar uma nova
            itemCount: list.length + (kind == 'outra' ? 1 : 0),
            separatorBuilder: (_, __) => const SizedBox(width: 14),
            itemBuilder: (_, i) {
              if (i == list.length) {
                return _NewCard(onTap: () => _create(c, kind));
              }
              return _PlaylistCard(
                p: list[i],
                onTap: () => _openPlaylist(c, list[i]),
                onLongPress: () => playlistActions(c, list[i]),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _recent(BuildContext c) {
    final songs = appState.recentIds
        .map((id) => appState.songs[id])
        .whereType<Song>()
        .take(12)
        .toList();
    if (songs.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 24, 16, 12),
          child: Text('Tocadas recentemente',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
        ),
        SizedBox(
          height: 122,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: songs.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) =>
                _RecentCard(song: songs[i], onTap: () => openSong(c, songs[i].id)),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final all = appState.playlists;
        // humores e estilos: só as que vêm com o app e têm músicas
        final moods = all
            .where((p) =>
                appState.isNativa(p) &&
                kindOf(p) == 'humor' &&
                p.songIds.isNotEmpty)
            .toList();
        final styles = all
            .where((p) =>
                appState.isNativa(p) &&
                kindOf(p) == 'estilo' &&
                p.songIds.isNotEmpty)
            // "Em alta hoje" tem o cartão próprio lá em cima
            .where((p) => p.id != emAltaId)
            .toList();
        // todas as que você criou ficam aqui
        final mine = all.where((p) => !appState.isNativa(p)).toList();

        final quick = <Widget>[
          for (final k in _currentKeys())
            if (_byKey(context, k) case final sc?)
              _QuickTile(
                title: sc.title,
                st: sc.style,
                onTap: sc.onTap,
                onLongPress: () => _editShortcuts(context),
              ),
        ];

        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: const Alignment(0, -0.35),
              colors: [
                dark ? const Color(0xFF5A2A12) : const Color(0xFFFFD7BF),
                Colors.transparent,
              ],
            ),
          ),
          child: Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              scrolledUnderElevation: 0,
              titleSpacing: 16,
              title: Row(children: [
                const AppLogo(size: 34),
                const SizedBox(width: 10),
                const AppWordmark(height: 22),
              ]),
              actions: [
                _themeButton(),
                ProfileBubble(
                  onTap: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => ProfileScreen())),
                ),
                const SizedBox(width: 4),
              ],
            ),
            body: BrandBackground(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  const UpdateBanner(),
                  if (appState.needsBackup) const _BackupNudge(),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 4, 12),
                    child: Row(children: [
                      Expanded(
                        child: Text(_greeting(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.dancingScript(
                                fontSize: 36, fontWeight: FontWeight.w700)),
                      ),
                    ]),
                  ),
                  // as sugestões do dia vêm primeiro
                  VitrineDoDia(),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 20, 4, 4),
                    child: Row(children: [
                      const Expanded(
                        child: Text('Atalhos',
                            style: TextStyle(
                                fontSize: 22, fontWeight: FontWeight.bold)),
                      ),
                      IconButton(
                        tooltip: 'Editar atalhos',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () => _editShortcuts(context),
                      ),
                    ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: 3.0,
                      children: quick,
                    ),
                  ),
                  _EmAltaCard(onOpen: (p) => _openPlaylist(context, p)),
                  _ArtistCarousel(),
                  _recent(context),
                  _section(context, 'Como está seu humor hoje?', 'humor', moods),
                  _section(context, 'Por estilo', 'estilo', styles),
                  _section(context, 'Suas playlists', 'outra', mine),
                  const _FavArtists(),
                  const _FavAlbums(),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _QuickTile extends StatelessWidget {
  final String title;
  final PlaylistStyle st;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  const _QuickTile(
      {required this.title,
        required this.st,
        required this.onTap,
        required this.onLongPress});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.onSurface.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Row(children: [
          Container(
            width: 56,
            decoration: BoxDecoration(
                gradient: LinearGradient(
                    colors: st.colors,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight)),
            child: Center(child: Icon(st.icon, color: Colors.white)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ]),
      ),
    );
  }
}

class _RecentCard extends StatelessWidget {
  final Song song;
  final VoidCallback onTap;
  const _RecentCard({required this.song, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final st = styleFromKeys('note', null, song.artist);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 150,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          gradient: LinearGradient(
              colors: st.colors,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.music_note, color: Colors.white70, size: 20),
            const Spacer(),
            Text(song.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 15)),
            const SizedBox(height: 2),
            Text(song.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

class _PlaylistCard extends StatelessWidget {
  final Playlist p;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  const _PlaylistCard(
      {required this.p, required this.onTap, required this.onLongPress});

  @override
  Widget build(BuildContext context) {
    final hasCover = appState.coverFile(p) != null;
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: SizedBox(
        width: 150,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PlaylistArt(p, size: 150, showName: !hasCover),
          const SizedBox(height: 8),
          Text(p.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600)),
          Text('${p.songIds.length} músicas',
              style: TextStyle(
                  color: Theme.of(context).hintColor, fontSize: 12)),
        ]),
      ),
    );
  }
}

/// Carrossel dos artistas que você mais toca.
class _ArtistCarousel extends StatelessWidget {
  // sem const de propósito: precisa reconstruir quando chega uma foto nova
  _ArtistCarousel();

  @override
  Widget build(BuildContext context) {
    final artists = appState.topArtists();
    if (artists.isEmpty) return const SizedBox.shrink();
    final total = MediaQuery.of(context).size.height * 0.35;
    // busca a foto dos artistas que ainda não têm (uma vez por abertura)
    Future.microtask(() {
      for (final a in artists) {
        appState.ensureArtistImage(a.name);
      }
    });
    const titleH = 80.0; // título da seção (com folga)
    const textH = 68.0; // nome + legenda embaixo da foto (com folga)
    final img = (total - titleH - textH).clamp(100.0, 220.0);
    return SizedBox(
      height: total,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
            child: Text('Seus artistas mais tocados',
                style:
                const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          ),
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: artists.length,
              separatorBuilder: (_, __) => const SizedBox(width: 14),
              itemBuilder: (_, i) {
                final a = artists[i];
                return GestureDetector(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PlaylistScreen(
                          title: a.name,
                          artist: a.name,
                          idsGetter: () => appState.songs.values
                              .where((s) => s.artist == a.name)
                              .map((s) => s.id)
                              .toList()),
                    ),
                  ),
                  child: SizedBox(
                    width: img,
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ArtistAvatar(a.name, size: img, square: true),
                          const SizedBox(height: 8),
                          Text(a.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style:
                              const TextStyle(fontWeight: FontWeight.w600)),
                          Text(
                              a.plays > 0
                                  ? '${a.plays} aberturas · ${a.songs} cifras'
                                  : '${a.songs} cifras',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: Theme.of(context).hintColor,
                                  fontSize: 12)),
                        ]),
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

class _NewCard extends StatelessWidget {
  final VoidCallback onTap;
  const _NewCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 150,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 150,
            height: 150,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              color: cs.onSurface.withValues(alpha: 0.08),
              border: Border.all(
                  color: cs.onSurface.withValues(alpha: 0.25), width: 1.5),
            ),
            child: const Center(child: Icon(Icons.add, size: 44)),
          ),
          const SizedBox(height: 8),
          const Text('Nova', style: TextStyle(fontWeight: FontWeight.w600)),
        ]),
      ),
    );
  }
}

/// Lembrete: o Android apaga tudo se o app for desinstalado.
class _BackupNudge extends StatelessWidget {
  const _BackupNudge();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      color: cs.errorContainer,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          Icon(Icons.save_alt, color: cs.onErrorContainer),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'O backup automático não funciona há mais de 7 dias. '
                  'Salve um backup agora para não perder suas playlists.',
              style: TextStyle(color: cs.onErrorContainer),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: () async {
              try {
                await exportBackup();
              } catch (_) {}
            },
            child: const Text('Salvar'),
          ),
        ]),
      ),
    );
  }
}
/// Cartão de destaque "Em alta hoje" (antes dos artistas mais tocados).
class _EmAltaCard extends StatelessWidget {
  final void Function(Playlist) onOpen;
  const _EmAltaCard({required this.onOpen});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String?>(
      valueListenable: emAltaStatus,
      builder: (context, status, _) {
        final p = appState.playlists
            .where((x) => x.id == emAltaId && x.songIds.isNotEmpty)
            .firstOrNull;
        final montando = status != null && status.startsWith('Montando');
        final falhou = status != null && !montando;
        final capas = p == null
            ? const <String>[]
            : p.songIds.take(3).toList();
        String sub;
        if (montando && p == null) {
          sub = '$status\nNa primeira vez leva alguns minutos.';
        } else if (falhou && p == null) {
          sub = status;
        } else if (p != null) {
          sub = '${p.songIds.length} músicas · '
              '${appState.emAltaDay == _hojeStr() ? 'atualizada hoje' : 'de ontem, atualizando…'}';
        } else {
          sub = 'Toque para montar a lista de hoje';
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Material(
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: Ink(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFFFF5F1F), Color(0xFFD81B60)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: InkWell(
                onTap: () {
                  if (p != null) {
                    onOpen(p);
                  } else if (!montando) {
                    atualizarEmAlta(force: true);
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(children: [
                    const Icon(Icons.local_fire_department,
                        color: Colors.white, size: 40),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Em alta hoje',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold)),
                          const SizedBox(height: 2),
                          Text(sub,
                              maxLines: 4,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 13)),
                          if (montando && p == null) ...[
                            const SizedBox(height: 8),
                            const LinearProgressIndicator(
                                color: Colors.white,
                                backgroundColor: Colors.white24),
                          ],
                        ],
                      ),
                    ),
                    for (final id in capas)
                      if (appState.songs[id] case final s?)
                        Padding(
                          padding: const EdgeInsets.only(left: 4),
                          child: SongCover(s.id, s.title, s.artist, size: 40),
                        ),
                  ]),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

String _hojeStr() {
  final d = DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

/// Carrossel "Artistas favoritos" (depois de "Suas playlists"): tocar abre a
/// página do artista, mesmo sem nenhuma música dele no celular.
class _FavArtists extends StatelessWidget {
  const _FavArtists();

  @override
  Widget build(BuildContext context) {
    final favs = appState.favArtists;
    if (favs.isEmpty) return const SizedBox.shrink();
    Future.microtask(() {
      for (final a in favs) {
        appState.ensureArtistImage(a[0]);
      }
    });
    final w = MediaQuery.of(context).size.width;
    final size = (w - 32) / 2.5 - 12;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Padding(
        padding: EdgeInsets.fromLTRB(16, 24, 16, 12),
        child: Text('Artistas favoritos',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
      ),
      SizedBox(
        height: size + 40,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: favs.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (context, i) {
            final a = favs[i];
            return GestureDetector(
              onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => ArtistScreen(
                          name: a[0], slug: a[1].isEmpty ? null : a[1]))),
              child: SizedBox(
                width: size,
                child: Column(children: [
                  ArtistAvatar(a[0], size: size),
                  const SizedBox(height: 8),
                  Text(a[0],
                      maxLines: 1,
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

/// Carrossel "Seus álbuns favoritos": os que você deu 4 estrelas ou mais.
/// Some se não tiver nenhum. Tocar abre o álbum como playlist (só as faixas
/// que têm cifra).
class _FavAlbums extends StatelessWidget {
  const _FavAlbums();

  @override
  Widget build(BuildContext context) {
    final lista = ratedAlbums().where((a) => a.rating >= 4).toList()
      ..sort((a, b) {
        final c = b.rating.compareTo(a.rating);
        return c != 0 ? c : b.ratedAt.compareTo(a.ratedAt);
      });
    if (lista.isEmpty) return const SizedBox.shrink();
    if (lista.any((a) => a.cover.isEmpty)) Future.microtask(completarCapas);
    final size = (MediaQuery.of(context).size.width - 32) / 2.5 - 12;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Padding(
        padding: EdgeInsets.fromLTRB(16, 24, 16, 12),
        child: Text('Seus álbuns favoritos',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
      ),
      SizedBox(
        height: size + 62,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: lista.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (context, i) {
            final a = lista[i];
            return GestureDetector(
              onTap: () => abrirAlbumComoPlaylist(context, a),
              child: SizedBox(
                width: size,
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      albumCover(a.cover, radius: 10),
                      const SizedBox(height: 6),
                      Text(a.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      Row(children: [
                        Expanded(
                          child: Text(a.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 12,
                                  color: Theme.of(context).hintColor)),
                        ),
                        Icon(Icons.star_rounded, size: 14, color: Colors.amber),
                        Text(fmtNota(a.rating), style: TextStyle(fontSize: 12)),
                      ]),
                    ]),
              ),
            );
          },
        ),
      ),
    ]);
  }
}
