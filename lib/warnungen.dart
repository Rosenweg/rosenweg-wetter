// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

/// Amtliche Unwetterwarnungen am Rosenweg (Entscheide Stefan 22.12.2026).
///
/// Quelle ist die Kern-API (Website `docs/unwetter.md`):
///  * `GET /api/wetter/r9/warnungen`: öffentlich, die aktiven Warnungen mit
///    Originaltext (MeteoSchweiz über MeteoAlarm, BAFU Hochwasser/Waldbrand)
///  * `GET`/`PUT /api/me/wetter-warnungen`: die eigene Wahl (ab Stufe, Arten,
///    Nachtruhe); der Server schickt Push nur danach
///
/// Die Texte stehen unverändert in der App (Pflicht von MeteoSchweiz und
/// MeteoAlarm), dazu Herausgeber, Ausgabezeit und Link.

/// Gefahrenarten wie der Server (`lib/unwetter.js` ARTEN).
const gefahrenArten = <String, String>{
  'sturm': 'Sturm, Wind',
  'gewitter': 'Gewitter',
  'regen': 'Regen, Starkregen',
  'schnee': 'Schnee, Glätte',
  'hitze': 'Hitze',
  'kaelte': 'Kälte, Frost',
  'hochwasser': 'Hochwasser',
  'waldbrand': 'Waldbrand',
  'andere': 'Andere (Nebel, Lawinen …)',
};

IconData gefahrSymbol(String art) => switch (art) {
      'sturm' => Icons.air,
      'gewitter' => Icons.thunderstorm_outlined,
      'regen' => Icons.water_drop_outlined,
      'schnee' => Icons.ac_unit,
      'hitze' => Icons.thermostat,
      'kaelte' => Icons.severe_cold,
      'hochwasser' => Icons.flood_outlined,
      'waldbrand' => Icons.local_fire_department_outlined,
      _ => Icons.warning_amber_outlined,
    };

/// Bezeichnung der Gefahrenstufe (wie MeteoSchweiz/BAFU).
String stufenText(int stufe) => switch (stufe) {
      1 => 'Stufe 1 – keine oder geringe Gefahr',
      2 => 'Stufe 2 – mässige Gefahr',
      3 => 'Stufe 3 – erhebliche Gefahr',
      4 => 'Stufe 4 – grosse Gefahr',
      5 => 'Stufe 5 – sehr grosse Gefahr',
      _ => 'Stufe $stufe',
    };

/// Farbe der Stufe (amtliche Warnfarben: gelb, orange, rot, dunkelrot) und
/// die dazu lesbare Schrift. Feste Farben, weil sie die Stufe bedeuten.
({Color grund, Color schrift}) stufenFarbe(int stufe) => switch (stufe) {
      <= 1 => (grund: const Color(0xFFC8E6C9), schrift: const Color(0xFF1B3D1E)),
      2 => (grund: const Color(0xFFFFE94D), schrift: const Color(0xFF3A3300)),
      3 => (grund: const Color(0xFFFF9F1C), schrift: const Color(0xFF3A1F00)),
      4 => (grund: const Color(0xFFE53935), schrift: Colors.white),
      _ => (grund: const Color(0xFF8B0000), schrift: Colors.white),
    };

/// Text einer Warnung in einer Sprache (unverändert vom Herausgeber).
@immutable
class WarnText {
  const WarnText({required this.ereignis, required this.titel, required this.beschreibung, required this.empfehlung, required this.auswirkungen});
  final String ereignis, titel, beschreibung, empfehlung, auswirkungen;

  static WarnText lesen(Object? j) {
    final m = j is Map ? j : const {};
    String s(String k) => '${m[k] ?? ''}'.trim();
    return WarnText(ereignis: s('ereignis'), titel: s('titel'), beschreibung: s('beschreibung'), empfehlung: s('empfehlung'), auswirkungen: s('auswirkungen'));
  }
}

