// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/widgets.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'app.dart';
import 'attrappe.dart';
import 'seiten/haupt.dart';
import 'warn_quelle.dart';
import 'warnungen.dart';

/// Abfrage im Hintergrund (Android WorkManager, iOS BGAppRefreshTask): eigener
/// Isolate, meldet still mit der bestehenden Anmeldung an. Zeigt neue
/// Unwetterwarnungen nach der eigenen Wahl ([warnAbfrage]).
@pragma('vm:entry-point')
void hintergrund() => HintergrundAbfrage.ausfuehren(appAngaben, warnAbfrage);

/// rosenwegStarten (rosenweg_basis): Logdatei, Fehlerfang, Anmeldung
/// (Anmeldeschirm mit Karte, QR, Konto; an Stationen still per Kerberos;
/// auf geteilten Telefonen ueber Rosenweg Geraet) und der Updater
/// (aus auf Rosenweg-Stationen, Android, iOS). Erst danach kommt [Haupt].
///
/// push: Meldungen ueber FCM, sonst eigene Verbindung (rosenweg_basis
/// docs/push.md, Regel: FCM aus -> automatisch MQTT). Jede Meldung (neue
/// oder hoehere Warnung, Entwarnung) stoesst die Abfrage sofort an; bei
/// offener App laedt das Warnband neu ([neueWarnungen]).
///
/// Am Computer: Meldungen auch bei geschlossener App, wenn eingeschaltet
/// (DesktopMeldungen, Einstellungen; nicht an Stationen).
Future<void> main(List<String> args) async {
  final a = attrappe ? Attrappe(ausfall: attrappeAusfall) : null;
  if (a == null) {
    WidgetsFlutterBinding.ensureInitialized();
    await DesktopMeldungen.einrichten(appAngaben, warnAbfrage, args: args);
  }
  rosenwegStarten(
    appAngaben,
    (sitzung) => Haupt(
      sitzung: sitzung,
      echtzeit: a?.echtzeit(),
      hintergrund: a != null ? null : () => HintergrundAbfrage.anmelden(appAngaben, hintergrund),
    ),
    sitzung: a != null ? RosenwegSitzung(appAngaben, transport: a) : null,
    push: a != null ? null : RosenwegPush(beiNachricht: (_) => neueWarnungen.value++),
  );
}
