// Playlist em conjunto (1.9.0)
//
// Uma playlist criada pelo usuário pode ser ligada a um código de 6 letras
// (ex: K7Q2PX). Quem digitar o código no outro celular passa a ver a mesma
// lista, e qualquer um que adicionar ou remover músicas muda para todos, ao
// vivo. Fica guardado no Firebase (Firestore), em compartilhadas/<código>:
//   nome, dono (uid), membros [uids], musicas [{t, a, p}], atualizado
// Ninguém precisa fazer login: cada celular entra no Firebase como
// "anônimo" (o próprio Firebase cria um id para o aparelho).

import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'models.dart';
import 'pasta_iphone.dart';
import 'state.dart';

/// Amarelo do "traste" do logo (cor do botão Compartilhar).
const corTraste = Color(0xFFFFC21A);

/// Dados do app Android no Firebase (vêm do google-services.json).
const _opcoes = FirebaseOptions(
  apiKey: 'AIzaSyDcGVzKpFACxb8EGPkB06AyfjZ7ztHgoyc',
  appId: '1:473799341533:android:d781447d6faa2950043234',
  messagingSenderId: '473799341533',
  projectId: 'capotraste-11eff',
  storageBucket: 'capotraste-11eff.firebasestorage.app',
);

/// Falta cadastrar o app de iPhone no Firebase.
const _semIphone = 'iphone-sem-firebase';

bool _iniciado = false;
Future<void>? _iniciando;

/// Liga o Firebase e entra como anônimo. Pode chamar várias vezes.
Future<String> _entrar() async {
  // o Firebase fecha o app se receber os dados do Android no iPhone
  if (Platform.isIOS) throw Exception(_semIphone);
  _iniciando ??= () async {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(options: _opcoes);
    }
    if (FirebaseAuth.instance.currentUser == null) {
      await FirebaseAuth.instance.signInAnonymously();
    }
    _iniciado = true;
  }();
  try {
    await _iniciando;
  } catch (e) {
    _iniciando = null; // deixa tentar de novo depois
    rethrow;
  }
  return FirebaseAuth.instance.currentUser!.uid;
}

CollectionReference<Map<String, dynamic>> get _colecao =>
    FirebaseFirestore.instance.collection('compartilhadas');

// sem 0/O, 1/I/L para não confundir quem digita
const _letras = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

String _novoCodigo() {
  final r = Random.secure();
  return List.generate(6, (_) => _letras[r.nextInt(_letras.length)]).join();
}

String limparCodigo(String s) =>
    s.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

List<Map<String, String>> _musicasDe(Playlist p) => [
      for (final id in p.songIds)
        {
          't': appState.songs[id]?.title ?? '',
          'a': appState.songs[id]?.artist ?? '',
          'p': id,
        }
    ];

/// Mensagem amigável para os erros mais comuns.
String erroAmigavel(Object e) {
  final s = e.toString();
  if (s.contains(_semIphone)) {
    return 'A playlist em conjunto ainda não funciona no iPhone.';
  }
  if (s.contains('permission-denied')) {
    return 'O Firebase recusou (regras do Firestore ou login anônimo desligado).';
  }
  if (s.contains('unavailable') || s.contains('network')) {
    return 'Sem internet agora. Tente de novo daqui a pouco.';
  }
  if (s.contains('operation-not-allowed') || s.contains('admin-restricted')) {
    return 'O login anônimo não está ligado no Firebase.';
  }
  return 'Não deu certo: $s';
}

// ───────────── sincronização ao vivo ─────────────

final Map<String, StreamSubscription> _ouvindo = {}; // código → assinatura
final Map<String, String> _ultimo = {}; // código → última lista igual à nuvem
final Map<String, Timer> _envios = {}; // código → envio agendado
bool _ligado = false;

String _chave(List<String> ids) => ids.join('\n');

/// Chamada ao abrir o app: volta a ouvir as playlists em conjunto.
void iniciarPlaylistsEmConjunto() {
  if (_ligado || Platform.isIOS) return;
  _ligado = true;
  appState.addListener(_conferirMudancasLocais);
  _reconectarTodas();
}

