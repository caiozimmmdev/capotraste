import 'package:flutter/material.dart';
import 'models.dart';

/// Ícones disponíveis (chave -> ícone). Para ter mais, é só acrescentar aqui.
const iconMap = <String, IconData>{
  'list': Icons.queue_music,
  'note': Icons.music_note,
  'electric': Icons.electric_bolt,
  'bolt': Icons.bolt,
  'star': Icons.star,
  'party': Icons.celebration,
  'park': Icons.park,
  'car': Icons.directions_car,
  'water': Icons.water_drop,
  'moon': Icons.nightlight_round,
  'fire': Icons.local_fire_department,
  'heart': Icons.favorite,
  'beach': Icons.beach_access,
  'headphones': Icons.headphones,
  'mic': Icons.mic,
  'piano': Icons.piano,
  'cloud': Icons.cloud,
  'coffee': Icons.coffee,
  'world': Icons.public,
  'paw': Icons.pets,
  'nightlife': Icons.nightlife,
  'rocket': Icons.rocket_launch,
  'landscape': Icons.landscape,
  'waves': Icons.waves,
  'diamond': Icons.diamond,
  'emoji': Icons.emoji_emotions,
  'bed': Icons.bedtime,
  'campaign': Icons.campaign,
  'cake': Icons.cake,
  'church': Icons.church,
  'sun': Icons.wb_sunny,
};

/// Paletas de cores (degradês). O número é o índice guardado na playlist.
const palettes = <List<Color>>[
  [Color(0xFF0F9D8A), Color(0xFF0B5C6B)], // 0 verde-água
  [Color(0xFF56AB2F), Color(0xFF2E6B1B)], // 1 verde
  [Color(0xFF4B6CB7), Color(0xFF182848)], // 2 azul-noite
  [Color(0xFF5F2C82), Color(0xFF49A09D)], // 3 roxo-turquesa
  [Color(0xFFFF9966), Color(0xFFFF5E62)], // 4 laranja-coral
  [Color(0xFFE52D27), Color(0xFF600000)], // 5 vermelho
  [Color(0xFFEE0979), Color(0xFFFF6A00)], // 6 rosa-laranja
  [Color(0xFFF2994A), Color(0xFF1E8E3E)], // 7 laranja-verde
  [Color(0xFF434343), Color(0xFF000000)], // 8 grafite
  [Color(0xFF8E2DE2), Color(0xFF4A00E0)], // 9 violeta
  [Color(0xFFF7971E), Color(0xFFFFD200)], // 10 amarelo
  [Color(0xFF396AFC), Color(0xFF2948FF)], // 11 azul
  [Color(0xFFFF512F), Color(0xFFDD2476)], // 12 magenta
  [Color(0xFF00B4DB), Color(0xFF0083B0)], // 13 ciano
];

class Preset {
  final String name;
  final String kind; // 'humor' | 'estilo'
  final String icon;
  final int color;
  final List<String> keys; // palavras que reconhecem este estilo pelo nome
  const Preset(this.name, this.kind, this.icon, this.color, this.keys);
}

