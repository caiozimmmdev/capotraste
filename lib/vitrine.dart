import 'dart:math';

import 'cifra_service.dart';
import 'estantes.dart';
import 'state.dart';
import 'style_catalog.dart' show normText;

/// Vitrine da Início: as sugestões do dia.
///
/// Monta uma vez por dia e fica igual até o dia seguinte:
/// - pôsteres: músicas paradas há tempo + músicas das estantes da semana;
/// - "Faz tempo que você não toca": das paradas há mais tempo para as menos;
/// - "Fora do óbvio": menos conhecidas dos artistas de que você gosta;
/// - "Estantes da semana": 3 estantes que se revezam.
///
/// Cada artista aparece uma vez por dia.

// ───────────── AJUSTES: dá para mudar os prazos só aqui ─────────────

/// Tempo com a cifra aberta para contar como tocada.
const tempoParaContar = Duration(minutes: 1);

/// O que você tocou há menos tempo que isso não aparece.
const descansoDepoisDeTocar = Duration(days: 30);

/// O que apareceu na vitrine e você não tocou some por este tempo.
const descansoDepoisDeAparecer = Duration(days: 14);

/// "Descansar" nos três pontinhos: some por este tempo e depois volta.
const tempoDescansar = Duration(days: 90);

/// "Toca sempre": está entre as [_topSempre] que você mais abre, com pelo
/// menos [_minSempre] aberturas, e foi tocada nos últimos [_janelaSempre].
/// Se você parar de tocar por mais tempo que isso, ela volta como sugestão.
const _topSempre = 20;
const _minSempre = 4;
const _janelaSempre = Duration(days: 90);

/// O dia da vitrine vira às 4h da manhã (para não trocar no meio da festa).
const _viradaDoDia = Duration(hours: 4);

const _qtdPosters = 4;
const _postersDeParadas = 2;
const _qtdFazTempo = 3;
const _qtdForaDoObvio = 3;

/// "Fora do óbvio": pula as mais acessadas do artista e para antes do fim
/// da lista (onde ficam as que quase ninguém conhece).
const _pularMaisAcessadas = 8;
const _ateAPosicao = 45;
const _pularSemLista = 4;

/// Quantos artistas buscar no Cifra Club por dia para o "Fora do óbvio".
const _artistasPorDia = 2;

// ───────────── marcas dos três pontinhos ─────────────

const marcaDescansar = 'descansar';
const marcaChata = 'chata';
const marcaNaoConheco = 'naoConheco';
const marcaSempre = 'sempre';

/// (marca, nome, explicação)
const marcasDaVitrine = <(String, String, String)>[
  (marcaDescansar, 'Descansar', 'Some por 3 meses e depois volta'),
  (marcaChata, 'Chata', 'Não aparece mais'),
  (marcaNaoConheco, 'Não conheço', 'Sai das sugestões'),
  (marcaSempre, 'Já toco sempre', 'Abre espaço para outras'),
];

class Sugestao {
  final String path, title, artist;
  final String motivo; // "Parada há 4 meses", "Anos 90"…
  const Sugestao(this.path, this.title, this.artist, this.motivo);

  List<String> toJson() => [path, title, artist, motivo];
  static Sugestao? ler(Object? j) => j is List && j.length == 4
      ? Sugestao('${j[0]}', '${j[1]}', '${j[2]}', '${j[3]}')
      : null;
}

class Vitrine {
  final String dia;
  final List<Sugestao> posters, fazTempo, foraDoObvio;
  Vitrine(this.dia, this.posters, this.fazTempo, this.foraDoObvio);

  Iterable<Sugestao> get todas => [...posters, ...fazTempo, ...foraDoObvio];

  Map<String, dynamic> toJson() => {
        'dia': dia,
        'posters': [for (final s in posters) s.toJson()],
        'fazTempo': [for (final s in fazTempo) s.toJson()],
        'foraDoObvio': [for (final s in foraDoObvio) s.toJson()],
      };

