import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'splash_screen.dart';

/// Fundo da tela de uma playlist ou de um artista: degradê suave com as
/// cores dela, que some aos poucos na cor base do tema, e um elemento
/// grande e translúcido no alto (capa, ícone ou iniciais).
/// Cada tema tem a sua composição: no escuro as cores aparecem mais fortes
/// sobre a base escura; no claro ficam bem suaves sobre a base clara.
class TintBackdrop extends StatelessWidget {
  final List<Color> colors;
  final IconData? icon;
  final File? image;
  final String? initials;
  final Widget child;
  const TintBackdrop({
    super.key,
    required this.colors,
    required this.child,
    this.icon,
    this.image,
    this.initials,
  });

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = Theme.of(context).scaffoldBackgroundColor;
    final c0 = colors.first;
    final c1 = colors.length > 1 ? colors[1] : colors.first;
    final top = MediaQuery.of(context).padding.top;
    final h = 340.0 + top;

    // cor do elemento grande e translúcido
    final mark = dark
        ? Colors.white.withValues(alpha: 0.10)
        : c0.withValues(alpha: 0.16);

    Widget? big;
    if (image != null) {
      big = Opacity(
        opacity: dark ? 0.22 : 0.18,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: Image.file(image!,
              width: 230,
              height: 230,
              fit: BoxFit.cover,
              cacheWidth: 460,
              errorBuilder: (_, __, ___) => const SizedBox.shrink()),
        ),
      );
    } else if (initials != null && initials!.isNotEmpty) {
      big = Text(initials!,
          style: TextStyle(
              fontSize: 190,
              height: 1,
              fontWeight: FontWeight.w900,
              letterSpacing: -8,
              color: mark));
    } else if (icon != null) {
      big = Icon(icon, size: 230, color: mark);
    }

    return Stack(children: [
      Positioned.fill(child: ColoredBox(color: base)),
      // cores da capa
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        height: h,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                c0.withValues(alpha: dark ? 0.55 : 0.22),
                c1.withValues(alpha: dark ? 0.28 : 0.10),
              ],
            ),
          ),
        ),
      ),
      if (big != null)
        Positioned(top: top + 28, right: -28, child: big),
      // transição suave: o degradê some na cor base
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        height: h,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [base.withValues(alpha: 0), base],
              stops: const [0.30, 1.0],
            ),
          ),
        ),
      ),
      Positioned.fill(child: child),
    ]);
  }
}

/// Fundo padrão das telas sem artista nem playlist: a logo do Capotraste
/// grande, centralizada e quase invisível.
class BrandBackground extends StatelessWidget {
  final Widget child;
  final bool show;
  const BrandBackground({super.key, required this.child, this.show = true});

  @override
  Widget build(BuildContext context) {
    if (!show) return child;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(children: [
      Positioned.fill(
        child: IgnorePointer(
          child: LayoutBuilder(
            builder: (context, c) {
              final s = min(c.maxWidth, c.maxHeight) * 0.95;
              return Center(
                child: Opacity(
                  opacity: dark ? 0.06 : 0.07,
                  child: AppLogo(size: s),
                ),
              );
            },
          ),
        ),
      ),
      Positioned.fill(child: child),
    ]);
  }
}