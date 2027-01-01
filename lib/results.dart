import 'package:flutter/material.dart';

import 'calendar.dart';
import 'look.dart';
import 'store.dart';

void openResults(BuildContext context, Store store, Event event) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => ResultsPage(store, event)));

/// Résultats d'une soirée, cachés combat par combat.
class ResultsPage extends StatefulWidget {
  const ResultsPage(this.store, this.event, {super.key});
  final Store store;
  final Event event;

  @override
  State<ResultsPage> createState() => _ResultsPageState();
}

class _ResultsPageState extends State<ResultsPage> {
  final Set<String> shown = {};

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(backgroundColor: night, surfaceTintColor: Colors.transparent),
        body: ListenableBuilder(
          listenable: widget.store,
          builder: (context, _) {
            final s = widget.store;
            final e = s.latest(widget.event);
            final known = e.fights.reversed.where((f) => f.method != null).toList();
            final all = known.every((f) => shown.contains(f.id));
            final (good, judged) = s.score(e);
            return ListView(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.paddingOf(context).bottom),
              children: [
                Text('Résultats', style: poster(30)),
                const SizedBox(height: 4),
                Text('${e.title}, ${frDay(e.date)}',
                    style: const TextStyle(color: dim, fontSize: 16, height: 1.35)),
                const SizedBox(height: 14),
                if (known.isEmpty)
                  const Text('Les résultats ne sont pas encore publiés. Reviens dans quelques heures.',
                      style: TextStyle(fontSize: 16, height: 1.4))
                else if (!all) ...[
                  const Text('Touche un combat pour voir son résultat.',
                      style: TextStyle(fontSize: 16)),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => setState(() => shown.addAll(known.map((f) => f.id))),
                    child: Text(judged > 0 ? 'Tout afficher, avec mon score' : 'Tout afficher'),
                  ),
                ] else if (judged > 0)
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text('$good', style: poster(64, color: bell)),
                    const SizedBox(width: 10),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text('bon${good > 1 ? 's' : ''} prono${good > 1 ? 's' : ''} sur $judged',
                          style: const TextStyle(fontSize: 18)),
                    ),
                  ]),
                const SizedBox(height: 18),
                for (final f in known) _row(s, f),
              ],
            );
          },
        ),
      );

  Widget _row(Store s, Fight f) {
    final open = shown.contains(f.id);
    final pick = s.pickOf(f);
    final pickName = pick == f.red.name ? f.red.lastName : f.blue.lastName;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: open ? null : () => setState(() => shown.add(f.id)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: _side(f, f.red, redCorner, open)),
            const SizedBox(width: 6),
            Expanded(child: _side(f, f.blue, blueCorner, open)),
          ]),
          const SizedBox(height: 7),
          Text(open ? f.ending : '${f.category}, résultat caché',
              style: TextStyle(fontSize: 15, color: open ? bone : dim)),
          if (open && pick != null && f.winner != null)
            Text('Ton prono : $pickName, ${pick == f.winner ? 'gagné' : 'perdu'}',
                style: TextStyle(
                    fontSize: 15, height: 1.4, color: pick == f.winner ? bell : dim)),
        ]),
      ),
    );
  }

  Widget _side(Fight f, Fighter x, Color color, bool open) {
    final won = open && f.winner == x.name;
    return Semantics(
      label: won ? '${x.name}, vainqueur' : null,
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
            color: won ? color : mat, borderRadius: BorderRadius.circular(8)),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          if (won) ...[
            const Icon(Icons.emoji_events, size: 20, color: bell),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(x.lastName, style: poster(20, color: won || !open ? bone : dim)),
            ),
          ),
        ]),
      ),
    );
  }
}
