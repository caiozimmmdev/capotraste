import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'models.dart';
import 'web_fetcher.dart';

class SearchHit {
  final String title;
  final String path; // ex: /guns-n-roses/patience/
  final String artist;
  SearchHit(this.title, this.path, [this.artist = '']);
}

/// ⚠️ TODA a dependência do site fica neste arquivo.
/// Se o Cifra Club mudar o layout, só aqui você precisa ajustar.
class CifraService {
  static const base = 'https://www.cifraclub.com.br';

  static const _reserved = {
    'estilos', 'busca', 'musico', 'aulas', 'academia', 'blog', 'cursos',
    'afinador', 'artistas', 'playlists', 'top', 'imprimir', 'ajuda', 'app',
    'pro', 'letras',
  };

  static String slugify(String s) {
    const from = 'áàâãäéèêëíìîïóòôõöúùûüç';
    const to = 'aaaaaeeeeiiiiooooouuuuc';
    var r = s.toLowerCase().trim();
    r = r.replaceAll(RegExp(r"['’`´]"), '');
    for (var i = 0; i < from.length; i++) {
      r = r.replaceAll(from[i], to[i]);
    }
    r = r.replaceAll(RegExp(r'[^a-z0-9]+'), '-');
    return r.replaceAll(RegExp(r'^-+|-+$'), '');
  }

  static const _accFrom = 'áàâãäéèêëíìîïóòôõöúùûüç';
  static const _accTo = 'aaaaaeeeeiiiiooooouuuuc';

  /// Só letras e números, sem acento e em minúsculas (para comparar nomes).
  static String _norm(String s) {
    final b = StringBuffer();
    for (final r in s.toLowerCase().runes) {
      var ch = String.fromCharCode(r);
      final i = _accFrom.indexOf(ch);
      if (i >= 0) ch = _accTo[i];
      final u = ch.codeUnitAt(0);
      if ((u >= 48 && u <= 57) || (u >= 97 && u <= 122)) b.write(ch);
    }
    return b.toString();
  }

  static String _pretty(String slug) => slug
      .split('-')
      .where((w) => w.isNotEmpty)
      .map((w) => w[0].toUpperCase() + w.substring(1))
      .join(' ');

  /// Carrega pelo WebView invisível. Até 3 tentativas, mas só repete quando
  /// vale a pena (travou/bloqueou); página inexistente falha na hora.
  static Future<dom.Document> _get(String url,
      {bool Function(String)? ready,
        bool scroll = false,
        Duration settle = Duration.zero}) async {
    FetchException? last;
    final notes = <String>[];
    for (var i = 0; i < 3; i++) {
      try {
        final body = await WebFetcher.fetch(url,
            ready: ready, scroll: scroll, settle: settle);
        return html.parse(body);
      } on FetchException catch (e) {
        last = e;
        notes.add('tentativa ${i + 1}: ${e.detail}');
        if (e.kind == FetchFail.notFound || e.kind == FetchFail.noContent) {
          break; // repetir não adianta
        }
        await WebFetcher.reset();
      } catch (e) {
        last = FetchException(FetchFail.timeout, '$e');
        notes.add('tentativa ${i + 1}: $e');
        await WebFetcher.reset();
      }
    }
    throw FetchException(
        last?.kind ?? FetchFail.timeout, notes.join(' | '));
  }

  static List<String>? _segs(String href) {
    final u = Uri.tryParse(href);
    if (u == null) return null;
    if (u.hasAuthority && !u.host.contains('cifraclub')) return null;
    return u.pathSegments.where((s) => s.isNotEmpty).toList();
  }

  /// Deixa só o nome da música. Compara com o endereço (slug) para achar,
  /// dentro do texto sujo ("01Crazy Train3,2 mil Opções"), o trecho que é
  /// o título de verdade ("Crazy Train").
  static String cleanTitleText(String raw, String slug) {
    var t = raw.replaceAll(
        RegExp(r'\s*\.?\s*Opções.*$', caseSensitive: false), '');
    t = t.replaceAll(RegExp(r'\s+'), ' ').trim();
    final target = _norm(slug);
    if (target.isEmpty) return t;
    if (t.isEmpty) return _pretty(slug);
    if (_norm(t) == target) return t; // já está limpo
    if (t.length > 120) return _pretty(slug);

    String? exact;
    String? partial;
    var partialLen = 0;
    for (var s = 0; s < t.length && exact == null; s++) {
      for (var e = t.length; e > s; e--) {
        final sub = t.substring(s, e).trim();
        if (sub.length < 2) continue;
        final n = _norm(sub);
        if (n == target) {
          exact = sub;
          break;
        }
        if (n.length > partialLen &&
            target.startsWith(n) &&
            n.length >= target.length - 3) {
          partial = sub;
          partialLen = n.length;
        }
      }
    }
    return exact ?? partial ?? _pretty(slug);
  }

