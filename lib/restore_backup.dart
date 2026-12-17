import 'dart:io';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import 'auto_backup.dart' show autoBackupFolder;
import 'share_helpers.dart' show importFromPicker;
import 'state.dart';

bool _feito = false;

/// Primeira abertura depois de instalar: procura o backup automático em
/// Download/Capotraste e restaura sozinho. Se não achar (ou o Android não
/// deixar ler), pergunta se você quer escolher o arquivo.
Future<void> restaurarNaPrimeiraAbertura(BuildContext context) async {
  if (_feito || !appState.freshInstall || !Platform.isAndroid) return;
  _feito = true;
  try {
    await _restaurar(context);
  } finally {
    appState.freshInstall = false;
  }
}

Future<void> _restaurar(BuildContext context) async {
  final arquivo = await _backupMaisNovo();
  if (arquivo != null) {
    try {
      final msg = await appState.importFile(await arquivo.readAsString());
      if (context.mounted) {
        final nome = arquivo.uri.pathSegments.last;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          duration: const Duration(seconds: 6),
          content: Text('Restaurei seu backup ($nome). $msg'),
        ));
      }
      return;
    } catch (_) {
      // não deu para ler: cai na pergunta abaixo
    }
  }
  if (!context.mounted) return;
  final escolher = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Bem-vindo ao Capotraste'),
      content: Text(
          'Você tinha o app antes? Se tiver um backup (fica na pasta '
          'Download/Capotraste do celular), escolha o arquivo para trazer '
          'suas cifras, playlists e notas de volta.'),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Começar do zero')),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Escolher backup')),
      ],
    ),
  );
  if (escolher != true || !context.mounted) return;
  final msg = await importFromPicker();
  if (msg != null && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}

Future<File?> _backupMaisNovo() async {
  List<File> listar() {
    try {
      return Directory(autoBackupFolder)
          .listSync()
          .whereType<File>()
          .where((f) {
        final n = f.uri.pathSegments.last;
        return n.startsWith('Capotraste-backup-') && n.endsWith('.json');
      }).toList()
        ..sort((a, b) => b.path.compareTo(a.path)); // mais novo primeiro
    } catch (_) {
      return [];
    }
  }

  var l = listar();
  if (l.isEmpty) {
    // Android 10 pede permissão para ler a pasta Download
    try {
      final r = await Permission.storage.request();
      if (r.isGranted) l = listar();
    } catch (_) {}
  }
  for (final f in l) {
    try {
      if (f.lengthSync() > 0) return f;
    } catch (_) {}
  }
  return null;
}
