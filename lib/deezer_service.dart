import 'dart:convert';
import 'package:http/http.dart' as http;

class DzArtist {
  final int id;
  final String name;
  final String picture;
  DzArtist(this.id, this.name, [this.picture = '']);
}

class DzAlbum {
  final int id;
  final String title;
  final String cover;
  final String date; // AAAA-MM-DD
  final String type; // album, ep, single, compile
  DzAlbum(this.id, this.title, this.cover, this.date, this.type);

  String get year => date.length >= 4 ? date.substring(0, 4) : '';

  String get typeLabel => switch (type) {
    'ep' => 'EP',
    'single' => 'Single',
    'compile' => 'Coletânea',
    _ => 'Álbum',
  };
}

class DzTrack {
  final int number;
  final String title; // como aparece no álbum
  final String shortTitle; // sem "(Remastered)" etc., melhor para buscar
  DzTrack(this.number, this.title, this.shortTitle);
}

/// Álbuns, capas e faixas pela API pública do Deezer (sem cadastro).
class DeezerService {
  static const _base = 'https://api.deezer.com';

  static Future<Map<String, dynamic>> _json(String url) async {
    final res = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) {
      throw Exception('Deezer respondeu ${res.statusCode}');
    }
    final j = jsonDecode(utf8.decode(res.bodyBytes));
    if (j is! Map<String, dynamic>) throw Exception('Resposta inesperada');
    if (j['error'] != null) {
      throw Exception('Deezer: ${(j['error'] as Map)['message'] ?? 'erro'}');
    }
    return j;
  }

  /// Busca álbuns pelo nome: (álbum, artista dele).
  static Future<List<(DzAlbum, DzArtist)>> searchAlbums(String q) async {
    final j = await _json(
        '$_base/search/album?q=${Uri.encodeQueryComponent(q)}&limit=15');
    final data = j['data'];
    if (data is! List) return [];
    return [
      for (final e in data)
        if (e is Map && e['id'] != null && e['artist'] is Map)
          (
            DzAlbum((e['id'] as num).toInt(), '${e['title']}',
                '${e['cover_medium'] ?? ''}', '', '${e['record_type'] ?? 'album'}'),
            DzArtist(((e['artist'] as Map)['id'] as num).toInt(),
                '${(e['artist'] as Map)['name']}',
                '${(e['artist'] as Map)['picture_medium'] ?? ''}'),
          ),
    ];
  }

  static Future<List<DzArtist>> searchArtists(String q) async {
    final j = await _json(
        '$_base/search/artist?q=${Uri.encodeQueryComponent(q)}&limit=6');
    final data = j['data'];
    if (data is! List) return [];
    return [
      for (final e in data)
        if (e is Map && e['id'] != null)
          DzArtist((e['id'] as num).toInt(), '${e['name']}',
              '${e['picture_medium'] ?? ''}'),
    ];
  }

  /// Artistas parecidos (a mesma lista de "Os fãs também gostam" do Deezer).
  static Future<List<DzArtist>> related(int artistId) async {
    final j = await _json('$_base/artist/$artistId/related?limit=12');
    final data = j['data'];
    if (data is! List) return [];
    return [
      for (final e in data)
        if (e is Map && e['id'] != null)
          DzArtist((e['id'] as num).toInt(), '${e['name']}',
              '${e['picture_medium'] ?? ''}'),
    ];
  }

  static Future<List<DzAlbum>> albums(int artistId) async {
    final out = <DzAlbum>[];
    String? url = '$_base/artist/$artistId/albums?limit=100';
    for (var page = 0; url != null && page < 4; page++) {
      final j = await _json(url);
      final data = j['data'];
      if (data is List) {
        for (final e in data) {
          if (e is! Map) continue;
          out.add(DzAlbum(
            (e['id'] as num).toInt(),
            '${e['title']}',
            '${e['cover_big'] ?? e['cover_medium'] ?? ''}',
            '${e['release_date'] ?? ''}',
            '${e['record_type'] ?? 'album'}',
          ));
        }
      }
      url = j['next'] as String?;
    }
    return out;
  }

  static Future<List<DzTrack>> tracks(int albumId) async {
    final j = await _json('$_base/album/$albumId/tracks?limit=100');
    final data = j['data'];
    if (data is! List) return [];
    var n = 0;
    return [
      for (final e in data)
        if (e is Map)
          DzTrack(++n, '${e['title']}', '${e['title_short'] ?? e['title']}'),
    ];
  }
}