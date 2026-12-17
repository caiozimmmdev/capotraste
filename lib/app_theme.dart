import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/services.dart';

/// Cores das barras do Android: a de baixo igual à barra de abas do app,
/// sem linha de divisão; a de cima transparente. Ícones contrastando.
SystemUiOverlayStyle barrasDoSistema(ThemeData t) {
  final escuro = t.brightness == Brightness.dark;
  final icones = escuro ? Brightness.light : Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: icones,
    statusBarBrightness: t.brightness, // iPhone
    systemNavigationBarColor: t.colorScheme.surfaceContainer,
    systemNavigationBarDividerColor: t.colorScheme.surfaceContainer,
    systemNavigationBarIconBrightness: icones,
    systemNavigationBarContrastEnforced: false,
  );
}

ThemeData temaDoApp(Brightness b) {
  final base = ThemeData(
    useMaterial3: true,
    colorSchemeSeed: Colors.deepOrange,
    brightness: b,
    scaffoldBackgroundColor:
        b == Brightness.dark ? const Color(0xFF121212) : null,
  );
  return base.copyWith(
    // as telas com barra de título também usam as mesmas cores
    appBarTheme: base.appBarTheme
        .copyWith(systemOverlayStyle: barrasDoSistema(base)),
    // voltar arrastando da borda esquerda, como no iPhone
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: CupertinoPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    }),
    navigationBarTheme: base.navigationBarTheme
        .copyWith(backgroundColor: base.colorScheme.surfaceContainer),
  );
}
