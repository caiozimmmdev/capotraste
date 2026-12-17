import 'cifra_service.dart';
import 'style_catalog.dart' show normText;

class ArtistSuggestion {
  final String name;
  final String slug;
  final bool mine; // já está na sua biblioteca / já foi buscado
  ArtistSuggestion(this.name, this.slug, this.mine);
}

/// Artistas conhecidos. Para acrescentar, é só incluir o nome.
/// Se o endereço do site for diferente do nome, use "Nome|endereco-no-site".
const artistCatalog = <String>[
  // ── Brasil: rock / pop ──
  'Legião Urbana', 'Capital Inicial', 'Titãs', 'Paralamas do Sucesso',
  'Barão Vermelho', 'Engenheiros do Hawaii', 'Skank', 'Jota Quest',
  'Charlie Brown Jr.', 'Raimundos', 'Los Hermanos', 'O Rappa',
  'Cássia Eller', 'Cazuza', 'Raul Seixas', 'Rita Lee', 'Ira!',
  'Ultraje a Rigor', 'Kid Abelha', 'Lobão', 'Biquini Cavadão',
  'Nenhum de Nós', 'Detonautas', 'Pitty', 'NX Zero', 'Fresno', 'CPM 22',
  'Sandy & Junior', 'Mamonas Assassinas', 'Roupa Nova', 'RPM',
  'Plebe Rude', 'Camisa de Vênus', 'Blitz', 'Os Mutantes', 'Nando Reis',
  'Marisa Monte', 'Lulu Santos', 'Marcelo D2', 'Natiruts', 'Cidade Negra',
  'Planet Hemp', 'Pato Fu', 'Lenine', 'Ana Carolina', 'Seu Jorge',
  'Vanessa da Mata', 'Anitta', 'Ludmilla', 'Melim', 'Tiago Iorc',
  'Armandinho', 'Dono do Mar', 'Scracho', 'Maneva', 'Ponto de Equilíbrio',
  'Tihuana', 'Banda do Mar', 'Strike', 'Restart', 'Pe Lanza', 'Revoltados',
  'Dead Fish', 'Sepultura', 'Angra', 'Shaman', 'Viper', 'Krisiun',
  // ── Brasil: MPB / samba / pagode / bossa ──
  'Tim Maia', 'Gilberto Gil', 'Caetano Veloso', 'Chico Buarque',
  'Milton Nascimento', 'Djavan', 'Gal Costa', 'Maria Bethânia',
  'Elis Regina', 'Vinicius de Moraes', 'Tom Jobim', 'João Gilberto',
  'Toquinho', 'Jorge Ben Jor', 'Zeca Pagodinho', 'Beth Carvalho', 'Cartola',
  'Adoniran Barbosa', 'Noel Rosa', 'Martinho da Vila', 'Alcione',
  'Clara Nunes', 'Paulinho da Viola', 'Ney Matogrosso', 'Erasmo Carlos',
  'Roberto Carlos', 'Fábio Jr.', 'Ivan Lins', 'Gonzaguinha', 'Belchior',
  'Zé Ramalho', 'Alceu Valença', 'Geraldo Azevedo', 'Elba Ramalho',
  'Ivete Sangalo', 'Cláudia Leitte', 'Daniela Mercury', 'Léo Santana',
  'Grupo Revelação', 'Sorriso Maroto', 'Exaltasamba', 'Raça Negra',
  'Thiaguinho', 'Péricles', 'Só Pra Contrariar', 'Fundo de Quintal',
  'Molejo', 'Belo', 'Dilsinho', 'Turma do Pagode', 'Menos é Mais',
  'Mumuzinho', 'Ferrugem', 'Jeito Moleque', 'Art Popular', 'Pixote',
  // ── Brasil: sertanejo / forró ──
  'Chitãozinho & Xororó', 'Zezé Di Camargo & Luciano', 'Leandro & Leonardo',
  'Bruno & Marrone', 'Victor & Leo', 'Jorge & Mateus', 'Henrique & Juliano',
  'Gusttavo Lima', 'Luan Santana', 'Marília Mendonça', 'Maiara & Maraisa',
  'Michel Teló', 'Fernando & Sorocaba', 'João Neto & Frederico',
  'Matheus & Kauan', 'Zé Neto & Cristiano', 'Milionário & José Rico',
  'Sérgio Reis', 'Almir Sater', 'Renato Teixeira', 'Rionegro & Solimões',
  'Cristiano Araújo', 'Eduardo Costa', 'Humberto & Ronaldo',
  'Day & Lara', 'Lauana Prado', 'Ana Castela', 'Israel & Rodolffo',
  'Luiz Gonzaga', 'Dominguinhos', 'Falamansa', 'Wesley Safadão',
  'Mastruz com Leite', 'Calcinha Preta', 'Aviões do Forró',
  // ── Brasil: gospel ──
  'Aline Barros', 'Fernandinho', 'Bruna Karla', 'Thalles Roberto',
  'Gabriela Rocha', 'Isadora Pompeo', 'Ana Paula Valadão',
  'Diante do Trono', 'Hillsong United', 'Casa Worship', 'Preto no Branco',
  'Trazendo a Arca', 'Midian Lima', 'Eyshila', 'Davi Sacer', 'Anderson Freire',
  // ── Internacional: rock clássico ──
  'The Beatles', 'Queen', 'Pink Floyd', 'Led Zeppelin', 'The Rolling Stones',
  'AC/DC', 'Guns N\' Roses', 'Metallica', 'Aerosmith', 'Eagles', 'Scorpions',
  'Deep Purple', 'Black Sabbath', 'Ozzy Osbourne', 'Iron Maiden', 'Kiss',
  'The Doors', 'Jimi Hendrix', 'Bob Dylan', 'Eric Clapton', 'Dire Straits',
  'Tom Petty', 'Creedence Clearwater Revival', 'Lynyrd Skynyrd', 'ZZ Top',
  'The Who', 'The Kinks', 'Cream', 'Santana', 'Van Halen', 'Bon Jovi',
  'Def Leppard', 'Whitesnake', 'Mötley Crüe', 'Poison', 'Skid Row',
  'Europe', 'Journey', 'Foreigner', 'Boston', 'Survivor', 'Toto',
  'Supertramp', 'Genesis', 'Phil Collins', 'Elton John', 'Rod Stewart',
  'Bee Gees', 'ABBA', 'Bruce Springsteen', 'Billy Joel', 'Neil Young',
  'David Bowie', 'Lou Reed', 'Lenny Kravitz', 'The Police', 'Sting',
  'Judas Priest', 'Motörhead', 'Dio', 'Rainbow', 'Megadeth', 'Slayer',
  'Pantera', 'Rage Against the Machine', 'Tool',
  // ── Internacional: anos 90 / 2000 / atuais ──
  'Nirvana', 'Foo Fighters', 'Red Hot Chili Peppers', 'Green Day', 'Oasis',
  'Coldplay', 'U2', 'Pearl Jam', 'Alice in Chains', 'Soundgarden',
  'Stone Temple Pilots', 'Radiohead', 'Arctic Monkeys', 'The Strokes',
  'Blink-182', 'Sum 41', 'Simple Plan', 'Linkin Park', 'System of a Down',
  'Evanescence', 'Paramore', 'My Chemical Romance', 'Fall Out Boy',
  'Imagine Dragons', 'Maroon 5', 'OneRepublic', 'Ed Sheeran', 'Adele',
  'Bruno Mars', 'Taylor Swift', 'Lana Del Rey', 'Billie Eilish',
  'Justin Bieber', 'The Cure', 'The Smiths', 'R.E.M.', 'The Cranberries',
  'Nickelback', 'Creed', '3 Doors Down', 'Staind', 'Incubus', 'Weezer',
  'Sublime', 'Dave Matthews Band', 'Counting Crows', 'Matchbox Twenty',
  'Goo Goo Dolls', 'Third Eye Blind', 'Seether', 'Avenged Sevenfold',
  'Slipknot', 'Korn', 'Bring Me the Horizon', 'Twenty One Pilots',
  'Panic! at the Disco', 'Pierce the Veil', 'The Lumineers',
  'Mumford & Sons', 'Hozier', 'Lewis Capaldi', 'Shawn Mendes', 'Sam Smith',
  'Passenger', 'James Blunt', 'Jason Mraz', 'John Mayer', 'Jack Johnson',
  'Norah Jones', 'Amy Winehouse', 'Stevie Wonder', 'Michael Jackson',
  'Elvis Presley', 'Frank Sinatra', 'Johnny Cash', 'Simon & Garfunkel',
  'Leonard Cohen', 'Bob Marley', 'Cat Stevens', 'Nena', 'Goldfinger',
  // ── Punk ──
  'Ramones', 'The Clash', 'Sex Pistols', 'Dead Kennedys', 'Bad Religion',
  'NOFX', 'Rancid', 'The Offspring', 'Pennywise', 'Lagwagon',
  // ── Latino ──
  'Soda Stereo', 'Maná', 'Enrique Iglesias', 'Shakira', 'Jesse & Joy',
  'Luis Miguel', 'Juanes', 'Gipsy Kings',
];

