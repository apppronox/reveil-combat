import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fight_night.dart';

const _ink = Color(0xFF14171C);
const _panel = Color(0xFF1F242C);
const _amber = Color(0xFFFFB020);
const _muted = Color(0xFFB8C0CC);

const _channel = MethodChannel('reveil/alerts');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ReveilApp());
}

class ReveilApp extends StatelessWidget {
  const ReveilApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Réveil Combat',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: _ink,
          colorScheme: const ColorScheme.dark(
            primary: _amber,
            onPrimary: _ink,
            secondaryContainer: _amber,
            onSecondaryContainer: _ink,
            surface: _ink,
          ),
        ),
        home: const HomePage(),
      );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  final night = FightNight(demoCard);
  final Map<String, AlertMode> modes = {};
  Map<String, bool> status = {};
  int delay = 10;
  String? message;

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
      for (final f in demoCard) {
        final i = prefs.getInt('mode_${f.id}') ?? 0;
        modes[f.id] = AlertMode.values[i.clamp(0, 2)];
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
    final next = night.advance();
    final mode = next == null ? AlertMode.none : modes[next.id] ?? AlertMode.none;
    String text;
    try {
      // L'alerte du combat précédent n'a plus lieu d'être.
      await _channel.invokeMethod<void>('cancel');
      if (next == null) {
        text = 'La soirée est terminée.';
      } else if (mode == AlertMode.none) {
        text = '${next.title} arrive. Aucune alerte choisie pour ce combat.';
      } else {
        await _channel.invokeMethod<void>('schedule', {
          'title': next.title,
          'body': '${next.category}. Le combat va bientôt commencer.',
          'mode': mode.name,
          'delaySeconds': delay,
        });
        final what = mode == AlertMode.alarm ? 'Le réveil sonne' : 'La notification arrive';
        text = '$what dans $delay secondes. Verrouille ton téléphone pour tester.';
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
      night.reset();
      message = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
          children: [
            const Text('Soirée de démo',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            const Text('Choisis comment être prévenu pour chaque combat.',
                style: TextStyle(color: _muted, fontSize: 15)),
            const SizedBox(height: 16),
            if (status['notifications'] == false)
              _Fix('Les notifications sont bloquées.', 'Autoriser', 'allowNotifications'),
            if (status['fullScreen'] == false)
              _Fix("Le réveil ne peut pas s'afficher en plein écran.", 'Autoriser', 'allowFullScreen'),
            if (status['volume'] == false)
              _Fix('Le volume des alarmes est à zéro.', 'Régler', 'openSound'),
            for (var i = 0; i < demoCard.length; i++) _fightTile(i),
          ],
        ),
      ),
      bottomNavigationBar: _simulator(),
    );
  }

  Widget _fightTile(int i) {
    final f = demoCard[i];
    final done = i < night.current;
    final now = i == night.current;
    return Opacity(
      opacity: done ? 0.45 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _panel,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: now ? _amber : Colors.transparent, width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(f.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(
              done ? '${f.category} · terminé' : now ? '${f.category} · en cours' : f.category,
              style: TextStyle(color: now ? _amber : _muted),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<AlertMode>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: AlertMode.none, label: Text('Rien')),
                  ButtonSegment(value: AlertMode.notification, label: Text('Notif')),
                  ButtonSegment(value: AlertMode.alarm, label: Text('Réveil')),
                ],
                selected: {modes[f.id] ?? AlertMode.none},
                onSelectionChanged: done || now ? null : (s) => _setMode(f, s.first),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _simulator() {
    final label = night.notStarted
        ? 'Simuler le début de la soirée'
        : 'Simuler la fin du combat ${night.current + 1}';
    return Container(
      color: _panel,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (message != null) ...[
                Text(message!, style: const TextStyle(fontSize: 15)),
                const SizedBox(height: 10),
              ],
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text('Alerte après', style: TextStyle(color: _muted)),
                  for (final s in const [10, 30, 120])
                    ChoiceChip(
                      label: Text(s < 60 ? '$s s' : '${s ~/ 60} min'),
                      showCheckmark: false,
                      selected: delay == s,
                      selectedColor: _amber,
                      labelStyle: TextStyle(color: delay == s ? _ink : Colors.white),
                      onSelected: (_) => setState(() => delay = s),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                onPressed: night.over ? _reset : _advance,
                child: Text(night.over ? 'Recommencer' : label,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              ),
            ],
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
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
        decoration: BoxDecoration(
          border: Border.all(color: _amber),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(children: [
          Expanded(child: Text(text)),
          TextButton(
            onPressed: () => _channel.invokeMethod<void>(method),
            child: Text(action),
          ),
        ]),
      );
}
