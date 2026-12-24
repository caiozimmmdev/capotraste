import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'models.dart';
import 'pasta_iphone.dart';
import 'state.dart';

String _safe(String s) {
  final r = s.replaceAll(RegExp(r'[^A-Za-z0-9À-ÿ _-]+'), '').trim();
  return r.isEmpty ? 'playlist' : r.replaceAll(' ', '-');
}

String _today() {
  final d = DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

Future<ShareResult> _shareJson(
    Map<String, dynamic> data, String fileName, String subject) async {
  final dir = await getTemporaryDirectory();
  final f = File('${dir.path}/$fileName');
  await f.writeAsString(jsonEncode(data));
  return SharePlus.instance.share(ShareParams(
    files: [XFile(f.path, mimeType: 'application/json')],
    sharePositionOrigin: origemDoCompartilhar,
    subject: subject,
    text: subject,
  ));
}

/// Lista "Música — Artista" com o link de cada cifra (qualquer pessoa lê).
Future<void> sharePlaylistText(Playlist p) async {
  final b = StringBuffer('🎸 Playlist "${p.name}" (Capotraste)\n\n');
  var i = 1;
  for (final id in p.songIds) {
    final s = appState.songs[id];
    if (s == null) continue;
    b.writeln('${i++}. ${s.title} — ${s.artist}');
    b.writeln('   https://www.cifraclub.com.br${s.id}');
  }
  await SharePlus.instance.share(ShareParams(
      text: b.toString().trim(), sharePositionOrigin: origemDoCompartilhar));
}

/// Arquivo que outro celular com o Capotraste importa (traz as cifras junto).
Future<void> sharePlaylistFile(Playlist p) => _shareJson(
  appState.exportPlaylist(p),
  'Capotraste-${_safe(p.name)}.json',
  'Playlist "${p.name}" do Capotraste',
);

/// Backup de tudo.
Future<void> exportBackup() async {
  final r = await _shareJson(
    appState.exportAll(),
    'Capotraste-backup-${_today()}.json',
    'Backup do Capotraste',
  );
  if (r.status != ShareResultStatus.dismissed) appState.markBackup();
}

/// Escolhe um arquivo do Capotraste e importa. Devolve a mensagem do resultado.
Future<String?> importFromPicker() async {
  final r = await FilePicker.platform.pickFiles(type: FileType.any, withData: true);
  if (r == null || r.files.isEmpty) return null;
  final file = r.files.single;
  List<int>? bytes = file.bytes;
  if (bytes == null && file.path != null) {
    bytes = await File(file.path!).readAsBytes();
  }
  if (bytes == null) return 'Não consegui ler o arquivo.';
  return appState.importFile(utf8.decode(bytes));
}