/// Estilos e humores prontos. A ordem importa: os mais específicos
/// (ex: "Punk rock") vêm antes dos genéricos (ex: "Rock").
const presets = <Preset>[
  // ── Humor ──
  Preset('Viagem', 'humor', 'car', 0, ['viagem', 'estrada']),
  Preset('Acampamento', 'humor', 'park', 1, ['acampamento', 'fogueira']),
  Preset('Momento triste', 'humor', 'water', 2, ['triste', 'tristeza', 'chorar']),
  Preset('Sozinho', 'humor', 'moon', 3, ['sozinho', 'solidao']),
  Preset('Animadas', 'humor', 'party', 4, ['animad', 'festa', 'alegre']),
  Preset('Romântico', 'humor', 'heart', 12, ['romantic', 'amor', 'paixao']),
  Preset('Relaxar', 'humor', 'waves', 13, ['relax', 'calma', 'calmo']),
  Preset('Churrasco', 'humor', 'fire', 5, ['churrasco']),
  Preset('Praia', 'humor', 'beach', 10, ['praia', 'verao']),
  Preset('Foco / Estudo', 'humor', 'headphones', 11, ['foco', 'estudo', 'estudar']),
  Preset('Nostalgia', 'humor', 'cloud', 9, ['nostalg', 'saudade']),
  Preset('Madrugada', 'humor', 'bed', 2, ['madrugada', 'noite']),
  // ── Estilo ──
  Preset('Punk rock', 'estilo', 'bolt', 5, ['punk']),
  Preset('Pop rock', 'estilo', 'star', 6, ['pop rock']),
  Preset('Hard rock', 'estilo', 'electric', 8, ['hard rock']),
  Preset('Rock', 'estilo', 'electric', 8, ['rock']),
  Preset('Metal', 'estilo', 'fire', 5, ['metal']),
  Preset('Grunge', 'estilo', 'bolt', 8, ['grunge']),
  Preset('Indie', 'estilo', 'cloud', 13, ['indie']),
  Preset('Pop', 'estilo', 'star', 12, ['pop']),
  Preset('Samba', 'estilo', 'note', 7, ['samba']),
  Preset('Pagode', 'estilo', 'note', 10, ['pagode']),
  Preset('MPB', 'estilo', 'diamond', 9, ['mpb']),
  Preset('Bossa nova', 'estilo', 'piano', 13, ['bossa']),
  Preset('Sertanejo', 'estilo', 'landscape', 10, ['sertanej']),
  Preset('Forró', 'estilo', 'party', 4, ['forro']),
  Preset('Axé', 'estilo', 'sun', 4, ['axe']),
  Preset('Funk', 'estilo', 'campaign', 6, ['funk']),
  Preset('Reggae', 'estilo', 'waves', 1, ['reggae']),
  Preset('Blues', 'estilo', 'headphones', 11, ['blues']),
  Preset('Jazz', 'estilo', 'piano', 3, ['jazz']),
  Preset('Hip hop / Rap', 'estilo', 'mic', 9, ['hip hop', 'rap']),
  Preset('Eletrônica', 'estilo', 'rocket', 11, ['eletronic', 'edm', 'house']),
  Preset('Gospel', 'estilo', 'church', 10, ['gospel', 'louvor']),
  Preset('Folk', 'estilo', 'park', 1, ['folk']),
  Preset('Country', 'estilo', 'landscape', 7, ['country']),
  Preset('Clássica', 'estilo', 'piano', 2, ['classic', 'erudit']),
  Preset('Infantil', 'estilo', 'emoji', 10, ['infantil', 'crianca']),
  Preset('Anos 80', 'estilo', 'nightlife', 6, ['anos 80', 'oitentas']),
];

String normText(String s) {
  const from = 'áàâãäéèêëíìîïóòôõöúùûüç';
  const to = 'aaaaaeeeeiiiiooooouuuuc';
  final b = StringBuffer();
  var lastSpace = true;
  for (final r in s.toLowerCase().runes) {
    var ch = String.fromCharCode(r);
    final i = from.indexOf(ch);
    if (i >= 0) ch = to[i];
    final u = ch.codeUnitAt(0);
    if ((u >= 48 && u <= 57) || (u >= 97 && u <= 122)) {
      b.write(ch);
      lastSpace = false;
    } else if (!lastSpace) {
      b.write(' ');
      lastSpace = true;
    }
  }
  return b.toString().trim();
}

/// Descobre o estilo/humor pelo nome digitado (ex: "Sertanejo raiz" -> Sertanejo).
Preset? suggestPreset(String name) {
  final n = normText(name);
  if (n.isEmpty) return null;
  final words = n.split(' ');
  for (final p in presets) {
    for (final k in p.keys) {
      if (k.contains(' ')) {
        if (n.contains(k)) return p;
      } else if (k.length <= 3) {
        if (words.contains(k)) return p;
      } else if (words.any((w) => w.startsWith(k))) {
        return p;
      }
    }
  }
  return null;
}

class PlaylistStyle {
  final IconData icon;
  final List<Color> colors;
  const PlaylistStyle(this.icon, this.colors);
}

PlaylistStyle styleFromKeys(String? icon, int? color, String seed) {
  final ci = color ?? (seed.hashCode.abs() % palettes.length);
  return PlaylistStyle(
    iconMap[icon] ?? Icons.queue_music,
    palettes[ci.clamp(0, palettes.length - 1)],
  );
}

/// Ícone + cores de uma playlist (usa o que você escolheu; se nada foi
/// escolhido, reconhece pelo nome; senão usa um padrão).
PlaylistStyle styleOf(Playlist p) {
  final sg = suggestPreset(p.name);
  return styleFromKeys(p.icon ?? sg?.icon, p.color ?? sg?.color, p.name);
}

String kindOf(Playlist p) => p.kind ?? suggestPreset(p.name)?.kind ?? 'outra';