@immutable
class Warnung {
  const Warnung({
    required this.id,
    required this.quelle,
    required this.herausgeber,
    required this.art,
    required this.stufe,
    required this.texte,
    this.quelleName = '',
    this.beginn,
    this.ende,
    this.ausgegeben,
    this.region = '',
    this.url,
    this.link,
    this.test = false,
  });

  final String id, quelle, quelleName, herausgeber, art, region;
  final int stufe;
  final DateTime? beginn, ende, ausgegeben;
  final Map<String, WarnText> texte;
  final Uri? url, link;

  /// Probewarnung der Technik (nur für die Person, die sie ausgelöst hat).
  final bool test;

  static Warnung? lesen(Object? j) {
    if (j is! Map) return null;
    final id = '${j['id'] ?? ''}';
    final stufe = j['stufe'];
    if (id.isEmpty || stufe is! num) return null;
    DateTime? zeit(Object? v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;
    Uri? adresse(Object? v) {
      final u = v is String ? Uri.tryParse(v) : null;
      // nur https (die Adressen kommen aus dem Feed, Durchsicht Website#472)
      return u != null && u.scheme == 'https' && u.host.isNotEmpty ? u : null;
    }

    final t = j['texte'];
    return Warnung(
      id: id,
      quelle: '${j['quelle'] ?? ''}',
      quelleName: '${j['quelle_name'] ?? ''}',
      herausgeber: '${j['herausgeber'] ?? ''}',
      art: gefahrenArten.containsKey(j['art']) ? '${j['art']}' : 'andere',
      stufe: stufe.toInt(),
      beginn: zeit(j['beginn']),
      ende: zeit(j['ende']),
      ausgegeben: zeit(j['ausgegeben']),
      region: '${j['region'] ?? ''}',
      texte: {if (t is Map) for (final e in t.entries) '${e.key}': WarnText.lesen(e.value)},
      url: adresse(j['url']),
      link: adresse(j['link']),
      test: j['test'] == true,
    );
  }

  /// Text auf Deutsch, sonst Französisch, Italienisch, Englisch.
  WarnText get text {
    for (final s in const ['de', 'fr', 'it', 'en', 'rm']) {
      final t = texte[s];
      if (t != null && (t.titel.isNotEmpty || t.ereignis.isNotEmpty)) return t;
    }
    return texte.values.isNotEmpty ? texte.values.first : const WarnText(ereignis: '', titel: '', beschreibung: '', empfehlung: '', auswirkungen: '');
  }

  /// Überschrift: Titel des Herausgebers, sonst die Gefahrenart.
  String get titel {
    final t = text;
    return t.titel.isNotEmpty ? t.titel : (t.ereignis.isNotEmpty ? t.ereignis : gefahrenArten[art]!);
  }

  /// Quelle wie verlangt: «Quelle: MeteoSchweiz» bzw. «Quelle: BAFU».
  String get quellenText => test ? 'TEST – keine amtliche Warnung' : 'Quelle: $herausgeber${quelle == 'meteoalarm' ? ' (über MeteoAlarm)' : ''}';

  /// Ganzer Inhalt für die Benachrichtigung (Titel bleibt der Originaltitel).
  String get kurztext {
    final zeiten = [
      if (beginn != null) 'ab ${warnZeit(beginn!)}',
      if (ende != null) 'bis ${warnZeit(ende!)}',
    ].join(' ');
    return [stufenText(stufe), if (zeiten.isNotEmpty) zeiten, quellenText].join(' · ');
  }
}

String _zwei(int n) => n.toString().padLeft(2, '0');

/// „Mo 22.12. 14:00“
String warnZeit(DateTime t) {
  const tage = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];
  final l = t.toLocal();
  return '${tage[l.weekday - 1]} ${_zwei(l.day)}.${_zwei(l.month)}. ${_zwei(l.hour)}:${_zwei(l.minute)}';
}