Future<void> _reconectarTodas() async {
  final comCodigo =
      appState.playlists.where((p) => p.sharedCode != null).toList();
  if (comCodigo.isEmpty) return;
  try {
    final uid = await _entrar();
    for (final p in comCodigo) {
      final code = p.sharedCode!;
      // se o app foi reinstalado o id anônimo mudou: entra de novo na lista
      try {
        await _colecao.doc(code).update({
          'membros': FieldValue.arrayUnion([uid]),
        });
      } catch (_) {}
      _ouvir(code);
    }
  } catch (_) {
    // sem internet: tenta de novo quando o app voltar para a tela
    _ligado = false;
    appState.removeListener(_conferirMudancasLocais);
  }
}

void _ouvir(String code) {
  if (_ouvindo.containsKey(code)) return;
  _ouvindo[code] = _colecao.doc(code).snapshots().listen((snap) {
    final i = appState.playlists.indexWhere((p) => p.sharedCode == code);
    if (i < 0) {
      _parar(code);
      return;
    }
    final p = appState.playlists[i];
    if (!snap.exists) {
      // a playlist em conjunto foi apagada: fica a cópia local
      _parar(code);
      appState.setPlaylistShared(p.id, null);
      return;
    }
    // ainda tem envio nosso esperando: não deixa a nuvem desfazer
    if (_envios.containsKey(code) || snap.metadata.hasPendingWrites) return;
    final data = snap.data()!;
    final ids = <String>[];
    for (final m in (data['musicas'] as List? ?? const [])) {
      final mm = Map<String, dynamic>.from(m as Map);
      final path = mm['p'] as String? ?? '';
      if (path.isEmpty) continue;
      appState.ensurePending(
          path, mm['t'] as String? ?? '', mm['a'] as String? ?? '');
      ids.add(path);
    }
    _ultimo[code] = _chave(ids);
    if (_chave(p.songIds) != _ultimo[code]) {
      appState.replacePlaylistSongs(p.id, ids);
    }
  }, onError: (_) {
    _ouvindo.remove(code)?.cancel();
  });
}

void _parar(String code) {
  _ouvindo.remove(code)?.cancel();
  _envios.remove(code)?.cancel();
  _ultimo.remove(code);
}

/// Toda vez que algo muda no app: se a lista de uma playlist em conjunto
/// ficou diferente da nuvem, manda a nova (espera 1 s para juntar mudanças).
void _conferirMudancasLocais() {
  for (final p in appState.playlists) {
    final code = p.sharedCode;
    if (code == null || !_ouvindo.containsKey(code)) continue;
    final atual = _chave(p.songIds);
    if (_ultimo[code] == null || _ultimo[code] == atual) continue;
    _envios[code]?.cancel();
    _envios[code] = Timer(const Duration(seconds: 1), () async {
      final i = appState.playlists.indexWhere((e) => e.sharedCode == code);
      if (i < 0) {
        _envios.remove(code);
        return;
      }
      final pl = appState.playlists[i];
      final chave = _chave(pl.songIds);
      try {
        await _colecao.doc(code).update({
          'musicas': _musicasDe(pl),
          'atualizado': FieldValue.serverTimestamp(),
        });
        _ultimo[code] = chave;
      } catch (_) {
        // falhou (sem permissão?): a próxima mudança tenta de novo
      } finally {
        _envios.remove(code);
      }
    });
  }
}

// ───────────── criar / entrar / sair ─────────────

/// Liga a playlist em conjunto e devolve o código.
Future<String> compartilharPlaylist(Playlist p) async {
  final uid = await _entrar();
  String code;
  // garante um código que ainda não existe
  var tentativas = 0;
  do {
    code = _novoCodigo();
    final snap = await _colecao.doc(code).get();
    if (!snap.exists) break;
  } while (++tentativas < 5);
  await _colecao.doc(code).set({
    'nome': p.name,
    'dono': uid,
    'membros': [uid],
    'musicas': _musicasDe(p),
    'criado': FieldValue.serverTimestamp(),
    'atualizado': FieldValue.serverTimestamp(),
  });
  _ultimo[code] = _chave(p.songIds);
  appState.setPlaylistShared(p.id, code);
  iniciarPlaylistsEmConjunto();
  _ouvir(code);
  return code;
}