  static Vitrine? ler(Map<String, dynamic>? j) {
    if (j == null) return null;
    List<Sugestao> l(String k) => [
          for (final e in (j[k] as List? ?? const []))
            if (Sugestao.ler(e) case final s?) s
        ];
    return Vitrine(
        '${j['dia']}', l('posters'), l('fazTempo'), l('foraDoObvio'));
  }
}

/// A mesma música pode ter mais de um endereço: compara nome + artista.
String _chave(String title, String artist) =>
    '${normText(title.replaceAll(RegExp(r'\(.*?\)'), ''))}|${normText(artist)}';

String diaDaVitrine(DateTime agora) {
  final d = agora.subtract(_viradaDoDia);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

/// As 3 estantes desta semana (trocam na segunda-feira).
List<Estante> estantesDaSemana(DateTime agora) {
  final d = agora.subtract(_viradaDoDia);
  // 05/01/1970 foi uma segunda-feira
  final semana =
      DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(1970, 1, 5)).inDays ~/ 7;
  return [for (var i = 0; i < 3; i++) estantes[(semana * 3 + i) % estantes.length]];
}

/// "Parada há 4 meses"
String tempoParada(int ms, DateTime agora) {
  final dias = agora.difference(DateTime.fromMillisecondsSinceEpoch(ms)).inDays;
  if (dias >= 365) {
    final a = dias ~/ 365;
    return 'há $a ${a == 1 ? 'ano' : 'anos'}';
  }
  if (dias >= 60) return 'há ${dias ~/ 30} meses';
  if (dias >= 30) return 'há 1 mês';
  return 'há $dias dias';
}

/// Quem não pode aparecer agora.
class _Filtro {
  final DateTime agora;
  final Set<String> _paths = {};
  final Set<String> _chaves = {};

  _Filtro(this.agora) {
    final ms = agora.millisecondsSinceEpoch;
    void fora(String path, String t, String a) {
      _paths.add(path);
      _chaves.add(_chave(t, a));
    }

    void foraId(String id) {
      final s = appState.songs[id];
      s == null ? _paths.add(id) : fora(id, s.title, s.artist);
    }

    // marcadas nos três pontinhos
    appState.marcas.forEach((path, m) {
      final em = (m['em'] as num?)?.toInt() ?? 0;
      if (m['m'] == marcaDescansar && ms - em >= tempoDescansar.inMilliseconds) {
        return; // já descansou
      }
      fora(path, '${m['t']}', '${m['a']}');
    });
    // tocadas há pouco tempo
    appState.ultimaVez.forEach((id, em) {
      if (ms - em < descansoDepoisDeTocar.inMilliseconds) foraId(id);
    });
    // abertas por último, de antes de o app guardar a data
    for (final id in appState.recentIds) {
      if (!appState.ultimaVez.containsKey(id)) foraId(id);
    }
    // as que você toca sempre
    final top = appState.plays.entries
        .where((e) => e.value >= _minSempre)
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    for (final e in top.take(_topSempre)) {
      final em = appState.ultimaVez[e.key];
      if (em == null || ms - em < _janelaSempre.inMilliseconds) foraId(e.key);
    }
  }

  bool barra(String path, String title, String artist) =>
      _paths.contains(path) || _chaves.contains(_chave(title, artist));

  bool vistaHaPouco(String path) {
    final v = appState.vistas[path];
    return v != null &&
        agora.millisecondsSinceEpoch - v <
            descansoDepoisDeAparecer.inMilliseconds;
  }
}

/// Usado pelo "Em alta hoje".
bool foraDasSugestoes(String path, String title, String artist) =>
    _Filtro(DateTime.now()).barra(path, title, artist);

