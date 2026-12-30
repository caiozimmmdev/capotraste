import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'albums_tab.dart' show StarRating;
import 'cifra_service.dart';
import 'deezer_service.dart';
import 'models.dart' show limparTitulo, partesDaFaixa;
import 'screens.dart';
import 'pasta_iphone.dart';
import 'song_menu.dart' show CollectionHeader;
import 'state.dart';
import 'style_catalog.dart' show normText;

/// Um álbum que você avaliou (lido de appState.albumRatings).
class RatedAlbum {
  final String key; // "artista|título" normalizado
  final String title;
  final String artist;
  final double rating;
  final String cover; // '' = ainda sem capa
  final int? albumId; // id do Deezer
  final int ratedAt;
  RatedAlbum(this.key, this.title, this.artist, this.rating, this.cover,
      this.albumId, this.ratedAt);
}

List<RatedAlbum> ratedAlbums() => [
      for (final e in appState.albumRatings.entries)
        if (e.value is Map)
          RatedAlbum(
            e.key,
            '${(e.value as Map)['t'] ?? ''}',
            '${(e.value as Map)['a'] ?? ''}',
            (((e.value as Map)['r'] as num?) ?? 0).toDouble(),
            '${(e.value as Map)['c'] ?? ''}',
            ((e.value as Map)['i'] as num?)?.toInt(),
            (((e.value as Map)['em'] as num?) ?? 0).toInt(),
          ),
    ];

String fmtNota(double r) {
  final s = r == r.roundToDouble() ? '${r.toInt()}' : '$r';
  return s.replaceAll('.', ',');
}

bool _buscandoCapas = false;

/// Notas antigas não guardavam a capa: procura no Deezer, uma vez só.
Future<void> completarCapas() async {
  if (_buscandoCapas) return;
  _buscandoCapas = true;
  try {
    for (final a in ratedAlbums()) {
      final m = appState.albumRatings[a.key];
      final conferido = m is Map && m['iv'] == 2;
      if (a.cover.isNotEmpty && a.albumId != null && conferido) continue;
      try {
        final best = await _acharNaDiscografia(a.artist, a.title);
        if (best != null) {
          appState.setAlbumInfo(a.key, best.cover, best.id);
        } else if (m is Map && !conferido) {
          m['iv'] = 2; // não achou igual: deixa como está e não tenta de novo
        }
      } catch (_) {}
      await Future.delayed(const Duration(milliseconds: 300));
    }
  } finally {
    _buscandoCapas = false;
  }
}

/// Entre várias páginas com o mesmo nome de música, fica com a primeira
/// que tem cifra de verdade (algumas só têm a letra). Já deixa baixada.
Future<String?> escolherVersaoComCifra(List<String> paths, String artist) async {
  String? primeira;
  for (final p in paths.take(4)) {
    primeira ??= p;
    try {
      var s = appState.songs[p];
      final baixada = s != null && s.versions.any((v) => v.lines != null);
      if (!baixada) {
        s = await CifraService.fetchSong(p, fallbackArtist: artist);
        await appState.addSong(s);
      }
      if (s.versions.any((v) => v.hasChords == true)) return p;
    } catch (_) {}
    await Future.delayed(const Duration(milliseconds: 1500));
  }
  return primeira;
}

/// Acha o álbum na discografia do artista (a mesma lista da aba Álbuns),
/// só com o nome IGUAL. Se tiver mais de um com o mesmo nome (ex.: o
/// primeiro disco "Claudinho & Buchecha" e uma coletânea de 2022 com o
/// mesmo nome), fica com o mais antigo, que é o original.
Future<DzAlbum?> _acharNaDiscografia(String artista, String titulo) async {
  final artistas = await DeezerService.searchArtists(artista);
  final na = normText(artista);
  final ar = artistas.where((x) => normText(x.name) == na).firstOrNull ??
      artistas.firstOrNull;
  if (ar == null) return null;
  final nt = _semParenteses(titulo);
  final iguais = (await DeezerService.albums(ar.id))
      .where((x) => _semParenteses(x.title) == nt && x.cover.isNotEmpty)
      .toList();
  if (iguais.isEmpty) return null;
  int ano(DzAlbum x) => int.tryParse(x.year) ?? 9999;
  iguais.sort((x, y) {
    // álbum de verdade antes de coletânea/single; depois o mais antigo
    final tx = x.type == 'album' ? 0 : 1, ty = y.type == 'album' ? 0 : 1;
    if (tx != ty) return tx - ty;
    return ano(x).compareTo(ano(y));
  });
  return iguais.first;
}

