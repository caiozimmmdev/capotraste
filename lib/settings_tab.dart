import 'package:flutter/material.dart';
import 'auto_backup.dart';
import 'share_helpers.dart';
import 'state.dart';
import 'vitrine_widgets.dart';
import 'update_checker.dart';

class SettingsTab extends StatelessWidget {
  const SettingsTab({super.key});

  void _msg(BuildContext c, String t) {
    ScaffoldMessenger.of(c)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _export(BuildContext c) async {
    try {
      await exportBackup();
    } catch (e) {
      if (c.mounted) _msg(c, 'Não consegui exportar: $e');
    }
  }

  Future<void> _import(BuildContext c) async {
    try {
      final r = await importFromPicker();
      if (r != null && c.mounted) _msg(c, r);
    } catch (e) {
      if (c.mounted) _msg(c, 'Não consegui importar: $e');
    }
  }

  String _fmtDay(String d) {
    final p = d.split('-');
    return p.length == 3 ? '${p[2]}/${p[1]}/${p[0]}' : d;
  }

  String _fmt(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Configurações')),
      body: ListenableBuilder(
        listenable: appState,
        builder: (context, _) => ListView(children: [
          const _Header('Aparência'),
          ValueListenableBuilder<ThemeMode>(
            valueListenable: appState.themeMode,
            builder: (_, mode, __) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment(
                      value: ThemeMode.dark,
                      label: Text('Escuro'),
                      icon: Icon(Icons.dark_mode)),
                  ButtonSegment(
                      value: ThemeMode.light,
                      label: Text('Claro'),
                      icon: Icon(Icons.light_mode)),
                  ButtonSegment(
                      value: ThemeMode.system,
                      label: Text('Celular'),
                      icon: Icon(Icons.brightness_auto)),
                ],
                selected: {mode},
                onSelectionChanged: (s) => appState.setTheme(s.first),
              ),
            ),
          ),
          SwitchListTile(
            title: const Text('Mostrar tablatura nas cifras'),
            subtitle: const Text('Também dá para ligar dentro de cada cifra'),
            value: appState.showTabs,
            onChanged: appState.setShowTabs,
          ),
          const _Header('Cifras'),
          SwitchListTile(
            title: const Text('Abrir as cifras no modo letra'),
            subtitle: const Text(
                'Esconde acordes e tablatura e mostra só a letra. Dentro da '
                    'cifra dá para trocar, mas vale só para aquela abertura'),
            value: appState.lyricsMode,
            onChanged: appState.setLyricsMode,
          ),
          SwitchListTile(
            title: const Text('Manter a tela ligada (modo letra)'),
            value: appState.keepAwake,
            onChanged: appState.setKeepAwake,
          ),
          SwitchListTile(
            title: const Text('Alto contraste (modo letra)'),
            subtitle: const Text('Branco puro no preto / preto puro no branco'),
            value: appState.highContrast,
            onChanged: appState.setHighContrast,
          ),
          ListTile(
            title: Text('Tema das cifras'),
            subtitle: Text('As outras telas seguem o tema do app'),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: SegmentedButton<int>(
              segments: [
                ButtonSegment(value: 0, label: Text('Do app')),
                ButtonSegment(
                    value: 1,
                    label: Text('Claro'),
                    icon: Icon(Icons.light_mode)),
                ButtonSegment(
                    value: 2,
                    label: Text('Escuro'),
                    icon: Icon(Icons.dark_mode)),
              ],
              selected: {appState.cifraTheme},
              onSelectionChanged: (s) => appState.setCifraTheme(s.first),
            ),
          ),
          const ListTile(
            title: Text('Cor dos acordes (padrão ao abrir)'),
            subtitle: Text('Blocos coloridos: cada acorde ganha a cor da sua nota'),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text('Normal')),
                ButtonSegment(value: 1, label: Text('Blocos')),
              ],
              selected: {appState.chordStyle},
              onSelectionChanged: (s) => appState.setChordStyle(s.first),
            ),
          ),
          const Divider(),
          const _Header('Sugestões da Início'),
          ListTile(
            leading: const Icon(Icons.visibility_off_outlined),
            title: const Text('Músicas fora das sugestões'),
            subtitle: Text(appState.marcas.isEmpty
                ? 'As que você marcar nos três pontinhos'
                : '${appState.marcas.length} marcadas nos três pontinhos'),
            onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => const MarcadasScreen())),
          ),
          const Divider(),
          const _Header('Backup'),
          ListTile(
            leading: Icon(appState.lastAutoDay.isEmpty
                ? Icons.cloud_off
                : Icons.verified_outlined),
            title: Text('Backup automático (1 por dia)'),
            subtitle: Text(appState.lastAutoDay.isEmpty
                ? 'Ainda não foi feito. Ele é salvo sozinho na pasta '
                'Download/Capotraste do celular, que não é apagada se você '
                'desinstalar o app.'
                : 'Último: ${_fmtDay(appState.lastAutoDay)} em Download/Capotraste '
                '(guarda os 7 últimos).'),
            trailing: TextButton(
              onPressed: () async {
                final r = await runAutoBackup(force: true);
                if (context.mounted) {
                  _msg(
                      context,
                      r != null
                          ? 'Backup salvo em Download/Capotraste.'
                          : 'Não consegui salvar. Confira se o app tem '
                          'permissão de arquivos (Configurações do Android).');
                }
              },
              child: Text('Fazer agora'),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.upload_file),
            title: const Text('Exportar backup'),
            subtitle: const Text(
                'Playlists, favoritas, atalhos, tema e cifras salvas num arquivo. '
                    'Envie para o Drive, WhatsApp ou e-mail.'),
            onTap: () => _export(context),
          ),
          ListTile(
            leading: const Icon(Icons.history),
            title: Text(appState.lastBackupMs == 0
                ? 'Nenhum backup feito ainda'
                : 'Último backup: ${_fmt(appState.lastBackupMs)}'),
          ),
          ListTile(
            leading: const Icon(Icons.download),
            title: const Text('Importar backup ou playlist'),
            subtitle: const Text(
                'Junta com o que você já tem, sem apagar nada. Serve para '
                    'backups e para playlists que alguém compartilhou.'),
            onTap: () => _import(context),
          ),
          const Divider(),
          const _Header('Seus dados'),
          ListTile(
            leading: const Icon(Icons.library_music),
            title: Text('${appState.songs.length} cifras salvas'),
            subtitle: Text(
                '${appState.playlists.length} playlists · ${appState.favs.length} favoritas'),
          ),
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Dica: antes de desinstalar o app, exporte um backup. '
                  'Desinstalar apaga tudo do celular.',
              style: TextStyle(fontSize: 13),
            ),
          ),
          const Divider(),
          const ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('Capotraste'),
            subtitle: Text('Versão $appVersion'),
          ),
          ListTile(
            leading: Icon(Icons.system_update),
            title: Text('Verificar atualização'),
            onTap: () async {
              final m = ScaffoldMessenger.of(context);
              m.showSnackBar(SnackBar(content: Text('Conferindo…')));
              try {
                final v = await conferirAtualizacao(force: true);
                m.hideCurrentSnackBar();
                if (v != null && context.mounted) {
                  await baixarAtualizacao(context, v);
                } else {
                  m.showSnackBar(SnackBar(
                      content: Text(githubUsuario == 'SEU_USUARIO'
                          ? 'Atualização ainda não configurada.'
                          : 'Você já está na versão mais nova ($appVersion).')));
                }
              } catch (e) {
                m
                  ..hideCurrentSnackBar()
                  ..showSnackBar(SnackBar(
                      content: Text('Não consegui conferir. Verifique a internet. ($e)')));
              }
            },
          ),
        ]),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final String text;
  const _Header(this.text);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
    child: Text(text,
        style: TextStyle(
            fontWeight: FontWeight.bold,
            color: Theme.of(context).colorScheme.primary)),
  );
}