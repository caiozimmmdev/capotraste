import 'dart:async';
import 'package:flutter/material.dart';
import 'screens.dart';

/// Marca do Capotraste (imagem). Escolhe sozinha a versão clara/escura
/// conforme o tema; [onLight] força a versão para fundo claro.
class AppLogo extends StatelessWidget {
  final double size;
  final bool? onLight;
  const AppLogo({super.key, this.size = 120, this.onLight});

  @override
  Widget build(BuildContext context) {
    final light = onLight ?? (Theme.of(context).brightness == Brightness.light);
    return Image.asset(
      light ? 'assets/logo_mark_light.png' : 'assets/logo_mark_dark.png',
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
    );
  }
}

/// Nome "Capotraste" (imagem), com a versão certa para o tema.
class AppWordmark extends StatelessWidget {
  final double height;
  const AppWordmark({super.key, this.height = 24});

  @override
  Widget build(BuildContext context) {
    final light = Theme.of(context).brightness == Brightness.light;
    return Image.asset(
      light ? 'assets/logo_word_light.png' : 'assets/logo_word_dark.png',
      height: height,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
    );
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100))
    ..forward();
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer(const Duration(milliseconds: 2200), () {
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        PageRouteBuilder(
          transitionDuration: const Duration(milliseconds: 500),
          pageBuilder: (_, __, ___) => const HomeScreen(),
          transitionsBuilder: (_, a, __, child) =>
              FadeTransition(opacity: a, child: child),
        ),
      );
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curve = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutBack);
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: FadeTransition(
          opacity: _ctrl,
          child: ScaleTransition(
            scale: Tween(begin: 0.7, end: 1.0).animate(curve),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const AppLogo(size: 150, onLight: false),
              const SizedBox(height: 20),
              Image.asset('assets/logo_word_dark.png', height: 38),
              const SizedBox(height: 6),
              const Text('suas cifras, seu jeito',
                  style: TextStyle(color: Colors.white54)),
            ]),
          ),
        ),
      ),
    );
  }
}