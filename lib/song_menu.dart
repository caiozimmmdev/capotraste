import 'package:flutter/material.dart';

import 'artist_screen.dart';
import 'screens.dart';
import 'song_cover.dart';
import 'state.dart';

/// Pergunta antes de algo que não dá para desfazer.
Future<bool> confirmar(BuildContext context, String titulo, String texto,
    String botao) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(titulo),
      content: Text(texto),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar')),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, true), child: Text(botao)),
      ],
    ),
  );
  return ok == true;
}

/// Favorita ou desfavorita (a música não sai de nenhuma playlist).
Future<void> alternarFavorita(
    BuildContext context, String path, String title, String artist) async {
  appState.ensurePending(path, title, artist);
  final era = appState.favs.contains(path);
  await appState.toggleFav(path);
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      duration: const Duration(seconds: 2),
      content: Text(era
          ? '"$title" saiu das Favoritas'
          : '"$title" entrou nas Favoritas'),
    ));
}

/// Abre a página do artista (dentro da aba, com a barra de baixo visível).
void abrirArtista(BuildContext context, String artist, {String? path}) {
  final slug = path?.split('/').where((s) => s.isNotEmpty).firstOrNull;
  Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => ArtistScreen(name: artist, slug: slug)));
}

/// Menu dos três pontinhos de uma música.
/// [playlistId]: se estiver dentro de uma playlist, mostra "Remover desta
/// playlist". [onOpen]: como abrir a cifra (por padrão, abre direto).
Future<void> showSongMenu(
  BuildContext context, {
  required String path,
  required String title,
  required String artist,
  String? playlistId,
  bool showArtist = true,
}) async {
  final fav = appState.favs.contains(path);
  final saved = appState.songs[path]?.versions.any((v) => v.lines != null) ??
      false;
  final pl = playlistId == null
      ? null
      : appState.playlists
          .where((p) => p.id == playlistId && !appState.isNativa(p))
          .firstOrNull; // nas prontas não dá para remover

  final escolha = await showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: SongCover(path, title, artist, size: 44),
          title: Text(title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.bold)),
          subtitle: Text(artist, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        const Divider(height: 1),
        ListTile(
          leading: const Icon(Icons.playlist_add),
          title: const Text('Salvar em uma playlist'),
          onTap: () => Navigator.pop(ctx, 'lista'),
        ),
        ListTile(
          leading: Icon(fav ? Icons.favorite : Icons.favorite_border,
              color: fav ? Colors.redAccent : null),
          title: Text(fav ? 'Tirar das Favoritas' : 'Favoritar'),
          onTap: () => Navigator.pop(ctx, 'fav'),
        ),
        if (showArtist && artist.isNotEmpty)
          ListTile(
            leading: const Icon(Icons.person),
            title: const Text('Ver artista'),
            onTap: () => Navigator.pop(ctx, 'artista'),
          ),
        if (pl != null)
          ListTile(
            leading: const Icon(Icons.remove_circle_outline),
            title: const Text('Remover desta playlist'),
            onTap: () => Navigator.pop(ctx, 'remover'),
          ),
        if (saved || appState.songs.containsKey(path))
          ListTile(
            leading: const Icon(Icons.delete_outline, color: Colors.redAccent),
            title: const Text('Excluir do celular'),
            subtitle: const Text('Sai de todas as playlists e das Favoritas'),
            onTap: () => Navigator.pop(ctx, 'excluir'),
          ),
      ]),
    ),
  );
  if (escolha == null || !context.mounted) return;

  switch (escolha) {
    case 'lista':
      appState.ensurePending(path, title, artist);
      await pickPlaylistAndAdd(context, path);
    case 'fav':
      await alternarFavorita(context, path, title, artist);
    case 'artista':
      abrirArtista(context, artist, path: path);
    case 'remover':
      if (await confirmar(context, 'Remover da playlist?',
          '"$title" sai de "${pl!.name}". A cifra continua no app.', 'Remover')) {
        await appState.removeFromPlaylist(pl.id, path);
      }
    case 'excluir':
      if (await confirmar(
          context,
          'Excluir do celular?',
          '"$title" sai do app, de todas as playlists e das Favoritas. '
              'Não dá para desfazer.',
          'Excluir')) {
        await appState.deleteSong(path);
      }
  }
}

/// Uma linha de música: capinha, nome, artista e os três pontinhos.
class SongRow extends StatelessWidget {
  final String path;
  final String title;
  final String artist;
  final VoidCallback onTap;
  final String? playlistId;
  final bool showArtist;
  final Widget? leading; // ex: número da posição
  const SongRow({
    super.key,
    required this.path,
    required this.title,
    required this.artist,
    required this.onTap,
    this.playlistId,
    this.showArtist = true,
    this.leading,
  });

  @override
  Widget build(BuildContext context) {
    final fav = appState.favs.contains(path);
    final hint = Theme.of(context).hintColor;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
        child: Row(children: [
          if (leading != null) ...[leading!, const SizedBox(width: 10)],
          SongCover(path, title, artist, size: 48),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16)),
                const SizedBox(height: 2),
                Row(children: [
                  if (fav) ...[
                    const Icon(Icons.favorite,
                        size: 13, color: Colors.redAccent),
                    const SizedBox(width: 4),
                  ],
                  Expanded(
                    child: Text(artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, color: hint)),
                  ),
                ]),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Opções',
            icon: const Icon(Icons.more_horiz),
            onPressed: () => showSongMenu(context,
                path: path,
                title: title,
                artist: artist,
                playlistId: playlistId,
                showArtist: showArtist),
          ),
        ]),
      ),
    );
  }
}

/// Cabeçalho das playlists e da página do artista: capa grande, nome,
/// quantidade de músicas e os botões (Aleatória etc.).
class CollectionHeader extends StatelessWidget {
  final Widget cover;
  final String title;
  final String subtitle;
  final VoidCallback? onShuffle;
  final List<Widget> actions;
  const CollectionHeader({
    super.key,
    required this.cover,
    required this.title,
    required this.subtitle,
    this.onShuffle,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Column(children: [
        Center(child: cover),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style:
                  const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
        ),
        const SizedBox(height: 2),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(subtitle,
              style: TextStyle(color: Theme.of(context).hintColor)),
        ),
        const SizedBox(height: 10),
        Row(children: [
          ...actions,
          const Spacer(),
          if (onShuffle != null)
            FilledButton.icon(
              onPressed: onShuffle,
              icon: const Icon(Icons.shuffle),
              label: const Text('Aleatória'),
            ),
        ]),
      ]),
    );
  }
}

/// Abre uma música que pode ainda não estar no app: ela entra só com nome,
/// artista e link, e a tela da cifra baixa na hora.
Future<void> abrirMusica(
    BuildContext context, String path, String title, String artist) {
  appState.ensurePending(path, title, artist);
  return openSong(context, path);
}