Widget albumCover(String url, {double radius = 8}) => ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: AspectRatio(
        aspectRatio: 1,
        child: url.isEmpty
            ? Container(
                color: Colors.black26,
                child: Icon(Icons.album, size: 40, color: Colors.white70))
            : Image.network(url,
                fit: BoxFit.cover,
                cacheWidth: 300,
                errorBuilder: (_, __, ___) => Container(
                    color: Colors.black26,
                    child: Icon(Icons.album, size: 40, color: Colors.white70))),
      ),
    );

/// Estrelas só para ver (pequenas, na grade).
class StarsView extends StatelessWidget {
  final double value;
  final double size;
  const StarsView(this.value, {super.key, this.size = 14});
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < 5; i++)
          Icon(
            value >= i + 1
                ? Icons.star_rounded
                : value >= i + 0.5
                    ? Icons.star_half_rounded
                    : Icons.star_outline_rounded,
            size: size,
            color: Colors.amber,
          ),
      ]);
}

enum _Ordem { nota, recentes, artista }

/// "Avaliados" da aba Álbuns: grade de 3 colunas, estilo álbum de figurinhas.
class RatedAlbumsView extends StatefulWidget {
  /// Abre a cifra de uma faixa (o mesmo da aba Álbuns).
  final Future<void> Function(String artist, String title) onTrack;
  const RatedAlbumsView({super.key, required this.onTrack});
  @override
  State<RatedAlbumsView> createState() => _RatedAlbumsViewState();
}

class _RatedAlbumsViewState extends State<RatedAlbumsView> {
  _Ordem _ordem = _Ordem.nota;

  @override
  void initState() {
    super.initState();
    completarCapas();
  }

  List<RatedAlbum> _lista() {
    final l = ratedAlbums();
    switch (_ordem) {
      case _Ordem.nota:
        l.sort((a, b) {
          final c = b.rating.compareTo(a.rating);
          return c != 0 ? c : b.ratedAt.compareTo(a.ratedAt);
        });
      case _Ordem.recentes:
        l.sort((a, b) => b.ratedAt.compareTo(a.ratedAt));
      case _Ordem.artista:
        l.sort((a, b) {
          final c = normText(a.artist).compareTo(normText(b.artist));
          return c != 0 ? c : normText(a.title).compareTo(normText(b.title));
        });
    }
    return l;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final lista = _lista();
        final hint = Theme.of(context).hintColor;
        if (lista.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
                'Você ainda não avaliou nenhum álbum. Em Discografia, busque '
                'uma banda e toque nas estrelas de um álbum.',
                style: TextStyle(color: hint)),
          );
        }
        return CustomScrollView(slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 4, 4),
              child: Row(children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(children: [
                      for (final (o, t) in [
                        (_Ordem.nota, 'Maior nota'),
                        (_Ordem.recentes, 'Recentes'),
                        (_Ordem.artista, 'Artista'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(t),
                            selected: _ordem == o,
                            onSelected: (_) => setState(() => _ordem = o),
                          ),
                        ),
                    ]),
                  ),
                ),
                IconButton(
                  tooltip: 'Compartilhar',
                  icon: Icon(Icons.share),
                  onPressed: () => compartilharAvaliados(context),
                ),
              ]),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 10,
                mainAxisSpacing: 14,
                // capa quadrada + título + artista + estrelas
                mainAxisExtent: (MediaQuery.of(context).size.width - 24 - 20) / 3 + 58,
              ),
              delegate: SliverChildBuilderDelegate(
                childCount: lista.length,
                (context, i) {
                  final a = lista[i];
                  return InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => _abrir(context, a),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Hero(tag: 'alb-${a.key}', child: albumCover(a.cover)),
                        const SizedBox(height: 4),
                        Text(a.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w600)),
                        Text(a.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11, color: hint)),
                        const SizedBox(height: 2),
                        StarsView(a.rating, size: 15),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ]);
      },
    );
  }

  Future<void> _abrir(BuildContext context, RatedAlbum a) async {
    // depois de fechar a cifra, volta para o cartão do álbum
    while (mounted) {
      final faixa = await _cartao(context, a);
      if (faixa == null || !mounted) return;
      await widget.onTrack(a.artist, faixa);
    }
  }

  Future<String?> _cartao(BuildContext context, RatedAlbum a) {
    return showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Fechar',
      barrierColor: Colors.black38,
      transitionDuration: const Duration(milliseconds: 250),
      pageBuilder: (ctx, _, __) => _AlbumCardDialog(album: a),
      transitionBuilder: (ctx, anim, _, child) {
        final t = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
        return BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 6 * t.value, sigmaY: 6 * t.value),
          child: FadeTransition(
            opacity: t,
            child: ScaleTransition(
                scale: Tween(begin: 0.92, end: 1.0).animate(t), child: child),
          ),
        );
      },
    );
  }
}

