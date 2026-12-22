// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/foundation.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'warnungen.dart';

/// Jede Push-Meldung für diese App zählt hoch (main.dart, RosenwegPush);
/// die offene App lädt dann die Warnungen neu.
final neueWarnungen = ValueNotifier<int>(0);

/// Kann dieses Gerät Push für Warnungen bekommen? Nicht auf geteilten
/// Telefonen, Stationen und im Browser: dort nur die Anzeige in der App.
bool pushMoeglich(RosenwegSitzung s) => !kIsWeb && !s.geteiltesTelefon && !RosenwegStation.erkannt;

/// Warnungen und eigene Wahl für die Seiten.
class WarnQuelle extends ChangeNotifier {
  WarnQuelle({required this.sitzung, WarnApi? api}) : api = api ?? WarnApi(sitzung.api);

  final RosenwegSitzung sitzung;
  final WarnApi api;

  WarnLage _lage = const WarnLage();
  List<Warnung> _test = const [];
  WarnWahl _wahl = const WarnWahl();
  bool _wahlGeladen = false;
  bool _geladen = false;
  Object? _fehler;

  WarnLage get lage => _lage;
  WarnWahl get wahl => _wahl;
  bool get wahlGeladen => _wahlGeladen;
  bool get geladen => _geladen;
  Object? get fehler => _fehler;

  /// Was die App zeigt: amtliche Warnungen, dazu eine eigene Probewarnung.
  List<Warnung> get warnungen => [..._test, ..._lage.warnungen];

  Warnung? finden(String id) {
    for (final w in warnungen) {
      if (w.id == id) return w;
    }
    return null;
  }

  /// Liste (öffentlich) und eigene Wahl neu laden. Ist die Wahl noch nie
  /// gespeichert, speichert die App die Vorgabe: so kennt der Server die
  /// Person auch ohne FCM-Gerät (eigene Verbindung).
  Future<void> auffrischen() async {
    try {
      _lage = await api.lage();
      _fehler = null;
    } catch (e) {
      _fehler = e;
    }
    _geladen = true;
    notifyListeners();
    try {
      final w = await api.wahl();
      _wahl = w.wahl;
      _test = w.test;
      _wahlGeladen = true;
      if (!w.gespeichert && pushMoeglich(sitzung)) await api.wahlSpeichern(_wahl);
    } catch (e) {
      Protokoll.schreiben('Wetterwarnungen: Wahl laden', e);
    }
    notifyListeners();
  }

  /// Neue Wahl speichern; bei einem Fehler bleibt die alte und der Fehler
  /// geht an die Einstellung (zeigt ihn und springt zurück).
  Future<void> wahlSetzen(WarnWahl neu) async {
    final alt = _wahl;
    _wahl = neu;
    notifyListeners();
    try {
      await api.wahlSpeichern(neu);
    } catch (_) {
      _wahl = alt;
      notifyListeners();
      rethrow;
    }
  }
}
