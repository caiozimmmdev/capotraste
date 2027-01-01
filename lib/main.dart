import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app_theme.dart';
import 'auto_backup.dart';
import 'em_alta.dart';
import 'shared_playlists.dart';
import 'splash_screen.dart';
import 'update_checker.dart';
import 'state.dart';
import 'vitrine.dart';
import 'web_fetcher.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await appState.load();
  atualizarVitrine(); // as sugestões do dia na Início
  SystemChrome.setApplicationSwitcherDescription(
    const ApplicationSwitcherDescription(
      label: 'Capotraste',
      primaryColor: 0xFFFF8A00,
    ),
  );
  runApp(const CifrasApp());
  // backup automático do dia: alguns segundos depois de abrir, e de novo
  // sempre que o app volta para a tela (só faz uma vez por dia)
  Future.delayed(const Duration(seconds: 4), () => runAutoBackup());
  // "Em alta hoje": monta a lista do dia (uma vez por dia; troca à meia-noite)
  Future.delayed(const Duration(seconds: 8), () => atualizarEmAlta());
  // playlists em conjunto: volta a ouvir as mudanças dos amigos
  Future.delayed(const Duration(seconds: 2), () => iniciarPlaylistsEmConjunto());
  // versão nova no GitHub? (aviso no topo da Início)
  Future.delayed(const Duration(seconds: 3), () => conferirAtualizacao());
  // busca músicas dos artistas de que você gosta (poucos por dia)
  Future.delayed(const Duration(seconds: 45), () => buscarForaDoObvio());
  // se o app ficar aberto na virada do dia, troca a lista logo depois
  Timer.periodic(const Duration(minutes: 15), (_) {
    atualizarVitrine();
    atualizarEmAlta();
  });
  AppLifecycleListener(onResume: () {
    runAutoBackup();
    atualizarVitrine();
    atualizarEmAlta();
    conferirAtualizacao();
    iniciarPlaylistsEmConjunto();
  });
}

class CifrasApp extends StatelessWidget {
  const CifrasApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: appState.themeMode,
      builder: (context, mode, _) => MaterialApp(
        title: 'Capotraste',
        debugShowCheckedModeBanner: false,
        themeMode: mode,
        theme: temaDoApp(Brightness.light),
        darkTheme: temaDoApp(Brightness.dark),
        // O navegador interno fica ATRÁS do app (as telas cobrem ele), mas
        // continua "visível" para o Android, então não é pausado.
        // as barras do Android (relógio em cima, voltar/início embaixo)
        // ficam da cor do app e acompanham o tema claro/escuro
        builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: barrasDoSistema(Theme.of(context)),
          child: Stack(
            textDirection: TextDirection.ltr,
            children: [
              const Positioned(left: 0, top: 0, child: WebFetcher()),
              Positioned.fill(child: child ?? const SizedBox.shrink()),
            ],
          ),
        ),
        home: const SplashScreen(),
      ),
    );
  }
}
