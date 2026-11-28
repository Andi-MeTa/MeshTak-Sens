// Kleines Protokoll der App (die letzten Zeilen, zum Nachsehen in „Funk-Protokoll“).
import 'package:flutter/foundation.dart';

final protokollZeilen = ValueNotifier<List<String>>(const []);

void protokoll(String text) {
  final t = DateTime.now();
  String p(int n) => n.toString().padLeft(2, '0');
  final z = '${p(t.hour)}:${p(t.minute)}:${p(t.second)}  $text';
  debugPrint('[sens] $z');
  final l = [z, ...protokollZeilen.value];
  protokollZeilen.value = l.length > 200 ? l.sublist(0, 200) : l;
}
