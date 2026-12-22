// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../quelle.dart';
import '../warn_quelle.dart';
import '../warnungen.dart';
import 'einstellungen.dart';
import 'jetzt.dart';
import 'verlauf.dart';
import 'warnung.dart';

/// Die App nach der Anmeldung: zwei Bereiche, „Jetzt“ (Warnband, Live-Werte,
/// Sonne und Mond) und „Verlauf“ (Diagramme bis 7 Tage). Am Handy unten, ab
/// 840 px (Stationen) als Leiste links.
///
/// Eine [WetterQuelle] fuer beide Bereiche: eine MQTT-Verbindung, ein
/// 24-h-Verlauf, nachgeladen beim Oeffnen, beim Zurueckkommen und alle 5 min.
/// Dazu die [WarnQuelle] (amtliche Warnungen, eigene Wahl): ebenso, und
/// sofort nach jeder Push-Meldung ([neueWarnungen]).
class Haupt extends StatefulWidget {
  const Haupt({super.key, required this.sitzung, this.echtzeit, this.hintergrund});
  final RosenwegSitzung sitzung;

  /// Fuer Tests und die Attrappe; sonst der Broker der Anlage.
  final EchtzeitQuelle? echtzeit;

  /// Abfrage im Hintergrund beim System anmelden (main.dart); null =
  /// keine Benachrichtigungen (Attrappe, Tests).
  final Future<void> Function()? hintergrund;

  @override
  State<Haupt> createState() => _HauptState();
}

class _HauptState extends State<Haupt> {
  late final WetterQuelle _quelle = WetterQuelle(
    api: widget.sitzung.api,
    echtzeit: widget.echtzeit ?? RosenwegMqtt(wetterLeser, kennungVorsilbe: 'rwwetterapp'),
  );
  late final WarnQuelle _warn = WarnQuelle(sitzung: widget.sitzung);
  final _abos = <StreamSubscription<Object?>>[];
  void Function()? _abmeldenAbmelden;
  String? _zielWarnung;

  bool get _benachrichtigen => widget.hintergrund != null && pushMoeglich(widget.sitzung);

  @override
  void initState() {
    super.initState();
    if (widget.hintergrund != null) {
      _abmeldenAbmelden = widget.sitzung.vorAbmelden(() => HintergrundAbfrage.abmelden(widget.sitzung.app));
    }
    neueWarnungen.addListener(_neueWarnungen);
    _warn.addListener(_zielPruefen);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.sitzung.rechte.laden().ignore();
      if (_benachrichtigen) _benachrichtigungen();
    });
  }

  /// Benachrichtigungen einrichten, Abfrage im Hintergrund anmelden, beim
  /// ersten Mal um Erlaubnis fragen. Nicht auf geteilten Telefonen und
  /// Stationen (dort nur das Warnband).
  Future<void> _benachrichtigungen() async {
    try {
      await Benachrichtigung.einrichten(widget.sitzung.app);
      _abos.add(Benachrichtigung.angetippt.listen(_ziel));
      final z = await Benachrichtigung.startZiel();
      if (z != null) _ziel(z);
      await widget.hintergrund?.call();
      final sp = await AppSpeicher.app();
      if (await sp.lesen('erlaubnis-gefragt') != true) {
        await sp.schreiben('erlaubnis-gefragt', true);
        await Benachrichtigung.erlaubnisFragen();
      }
    } catch (e) {
      Protokoll.schreiben('Benachrichtigungen', e);
    }
  }

  /// Ziel einer Benachrichtigung: `warnung/<id>` -> die Warnung öffnen.
  void _ziel(String ziel) {
    if (!ziel.startsWith('warnung/')) return;
    _zielWarnung = ziel.substring('warnung/'.length);
    _zielPruefen();
  }

  void _zielPruefen() {
    final id = _zielWarnung;
    if (id == null || !_warn.geladen || !mounted) return;
    _zielWarnung = null;
    final w = _warn.finden(id);
    if (w != null) {
      zeigeWarnung(context, w, _warn.lage.hinweis);
    } else {
      zeigeMeldung(context, 'Diese Warnung gilt nicht mehr.');
    }
  }

  void _neueWarnungen() {
    if (mounted) _warn.auffrischen();
  }

  Future<void> _beimOeffnen() async {
    await Future.wait([_quelle.auffrischen(), _warn.auffrischen()]);
    // Am Computer gibt es keine Abfrage des Systems: Benachrichtigungen, solange die App läuft
    if (_benachrichtigen && !HintergrundAbfrage.vomSystem) {
      await HintergrundAbfrage.einmal(widget.sitzung.app, warnAbfrage, sitzung: widget.sitzung);
    }
  }

  @override
  void dispose() {
    neueWarnungen.removeListener(_neueWarnungen);
    _warn.removeListener(_zielPruefen);
    _abmeldenAbmelden?.call();
    for (final a in _abos) {
      a.cancel();
    }
    _warn.dispose();
    _quelle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sitzung = widget.sitzung;
    return BeimOeffnen(
      pruefen: _beimOeffnen,
      alle: const Duration(minutes: 5),
      child: RosenwegGeruest(
        titel: Text(sitzung.app.name),
        logo: Padding(
          padding: const EdgeInsets.all(10),
          child: Image.asset('assets/logo/rosenweg-wetter-klein.png', semanticLabel: 'Logo'),
        ),
        sitzung: sitzung,
        einstellungen: (_) => [WarnEinstellungen(quelle: _warn)],
        ziele: [
          GeruestZiel(
            titel: 'Jetzt',
            symbol: Icons.wb_sunny_outlined,
            gewaehltSymbol: Icons.wb_sunny,
            seite: (_) => JetztSeite(quelle: _quelle, warnungen: _warn),
          ),
          GeruestZiel(
            titel: 'Verlauf',
            symbol: Icons.show_chart_outlined,
            gewaehltSymbol: Icons.show_chart,
            seite: (_) => VerlaufSeite(quelle: _quelle),
          ),
        ],
      ),
    );
  }
}
