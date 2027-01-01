import 'package:flutter/material.dart';

import 'art.dart';
import 'calendar.dart';
import 'look.dart';
import 'picks.dart';
import 'poster.dart';
import 'store.dart';

String alertLabel(AlertMode m) => switch (m) {
      AlertMode.none => 'Me prévenir',
      AlertMode.notification => 'Notification',
      AlertMode.alarm => 'Réveil',
    };

IconData alertIcon(AlertMode m) => switch (m) {
      AlertMode.none => Icons.add_alert_outlined,
      AlertMode.notification => Icons.notifications_active,
      AlertMode.alarm => Icons.alarm_on,
    };

void openFight(BuildContext context, Store store, Event e, Fight f) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _FightSheet(store, e, f),
    );

/// Date et lieu d'une soirée, à l'heure du téléphone.
String whenLine(Event e) {
  final t = e.start;
  if (t == null) return '${cap(frDay(e.date))}, heure à confirmer';
  return '${cap(frDay(t))} ${e.confirmed ? 'à' : 'vers'} ${frTime(t)}';
}

/// Toute la carte d'une soirée, combat principal en tête.
class EventBody extends StatelessWidget {
  const EventBody(this.store, this.event, {super.key});
  final Store store;
  final Event event;

  @override
  Widget build(BuildContext context) {
    final main = event.mainFight;
    final others = event.fights.reversed.where((f) => f != main).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (main != null) ...[
        MainEvent(main, store.modeOf(main), () => openFight(context, store, event, main),
            key: ValueKey(main.id)),
      ],
      if (event.fights.isNotEmpty) ...[
        PicksButton(store, event),
        const SizedBox(height: 20),
      ],
      if (event.fights.isEmpty)
        const Padding(
          padding: EdgeInsets.all(20),
          child: Text("Les combats n'ont pas encore été annoncés.",
              style: TextStyle(fontSize: 16)),
        ),
      for (var i = 0; i < others.length; i++) ...[
        if (i == 0 || others[i].section != others[i - 1].section)
          _SectionTitle(others[i].section, event),
        BoutRow(others[i], store.modeOf(others[i]),
            () => openFight(context, store, event, others[i]),
            store: store, event: event),
      ],
    ]);
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.section, this.event);
  final String section;
  final Event event;

  @override
  Widget build(BuildContext context) {
    final t = event.times[section];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Text(
              switch (section) {
                'prelims' => 'Préliminaires',
                'early_prelims' => 'Premiers combats',
                'announced' => 'Annoncés, ordre à venir',
                _ => 'Carte principale',
              },
              style: poster(20),
            ),
          ),
          if (t != null)
            Text('${event.confirmed ? '' : 'vers '}${frTime(t)}',
                style: const TextStyle(color: dim, fontSize: 16)),
        ],
      ),
    );
  }
}

class EventPage extends StatelessWidget {
  const EventPage(this.store, this.event, {super.key});
  final Store store;
  final Event event;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          backgroundColor: night,
          surfaceTintColor: Colors.transparent,
        ),
        body: ListenableBuilder(
          listenable: store,
          builder: (context, _) => ListView(
            padding: EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(context).bottom),
            children: [EventHeader(event), EventBody(store, event)],
          ),
        ),
      );
}

class EventHeader extends StatelessWidget {
  const EventHeader(this.event, {super.key});
  final Event event;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(event.title, style: poster(26)),
          const SizedBox(height: 6),
          Text(whenLine(event), style: const TextStyle(fontSize: 16)),
          Text([event.venue, event.city].where((s) => s.isNotEmpty).join(', '),
              style: const TextStyle(color: dim, fontSize: 15, height: 1.4)),
        ]),
      );
}

class MainEvent extends StatefulWidget {
  const MainEvent(this.fight, this.mode, this.onTap, {super.key});
  final Fight fight;
  final AlertMode mode;
  final VoidCallback onTap;

  @override
  State<MainEvent> createState() => _MainEventState();
}