/// O álbum aberto na frente: capa, nota (dá para mudar) e faixas.
class _AlbumCardDialog extends StatefulWidget {
  final RatedAlbum album;
  const _AlbumCardDialog({required this.album});
  @override
  State<_AlbumCardDialog> createState() => _AlbumCardDialogState();
}

class _AlbumCardDialogState extends State<_AlbumCardDialog> {
  late double _nota = widget.album.rating;
  List<DzTrack>? _faixas;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    setState(() => _erro = null);
    var id = widget.album.albumId;
    final m0 = appState.albumRatings[widget.album.key];
    if (id == null || !(m0 is Map && m0['iv'] == 2)) {
      await completarCapas();
      final m = appState.albumRatings[widget.album.key];
      id = m is Map ? (m['i'] as num?)?.toInt() : null;
    }
    if (id == null) {
      if (mounted) setState(() => _erro = 'Não achei as faixas desse álbum.');
      return;
    }
    try {
      final f = await DeezerService.tracks(id);
      if (mounted) setState(() => _faixas = f);
    } catch (_) {
      if (mounted) {
        setState(() => _erro = 'Não consegui carregar as faixas. Toque para tentar de novo.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.album;
    final cs = Theme.of(context).colorScheme;
    final mq = MediaQuery.of(context);
    return SafeArea(
      child: Center(
        child: GestureDetector(
          // arrastar para baixo fecha
          onVerticalDragEnd: (d) {
            if ((d.primaryVelocity ?? 0) > 300) Navigator.pop(context);
          },
          child: Material(
            color: cs.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            elevation: 12,
            child: SizedBox(
              width: mq.size.width - 32,
              height: mq.size.height * 0.75,
              child: Column(children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(children: [
                    SizedBox(
                        width: 120,
                        child: Hero(
                            tag: 'alb-${a.key}',
                            child: albumCover(a.cover, radius: 12))),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(a.title,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: 18, fontWeight: FontWeight.bold)),
                            Text(a.artist,
                                style: TextStyle(color: Theme.of(context).hintColor)),
                            const SizedBox(height: 6),
                            StarRating(
                              value: _nota,
                              size: 26,
                              onChanged: (v) {
                                setState(() => _nota = v);
                                appState.setAlbumRating(a.key, a.title, a.artist, v);
                              },
                            ),
                            if (_nota == 0)
                              Text('Sem nota: sai dos Avaliados',
                                  style: TextStyle(fontSize: 11, color: cs.error)),
                          ]),
                    ),
                  ]),
                ),
                Divider(height: 1),
                Expanded(
                  child: _erro != null
                      ? ListTile(
                          leading: Icon(Icons.refresh),
                          title: Text(_erro!),
                          onTap: _carregar)
                      : _faixas == null
                          ? Center(
                              child: SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(strokeWidth: 2)))
                          : ListView(children: [
                              for (final t in _faixas!)
                                for (final nome in partesDaFaixa(t.title).length > 1
                                    ? partesDaFaixa(t.title)
                                    : [t.shortTitle])
                                ListTile(
                                  dense: true,
                                  leading: SizedBox(
                                      width: 24,
                                      child: Text('${t.number}',
                                          textAlign: TextAlign.center)),
                                  title: Text(limparTitulo(nome),
                                      style: TextStyle(
                                          color: cs.primary,
                                          fontWeight: FontWeight.w600)),
                                  trailing: Icon(Icons.chevron_right),
                                  onTap: () => Navigator.pop(context, nome),
                                ),
                            ]),
                ),
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text('Toque fora ou arraste para baixo para fechar',
                      style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor)),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Monta uma imagem com os álbuns de maior nota (até 9) e abre o
/// compartilhar do Android (WhatsApp etc.). Quem recebe vê sem ter o app.
Future<void> compartilharAvaliados(BuildContext context) async {
  final lista = ratedAlbums()
    ..sort((a, b) {
      final c = b.rating.compareTo(a.rating);
      return c != 0 ? c : b.ratedAt.compareTo(a.ratedAt);
    });
  if (lista.isEmpty) return;
  final media = lista.fold<double>(0, (s, a) => s + a.rating) / lista.length;
  final mostrar = lista.take(9).toList();
  final chave = GlobalKey();
  final nome = appState.profileName.trim();
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      contentPadding: const EdgeInsets.fromLTRB(12, 16, 12, 0),
      content: SingleChildScrollView(
        child: RepaintBoundary(
          key: chave,
          child: Container(
            width: 360,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF1D1B2E), Color(0xFF3B2A4A)],
              ),
            ),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Capotraste',
                      style: TextStyle(color: Colors.white70, fontSize: 12)),
                  Text(
                      nome.isEmpty
                          ? 'Meus álbuns avaliados'
                          : 'Álbuns avaliados de $nome',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  GridView.count(
                    crossAxisCount: 3,
                    shrinkWrap: true,
                    physics: NeverScrollableScrollPhysics(),
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 10,
                    childAspectRatio: 0.66,
                    children: [
                      for (final a in mostrar)
                        Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              albumCover(a.cover, radius: 6),
                              const SizedBox(height: 3),
                              Text(a.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600)),
                              Text(a.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      color: Colors.white70, fontSize: 10)),
                              StarsView(a.rating, size: 12),
                            ]),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                      '${lista.length} álbuns · média ${fmtNota(double.parse(media.toStringAsFixed(1)))} ★',
                      style: TextStyle(color: Colors.white70, fontSize: 12)),
                ]),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Cancelar')),
        FilledButton.icon(
          icon: Icon(Icons.send),
          label: Text('Enviar'),
          onPressed: () async {
            try {
              final ro = chave.currentContext?.findRenderObject();
              if (ro is! RenderRepaintBoundary) return;
              final img = await ro.toImage(pixelRatio: 3);
              final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
              if (bytes == null) return;
              final dir = await getTemporaryDirectory();
              final f = File('${dir.path}/albuns-avaliados.png');
              await f.writeAsBytes(bytes.buffer.asUint8List());
              await SharePlus.instance.share(ShareParams(
                files: [XFile(f.path, mimeType: 'image/png')],
                text: 'Meus álbuns avaliados no Capotraste',
                sharePositionOrigin: origemDoCompartilhar,
              ));
              if (ctx.mounted) Navigator.pop(ctx);
            } catch (e) {
              if (ctx.mounted) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(content: Text('Não consegui compartilhar: $e')));
              }
            }
          },
        ),
      ],
    ),
  );
}