  /// Limpa um título usando o caminho da música (ex: /ozzy/crazy-train/).
  static String titleFor(String raw, String path) {
    final segs = path.split('/').where((s) => s.isNotEmpty).toList();
    if (segs.length < 2) return limparTitulo(raw);
    return limparTitulo(cleanTitleText(raw, segs[1]));
  }

  static String _cleanTitle(dom.Element a, String slug) =>
      cleanTitleText(a.text, slug);

  static void _collectArtist(
      dom.Document doc, String slug, String artist, Map<String, SearchHit> out) {
    for (final a in doc.querySelectorAll('a')) {
      final href = a.attributes['href'];
      if (href == null) continue;
      final segs = _segs(href);
      if (segs == null || segs.length != 2 || segs[0] != slug) continue;
      if (segs[1].contains('.')) continue; // musicas.html, fotos.html...
      final path = '/${segs[0]}/${segs[1]}/';
      out.putIfAbsent(
          path, () => SearchHit(_cleanTitle(a, segs[1]), path, artist));
    }
  }

  /// Plano B: descobre o endereço do artista por uma busca na web
  /// (ex: "red hot" -> red-hot-chili-peppers).
  static Future<String?> _resolveArtistSlug(String name) async {
    try {
      final words =
      slugify(name).split('-').where((w) => w.isNotEmpty).toList();
      final q = Uri.encodeQueryComponent('site:cifraclub.com.br $name cifra');
      final doc = await _get('https://html.duckduckgo.com/html/?q=$q',
          ready: (h) => h.contains('result'));
      final counts = <String, int>{};
      for (final a in doc.querySelectorAll('a')) {
        var href = a.attributes['href'] ?? '';
        if (href.startsWith('//')) href = 'https:$href';
        final u = Uri.tryParse(href);
        final target = u?.queryParameters['uddg'] ?? href;
        final segs = _segs(target);
        if (segs == null || segs.isEmpty) continue;
        final s0 = segs[0];
        if (_reserved.contains(s0) || s0.contains('.')) continue;
        if (!_relevant(words, s0)) continue;
        counts[s0] = (counts[s0] ?? 0) + 1;
      }
      if (counts.isEmpty) return null;
      final best = counts.entries.toList()
        ..sort((x, y) => y.value.compareTo(x.value));
      return best.first.key;
    } catch (_) {
      return null;
    }
  }

  /// Busca por artista: página principal + lista completa de músicas.
  /// Retorna (nome do artista, músicas, endereço usado).
  /// Se o endereço direto não existir, tenta descobrir o certo pela web.
  static Future<(String, List<SearchHit>, String, String?)> searchArtist(String name,
      {String? slug}) async {
    var s = slug ?? slugify(name);
    bool ready(String h) => h.contains('<h1') && h.contains('/$s/');

    dom.Document doc;
    try {
      doc = await _get('$base/$s/', ready: ready);
    } on FetchException catch (e) {
      if (e.kind != FetchFail.notFound && e.kind != FetchFail.noContent) {
        rethrow;
      }
      final alt = await _resolveArtistSlug(name);
      if (alt == null || alt == s) rethrow;
      s = alt;
      doc = await _get('$base/$s/', ready: ready);
    }

    final artist = doc.querySelector('h1')?.text.trim() ?? name;
    final hits = <String, SearchHit>{};
    _collectArtist(doc, s, artist, hits);

    var fullUrl = '$base/$s/musicas.html';
    for (final a in doc.querySelectorAll('a')) {
      final href = a.attributes['href'] ?? '';
      if (href.endsWith('musicas.html') && href.contains(s)) {
        fullUrl = href.startsWith('http') ? href : '$base$href';
        break;
      }
    }
    try {
      final full = await _get(
        fullUrl,
        ready: (h) => h.contains('/$s/'),
        scroll: true,
      );
      _collectArtist(full, s, artist, hits);
    } catch (_) {}

    // na ordem do site: as mais acessadas primeiro
    // (quem quiser em ordem alfabética, ordena na tela)
    final list = hits.values.toList();
    final img = doc
        .querySelector('meta[property="og:image"]')
        ?.attributes['content'];
    return (artist, list, s, img);
  }

