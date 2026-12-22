// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../warn_quelle.dart';
import '../warnungen.dart';

/// Einstellungen „Unwetterwarnungen“ (Entscheide Stefan 22.12.2026): ab
/// Stufe (Vorgabe 3), jede Gefahrenart einzeln (Vorgabe alle), Nachtruhe für
/// Stufe 1–3 (Vorgabe aus; ab Stufe 4 immer). Gespeichert auf dem Server:
/// gilt auf allen Geräten der Person, der Server schickt Push danach.
///
/// Auf geteilten Telefonen, Stationen und im Browser gibt es keinen Push,
/// dort steht nur ein Hinweis (die Warnung zeigt die App trotzdem).
class WarnEinstellungen extends StatelessWidget {
  const WarnEinstellungen({super.key, required this.quelle});
  final WarnQuelle quelle;

  static const _stufen = {
    1: 'ab Stufe 1 (alle Hinweise)',
    2: 'ab Stufe 2 – mässige Gefahr',
    3: 'ab Stufe 3 – erhebliche Gefahr',
    4: 'ab Stufe 4 – grosse Gefahr',
    5: 'nur Stufe 5 – sehr grosse Gefahr',
  };
  static const _von = {'20:00': '20:00', '21:00': '21:00', '22:00': '22:00', '23:00': '23:00', '00:00': '00:00'};
  static const _bis = {'05:00': '05:00', '06:00': '06:00', '06:30': '06:30', '07:00': '07:00', '08:00': '08:00', '09:00': '09:00'};

  Map<String, String> _mit(Map<String, String> m, String wert) => m.containsKey(wert) ? m : {...m, wert: wert};

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: quelle,
        builder: (context, _) {
          if (!pushMoeglich(quelle.sitzung)) {
            return const EinstellungsAbschnitt(
              titel: 'Unwetterwarnungen',
              symbol: Icons.warning_amber_outlined,
              zeilen: [
                Padding(
                  padding: EdgeInsets.all(12),
                  child: Hinweis('Auf diesem Gerät zeigt die App amtliche Warnungen nur an (oben auf „Jetzt“). '
                      'Meldungen bekommst du auf deinem eigenen Handy oder Computer mit Rosenweg Wetter.'),
                ),
              ],
            );
          }
          final w = quelle.wahl;
          final bereit = quelle.wahlGeladen;
          Future<void> setzen(WarnWahl neu) => quelle.wahlSetzen(neu);
          return Column(children: [
            EinstellungsAbschnitt(
              titel: 'Unwetterwarnungen',
              symbol: Icons.warning_amber_outlined,
              erklaerung: 'Amtliche Warnungen für Kaiseraugst von MeteoSchweiz (über MeteoAlarm) und vom BAFU. '
                  'Die Wahl gilt auf allen deinen Geräten.',
              zeilen: [
                EinstellungsAuswahl<int>(
                  key: const Key('wahl-stufe'),
                  titel: 'Melden',
                  symbol: Icons.stacked_bar_chart,
                  wert: w.abStufe,
                  optionen: _stufen,
                  onChanged: bereit ? (v) => setzen(w.mit(abStufe: v)) : null,
                ),
                EinstellungsSchalter(
                  key: const Key('wahl-ruhe'),
                  titel: 'Nachtruhe',
                  untertitel: 'Stufe 1 bis 3 erst nach der Nachtruhe melden. Ab Stufe 4 kommt die Warnung immer sofort.',
                  symbol: Icons.bedtime_outlined,
                  wert: w.ruhe,
                  onChanged: bereit ? (v) => setzen(w.mit(ruhe: v)) : null,
                ),
                if (w.ruhe) ...[
                  EinstellungsAuswahl<String>(
                    key: const Key('wahl-ruhe-von'),
                    titel: 'Nachtruhe von',
                    wert: w.ruheVon,
                    optionen: _mit(_von, w.ruheVon),
                    onChanged: bereit ? (v) => setzen(w.mit(ruheVon: v)) : null,
                  ),
                  EinstellungsAuswahl<String>(
                    key: const Key('wahl-ruhe-bis'),
                    titel: 'Nachtruhe bis',
                    wert: w.ruheBis,
                    optionen: _mit(_bis, w.ruheBis),
                    onChanged: bereit ? (v) => setzen(w.mit(ruheBis: v)) : null,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            EinstellungsAbschnitt(
              titel: 'Gefahren',
              symbol: Icons.tune,
              erklaerung: 'Ausgeschaltete Gefahren meldet die App nicht. Angezeigt werden alle Warnungen.',
              zeilen: [
                for (final e in gefahrenArten.entries)
                  EinstellungsSchalter(
                    key: Key('wahl-art-${e.key}'),
                    titel: e.value,
                    symbol: gefahrSymbol(e.key),
                    wert: w.artAn(e.key),
                    onChanged: bereit ? (v) => setzen(w.artSetzen(e.key, v)) : null,
                  ),
              ],
            ),
            if (quelle.sitzung.rechte.stand?.alles == true) ...[
              const SizedBox(height: 12),
              EinstellungsAbschnitt(
                titel: 'Technik',
                symbol: Icons.build_outlined,
                zeilen: [
                  EinstellungsLink(
                    key: const Key('wahl-probe'),
                    titel: 'Probewarnung an mich senden',
                    untertitel: 'Push «TEST» Stufe 3 nur an dich, 15 Minuten sichtbar.',
                    onTap: () async {
                      try {
                        await quelle.api.api.post('/api/me/wetter-warnungen/test', {'stufe': 3});
                        await quelle.auffrischen();
                        if (context.mounted) zeigeMeldung(context, 'Probewarnung gesendet.');
                      } catch (e) {
                        if (context.mounted) zeigeMeldung(context, 'Probewarnung ging nicht: $e', fehler: true);
                      }
                    },
                  ),
                ],
              ),
            ],
          ]);
        },
      );
}
