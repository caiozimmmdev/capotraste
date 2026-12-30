import 'package:flutter/material.dart';

/// Marca ZimmmDev (desenho oficial, em vetor).
/// Regras: só preto e off-white, sem girar nem esticar. Claro no fundo
/// escuro, preto no fundo claro.
const zimmmClaro = Color(0xFFF2EDE3);
const zimmmEscuro = Color(0xFF0B0B0B);

/// Lê um desenho SVG simples (comandos M, L, H, V, C, Q e Z).
Path lerDesenho(String d) {
  final p = Path();
  double x = 0, y = 0;
  final num_ = RegExp(r'-?\d*\.?\d+');
  for (final m in RegExp(r'([MLHVCQZ])([^MLHVCQZ]*)').allMatches(d)) {
    final n =
        num_.allMatches(m[2]!).map((e) => double.parse(e[0]!)).toList();
    switch (m[1]) {
      case 'M':
      case 'L':
        for (var i = 0; i + 1 < n.length; i += 2) {
          x = n[i];
          y = n[i + 1];
          if (m[1] == 'M' && i == 0) {
            p.moveTo(x, y);
          } else {
            p.lineTo(x, y);
          }
        }
      case 'H':
        x = n.last;
        p.lineTo(x, y);
      case 'V':
        y = n.last;
        p.lineTo(x, y);
      case 'C':
        for (var i = 0; i + 5 < n.length; i += 6) {
          x = n[i + 4];
          y = n[i + 5];
          p.cubicTo(n[i], n[i + 1], n[i + 2], n[i + 3], x, y);
        }
      case 'Q':
        for (var i = 0; i + 3 < n.length; i += 4) {
          x = n[i + 2];
          y = n[i + 3];
          p.quadraticBezierTo(n[i], n[i + 1], x, y);
        }
      case 'Z':
        p.close();
    }
  }
  return p;
}

/// O Z da marca (caixa de 219 x 152).
final desenhoZ = lerDesenho('M58 0L192 0L98 94L219 94L161 152L27 152L121 58L0 58Z');