/// Entra numa playlist em conjunto pelo código. Devolve o id da playlist
/// local (ou lança um erro com mensagem para mostrar).
Future<String> entrarComCodigo(String codigoDigitado) async {
  final code = limparCodigo(codigoDigitado);
  if (code.length != 6) throw 'O código tem 6 letras/números.';
  final ja = appState.playlists.where((p) => p.sharedCode == code);
  if (ja.isNotEmpty) return ja.first.id;
  final uid = await _entrar();
  final ref = _colecao.doc(code);
  final snap = await ref.get();
  if (!snap.exists) throw 'Não achei nenhuma playlist com o código $code.';
  await ref.update({
    'membros': FieldValue.arrayUnion([uid]),
  });
  final data = snap.data()!;
  final ids = <String>[];
  for (final m in (data['musicas'] as List? ?? const [])) {
    final mm = Map<String, dynamic>.from(m as Map);
    final path = mm['p'] as String? ?? '';
    if (path.isEmpty) continue;
    appState.ensurePending(
        path, mm['t'] as String? ?? '', mm['a'] as String? ?? '');
    ids.add(path);
  }
  final pid = appState.addSharedPlaylist(
      (data['nome'] as String?) ?? 'Playlist em conjunto', code, ids);
  _ultimo[code] = _chave(ids);
  iniciarPlaylistsEmConjunto();
  _ouvir(code);
  return pid;
}

/// Sai da playlist em conjunto. A cópia continua no celular.
Future<void> sairDaPlaylist(Playlist p) async {
  final code = p.sharedCode;
  if (code == null) return;
  _parar(code);
  appState.setPlaylistShared(p.id, null);
  try {
    final uid = await _entrar();
    await _colecao.doc(code).update({
      'membros': FieldValue.arrayRemove([uid]),
    });
  } catch (_) {}
}

Future<int> _quantasPessoas(String code) async {
  try {
    await _entrar();
    final snap = await _colecao.doc(code).get();
    return ((snap.data()?['membros'] as List?) ?? const []).length;
  } catch (_) {
    return 0;
  }
}

String _textoConvite(Playlist p, String code) =>
    'Bora montar a playlist "${p.name}" juntos no Capotraste? 🎸\n'
    'Abra o app, vá em Playlists > "Entrar com código" e digite: $code';

// ───────────── telas ─────────────

/// Botão amarelo dentro da playlist (só nas playlists criadas pelo usuário).
class BotaoCompartilhar extends StatelessWidget {
  final Playlist playlist;
  const BotaoCompartilhar({super.key, required this.playlist});

  @override
  Widget build(BuildContext context) {
    final ligado = playlist.sharedCode != null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: corTraste,
          foregroundColor: Colors.black87,
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.symmetric(horizontal: 12),
        ),
        icon: Icon(ligado ? Icons.group : Icons.group_add, size: 18),
        label: Text(ligado ? 'Em conjunto' : 'Compartilhar'),
        onPressed: () => abrirCompartilhar(context, playlist),
      ),
    );
  }
}

/// Folha de baixo: criar o código, mostrar, mandar no WhatsApp ou sair.
Future<void> abrirCompartilhar(BuildContext context, Playlist p) {
  return showModalBottomSheet(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => _FolhaCompartilhar(playlist: p),
  );
}

class _FolhaCompartilhar extends StatefulWidget {
  final Playlist playlist;
  const _FolhaCompartilhar({required this.playlist});

  @override
  State<_FolhaCompartilhar> createState() => _FolhaCompartilharState();
}

class _FolhaCompartilharState extends State<_FolhaCompartilhar> {
  bool _carregando = false;
  String? _erro;
  int? _pessoas;

  Playlist get p => widget.playlist;

  @override
  void initState() {
    super.initState();
    final code = p.sharedCode;
    if (code != null) {
      _quantasPessoas(code).then((n) {
        if (mounted) setState(() => _pessoas = n);
      });
    }
  }

