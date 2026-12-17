import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'albums_rated.dart' show ratedAlbums;
import 'screens.dart';
import 'state.dart';

const instrumentos = [
  'Violão',
  'Guitarra',
  'Ukulele',
  'Cavaquinho',
  'Baixo',
  'Teclado',
  'Voz',
];

File? fotoDoPerfil() {
  final n = appState.profilePhoto;
  if (n == null) return null;
  final f = File('${appState.coversDir.path}/$n');
  return f.existsSync() ? f : null;
}

/// Bolinha do perfil (foto ou inicial do nome). Fica no canto da Início.
class ProfileBubble extends StatelessWidget {
  final double size;
  final VoidCallback? onTap;
  const ProfileBubble({super.key, this.size = 34, this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final foto = fotoDoPerfil();
    final nome = appState.profileName.trim();
    final avatar = CircleAvatar(
      radius: size / 2,
      backgroundColor: cs.primary,
      foregroundColor: cs.onPrimary,
      backgroundImage: foto == null ? null : FileImage(foto),
      child: foto != null
          ? null
          : nome.isEmpty
              ? Icon(Icons.person, size: size * 0.6)
              : Text(nome[0].toUpperCase(),
                  style: TextStyle(
                      fontSize: size * 0.45, fontWeight: FontWeight.bold)),
    );
    if (onTap == null) return avatar;
    return IconButton(
      tooltip: 'Meu perfil',
      onPressed: onTap,
      icon: avatar,
    );
  }
}

/// Tela "Meu perfil": foto, nome, instrumento, seus números e atalhos.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final _nome = TextEditingController(text: appState.profileName);

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  Future<void> _trocarFoto() async {
    final acao = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: Icon(Icons.photo_library),
            title: Text('Escolher da galeria'),
            onTap: () => Navigator.pop(ctx, 'galeria'),
          ),
          ListTile(
            leading: Icon(Icons.photo_camera),
            title: Text('Tirar foto'),
            onTap: () => Navigator.pop(ctx, 'camera'),
          ),
          if (appState.profilePhoto != null)
            ListTile(
              leading: Icon(Icons.delete_outline),
              title: Text('Tirar a foto (usar a inicial)'),
              onTap: () => Navigator.pop(ctx, 'tirar'),
            ),
        ]),
      ),
    );
    if (acao == null) return;
    final antiga = appState.profilePhoto;
    if (acao == 'tirar') {
      appState.setProfile(removePhoto: true);
      appState.discardCover(antiga);
      setState(() {});
      return;
    }
    try {
      final x = await ImagePicker().pickImage(
          source: acao == 'camera' ? ImageSource.camera : ImageSource.gallery,
          maxWidth: 500,
          imageQuality: 85);
      if (x == null) return;
      final nome = await appState.saveCover(x.path);
      appState.setProfile(photo: nome);
      if (antiga != null) appState.discardCover(antiga);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Não consegui usar a foto: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final baixadas = appState.songs.values
        .where((s) => s.versions.any((v) => v.lines != null))
        .length;
    final tocadas = appState.plays.values.fold<int>(0, (a, b) => a + b);
    final minhas = appState.playlists.where((p) => !appState.isNativa(p)).length;
    final numeros = <(String, String, IconData)>[
      ('$baixadas', 'cifras no celular', Icons.music_note),
      ('$tocadas', 'vezes que você abriu uma cifra', Icons.play_circle),
      ('${appState.favs.length}', 'favoritas', Icons.favorite),
      ('$minhas', 'playlists suas', Icons.queue_music),
      ('${ratedAlbums().length}', 'álbuns avaliados', Icons.star_rounded),
      ('${appState.favArtists.length}', 'artistas favoritos', Icons.person),
    ];
    return Scaffold(
      appBar: AppBar(title: Text('Meu perfil')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Center(
          child: Stack(children: [
            GestureDetector(
              onTap: _trocarFoto,
              child: ProfileBubble(size: 110),
            ),
            Positioned(
              right: 0,
              bottom: 0,
              child: Material(
                color: cs.secondaryContainer,
                shape: CircleBorder(),
                child: IconButton(
                  tooltip: 'Trocar foto',
                  icon: Icon(Icons.photo_camera, size: 20),
                  onPressed: _trocarFoto,
                ),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _nome,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: 'Seu nome',
            helperText: 'Aparece no "Bom dia" da Início',
            border: OutlineInputBorder(),
          ),
          onChanged: (v) => appState.setProfile(name: v),
        ),
        const SizedBox(height: 16),
        Text('Seu instrumento', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final i in instrumentos)
            ChoiceChip(
              label: Text(i),
              selected: appState.instrument == i,
              onSelected: (_) => setState(() => appState.setProfile(instrument: i)),
            ),
        ]),
        const SizedBox(height: 24),
        Text('Seus números', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 2.2,
          children: [
            for (final (n, t, ic) in numeros)
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(children: [
                    Icon(ic, color: cs.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(n,
                                style: TextStyle(
                                    fontSize: 20, fontWeight: FontWeight.bold)),
                            Text(t,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 11)),
                          ]),
                    ),
                  ]),
                ),
              ),
          ],
        ),
        const SizedBox(height: 24),
        Text('Atalhos', style: TextStyle(fontWeight: FontWeight.bold)),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.favorite, color: cs.primary),
          title: Text('Favoritas'),
          trailing: Icon(Icons.chevron_right),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PlaylistScreen(
                  title: 'Favoritas', idsGetter: () => appState.favs.toList()),
            ),
          ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.history, color: cs.primary),
          title: Text('Tocadas recentemente'),
          trailing: Icon(Icons.chevron_right),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PlaylistScreen(
                  title: 'Tocadas recentemente',
                  idsGetter: () => appState.recentIds
                      .where((id) => appState.songs.containsKey(id))
                      .toList()),
            ),
          ),
        ),
      ]),
    );
  }
}