/// As letras "ZimmmDev", já na posição certa ao lado do Z
/// (Z + letras ocupam 961,8 x 152).
final desenhoZimmmDev = lerDesenho(
    'M258.5 106.8 306.4 41.1H332.0L284.0 106.8ZM258.5 121.6V106.8L272.5'
    ' 103.4H330.8V121.6ZM261.1 44.6V26.4H332.0V41.1L317.7 44.6ZM342.2 1'
    '21.6V56.0H362.8V121.6ZM352.5 47.0Q347.7 47.0 344.5 43.7Q341.4 40.5'
    ' 341.4 35.7Q341.4 30.9 344.5 27.6Q347.7 24.3 352.5 24.3Q357.4 24.3'
    ' 360.5 27.6Q363.6 30.9 363.6 35.7Q363.6 40.5 360.5 43.7Q357.4 47.0'
    ' 352.5 47.0ZM375.8 121.6V56.0H396.4V121.6ZM417.7 121.6V83.3Q417.7 '
    '78.4 414.7 75.6Q411.6 72.8 407.1 72.8Q404.0 72.8 401.6 74.1Q399.2 '
    '75.3 397.8 77.7Q396.4 80.0 396.4 83.3L388.4 79.8Q388.4 72.0 391.8 '
    '66.4Q395.2 60.8 401.0 57.8Q406.8 54.7 414.1 54.7Q420.9 54.7 426.4 '
    '57.8Q431.9 60.9 435.1 66.5Q438.4 72.0 438.4 79.7V121.6ZM459.7 121.'
    '6V83.3Q459.7 78.4 456.6 75.6Q453.6 72.8 449.1 72.8Q446.0 72.8 443.'
    '6 74.1Q441.1 75.3 439.7 77.7Q438.4 80.0 438.4 83.3L426.4 81.7Q426.'
    '8 73.4 430.4 67.3Q434.1 61.3 440.3 58.0Q446.4 54.7 454.1 54.7Q461.'
    '6 54.7 467.5 57.9Q473.4 61.0 476.9 66.9Q480.3 72.8 480.3 81.0V121.'
    '6ZM491.9 121.6V56.0H512.6V121.6ZM533.9 121.6V83.3Q533.9 78.4 530.8'
    ' 75.6Q527.8 72.8 523.3 72.8Q520.2 72.8 517.7 74.1Q515.3 75.3 513.9'
    ' 77.7Q512.6 80.0 512.6 83.3L504.5 79.8Q504.5 72.0 507.9 66.4Q511.3'
    ' 60.8 517.1 57.8Q522.9 54.7 530.2 54.7Q537.0 54.7 542.5 57.8Q548.0'
    ' 60.9 551.3 66.5Q554.5 72.0 554.5 79.7V121.6ZM575.8 121.6V83.3Q575'
    '.8 78.4 572.8 75.6Q569.8 72.8 565.2 72.8Q562.2 72.8 559.7 74.1Q557'
    '.3 75.3 555.9 77.7Q554.5 80.0 554.5 83.3L542.6 81.7Q542.9 73.4 546'
    '.6 67.3Q550.3 61.3 556.4 58.0Q562.6 54.7 570.3 54.7Q577.8 54.7 583'
    '.7 57.9Q589.6 61.0 593.0 66.9Q596.5 72.8 596.5 81.0V121.6ZM608.1 1'
    '21.6V56.0H628.7V121.6ZM650.0 121.6V83.3Q650.0 78.4 647.0 75.6Q644.'
    '0 72.8 639.4 72.8Q636.3 72.8 633.9 74.1Q631.5 75.3 630.1 77.7Q628.'
    '7 80.0 628.7 83.3L620.7 79.8Q620.7 72.0 624.1 66.4Q627.5 60.8 633.'
    '3 57.8Q639.1 54.7 646.4 54.7Q653.2 54.7 658.7 57.8Q664.2 60.9 667.'
    '4 66.5Q670.7 72.0 670.7 79.7V121.6ZM692.0 121.6V83.3Q692.0 78.4 68'
    '8.9 75.6Q685.9 72.8 681.4 72.8Q678.4 72.8 675.9 74.1Q673.4 75.3 67'
    '2.1 77.7Q670.7 80.0 670.7 83.3L658.7 81.7Q659.1 73.4 662.7 67.3Q66'
    '6.4 61.3 672.6 58.0Q678.8 54.7 686.5 54.7Q693.9 54.7 699.8 57.9Q70'
    '5.7 61.0 709.2 66.9Q712.6 72.8 712.6 81.0V121.6ZM737.2 121.6V112.5'
    'H764.6Q775.5 112.5 783.9 107.7Q792.2 102.9 796.9 94.5Q801.6 86.1 8'
    '01.6 75.1Q801.6 64.2 796.9 55.8Q792.2 47.4 783.8 42.6Q775.4 37.9 7'
    '64.6 37.9H737.5V28.8H764.8Q775.0 28.8 783.5 32.3Q792.1 35.7 798.5 '
    '42.0Q804.8 48.2 808.3 56.7Q811.9 65.1 811.9 75.2Q811.9 85.1 808.3 '
    '93.6Q804.8 102.1 798.5 108.4Q792.2 114.7 783.7 118.1Q775.1 121.6 7'
    '65.0 121.6ZM731.2 121.6V28.8H741.1V121.6ZM858.4 122.9Q848.9 122.9 '
    '841.3 118.6Q833.8 114.3 829.4 106.8Q825.0 99.3 825.0 89.8Q825.0 80'
    '.5 829.3 73.0Q833.6 65.5 841.0 61.2Q848.4 56.8 857.6 56.8Q866.3 56'
    '.8 873.0 60.8Q879.6 64.7 883.5 71.7Q887.3 78.6 887.3 87.6Q887.3 88'
    '.7 887.1 90.1Q887.0 91.5 886.7 93.4H831.7V85.4H881.5L878.1 88.3Q87'
    '8.2 81.3 875.7 76.3Q873.2 71.2 868.6 68.4Q863.9 65.6 857.4 65.6Q85'
    '0.5 65.6 845.3 68.6Q840.2 71.6 837.3 76.9Q834.4 82.3 834.4 89.5Q83'
    '4.4 96.8 837.4 102.4Q840.5 107.9 845.9 111.0Q851.4 114.0 858.6 114'
    '.0Q864.3 114.0 869.2 112.0Q874.0 109.9 877.4 105.7L883.6 112.0Q879'
    '.1 117.2 872.5 120.1Q865.9 122.9 858.4 122.9ZM924.4 121.6 895.1 58'
    '.2H905.6L930.4 113.7H924.4L949.3 58.2H959.4L930.0 121.6Z');

class _PintaZ extends CustomPainter {
  final Color cor;
  _PintaZ(this.cor);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 219);
    canvas.drawPath(
        desenhoZ,
        Paint()
          ..color = cor
          ..isAntiAlias = true);
  }

  @override
  bool shouldRepaint(_PintaZ old) => old.cor != cor;
}

/// O Z pequeno do canto direito das telas. Segue o tema (claro/escuro) e
/// não atrapalha os toques.
class ZDoCanto extends StatelessWidget {
  final double largura;
  final Color? cor;
  const ZDoCanto({super.key, this.largura = 17, this.cor});

  @override
  Widget build(BuildContext context) {
    final escuro = Theme.of(context).brightness == Brightness.dark;
    final c = cor ?? (escuro ? zimmmClaro : zimmmEscuro);
    return IgnorePointer(
      child: Semantics(
        label: 'ZimmmDev',
        child: CustomPaint(
          size: Size(largura, largura * 152 / 219),
          painter: _PintaZ(c.withValues(alpha: 0.7)),
        ),
      ),
    );
  }
}