/// Artistas de que você gosta: favoritos, os que você mais abre, os das
/// músicas favoritas e os dos álbuns com nota 4 ou mais. [nome, endereço]
List<(String, String?)> artistasQueridos() {
  final out = <String, (String, String?)>{};
  void add(String nome, [String? slug]) {
    if (nome.trim().isEmpty || CifraService.badArtist(nome)) return;
    out.putIfAbsent(normText(nome), () => (nome, slug));
  }

  String? slugDe(String path) =>
      path.split('/').where((e) => e.isNotEmpty).firstOrNull;
  final slugs = <String, String>{};
  for (final s in appState.songs.values) {
    final sl = slugDe(s.id);
    if (sl != null) slugs.putIfAbsent(normText(s.artist), () => sl);
  }
  for (final a in appState.favArtists) {
    add(a[0], a[1]);
  }
  for (final a in appState.topArtists(limit: 30)) {
    if (a.plays >= 2) add(a.name, slugs[normText(a.name)]);
  }
  for (final id in appState.favs) {
    final s = appState.songs[id];
    if (s != null) add(s.artist, slugDe(id));
  }
  for (final v in appState.albumRatings.values) {
    if (v is Map && ((v['r'] as num?) ?? 0) >= 4) {
      add('${v['a'] ?? ''}', slugs[normText('${v['a'] ?? ''}')]);
    }
  }
  return out.values.toList();
}

/// Lista de músicas do artista já guardada no celular, na ordem de acesso.
List<(String, String)>? _listaGuardada(String nome, String? slug) {
  Map? c;
  for (final k in [slug, CifraService.slugify(nome)]) {
    final x = appState.artistCache[k];
    if (x is Map && x['pop'] == true) {
      c = x;
      break;
    }
  }
  if (c == null) return null;
  return [
    for (final e in (c['hits'] as List? ?? const []))
      if (e is List && e.length >= 2) ('${e[0]}', '${e[1]}')
  ];
}

