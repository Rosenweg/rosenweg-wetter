// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../warn_quelle.dart';
import '../warnungen.dart';

/// Warnband oben auf „Jetzt“: je aktive Warnung ein Streifen in der Farbe
/// der Stufe. Antippen öffnet den vollen Originaltext ([WarnungSeite]).
/// Ohne Warnung: nichts.
class WarnBand extends StatelessWidget {
  const WarnBand({super.key, required this.quelle});
  final WarnQuelle quelle;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: quelle,
        builder: (context, _) {
          final l = quelle.warnungen;
          if (l.isEmpty) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final w in l) ...[_Streifen(warnung: w, hinweis: quelle.lage.hinweis), const SizedBox(height: 8)],
              ],
            ),
          );
        },
      );
}

class _Streifen extends StatelessWidget {
  const _Streifen({required this.warnung, required this.hinweis});
  final Warnung warnung;
  final String hinweis;

  @override
  Widget build(BuildContext context) {
    final w = warnung;
    final f = stufenFarbe(w.stufe);
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: 'Warnung ${stufenText(w.stufe)}: ${w.titel}',
      child: Material(
        key: Key('warnband-${w.id}'),
        color: f.grund,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => zeigeWarnung(context, w, hinweis),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
            child: Row(
              children: [
                Icon(gefahrSymbol(w.art), color: f.schrift, size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${w.test ? 'TEST: ' : ''}${w.titel}',
                          style: t.titleMedium?.copyWith(color: f.schrift, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text(
                        [
                          stufenText(w.stufe),
                          if (w.ende != null) 'bis ${warnZeit(w.ende!)}',
                        ].join(' · '),
                        style: t.bodyMedium?.copyWith(color: f.schrift),
                      ),
                      Text(w.quellenText, style: t.bodySmall?.copyWith(color: f.schrift)),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right, color: f.schrift),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

void zeigeWarnung(BuildContext context, Warnung w, String hinweis) => Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => WarnungSeite(warnung: w, hinweis: hinweis)),
    );

/// Eine Warnung ganz, Text unverändert vom Herausgeber (Pflicht MeteoSchweiz
/// und MeteoAlarm), dazu Herausgeber, Ausgabezeit und Link aufs Original.
class WarnungSeite extends StatelessWidget {
  const WarnungSeite({super.key, required this.warnung, this.hinweis = ''});
  final Warnung warnung;
  final String hinweis;

  @override
  Widget build(BuildContext context) {
    final w = warnung;
    final f = stufenFarbe(w.stufe);
    final t = Theme.of(context).textTheme;
    final x = w.text;
    final andere = [
      for (final e in w.texte.entries)
        if (!identical(e.value, x) && e.value.titel.isNotEmpty) e,
    ];
    Widget teil(String titel, String text) => text.isEmpty
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(titel, style: t.titleSmall),
              const SizedBox(height: 4),
              SelectableText(text),
            ]),
          );
    return Scaffold(
      appBar: AppBar(title: Text(gefahrenArten[w.art] ?? 'Warnung')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: f.grund, borderRadius: BorderRadius.circular(12)),
                child: Row(children: [
                  Icon(gefahrSymbol(w.art), color: f.schrift, size: 36),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${w.test ? 'TEST: ' : ''}${w.titel}',
                          style: t.titleLarge?.copyWith(color: f.schrift, fontWeight: FontWeight.w600)),
                      Text(stufenText(w.stufe), style: t.bodyLarge?.copyWith(color: f.schrift)),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 8),
              if (w.region.isNotEmpty) _Zeile(symbol: Icons.place_outlined, text: 'Gebiet: ${w.region}'),
              if (w.beginn != null) _Zeile(symbol: Icons.schedule, text: 'Gültig ab ${warnZeit(w.beginn!)}'),
              if (w.ende != null) _Zeile(symbol: Icons.event_available_outlined, text: 'Gültig bis ${warnZeit(w.ende!)}'),
              if (w.ausgegeben != null) _Zeile(symbol: Icons.campaign_outlined, text: 'Ausgegeben ${warnZeit(w.ausgegeben!)}'),
              _Zeile(symbol: Icons.verified_outlined, text: w.quellenText),
              teil('Beschreibung', x.beschreibung),
              teil('Auswirkungen', x.auswirkungen),
              teil('Verhaltensempfehlung', x.empfehlung),
              for (final e in andere)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text('Original (${e.key})'),
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: SelectableText([e.value.titel, e.value.beschreibung, e.value.empfehlung].where((s) => s.isNotEmpty).join('\n\n')),
                    ),
                  ],
                ),
              const SizedBox(height: 12),
              if (w.quelle == 'meteoalarm')
                EinstellungsLink(
                  titel: 'Original auf meteoalarm.org',
                  symbol: Icons.open_in_new,
                  adresse: w.link ?? Uri.parse('https://meteoalarm.org/'),
                )
              else if (w.link != null)
                EinstellungsLink(titel: 'Original beim Herausgeber', symbol: Icons.open_in_new, adresse: w.link!),
              if (w.quelle == 'meteoalarm')
                EinstellungsLink(
                  titel: 'Warnungen von MeteoSchweiz',
                  symbol: Icons.open_in_new,
                  adresse: Uri.parse('https://www.meteoschweiz.admin.ch/wetter/gefahren/warnkarte.html'),
                ),
              if (hinweis.isNotEmpty) ...[
                const SizedBox(height: 12),
                Hinweis(hinweis),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Zeile extends StatelessWidget {
  const _Zeile({required this.symbol, required this.text});
  final IconData symbol;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Icon(symbol, size: 20, color: Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ]),
      );
}
