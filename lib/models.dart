class Seg {
  final String t;
  final bool chord;
  Seg(this.t, this.chord);
  List<dynamic> toJson() => [t, chord];
  factory Seg.fromJson(List<dynamic> j) => Seg(j[0] as String, j[1] as bool);
}

class Line {
  final List<Seg> segs;
  final bool tab;
  Line(this.segs, this.tab);
  Map<String, dynamic> toJson() =>
      {'s': segs.map((e) => e.toJson()).toList(), 't': tab};
  factory Line.fromJson(Map<String, dynamic> j) => Line(
    (j['s'] as List).map((e) => Seg.fromJson(e as List<dynamic>)).toList(),
    j['t'] as bool,
  );
}

bool linesHaveChords(List<Line> lines) {
  var n = 0;
  for (final l in lines) {
    if (l.tab) continue;
    for (final s in l.segs) {
      if (s.chord && s.t.trim().isNotEmpty) {
        n++;
        if (n >= 3) return true;
      }
    }
  }
  return false;
}

/// Uma versão da cifra (o Cifra Club tem várias por música).
/// [lines] fica nulo até a versão ser baixada.
class SongVersion {
  String label;
  final String path; // ex: /ozzy-osbourne/crazy-train/abc123.html
  List<Line>? lines;
  SongVersion(this.label, this.path, [this.lines]);

  bool? get hasChords => lines == null ? null : linesHaveChords(lines!);

  Map<String, dynamic> toJson() => {
    'l': label,
    'p': path,
    's': lines?.map((e) => e.toJson()).toList(),
  };
  factory SongVersion.fromJson(Map<String, dynamic> j) => SongVersion(
    j['l'] as String,
    j['p'] as String,
    (j['s'] as List?)
        ?.map((e) => Line.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}

class Song {
  final String id; // caminho da música, ex: /guns-n-roses/patience/
  String title;
  String artist;
  final List<SongVersion> versions;
  int current; // versão que está aberta

  Song(this.id, this.title, this.artist, this.versions, {this.current = 0});

  /// Linhas da versão atual.
  List<Line> get lines => versions.isEmpty
      ? const <Line>[]
      : (versions[current.clamp(0, versions.length - 1)].lines ??
      const <Line>[]);

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'artist': artist,
    'versions': versions.map((e) => e.toJson()).toList(),
    'current': current,
  };

  factory Song.fromJson(Map<String, dynamic> j) {
    if (j['versions'] == null) {
      // formato antigo (uma versão só): converte
      final old = (j['lines'] as List)
          .map((e) => Line.fromJson(e as Map<String, dynamic>))
          .toList();
      return Song(j['id'] as String, j['title'] as String, j['artist'] as String,
          [SongVersion('Principal', j['id'] as String, old)]);
    }
    return Song(
      j['id'] as String,
      j['title'] as String,
      j['artist'] as String,
      (j['versions'] as List)
          .map((e) => SongVersion.fromJson(e as Map<String, dynamic>))
          .toList(),
      current: j['current'] as int? ?? 0,
    );
  }
}

class Playlist {
  final String id;
  String name;
  final List<String> songIds;
  String? kind; // 'humor' | 'estilo' | 'outra'
  String? icon; // chave do ícone (ver style_catalog.dart)
  int? color; // índice da paleta de cores
  int? usedAt; // última vez que uma cifra foi adicionada (ordena o menu "+")
  String? cover; // nome do arquivo da foto de capa (na pasta covers)
  String? sharedCode; // código da playlist em conjunto (ex: K7Q2PX)
  Playlist(this.id, this.name, this.songIds,
      {this.kind, this.icon, this.color, this.usedAt, this.cover, this.sharedCode});

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'songs': songIds,
    'kind': kind,
    'icon': icon,
    'color': color,
    'usedAt': usedAt,
    'cover': cover,
    if (sharedCode != null) 'shared': sharedCode,
  };
  factory Playlist.fromJson(Map<String, dynamic> j) => Playlist(
    j['id'] as String,
    j['name'] as String,
    (j['songs'] as List).cast<String>().toList(),
    kind: j['kind'] as String?,
    icon: j['icon'] as String?,
    color: j['color'] as int?,
    usedAt: j['usedAt'] as int?,
    cover: j['cover'] as String?,
    sharedCode: j['shared'] as String?,
  );
}

const _sharp = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
const _flat = ['C', 'Db', 'D', 'Eb', 'E', 'F', 'Gb', 'G', 'Ab', 'A', 'Bb', 'B'];

/// Transpõe um acorde (ex: "Am7/G") em [st] semitons.
String transposeChord(String c, int st) {
  if (st == 0) return c;
  return c.replaceAllMapped(RegExp(r'[A-G][#b]?'), (m) {
    final n = m[0]!;
    var i = _sharp.indexOf(n);
    if (i < 0) i = _flat.indexOf(n);
    if (i < 0) return n;
    final j = ((i + st) % 12 + 12) % 12;
    return n.endsWith('b') ? _flat[j] : _sharp[j];
  });
}
/// Nome da música sem o que vem entre parênteses ou colchetes:
/// "Lisboa (part. Fulano)" vira "Lisboa". Se o título começa com o
/// parêntese ("(I Can't Get No) Satisfaction"), fica como está.
String limparTitulo(String t) {
  final i = t.indexOf(RegExp(r'[\(\[]'));
  if (i <= 0) return t.trim();
  final r = t.substring(0, i).trim();
  return r.isEmpty ? t.trim() : r;
}

/// Uma faixa que junta duas músicas ("Holiday / Boulevard of Broken Dreams")
/// vira a lista das músicas.
List<String> partesDaFaixa(String t) => [
      for (final p in t.split(RegExp(r'\s+/\s+')))
        if (p.trim().isNotEmpty) p.trim()
    ];