int _lev(String a, String b) {
  if (a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = List<int>.filled(b.length + 1, 0);
    cur[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      cur[j] = [prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost]
          .reduce((x, y) => x < y ? x : y);
    }
    prev = cur;
  }
  return prev[b.length];
}

/// Pontuação (menor = melhor; -1 = não combina).
int _score(String name, String q) {
  if (name == q) return 0;
  if (name.startsWith(q)) return 1;
  final words = name.split(' ');
  final qw = q.split(' ');
  if (words.any((w) => w.startsWith(q))) return 2;
  if (qw.length > 1 && qw.every((t) => words.any((w) => w.startsWith(t)))) {
    return 2; // "red hot" -> "Red Hot Chili Peppers"
  }
  if (name.contains(q)) return 3;
  // erro de digitação: compara com o começo do nome
  if (q.length >= 4) {
    final head = name.length >= q.length ? name.substring(0, q.length) : name;
    final d = _lev(head, q);
    if (d <= 1) return 4;
    if (q.length >= 6 && d <= 2) return 5;
    for (final w in words) {
      if (w.length >= 4 && _lev(w, q) <= 1) return 5;
    }
  }
  return -1;
}

/// Sugestões enquanto você digita. [mine] são artistas que você já buscou
/// ou tem na biblioteca (aparecem primeiro).
List<ArtistSuggestion> suggestArtists(String query,
    {List<ArtistSuggestion> mine = const [], int limit = 8}) {
  final q = normText(query);
  if (q.length < 2) return [];

  final all = <ArtistSuggestion>[...mine];
  for (final raw in artistCatalog) {
    final parts = raw.split('|');
    final name = parts[0];
    final slug = parts.length > 1 ? parts[1] : CifraService.slugify(name);
    all.add(ArtistSuggestion(name, slug, false));
  }

  final seen = <String>{};
  final scored = <(int, ArtistSuggestion)>[];
  for (final s in all) {
    final n = normText(s.name);
    if (!seen.add(n)) continue; // "mine" vem primeiro, então vence o duplicado
    final sc = _score(n, q);
    if (sc >= 0) scored.add((sc, s));
  }
  scored.sort((a, b) {
    if (a.$1 != b.$1) return a.$1.compareTo(b.$1);
    if (a.$2.mine != b.$2.mine) return a.$2.mine ? -1 : 1;
    return a.$2.name.compareTo(b.$2.name);
  });
  return scored.take(limit).map((e) => e.$2).toList();
}