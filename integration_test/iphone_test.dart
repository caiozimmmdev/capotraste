// Teste no simulador do iPhone (roda no GitHub, ver .github/workflows/ios.yml).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:minhas_cifras/auto_backup.dart';
import 'package:minhas_cifras/main.dart' as app;
import 'package:minhas_cifras/state.dart';
import 'package:minhas_cifras/web_fetcher.dart';
import 'package:path_provider/path_provider.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('abre, importa o backup, grava o do dia e carrega página',
      (tester) async {
    await app.main();
    // espera a abertura animada terminar
    for (var i = 0;
        i < 60 && find.text('Escolher backup').evaluate().isEmpty;
        i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.pump(const Duration(seconds: 1));
    // instalação nova: tem que perguntar pelo backup
    expect(find.text('Escolher backup'), findsOneWidget);
    await tester.tap(find.text('Começar do zero'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Escolher pasta'), findsOneWidget);
    await tester.tap(find.text('Agora não'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));

    final msg = await appState.importFile(jsonEncode({
      'app': 'palheta',
      'kind': 'backup',
      'v': 1,
      'songs': [
        {
          'id': '/teste/musica/',
          'title': 'Música',
          'artist': 'Teste',
          'current': 0,
          'versions': [
            {
              'l': 'Principal',
              'p': '/teste/musica/',
              's': [
                {
                  's': [
                    ['uma linha', false]
                  ],
                  't': false
                }
              ],
            }
          ],
        }
      ],
      'playlists': [],
      'favs': ['/teste/musica/'],
    }));
    expect(msg, contains('1 cifras novas'));

    // a parte nativa responde, e sem pasta escolhida não grava nada
    const canal = MethodChannel('capotraste/pasta');
    expect(await canal.invokeMethod('nome'), isNull);
    expect(await runAutoBackup(force: true), isNull);

    final docs = await getApplicationDocumentsDirectory();
    final pasta = Directory('${docs.path}/PastaTeste')..createSync();
    for (var d = 1; d <= 9; d++) {
      File('${pasta.path}/Capotraste-iphone-2020-01-0$d.json')
          .writeAsStringSync('{}');
    }
    final doRedmi = File('${pasta.path}/Capotraste-backup-2020-01-01.json')
      ..writeAsStringSync('{}');
    await canal.invokeMethod('pastaDeTeste', pasta.path);
    expect(await runAutoBackup(force: true), 'PastaTeste');
    final nossos = pasta
        .listSync()
        .map((f) => f.uri.pathSegments.last)
        .where((n) => n.startsWith('Capotraste-iphone-'))
        .toList()
      ..sort();
    expect(nossos.length, 7);
    expect(doRedmi.existsSync(), isTrue);
    final salvo = jsonDecode(
        File('${pasta.path}/${nossos.last}').readAsStringSync()) as Map;
    expect(salvo['favs'], contains('/teste/musica/'));

    // o navegador interno, atrás do app, carrega páginas
    Future<String> buscar(String url, bool Function(String) ok) async {
      String? r;
      Object? erro;
      WebFetcher.fetch(url, ready: ok).then((v) => r = v, onError: (e) => erro = e);
      for (var i = 0; i < 200 && r == null && erro == null; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        await Future.delayed(const Duration(milliseconds: 300));
      }
      return r ?? 'ERRO: $erro';
    }

    final pagina = await buscar(
        'https://example.com/', (h) => h.contains('Example Domain'));
    expect(pagina, contains('Example Domain'));

    // o Cifra Club costuma recusar servidores: aqui só informa o resultado
    final cc = await buscar('https://www.cifraclub.com.br/legiao-urbana/',
        (h) => h.contains('/legiao-urbana/tempo-perdido/'));
    // ignore: avoid_print
    print('CIFRACLUB: ${cc.startsWith('ERRO') ? cc : 'OK ${cc.length} bytes'}');
  }, timeout: const Timeout(Duration(minutes: 6)));
}