// ───────────── álbum como playlist (carrossel da Início) ─────────────

/// Abre o álbum como uma playlist: só as faixas que têm cifra no Cifra
/// Club. As músicas entram só com nome e link (a cifra baixa ao abrir).
/// Abre o álbum favorito: a lista COMPLETA de faixas aparece na hora, e
/// cada faixa mostra uma rodinha enquanto procura a cifra. No fim, as que
/// têm cifra ficam normais e as que não têm ficam apagadas. Da segunda vez
/// já abre tudo pronto (guardado em 'fx').
Future<void> abrirAlbumComoPlaylist(BuildContext context, RatedAlbum a) async {
  await Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => AlbumFaixasScreen(album: a),
  ));
}

class AlbumFaixasScreen extends StatefulWidget {
  final RatedAlbum album;
  const AlbumFaixasScreen({super.key, required this.album});
  @override
  State<AlbumFaixasScreen> createState() => _AlbumFaixasScreenState();
}

class _AlbumFaixasScreenState extends State<AlbumFaixasScreen> {
  /// faixas na ordem do álbum
  List<String> _nomes = [];

  /// nome -> null (procurando), '' (sem cifra) ou endereço da cifra
  final Map<String, String?> _res = {};
  String? _status;
  bool _procurando = false;

  RatedAlbum get a => widget.album;

