import 'dart:async';

import 'package:flutter/material.dart';

import 'art.dart';
import 'calendar.dart';
import 'look.dart';
import 'night.dart';
import 'pages.dart';
import 'picks.dart';
import 'results.dart';
import 'store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Art.load();
  } catch (_) {/* sans dessins, l'app garde les couleurs des coins */}
  runApp(ReveilApp(store: await Store.open()));
}

/// Lancée deux fois par jour par Android, sans écran : calendrier et favoris à jour.
@pragma('vm:entry-point')
Future<void> background() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await (await Store.open()).refresh();
  } finally {
    await channel.invokeMethod<void>('done');
  }
}

class ReveilApp extends StatelessWidget {
  const ReveilApp({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Réveil Combat',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        // Les lignes ont une hauteur fixe : on suit la taille de texte du téléphone jusqu'à 130 %.
        builder: (context, child) =>
            MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: child!),
        home: Shell(store: store),
      );
}

class Shell extends StatefulWidget {
  const Shell({super.key, required this.store});
  final Store store;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  int tab = 0;
  Timer? _minute;

  Store get store => widget.store;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _minute = Timer.periodic(const Duration(minutes: 1), (t) {
      if (!mounted) return;
      setState(() {}); // fait avancer le compte à rebours
      if (t.tick.isEven) store.poll();
    });
    _update();
  }

  Future<void> _update() async {
    await store.readStatus();
    await store.refresh();
    await store.poll();
  }

  @override
  void dispose() {
    _minute?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _update();
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: store,
        builder: (context, _) => Scaffold(
          body: SafeArea(
            bottom: false,
            child: switch (tab) {
              0 => TodayTab(store, key: const PageStorageKey('today')),
              1 => UpcomingTab(store, key: const PageStorageKey('upcoming')),
              _ => SettingsTab(store, key: const PageStorageKey('settings')),
            },
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: tab,
            onDestinationSelected: (i) => setState(() => tab = i),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.sports_mma), label: 'Aujourd’hui'),
              NavigationDestination(icon: Icon(Icons.calendar_month), label: 'À venir'),
              NavigationDestination(icon: Icon(Icons.tune), label: 'Paramètres'),
            ],
          ),
        ),
      );
}

/// Ce qui empêcherait une alerte de fonctionner.
List<Widget> problems(Store store) => [
      if (store.status['notifications'] == false)
        const _Fix('Les notifications sont bloquées.', 'Autoriser', 'allowNotifications'),
      if (store.status['fullScreen'] == false)
        const _Fix("Le réveil ne peut pas s'afficher en plein écran.", 'Autoriser',
            'allowFullScreen'),
      if (store.status['volume'] == false)
        const _Fix('Le volume des alarmes est à zéro.', 'Régler', 'openSound'),
    ];

class TodayTab extends StatelessWidget {
  const TodayTab(this.store, {super.key});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final t = now();
    final list = store.upcoming;
    final today = list.where((e) => e.isOn(t)).toList();
    return RefreshIndicator(
      onRefresh: store.refresh,
      child: ListView(
        padding: const EdgeInsets.only(top: 16, bottom: 24),
        children: [
          ...problems(store),
          if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                  'Aucun combat dans le calendrier. Connecte-toi à internet, puis tire vers le bas pour actualiser.',
                  style: TextStyle(fontSize: 17, height: 1.4)),
            )
          else if (today.isNotEmpty)
            for (final e in today) ...[
              EventHeader(e),
              _Tonight(store, e),
              EventBody(store, e),
            ]
          else
            ..._next(context, list.first, t),
        ],
      ),
    );
  }

  List<Widget> _next(BuildContext context, Event e, DateTime t) {
    final wait = e.start != null
        ? countdown(e.start!.difference(t))
        : countdown(Duration(
            days: DateTime.utc(e.date.year, e.date.month, e.date.day)
                .difference(DateTime.utc(t.year, t.month, t.day))
                .inDays));
    final main = e.mainFight;
    void open() => Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => EventPage(store, e)));
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text("Pas de combat aujourd'hui. Prochaine soirée dans",
              style: TextStyle(color: dim, fontSize: 16)),
          FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(wait, style: poster(68, color: bell))),
          const SizedBox(height: 8),
          Text(e.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text('${whenLine(e)}, ${e.city}',
              style: const TextStyle(color: dim, fontSize: 15, height: 1.4)),
        ]),
      ),
      if (main != null)
        MainEvent(main, store.modeOf(main), () => openFight(context, store, e, main)),
      if (e.fights.isNotEmpty) PicksButton(store, e),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
        child: TextButton(
          onPressed: open,
          child: Text(e.fights.isEmpty
              ? 'Voir la soirée'
              : 'Voir les ${e.fights.length} combats de la soirée'),
        ),
      ),
    ];
  }
}