/// Monta (ou completa) a vitrine. Em [base] vêm as que já estão na tela.
Vitrine montarVitrine(DateTime agora, {Vitrine? base, Random? sorte}) {
  final dia = diaDaVitrine(agora);
  final rnd = sorte ?? Random(dia.hashCode);
  final filtro = _Filtro(agora);
  final posters = [...?base?.posters];
  final fazTempo = [...?base?.fazTempo];
  final obvio = [...?base?.foraDoObvio];

  final usados = <String>{
    for (final s in [...posters, ...fazTempo, ...obvio]) normText(s.artist)
  };
  final usadas = <String>{
    for (final s in [...posters, ...fazTempo, ...obvio]) s.path
  };

  bool serve(Sugestao s) =>
      s.artist.isNotEmpty &&
      !usadas.contains(s.path) &&
      !usados.contains(normText(s.artist)) &&
      !filtro.barra(s.path, s.title, s.artist);

  /// Tira a próxima da fila: antes as que não apareceram há pouco; só se
  /// não sobrar nenhuma e [repetir] for verdadeiro, as já vistas.
  Sugestao? proxima(List<Sugestao> fila, {bool repetir = false}) {
    Sugestao? s = fila
        .where((x) => serve(x) && !filtro.vistaHaPouco(x.path))
        .firstOrNull;
    if (s == null && repetir) s = fila.where(serve).firstOrNull;
    if (s != null) {
      usadas.add(s.path);
      usados.add(normText(s.artist));
    }
    return s;
  }

  // 1) paradas: as que já descansaram e as que você tocou, da mais antiga
  //    para a mais nova. Sem data (de antes desta versão) vêm por último.
  final paradas = <(int, Sugestao)>[];
  final ids = {...appState.plays.keys, ...appState.ultimaVez.keys};
  for (final id in ids) {
    final s = appState.songs[id];
    if (s == null) continue;
    final em = appState.ultimaVez[id];
    paradas.add((
      em ?? agora.millisecondsSinceEpoch,
      Sugestao(id, s.title, s.artist,
          em == null ? 'Faz um tempo' : tempoParada(em, agora))
    ));
  }
  appState.marcas.forEach((path, m) {
    if (m['m'] == marcaDescansar && !ids.contains(path)) {
      final em = (m['em'] as num?)?.toInt() ?? 0;
      paradas.add((em, Sugestao(path, '${m['t']}', '${m['a']}', 'De volta do descanso')));
    }
  });
  paradas.shuffle(rnd); // desempata as sem data
  paradas.sort((a, b) => a.$1.compareTo(b.$1));
  final filaParadas = [for (final p in paradas) p.$2];

  // 2) estantes da semana, embaralhadas
  final filaEstantes = <Sugestao>[
    for (final e in estantesDaSemana(agora))
      for (final (t, a, p) in e.musicas) Sugestao(p, t, a, e.nome)
  ]..shuffle(rnd);

  // 3) fora do óbvio: uma por artista querido
  final filaObvio = <Sugestao>[];
  for (final (nome, slug) in artistasQueridos()..shuffle(rnd)) {
    final lista = _listaGuardada(nome, slug);
    final n = normText(nome);
    final opcoes = <Sugestao>[];
    if (lista != null && lista.length >= 12) {
      final pular = min(_pularMaisAcessadas, lista.length ~/ 3);
      final conhecidas = {
        for (final (t, _) in lista.take(pular)) _chave(t, nome)
      };
      for (final (t, p) in lista.take(_ateAPosicao).skip(pular)) {
        if (!conhecidas.contains(_chave(t, nome))) {
          opcoes.add(Sugestao(p, t, nome, ''));
        }
      }
    } else {
      // ainda sem a lista dele: usa as das playlists prontas, que também
      // começam pelas mais conhecidas
      final dele = [
        for (final s in appState.songs.values)
          if (normText(s.artist) == n) Sugestao(s.id, s.title, nome, '')
      ];
      opcoes.addAll(dele.skip(_pularSemLista));
    }
    opcoes
      ..removeWhere((s) =>
          (appState.plays[s.path] ?? 0) > 0 ||
          appState.ultimaVez.containsKey(s.path))
      ..shuffle(rnd);
    filaObvio.addAll(opcoes);
  }

  // pôsteres: 2 paradas + 2 das estantes, alternando; se faltar de um tipo,
  // completa com o outro
  final nomesEstantes = {for (final e in estantes) e.nome};
  var deParadas =
      posters.where((s) => !nomesEstantes.contains(s.motivo)).length;
  final novos = <Sugestao>[];
  while (posters.length + novos.length < _qtdPosters) {
    Sugestao? s;
    if (deParadas < _postersDeParadas && (posters.length + novos.length).isOdd) {
      s = proxima(filaParadas);
      if (s != null) {
        deParadas++;
        s = Sugestao(s.path, s.title, s.artist,
            s.motivo.startsWith('há') ? 'Parada ${s.motivo}' : s.motivo);
      }
    }
    s ??= proxima(filaEstantes, repetir: true);
    if (s == null) break;
    novos.add(s);
  }
  posters.addAll(novos);

  while (fazTempo.length < _qtdFazTempo) {
    final s = proxima(filaParadas);
    if (s == null) break;
    fazTempo.add(s);
  }
  // no começo o app ainda não sabe as datas: "Fora do óbvio" cobre a falta
  final alvo = _qtdForaDoObvio + (_qtdFazTempo - fazTempo.length);
  while (obvio.length < alvo) {
    final s = proxima(filaObvio, repetir: true);
    if (s == null) break;
    obvio.add(s);
  }
  return Vitrine(dia, posters, fazTempo, obvio);
}

void _guardar(Vitrine v, DateTime agora) {
  final ms = agora.millisecondsSinceEpoch;
  // esquece as vistas antigas, para o arquivo não crescer à toa
  appState.vistas.removeWhere(
      (_, em) => ms - em > descansoDepoisDeAparecer.inMilliseconds * 2);
  for (final s in v.todas) {
    appState.vistas[s.path] = ms;
  }
  appState.vitrine = v.toJson();
  appState.mudou();
}