  @override
  void initState() {
    super.initState();
    final m = appState.albumRatings[a.key];
    final fx = m is Map && m['iv'] == 2 && m['fx'] is List ? m['fx'] as List : null;
    if (fx != null && fx.isNotEmpty) {
      // já procurou antes: abre pronto
      for (final e in fx) {
        if (e is! List || e.length < 2) continue;
        final nome = '${e[0]}', id = '${e[1]}';
        _nomes.add(nome);
        _res[nome] = id;
        if (id.isNotEmpty) appState.ensurePending(id, nome, a.artist);
      }
      return;
    }
    _procurar();
  }

  /// cifras achadas em versões antigas do app (aparecem na hora)
  Map<String, String> _antigas() {
    final m = appState.albumRatings[a.key];
    final out = <String, String>{};
    if (m is! Map) return out;
    for (final k in ['cf3', 'cf2', 'cf']) {
      if (m[k] is! List) continue;
      for (final id in m[k] as List) {
        final s = appState.songs['$id'];
        if (s != null) out.putIfAbsent(_semParenteses(s.title), () => s.id);
      }
    }
    return out;
  }

  Future<void> _procurar() async {
    setState(() {
      _procurando = true;
      _status = 'Carregando as faixas…';
    });
    final antigas = _antigas();
    try {
      await _cifrasDoAlbum(
        a,
        faixas: (nomes) {
          if (!mounted) return;
          setState(() {
            _nomes = nomes;
            for (final n in nomes) {
              _res[n] = antigas[_semParenteses(n)];
            }
            _status = 'Procurando as cifras…';
          });
        },
        achou: (nome, id) {
          if (mounted) setState(() => _res[nome] = id);
        },
        aviso: (t) {
          if (mounted) setState(() => _status = t);
        },
        parar: () => !mounted,
      );
      // o que não achou fica "sem cifra"
      for (final n in _nomes) {
        if (_res[n] == null) _res[n] = '';
      }
      final achadas = _res.values.where((v) => v != null && v.isNotEmpty).toList();
      final m = appState.albumRatings[a.key];
      if (m is Map && _nomes.isNotEmpty) {
        m['fx'] = [for (final n in _nomes) [n, _res[n] ?? '']];
        appState.setAlbumCifras(a.key, achadas.cast<String>());
      }
      _status = achadas.isEmpty && _nomes.isNotEmpty
          ? 'Nenhuma faixa desse álbum tem cifra no Cifra Club.'
          : null;
    } catch (e) {
      if (!mounted) return; // saiu da tela: para e procura de novo da próxima vez
      for (final n in _nomes) {
        if (_res[n] == null) _res[n] = '';
      }
      _status = 'Não consegui procurar as cifras ($e).';
    }
    if (mounted) {
      setState(() => _procurando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final w = MediaQuery.of(context).size.width;
    final size = (w * 0.55).clamp(140, 240).toDouble();
    final achadas = [
      for (final n in _nomes)
        if ((_res[n] ?? '').isNotEmpty) _res[n]!
    ];
    final capa = a.cover.isNotEmpty
        ? ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.network(a.cover,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (c, e, s) => SizedBox(
                    width: size,
                    height: size,
                    child: Icon(Icons.album, size: size * 0.5))),
          )
        : SizedBox(
            width: size, height: size, child: Icon(Icons.album, size: size * 0.5));
    final sub = _status ??
        (_nomes.isEmpty
            ? ''
            : '${achadas.length} de ${_nomes.length} faixas com cifra');
    return Scaffold(
      appBar: AppBar(
        title: Text(a.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (!_procurando)
            IconButton(
              tooltip: 'Procurar de novo',
              icon: Icon(Icons.refresh),
              onPressed: () {
                final m = appState.albumRatings[a.key];
                if (m is Map) m.remove('fx');
                _res.clear();
                _procurar();
              },
            ),
        ],
      ),
      body: ListView.builder(
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: _nomes.length + 1,
        itemBuilder: (context, i) {
          if (i == 0) {
            return CollectionHeader(
              cover: capa,
              title: a.title,
              subtitle: '${a.artist}${sub.isEmpty ? '' : ' · $sub'}',
              onShuffle: achadas.isEmpty
                  ? null
                  : () {
                      final id = appState.randomSongId(achadas);
                      if (id != null) openSong(context, id);
                    },
            );
          }
          final nome = _nomes[i - 1];
          final r = _res[nome];
          final tem = r != null && r.isNotEmpty;
          final apagada = r != null && r.isEmpty;
          return ListTile(
            enabled: !apagada,
            leading: SizedBox(
              width: 28,
              child: Center(
                child: Text('$i',
                    style: TextStyle(
                        color: apagada
                            ? cs.onSurface.withValues(alpha: 0.35)
                            : cs.onSurfaceVariant)),
              ),
            ),
            title: Text(nome,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: apagada ? cs.onSurface.withValues(alpha: 0.35) : null)),
            subtitle: apagada
                ? Text('sem cifra no Cifra Club',
                    style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurface.withValues(alpha: 0.35)))
                : null,
            trailing: r == null
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : tem
                    ? Icon(Icons.chevron_right, color: cs.onSurfaceVariant)
                    : null,
            onTap: tem ? () => openSong(context, r) : null,
          );
        },
      ),
    );
  }
}

