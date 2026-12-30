import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'marca_zimmmdev.dart';

/// Abertura "Morde o nome": o nome aparece branco, o capotraste desce aberto,
/// morde o "t", o amarelo corre pelo resto da palavra e ele sobe para o lugar
/// da logo. No fim entra "by ZimmmDev".
///
/// [t] é o tempo em segundos. A abertura termina em [duracaoAbertura].
const duracaoAbertura = 3.3;

const _amarelo = Color(0xFFFFAE0A);
const _branco = Color(0xFFFFFFFF);
const _preto = Color(0xFF000000);

// ---- o capotraste da logo, em vetor (caixa de 1384 x 1136) ----
const _eixo = Offset(903, 147);
final _costas = lerDesenho('M52 764C20 760 -4 725 4 680C20 610 230 385 480 212C610 128 700 80 800 28C870 -6 950 -6 1015 20C1090 50 1150 90 1200 145L1100 160L700 170L300 420L90 640Z');
final _arco = lerDesenho('M70 756C55 770 12 750 12 700C14 640 120 520 262 392C400 270 540 180 660 126C705 105 745 88 790 74L1010 64C1075 78 1135 95 1190 134C1275 200 1345 295 1380 385C1392 440 1365 473 1328 473C1300 472 1288 455 1275 432C1215 318 1130 225 1025 186L780 200C690 232 600 280 505 348C350 460 200 625 70 756Z');
final _borracha = lerDesenho('M378 535Q405 511 430 535L456 562Q478 587 454 612L168 880Q140 908 110 882L95 868Q70 840 97 812Z');
final _corpo = lerDesenho('M846 262L980 262C978 420 1030 510 1085 590C1120 640 1140 690 1138 742C1130 860 1010 1010 842 1130Q820 1142 803 1122L772 1075Q760 1050 778 1034L822 996L865 955C930 885 985 820 987 755C985 690 940 645 885 625Q858 618 862 602Q868 588 890 587C903 550 900 480 890 420C880 350 868 300 846 290Z');
final _sapata = lerDesenho('M822 690Q838 682 848 696L864 725Q870 740 856 750L692 850Q678 858 668 844L652 815Q646 800 660 790Z');
final _haste = lerDesenho('M716 832L766 802L880 975L835 1015Z');
final _anel = Path()
  ..fillType = PathFillType.evenOdd
  ..addOval(Rect.fromCircle(center: _eixo, radius: 144))
  ..addOval(Rect.fromCircle(center: _eixo, radius: 86));

Path _mola(double k, double w, double ex, double ey) {
  const y0 = 268.0;
  double y(double v) => y0 + (v - y0) * k;
  final p = Path()..moveTo(838, y0);
  p.cubicTo(828, y(310), 800, y(345), 760, y(368));
  for (var i = 0; i < 3; i++) {
    final b = y(356.0 + 124 * i);
    final q = i == 1 ? w : w * .5;
    p.cubicTo(700 + q, b + 44 * k, 598 + q, b + 36 * k, 600 + q, b);
    p.cubicTo(602 + q, b - 46 * k, 720 + q, b - 48 * k, 780 + q, b - 8 * k);
    p.cubicTo(830 + q, b + 28 * k, 830 + q, b + 76 * k, 795 + q * .5,
        b + (i < 2 ? 108 : 98) * k);
    if (i < 2) {
      p.quadraticBezierTo(782, b + 128 * k, 755 + q * .5, b + 136 * k);
    }
  }
  final ly = y(702);
  p.cubicTo(850, ly - 62 * k, 812, ly - 34 * k, 772, ly - 18);
  p.cubicTo(716, ly + 4, 660, ly + 14, ex, ey);
  return p;
}