/// Die eigene Wahl (Server `wetter_warn_wahl`).
@immutable
class WarnWahl {
  const WarnWahl({this.abStufe = 3, this.arten, this.ruhe = false, this.ruheVon = '22:00', this.ruheBis = '07:00'});

  /// Ab dieser Stufe melden (1–5, Vorgabe 3).
  final int abStufe;

  /// Gewählte Arten; null = alle (auch künftige).
  final Set<String>? arten;

  /// Nachtruhe für Stufe 1–3 (ab Stufe 4 immer).
  final bool ruhe;
  final String ruheVon, ruheBis;

  bool artAn(String art) => arten?.contains(art) ?? true;

  static WarnWahl lesen(Object? j) {
    if (j is! Map) return const WarnWahl();
    final a = j['arten'];
    final ab = j['ab_stufe'];
    final uhr = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');
    String zeit(Object? v, String vorgabe) => v is String && uhr.hasMatch(v) ? v : vorgabe;
    return WarnWahl(
      abStufe: ab is num ? ab.toInt().clamp(1, 5) : 3,
      arten: a is List ? {for (final x in a) if (gefahrenArten.containsKey('$x')) '$x'} : null,
      ruhe: j['ruhe'] == true,
      ruheVon: zeit(j['ruhe_von'], '22:00'),
      ruheBis: zeit(j['ruhe_bis'], '07:00'),
    );
  }

  Map<String, Object?> get json => {
        'ab_stufe': abStufe,
        'arten': arten == null || arten!.length == gefahrenArten.length ? null : (arten!.toList()..sort()),
        'ruhe': ruhe,
        'ruhe_von': ruheVon,
        'ruhe_bis': ruheBis,
      };

  WarnWahl mit({int? abStufe, Set<String>? arten, bool alleArten = false, bool? ruhe, String? ruheVon, String? ruheBis}) => WarnWahl(
        abStufe: abStufe ?? this.abStufe,
        arten: alleArten ? null : (arten ?? this.arten),
        ruhe: ruhe ?? this.ruhe,
        ruheVon: ruheVon ?? this.ruheVon,
        ruheBis: ruheBis ?? this.ruheBis,
      );

  /// Art ein- oder ausschalten.
  WarnWahl artSetzen(String art, bool an) {
    final s = {...(arten ?? gefahrenArten.keys.toSet())};
    an ? s.add(art) : s.remove(art);
    return s.length == gefahrenArten.length ? mit(alleArten: true) : mit(arten: s);
  }

  int _min(String hhmm) {
    final t = hhmm.split(':');
    return int.parse(t[0]) * 60 + int.parse(t[1]);
  }

  /// Gilt gerade die Nachtruhe? [jetzt] in Ortszeit (die App läuft in Kaiseraugst).
  bool inRuhe(DateTime jetzt) {
    if (!ruhe) return false;
    final v = _min(ruheVon), b = _min(ruheBis), m = jetzt.hour * 60 + jetzt.minute;
    if (v == b) return false;
    return v < b ? m >= v && m < b : m >= v || m < b;
  }

  /// Wie der Server (`sollMelden`): Stufe, Art, Nachtruhe nur bis Stufe 3.
  bool sollMelden(Warnung w, DateTime jetzt) =>
      w.test || (w.stufe >= abStufe && artAn(w.art) && !(w.stufe <= 3 && inRuhe(jetzt)));

  @override
  bool operator ==(Object other) =>
      other is WarnWahl && other.abStufe == abStufe && setEquals(other.arten, arten) && other.ruhe == ruhe && other.ruheVon == ruheVon && other.ruheBis == ruheBis;

  @override
  int get hashCode => Object.hash(abStufe, arten == null ? null : Object.hashAllUnordered(arten!), ruhe, ruheVon, ruheBis);
}

/// Antwort von `GET /api/wetter/r9/warnungen`.
@immutable
class WarnLage {
  const WarnLage({this.aktiv = false, this.warnungen = const [], this.hinweis = ''});
  final bool aktiv;
  final List<Warnung> warnungen;
  final String hinweis;

