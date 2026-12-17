import 'package:flutter/material.dart';
import 'backdrops.dart';
import 'models.dart';
import 'playlist_art.dart';
import 'playlist_dialogs.dart';
import 'screens.dart';
import 'shared_playlists.dart';
import 'state.dart';
import 'style_catalog.dart';

class PlaylistsTab extends StatelessWidget {
  const PlaylistsTab({super.key});

  Future<void> _humor(BuildContext context) async {
    final humors =
    appState.playlists.where((p) => kindOf(p) == 'humor').toList();
    final list = humors.isEmpty ? appState.playlists : humors;
    final p = await showDialog<Playlist>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Como está seu humor hoje?'),
        children: [
          for (final p in list)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, p),
              child: Text('${p.name} (${p.songIds.length})'),
            ),
        ],
      ),
    );
    if (p == null) return;
    final id = appState.randomSongId(p.songIds);
    if (id != null && context.mounted) openSong(context, id);
  }

  Widget _icon(PlaylistStyle st) => Container(
    width: 44,
    height: 44,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(8),
      gradient: LinearGradient(
          colors: st.colors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight),
    ),
    child: Icon(st.icon, color: Colors.white),
  );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: const Text('Playlists'),
          actions: [
            IconButton(
              tooltip: 'Entrar com código (playlist em conjunto)',
              icon: const Icon(Icons.group_add),
              onPressed: () async {
                final pid = await pedirCodigo(context);
                if (pid == null || !context.mounted) return;
                final p = appState.playlists.firstWhere((e) => e.id == pid);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PlaylistScreen(
                        title: p.name,
                        playlistId: p.id,
                        idsGetter: () => p.songIds),
                  ),
                );
              },
            ),
            IconButton(
              tooltip: 'Humor de hoje',
              icon: const Icon(Icons.mood),
              onPressed: () => _humor(context),
            ),
            IconButton(
              tooltip: 'Aleatória',
              icon: const Icon(Icons.casino),
              onPressed: () {
                final id = appState.randomSongId();
                if (id != null) openSong(context, id);
              },
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton(
          onPressed: () async {
            final d = await showPlaylistEditor(context);
            if (d != null) {
              await appState.createPlaylist(d.name,
                  kind: d.kind, icon: d.icon, color: d.color, cover: d.cover);
            }
          },
          child: const Icon(Icons.add),
        ),
        body: BrandBackground(
          child: ListView(children: [
            ListTile(
              leading: _icon(const PlaylistStyle(
                  Icons.favorite, [Color(0xFF450AF5), Color(0xFFC4EFD9)])),
              title: const Text('Favoritas'),
              subtitle: Text('${appState.favs.length} músicas'),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => PlaylistScreen(
                      title: 'Favoritas',
                      idsGetter: () => appState.favs.toList()),
                ),
              ),
            ),
            for (final p in appState.playlists)
              // as prontas vazias ficam escondidas
              if (!(appState.isNativa(p) && p.songIds.isEmpty))
              ListTile(
                leading: PlaylistArt(p, size: 48, radius: 8),
                title: Text(p.name),
                subtitle: Text(p.sharedCode == null
                    ? '${p.songIds.length} músicas'
                    : '${p.songIds.length} músicas · em conjunto'),
                trailing: p.sharedCode == null
                    ? null
                    : const Icon(Icons.group, color: corTraste),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PlaylistScreen(
                        title: p.name,
                        playlistId: p.id,
                        idsGetter: () => p.songIds),
                  ),
                ),
                onLongPress: () => playlistActions(context, p),
              ),
            const SizedBox(height: 80),
          ]),
        ),
      ),
    );
  }
}