/// Où en est la soirée, sans jamais dire qui a gagné.
class _Tonight extends StatelessWidget {
  const _Tonight(this.store, this.event);
  final Store store;
  final Event event;

  @override
  Widget build(BuildContext context) {
    final n = store.doneCount(event);
    final current = store.currentFight(event);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Row(children: [
        Expanded(
          child: Text(
            current != null
                ? 'Combat ${n! + 1} : ${current.names}'
                : n != null
                    ? 'La soirée est terminée.'
                    : store.isRunning(event)
                        ? 'La soirée a commencé.'
                        : 'Les heures se recaleront en direct pendant la soirée.',
            style: const TextStyle(fontSize: 16, height: 1.3),
          ),
        ),
        const SizedBox(width: 12),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
              foregroundColor: bone,
              side: const BorderSide(color: dim),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
          onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => NightPage(store, event))),
          icon: const Icon(Icons.nightlight_round, size: 18),
          label: const Text('Mode nuit'),
        ),
      ]),
    );
  }
}

class UpcomingTab extends StatelessWidget {
  const UpcomingTab(this.store, {super.key});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final list = store.upcoming;
    return RefreshIndicator(
      onRefresh: store.refresh,
      child: ListView(
        padding: const EdgeInsets.only(top: 16, bottom: 24),
        children: [
          if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text('Aucune soirée annoncée pour le moment.'),
            ),
          for (var i = 0; i < list.length; i++) ...[
            if (i == 0 || list[i].startOrDay.month != list[i - 1].startOrDay.month)
              Padding(
                padding: EdgeInsets.fromLTRB(20, i == 0 ? 4 : 28, 20, 10),
                child: Text(
                    '${cap(months[list[i].startOrDay.month - 1])} ${list[i].startOrDay.year}',
                    style: poster(28)),
              ),
            _EventRow(store, list[i]),
          ],
          if (store.past.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 32, 20, 4),
              child: Text('Résultats', style: poster(28)),
            ),
          for (final e in store.past)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              title: Text(e.title),
              subtitle: Text(
                  !e.fights.any((f) => f.method != null)
                      ? '${cap(frDay(e.date))}, en attente'
                      : store.score(e).$2 > 0
                          ? '${cap(frDay(e.date))}, ton score est prêt'
                          : cap(frDay(e.date)),
                  style: TextStyle(color: store.score(e).$2 > 0 ? bell : dim)),
              trailing: const Icon(Icons.chevron_right, color: dim),
              onTap: () => openResults(context, store, e),
            ),
        ],
      ),
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow(this.store, this.event);
  final Store store;
  final Event event;

  @override
  Widget build(BuildContext context) {
    final d = event.startOrDay;
    final f = event.mainFight;
    final alerts = event.fights.where((f) => store.modeOf(f) != AlertMode.none).length;
    return InkWell(
      onTap: () => Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => EventPage(store, event))),
      child: Container(
        height: 116,
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: mat, width: 2))),
        child: Row(children: [
          SizedBox(
            width: 76,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(children: [
                Text('${d.day}', style: poster(38)),
                Text(days[d.weekday - 1], style: const TextStyle(color: dim, fontSize: 13)),
              ]),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(event.title.split(':').first,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: event.isNumbered ? bell : dim,
                          fontSize: 14,
                          fontWeight: FontWeight.w600)),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                          f == null
                              ? 'Affiche à venir'
                              : '${f.red.lastName}\n${f.blue.lastName}',
                          style: poster(20)),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                      alerts > 0
                          ? '$alerts alerte${alerts > 1 ? 's' : ''}'
                          : event.city.split(',').first,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: alerts > 0 ? bell : dim, fontSize: 14)),
                ],
              ),
            ),
          ),
          if (f != null)
            SizedBox(
              width: 140,
              child: Stack(children: [
                Positioned(
                  left: 0, top: 0, bottom: 0, width: 78,
                  child: ClipPath(
                      clipper: const _Band(), child: Portrait(f, red: true)),
                ),
                Positioned(
                  right: 0, top: 0, bottom: 0, width: 78,
                  child: ClipPath(
                      clipper: const Slant(left: false, lean: 18),
                      child: Portrait(f, red: false)),
                ),
              ]),
            )
          else
            const Padding(
              padding: EdgeInsets.only(right: 16),
              child: Icon(Icons.chevron_right, color: dim),
            ),
        ]),
      ),
    );
  }
}

