import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:minhas_cifras/estantes.dart';
import 'package:minhas_cifras/models.dart';
import 'package:minhas_cifras/state.dart';
import 'package:minhas_cifras/style_catalog.dart';
import 'package:minhas_cifras/vitrine.dart';

final agora = DateTime(2027, 6, 15, 20);
int dias(int n) => agora.subtract(Duration(days: n)).millisecondsSinceEpoch;

void musica(String id, String artista, {int plays = 0, int? ha}) {
  appState.songs[id] = Song(id, 'T$id', artista, [SongVersion('Principal', id)]);
  if (plays > 0) appState.plays[id] = plays;
  if (ha != null) appState.ultimaVez[id] = dias(ha);
}

Vitrine montar([Vitrine? base]) =>
    montarVitrine(agora, base: base, sorte: Random(1));
List<String> ids(Iterable<Sugestao> l) => [for (final s in l) s.path];

void main() {
  setUp(() {
    for (final m in [
      appState.songs, appState.plays, appState.ultimaVez, appState.marcas,
      appState.vistas, appState.artistCache
    ]) {
      m.clear();
    }
    appState.recentIds.clear();
    appState.favArtists.clear();
    appState.favs.clear();
  });

  test('app novo: só com as estantes, um artista por dia', () {
    final v = montar();
    expect(v.posters.length, 4);
    expect(v.fazTempo, isEmpty);
    final artistas = [for (final s in v.todas) normText(s.artist)];
    expect(artistas.toSet().length, artistas.length);
  });

  test('paradas: mais antigas primeiro; recentes e "toca sempre" ficam fora', () {
    musica('/a/1/', 'A', plays: 2, ha: 200);
    musica('/b/1/', 'B', plays: 2, ha: 150);
    musica('/c/1/', 'C', plays: 2, ha: 100);
    musica('/d/1/', 'D', plays: 2, ha: 40);
    musica('/e/1/', 'E', plays: 2, ha: 35);
    musica('/f/1/', 'F', plays: 2, ha: 10); // tocada há pouco
    musica('/g/1/', 'G', plays: 30, ha: 45); // toca sempre
    musica('/h/1/', 'H', plays: 30, ha: 120); // tocava sempre, parou
    final v = montar();
    final todas = ids(v.todas);
    expect(todas, isNot(contains('/f/1/')));
    expect(todas, isNot(contains('/g/1/')));
    expect(ids(v.posters), containsAll(['/a/1/', '/b/1/']));
    expect(ids(v.fazTempo), ['/h/1/', '/c/1/', '/d/1/']);
    expect(v.posters.firstWhere((s) => s.path == '/a/1/').motivo,
        'Parada há 6 meses');
  });

  test('sem data: só entra se não está entre as últimas abertas', () {
    musica('/a/1/', 'A', plays: 1);
    musica('/b/1/', 'B', plays: 1);
    appState.recentIds.add('/b/1/');
    final t = ids(montar().todas);
    expect(t, contains('/a/1/'));
    expect(t, isNot(contains('/b/1/')));
  });

  test('marcas: chata some, descansar volta depois de 3 meses', () {
    musica('/a/1/', 'A', plays: 2, ha: 200);
    musica('/b/1/', 'B', plays: 2, ha: 200);
    Map<String, dynamic> m(String q, int ha, String t, String a) =>
        {'m': q, 'em': dias(ha), 't': t, 'a': a};
    appState.marcas['/a/1/'] = m(marcaChata, 300, 'T/a/1/', 'A');
    appState.marcas['/b/1/'] = m(marcaDescansar, 30, 'T/b/1/', 'B');
    appState.marcas['/x/1/'] = m(marcaDescansar, 100, 'X', 'X');
    final t = ids(montar().todas);
    expect(t, isNot(contains('/a/1/')));
    expect(t, isNot(contains('/b/1/')));
    expect(t, contains('/x/1/'));
  });

  test('fora do óbvio: pula as mais acessadas e as já tocadas', () {
    appState.favArtists.add(['Banda', 'banda']);
    appState.artistCache['banda'] = {
      'name': 'Banda',
      'pop': true,
      'hits': [for (var i = 0; i < 60; i++) ['M$i', '/banda/m$i/']]
    };
    musica('/banda/m20/', 'Banda', plays: 1, ha: 5);
    for (var n = 0; n < 40; n++) {
      final v = montarVitrine(agora, sorte: Random(n));
      final p = v.foraDoObvio.single.path;
      final i = int.parse(RegExp(r'm(\d+)').firstMatch(p)!.group(1)!);
      expect(i, inInclusiveRange(8, 44));
      expect(i, isNot(20));
    }
  });

  test('fora do óbvio sem a lista do artista: pula as 4 primeiras', () {
    appState.favArtists.add(['Banda', 'banda']);
    for (var i = 0; i < 6; i++) {
      musica('/banda/m$i/', 'Banda');
    }
    for (var n = 0; n < 20; n++) {
      expect(montarVitrine(agora, sorte: Random(n)).foraDoObvio.single.path,
          anyOf('/banda/m4/', '/banda/m5/'));
    }
  });

  test('o que apareceu e não foi tocado só volta depois de 14 dias', () {
    final v = montar();
    for (final s in v.todas) {
      appState.vistas[s.path] = dias(1);
    }
    final v2 = montar();
    expect(ids(v.todas).toSet().intersection(ids(v2.todas).toSet()), isEmpty);
  });

  test('três semanas seguidas passam por todas as estantes', () {
    final nomes = <String>{
      for (var s = 0; s < estantes.length; s++)
        for (final e in estantesDaSemana(agora.add(Duration(days: 7 * s)))) e.nome
    };
    expect(nomes.length, estantes.length);
    expect(diaDaVitrine(DateTime(2027, 1, 1, 2)), '2026-12-31');
    expect(diaDaVitrine(DateTime(2027, 1, 1, 5)), '2027-01-01');
  });

  test('vitrine salva e lida igual', () {
    final v = montar();
    expect(Vitrine.ler(v.toJson())!.toJson(), v.toJson());
  });
}
