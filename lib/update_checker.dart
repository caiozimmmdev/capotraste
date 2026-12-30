import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import 'state.dart';

/// Onde o app procura versão nova: o arquivo version.json da última
/// "Release" do seu repositório no GitHub (público).
const githubUsuario = 'caiozimmmdev';
const githubRepo = 'capotraste';

const _versaoUrl =
    'https://github.com/$githubUsuario/$githubRepo/releases/latest/download/version.json';

/// Versão nova encontrada (null = está em dia ou ainda não conferiu).
class NovaVersao {
  final String versao; // ex.: 1.9.1
  final int build; // ex.: 11
  final String apk; // link do APK
  final String novidades;
  NovaVersao(this.versao, this.build, this.apk, this.novidades);
}

final novaVersao = ValueNotifier<NovaVersao?>(null);
DateTime? _ultimaConferida;

/// Confere se tem versão nova (no máximo a cada 6 horas, a não ser que
/// [force]). Devolve a versão nova ou null. Erros de internet são ignorados.
Future<NovaVersao?> conferirAtualizacao({bool force = false}) async {
  if (githubUsuario == 'SEU_USUARIO') return null; // ainda não configurado
  final agora = DateTime.now();
  if (!force &&
      _ultimaConferida != null &&
      agora.difference(_ultimaConferida!) < const Duration(hours: 6)) {
    return novaVersao.value;
  }
  try {
    final r = await http
        .get(Uri.parse(_versaoUrl))
        .timeout(const Duration(seconds: 20));
    if (r.statusCode != 200) {
      if (force) throw Exception('GitHub respondeu ${r.statusCode}');
      return null;
    }
    _ultimaConferida = agora;
    final j = jsonDecode(utf8.decode(r.bodyBytes));
    if (j is! Map) return null;
    final build = (j['build'] as num?)?.toInt() ?? 0;
    final apk = '${j['apk'] ?? ''}';
    if (build > appBuild && apk.startsWith('https://')) {
      novaVersao.value = NovaVersao(
          '${j['versao'] ?? ''}', build, apk, '${j['novidades'] ?? ''}');
    } else {
      novaVersao.value = null;
    }
    return novaVersao.value;
  } catch (e) {
    if (force) rethrow;
    return null;
  }
}

/// Baixa o APK novo: abre o link no navegador do celular, que baixa e
/// oferece instalar (por cima, sem perder nada).
Future<void> baixarAtualizacao(BuildContext context, NovaVersao v) async {
  if (Platform.isIOS) return _explicarNoIphone(context, v);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Capotraste ${v.versao}'),
      content: SingleChildScrollView(
        child: Text([
          if (v.novidades.isNotEmpty) 'Novidades:\n${v.novidades}\n',
          'Vou abrir o download. Quando terminar, toque no arquivo e em '
              '"Instalar". Suas cifras, playlists e notas continuam no app.',
        ].join('\n')),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false), child: Text('Depois')),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, true), child: Text('Atualizar')),
      ],
    ),
  );
  if (ok != true) return;
  final abriu = await launchUrl(Uri.parse(v.apk),
      mode: LaunchMode.externalApplication);
  if (!abriu && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não consegui abrir o download.')));
  }
}

/// No iPhone o app não consegue se instalar: quem instala é o Sideloadly, no PC.
Future<void> _explicarNoIphone(BuildContext context, NovaVersao v) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Capotraste ${v.versao}'),
      content: SingleChildScrollView(
        child: Text([
          if (v.novidades.isNotEmpty) 'Novidades:\n${v.novidades}\n',
          'No iPhone a instalação é pelo PC. Baixe o Capotraste.ipa em '
              'github.com/$githubUsuario/$githubRepo/releases e instale com o '
              'Sideloadly por cima do app, com o mesmo Apple ID. '
              'Não desinstale antes.',
        ].join('\n')),
      ),
      actions: [
        FilledButton(
            onPressed: () => Navigator.pop(ctx), child: Text('Entendi')),
      ],
    ),
  );
}

/// Faixa no topo da Início quando tem versão nova.
class UpdateBanner extends StatelessWidget {
  const UpdateBanner({super.key});
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([novaVersao, appState]),
      builder: (context, _) {
        final v = novaVersao.value;
        // fechado no X: some até sair uma versão mais nova
        // (dá para atualizar em Configurações > Verificar atualização)
        if (v == null || appState.avisoFechado >= v.build) {
          return const SizedBox.shrink();
        }
        final cs = Theme.of(context).colorScheme;
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: Material(
            color: cs.primaryContainer,
            borderRadius: BorderRadius.circular(14),
            child: ListTile(
              leading: Icon(Icons.system_update, color: cs.onPrimaryContainer),
              title: Text('Versão ${v.versao} disponível',
                  style: TextStyle(
                      color: cs.onPrimaryContainer,
                      fontWeight: FontWeight.bold)),
              subtitle: Text('Toque para atualizar',
                  style: TextStyle(color: cs.onPrimaryContainer)),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                FilledButton(
                  onPressed: () => baixarAtualizacao(context, v),
                  child: Text('Atualizar'),
                ),
                IconButton(
                  tooltip: 'Agora não',
                  icon: Icon(Icons.close, color: cs.onPrimaryContainer),
                  onPressed: () {
                    appState.fecharAvisoAtualizacao(v.build);
                    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
                        content: Text('Tudo bem! Quando quiser, vá em '
                            'Configurações > Verificar atualização.')));
                  },
                ),
              ]),
              onTap: () => baixarAtualizacao(context, v),
            ),
          ),
        );
      },
    );
  }
}