/// Desenha o capotraste. [aberto] em radianos; [balanco] mexe a mola;
/// [contorno] é a borda preta que separa ele das letras.
void _capotraste(Canvas c, double aberto, double balanco, double contorno) {
  final d = aberto * 140;
  final sx = -.52 * d * .6, sy = -.85 * d * .6; // a sapata sobe com o aperto
  final mola = _mola(1 - d / 520, balanco, 688 + sx, 772 + sy);
  final sapata = _sapata.shift(Offset(sx, sy));
  final haste = _haste.shift(Offset(sx, sy));

  void noBraco(void Function() f) {
    c.save();
    c.translate(_eixo.dx, _eixo.dy);
    c.rotate(aberto);
    c.translate(-_eixo.dx, -_eixo.dy);
    f();
    c.restore();
  }

  Paint traco(Color cor, double w) => Paint()
    ..color = cor
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  if (contorno > .5) {
    final b = traco(_preto, contorno);
    for (final p in [sapata, haste, _corpo, _anel]) {
      c.drawPath(p, b);
    }
    c.drawPath(mola, traco(_preto, 28 + contorno));
    noBraco(() {
      for (final p in [_costas, _arco, _borracha]) {
        c.drawPath(p, b);
      }
    });
  }
  final w = Paint()..color = _branco;
  for (final p in [sapata, haste, _corpo]) {
    c.drawPath(p, w);
  }
  c.drawPath(mola, traco(_branco, 28));
  noBraco(() {
    c.drawPath(_costas, w);
    c.drawPath(_arco, Paint()..color = _amarelo);
    c.drawPath(_borracha, w);
  });
  c.drawCircle(_eixo, 86, Paint()..color = _preto);
  c.drawPath(_anel, w);
}

// ---- tempo ----
double _pr(double t, double a, double b) =>
    ((t - a) / (b - a)).clamp(0.0, 1.0).toDouble();
double _mix(double a, double b, double p) => a + (b - a) * p;
double _sai(double p) => 1 - math.pow(1 - p, 3).toDouble();
double _vaiVem(double p) =>
    p < .5 ? 4 * p * p * p : 1 - math.pow(-2 * p + 2, 3) / 2;
double _passa(double p) =>
    1 + 2.7 * math.pow(p - 1, 3) + 1.7 * math.pow(p - 1, 2);
double _treme(double t, double f, double d) =>
    t < 0 ? 0 : math.sin(t * f) * math.exp(-t * d);

/// Pedaços do nome dentro da imagem (550 x 101): Ca, p, o, t, ra, ste.
const _letras = [
  (0.0, 137.0),
  (142.0, 210.0),
  (210.0, 276.0),
  (276.0, 315.0),
  (315.0, 409.0),
  (409.0, 550.0),
];

class PintaAbertura extends CustomPainter {
  final Animation<double> tempo; // 0 a 1
  final ui.Image nome; // assets/logo_word_dark.png
  final double rodape; // altura da barra do sistema embaixo
  PintaAbertura(this.tempo, this.nome, {this.rodape = 0})
      : super(repaint: tempo);

