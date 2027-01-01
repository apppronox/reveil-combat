import 'package:flutter/material.dart';

import 'calendar.dart';
import 'look.dart';
import 'poster.dart';
import 'results.dart';
import 'store.dart';

/// Accès aux pronostics d'une soirée.
class PicksButton extends StatelessWidget {
  const PicksButton(this.store, this.event, {super.key});
  final Store store;
  final Event event;

  @override
  Widget build(BuildContext context) {
    final n = store.pickCount(event);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            foregroundColor: bone,
            side: const BorderSide(color: dim),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
        onPressed: () => openPicks(context, store, event),
        icon: const Icon(Icons.emoji_events_outlined),
        label: Text(n == 0
            ? 'Faire mes pronostics'
            : 'Mes pronostics : $n sur ${event.fights.length}'),
      ),
    );
  }
}

void openPicks(BuildContext context, Store store, Event event) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => PicksPage(store, event)));

class PicksPage extends StatelessWidget {
  const PicksPage(this.store, this.event, {super.key});
  final Store store;
  final Event event;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(backgroundColor: night, surfaceTintColor: Colors.transparent),
        body: ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final e = store.latest(event);
            return ListView(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.paddingOf(context).bottom),
              children: [
                Text('Mes pronostics', style: poster(30)),
                const SizedBox(height: 4),
                Text(e.title, style: const TextStyle(color: dim, fontSize: 16)),
                const SizedBox(height: 14),
                if (e.fights.any((f) => f.method != null))
                  FilledButton(
                    onPressed: () => openResults(context, store, e),
                    child: const Text('Voir les résultats'),
                  )
                else
                  const Text('Touche le vainqueur de chaque combat. Pour le plaisir, sans argent.',
                      style: TextStyle(fontSize: 16, height: 1.4)),
                const SizedBox(height: 16),
                for (final f in e.fights.reversed) _row(store, e, f),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: store.pickCount(e) == 0 ? null : () => sharePicks(store, e),
                  icon: const Icon(Icons.ios_share),
                  label: const Text('Envoyer à mes amis'),
                ),
              ],
            );
          },
        ),
      );

  Widget _row(Store s, Event e, Fight f) {
    final locked = s.picksLocked(e, f);
    final pick = s.pickOf(f);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(locked ? '${f.category}, pronostic fermé' : f.category,
            style: const TextStyle(color: dim, fontSize: 14)),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(child: _side(s, f, f.red, redCorner, pick, locked)),
          const SizedBox(width: 6),
          Expanded(child: _side(s, f, f.blue, blueCorner, pick, locked)),
        ]),
      ]),
    );
  }

  Widget _side(Store s, Fight f, Fighter x, Color color, String? pick, bool locked) {
    final on = pick == x.name;
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        color: on ? color : mat,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: locked ? null : () => s.setPick(f, on ? null : x.name),
          child: SizedBox(
            height: 56,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(x.lastName,
                        style: poster(20, color: on || pick == null ? bone : dim)),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