  Future<void> _criar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      await compartilharPlaylist(p);
      _pessoas = 1;
    } catch (e) {
      _erro = erroAmigavel(e);
    }
    if (mounted) setState(() => _carregando = false);
  }

  Future<void> _sair() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sair da playlist em conjunto?'),
        content: const Text(
            'A playlist continua no seu celular, mas para de receber e de '
            'mandar mudanças. Os outros continuam com a deles.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Sair')),
        ],
      ),
    );
    if (ok != true) return;
    await sairDaPlaylist(p);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final code = p.sharedCode;
    final cs = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Playlist em conjunto',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            if (code == null) ...[
              Text(
                'Crie um código e mande para um amigo. Quem entrar com o '
                'código vê "${p.name}" no celular dele, e qualquer um que '
                'adicionar ou tirar uma música muda para todos, na hora.',
                style: TextStyle(color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: corTraste,
                    foregroundColor: Colors.black87),
                onPressed: _carregando ? null : _criar,
                icon: _carregando
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.group_add),
                label: const Text('Criar código'),
              ),
            ] else ...[
              Text(
                _pessoas == null
                    ? 'Mande o código para quem vai montar a lista com você.'
                    : _pessoas! <= 1
                        ? 'Só você por enquanto. Mande o código para alguém.'
                        : '$_pessoas pessoas nesta playlist.',
                style: TextStyle(color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              Center(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  decoration: BoxDecoration(
                    color: corTraste.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: corTraste, width: 2),
                  ),
                  child: SelectableText(
                    code,
                    style: TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 6,
                        color: cs.onSurface),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.copy),
                    label: const Text('Copiar'),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: code));
                      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                          const SnackBar(content: Text('Código copiado')));
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                        backgroundColor: corTraste,
                        foregroundColor: Colors.black87),
                    icon: const Icon(Icons.send),
                    label: const Text('Enviar'),
                    onPressed: () => SharePlus.instance
                        .share(ShareParams(
                            text: _textoConvite(p, code),
                            sharePositionOrigin: origemDoCompartilhar)),
                  ),
                ),
              ]),
              const SizedBox(height: 8),
              TextButton.icon(
                icon: const Icon(Icons.logout),
                label: const Text('Sair da playlist em conjunto'),
                onPressed: _sair,
              ),
            ],
            if (_erro != null) ...[
              const SizedBox(height: 12),
              Text(_erro!, style: TextStyle(color: cs.error)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Janela "Entrar com código" (aba Playlists). Devolve o id da playlist.
Future<String?> pedirCodigo(BuildContext context) {
  return showDialog<String>(
    context: context,
    builder: (ctx) => const _DialogoCodigo(),
  );
}

class _DialogoCodigo extends StatefulWidget {
  const _DialogoCodigo();

  @override
  State<_DialogoCodigo> createState() => _DialogoCodigoState();
}

class _DialogoCodigoState extends State<_DialogoCodigo> {
  final _campo = TextEditingController();
  bool _carregando = false;
  String? _erro;

  @override
  void dispose() {
    _campo.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final pid = await entrarComCodigo(_campo.text);
      if (mounted) Navigator.pop(context, pid);
      return;
    } catch (e) {
      _erro = e is String ? e : erroAmigavel(e);
    }
    if (mounted) setState(() => _carregando = false);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Entrar com código'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Digite o código de 6 letras que seu amigo mandou.'),
          const SizedBox(height: 12),
          TextField(
            controller: _campo,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            maxLength: 6,
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: 4),
            decoration: InputDecoration(
              hintText: 'K7Q2PX',
              counterText: '',
              errorText: _erro,
              errorMaxLines: 3,
              border: const OutlineInputBorder(),
            ),
            onSubmitted: (_) => _carregando ? null : _entrar(),
          ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar')),
        FilledButton(
          onPressed: _carregando ? null : _entrar,
          child: _carregando
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Entrar'),
        ),
      ],
    );
  }
}

/// Só para saber se o Firebase chegou a ligar (usado em testes/diagnóstico).
bool get firebaseLigado => _iniciado;