class _MainEventState extends State<MainEvent> with TickerProviderStateMixin {
  late final _breath =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2800));
  late final _enter =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 650));
  late final _slide = CurvedAnimation(parent: _enter, curve: Curves.easeOutCubic);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Respecte le réglage « supprimer les animations » du téléphone.
    if (MediaQuery.disableAnimationsOf(context)) {
      _enter.value = 1;
      _breath.stop();
    } else {
      if (!_enter.isCompleted) _enter.forward();
      if (!_breath.isAnimating) _breath.repeat();
    }
  }

  @override
  void dispose() {
    _slide.dispose();
    _enter.dispose();
    _breath.dispose();
    super.dispose();
  }

  /// Chaque combattant entre par son côté.
  Widget _corner(bool red, double lean) => SlideTransition(
        position: Tween(begin: Offset(red ? -1 : 1, 0), end: Offset.zero).animate(_slide),
        child: ClipPath(
          clipper: Slant(left: red, lean: lean),
          child: Portrait(widget.fight, red: red, breath: _breath),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final fight = widget.fight, mode = widget.mode, onTap = widget.onTap;
    final on = mode != AlertMode.none;
    return GestureDetector(
      onTap: onTap,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        LayoutBuilder(builder: (context, box) {
          final w = box.maxWidth;
          final h = (w * 1.02).clamp(300.0, 460.0);
          const lean = 56.0;
          final half = w / 2 + lean / 2;
          return SizedBox(
            height: h,
            child: Stack(children: [
              Positioned(
                left: 0, top: 0, bottom: 0, width: half - 2,
                child: _corner(true, lean),
              ),
              Positioned(
                right: 0, top: 0, bottom: 0, width: half - 2,
                child: _corner(false, lean),
              ),
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [0.38, 0.82],
                      colors: [Color(0x001D1630), night],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 20, right: 20, bottom: 0,
                child: Column(children: [
                  _name(fight.red, Alignment.centerLeft),
                  _name(fight.blue, Alignment.centerRight),
                ]),
              ),
            ]),
          );
        }),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(
              '${fight.title ? 'Combat pour le titre' : 'Combat principal'}, ${fight.category.toLowerCase()}, ${fight.rounds} rounds',
              style: const TextStyle(color: dim, fontSize: 15),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              style: on
                  ? null
                  : FilledButton.styleFrom(backgroundColor: bone, foregroundColor: night),
              onPressed: onTap,
              icon: Icon(alertIcon(mode)),
              label: Text(on ? '${alertLabel(mode)} activé${mode == AlertMode.alarm ? '' : 'e'}' : alertLabel(mode)),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _name(Fighter f, Alignment side) => Align(
        alignment: side,
        child: Column(
          crossAxisAlignment: side == Alignment.centerLeft
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.end,
          children: [
            FittedBox(fit: BoxFit.scaleDown, child: Text(f.lastName, style: poster(50))),
            CountryLine(f),
          ],
        ),
      );
}

class BoutRow extends StatelessWidget {
  const BoutRow(this.fight, this.mode, this.onTap,
      {super.key, required this.store, required this.event});
  final Store store;
  final Event event;
  final Fight fight;
  final AlertMode mode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final done = store.isDone(event, fight);
    final current = store.currentFight(event)?.id == fight.id;
    final on = !done && (current || mode != AlertMode.none);
    return InkWell(
      onTap: onTap,
      child: Container(
        height: 124,
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: mat, width: 2))),
        child: Row(children: [
          SizedBox(
            width: 84,
            height: double.infinity,
            child: ClipPath(
                clipper: const Slant(left: true, lean: 20),
                child: Portrait(fight, red: true)),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Flexible(child: _name(fight.red, false)),
                  Flexible(child: _name(fight.blue, true)),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(done
                            ? Icons.check
                            : current
                                ? Icons.sports_mma
                                : alertIcon(mode), size: 18, color: on ? bell : dim),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                          done
                              ? 'Terminé'
                              : current
                                  ? 'En cours'
                                  : on
                                      ? alertLabel(mode)
                                      : fight.category,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: on ? bell : dim,
                              fontSize: 14,
                              fontWeight: on ? FontWeight.w600 : FontWeight.w400)),
                    ),
                  ]),
                ],
              ),
            ),
          ),
          SizedBox(
            width: 84,
            height: double.infinity,
            child: ClipPath(
                clipper: const Slant(left: false, lean: 20),
                child: Portrait(fight, red: false)),
          ),
        ]),
      ),
    );
  }

  Widget _name(Fighter f, bool right) {
    final flag = Row(mainAxisSize: MainAxisSize.min, children: [
      if (store.isFavorite(f)) const Icon(Icons.star, size: 16, color: bell),
      Text(f.flag, style: const TextStyle(fontSize: 16, fontFamilyFallback: ['Emoji'])),
    ]);
    final name = Flexible(
      child: FittedBox(
          fit: BoxFit.scaleDown, child: Text(f.lastName, style: poster(23))),
    );
    return Row(
      mainAxisAlignment: right ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: right
          ? [name, const SizedBox(width: 7), flag]
          : [flag, const SizedBox(width: 7), name],
    );
  }
}

