// Manometer zum Drehen: Mit dem Finger am Drehring im Kreis wischen – im Uhrzeigersinn mehr Druck, dagegen weniger.
// Je 6 Grad Drehung genau 1 bar (eine ganze Umdrehung = 60 bar), damit es nicht zu empfindlich ist.
// Jeder bar gibt einen kleinen Klick (Vibration).
import 'dart:math';

import 'package:flutter/material.dart';

import '../pa/atmung.dart';
import 'theme.dart';

const gradProBar = 6.0;
const skalaMax = 400;

class Manometer extends StatefulWidget {
  final int bar;
  final ValueChanged<int> onDruck;
  final bool gesperrt;
  const Manometer({super.key, required this.bar, required this.onDruck, this.gesperrt = false});
  @override
  State<Manometer> createState() => _ManometerState();
}

class _ManometerState extends State<Manometer> {
  double? _winkel; // letzter Fingerwinkel
  double _rest = 0; // noch nicht verbuchte Drehung in Grad
  double _ring = 0; // Drehung des Rings (nur für die Anzeige)
  int _bar = 0; // Druck während des Drehens (das Gerät meldet sich erst im nächsten Bild zurück)

  double _w(Offset p, Size s) => atan2(p.dy - s.height / 2, p.dx - s.width / 2);

  void _start(Offset p, Size s) {
    _winkel = _w(p, s);
    _rest = 0;
    _bar = widget.bar;
  }

  void _drehen(Offset p, Size s) {
    final w = _w(p, s), alt = _winkel;
    if (alt == null) return;
    var d = w - alt;
    if (d > pi) d -= 2 * pi;
    if (d < -pi) d += 2 * pi;
    _winkel = w;
    final grad = d * 180 / pi;
    _rest += grad;
    setState(() => _ring += d);
    final schritte = ((_rest + (_rest > 0 ? 1e-6 : -1e-6)) / gradProBar).truncate();
    if (schritte != 0) {
      _rest -= schritte * gradProBar;
      _bar = (_bar + schritte).clamp(0, skalaMax);
      widget.onDruck(_bar);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final g = min(c.maxWidth, c.maxHeight.isFinite ? c.maxHeight : c.maxWidth);
        final size = Size(g, g);
        return Center(
          child: Semantics(
            label: 'Manometer',
            value: '${widget.bar} bar',
            child: GestureDetector(
              onPanStart: widget.gesperrt ? null : (d) => _start(d.localPosition, size),
              onPanUpdate: widget.gesperrt ? null : (d) => _drehen(d.localPosition, size),
              onPanEnd: (_) => _winkel = null,
              child: CustomPaint(size: size, painter: _Zifferblatt(widget.bar, _ring, widget.gesperrt)),
            ),
          ),
        );
      });
}

class _Zifferblatt extends CustomPainter {
  final int bar;
  final double ring;
  final bool gesperrt;
  _Zifferblatt(this.bar, this.ring, this.gesperrt);

  static const _start = 135 * pi / 180, _bogen = 270 * pi / 180;
  double _wBar(num b) => _start + _bogen * (b.clamp(0, skalaMax) / skalaMax);

  @override
  void paint(Canvas canvas, Size s) {
    final m = s.center(Offset.zero), r = s.width / 2;
    // Drehring mit Riffeln (dreht sich mit dem Finger)
    canvas.drawCircle(m, r, Paint()..color = gesperrt ? muted : navy);
    final riffel = Paint()
      ..color = navyRaised
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 48; i++) {
      final w = ring + i * 2 * pi / 48;
      canvas.drawLine(m + Offset(cos(w), sin(w)) * (r * 0.90), m + Offset(cos(w), sin(w)) * (r * 0.98), riffel);
    }
    // Zifferblatt
    final rb = r * 0.86;
    canvas.drawCircle(m, rb, Paint()..color = card);
    canvas.drawCircle(m, rb, Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2);
    // rote Zone 0–55 bar (Restdruck), mit Schrift „RÜCKZUG“ – Bedeutung nicht nur über Farbe
    final zone = Rect.fromCircle(center: m, radius: rb * 0.64);
    canvas.drawArc(zone, _wBar(0), _wBar(restdruck) - _wBar(0), false, Paint()
      ..color = red
      ..style = PaintingStyle.stroke
      ..strokeWidth = rb * 0.08);
    // Skala: Striche alle 10 bar, Zahlen alle 100 außen um die Striche – so überdeckt der Zeiger nie eine Zahl
    for (var b = 0; b <= skalaMax; b += 10) {
      final w = _wBar(b), lang = b % 50 == 0;
      final a = m + Offset(cos(w), sin(w)) * (rb * (lang ? 0.54 : 0.60)), e = m + Offset(cos(w), sin(w)) * (rb * 0.68);
      canvas.drawLine(a, e, Paint()
        ..color = ink
        ..strokeWidth = lang ? 3 : 1.5);
      if (b % 100 == 0) {
        _text(canvas, '$b', m + Offset(cos(w), sin(w)) * (rb * 0.82), rb * 0.11, ink, FontWeight.w700);
      }
    }
    _text(canvas, 'RÜCKZUG', m + Offset(cos(_wBar(28)), sin(_wBar(28))) * (rb * 0.34), rb * 0.06, red, FontWeight.w800);
    _text(canvas, 'bar', m + Offset(0, rb * 0.66), rb * 0.09, muted, FontWeight.w600);
    // Zeiger
    final wz = _wBar(bar);
    final zeiger = Paint()
      ..color = bar < restdruck ? red : orange
      ..strokeWidth = rb * 0.045
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(m - Offset(cos(wz), sin(wz)) * (rb * 0.12), m + Offset(cos(wz), sin(wz)) * (rb * 0.66), zeiger);
    canvas.drawCircle(m, rb * 0.07, Paint()..color = navy);
    // Zahl groß in der Mitte unten
    _text(canvas, '$bar', m + Offset(0, rb * 0.42), rb * 0.30, bar < restdruck ? red : navy, FontWeight.w800);
  }

  void _text(Canvas c, String t, Offset mitte, double groesse, Color farbe, FontWeight w) {
    final tp = TextPainter(text: TextSpan(text: t, style: TextStyle(fontFamily: 'Roboto', fontSize: groesse, color: farbe, fontWeight: w)), textDirection: TextDirection.ltr)..layout();
    tp.paint(c, mitte - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(_Zifferblatt o) => o.bar != bar || o.ring != ring || o.gesperrt != gesperrt;
}