Vitrine? vitrineDeHoje() => Vitrine.ler(appState.vitrine);

/// Monta a vitrine do dia, se ainda não montou.
void atualizarVitrine() {
  final agora = DateTime.now();
  if (vitrineDeHoje()?.dia == diaDaVitrine(agora)) return;
  _guardar(montarVitrine(agora), agora);
}

/// Três pontinhos: marca a música e põe outra no lugar na hora.
void marcarNaVitrine(Sugestao s, String marca) {
  appState.marcarMusica(s.path, marca, s.title, s.artist);
  final v = vitrineDeHoje();
  if (v == null) return;
  final agora = DateTime.now();
  // guarda a posição, para a substituta entrar no mesmo lugar
  final posicoes = [
    for (final l in [v.posters, v.fazTempo, v.foraDoObvio])
      l.indexWhere((x) => x.path == s.path)
  ];
  final sem = Vitrine(v.dia, [
    for (final x in v.posters) if (x.path != s.path) x
  ], [
    for (final x in v.fazTempo) if (x.path != s.path) x
  ], [
    for (final x in v.foraDoObvio) if (x.path != s.path) x
  ]);
  final nova = montarVitrine(agora, base: sem, sorte: Random());
  final antes = [v.posters, v.fazTempo, v.foraDoObvio];
  final depois = [nova.posters, nova.fazTempo, nova.foraDoObvio];
  for (var i = 0; i < 3; i++) {
    if (posicoes[i] >= 0 && depois[i].length == antes[i].length) {
      depois[i].insert(posicoes[i], depois[i].removeLast());
    }
  }
  _guardar(Vitrine(v.dia, depois[0], depois[1], depois[2]), agora);
}

/// Desfazer: tira a marca e volta a vitrine como estava.
void desfazerMarca(Sugestao s, Map<String, dynamic>? antes) {
  appState.desmarcarMusica(s.path);
  if (antes != null) {
    appState.vitrine = antes;
    appState.mudou();
  }
}

bool _buscando = false;

/// Busca no Cifra Club a lista de músicas dos artistas de que você gosta
/// (poucos por dia, devagar, para o site não bloquear). Serve para o
/// "Fora do óbvio" ter o que mostrar nos próximos dias.
Future<void> buscarForaDoObvio() async {
  final hoje = diaDaVitrine(DateTime.now());
  if (_buscando || appState.vitrineBusca == hoje) return;
  _buscando = true;
  try {
    final faltam = [
      for (final a in artistasQueridos())
        if (_listaGuardada(a.$1, a.$2) == null) a
    ]..shuffle(); // se um não existir no site, não trava os outros
    for (final (nome, slug) in faltam.take(_artistasPorDia)) {
      try {
        final r = await CifraService.searchArtist(nome, slug: slug);
        if (r.$2.isNotEmpty) {
          final dados = [for (final h in r.$2) [h.title, h.path]];
          appState.cacheArtist(r.$3, r.$1, dados);
          // guarda também pelo endereço usado na procura, para achar depois
          final k = slug ?? CifraService.slugify(nome);
          if (k != r.$3) appState.cacheArtist(k, r.$1, dados);
        }
      } catch (_) {
        return; // sem internet ou site ocupado: tenta na próxima abertura
      }
      await Future.delayed(const Duration(seconds: 10));
    }
    appState.vitrineBusca = hoje;
    // faltou música hoje? completa com o que chegou
    final v = vitrineDeHoje();
    if (v != null && faltam.isNotEmpty) {
      final agora = DateTime.now();
      if (v.dia == diaDaVitrine(agora)) {
        _guardar(montarVitrine(agora, base: v), agora);
      }
    }
  } finally {
    _buscando = false;
  }
}