  @override
  void paint(Canvas c, Size size) {
    final t = tempo.value * duracaoAbertura;
    final w = size.width, h = size.height;
    c.clipRect(Offset.zero & size);
    c.drawRect(Offset.zero & size, Paint()..color = _preto);

    const morde = 1.08;
    const larguraLogo = 168.0, alturaNome = 38.0;
    final logo = Offset(w / 2, h * .4);
    final yNome = h * .4 + 88;
    final sobe = _vaiVem(_pr(t, 1.62, 2.08));
    final grande = math.min(w * .8, 315) / 550 * 101;
    final hn = _mix(grande, alturaNome, sobe), s = hn / 101;
    final x0 = w / 2 - 275 * s;
    final yc = _mix(h * .5, yNome + alturaNome / 2, sobe);

    // 1. o nome (branco; o amarelo corre a partir da mordida)
    for (var i = 0; i < _letras.length; i++) {
      final (a, b) = _letras[i];
      final p = _pr(t, .05 + i * .05, .4 + i * .05);
      if (p <= 0) continue;
      final meio = (a + b) / 2;
      final q = t - morde - (meio - 296).abs() / 1500;
      final pulo = q > 0 && t < 2 ? _treme(q, 24, 7) * -20 : 0.0;
      final lado = meio < 276 ? -1 : (meio < 313 ? 0 : 1);
      final abre = (lado < 0 ? -31 : 22) *
              lado.abs() *
              _vaiVem(_pr(t, .6, .95)) *
              (1 - sobe) +
          (t < morde
              ? 0
              : math.exp(-(t - morde) * 5) * _treme(t - morde, 40, 3) * -5 * lado);
      final src = Rect.fromLTRB(a, 0, b, nome.height.toDouble());
      final dst = Rect.fromCenter(
          center: Offset(x0 + meio * s + abre, yc + (1 - _sai(p)) * 26 + pulo),
          width: (b - a) * s,
          height: hn);
      final alfa = (p * 2).clamp(0.0, 1.0).toDouble();
      final cor = lado < 0 ? 0.0 : (q * 9).clamp(0.0, 1.0).toDouble();
      if (cor < 1) {
        c.drawImageRect(
            nome,
            src,
            dst,
            Paint()
              ..filterQuality = FilterQuality.medium
              ..colorFilter = ColorFilter.mode(
                  _branco.withValues(alpha: alfa), BlendMode.srcIn));
      }
      if (cor > 0) {
        c.drawImageRect(
            nome,
            src,
            dst,
            Paint()
              ..filterQuality = FilterQuality.medium
              ..color = _branco.withValues(alpha: cor));
      }
    }

    // 2. o capotraste desce aberto, morde e sobe para o lugar da logo
    if (t > .38) {
      final desce = _vaiVem(_pr(t, .4, .92));
      final aberto = .4 *
          (t < morde
              ? _passa(_pr(t, .45, .7))
              : 1 -
                  math.pow(_pr(t, morde - .02, morde + .08), 3) +
                  (t > morde + .08 ? .09 * _treme(t - morde - .08, 34, 8) : 0));
      final lw = _mix(190, larguraLogo, sobe), sc = lw / 1384;
      final giro = _mix(-.8, 0, _passa(_pr(t, 1.66, 2.16)));
      final batida = _treme(t - morde - .05, 46, 9) * 6;
      const boca = Offset(462, 770); // meio da boca do capotraste
      final arco = math.sin(sobe * math.pi);
      final ax = _mix(x0 + 296 * s, logo.dx - larguraLogo / 2 + boca.dx * sc,
              sobe) +
          arco * 18;
      final ay = _mix(_mix(-190, yc - 6, desce) + batida,
              logo.dy - 1136 * sc / 2 + boca.dy * sc, sobe) -
          arco * 26;
      c.save();
      c.translate(ax, ay);
      c.rotate(giro);
      c.scale(sc);
      c.translate(-boca.dx, -boca.dy);
      _capotraste(
          c,
          aberto,
          t > morde
              ? _treme(t - morde, 38, 5) * 46 + _treme(t - 2.08, 38, 6) * 36
              : 0,
          52 * (1 - sobe));
      c.restore();
    }

    // 3. a onda da batida
    final o = _pr(t, morde + .05, morde + .6);
    if (o > 0 && o < 1) {
      c.drawCircle(
          Offset(x0 + 296 * s, yc),
          w * .85 * _sai(o),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 10 * (1 - o) + 1
            ..color = _amarelo.withValues(alpha: (1 - o) * .9));
    }

    _texto(c, 'suas cifras, seu jeito', 14.5, const Color(0xFFA8A8A8),
        _pr(t, 2.15, 2.4), Offset(w / 2, yNome + 57), centro: true);
    _assina(c, w, h - math.max(86, rodape + 52), t - 2.15);
  }

  /// "by" + as duas metades do Z se encaixam + ZimmmDev.
  void _assina(Canvas c, double w, double y, double t) {
    if (t <= 0) return;
    const alt = 21.0, s = alt / 152, by = 26.0;
    const larg = 961.8 * s;
    final x = w / 2 - (larg + by) / 2;
    _texto(c, 'by', 17, zimmmClaro, _sai(_pr(t, .28, .55)),
        Offset(x - 2, y + alt / 2 - 1));
    final p = Paint()..color = zimmmClaro.withValues(alpha: _pr(t, 0, .2));
    c.save();
    c.translate(x + by, y);
    c.scale(s);
    final e = _passa(_pr(t, 0, .45));
    for (final m in [-1, 1]) {
      c.save();
      c.translate(m * (1 - e) * 900, 0);
      c.clipRect(Rect.fromLTWH(-20, m < 0 ? -9 : 76, 260, 85));
      c.drawPath(desenhoZ, p);
      c.restore();
    }
    final q = _sai(_pr(t, .35, .7));
    c.clipRect(Rect.fromLTWH(236, -40, 740 * q, 240));
    c.translate(-60 * (1 - q), 0);
    c.drawPath(desenhoZimmmDev, p);
    c.restore();
  }

  void _texto(Canvas c, String txt, double tam, Color cor, double alfa,
      Offset em, {bool centro = false}) {
    if (alfa <= 0) return;
    final tp = TextPainter(
        text: TextSpan(
            text: txt,
            style: TextStyle(
                fontSize: tam,
                fontFamily: 'Roboto',
                color: cor.withValues(alpha: alfa))),
        textDirection: TextDirection.ltr)
      ..layout();
    tp.paint(c, em - Offset(centro ? tp.width / 2 : 0, tp.height / 2));
    tp.dispose();
  }

  @override
  bool shouldRepaint(PintaAbertura old) =>
      old.tempo != tempo || old.nome != nome || old.rodape != rodape;
}
