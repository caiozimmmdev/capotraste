import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'models.dart';
import 'playlist_art.dart';
import 'share_helpers.dart';
import 'state.dart';
import 'style_catalog.dart';

class PlaylistDraft {
  final String name;
  final String kind;
  final String icon;
  final int color;
  final String? cover; // nome do arquivo da capa (ou null = sem foto)
  PlaylistDraft(this.name, this.kind, this.icon, this.color, [this.cover]);
}

/// Criar (existing == null) ou editar uma playlist: nome, tipo, ícone e cor.
Future<PlaylistDraft?> showPlaylistEditor(BuildContext context,
    {Playlist? existing, String? presetKind}) {
  return showDialog<PlaylistDraft>(
    context: context,
    builder: (_) => _Editor(existing: existing, presetKind: presetKind),
  );
}

class _Editor extends StatefulWidget {
  final Playlist? existing;
  final String? presetKind;
  const _Editor({this.existing, this.presetKind});
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late final TextEditingController _name;
  late String _icon;
  late int _color;
  bool _touched = false; // você mexeu em tipo/ícone/cor manualmente
  String? _cover; // capa atual no editor
  String? _newCover; // capa escolhida agora (apagada se você cancelar)
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _name = TextEditingController(text: e?.name ?? '');
    if (e != null) {
      final st = styleOf(e);
      _icon = e.icon ?? iconMap.entries.firstWhere((x) => x.value == st.icon).key;
      _color = e.color ?? palettes.indexOf(st.colors);
      _cover = e.cover;
      _touched = true;
    } else {
      _icon = 'list';
      _color = 9;
    }
    _name.addListener(_auto);
  }

  void _auto() {
    if (!_touched) {
      final p = suggestPreset(_name.text);
      if (p != null) {
        _icon = p.icon;
        _color = p.color;
      }
    }
    setState(() {});
  }

  @override
  void dispose() {
    if (!_saved) appState.discardCover(_newCover);
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickCover() async {
    try {
      final x = await ImagePicker().pickImage(
          source: ImageSource.gallery, maxWidth: 700, imageQuality: 85);
      if (x == null) return;
      final name = await appState.saveCover(x.path);
      if (_newCover != null) appState.discardCover(_newCover);
      setState(() {
        _newCover = name;
        _cover = name;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Não consegui abrir a galeria: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = palettes[_color];
    final name = _name.text.trim();
    return AlertDialog(
      title: Text(widget.existing == null ? 'Nova playlist' : 'Editar playlist'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _name,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'Nome da playlist'),
            ),
            const SizedBox(height: 16),
            Row(children: [
              PlaylistArtView(
                colors: colors,
                icon: iconMap[_icon] ?? Icons.queue_music,
                size: 96,
                radius: 10,
                cover: _cover == null
                    ? null
                    : File('${appState.coversDir.path}/$_cover'),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      OutlinedButton.icon(
                        icon: const Icon(Icons.photo_library_outlined),
                        label: Text(_cover == null ? 'Foto de capa' : 'Trocar foto'),
                        onPressed: _pickCover,
                      ),
                      if (_cover != null)
                        TextButton.icon(
                          icon: const Icon(Icons.hide_image_outlined),
                          label: const Text('Remover foto'),
                          onPressed: () => setState(() => _cover = null),
                        ),
                      const Text('A margem usa a cor que você escolher abaixo.',
                          style: TextStyle(fontSize: 11)),
                    ]),
              ),
            ]),
            const SizedBox(height: 16),
            const Text('Ícone'),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final e in iconMap.entries)
                InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => setState(() {
                    _icon = e.key;
                    _touched = true;
                  }),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.1),
                      border: Border.all(
                          color: _icon == e.key
                              ? Theme.of(context).colorScheme.primary
                              : Colors.transparent,
                          width: 2),
                    ),
                    child: Icon(e.value, size: 20),
                  ),
                ),
            ]),
            const SizedBox(height: 16),
            const Text('Cor'),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (var i = 0; i < palettes.length; i++)
                InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => setState(() {
                    _color = i;
                    _touched = true;
                  }),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                          colors: palettes[i],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight),
                      border: Border.all(
                          color: _color == i
                              ? Theme.of(context).colorScheme.primary
                              : Colors.transparent,
                          width: 2),
                    ),
                  ),
                ),
            ]),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar')),
        FilledButton(
          onPressed: name.isEmpty
              ? null
              : () {
            _saved = true;
            // se a foto nova foi trocada/removida, apaga a que sobrou
            if (_newCover != null && _newCover != _cover) {
              appState.discardCover(_newCover);
            }
            Navigator.pop(context,
                // humores e estilos são só os do app: as suas são "outra"
                PlaylistDraft(name, 'outra', _icon, _color, _cover));
          },
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}