  static bool _relevant(List<String> words, String hay) {
    if (words.isEmpty) return true;
    final n = words.where((w) => hay.contains(w)).length;
    final need = (words.length * 0.6).ceil().clamp(1, words.length);
    return n >= need;
  }

  static void _addSongHit(Map<String, SearchHit> out, List<String> segs,
      String title, List<String> words) {
    if (segs.length != 2 || _reserved.contains(segs[0])) return;
    if (segs[1].contains('.')) return;
    if (!_relevant(words, '${segs[0]}-${segs[1]}')) return;
    final path = '/${segs[0]}/${segs[1]}/';
    out.putIfAbsent(
        path,
            () => SearchHit(cleanTitleText(title, segs[1]), path,
            _pretty(segs[0])));
  }

  /// Busca por nome da música.
  /// 1) página de busca do Cifra Club; 2) se falhar, busca via DuckDuckGo.
  static Future<List<SearchHit>> searchSongs(String term) async {
    final words = slugify(term).split('-').where((w) => w.isNotEmpty).toList();
    final hits = <String, SearchHit>{};
    final enc = Uri.encodeQueryComponent(term);

    for (final url in ['$base/busca/?q=$enc', '$base/?q=$enc']) {
      try {
        final doc = await _get(url,
            ready: (h) => h.length > 15000,
            settle: const Duration(milliseconds: 1500));
        for (final a in doc.querySelectorAll('a')) {
          final href = a.attributes['href'];
          if (href == null) continue;
          final segs = _segs(href);
          if (segs == null || segs.length != 2) continue;
          _addSongHit(hits, segs, _cleanTitle(a, segs[1]), words);
        }
        if (hits.isNotEmpty) break;
      } catch (_) {}
    }

    if (hits.isEmpty) {
      try {
        final q = Uri.encodeQueryComponent('site:cifraclub.com.br $term');
        final doc = await _get('https://html.duckduckgo.com/html/?q=$q',
            ready: (h) => h.contains('result'));
        for (final a in doc.querySelectorAll('a')) {
          var href = a.attributes['href'] ?? '';
          if (href.startsWith('//')) href = 'https:$href';
          final u = Uri.tryParse(href);
          final target = u?.queryParameters['uddg'] ?? href;
          final segs = _segs(target);
          if (segs == null) continue;
          final title = a.text.split(' - ').first.trim();
          _addSongHit(hits, segs, title, words);
        }
      } catch (_) {}
    }
    return hits.values.toList();
  }

  static final _tabRe = RegExp(
      r'^\s*[A-Ga-g]?[#b]?\s*\|?[-\dhpbrxsv/\\~()^|*.\s]*-{3,}[-\dhpbrxsv/\\~()^|*.\s]*$');

  /// Converte o <pre> da cifra em linhas estruturadas.
  static List<Line> _parsePre(dom.Element pre) {
    final out = <(String, bool, bool)>[];
    void walk(dom.Node n, bool chord, bool tab) {
      if (n is dom.Text) {
        out.add((n.text.replaceAll('\r', ''), chord, tab));
      } else if (n is dom.Element) {
        if (n.localName == 'br') {
          out.add(('\n', false, false));
          return;
        }
        final c = chord || n.localName == 'b';
        final t = tab || n.classes.contains('tablatura');
        for (final ch in n.nodes) {
          walk(ch, c, t);
        }
      }
    }

    for (final n in pre.nodes) {
      walk(n, false, false);
    }

    final lines = <Line>[];
    var cur = <Seg>[];
    var curTab = false;
    void flush() {
      final text = cur.map((e) => e.t).join();
      lines.add(Line(cur, curTab || _tabRe.hasMatch(text)));
      cur = <Seg>[];
      curTab = false;
    }

    for (final (t, c, tb) in out) {
      final parts = t.split('\n');
      for (var i = 0; i < parts.length; i++) {
        if (i > 0) flush();
        if (parts[i].isNotEmpty) {
          cur.add(Seg(parts[i], c));
          if (tb) curTab = true;
        }
      }
    }
    flush();
    while (lines.isNotEmpty && lines.last.segs.isEmpty) {
      lines.removeLast();
    }
    return lines;
  }

