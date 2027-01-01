import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'card.dart';
import 'look.dart';

const _channel = MethodChannel('reveil/alerts');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(ReveilApp(card: await loadCard()));
}

/// Vraie carte si elle a été récupérée à la fabrication, sinon carte de démo.
Future<FightCard> loadCard() async {
  try {
    return _parse(await rootBundle.loadString('assets/card/live.json'));
  } catch (_) {
    return _parse(await rootBundle.loadString('assets/card/demo.json'));
  }
}

FightCard _parse(String s) => FightCard.fromJson(jsonDecode(s) as Map<String, dynamic>);

class ReveilApp extends StatelessWidget {
  const ReveilApp({super.key, required this.card});
  final FightCard card;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Réveil Combat',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: HomePage(card: card),
      );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.card});
  final FightCard card;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  late final evening = FightNight(widget.card.fights);
  final Map<String, AlertMode> modes = {};
  Map<String, bool> status = {};
  int delay = 10;
  String? message;

  AlertMode modeOf(Fight f) => modes[f.id] ?? AlertMode.none;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _refreshStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshStatus();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      for (final f in widget.card.fights) {
        modes[f.id] = AlertMode.values[(prefs.getInt('mode_${f.id}') ?? 0).clamp(0, 2)];
      }
    });
  }

  Future<void> _refreshStatus() async {
    final s = await _channel.invokeMapMethod<String, bool>('status');
    if (mounted) setState(() => status = s ?? {});
  }

  Future<void> _setMode(Fight f, AlertMode m) async {
    setState(() => modes[f.id] = m);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('mode_${f.id}', m.index);
  }

  Future<void> _advance() async {
    final next = evening.advance();
    final mode = next == null ? AlertMode.none : modeOf(next);
    String text;
    try {
      await _channel.invokeMethod<void>('cancel');
      if (next == null) {
        text = 'La soirée est terminée.';
      } else if (mode == AlertMode.none) {
        text = '${next.names} : aucune alerte choisie pour ce combat.';
      } else {
        await _channel.invokeMethod<void>('schedule', {
          'title': next.names,
          'body': '${next.category}. Le combat va bientôt commencer.',
          'mode': mode.name,
          'delaySeconds': delay,
          'red': next.red.lastName,
          'blue': next.blue.lastName,
          'redPhoto': next.red.photo,
          'bluePhoto': next.blue.photo,
        });
        final what = mode == AlertMode.alarm ? 'Le réveil sonne' : 'La notification arrive';
        text = '$what dans $delay secondes. Verrouille ton téléphone.';
      }
    } on PlatformException catch (e) {
      text = "L'alerte n'a pas pu être programmée : ${e.message}";
    }
    if (mounted) setState(() => message = text);
  }

  Future<void> _reset() async {
    await _channel.invokeMethod<void>('cancel');
    if (!mounted) return;
    setState(() {
      evening.reset();
      message = null;
    });
  }

  String get _summary {
    final alarms = modes.values.where((m) => m == AlertMode.alarm).length;
    final notes = modes.values.where((m) => m == AlertMode.notification).length;
    if (alarms + notes == 0) return 'Touche un combat pour choisir ton alerte.';
    return [
      if (alarms > 0) '$alarms réveil${alarms > 1 ? 's' : ''}',
      if (notes > 0) '$notes notification${notes > 1 ? 's' : ''}',
    ].join(' et ');
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.card;
    final main = card.fights.last;
    final others = card.fights.reversed.skip(1).toList();
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.only(bottom: 32 + MediaQuery.paddingOf(context).bottom),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 8, 14),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(card.title, style: poster(28)),
                    const SizedBox(height: 4),
                    Text(
                      card.start == null ? 'Combattants inventés' : frenchDate(card.start!),
                      style: const TextStyle(color: dim, fontSize: 16),
                    ),
                  ]),
                ),
                TextButton(onPressed: _openTest, child: const Text('Tester')),
              ]),
            ),
            if (status['notifications'] == false)
              const _Fix('Les notifications sont bloquées.', 'Autoriser', 'allowNotifications'),
            if (status['fullScreen'] == false)
              const _Fix("Le réveil ne peut pas s'afficher en plein écran.", 'Autoriser',
                  'allowFullScreen'),
            if (status['volume'] == false)
              const _Fix('Le volume des alarmes est à zéro.', 'Régler', 'openSound'),
            _MainEvent(main, modeOf(main), () => _openFight(main)),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Text(_summary,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            ),
            for (var i = 0; i < others.length; i++) ...[
              if (i == 0 || others[i].section != others[i - 1].section)
                if (!(i == 0 && others[i].section == main.section))
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
                    child: Text(
                      switch (others[i].section) {
                        'prelims' => 'Préliminaires',
                        'early_prelims' => 'Premiers combats',
                        _ => 'Carte principale',
                      },
                      style: poster(20),
                    ),
                  ),
              _BoutRow(others[i], modeOf(others[i]), () => _openFight(others[i])),
            ],
            if (!card.demo)
              TextButton(
                onPressed: () => _openUrl('https://www.ufcalendar.com'),
                child: const Text('Data by UFCalendar'),
              ),
          ],
        ),
      ),
    );
  }

  void _openFight(Fight f) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => _FightSheet(f, modeOf(f), (m) => _setMode(f, m)),
      );

  void _openTest() => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (_) => StatefulBuilder(builder: (context, refresh) {
          final n = evening.current;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Tester les alertes', style: poster(24)),
                  const SizedBox(height: 8),
                  Text(
                    message ??
                        'Fais avancer la soirée combat par combat. Ton alerte part à la fin du combat précédent.',
                    style: const TextStyle(fontSize: 16, height: 1.4),
                  ),
                  const SizedBox(height: 14),
                  Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    const Text('Délai', style: TextStyle(color: dim)),
                    for (final s in const [10, 30, 120])
                      ChoiceChip(
                        label: Text(s < 60 ? '$s s' : '${s ~/ 60} min'),
                        showCheckmark: false,
                        selected: delay == s,
                        selectedColor: bell,
                        labelStyle: TextStyle(color: delay == s ? night : bone),
                        onSelected: (_) {
                          setState(() => delay = s);
                          refresh(() {});
                        },
                      ),
                  ]),
                  const SizedBox(height: 14),
                  FilledButton(
                    onPressed: () async {
                      await (evening.over ? _reset() : _advance());
                      if (context.mounted) refresh(() {});
                    },
                    child: Text(evening.over
                        ? 'Recommencer'
                        : evening.notStarted
                            ? 'Commencer la soirée'
                            : 'Terminer le combat ${n + 1} sur ${widget.card.fights.length}'),
                  ),
                ],
              ),
            ),
          );
        }),
      );
}