/// Lista de estilos/humores prontos para adicionar de uma vez.
Future<void> addPresetPlaylists(BuildContext context) async {
  final have = appState.playlists.map((p) => normText(p.name)).toSet();
  final available = presets.where((p) => !have.contains(normText(p.name))).toList();
  if (available.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Você já tem todos os estilos prontos')));
    return;
  }
  final chosen = <Preset>{};
  final result = await showDialog<Set<Preset>>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        title: const Text('Estilos e humores prontos'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(shrinkWrap: true, children: [
            for (final kind in const [('humor', 'Humor'), ('estilo', 'Estilo')]) ...[
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 4),
                child: Text(kind.$2,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
              for (final p in available.where((p) => p.kind == kind.$1))
                CheckboxListTile(
                  dense: true,
                  value: chosen.contains(p),
                  onChanged: (v) =>
                      setS(() => v == true ? chosen.add(p) : chosen.remove(p)),
                  title: Text(p.name),
                  secondary: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      gradient: LinearGradient(colors: palettes[p.color]),
                    ),
                    child: Icon(iconMap[p.icon], size: 20, color: Colors.white),
                  ),
                ),
            ],
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar')),
          FilledButton(
            onPressed: chosen.isEmpty ? null : () => Navigator.pop(ctx, chosen),
            child: Text('Adicionar (${chosen.length})'),
          ),
        ],
      ),
    ),
  );
  if (result == null) return;
  for (final p in result) {
    await appState.createPlaylist(p.name,
        kind: p.kind, icon: p.icon, color: p.color);
  }
}

/// Toque longo numa playlist: editar, compartilhar ou excluir.
Future<void> playlistActions(BuildContext context, Playlist p) async {
  final nativa = appState.isNativa(p);
  final action = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (!nativa)
        ListTile(
          leading: const Icon(Icons.edit),
          title: const Text('Editar nome, foto, ícone e cor'),
          onTap: () => Navigator.pop(ctx, 'edit'),
        ),
        ListTile(
          leading: const Icon(Icons.share),
          title: const Text('Compartilhar como texto'),
          subtitle: const Text('Lista com links das cifras (WhatsApp)'),
          onTap: () => Navigator.pop(ctx, 'text'),
        ),
        ListTile(
          leading: const Icon(Icons.file_present),
          title: const Text('Compartilhar arquivo do Capotraste'),
          subtitle: const Text('Para importar em outro celular, com as cifras'),
          onTap: () => Navigator.pop(ctx, 'file'),
        ),
        if (!nativa)
        ListTile(
          leading: const Icon(Icons.delete_outline),
          title: const Text('Excluir playlist'),
          onTap: () => Navigator.pop(ctx, 'del'),
        ),
      ]),
    ),
  );
  if (action == null || !context.mounted) return;
  if (action == 'edit') {
    final d = await showPlaylistEditor(context, existing: p);
    if (d != null) {
      await appState.updatePlaylist(p.id,
          name: d.name,
          kind: d.kind,
          icon: d.icon,
          color: d.color,
          cover: d.cover);
    }
  } else if (action == 'text' || action == 'file') {
    try {
      if (action == 'text') {
        await sharePlaylistText(p);
      } else {
        await sharePlaylistFile(p);
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Não consegui compartilhar: $e')));
      }
    }
  } else {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Excluir "${p.name}"?'),
        content: const Text('As cifras continuam salvas no app.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Excluir')),
        ],
      ),
    );
    if (ok == true) await appState.deletePlaylist(p.id);
  }
}