/// Compara nomes de artista sem ligar para grafia: "Cassis", "K-Sis",
/// "K Sis" e "Kassis" contam como o mesmo (sem espaço/traço, k = c,
/// letras dobradas viram uma, y = i).
String _somDoNome(String s) {
  var t = normText(s).replaceAll(RegExp(r'[^a-z0-9]'), '');
  t = t.replaceAll('k', 'c').replaceAll('y', 'i').replaceAll('w', 'v');
  t = t.replaceAllMapped(RegExp(r'(.)\1+'), (m) => m[1]!);
  if (t.startsWith('banda')) t = t.substring(5);
  if (t.startsWith('the') && t.length > 5) t = t.substring(3);
  return t;
}

bool _mesmoArtista(String a, String b) {
  final x = _somDoNome(a), y = _somDoNome(b);
  if (x.isEmpty || y.isEmpty) return false;
  if (x == y) return true;
  // "Cassis" x "K-Sis": sem as vogais fica "cs" nos dois
  String esq(String t) => t
      .replaceAll(RegExp(r'[aeiou]'), '')
      .replaceAllMapped(RegExp(r'(.)\1+'), (m) => m[1]!);
  final ex = esq(x), ey = esq(y);
  return ex.length >= 2 && ex == ey && (x.length - y.length).abs() <= 2;
}

String _semParenteses(String s) =>
    normText(s.replaceAll(RegExp(r'\s*[\(\[].*?[\)\]]'), '').replaceAll(RegExp(r'\s+-\s+.*$'), ''));

