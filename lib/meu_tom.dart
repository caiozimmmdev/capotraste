import 'package:flutter/material.dart';

import 'shared_playlists.dart' show corTraste;

/// "+2", "-3" ou "original".
String nomeDoTom(int st) => st == 0
    ? 'original'
    : st > 0
        ? '+$st'
        : '$st';

/// Botão pequeno e amarelo do tom que você salvou para a música.
/// Sem tom salvo: só o contorno. Salvo: contorno e o número. Tocando no seu
/// tom: cheio.
class BotaoMeuTom extends StatelessWidget {
  final int? salvo;
  final int atual;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  const BotaoMeuTom({
    super.key,
    required this.salvo,
    required this.atual,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final escuro = Theme.of(context).brightness == Brightness.dark;
    final s = salvo;
    final ligado = s != null && s == atual;
    final salvar = s == null && atual != 0;
    // amarelo sobre fundo claro não dá para ler: ali o texto fica escuro
    final cor = ligado || !escuro ? Colors.black87 : corTraste;
    final texto = salvar
        ? 'Salvar tom'
        : s == null
            ? 'Meu tom'
            : 'Meu tom ${nomeDoTom(s)}';
    return Semantics(
      button: true,
      selected: ligado,
      child: Material(
        color: ligado
            ? corTraste
            : corTraste.withValues(alpha: s == null ? 0.0 : 0.18),
        shape: StadiumBorder(side: BorderSide(color: corTraste, width: 1.5)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 9, vertical: 7),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(s == null ? Icons.star_border : Icons.star,
                  size: 15, color: cor),
              SizedBox(width: 4),
              Text(texto,
                  maxLines: 1,
                  style: TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w700, color: cor)),
            ]),
          ),
        ),
      ),
    );
  }
}
