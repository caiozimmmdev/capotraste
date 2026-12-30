import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

enum FetchFail { notFound, blocked, timeout, noContent }

/// Erro com motivo real, para o app explicar o que aconteceu.
class FetchException implements Exception {
  final FetchFail kind;
  final String detail; // detalhe técnico (título da página, tamanho, etc.)
  FetchException(this.kind, this.detail);

  String get message => switch (kind) {
    FetchFail.notFound =>
    'Não encontrei essa página no Cifra Clube. Confira a grafia do nome.',
    FetchFail.blocked =>
    'O Cifra Clube bloqueou o acesso agora (verificação anti-robô ou '
        'limite de acessos). Espere 1 ou 2 minutos e tente de novo.',
    FetchFail.timeout => 'O Cifra Clube demorou demais para responder.',
    FetchFail.noContent =>
    'A página abriu, mas o conteúdo esperado não veio (artista '
        'inexistente ou o site mudou).',
  };

  @override
  String toString() => '$message\n(detalhe técnico: $detail)';
}

/// Navegador interno (WebView) que carrega as páginas do site.
/// Fica atrás do app inteiro (ver main.dart): você não vê, mas ele continua
/// "visível" para o Android, então não é pausado.
class WebFetcher extends StatefulWidget {
  const WebFetcher({super.key});
  static _WebFetcherState? _state;

  static Future<String> fetch(
      String url, {
        bool Function(String html)? ready,
        bool scroll = false,
        Duration settle = Duration.zero,
        bool desktop = false,
      }) {
    final s = _state;
    if (s == null) {
      throw FetchException(FetchFail.timeout, 'WebView ainda não iniciou');
    }
    return s._fetch(url, ready, scroll, settle, desktop);
  }

  /// Recria o navegador interno do zero (equivale a fechar e abrir o app,
  /// mas só para a parte de conexão). Mantém os cookies.
  static Future<void> reset() async {
    final s = _state;
    if (s != null) await s._resetQueued();
  }

  @override
  State<WebFetcher> createState() => _WebFetcherState();
}

class _WebFetcherState extends State<WebFetcher> {
  late WebViewController _c;
  Key _viewKey = UniqueKey();
  Future<void> _queue = Future.value();
  DateTime _lastEnd = DateTime.fromMillisecondsSinceEpoch(0);

  /// No iPhone o motor é o do Safari, então o site recebe a página do Safari.
  static final _mobileUA = Platform.isIOS ? _iphoneUA : _androidUA;

  static const _iphoneUA =
      'Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) '
      'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 '
      'Mobile/15E148 Safari/604.1';

  static const _androidUA =
      'Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36';

  /// Algumas páginas (ex: ranking "mais acessadas") só vêm completas na
  /// versão de computador do site.
  static const _desktopUA =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

  // no iPhone, sem "inline" um vídeo da página abriria em tela cheia
  WebViewController _newController() => (Platform.isIOS
      ? WebViewController.fromPlatformCreationParams(
          WebKitWebViewControllerCreationParams(allowsInlineMediaPlayback: true))
      : WebViewController())
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..setUserAgent(_mobileUA);

  @override
  void initState() {
    super.initState();
    WebFetcher._state = this;
    _c = _newController();
  }

  @override
  void dispose() {
    if (WebFetcher._state == this) WebFetcher._state = null;
    super.dispose();
  }

  // Uma página por vez. Cada uma tem limite de 85s, então a fila NUNCA trava.
  Future<String> _fetch(String url, bool Function(String)? ready, bool scroll,
      Duration settle, bool desktop) {
    final done = Completer<String>();
    _queue = _queue.then((_) async {
      try {
        if (desktop) await _c.setUserAgent(_desktopUA);
        done.complete(await _load(url, ready, scroll, settle)
            .timeout(const Duration(seconds: 85)));
      } on TimeoutException {
        done.completeError(
            FetchException(FetchFail.timeout, 'limite de 85s estourou'));
      } catch (e) {
        done.completeError(e);
      } finally {
        if (desktop) {
          try {
            await _c.setUserAgent(_mobileUA);
          } catch (_) {}
        }
      }
    });
    return done.future;
  }

  Future<void> _resetQueued() {
    final done = Completer<void>();
    _queue = _queue.then((_) async {
      try {
        await _recreate();
      } catch (_) {}
      done.complete();
    });
    return done.future;
  }