Future<List<String>> _cifrasDoAlbum(
  RatedAlbum a, {
  required void Function(List<String> nomes) faixas,
  required void Function(String nome, String id) achou,
  required void Function(String texto) aviso,
  bool Function()? parar,
}) async {
  bool chega() => parar?.call() ?? false;
  // faixas do álbum (Deezer)
  var id = a.albumId;
  final m0 = appState.albumRatings[a.key];
  if (id == null || !(m0 is Map && m0['iv'] == 2)) {
    // confere SÓ este álbum (não espera a conferência de todos)
    try {
      final best = await _acharNaDiscografia(a.artist, a.title);
      if (best != null) {
        appState.setAlbumInfo(a.key, best.cover, best.id);
        id = best.id;
      }
    } catch (_) {}
    if (id == null) {
      final m = appState.albumRatings[a.key];
      id = m is Map ? (m['i'] as num?)?.toInt() : null;
    }
  }
  if (id == null) throw Exception('álbum não encontrado no Deezer');
  final dz = await DeezerService.tracks(id);
  // nomes que o álbum precisa (faixa dupla vira duas) — já mostra na tela
  final nomes = <String>[];
  for (final f in dz) {
    final partes = partesDaFaixa(f.title);
    for (final n in partes.length > 1 ? partes : [f.shortTitle]) {
      if (!nomes.contains(n)) nomes.add(n);
    }
  }
  faixas(nomes);

  // endereço do artista no Cifra Club. Nem sempre é o nome "limpo"
  // (ex.: a banda Cassis pode estar como /banda-cassis/): se você já abriu
  // cifras desse artista, usa o endereço delas.
  final contagem = <String, int>{};
  for (final s in appState.songs.values) {
    if (!_mesmoArtista(s.artist, a.artist) &&
        !_mesmoArtista(CifraService.artistFromPath(s.id), a.artist)) {
      continue;
    }
    final sl = s.id.split('/').where((e) => e.isNotEmpty).firstOrNull;
    if (sl != null) contagem[sl] = (contagem[sl] ?? 0) + 1;
  }
  final slugs = contagem.keys.toList()
    ..sort((x, y) => contagem[y]!.compareTo(contagem[x]!));
  final slug = slugs.firstOrNull ?? CifraService.slugify(a.artist);

  // 1) cifras que você já tem no celular desse artista (na hora, sem internet)
  final jaTem = <String, List<String>>{};
  for (final s in appState.songs.values) {
    if (_mesmoArtista(s.artist, a.artist) || s.id.startsWith('/$slug/')) {
      (jaTem[_semParenteses(s.title)] ??= []).add(s.id);
    }
  }

  // músicas do artista no Cifra Club (guardadas, ou busca agora)
  var lista = <(String, String)>[]; // (título, link)
  final c = appState.artistCache[slug];
  if (c is Map && c['hits'] is List) {
    for (final e in c['hits'] as List) {
      final l = e as List;
      lista.add((CifraService.titleFor(l[0] as String, l[1] as String), l[1] as String));
    }
  }
  var atualizou = false;
  Future<void> baixarLista() async {
    atualizou = true;
    aviso('Procurando as cifras… (lista do artista)');
    final r = await CifraService.searchArtist(a.artist,
        slug: slugs.isNotEmpty ? slug : null);
    if (r.$2.isNotEmpty) {
      appState.cacheArtist(r.$3, r.$1, r.$2.map((h) => [h.title, h.path]).toList());
      lista = [for (final h in r.$2) (h.title, h.path)];
    }
  }
  if (lista.isEmpty) {
    try {
      await baixarLista();
    } catch (_) {}
  }

  // nome -> todas as versões com esse nome (ex.: "Blood, Sex and Booze"
  // e "Blood Sex and Booze" são duas páginas; uma pode não ter cifra)
  var porTitulo = <String, List<String>>{};
  void montar() {
    porTitulo = {};
    for (final (t, p) in lista) {
      (porTitulo[_semParenteses(t)] ??= []).add(p);
    }
  }
  montar();
  // junta o que já está no celular
  jaTem.forEach((k, v) {
    for (final p in v) {
      final l = porTitulo[k] ??= [];
      if (!l.contains(p)) l.insert(0, p);
    }
  });

  bool falta(String n) => !porTitulo.containsKey(_semParenteses(n));

  // a lista guardada do artista pode estar incompleta (só as mais
  // acessadas): faltou alguma? baixa a lista completa uma vez
  if (chega()) throw Exception('parou');
  if (!atualizou && nomes.any(falta)) {
    try {
      await baixarLista();
      montar();
    } catch (_) {}
  }

  // ainda faltou? procura cada uma pelo nome (devagar, para o Cifra Club
  // não bloquear), como a aba Álbuns faz ao tocar na faixa
  var buscas = 0;
  for (final n in nomes.where(falta).toList()) {
    if (buscas >= 8 || chega()) break;
    buscas++;
    aviso('Procurando as cifras… ("$n")');
    try {
      final hits = await CifraService.searchSongs('${a.artist} $n');
      for (final h in hits) {
        final doArtista = h.path.startsWith('/$slug/') ||
            _mesmoArtista(h.artist, a.artist) ||
            _mesmoArtista(CifraService.artistFromPath(h.path), a.artist);
        if (doArtista && _semParenteses(h.title) == _semParenteses(n)) {
          (porTitulo[_semParenteses(n)] ??= []).add(h.path);
        }
      }
    } catch (_) {}
    await Future.delayed(const Duration(seconds: 2));
  }

  final ids = <String>[];
  for (final nome in nomes) {
    if (chega()) throw Exception('parou');
    final versoes = porTitulo[_semParenteses(nome)];
    if (versoes == null || versoes.isEmpty) continue;
    final p = versoes.length == 1
        ? versoes.first
        : await escolherVersaoComCifra(versoes, a.artist);
    if (p == null || ids.contains(p)) continue;
    appState.ensurePending(p, nome, a.artist);
    ids.add(p);
    achou(nome, p);
  }
  return ids;
}