  // páginas que NÃO são versões da cifra (outros instrumentos, impressão...)
  static const _notVersions = {
    'imprimir', 'letra', 'letras', 'teclado', 'baixo', 'ukulele', 'cavaco',
    'cavaquinho', 'bateria', 'piano', 'flauta', 'violao', 'guitarra',
    'harmonica', 'sax', 'saxofone', 'violino', 'viola', 'banjo', 'gaita',
    'sanfona', 'acordeon', 'bandolim', 'trompete', 'percussao', 'tab',
    'tablatura', 'video', 'videos', 'cifra', 'cifras', 'comentarios',
  };

  static final _stemRe = RegExp(r'^(simplificada|[a-z0-9]{4,10})$');

  /// Descobre as versões: lê os links da página e também o texto bruto
  /// (para pegar links escondidos em menus ou scripts).
  static List<SongVersion> _versionsFrom(
      dom.Document doc, String path, List<Line> mainLines) {
    final main = path.split('/').where((s) => s.isNotEmpty).toList();
    var mainLabel = 'Principal';
    final m = RegExp(r'Cifra:\s*([^\n(]+)').firstMatch(doc.body?.text ?? '');
    if (m != null && m.group(1)!.trim().isNotEmpty) {
      mainLabel = m.group(1)!.trim();
    }
    final out = <SongVersion>[SongVersion(mainLabel, path, mainLines)];
    if (main.length < 2) return out;
    final seen = <String>{path};

    void add(String stem, String label) {
      if (_notVersions.contains(stem) || !_stemRe.hasMatch(stem)) return;
      final p = '/${main[0]}/${main[1]}/$stem.html';
      if (seen.add(p)) out.add(SongVersion(label, p));
    }

    String labelOf(dom.Element a, String stem) {
      var t = a.text
          .replaceAll(RegExp(r'\s*\.?\s*Opções.*$', caseSensitive: false), '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (t.isNotEmpty && t.length < 40) return t;
      return stem == 'simplificada' ? 'Simplificada' : 'Versão ${out.length + 1}';
    }

    // 1) links <a>
    for (final a in doc.querySelectorAll('a')) {
      final href = a.attributes['href'];
      if (href == null) continue;
      final segs = _segs(href);
      if (segs == null || segs.length != 3) continue;
      if (segs[0] != main[0] || segs[1] != main[1]) continue;
      if (!segs[2].endsWith('.html')) continue;
      final stem = segs[2].substring(0, segs[2].length - 5);
      add(stem, labelOf(a, stem));
    }

    // 2) texto bruto da página
    final re = RegExp(
        '/${RegExp.escape(main[0])}/${RegExp.escape(main[1])}/(simplificada|[a-z0-9]{4,10})\\.html');
    for (final mm in re.allMatches(doc.outerHtml)) {
      final stem = mm.group(1)!;
      add(stem, stem == 'simplificada' ? 'Simplificada' : 'Versão ${out.length + 1}');
    }
    return out;
  }

  /// Plano B: procura versões em uma busca na web.
  static Future<List<SongVersion>> _versionsViaWeb(
      String path, Set<String> have) async {
    final main = path.split('/').where((s) => s.isNotEmpty).toList();
    if (main.length < 2) return [];
    try {
      final q = Uri.encodeQueryComponent(
          'site:cifraclub.com.br ${_pretty(main[0])} ${_pretty(main[1])} cifra');
      final doc = await _get('https://html.duckduckgo.com/html/?q=$q',
          ready: (h) => h.contains('result'));
      final out = <SongVersion>[];
      final seen = <String>{...have};
      for (final a in doc.querySelectorAll('a')) {
        var href = a.attributes['href'] ?? '';
        if (href.startsWith('//')) href = 'https:$href';
        final u = Uri.tryParse(href);
        final target = u?.queryParameters['uddg'] ?? href;
        final segs = _segs(target);
        if (segs == null || segs.length != 3) continue;
        if (segs[0] != main[0] || segs[1] != main[1]) continue;
        if (!segs[2].endsWith('.html')) continue;
        final stem = segs[2].substring(0, segs[2].length - 5);
        if (_notVersions.contains(stem) || !_stemRe.hasMatch(stem)) continue;
        final p = '/${segs[0]}/${segs[1]}/${segs[2]}';
        if (seen.add(p)) {
          out.add(SongVersion(
              stem == 'simplificada'
                  ? 'Simplificada'
                  : 'Versão ${have.length + out.length + 1}',
              p));
        }
      }
      return out;
    } catch (_) {
      return [];
    }
  }

  /// Baixa uma versão específica: linhas + nome da versão (se achar).
  static Future<(List<Line>, String?)> fetchVersion(String path) async {
    final doc = await _get('$base$path', ready: (h) => h.contains('<pre'));
    final pre = doc.querySelector('pre');
    if (pre == null) throw Exception('Cifra não encontrada nesta versão');
    final m = RegExp(r'Cifra:\s*([^\n(]+)').firstMatch(doc.body?.text ?? '');
    final label = m?.group(1)?.trim();
    return (_parsePre(pre), label);
  }

  static Future<List<Line>> fetchVersionLines(String path) async =>
      (await fetchVersion(path)).$1;

  /// Descobre TODAS as versões da música (links da página e, se preciso,
  /// busca na web).
  static Future<List<SongVersion>> fetchVersionList(String path) async {
    final doc = await _get('$base$path', ready: (h) => h.contains('<pre'));
    final pre = doc.querySelector('pre');
    final lines = pre == null ? <Line>[] : _parsePre(pre);
    final vs = _versionsFrom(doc, path, lines);
    if (vs.length <= 1) {
      vs.addAll(await _versionsViaWeb(path, vs.map((v) => v.path).toSet()));
    }
    return vs;
  }

  /// Textos do menu do site que às vezes vêm no lugar do nome do artista.
  static bool badArtist(String s) {
    final t = s.trim().toLowerCase();
    return t.isEmpty ||
        t == 'menu principal' ||
        t == 'menu' ||
        t == 'cifra club' ||
        t == 'cifraclub';
  }

  /// Nome do artista a partir do caminho: /red-hot-chili-peppers/californication/
  /// vira "Red Hot Chili Peppers".
  static String artistFromPath(String path) {
    final segs = path.split('/').where((e) => e.isNotEmpty).toList();
    if (segs.isEmpty) return '';
    return segs.first
        .split('-')
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1))
        .join(' ');
  }

  /// Baixa a música. Se a versão principal vier sem acordes, tenta
  /// automaticamente as outras versões até achar uma cifrada.
  static Future<Song> fetchSong(String path, {String? fallbackArtist}) async {
    final doc = await _get('$base$path', ready: (h) => h.contains('<pre'));
    final pre = doc.querySelector('pre');
    if (pre == null) throw Exception('Cifra não encontrada na página');

    final title = titleFor(doc.querySelector('h1')?.text ?? path, path);
    var artist = (fallbackArtist ?? '').trim();
    if (badArtist(artist)) {
      artist = '';
      for (final e in doc.querySelectorAll('h2 a')) {
        final t = e.text.trim();
        if (!badArtist(t)) {
          artist = t;
          break;
        }
      }
      if (artist.isEmpty) artist = artistFromPath(path);
    }

    final mainLines = _parsePre(pre);
    final versions = _versionsFrom(doc, path, mainLines);
    var current = 0;

    if (!linesHaveChords(mainLines)) {
      if (versions.length <= 1) {
        versions.addAll(
            await _versionsViaWeb(path, versions.map((v) => v.path).toSet()));
      }
      var tried = 0;
      for (var i = 1; i < versions.length && tried < 4; i++) {
        try {
          final r = await fetchVersion(versions[i].path);
          versions[i].lines = r.$1;
          if (r.$2 != null && r.$2!.isNotEmpty) versions[i].label = r.$2!;
          tried++;
          if (linesHaveChords(r.$1)) {
            current = i;
            break;
          }
        } catch (_) {}
      }
    }
    return Song(path, title, artist, versions, current: current);
  }
}