  Future<void> _recreate() async {
    try {
      await _c
          .loadRequest(Uri.parse('about:blank'))
          .timeout(const Duration(seconds: 3));
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _c = _newController();
      _viewKey = UniqueKey();
    });
    await Future.delayed(const Duration(milliseconds: 1500));
  }

  bool _isChallenge(String h) {
    final l = h.toLowerCase();
    return l.contains('<title>just a moment') ||
        l.contains('<title>um momento') ||
        l.contains('<title>attention required') ||
        (l.contains('challenges.cloudflare.com') && l.length < 40000);
  }

  String _title(String h) {
    final m = RegExp(r'<title[^>]*>(.*?)</title>',
        dotAll: true, caseSensitive: false)
        .firstMatch(h);
    return (m?.group(1) ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  bool _isNotFound(String title) {
    final l = title.toLowerCase();
    return l.contains('404') ||
        l.contains('não encontrad') ||
        l.contains('nao encontrad') ||
        l.contains('not found');
  }

  // páginas de bloqueio (IP / excesso de acessos)
  bool _isBlockedTitle(String title) {
    final l = title.toLowerCase();
    return l.contains('access denied') ||
        l.contains('forbidden') ||
        l.contains('error 1020') ||
        l.contains('error 1015') ||
        l.contains('too many requests') ||
        l.contains('rate limit') ||
        l.contains('403') ||
        l.contains('429');
  }

  Future<String> _html() async {
    final raw = await _c
        .runJavaScriptReturningResult('document.documentElement.outerHTML')
        .timeout(const Duration(seconds: 8));
    var s = raw.toString();
    if (s.startsWith('"')) s = jsonDecode(s) as String;
    return s;
  }

  Future<bool> _isComplete() async {
    try {
      final r = await _c
          .runJavaScriptReturningResult('document.readyState')
          .timeout(const Duration(seconds: 5));
      return r.toString().contains('complete');
    } catch (_) {
      return false;
    }
  }

  Future<String> _load(String url, bool Function(String)? ready, bool scroll,
      Duration settle) async {
    // espaça os acessos para não parecer robô
    final gap = DateTime.now().difference(_lastEnd);
    const minGap = Duration(milliseconds: 1500);
    if (gap < minGap) await Future.delayed(minGap - gap);
    try {
      return await _loadInner(url, ready, scroll, settle);
    } finally {
      _lastEnd = DateTime.now();
    }
  }

  Future<void> _blank() async {
    try {
      await _c
          .loadRequest(Uri.parse('about:blank'))
          .timeout(const Duration(seconds: 4));
    } catch (_) {}
  }

  Future<String> _loadInner(String url, bool Function(String)? ready,
      bool scroll, Duration settle) async {
    await _c
        .loadRequest(Uri.parse('about:blank'))
        .timeout(const Duration(seconds: 10));
    await Future.delayed(const Duration(milliseconds: 250));
    await _c.loadRequest(Uri.parse(url)).timeout(const Duration(seconds: 10));
    await Future.delayed(const Duration(milliseconds: 1200));

    final end = DateTime.now().add(const Duration(seconds: 40));
    DateTime? completeSince;
    var sawChallenge = false;
    var title = '';
    var len = 0;

    while (DateTime.now().isBefore(end)) {
      var s = await _html();
      len = s.length;
      title = _title(s);

      if (_isNotFound(title)) {
        throw FetchException(FetchFail.notFound, 'título="$title"');
      }
      if (_isBlockedTitle(title)) {
        throw FetchException(FetchFail.blocked, 'título="$title"');
      }

      if (_isChallenge(s)) {
        sawChallenge = true;
        completeSince = null;
      } else {
        sawChallenge = false;
        if (ready == null || ready(s)) {
          if (settle > Duration.zero) {
            await Future.delayed(settle);
            s = await _html();
          }
          if (scroll) {
            for (var i = 0; i < 6; i++) {
              await _c
                  .runJavaScript(
                  'window.scrollTo(0, document.body.scrollHeight)')
                  .timeout(const Duration(seconds: 5));
              await Future.delayed(const Duration(milliseconds: 600));
            }
            s = await _html();
          }
          await _blank(); // interrompe anúncios/vídeos da página
          return s;
        }
        // página terminou de carregar mas o conteúdo esperado não apareceu
        if (await _isComplete()) {
          completeSince ??= DateTime.now();
          if (DateTime.now().difference(completeSince) >
              const Duration(seconds: 10)) {
            throw FetchException(
                FetchFail.noContent, 'título="$title", html=$len bytes');
          }
        } else {
          completeSince = null;
        }
      }
      await Future.delayed(const Duration(milliseconds: 600));
    }
    throw FetchException(
      sawChallenge ? FetchFail.blocked : FetchFail.timeout,
      'título="$title", html=$len bytes, verificação=$sawChallenge',
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 360,
      height: 640,
      child: WebViewWidget(key: _viewKey, controller: _c),
    );
  }
}