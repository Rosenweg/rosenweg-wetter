// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_wetter/app.dart';
import 'package:rosenweg_wetter/attrappe.dart';
import 'package:rosenweg_wetter/seiten/einstellungen.dart';
import 'package:rosenweg_wetter/seiten/haupt.dart';
import 'package:rosenweg_wetter/seiten/warnung.dart';
import 'package:rosenweg_wetter/warn_quelle.dart';
import 'package:rosenweg_wetter/warnungen.dart';

Map<String, Object?> warnJson({String id = 'meteoalarm:X1', int stufe = 3, String art = 'sturm', bool test = false}) => {
      'id': id,
      'quelle': 'meteoalarm',
      'herausgeber': 'MeteoSchweiz',
      'art': art,
      'stufe': stufe,
      'beginn': '2026-12-22T12:00:00.000Z',
      'ende': '2026-12-22T21:00:00.000Z',
      'ausgegeben': '2026-12-22T09:00:00.000Z',
      'region': 'Basel-Landschaft',
      'texte': {
        'en': {'titel': 'Gusts', 'beschreibung': 'Gusts up to 100 km/h'},
        'de': {'ereignis': 'Sturm', 'titel': 'Sturmböen', 'beschreibung': 'Böen bis 100 km/h & mehr', 'empfehlung': 'Wälder meiden.'},
      },
      'url': 'https://feeds.example/cap/1',
      'link': 'https://meteoalarm.org/',
      'test': test,
    };

/// Antwortet nur auf die Warn-Routen (für die Abfrage im Hintergrund).
class WarnTransport implements Transport {
  WarnTransport(this.warnungen, {this.wahl, this.test = const []});
  List<Map<String, Object?>> warnungen;
  Map<String, Object?>? wahl;
  List<Map<String, Object?>> test;
  final puts = <Object?>[];

  @override
  Future<ApiAntwort> senden(String methode, String pfad, {Object? koerper}) async {
    switch ('$methode $pfad') {
      case 'GET /api/auth/me':
        return (status: 200, json: {'user': {'id': 7, 'username': 'erika', 'name': 'Erika', 'groups': <String>[]}});
      case 'GET /api/wetter/r9/warnungen':
        return (status: 200, json: {'aktiv': true, 'warnungen': warnungen, 'hinweis': 'Hinweis'});
      case 'GET /api/me/wetter-warnungen':
        return (status: 200, json: {'wahl': wahl, 'gespeichert': wahl != null, 'test': test});
      case 'PUT /api/me/wetter-warnungen':
        puts.add(koerper);
        return (status: 200, json: {'gespeichert': true});
    }
    return (status: 404, json: {'error': pfad});
  }
}

