import 'dart:io';
import 'package:flutter/material.dart';
import 'models.dart';
import 'splash_screen.dart' show AppLogo;
import 'state.dart';
import 'style_catalog.dart';

/// Desenho de uma playlist: sem foto, um degradê com ícone; com foto, a foto
/// emoldurada por uma margem na cor da playlist, com a logo do app embaixo.
class PlaylistArtView extends StatelessWidget {
  final List<Color> colors;
  final IconData icon;
  final File? cover;
  final double size;
  final String? name; // escrito no canto quando NÃO há foto
  final double radius;
  const PlaylistArtView({
    super.key,
    required this.colors,
    required this.icon,
    required this.size,
    this.cover,
    this.name,
    this.radius = 10,
  });

  @override
  Widget build(BuildContext context) {
    final grad = LinearGradient(
        colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight);

    if (cover != null) {
      final side = size * 0.08;
      final bottom = size * 0.20;
      final badge = size * 0.13;
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          gradient: grad,
          boxShadow: const [
            BoxShadow(color: Colors.black38, blurRadius: 8, offset: Offset(0, 4))
          ],
        ),
        child: Stack(children: [
          Positioned(
            left: side,
            right: side,
            top: side,
            bottom: bottom,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(radius * 0.6),
              child: Image.file(cover!,
                  fit: BoxFit.cover,
                  cacheWidth: (size * 3).round(),
                  errorBuilder: (_, __, ___) =>
                      Icon(icon, color: Colors.white, size: size * 0.4)),
            ),
          ),
          Positioned(
            right: side,
            bottom: (bottom - badge) / 2,
            child: Container(
              width: badge,
              height: badge,
              decoration: const BoxDecoration(
                  shape: BoxShape.circle, color: Colors.white),
              padding: EdgeInsets.all(badge * 0.14),
              child: AppLogo(size: badge, onLight: true),
            ),
          ),
        ]),
      );
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: grad,
        boxShadow: size >= 100
            ? const [
          BoxShadow(
              color: Colors.black38, blurRadius: 8, offset: Offset(0, 4))
        ]
            : null,
      ),
      child: size >= 100
          ? Stack(children: [
        Positioned(
          right: -size * 0.09,
          bottom: -size * 0.09,
          child: Icon(icon,
              size: size * 0.66,
              color: Colors.white.withValues(alpha: 0.25)),
        ),
        if (name != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(name!,
                style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.white)),
          ),
      ])
          : Icon(icon, color: Colors.white, size: size * 0.5),
    );
  }
}

/// Atalho: desenho de uma [Playlist] já com o estilo dela.
class PlaylistArt extends StatelessWidget {
  final Playlist playlist;
  final double size;
  final bool showName;
  final double radius;
  const PlaylistArt(this.playlist,
      {super.key, required this.size, this.showName = false, this.radius = 10});

  @override
  Widget build(BuildContext context) {
    final st = styleOf(playlist);
    return PlaylistArtView(
      colors: st.colors,
      icon: st.icon,
      size: size,
      cover: appState.coverFile(playlist),
      name: showName ? playlist.name : null,
      radius: radius,
    );
  }
}

/// Foto do artista; sem foto, um círculo colorido com a inicial.
class ArtistAvatar extends StatelessWidget {
  final String name;
  final double size;
  final bool square;
  const ArtistAvatar(this.name, {super.key, required this.size, this.square = false});

  @override
  Widget build(BuildContext context) {
    final f = appState.artistFile(name);
    final radius = square ? BorderRadius.circular(12) : BorderRadius.circular(size);
    if (f != null) {
      return ClipRRect(
        borderRadius: radius,
        child: Image.file(f,
            width: size,
            height: size,
            fit: BoxFit.cover,
            cacheWidth: (size * 3).round(),
            errorBuilder: (_, __, ___) => _initial()),
      );
    }
    return _initial();
  }

  Widget _initial() {
    final st = styleFromKeys('note', null, name);
    final letter = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: square ? BorderRadius.circular(12) : null,
        shape: square ? BoxShape.rectangle : BoxShape.circle,
        gradient: LinearGradient(
            colors: st.colors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight),
      ),
      child: Text(letter,
          style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: size * 0.42)),
    );
  }
}