/// Bande penchée des deux côtés.
class _Band extends CustomClipper<Path> {
  const _Band();
  @override
  Path getClip(Size s) => Path()
    ..moveTo(18, 0)
    ..lineTo(s.width, 0)
    ..lineTo(s.width - 18, s.height)
    ..lineTo(0, s.height)
    ..close();
  @override
  bool shouldReclip(_Band old) => false;
}

class SettingsTab extends StatelessWidget {
  const SettingsTab(this.store, {super.key});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final u = store.updated;
    Future<void> test(AlertMode m) async {
      await store.test(m);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(const SnackBar(
            content: Text('Essai dans 10 secondes. Verrouille ton téléphone.')));
    }

    return ListView(
      padding: const EdgeInsets.only(top: 16, bottom: 32),
      children: [
        ...problems(store),
        const _Group('Alertes'),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: Text("Me prévenir avant l'heure estimée du combat",
              style: TextStyle(fontSize: 16)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: SegmentedButton<int>(
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              selectedBackgroundColor: bell,
              selectedForegroundColor: night,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            segments: const [
              ButtonSegment(value: 5, label: Text('5 min')),
              ButtonSegment(value: 10, label: Text('10')),
              ButtonSegment(value: 20, label: Text('20')),
              ButtonSegment(value: 30, label: Text('30')),
            ],
            selected: {store.lead},
            onSelectionChanged: (s) => store.setLead(s.first),
          ),
        ),
        const SizedBox(height: 12),
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 20),
          title: const Text('Sonnerie du réveil'),
          subtitle: Text(store.status['ringtone'] as String? ?? 'Sonnerie du téléphone',
              style: const TextStyle(color: dim)),
          trailing: const Icon(Icons.chevron_right, color: dim),
          onTap: () => channel.invokeMethod<void>('pickRingtone'),
        ),
        SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 20),
          title: const Text('Volume progressif'),
          subtitle: const Text('Monte en 30 secondes', style: TextStyle(color: dim)),
          value: store.ramp,
          onChanged: (v) => store.setFlag('ramp', v),
        ),
        SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 20),
          title: const Text('Vibreur'),
          value: store.vibrate,
          onChanged: (v) => store.setFlag('vibrate', v),
        ),
        const _Group('Favoris'),
        if (store.favorites.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Text(
                'Ouvre un combat et touche « Suivre » : le réveil se réglera tout seul à chaque combat de ce combattant.',
                style: TextStyle(color: dim, height: 1.4)),
          ),
        for (final name in store.favorites)
          Builder(builder: (context) {
            final next = store.nextFight(name);
            return ListTile(
              contentPadding: const EdgeInsets.only(left: 20, right: 8),
              title: Text(name),
              subtitle: Text(
                  next == null
                      ? 'Aucun combat annoncé'
                      : '${next.$2.names}, ${frDay(next.$1.startOrDay)}',
                  style: const TextStyle(color: dim)),
              trailing: IconButton(
                  tooltip: 'Ne plus suivre $name',
                  onPressed: () => store.toggleFavorite(name),
                  icon: const Icon(Icons.star, color: bell)),
              onTap: next == null ? null : () => openFight(context, store, next.$1, next.$2),
            );
          }),
        const _Group('Essayer'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(children: [
            Expanded(
              child: FilledButton(
                  onPressed: () => test(AlertMode.alarm), child: const Text('Réveil')),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: bone, foregroundColor: night),
                  onPressed: () => test(AlertMode.notification),
                  child: const Text('Notification')),
            ),
          ]),
        ),
        const _Group('Calendrier'),
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 20),
          title: const Text('Actualiser'),
          subtitle: Text(
              [
                if (u != null) 'Données du ${frDay(u)} à ${frTime(u)}.',
                if (store.offline) 'Connexion impossible pour le moment.',
              ].join(' '),
              style: const TextStyle(color: dim)),
          trailing: const Icon(Icons.refresh, color: dim),
          onTap: store.refresh,
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 4, 20, 0),
          child: Text(
              "Les heures sont à l'heure de ton téléphone. Celle de chaque combat est une estimation. Pendant la soirée, elle se recale en direct grâce aux messages publics de Bluesky.",
              style: TextStyle(color: dim, height: 1.4)),
        ),
        const _Group('Vie privée'),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: Text(
              "Pas de compte, pas de serveur, pas de base de données. Tes choix restent dans ce téléphone et n'en sortent pas.",
              style: TextStyle(height: 1.4)),
        ),
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 20),
          title: const Text('Tout effacer'),
          subtitle: const Text('Alertes, favoris, pronostics et réglages', style: TextStyle(color: dim)),
          trailing: const Icon(Icons.delete_outline, color: dim),
          onTap: () async {
            final yes = await showDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                backgroundColor: mat,
                title: const Text('Tout effacer ?'),
                content: const Text('Tes alertes programmées seront annulées.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Garder')),
                  TextButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Tout effacer')),
                ],
              ),
            );
            if (yes == true) await store.erase();
          },
        ),
        const _Group('À propos'),
        for (final (title, detail, url) in const [
          ('Wikipédia', 'Cartes et palmarès, licence CC BY-SA 4.0',
              'https://en.wikipedia.org/wiki/List_of_UFC_events'),
          ('Bluesky', 'Messages publics lus pendant la soirée, jamais enregistrés',
              'https://bsky.app'),
          ('Wikidata', 'Pays des combattants, domaine public', 'https://www.wikidata.org'),
        ])
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
            title: Text(title),
            subtitle: Text(detail, style: const TextStyle(color: dim)),
            trailing: const Icon(Icons.open_in_new, color: dim, size: 20),
            onTap: () => openUrl(url),
          ),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 20, 0),
          child: Text(
              "Application indépendante, sans lien avec l'UFC. Les combattants sont des dessins génériques, pas des portraits.",
              style: TextStyle(color: dim)),
        ),
      ],
    );
  }
}

class _Group extends StatelessWidget {
  const _Group(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
        child: Text(title, style: poster(22)),
      );
}

class _Fix extends StatelessWidget {
  const _Fix(this.text, this.action, this.method);
  final String text;
  final String action;
  final String method;

  @override
  Widget build(BuildContext context) => Container(
        color: mat,
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(20, 4, 8, 4),
        child: Row(children: [
          const Icon(Icons.warning_amber_rounded, color: bell),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
          TextButton(
            onPressed: () => channel.invokeMethod<void>(method),
            child: Text(action),
          ),
        ]),
      );
}