void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  group('Lesen', () {
    test('Warnung: deutscher Originaltext, Quelle, Zeiten, unbekannte Art -> andere', () {
      final w = Warnung.lesen(warnJson())!;
      expect(w.titel, 'Sturmböen');
      expect(w.text.beschreibung, 'Böen bis 100 km/h & mehr');
      expect(w.quellenText, 'Quelle: MeteoSchweiz (über MeteoAlarm)');
      expect(w.ende, DateTime.parse('2026-12-22T21:00:00.000Z').toLocal());
      expect(w.link, Uri.parse('https://meteoalarm.org/'));
      expect(Warnung.lesen({...warnJson(), 'art': 'tornado'})!.art, 'andere');
      expect(Warnung.lesen({'id': 'x'}), isNull);
      expect(Warnung.lesen({...warnJson(), 'link': 'javascript:alert(1)'})!.link, isNull);
      expect(Warnung.lesen({...warnJson(), 'link': 'http://meteoalarm.org/'})!.link, isNull, reason: 'nur https');
      expect(Warnung.lesen(warnJson(test: true))!.quellenText, contains('TEST'));
    });

    test('Lage: aktiv, Liste, Hinweis; Kaputtes wird übersprungen', () {
      final l = WarnLage.lesen({'aktiv': true, 'warnungen': [warnJson(), {'kaputt': 1}], 'hinweis': 'H'});
      expect(l.aktiv, isTrue);
      expect(l.warnungen, hasLength(1));
      expect(l.hinweis, 'H');
      expect(WarnLage.lesen(null).warnungen, isEmpty);
    });
  });

  group('Wahl', () {
    test('Vorgabe ab Stufe 3, alle Arten, keine Nachtruhe; JSON wie der Server', () {
      const w = WarnWahl();
      expect(w.abStufe, 3);
      expect(w.artAn('hitze'), isTrue);
      expect(w.json, {'ab_stufe': 3, 'arten': null, 'ruhe': false, 'ruhe_von': '22:00', 'ruhe_bis': '07:00'});
      expect(WarnWahl.lesen({'ab_stufe': 9, 'arten': ['sturm', 'xx'], 'ruhe_von': '25:00'}).abStufe, 5);
      expect(WarnWahl.lesen({'arten': ['sturm', 'xx']}).arten, {'sturm'});
      expect(WarnWahl.lesen({'ruhe_von': '25:00'}).ruheVon, '22:00');
    });

    test('Art ein/aus; alle wieder an = null', () {
      final aus = const WarnWahl().artSetzen('hitze', false);
      expect(aus.artAn('hitze'), isFalse);
      expect(aus.json['arten'], isNot(contains('hitze')));
      expect(aus.artSetzen('hitze', true).arten, isNull);
    });

    test('Nachtruhe nur bis Stufe 3, über Mitternacht', () {
      final w = const WarnWahl(abStufe: 1, ruhe: true);
      final nacht = DateTime(2026, 12, 23, 0, 30), tag = DateTime(2026, 12, 23, 12);
      final s3 = Warnung.lesen(warnJson(stufe: 3))!, s4 = Warnung.lesen(warnJson(stufe: 4))!;
      expect(w.inRuhe(nacht), isTrue);
      expect(w.inRuhe(tag), isFalse);
      expect(w.sollMelden(s3, nacht), isFalse);
      expect(w.sollMelden(s4, nacht), isTrue);
      expect(const WarnWahl().sollMelden(Warnung.lesen(warnJson(stufe: 2))!, tag), isFalse);
      expect(const WarnWahl(arten: {'gewitter'}).sollMelden(s4, tag), isFalse);
    });
  });

  group('Abfrage im Hintergrund', () {
    late List<({int id, String titel, String text, String? ziel, DateTime? wann})> gezeigt;
    setUp(() => Benachrichtigung.attrappe = gezeigt = []);
    tearDown(() => Benachrichtigung.attrappe = null);

    Future<HintergrundKontext> kontext(WarnTransport t, AppSpeicher sp) async {
      final s = RosenwegSitzung(appAngaben, transport: t);
      await s.starten();
      return HintergrundKontext(sitzung: s, speicher: sp, imHintergrund: true);
    }

    test('neu -> Benachrichtigung mit Originaltitel; gleich -> nichts; höher -> nochmals; weg -> entfernt', () async {
      final t = WarnTransport([warnJson()]);
      final sp = AppSpeicher.imSpeicher();
      final tag = DateTime(2026, 12, 22, 14);
      await warnAbfrage(await kontext(t, sp), jetzt: tag);
      expect(gezeigt, hasLength(1));
      expect(gezeigt.single.titel, 'Sturmböen');
      expect(gezeigt.single.text, contains('Stufe 3'));
      expect(gezeigt.single.text, contains('Quelle: MeteoSchweiz'));
      expect(gezeigt.single.ziel, 'warnung/meteoalarm:X1');

      await warnAbfrage(await kontext(t, sp), jetzt: tag);
      expect(gezeigt, hasLength(1));

      t.warnungen = [warnJson(stufe: 4)];
      await warnAbfrage(await kontext(t, sp), jetzt: tag);
      expect(gezeigt.single.text, contains('Stufe 4'), reason: 'gleiche Id ersetzt');

      t.warnungen = [];
      await warnAbfrage(await kontext(t, sp), jetzt: tag);
      expect(gezeigt, isEmpty);
    });

    test('Wahl gilt: unter der Stufe nichts, Nachtruhe wartet bis zum Morgen', () async {
      final t = WarnTransport([warnJson(stufe: 3)], wahl: {'ab_stufe': 3, 'ruhe': true, 'ruhe_von': '22:00', 'ruhe_bis': '07:00'});
      final sp = AppSpeicher.imSpeicher();
      await warnAbfrage(await kontext(t, sp), jetzt: DateTime(2026, 12, 23, 1));
      expect(gezeigt, isEmpty);
      await warnAbfrage(await kontext(t, sp), jetzt: DateTime(2026, 12, 23, 7, 5));
      expect(gezeigt, hasLength(1));
      t.wahl = {'ab_stufe': 4};
      t.warnungen = [warnJson(id: 'meteoalarm:X2', stufe: 3)];
      await warnAbfrage(await kontext(t, sp), jetzt: DateTime(2026, 12, 23, 12));
      expect(gezeigt.map((g) => g.ziel), isNot(contains('warnung/meteoalarm:X2')));
    });

    test('Probewarnung der Technik kommt immer', () async {
      final t = WarnTransport([], wahl: {'ab_stufe': 5}, test: [warnJson(id: 'test:7:1', stufe: 3, test: true)]);
      await warnAbfrage(await kontext(t, AppSpeicher.imSpeicher()), jetzt: DateTime(2026, 12, 23, 12));
      expect(gezeigt.single.titel, startsWith('TEST: '));
    });
  });

  group('Oberfläche', () {
    Future<Attrappe> zeigen(WidgetTester t, {bool warnung = true}) async {
      t.view.physicalSize = const Size(412, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final a = Attrappe(warnung: warnung);
      final s = RosenwegSitzung(appAngaben, transport: a);
      await s.starten();
      await t.pumpWidget(RosenwegRahmen(sitzung: s, inhalt: (_) => Haupt(sitzung: s, echtzeit: EchtzeitAttrappe(a.gespeichert()))));
      await t.pumpAndSettle();
      return a;
    }

    Future<void> ende(WidgetTester t) async {
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 1));
    }

    testWidgets('Warnband oben, Antippen zeigt Originaltext, Quelle, Ausgabezeit, Link, Hinweis', (t) async {
      final a = await zeigen(t);
      expect(find.byKey(const Key('warnband-meteoalarm:VORFUEHRUNG-1')), findsOneWidget);
      expect(find.text('Sturmböen (Vorführung)'), findsOneWidget);
      expect(find.textContaining('Stufe 3 – erhebliche Gefahr'), findsOneWidget);
      expect(find.text('Quelle: MeteoSchweiz (über MeteoAlarm)'), findsOneWidget);
      // Wahl noch nie gespeichert -> Vorgabe gespeichert (Person gilt für den Versand)
      expect(a.anfragen.where((r) => r.methode == 'PUT' && r.pfad == '/api/me/wetter-warnungen'), hasLength(1));
      expect(a.wahl?['ab_stufe'], 3);

      await t.tap(find.byKey(const Key('warnband-meteoalarm:VORFUEHRUNG-1')));
      await t.pumpAndSettle();
      expect(find.byType(WarnungSeite), findsOneWidget);
      expect(find.text('Erfundener Text für die Vorführung: Böen zwischen 90 und 110 km/h.'), findsOneWidget);
      expect(find.text('Verhaltensempfehlung'), findsOneWidget);
      expect(find.textContaining('Ausgegeben '), findsOneWidget);
      final rollen = find.descendant(of: find.byType(WarnungSeite), matching: find.byType(Scrollable)).first;
      await t.scrollUntilVisible(find.text('Original auf meteoalarm.org'), 200, scrollable: rollen);
      expect(find.text('Original auf meteoalarm.org'), findsOneWidget);
      await t.scrollUntilVisible(find.textContaining('Ersetzt Alertswiss nicht'), 200, scrollable: rollen);
      await ende(t);
    });

    testWidgets('ohne Warnung: kein Band', (t) async {
      await zeigen(t, warnung: false);
      // leeres Band hat Höhe 0: zählt für den Finder als nicht sichtbar
      expect(find.byType(WarnBand, skipOffstage: false), findsOneWidget);
      expect(find.byKey(const Key('warnband-meteoalarm:VORFUEHRUNG-1'), skipOffstage: false), findsNothing);
      expect(find.textContaining('Stufe 3'), findsNothing);
      await ende(t);
    });

    testWidgets('Einstellungen: Stufe, Nachtruhe, Arten -> Server', (t) async {
      final a = Attrappe();
      final s = RosenwegSitzung(appAngaben, transport: a);
      await s.starten();
      final q = WarnQuelle(sitzung: s);
      await q.auffrischen();
      await t.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: WarnEinstellungen(quelle: q)))));
      await t.pumpAndSettle();
      expect(find.text('ab Stufe 3 – erhebliche Gefahr'), findsOneWidget);
      expect(find.text('Nachtruhe von'), findsNothing);

      await t.tap(find.byKey(const Key('wahl-ruhe')));
      await t.pumpAndSettle();
      expect(a.wahl?['ruhe'], isTrue);
      expect(find.text('Nachtruhe von'), findsOneWidget);

      await t.ensureVisible(find.byKey(const Key('wahl-art-hitze')));
      await t.tap(find.byKey(const Key('wahl-art-hitze')));
      await t.pumpAndSettle();
      expect(a.wahl?['arten'], isNot(contains('hitze')));
      expect((a.wahl?['arten'] as List).length, gefahrenArten.length - 1);

      await t.ensureVisible(find.byKey(const Key('wahl-stufe')));
      await t.tap(find.byKey(const Key('wahl-stufe')));
      await t.pumpAndSettle();
      await t.tap(find.text('ab Stufe 4 – grosse Gefahr').last);
      await t.pumpAndSettle();
      expect(a.wahl?['ab_stufe'], 4);
      q.dispose();
    });
  });
}
