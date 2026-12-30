import 'dart:convert';
import 'dart:io';
import 'package:permission_handler/permission_handler.dart';
import 'pasta_iphone.dart';
import 'state.dart';

/// Pasta pública do celular (Download/Capotraste). Fica FORA do app, então
/// não é apagada se você desinstalar o Capotraste.
const autoBackupFolder = '/storage/emulated/0/Download/Capotraste';

/// Quantos backups automáticos guardar (os mais antigos são apagados).
const _keep = 7;

String _day(DateTime d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

bool _running = false;

/// Faz o backup automático do dia (uma vez por dia). Chamado ao abrir o app
/// e quando ele volta para a tela. [force] faz mesmo que já tenha feito hoje.
/// Devolve o caminho do arquivo salvo, ou null se não conseguiu.
Future<String?> runAutoBackup({bool force = false}) async {
  if (!(Platform.isAndroid || Platform.isIOS) || _running) return null;
  final today = _day(DateTime.now());
  if (!force && appState.lastAutoDay == today) return null;
  // nada para guardar ainda (só as playlists prontas, sem cifra baixada),
  // ou o app acabou de ser instalado e ainda vai restaurar o backup:
  // não grava por cima do backup bom de hoje
  if (appState.freshInstall ||
      !appState.songs.values.any((s) => s.versions.any((v) => v.lines != null))) {
    return null;
  }
  _running = true;
  try {
    final data = jsonEncode(appState.exportAll());
    if (Platform.isIOS) {
      // iPhone: pasta escolhida em Configurações (null = ainda não escolheu)
      const prefixo = 'Capotraste-iphone-';
      final pasta = await gravarNaPasta('$prefixo$today.json', data,
          prefixo: prefixo, manter: _keep);
      if (pasta != null) appState.markAutoBackup(today, pasta);
      return pasta;
    }
    final name = 'Capotraste-backup-$today.json';
    var saved = await _write(name, data);
    if (saved == null) {
      // Android 10 precisa de permissão para gravar em Download
      final st = await Permission.storage.status;
      if (!st.isPermanentlyDenied && !st.isRestricted) {
        final r = await Permission.storage.request();
        if (r.isGranted) saved = await _write(name, data);
      }
    }
    if (saved != null) {
      _prune();
      appState.markAutoBackup(today, saved);
    }
    return saved;
  } catch (_) {
    return null;
  } finally {
    _running = false;
  }
}

Future<String?> _write(String name, String data) async {
  try {
    final dir = Directory(autoBackupFolder);
    await dir.create(recursive: true);
    final f = File('${dir.path}/$name');
    await f.writeAsString(data, flush: true);
    return f.path;
  } catch (_) {
    return null;
  }
}

/// Mantém só os últimos backups automáticos.
void _prune() {
  try {
    final files = Directory(autoBackupFolder)
        .listSync()
        .whereType<File>()
        .where((f) => f.uri.pathSegments.last.startsWith('Capotraste-backup-'))
        .toList()
      ..sort((a, b) => b.path.compareTo(a.path)); // mais novo primeiro
    for (final f in files.skip(_keep)) {
      f.deleteSync();
    }
  } catch (_) {}
}
