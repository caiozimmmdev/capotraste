import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'style_catalog.dart';

/// Capinha do álbum de cada música (aquela quadradinha ao lado do nome).
///
/// Para não pesar:
/// - procura no Deezer só quando a música aparece na tela, no máximo 3 de
///   cada vez;
/// - baixa a capa pequena (56x56, uns 3 KB) uma vez só e guarda no celular,
///   na pasta "song_covers". Da segunda vez em diante abre na hora, sem
///   internet;
/// - lembra também das músicas que não têm capa, para não procurar de novo.
class SongCovers {
  SongCovers._();

  static Directory? _dir;
  static File? _indexFile;

  /// caminho da música -> nome do arquivo da capa ('' = não tem capa)
  static final Map<String, String> _index = {};
  static final Map<String, Future<File?>> _pending = {};
  static bool _loaded = false;
  static Timer? _saveTimer;

  static int _running = 0;
  static final List<Completer<void>> _waiting = [];

  static Future<void> _init() async {
    if (_loaded) return;
    _loaded = true;
    final base = await getApplicationDocumentsDirectory();
    _dir = Directory('${base.path}/song_covers');
    await _dir!.create(recursive: true);
    _indexFile = File('${_dir!.path}/index.json');
    try {
      final j = jsonDecode(await _indexFile!.readAsString());
      if (j is Map) {
        j.forEach((k, v) => _index[k as String] = v as String);
      }
    } catch (_) {}
  }

  static void _saveIndex() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 2), () async {
      try {
        await _indexFile?.writeAsString(jsonEncode(_index));
      } catch (_) {}
    });
  }

  /// Já sabemos a capa (ou que não tem)? Útil para desenhar sem esperar.
  static File? cached(String path) {
    final name = _index[path];
    if (name == null || name.isEmpty || _dir == null) return null;
    final f = File('${_dir!.path}/$name');
    return f.existsSync() ? f : null;
  }

  /// Chave da capa grande (250x250, para os cartões da Início).
  static String chaveGrande(String path) => '$path#g';

  static Future<File?> get(String path, String title, String artist,
      {bool grande = false}) {
    final k = grande ? chaveGrande(path) : path;
    return _pending[k] ??= _get(k, title, artist, grande)
        // com chaves: devolver o próprio Future aqui faria ele esperar por si
        // mesmo, e a capa só apareceria quando a tela se redesenhasse
        .whenComplete(() {
      _pending.remove(k);
    });
  }

  static Future<File?> _get(
      String path, String title, String artist, bool grande) async {
    await _init();
    final known = _index[path];
    if (known != null) {
      if (known.isEmpty) return null;
      final f = File('${_dir!.path}/$known');
      if (await f.exists()) return f;
    }
    // fila: no máximo 3 buscas ao mesmo tempo
    if (_running >= 3) {
      final c = Completer<void>();
      _waiting.add(c);
      await c.future;
    }
    _running++;
    try {
      final url = await _findCover(title, artist, grande);
      if (url == null) {
        _index[path] = '';
        _saveIndex();
        return null;
      }
      final res =
          await http.get(Uri.parse(url)).timeout(const Duration(seconds: 15));
      if (res.statusCode != 200 || res.bodyBytes.isEmpty) return null;
      final name = '${path.hashCode.toUnsigned(32).toRadixString(16)}.jpg';
      final f = File('${_dir!.path}/$name');
      await f.writeAsBytes(res.bodyBytes);
      _index[path] = name;
      _saveIndex();
      return f;
    } catch (_) {
      return null; // sem internet: tenta de novo outra hora
    } finally {
      _running--;
      if (_waiting.isNotEmpty) _waiting.removeAt(0).complete();
    }
  }

  static String _clean(String s) =>
      normText(s.replaceAll(RegExp(r'\(.*?\)'), ''));

  static Future<String?> _findCover(
      String title, String artist, bool grande) async {
    final q = Uri.encodeQueryComponent(
        '${title.replaceAll(RegExp(r'\(.*?\)'), '')} $artist');
    final res = await http
        .get(Uri.parse('https://api.deezer.com/search?q=$q&limit=10'))
        .timeout(const Duration(seconds: 15));
    final j = jsonDecode(utf8.decode(res.bodyBytes));
    if (j is! Map || j['data'] is! List) return null;
    final t = _clean(title);
    var a = _clean(artist);
    if (a.startsWith('the ')) a = a.substring(4);
    String? loose;
    for (final e in j['data'] as List) {
      if (e is! Map) continue;
      final cover = (e['album'] as Map?)?[grande ? 'cover_medium' : 'cover_small'];
      if (cover is! String || cover.isEmpty) continue;
      var ar = _clean('${(e['artist'] as Map?)?['name'] ?? ''}');
      if (ar.startsWith('the ')) ar = ar.substring(4);
      final ti = _clean('${e['title_short'] ?? e['title'] ?? ''}');
      final sameArtist = ar.isNotEmpty && (ar.contains(a) || a.contains(ar));
      final sameTitle =
          ti.isNotEmpty && (ti == t || ti.startsWith(t) || t.startsWith(ti));
      if (sameArtist && sameTitle) return cover;
      if (sameArtist) loose ??= cover; // pelo menos um álbum do artista
    }
    return loose;
  }
}

/// A capinha em si. Sem capa, mostra um quadrado colorido com uma nota.
class SongCover extends StatefulWidget {
  final String path;
  final String title;
  final String artist;
  final double size;

  /// Capa em tamanho maior (cartões da Início) e canto arredondado.
  final bool grande;
  final double raio;
  const SongCover(this.path, this.title, this.artist,
      {super.key, this.size = 48, this.grande = false, this.raio = 4});

  @override
  State<SongCover> createState() => _SongCoverState();
}

class _SongCoverState extends State<SongCover> {
  File? _file;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(SongCover old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) {
      _file = null;
      _load();
    }
  }

  void _load() {
    _file = SongCovers.cached(widget.grande
        ? SongCovers.chaveGrande(widget.path)
        : widget.path);
    if (_file != null) return;
    final path = widget.path;
    SongCovers.get(path, widget.title, widget.artist, grande: widget.grande)
        .then((f) {
      if (mounted && f != null && widget.path == path) {
        setState(() => _file = f);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    final f = _file;
    if (f != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(widget.raio),
        child: Image.file(f,
            width: s,
            height: s,
            fit: BoxFit.cover,
            cacheWidth: (s * 3).round(),
            gaplessPlayback: true,
            errorBuilder: (_, __, ___) => _placeholder()),
      );
    }
    return _placeholder();
  }

  Widget _placeholder() {
    final st = styleFromKeys('note', null, widget.artist);
    return Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(widget.raio),
        gradient: LinearGradient(
            colors: [
              st.colors.first.withValues(alpha: 0.55),
              st.colors.last.withValues(alpha: 0.55),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight),
      ),
      child: Icon(Icons.music_note,
          color: Colors.white70, size: widget.size * 0.5),
    );
  }
}