class _FightSheet extends StatefulWidget {
  const _FightSheet(this.store, this.event, this.fight);
  final Store store;
  final Event event;
  final Fight fight;

  @override
  State<_FightSheet> createState() => _FightSheetState();
}

class _FightSheetState extends State<_FightSheet> {
  late AlertMode mode = widget.store.modeOf(widget.fight);

  @override
  Widget build(BuildContext context) {
    final f = widget.fight;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text(f.red.name, style: poster(24))),
            const SizedBox(width: 16),
            Expanded(
                child: Text(f.blue.name, textAlign: TextAlign.right, style: poster(24))),
          ]),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            _favorite(f.red),
            _favorite(f.blue),
          ]),
          const Row(children: [
            Expanded(child: SizedBox(height: 4, child: ColoredBox(color: redCorner))),
            Expanded(child: SizedBox(height: 4, child: ColoredBox(color: blueCorner))),
          ]),
          const SizedBox(height: 6),
          _compare(CountryLine(f.red), 'Pays', CountryLine(f.blue)),
          if (f.red.record != null || f.blue.record != null)
            _compare(Text(f.red.record ?? '–'), 'Palmarès', Text(f.blue.record ?? '–')),
          if (f.red.nickname != null || f.blue.nickname != null)
            _compare(Text(f.red.nickname ?? '–'), 'Surnom', Text(f.blue.nickname ?? '–')),
          const SizedBox(height: 14),
          Text(_when(), style: const TextStyle(fontSize: 16, height: 1.4)),
          const SizedBox(height: 14),
          for (final (m, title, detail) in const [
            (AlertMode.alarm, 'Réveil', 'Sonne même en mode silencieux'),
            (AlertMode.notification, 'Notification', 'Une alerte discrète'),
            (AlertMode.none, 'Rien', 'Pas d’alerte pour ce combat'),
          ])
            _choice(m, title, detail),
          TextButton.icon(
            onPressed: () => sharePoster(widget.event, f),
            icon: const Icon(Icons.ios_share),
            label: const Text("Partager l'affiche"),
          ),
        ]),
      ),
    );
  }

  Widget _favorite(Fighter x) {
    final on = widget.store.isFavorite(x);
    return TextButton.icon(
      style: TextButton.styleFrom(padding: EdgeInsets.zero, foregroundColor: on ? bell : dim),
      onPressed: () async {
        await widget.store.toggleFavorite(x.name);
        if (mounted) setState(() => mode = widget.store.modeOf(widget.fight));
      },
      icon: Icon(on ? Icons.star : Icons.star_border),
      label: Text(on ? 'Favori' : 'Suivre'),
    );
  }

  String _when() {
    final f = widget.fight, e = widget.event;
    if (widget.store.isDone(e, f)) return 'Ce combat est terminé.';
    if (widget.store.currentFight(e)?.id == f.id) return 'Ce combat est en cours ou va commencer.';
    final t = widget.store.estimate(e, f);
    if (t == null) {
      return f.section == 'announced'
          ? "L'ordre de passage n'est pas encore connu. Ton alerte sera réglée toute seule dès l'annonce."
          : "L'heure n'est pas encore connue. Ton alerte sera réglée toute seule dès l'annonce.";
    }
    final text = 'Début estimé : ${frDay(t)} vers ${frTime(t)}.';
    if (mode == AlertMode.none) return text;
    final at = widget.store.alertTime(e, f);
    return at == null
        ? "$text Trop tard pour programmer l'alerte."
        : '$text Alerte à ${frTime(at)}.';
  }

  Widget _compare(Widget a, String label, Widget b) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: DefaultTextStyle.merge(
          style: const TextStyle(fontSize: 16),
          child: Row(children: [
            Expanded(child: a),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(label, style: const TextStyle(color: dim, fontSize: 14)),
            ),
            Expanded(child: Align(alignment: Alignment.centerRight, child: b)),
          ]),
        ),
      );

  Widget _choice(AlertMode m, String title, String detail) {
    final on = m == mode;
    final ink = on ? night : bone;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: on ? bell : night,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () {
            setState(() => mode = m);
            widget.store.setMode(widget.fight, m);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(children: [
              Icon(m == AlertMode.none ? Icons.notifications_off_outlined : alertIcon(m),
                  color: ink),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title,
                      style: TextStyle(color: ink, fontSize: 17, fontWeight: FontWeight.w600)),
                  Text(detail, style: TextStyle(color: on ? night : dim, fontSize: 14)),
                ]),
              ),
              if (on) const Icon(Icons.check, color: night),
            ]),
          ),
        ),
      ),
    );
  }
}

