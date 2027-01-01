import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'app_theme.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'cifra_service.dart';
import 'marca_zimmmdev.dart';
import 'meu_tom.dart';
import 'models.dart';
import 'screens.dart';
import 'state.dart';
import 'vitrine.dart' show tempoParaContar;

/// Cor de um acorde: escala de cores de Newton (Dó vermelho, Ré laranja,
/// Mi amarelo, Fá verde, Sol azul, Lá índigo, Si violeta). Sustenidos e
/// bemóis ficam num tom intermediário; acordes menores são mais claros.
const _noteHues = [0.0, 12.0, 25.0, 37.0, 48.0, 140.0, 180.0, 220.0, 232.0, 245.0, 260.0, 275.0];

Color _chordHue(String chord, {required bool dark, bool text = false}) {
  final m = RegExp(r'^([A-G])([#b♯♭]?)(.*)$').firstMatch(chord.trim());
  if (m == null) return dark ? Colors.orangeAccent : const Color(0xFFD84315);
  const roots = {'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11};
  var pc = roots[m.group(1)]!;
  final acc = m.group(2);
  if (acc == '#' || acc == '♯') pc++;
  if (acc == 'b' || acc == '♭') pc--;
  pc = ((pc % 12) + 12) % 12;
  final minor = RegExp(r'^(m(?!aj)|min|dim)').hasMatch(m.group(3) ?? '');
  final l = text ? (dark ? 0.68 : 0.32) : (minor ? 0.50 : 0.38);
  return HSLColor.fromAHSL(1, _noteHues[pc], text ? 0.85 : 0.75, l).toColor();
}

/// Texto legível sobre o bloco colorido (branco, ou escuro se o bloco for claro).
Color _onBlock(Color c) => c.computeLuminance() > 0.35 ? Colors.black87 : Colors.white;

bool _isChordOnly(Line l) =>
    !l.tab &&
        l.segs.any((s) => s.chord) &&
        l.segs.every((s) => s.chord || s.t.trim().isEmpty);

bool _isPlainLyric(Line l) =>
    !l.tab &&
        !l.segs.any((s) => s.chord) &&
        l.segs.any((s) => s.t.trim().isNotEmpty);

/// Modo letra: sem tablatura e sem acordes, linhas em branco repetidas viram uma.
List<String> _lyricLines(List<Line> all) {
  final out = <String>[];
  for (final l in all) {
    if (l.tab || _isChordOnly(l)) continue;
    final t = l.segs
        .where((s) => !s.chord)
        .map((s) => s.t)
        .join()
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (t.isEmpty) {
      if (out.isNotEmpty && out.last.isNotEmpty) out.add('');
    } else {
      out.add(t);
    }
  }
  while (out.isNotEmpty && out.last.isEmpty) {
    out.removeLast();
  }
  return out;
}

class SongScreen extends StatefulWidget {
  final String id;
  const SongScreen(this.id, {super.key});
  @override
  State<SongScreen> createState() => _SongScreenState();
}

class _SongScreenState extends State<SongScreen> {
  final _sc = ScrollController();
  Timer? _timer;
  int _transpose = 0;
  double _font = 15;
  double _lyricFont = 20;
  bool _wakeOn = false;
  double _speed = 1.0;
  bool _scrolling = false;
  bool _stage = false;
  bool _loadingVersion = false;

  // Modo letra e cor dos acordes valem só nesta abertura: começam pelo
  // padrão das Configurações e voltam a ele na próxima cifra.
  bool _lyr = appState.lyricsMode;
  int _chordStyle = appState.chordStyle;

  // Músicas importadas de uma lista ficam "pendentes" (sem cifra baixada).
  // Ao abrir, a cifra é baixada na hora.
  bool _downloading = false;
  String? _dlError;

  static bool _isPending(Song s) =>
      s.versions.isEmpty || s.versions.every((v) => v.lines == null);

  Timer? _contaTocada;

  /// Conta como tocada só depois de um tempinho com a cifra na tela
  /// (abrir para dar uma olhada não vale).
  void _comecarAContar() {
    var segundos = 0;
    _contaTocada = Timer.periodic(const Duration(seconds: 1), (t) {
      final s = appState.songs[widget.id];
      if (s == null || _isPending(s)) return; // ainda baixando
      final estado = WidgetsBinding.instance.lifecycleState;
      if (estado != null && estado != AppLifecycleState.resumed) return;
      if (++segundos < tempoParaContar.inSeconds) return;
      t.cancel();
      appState.marcarTocada(widget.id);
    });
  }

  @override
  void initState() {
    super.initState();
    _comecarAContar();
    final s = appState.songs[widget.id];
    if (s != null && _isPending(s)) {
      _downloading = true; // sem setState: a tela ainda não foi desenhada
      _download();
    }
  }

  Future<void> _download() async {
    final s = appState.songs[widget.id];
    if (s == null) return;
    if (mounted && !_downloading) {
      setState(() {
        _downloading = true;
        _dlError = null;
      });
    }
    try {
      final full = await CifraService.fetchSong(s.id, fallbackArtist: s.artist);
      // mantém o nome que já aparecia nas playlists
      if (s.title.trim().isNotEmpty) full.title = s.title;
      if (s.artist.trim().isNotEmpty) full.artist = s.artist;
      await appState.updateSong(full);
      _dlError = null;
    } catch (e) {
      _dlError = '$e';
    }
    if (mounted) setState(() => _downloading = false);
  }

  Widget _pendingView(BuildContext context, Song song) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(song.title, overflow: TextOverflow.ellipsis),
          Text(song.artist,
              style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
        ]),
      ),
      bottomNavigationBar: SafeArea(
        child: Align(
          alignment: Alignment.centerRight,
          heightFactor: 1,
          child: Padding(
            padding: const EdgeInsets.only(right: 14, bottom: 6),
            child: ZDoCanto(),
          ),
        ),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: _downloading
              ? Column(mainAxisSize: MainAxisSize.min, children: [
            CircularProgressIndicator(color: cs.primary),
            const SizedBox(height: 16),
            Text('Baixando a cifra do Cifra Club...',
                textAlign: TextAlign.center,
                style: TextStyle(color: cs.onSurface)),
          ])
              : Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.cloud_off, size: 48, color: cs.error),
            const SizedBox(height: 12),
            Text('Não consegui baixar esta cifra.',
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: cs.onSurface, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(_dlError ?? '',
                textAlign: TextAlign.center,
                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _download,
              icon: Icon(Icons.refresh),
              label: Text('Tentar de novo'),
            ),
          ]),
        ),
      ),
    );
  }

  // Ajuste à largura: reduz a fonte só o necessário para nenhuma linha
  // ficar cortada (monoespaçada: acordes e letra continuam alinhados).
  bool _fit = true;
  double _effFs = 15; // tamanho realmente usado na tela
  final Map<int, Offset> _ptrs = {};
  double? _pinchStart;
  double _pinchBase = 15;

  int _lineChars(Line l) {
    final b = StringBuffer();
    for (final s in l.segs) {
      b.write(s.chord ? transposeChord(s.t, _transpose) : s.t);
    }
    return b.toString().trimRight().length;
  }

  /// Aplica um tamanho de letra "efetivo" ao modo atual.
  void _setEff(double f) {
    final k = _stage ? 1.35 : 1.0;
    if (_lyr) {
      _lyricFont = (f / k).clamp(10.0, 48.0);
    } else {
      _font = f / k;
      _fit = false;
    }
  }

  double _pinchDist() {
    final v = _ptrs.values.take(2).toList();
    return (v[0] - v[1]).distance;
  }

  @override
  void dispose() {
    if (_wakeOn) WakelockPlus.disable().catchError((_) {});
    _timer?.cancel();
    _contaTocada?.cancel();
    _sc.dispose();
    super.dispose();
  }

  void _toggleScroll() {
    setState(() => _scrolling = !_scrolling);
    _timer?.cancel();
    if (_scrolling) {
      _timer = Timer.periodic(const Duration(milliseconds: 50), (_) {
        if (!_sc.hasClients) return;
        final max = _sc.position.maxScrollExtent;
        final next = _sc.offset + _speed * 0.6;
        if (next >= max) {
          _sc.jumpTo(max);
          _timer?.cancel();
          setState(() => _scrolling = false);
        } else {
          _sc.jumpTo(next);
        }
      });
    }
  }

  void _msg(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          content: Text(t), duration: const Duration(milliseconds: 2200)));
  }

  String _versionSub(SongVersion v) {
    final h = v.hasChords;
    if (h == null) return 'Toque para baixar';
    return h ? 'Com cifra' : 'Sem cifra (só texto ou tablatura)';
  }

  Future<void> _versions(Song song) async {
    // sem lista de versões ainda: busca automaticamente
    if (song.versions.length <= 1) {
      await _refreshVersions(song);
      if (!mounted || song.versions.length <= 1) return;
    }
    final pick = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints:
          BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.8),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('Versões desta música',
                    style:
                    TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              ),
            ),
            Flexible(
              child: ListView(shrinkWrap: true, children: [
                for (var k = 0; k < song.versions.length; k++)
                  ListTile(
                    leading: Icon(k == song.current
                        ? Icons.check_circle
                        : Icons.circle_outlined),
                    title: Text(song.versions[k].label),
                    subtitle: Text(_versionSub(song.versions[k])),
                    trailing: song.versions[k].lines == null
                        ? const Icon(Icons.cloud_download_outlined)
                        : null,
                    onTap: () => Navigator.pop(ctx, k),
                  ),
              ]),
            ),
          ]),
        ),
      ),
    );
    if (pick == null || !mounted) return;

    if (pick == song.current) return;

    final v = song.versions[pick];
    if (v.lines == null) {
      setState(() => _loadingVersion = true);
      try {
        final r = await CifraService.fetchVersion(v.path);
        v.lines = r.$1;
        if (r.$2 != null && r.$2!.isNotEmpty) v.label = r.$2!;
      } catch (e) {
        _msg('Não consegui baixar essa versão: $e');
        if (mounted) setState(() => _loadingVersion = false);
        return;
      }
      if (mounted) setState(() => _loadingVersion = false);
    }
    song.current = pick;
    _transpose = 0;
    if (_sc.hasClients) _sc.jumpTo(0);
    await appState.updateSong(song);
    if (v.hasChords == false) {
      _msg('Essa versão também não tem acordes. Veja outra.');
    }
  }

  Future<void> _refreshVersions(Song song) async {
    setState(() => _loadingVersion = true);
    try {
      final currentPath = song.versions[song.current].path;
      final found = await CifraService.fetchVersionList(song.id);
      final existing = {for (final v in song.versions) v.path: v};
      final merged = [for (final v in found) existing[v.path] ?? v];
      song.versions
        ..clear()
        ..addAll(merged);
      final idx = song.versions.indexWhere((v) => v.path == currentPath);
      song.current = idx < 0 ? 0 : idx;
      await appState.updateSong(song);
      if (song.versions.length <= 1) {
        _msg('Só encontrei uma versão desta música no site');
      }
    } catch (e) {
      _msg('Não consegui buscar as versões: $e');
    } finally {
      if (mounted) setState(() => _loadingVersion = false);
    }
  }

  /// Link da versão aberta (o "Meu tom" é guardado por versão).
  String _versaoAberta(Song song) =>
      song.versions[song.current.clamp(0, song.versions.length - 1)].path;

  /// Toque no "Meu tom": sem tom salvo, salva o que está na tela; com tom
  /// salvo, vai para ele (e, se já estiver nele, volta ao original).
  void _tocarMeuTom(String versao) {
    final salvo = appState.meusTons[versao];
    if (salvo != null) {
      setState(() => _transpose = _transpose == salvo ? 0 : salvo);
    } else if (_transpose == 0) {
      _msg('Ajuste o tom no - ou no + e toque em Salvar tom.');
    } else {
      _salvarMeuTom(versao);
    }
  }

  void _salvarMeuTom(String versao) {
    appState.setMeuTom(versao, _transpose);
    _msg('Meu tom salvo: ${nomeDoTom(_transpose)}. '
        'Segure o botão para trocar ou apagar.');
  }

  /// Segurar o "Meu tom": trocar pelo tom da tela ou apagar.
  Future<void> _opcoesMeuTom(String versao) async {
    final salvo = appState.meusTons[versao];
    if (salvo == null) return _tocarMeuTom(versao);
    final escolha = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            title: Text('Meu tom: ${nomeDoTom(salvo)}',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ),
          if (_transpose != 0 && _transpose != salvo)
            ListTile(
              leading: Icon(Icons.star),
              title: Text('Trocar pelo tom de agora (${nomeDoTom(_transpose)})'),
              onTap: () => Navigator.pop(ctx, 'trocar'),
            )
          else
            ListTile(
              leading: Icon(Icons.info_outline),
              title: Text('Para trocar, ajuste o tom no - ou no + '
                  'e segure o botão de novo'),
            ),
          ListTile(
            leading: Icon(Icons.delete_outline),
            title: Text('Apagar meu tom'),
            onTap: () => Navigator.pop(ctx, 'apagar'),
          ),
        ]),
      ),
    );
    if (escolha == null || !mounted) return;
    if (escolha == 'trocar') {
      _salvarMeuTom(versao);
    } else {
      appState.setMeuTom(versao, null);
      _msg('Meu tom apagado');
    }
  }

  Widget _line(Line l, TextStyle base, Color chordColor, bool dark) {
    final style = _chordStyle;
    final spans = <InlineSpan>[];
    var carry = 0; // mantém alinhamento quando o acorde muda de tamanho
    for (final s in l.segs) {
      var t = s.t;
      if (s.chord) {
        final n = transposeChord(t, _transpose);
        carry += n.length - t.length;
        final hue = _chordHue(n, dark: dark);
        TextStyle st;
        if (style == 1) {
          st = base.copyWith(
            color: _onBlock(hue),
            fontWeight: FontWeight.bold,
            background: Paint()..color = hue.withValues(alpha: 0.92),
          );
        } else {
          st = base.copyWith(color: chordColor, fontWeight: FontWeight.bold);
        }
        spans.add(TextSpan(text: n, style: st));
      } else {
        if (carry > 0) {
          var k = 0;
          while (k < carry && k < t.length && t[k] == ' ') {
            k++;
          }
          t = t.substring(k);
        } else if (carry < 0) {
          t = ' ' * (-carry) + t;
        }
        carry = 0;
        spans.add(TextSpan(text: t, style: base));
      }
    }
    if (spans.isEmpty) spans.add(TextSpan(text: ' ', style: base));
    return Text.rich(TextSpan(children: spans));
  }

  Widget _lyricsView(List<Line> all, double fs, Color color) {
    final ls = _lyricLines(all);
    if (ls.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 24),
        child: Text('Esta cifra não tem letra para mostrar',
            style: TextStyle(color: color, fontSize: fs * 0.8)),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final t in ls)
          if (t.isEmpty)
            SizedBox(height: fs * 0.9)
          else if (t.startsWith('[') && t.endsWith(']'))
            Padding(
              padding: EdgeInsets.only(top: fs * 0.3, bottom: fs * 0.15),
              child: Text(t,
                  style: TextStyle(
                      color: color,
                      fontSize: fs * 0.85,
                      fontWeight: FontWeight.w800,
                      height: 1.3)),
            )
          else
            Text(t, style: TextStyle(color: color, fontSize: fs, height: 1.35)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // tema das cifras (Configurações): acompanhar o app, claro ou escuro
    final ct = appState.cifraTheme;
    if (ct == 0) return _build(context);
    final t = temaDoApp(ct == 1 ? Brightness.light : Brightness.dark);
    return Theme(
      data: t,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: barrasDoSistema(t),
        child: Builder(builder: _build),
      ),
    );
  }

  Widget _build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final song = appState.songs[widget.id];
        if (song == null) {
          return const Scaffold(body: Center(child: Text('Música removida')));
        }
        if (_isPending(song)) return _pendingView(context, song);
        final fav = appState.favs.contains(song.id);
        final versao = _versaoAberta(song);
        final meuTom = appState.meusTons[versao];
        final theme = Theme.of(context);
        final cs = theme.colorScheme;
        final isDark = theme.brightness == Brightness.dark;
        // todas as cores seguem o tema escolhido (inclusive no modo palco)
        final lyr = _lyr;
        final hc = lyr && appState.highContrast;
        final wake = lyr && appState.keepAwake;
        if (wake != _wakeOn) {
          _wakeOn = wake;
          (wake ? WakelockPlus.enable() : WakelockPlus.disable())
              .catchError((_) {});
        }
        final bg = (_stage || hc)
            ? (isDark ? Colors.black : Colors.white)
            : theme.scaffoldBackgroundColor;
        final textColor = hc
            ? (isDark ? Colors.white : Colors.black)
            : _stage
            ? (isDark ? Colors.white : Colors.black87)
            : cs.onSurface;
        final chordColor = _stage
            ? (isDark ? Colors.amber : const Color(0xFFBF360C))
            : (isDark ? Colors.orangeAccent : const Color(0xFFD84315));
        final lines =
        song.lines.where((l) => !l.tab || appState.showTabs).toList();
        final noChords = !linesHaveChords(song.lines);
        final maxChars =
        lyr ? 0 : lines.fold<int>(0, (m, l) => max(m, _lineChars(l)));

        final scroll = LayoutBuilder(builder: (ctx, box) {
          final userFs = (lyr ? _lyricFont : _font) * (_stage ? 1.35 : 1.0);
          final avail = box.maxWidth - 24; // margens laterais
          final fitFs = maxChars == 0 ? userFs : avail / (maxChars * 0.62);
          final fs = (_fit && !lyr) ? min(userFs, fitFs).clamp(8.0, 60.0) : userFs;
          _effFs = fs;
          final base = TextStyle(
            fontFamily: 'monospace',
            fontSize: fs,
            height: 1.25,
            color: textColor,
          );
          final items = <Widget>[];
          if (!lyr) {
            for (var i = 0; i < lines.length; i++) {
              final l = lines[i];
              items.add(_line(l, base, chordColor, isDark));
            }
          }
          // gesto de pinça (dois dedos) para aumentar ou diminuir a letra
          return Listener(
            onPointerDown: (e) {
              _ptrs[e.pointer] = e.position;
              if (_ptrs.length == 2) {
                _pinchStart = _pinchDist();
                _pinchBase = _effFs;
              }
            },
            onPointerMove: (e) {
              if (!_ptrs.containsKey(e.pointer)) return;
              _ptrs[e.pointer] = e.position;
              final st = _pinchStart;
              if (_ptrs.length >= 2 && st != null && st > 20) {
                final f = (_pinchBase * _pinchDist() / st).clamp(8.0, 48.0);
                if ((f - _effFs).abs() > 0.25) {
                  setState(() => _setEff(f));
                }
              }
            },
            onPointerUp: (e) {
              _ptrs.remove(e.pointer);
              if (_ptrs.length < 2) _pinchStart = null;
            },
            onPointerCancel: (e) {
              _ptrs.remove(e.pointer);
              if (_ptrs.length < 2) _pinchStart = null;
            },
            child: SingleChildScrollView(
              controller: _sc,
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
              child: lyr
                  ? _lyricsView(song.lines, fs, textColor)
                  : SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: items,
                ),
              ),
            ),
          );
        });

        if (_stage) {
          return Scaffold(
            backgroundColor: bg,
            body: SafeArea(
              child: Stack(children: [
                // faixa livre embaixo para o Z não ficar sobre a letra
                Positioned.fill(bottom: 22, child: scroll),
                Positioned(
                  right: 4,
                  top: 4,
                  child: Row(children: [
                    IconButton(
                      icon: Icon(_scrolling ? Icons.pause : Icons.play_arrow,
                          color: textColor),
                      onPressed: _toggleScroll,
                    ),
                    IconButton(
                      icon: Icon(Icons.close, color: textColor),
                      onPressed: () => setState(() => _stage = false),
                    ),
                  ]),
                ),
                Positioned(
                  right: 12,
                  bottom: 6,
                  child: ZDoCanto(cor: textColor),
                ),
              ]),
            ),
          );
        }

        final body = Column(children: [
          if (_loadingVersion) const LinearProgressIndicator(),
          if (noChords && !lyr && !_loadingVersion)
            Material(
              color: Colors.amber.withValues(alpha: 0.15),
              child: ListTile(
                dense: true,
                leading: const Icon(Icons.info_outline, color: Colors.amber),
                title: const Text('Esta versão não tem acordes'),
                subtitle: const Text('Veja as outras versões desta música'),
                trailing: FilledButton.tonal(
                  onPressed: () => _versions(song),
                  child: const Text('Versões'),
                ),
              ),
            ),
          Expanded(child: scroll),
        ]);

        return Scaffold(
          backgroundColor: hc ? bg : null,
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(song.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 17)),
                Text(song.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).hintColor)),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Versões da cifra',
                icon: Badge(
                  isLabelVisible: song.versions.length > 1,
                  label: Text('${song.versions.length}'),
                  child: const Icon(Icons.layers),
                ),
                onPressed: _loadingVersion ? null : () => _versions(song),
              ),
              IconButton(
                tooltip: 'Favoritar',
                icon: Icon(fav ? Icons.favorite : Icons.favorite_border,
                    color: fav ? Colors.redAccent : null),
                onPressed: () {
                  appState.toggleFav(song.id);
                  _msg(fav ? 'Removida dos favoritos' : 'Adicionada aos favoritos');
                },
              ),
              IconButton(
                tooltip: 'Adicionar a uma playlist',
                icon: const Icon(Icons.playlist_add),
                onPressed: () => pickPlaylistAndAdd(context, song.id),
              ),
              PopupMenuButton<String>(
                tooltip: 'Visual da cifra',
                icon: const Icon(Icons.tune),
                onSelected: (v) {
                  if (v == 'lyrics') {
                    setState(() => _lyr = !_lyr);
                  } else {
                    setState(() => _chordStyle = int.parse(v.substring(1)));
                  }
                },
                itemBuilder: (_) => [
                  CheckedPopupMenuItem(
                      value: 'lyrics',
                      checked: _lyr,
                      child: const Text('Modo letra')),
                  const PopupMenuDivider(),
                  const PopupMenuItem(
                      enabled: false, child: Text('Cor dos acordes')),
                  CheckedPopupMenuItem(
                      value: 'c0',
                      checked: _chordStyle == 0,
                      child: const Text('Normal')),
                  CheckedPopupMenuItem(
                      value: 'c1',
                      checked: _chordStyle == 1,
                      child: const Text('Blocos coloridos')),
                ],
              ),
              IconButton(
                tooltip: 'Modo palco',
                icon: const Icon(Icons.theaters),
                onPressed: () => setState(() => _stage = true),
              ),
            ],
          ),
          body: body,
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (lyr)
                  Row(children: [
                    FilterChip(
                      avatar: const Icon(Icons.light_mode_outlined, size: 18),
                      label: const Text('Tela ligada'),
                      selected: appState.keepAwake,
                      onSelected: appState.setKeepAwake,
                    ),
                    const SizedBox(width: 8),
                    FilterChip(
                      avatar: const Icon(Icons.contrast, size: 18),
                      label: const Text('Alto contraste'),
                      selected: appState.highContrast,
                      onSelected: appState.setHighContrast,
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => setState(() => _lyr = false),
                      child: const Text('Ver acordes'),
                    ),
                  ])
                else
                  Row(children: [
                    const Text('Tom'),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: () => setState(() => _transpose--),
                    ),
                    Text(_transpose > 0 ? '+$_transpose' : '$_transpose'),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.add_circle_outline),
                      onPressed: () => setState(() => _transpose++),
                    ),
                    // encolhe em telas estreitas em vez de estourar a linha
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: BotaoMeuTom(
                            salvo: meuTom,
                            atual: _transpose,
                            onTap: () => _tocarMeuTom(versao),
                            onLongPress: () => _opcoesMeuTom(versao),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    FilterChip(
                      avatar: Icon(
                          appState.showTabs ? Icons.check : Icons.music_note,
                          size: 18),
                      label: const Text('Tablatura'),
                      selected: appState.showTabs,
                      onSelected: (v) => appState.setShowTabs(v),
                    ),
                  ]),
                Row(children: [
                  IconButton(
                    icon: Icon(
                        _scrolling ? Icons.pause_circle : Icons.play_circle,
                        size: 32),
                    onPressed: _toggleScroll,
                  ),
                  const Text('Rolagem'),
                  Expanded(
                    child: Slider(
                      value: _speed,
                      min: 0.3,
                      max: 3,
                      onChanged: (v) => setState(() => _speed = v),
                    ),
                  ),
                  if (!lyr)
                    IconButton(
                      tooltip: 'Ajustar à largura da tela',
                      isSelected: _fit,
                      icon: const Icon(Icons.fit_screen_outlined),
                      selectedIcon: const Icon(Icons.fit_screen),
                      onPressed: () => setState(() => _fit = !_fit),
                    ),
                  IconButton(
                    icon: const Icon(Icons.text_decrease),
                    onPressed: () =>
                        setState(() => _setEff((_effFs - 1).clamp(8.0, 40.0))),
                  ),
                  IconButton(
                    icon: const Icon(Icons.text_increase),
                    onPressed: () =>
                        setState(() => _setEff((_effFs + 1).clamp(8.0, 40.0))),
                  ),
                ]),
                // assinatura ZimmmDev
                Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 6, bottom: 2),
                    child: ZDoCanto(),
                  ),
                ),
              ]),
            ),
          ),
        );
      },
    );
  }
}