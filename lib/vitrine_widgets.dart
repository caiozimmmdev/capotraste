import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'estantes.dart';
import 'screens.dart';
import 'song_cover.dart';
import 'song_menu.dart';
import 'state.dart';
import 'style_catalog.dart';
import 'vitrine.dart';

/// As sugestões do dia, no topo da Início (ver vitrine.dart).
class VitrineDoDia extends StatelessWidget {
  // sem const de propósito: precisa reconstruir quando chega uma foto nova
  // ignore: prefer_const_constructors_in_immutables
  VitrineDoDia({super.key});

  @override
  Widget build(BuildContext context) {
    final v = vitrineDeHoje();
    if (v == null) {
      // backup acabou de ser importado: monta de novo
      Future.microtask(atualizarVitrine);
      return const SizedBox.shrink();
    }
    Future.microtask(() {
      for (final s in v.posters) {
        appState.ensureArtistImage(s.artist);
      }
    });
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (v.posters.isNotEmpty)
        _Fileira([for (final s in v.posters) _Poster(s, key: ValueKey(s.path))]),
      if (v.fazTempo.isNotEmpty) ...[
        const _Titulo('Faz tempo que você não toca'),
        _Fileira([
          for (final s in v.fazTempo)
            _Cartao(s, mostrarMotivo: true, key: ValueKey(s.path))
        ]),
      ],
      if (v.foraDoObvio.isNotEmpty) ...[
        const _Titulo('Fora do óbvio'),
        _Fileira([
          for (final s in v.foraDoObvio) _Cartao(s, key: ValueKey(s.path))
        ]),
      ],
      const _Titulo('Estantes da semana'),
      _Fileira([
        for (final e in estantesDaSemana(DateTime.now())) _CartaoEstante(e)
      ]),
    ]);
  }
}

class _Titulo extends StatelessWidget {
  final String texto;
  const _Titulo(this.texto);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 12),
        child: Text(texto,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
      );
}

/// Fileira que rola para o lado e tem a altura do cartão mais alto.
class _Fileira extends StatelessWidget {
  final List<Widget> filhos;
  const _Fileira(this.filhos);
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var i = 0; i < filhos.length; i++) ...[
            if (i > 0) const SizedBox(width: 14),
            filhos[i],
          ],
        ]),
      );
}

class _Poster extends StatelessWidget {
  final Sugestao s;
  const _Poster(this.s, {super.key});