Future<void> _openUrl(String url) => _channel.invokeMethod<void>('openUrl', {'url': url});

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

class _MainEvent extends StatelessWidget {
  const _MainEvent(this.fight, this.mode, this.onTap);
  final Fight fight;
  final AlertMode mode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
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
                child: ClipPath(
                    clipper: const Slant(left: true, lean: lean),
                    child: Portrait(fight.red, red: true)),
              ),
              Positioned(
                right: 0, top: 0, bottom: 0, width: half - 2,
                child: ClipPath(
                    clipper: const Slant(left: false, lean: lean),
                    child: Portrait(fight.blue, red: false)),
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

class _BoutRow extends StatelessWidget {
  const _BoutRow(this.fight, this.mode, this.onTap);
  final Fight fight;
  final AlertMode mode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final on = mode != AlertMode.none;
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
                child: Portrait(fight.red, red: true)),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _name(fight.red, false),
                  _name(fight.blue, true),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(alertIcon(mode), size: 18, color: on ? bell : dim),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(on ? alertLabel(mode) : fight.category,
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
                child: Portrait(fight.blue, red: false)),
          ),
        ]),
      ),
    );
  }

  Widget _name(Fighter f, bool right) {
    final flag = Text(f.flag,
        style: const TextStyle(fontSize: 16, fontFamilyFallback: ['Emoji']));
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
  const _FightSheet(this.fight, this.initial, this.onChanged);
  final Fight fight;
  final AlertMode initial;
  final ValueChanged<AlertMode> onChanged;

  @override
  State<_FightSheet> createState() => _FightSheetState();
}

class _FightSheetState extends State<_FightSheet> {
  late AlertMode mode = widget.initial;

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
          const SizedBox(height: 10),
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
          const SizedBox(height: 16),
          for (final (m, title, detail) in const [
            (AlertMode.alarm, 'Réveil', 'Sonne même en mode silencieux'),
            (AlertMode.notification, 'Notification', 'Une alerte discrète'),
            (AlertMode.none, 'Rien', 'Pas d’alerte pour ce combat'),
          ])
            _choice(m, title, detail),
          for (final x in [f.red, f.blue])
            if (x.credit != null)
              InkWell(
                onTap: x.source == null ? null : () => _openUrl(x.source!),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text('Photo de ${x.name} : ${x.credit}, recadrée',
                      style: const TextStyle(color: dim, fontSize: 13)),
                ),
              ),
        ]),
      ),
    );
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
            widget.onChanged(m);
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
            onPressed: () => _channel.invokeMethod<void>(method),
            child: Text(action),
          ),
        ]),
      );
}
