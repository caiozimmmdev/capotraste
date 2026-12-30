import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'abertura.dart';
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
      vsync: this,
      duration: Duration(milliseconds: (duracaoAbertura * 1000).round()));
  ui.Image? _nome;
  Timer? _parada;
  bool _saiu = false;

  @override
  void initState() {
    super.initState();
    _ctrl.addStatusListener((s) {
      if (s == AnimationStatus.completed) _entrar();
    });
    _comecar();
  }

  Future<void> _comecar() async {
    try {
      final dados = await rootBundle.load('assets/logo_word_dark.png');
      final codec = await ui.instantiateImageCodec(dados.buffer.asUint8List());
      final img = (await codec.getNextFrame()).image;
      if (!mounted) {
        img.dispose();
        return;
      }
      // quem desliga as animações no celular vê só a logo parada
      final parado = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      setState(() => _nome = img);
      if (parado) {
        _ctrl.value = .97;
        _parada = Timer(const Duration(milliseconds: 1300), _entrar);
      } else {
        _ctrl.forward();
      }
    } catch (_) {
      _entrar(); // a abertura nunca pode impedir o app de abrir
    }
  }

  /// Vai para o app (no fim da abertura ou com um toque).
  void _entrar() {
    if (_saiu || !mounted) return;
    _saiu = true;
    Navigator.pushReplacement(
      context,
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 400),
        pageBuilder: (_, __, ___) => const HomeScreen(),
        transitionsBuilder: (_, a, __, child) =>
            FadeTransition(opacity: a, child: child),
      ),
    );
  }

  @override
  void dispose() {
    _parada?.cancel();
    _ctrl.dispose();
    _nome?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final nome = _nome;
    // a abertura é sempre preta, então as barras do celular também
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.black,
        systemNavigationBarDividerColor: Colors.black,
        systemNavigationBarIconBrightness: Brightness.light,
        systemNavigationBarContrastEnforced: false,
      ),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _entrar,
        child: ColoredBox(
          color: Colors.black,
          child: nome == null
              ? const SizedBox.expand()
              : CustomPaint(
                  size: Size.infinite,
                  painter: PintaAbertura(_ctrl, nome,
                      rodape: MediaQuery.paddingOf(context).bottom),
                ),
        ),
      ),
    );
  }
}