  @override
  Widget build(BuildContext context) {
    // uns 70% da tela, para o próximo aparecer na beirada
    final w = (MediaQuery.of(context).size.width * 0.7).clamp(220.0, 320.0);
    final h = w * 1.41;
    final foto = appState.artistFile(s.artist);
    final cores = styleFromKeys('note', null, s.artist).colors;
    return SizedBox(
      width: w,
      height: h,
      child: Material(
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        color: cores.first,
        child: Stack(fit: StackFit.expand, children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                  colors: cores,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight),
            ),
          ),
          if (foto != null)
            Image.file(foto,
                fit: BoxFit.cover,
                cacheHeight: (h * 2.5).round(),
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => const SizedBox.shrink()),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0.42, 0.84],
                colors: [Colors.transparent, Color(0xDB000000)],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 56, 18, 18),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Flexible(
                  child: Text(s.artist,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.barlowCondensed(
                          color: Colors.white,
                          fontSize: 34,
                          height: 1.02,
                          fontWeight: FontWeight.w700)),
                ),
                const SizedBox(height: 6),
                Text(s.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        height: 1.25,
                        fontWeight: FontWeight.w500)),
                const SizedBox(height: 4),
                Text(s.motivo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Color(0xFFFFC9A8), fontSize: 13)),
              ],
            ),
          ),
          Positioned.fill(
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: () => abrirMusica(context, s.path, s.title, s.artist),
                onLongPress: () => opcoesDaSugestao(context, s),
              ),
            ),
          ),
          Positioned(
            top: 6,
            right: 6,
            child: IconButton(
              tooltip: 'Opções',
              style: IconButton.styleFrom(backgroundColor: Colors.black45),
              icon: const Icon(Icons.more_vert, color: Colors.white),
              onPressed: () => opcoesDaSugestao(context, s),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Capa do álbum com o nome embaixo ("Faz tempo" e "Fora do óbvio").
class _Cartao extends StatelessWidget {
  final Sugestao s;
  final bool mostrarMotivo;
  const _Cartao(this.s, {super.key, this.mostrarMotivo = false});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const w = 136.0;
    return SizedBox(
      width: w,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => abrirMusica(context, s.path, s.title, s.artist),
        onLongPress: () => opcoesDaSugestao(context, s),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Stack(children: [
            SongCover(s.path, s.title, s.artist,
                size: w, grande: true, raio: 10),
            Positioned(
              top: 0,
              right: 0,
              child: IconButton(
                tooltip: 'Opções',
                padding: EdgeInsets.zero,
                icon: const CircleAvatar(
                  radius: 14,
                  backgroundColor: Colors.black45,
                  child: Icon(Icons.more_vert, size: 18, color: Colors.white),
                ),
                onPressed: () => opcoesDaSugestao(context, s),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          Text(s.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 15, height: 1.25, fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text(s.artist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
          if (mostrarMotivo)
            Text(s.motivo,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: cs.primary)),
        ]),
      ),
    );
  }
}

class _CartaoEstante extends StatelessWidget {
  final Estante e;
  const _CartaoEstante(this.e);

  void _abrir(BuildContext context) {
    for (final (t, a, p) in e.musicas) {
      appState.ensurePending(p, t, a);
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PlaylistScreen(
            title: e.nome,
            idsGetter: () => [for (final (_, _, p) in e.musicas) p]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 136,
        height: 188,
        child: Material(
          color: e.cor,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _abrir(context),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(e.sigla,
                        style: GoogleFonts.barlowCondensed(
                            color: Colors.white,
                            fontSize: 72,
                            height: 1,
                            letterSpacing: -2,
                            fontWeight: FontWeight.w700)),
                  ),
                  Text(e.nome,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          height: 1.2,
                          fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ),
        ),
      );
}

/// Os três pontinhos: ensina o app sobre a música sugerida.
Future<void> opcoesDaSugestao(BuildContext context, Sugestao s) async {
  final aviso = ScaffoldMessenger.of(context);
  final marca = await showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            title: Text(s.title,
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            subtitle: Text(s.artist),
          ),
          for (final (id, nome, explica) in marcasDaVitrine) ...[
            const Divider(height: 1),
            ListTile(
              title: Text(nome),
              subtitle: Text(explica),
              onTap: () => Navigator.pop(ctx, id),
            ),
          ],
          const SizedBox(height: 8),
        ]),
      ),
    ),
  );
  if (marca == null) return;
  final antes = appState.vitrine;
  marcarNaVitrine(s, marca);
  final nome = marcasDaVitrine.firstWhere((m) => m.$1 == marca).$2;
  aviso
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      duration: const Duration(seconds: 5),
      content: Text('"${s.title}": $nome'),
      action: SnackBarAction(
          label: 'Desfazer', onPressed: () => desfazerMarca(s, antes)),
    ));
}

/// Configurações > Músicas fora das sugestões: ver e devolver.
class MarcadasScreen extends StatelessWidget {
  const MarcadasScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Fora das sugestões')),
      body: ListenableBuilder(
        listenable: appState,
        builder: (context, _) {
          final l = appState.marcas.entries.toList()
            ..sort((a, b) => ((b.value['em'] as num?) ?? 0)
                .compareTo((a.value['em'] as num?) ?? 0));
          if (l.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Nada por aqui. Quando você marcar uma música nos três '
                  'pontinhos da Início, ela aparece nesta lista.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          return ListView(children: [
            for (final e in l)
              ListTile(
                title: Text('${e.value['t']}'),
                subtitle: Text('${e.value['a']} · '
                    '${marcasDaVitrine.where((m) => m.$1 == e.value['m']).map((m) => m.$2).firstOrNull ?? ''}'),
                trailing: TextButton(
                  onPressed: () => appState.desmarcarMusica(e.key),
                  child: const Text('Devolver'),
                ),
              ),
          ]);
        },
      ),
    );
  }
}
