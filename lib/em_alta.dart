import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'package:http/http.dart' as http;

import 'state.dart';
import 'vitrine.dart' show foraDasSugestoes;
import 'style_catalog.dart' show normText;
import 'web_fetcher.dart';

/// Playlist "Em alta hoje": 50 músicas que estão sendo procuradas no
/// Cifra Club nesta semana, montada UMA vez por dia (fica igual até a
/// meia-noite e troca no dia seguinte).
///
/// Regras:
/// - 10 de cada: Pop, Rock, MPB, Reggae e Pagode/Samba (por posição no ranking).
/// - Fora o que já está nas suas playlists e fora artistas gospel.
/// - No máximo 2 músicas por artista.
/// - Só músicas lançadas de [anoMinimo] pra cá, em todos os estilos.
///   O ano ORIGINAL vem do MusicBrainz (o Deezer mostra a data do
///   relançamento: "Falso Brilhante", de 1976, aparece como 2018). Se o
///   MusicBrainz não conhece a música (comum nas bem novas), usa o Deezer.
/// - Rock: se não achar 10 de 2016 pra cá, completa com as de 2010 pra cá.
/// - Não repete: primeiro as que ainda não apareceram; quando elas acabam,
///   volta com as que apareceram há mais tempo.
/// - Fora as que você marcou nos três pontinhos ou tocou há pouco tempo.
/// - As músicas entram só com nome, artista e link: a cifra é baixada
///   quando você abre.
const emAltaId = 'em-alta-hoje';
const emAltaNome = 'Em alta hoje';
const anoMinimo = 2016;
const _porEstilo = 10;

/// (nome, páginas do ranking no Cifra Club, ano de reserva se faltar música)
const _estilos = <(String, List<String>, int?)>[
  ('Pop', ['pop'], null),
  ('Rock', ['rock'], 2010),
  ('MPB', ['mpb'], null),
  ('Reggae', ['reggae'], null),
  ('Pagode/Samba', ['pagode', 'samba'], null),
];

/// Sobe quando a forma de conferir o ano muda: apaga os anos guardados.
const _versaoAnos = 2;

bool _rodando = false;

/// O que aparece no cartão "Em alta hoje" da Início enquanto a lista é
/// montada (ou o erro, se não deu certo). null = nada a mostrar.
final emAltaStatus = ValueNotifier<String?>(null);

