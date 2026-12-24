import 'dart:io';
import 'dart:ui';

import 'package:flutter/services.dart';

/// Só no iPhone: a pasta do app Arquivos (ex.: iCloud Drive) onde o backup do
/// dia é salvo. Ela fica FORA do app, então não some se você desinstalar.
/// A parte nativa está em ios/Runner/AppDelegate.swift.
const _canal = MethodChannel('capotraste/pasta');

/// Nome da pasta escolhida, ou null se ainda não escolheu (ou se ela sumiu).
Future<String?> pastaDoBackup() => _canal.invokeMethod<String>('nome');

/// Abre o app Arquivos para escolher a pasta. Null = cancelou.
Future<String?> escolherPastaDoBackup() =>
    _canal.invokeMethod<String>('escolher');

/// Grava o arquivo na pasta e apaga os mais antigos. Devolve o nome da pasta,
/// ou null se nenhuma foi escolhida.
Future<String?> gravarNaPasta(String nome, String dados,
        {required String prefixo, required int manter}) =>
    _canal.invokeMethod<String>('gravar', {
      'nome': nome,
      'dados': dados,
      'prefixo': prefixo,
      'manter': manter,
    });

/// O iOS 26 exige dizer de que ponto da tela a folha de compartilhar sai.
/// No Android não muda nada (null).
Rect? get origemDoCompartilhar {
  if (!Platform.isIOS) return null;
  final v = PlatformDispatcher.instance.views.first;
  final t = v.physicalSize / v.devicePixelRatio;
  return Rect.fromLTWH(t.width / 2 - 1, t.height / 2 - 1, 2, 2);
}
