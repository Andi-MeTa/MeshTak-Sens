// Funkgerät getrennt: Warnton sofort und alle 2 Minuten, Versuche nach 3, 5, 10, 20 s, dann alle 30 s, bis es klappt.
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meshtak_sens/mesh/wiederverbinden.dart';

void main() {
  test('Pausen zwischen den Versuchen', () {
    expect([for (var i = 0; i < 7; i++) pauseVorVersuch(i).inSeconds], [3, 5, 10, 20, 30, 30, 30]);
  });

  test('verbindet von selbst neu und hört dann auf zu piepen', () {
    fakeAsync((fa) {
      var alarme = 0, versuche = 0;
      final w = Wiederverbinden(versuch: () async => ++versuche >= 4, alarm: () => alarme++);
      w.getrennt();
      expect(w.aktiv, isTrue);
      expect(alarme, 1);
      fa.elapse(const Duration(seconds: 3));
      expect(versuche, 1);
      fa.elapse(const Duration(seconds: 5 + 10 + 20));
      expect(versuche, 4);
      expect(w.aktiv, isFalse);
      fa.elapse(const Duration(minutes: 10));
      expect(alarme, 1);
      expect(versuche, 4);
    });
  });

  test('ohne Erfolg: Warnton alle 2 Minuten; „Trennen“ beendet alles', () {
    fakeAsync((fa) {
      var alarme = 0, versuche = 0;
      final w = Wiederverbinden(versuch: () async {
        versuche++;
        throw StateError('aus');
      }, alarm: () => alarme++);
      w.getrennt();
      w.getrennt(); // doppelt: nichts Neues
      fa.elapse(const Duration(minutes: 4, seconds: 1));
      expect(alarme, 3);
      expect(versuche, greaterThan(5));
      w.beenden();
      final v = versuche;
      fa.elapse(const Duration(minutes: 10));
      expect(versuche, v);
      expect(alarme, 3);
    });
  });
}