String _hoje() {
  final d = DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

/// Chame ao abrir o app e quando ele volta para a tela. Só trabalha se
/// a lista de hoje ainda não foi montada. Sem internet, mantém a de ontem
/// e tenta de novo na próxima vez.
Future<void> atualizarEmAlta({bool force = false}) async {
  if (_rodando) return;
  final hoje = _hoje();
  // lista de hoje já montada por esta versão? (a do backup de uma versão
  // antiga não conta: monta de novo com o filtro de ano novo)
  if (!force &&
      appState.emAltaDay == hoje &&
      appState.emAltaYears['__v'] == _versaoAnos) {
    return;
  }
  _rodando = true;
  emAltaStatus.value = 'Montando a lista de hoje…';
  final erros = <String>[];
  if (appState.emAltaYears['__v'] != _versaoAnos) {
    appState.emAltaYears
      ..clear()
      ..['__v'] = _versaoAnos;
  }
  try {
    final gospel = <String>{};
    try {
      for (final m in await _ranking('gospelreligioso')) {
        gospel.add(normText(m.$2));
      }
    } catch (_) {}

    // o que já está nas suas playlists (menos a própria Em alta)
    final jaTem = <String>{
      for (final p in appState.playlists)
        if (p.id != emAltaId) ...p.songIds,
    };

    final escolhidas = <(String, String, String, int)>[]; // título, artista, link, posição
    final porArtista = <String, int>{};
    final usados = <String>{};

    for (final (nome, paginas, reserva) in _estilos) {
      emAltaStatus.value = 'Montando a lista de hoje… ($nome)';
      // junta as páginas do estilo pela posição (pagode 1, samba 1, pagode 2...)
      final listas = <List<(String, String, String)>>[];
      for (final pg in paginas) {
        try {
          listas.add(await _ranking(pg));
        } catch (e) {
          erros.add('$pg: $e');
          listas.add(const []);
        }
      }
      final fila = <(String, String, String, int)>[];
      final maior = listas.fold(0, (m, l) => l.length > m ? l.length : m);
      for (var i = 0; i < maior; i++) {
        for (final l in listas) {
          if (i < l.length) fila.add((l[i].$1, l[i].$2, l[i].$3, i + 1));
        }
      }
      // tira na hora o que não serve (sem precisar consultar o ano)
      final candidatas = fila.where((m) {
        final a = normText(m.$2);
        return !usados.contains(m.$3) &&
            !jaTem.contains(m.$3) &&
            !foraDasSugestoes(m.$3, m.$1, m.$2) &&
            !gospel.contains(a);
      }).toList();
      // as que nunca apareceram vêm antes (na ordem do ranking); depois, as
      // que apareceram há mais tempo
      final ordemRanking = {
        for (var i = 0; i < candidatas.length; i++) candidatas[i].$3: i
      };
      candidatas.sort((x, y) {
        final c = (appState.emAltaVistas[x.$3] ?? 0)
            .compareTo(appState.emAltaVistas[y.$3] ?? 0);
        return c != 0 ? c : ordemRanking[x.$3]! - ordemRanking[y.$3]!;
      });

      // ano de lançamento: confere 6 de cada vez (o MusicBrainz responde
      // um por segundo; o resto espera na fila)
      final anos = <String, int?>{};
      var n = 0;
      for (final minimo in [anoMinimo, if (reserva != null) reserva]) {
        for (var i = 0; i < candidatas.length && n < _porEstilo; i += 6) {
          final bloco = candidatas.skip(i).take(6).toList();
          final falta = bloco.where((m) => !anos.containsKey(m.$3)).toList();
          if (falta.isNotEmpty) {
            final r = await Future.wait(
                falta.map((m) => _anoDeLancamento(m.$3, m.$1, m.$2)));
            for (var k = 0; k < falta.length; k++) {
              anos[falta[k].$3] = r[k];
            }
          }
          for (final (titulo, artista, link, pos) in bloco) {
            if (n >= _porEstilo) break;
            final a = normText(artista);
            if (usados.contains(link) || (porArtista[a] ?? 0) >= 2) continue;
            final ano = anos[link];
            if (ano == null || ano < minimo) continue;
            usados.add(link);
            porArtista[a] = (porArtista[a] ?? 0) + 1;
            escolhidas.add((titulo, artista, link, pos));
            n++;
          }
        }
      }
    }

    if (escolhidas.length < 10) {
      emAltaStatus.value = 'Não consegui montar a lista de hoje. '
          'Toque para tentar de novo.'
          '${erros.isEmpty ? '' : '\n(${erros.first})'}';
      return;
    }
    // mistura os estilos pela posição no ranking
    final ordem = [...escolhidas]..sort((x, y) => x.$4.compareTo(y.$4));
    appState.setEmAlta(hoje, [for (final e in ordem) (e.$1, e.$2, e.$3)]);
    emAltaStatus.value = null;
  } catch (e) {
    emAltaStatus.value =
        'Não consegui montar a lista de hoje. Toque para tentar de novo.\n($e)';
  } finally {
    _rodando = false;
  }
}

/// Lê /mais-acessadas/<estilo>/ do Cifra Club: (título, artista, link).
Future<List<(String, String, String)>> _ranking(String estilo) async {
  final url = 'https://www.cifraclub.com.br/mais-acessadas/$estilo/';
  final musica = RegExp(r'href="(?:https://www\.cifraclub\.com\.br)?/[a-z0-9-]+/[a-z0-9-]+/"');
  bool pronto(String h) => musica.allMatches(h).length >= 30;
  final tentativas = <String>[];

  // 1) acesso direto, "fingindo" ser o navegador do computador
  try {
    final r = await http.get(Uri.parse(url), headers: {
      'User-Agent': 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
          'AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36',
      'Accept': 'text/html,application/xhtml+xml',
      'Accept-Language': 'pt-BR,pt;q=0.9',
    }).timeout(const Duration(seconds: 20));
    final body = utf8.decode(r.bodyBytes, allowMalformed: true);
    if (r.statusCode == 200) {
      final l = _ler(body);
      if (l.length >= 20) return l;
      tentativas.add('direto: veio só ${l.length} músicas');
    } else {
      tentativas.add('direto: site respondeu ${r.statusCode}');
    }
  } catch (e) {
    tentativas.add('direto: $e');
  }

  // 2) navegador invisível do app, na versão de computador do site
  for (final desktop in [true, false]) {
    try {
      final body = await WebFetcher.fetch(url, ready: pronto, desktop: desktop);
      final l = _ler(body);
      if (l.length >= 20) return l;
      tentativas.add('navegador${desktop ? '' : ' (celular)'}: '
          'veio só ${l.length} músicas');
    } catch (e) {
      final msg = e is FetchException ? e.detail : '$e';
      tentativas.add('navegador${desktop ? '' : ' (celular)'}: $msg');
    }
  }
  throw Exception('$estilo — ${tentativas.join(' | ')}');
}

/// Tira (título, artista, link) do HTML da página do ranking.
List<(String, String, String)> _ler(String body) {
  final doc = html.parse(body);
  final out = <(String, String, String)>[];
  final vistos = <String>{};

  String? linkDe(dom.Element a) {
    final href = a.attributes['href'] ?? '';
    final segs = Uri.tryParse(href)
            ?.pathSegments
            .where((s) => s.isNotEmpty)
            .toList() ??
        const <String>[];
    if (segs.length != 2 || segs[1].contains('.')) return null;
    return '/${segs[0]}/${segs[1]}/';
  }

  // jeito 1 (versão de computador): nome em <strong>, artista em
  // .top-txt_secondary
  for (final sec in doc.querySelectorAll('.top-txt_secondary')) {
    var el = sec.parent;
    while (el != null && el.localName != 'a') {
      el = el.parent;
    }
    if (el == null) continue;
    final link = linkDe(el);
    if (link == null || !vistos.add(link)) continue;
    final artista = sec.text.trim();
    final titulo = (el.querySelector('strong')?.text ?? '').trim();
    if (titulo.isEmpty || artista.isEmpty) continue;
    out.add((titulo, artista, link));
  }
  if (out.length >= 20) return out;

  // jeito 2 (qualquer versão): pega a maior lista (<ol>/<ul>) de links de
  // música da página; em cada link, o 1º texto é o nome e o 2º o artista
  final grupos = <dom.Element, List<dom.Element>>{};
  for (final a in doc.querySelectorAll('a')) {
    if (linkDe(a) == null) continue;
    var el = a.parent;
    while (el != null && el.localName != 'ol' && el.localName != 'ul') {
      el = el.parent;
    }
    if (el != null) grupos.putIfAbsent(el, () => []).add(a);
  }
  if (grupos.isEmpty) return out;
  final maior =
      grupos.values.reduce((x, y) => x.length >= y.length ? x : y);
  final out2 = <(String, String, String)>[];
  final vistos2 = <String>{};
  for (final a in maior) {
    final link = linkDe(a)!;
    if (!vistos2.add(link)) continue;
    final textos = <String>[];
    void junta(dom.Node n) {
      if (n is dom.Text) {
        final t = n.text.trim();
        if (t.isNotEmpty && !RegExp(r'^\d+[º°.]?$').hasMatch(t)) textos.add(t);
      } else {
        for (final c in n.nodes) {
          junta(c);
        }
      }
    }

    junta(a);
    if (textos.isEmpty) continue;
    final slugArtista = link.split('/')[1];
    final artista = textos.length > 1
        ? textos[1]
        : slugArtista
            .split('-')
            .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
            .join(' ');
    out2.add((textos[0], artista, link));
  }
  return out2.length > out.length ? out2 : out;
}

/// Ano em que a música saiu, pelo Deezer (o menor ano entre os álbuns em
/// que ela aparece). Fica guardado, então cada música só é conferida uma vez.
/// Atenção: regravações e remasters às vezes enganam o Deezer.
Future<int?> _anoDeLancamento(String link, String titulo, String artista) async {
  final cache = appState.emAltaYears;
  if (cache.containsKey(link)) {
    final v = cache[link]!;
    return v == 0 ? null : v;
  }
  int? ano;
  try {
    ano = await _anoMusicBrainz(titulo, artista) ??
        await _anoDeezer(titulo, artista);
  } catch (_) {
    return null; // erro de rede: não guarda, tenta de novo outro dia
  }
  cache[link] = ano ?? 0;
  return ano;
}

String _limpa(String s) => normText(s.replaceAll(RegExp(r'\(.*?\)'), ''));

String _semThe(String a) => a.startsWith('the ') ? a.substring(4) : a;

bool _mesmoArtista(String x, String y) {
  final a = _semThe(_limpa(x)), b = _semThe(_limpa(y));
  return a.isNotEmpty && b.isNotEmpty && (a.contains(b) || b.contains(a));
}

bool _mesmoTitulo(String x, String y) {
  final a = _limpa(x), b = _limpa(y);
  return a.isNotEmpty && b.isNotEmpty && (a == b || a.startsWith(b) || b.startsWith(a));
}

/// O MusicBrainz pede no máximo 1 consulta por segundo: esta fila garante.
Future<void> _filaMb = Future.value();

Future<http.Response> _getMb(Uri u) {
  final c = _filaMb.then((_) => http.get(u, headers: {
        'User-Agent': 'Capotraste/$appVersion (app pessoal de cifras)',
        'Accept': 'application/json',
      }).timeout(const Duration(seconds: 20)));
  _filaMb = c
      .then((_) {}, onError: (_) {})
      .then((_) => Future.delayed(const Duration(milliseconds: 1100)));
  return c;
}

/// Ano ORIGINAL pelo MusicBrainz: a data mais antiga entre as gravações
/// desse artista com esse nome. null = não conhece a música.
Future<int?> _anoMusicBrainz(String titulo, String artista) async {
  String aspas(String s) =>
      '"${s.replaceAll(RegExp(r'\(.*?\)'), '').replaceAll('"', '').trim()}"';
  final q = 'recording:${aspas(titulo)} AND artist:${aspas(artista)}';
  var r = await _getMb(Uri.parse('https://musicbrainz.org/ws/2/recording'
      '?fmt=json&limit=50&query=${Uri.encodeQueryComponent(q)}'));
  if (r.statusCode == 503) {
    // ocupado: espera um pouco e tenta uma vez mais
    await Future.delayed(const Duration(seconds: 3));
    r = await _getMb(Uri.parse('https://musicbrainz.org/ws/2/recording'
        '?fmt=json&limit=50&query=${Uri.encodeQueryComponent(q)}'));
  }
  if (r.statusCode != 200) throw Exception('MusicBrainz ${r.statusCode}');
  final j = jsonDecode(utf8.decode(r.bodyBytes));
  int? ano;
  for (final rec in (j is Map ? j['recordings'] as List? : null) ?? const []) {
    if (rec is! Map) continue;
    if (!_mesmoTitulo('${rec['title'] ?? ''}', titulo)) continue;
    final nomes = [
      for (final c in (rec['artist-credit'] as List? ?? const []))
        if (c is Map) '${c['name'] ?? (c['artist'] as Map?)?['name'] ?? ''}'
    ].join(' ');
    if (!_mesmoArtista(nomes, artista)) continue;
    final d = '${rec['first-release-date'] ?? ''}';
    final y = d.length >= 4 ? int.tryParse(d.substring(0, 4)) : null;
    if (y != null && y > 1900 && (ano == null || y < ano)) ano = y;
  }
  return ano;
}

/// Reserva: ano pelo Deezer (data mais antiga entre até 3 álbuns).
Future<int?> _anoDeezer(String titulo, String artista) async {
  int? ano;
  final q = Uri.encodeQueryComponent(
      '${titulo.replaceAll(RegExp(r'\(.*?\)'), '')} $artista');
  final j = await _deezer('https://api.deezer.com/search?q=$q&limit=25');
  final albuns = <int>{};
  for (final e in (j['data'] as List? ?? const [])) {
    if (e is! Map) continue;
    final id = (e['album'] as Map?)?['id'];
    if (_mesmoArtista('${(e['artist'] as Map?)?['name'] ?? ''}', artista) &&
        _mesmoTitulo('${e['title_short'] ?? e['title'] ?? ''}', titulo) &&
        id is num) {
      albuns.add(id.toInt());
    }
    if (albuns.length >= 3) break;
  }
  for (final id in albuns) {
    await Future.delayed(const Duration(milliseconds: 200));
    final al = await _deezer('https://api.deezer.com/album/$id');
    final d = '${al['release_date'] ?? ''}';
    final y = d.length >= 4 ? int.tryParse(d.substring(0, 4)) : null;
    if (y != null && y > 1900 && (ano == null || y < ano)) ano = y;
  }
  return ano;
}

Future<Map<String, dynamic>> _deezer(String url) async {
  final r = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 20));
  final j = jsonDecode(utf8.decode(r.bodyBytes));
  if (j is! Map<String, dynamic>) throw Exception('resposta estranha');
  if (j['error'] != null) throw Exception('Deezer: ${j['error']}');
  return j;
}
