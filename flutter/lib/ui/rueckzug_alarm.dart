// Rückzug von der Atemschutzüberwachung befohlen: über jedem Bildschirm vollflächig rot blinkend, groß „RÜCKZUG“.
// Ton und Vibration wiederholen sich alle 3 Sekunden (PaGeraet.tick), bis der Träger „Verstanden“ drückt.
// Bedeutung nicht nur über Farbe: Symbol und Text.
import 'package:flutter/material.dart';

import '../app.dart';
import 'theme.dart';

class RueckzugAlarm extends StatelessWidget {
  final Widget child;
  const RueckzugAlarm({super.key, required this.child});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: geraet,
        builder: (context, _) => Stack(children: [
          child,
          if (geraet.rueckzugBefohlen) const Positioned.fill(child: RueckzugVollbild()),
        ]),
      );
}

class RueckzugVollbild extends StatefulWidget {
  const RueckzugVollbild({super.key});
  @override
  State<RueckzugVollbild> createState() => _RueckzugVollbildState();
}

class _RueckzugVollbildState extends State<RueckzugVollbild> with SingleTickerProviderStateMixin {
  late final _blink = AnimationController(vsync: this, duration: const Duration(milliseconds: 500))..repeat(reverse: true);

  @override
  void dispose() {
    _blink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Material(
        child: AnimatedBuilder(
          animation: _blink,
          builder: (context, child) => ColoredBox(color: Color.lerp(red, const Color(0xFF5C0B0B), _blink.value)!, child: child),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Spacer(),
                const Icon(Icons.campaign, color: Colors.white, size: 120),
                const SizedBox(height: 12),
                const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('RÜCKZUG', maxLines: 1, style: TextStyle(color: Colors.white, fontSize: 72, fontWeight: FontWeight.w900, letterSpacing: 2)),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Die Atemschutzüberwachung ruft den Trupp zurück.\nSofort den Rückweg antreten.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                SizedBox(
                  height: 72,
                  child: FilledButton.icon(
                    onPressed: geraet.rueckzugQuittieren,
                    style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: red),
                    icon: const Icon(Icons.check_circle, color: red, size: 32),
                    label: const Text('Verstanden', style: TextStyle(color: red, fontSize: 24, fontWeight: FontWeight.w800)),
                  ),
                ),
                const SizedBox(height: 8),
                const Text('Ton und Vibration hören erst damit auf.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white)),
              ]),
            ),
          ),
        ),
      );
}
