// Kurze Hinweise als Streifen direkt unter der Titelleiste (wie in MeshTAK – nie unten, nie SnackBar).
import 'dart:async';

import 'package:flutter/material.dart';

import 'theme.dart';

final _hinweis = ValueNotifier<String?>(null);
Timer? _weg;

void zeigeHinweis(String text, {Duration dauer = const Duration(seconds: 5)}) {
  _hinweis.value = text;
  _weg?.cancel();
  _weg = Timer(dauer, () => _hinweis.value = null);
}

class HinweisStreifen extends StatelessWidget {
  const HinweisStreifen({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String?>(
        valueListenable: _hinweis,
        builder: (context, t, _) => AnimatedSize(
          duration: const Duration(milliseconds: 200),
          child: t == null
              ? const SizedBox(width: double.infinity)
              : Material(
                  color: navyRaised,
                  child: InkWell(
                    onTap: () => _hinweis.value = null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      child: Row(children: [
                        const Icon(Icons.info_outline, color: orangeSoft, size: 20),
                        const SizedBox(width: 10),
                        Expanded(child: Text(t, style: const TextStyle(color: Colors.white, fontSize: 15))),
                      ]),
                    ),
                  ),
                ),
        ),
      );
}