  static WarnLage lesen(Object? j) {
    if (j is! Map) return const WarnLage();
    final l = j['warnungen'];
    return WarnLage(
      aktiv: j['aktiv'] == true,
      warnungen: [if (l is List) for (final x in l) ?Warnung.lesen(x)],
      hinweis: '${j['hinweis'] ?? ''}',
    );
  }
}

/// Warnungen holen: öffentliche Liste, dazu (angemeldet) die eigene Wahl und
/// eine Probewarnung der Technik.
class WarnApi {
  WarnApi(this.api);
  final RosenwegApi api;

  Future<WarnLage> lage() async => WarnLage.lesen(await api.get('/api/wetter/r9/warnungen'));

  /// -> (Wahl, auf dem Server gespeichert?, Probewarnungen)
  Future<({WarnWahl wahl, bool gespeichert, List<Warnung> test})> wahl() async {
    final j = await api.get('/api/me/wetter-warnungen');
    final m = j is Map ? j : const {};
    final t = m['test'];
    return (
      wahl: WarnWahl.lesen(m['wahl']),
      gespeichert: m['gespeichert'] == true,
      test: [if (t is List) for (final x in t) ?Warnung.lesen(x)],
    );
  }

  Future<void> wahlSpeichern(WarnWahl w) => api.put('/api/me/wetter-warnungen', w.json);
}

/// Kanal der Benachrichtigung: Stufe 3 und höher wichtig, darunter leise.
String warnKanal(int stufe) => stufe >= 3 ? 'unwetter' : 'wetterhinweise';

/// Ziel beim Antippen: `warnung/<id>`.
String warnZiel(String id) => 'warnung/$id';

/// Abfrage im Hintergrund (Android WorkManager, sofort nach jedem Push;
/// am Computer mit [DesktopMeldungen]): neue oder höhere Warnungen als
/// Benachrichtigung nach der eigenen Wahl, vorbei = Benachrichtigung weg.
/// Nie auf geteilten Telefonen und Stationen: dort nur die Anzeige in der App.
Future<void> warnAbfrage(HintergrundKontext k, {DateTime? jetzt}) async {
  if (k.sitzung.geteiltesTelefon || RosenwegStation.erkannt) return;
  final api = WarnApi(k.sitzung.api);
  final lage = await api.lage();
  ({WarnWahl wahl, bool gespeichert, List<Warnung> test})? eigen;
  try {
    eigen = await api.wahl();
  } catch (e) {
    Protokoll.schreiben('Wetterwarnungen: Wahl', e);
  }
  final wahl = eigen?.wahl ?? const WarnWahl();
  final alle = [...lage.warnungen, ...?eigen?.test];
  final nun = jetzt ?? DateTime.now();

  // gemerkt: id -> höchste schon gemeldete Stufe
  final gemerkt = await k.speicher.lesen('warnungen-gemeldet');
  final vorher = <String, int>{
    if (gemerkt is Map) for (final e in gemerkt.entries) if (e.value is num) '${e.key}': (e.value as num).toInt(),
  };
  final nachher = <String, int>{};
  for (final w in alle) {
    final war = vorher[w.id] ?? 0;
    nachher[w.id] = war;
    if (w.stufe <= war || !wahl.sollMelden(w, nun)) continue;
    await Benachrichtigung.zeigen(
      id: Benachrichtigung.idFuer('warnung-${w.id}'),
      titel: '${w.test ? 'TEST: ' : ''}${w.titel}',
      text: w.kurztext,
      ziel: warnZiel(w.id),
      kanal: warnKanal(w.stufe),
    );
    nachher[w.id] = w.stufe;
  }
  // Entwarnung: die Benachrichtigung verschwindet still
  for (final id in vorher.keys) {
    if (!nachher.containsKey(id)) await Benachrichtigung.entfernen(Benachrichtigung.idFuer('warnung-$id'));
  }
  await k.speicher.schreiben('warnungen-gemeldet', nachher);
}
