import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'art.dart';
import 'calendar.dart';

const channel = MethodChannel('reveil/alerts');
const dataUrl = 'https://raw.githubusercontent.com/apppronox/reveil-combat/data/';

class Store extends ChangeNotifier {
  Store(this._prefs);
  final SharedPreferences _prefs;

  List<Event> events = [];
  String _generated = '';
  Map<String, dynamic> status = {};
  bool offline = false;

  int get lead => _prefs.getInt('lead') ?? 10;
  bool get vibrate => _prefs.getBool('vibrate') ?? true;
  bool get ramp => _prefs.getBool('ramp') ?? true;
  DateTime? get updated => DateTime.tryParse(_generated)?.toLocal();

  /// Choix fait pour ce combat ; à défaut, un favori a droit au réveil.
  AlertMode modeOf(Fight f) {
    final chosen = _prefs.getInt('mode_${f.id}');
    if (chosen != null) return AlertMode.values[chosen.clamp(0, 2)];
    return isFavorite(f.red) || isFavorite(f.blue) ? AlertMode.alarm : AlertMode.none;
  }

  List<String> get favorites => _prefs.getStringList('favorites') ?? const [];
  bool isFavorite(Fighter f) => favorites.contains(f.name);

  Future<void> toggleFavorite(String name) async {
    final list = [...favorites];
    list.contains(name) ? list.remove(name) : list.add(name);
    await _prefs.setStringList('favorites', list..sort());
    notifyListeners();
    await sync();
  }

  /// Prochain combat annoncé d'un favori.
  (Event, Fight)? nextFight(String name) {
    for (final e in upcoming) {
      for (final f in e.fights) {
        if (!isDone(e, f) && (f.red.name == name || f.blue.name == name)) return (e, f);
      }
    }
    return null;
  }

  // --- Pronostics : gardés sur le téléphone, jamais envoyés.
  String? pickOf(Fight f) {
    final name = _prefs.getString('pick_${f.id}');
    return name == f.red.name || name == f.blue.name ? name : null;
  }

  Future<void> setPick(Fight f, String? name) async {
    name == null
        ? await _prefs.remove('pick_${f.id}')
        : await _prefs.setString('pick_${f.id}', name);
    notifyListeners();
  }

  int pickCount(Event e) => e.fights.where((f) => pickOf(f) != null).length;

  /// Fermé dès que le combat commence, ou au plus tard à son heure estimée.
  bool picksLocked(Event e, Fight f) {
    final begin = estimate(e, f);
    return isDone(e, f) ||
        currentFight(e)?.id == f.id ||
        (begin != null && !begin.isAfter(now())) ||
        !e.end.isAfter(now());
  }

  /// (bons pronostics, pronostics dont le résultat est connu)
  (int, int) score(Event e) {
    final judged = e.fights.where((f) => f.winner != null && pickOf(f) != null);
    return (judged.where((f) => f.winner == pickOf(f)).length, judged.length);
  }

  /// Soirées finies depuis moins d'un mois, la plus récente d'abord.
  List<Event> get past =>
      events.where((e) => !e.end.isAfter(now()) && e.fights.isNotEmpty).toList().reversed.toList();

  /// La même soirée dans le calendrier le plus récent.
  Event latest(Event e) => events.where((x) => x.id == e.id).firstOrNull ?? e;

  // --- Direct : calculé par le téléphone pendant la soirée.
  Map<String, dynamic> _live = {};
  Map<String, dynamic>? _liveOf(Event e) => _live[e.id] as Map<String, dynamic>?;
  List<Fight> _order(Event e) => e.fights.where((f) => f.section != 'announced').toList();

  /// Nombre de combats terminés, ou null si rien n'est encore sûr.
  int? doneCount(Event e) {
    final n = _liveOf(e)?['done'] as int?;
    return n == null || n == 0 ? null : n;
  }

  bool isRunning(Event e) =>
      e.start != null && !now().isBefore(e.start!) && now().isBefore(e.end);

  bool isDone(Event e, Fight f) {
    final n = doneCount(e);
    return f.done || (n != null && _order(e).indexWhere((x) => x.id == f.id) < n && f.section != 'announced');
  }

  Fight? currentFight(Event e) {
    final n = doneCount(e);
    final order = _order(e);
    return n == null || n >= order.length ? null : order[n];
  }

  /// Heure recalée par le direct si possible, sinon heure estimée d'avance.
  DateTime? estimate(Event e, Fight f) {
    final ms = (_liveOf(e)?['expect'] as Map<String, dynamic>?)?[f.id] as int?;
    return ms != null ? DateTime.fromMillisecondsSinceEpoch(ms) : e.estimate(f);
  }

  Future<void> readLive() async {
    final text = await channel.invokeMethod<String>('live');
    _live = text == null ? {} : jsonDecode(text) as Map<String, dynamic>;
    notifyListeners();
  }

  /// Interroge le direct pour la soirée en cours, s'il y en a une.
  Future<void> poll() async {
    for (final e in upcoming.where(isRunning)) {
      await channel.invokeMethod<bool>('poll', {'event': e.id});
    }
    await readLive();
  }

  static Future<Store> open() async {
    final store = Store(await SharedPreferences.getInstance());
    final saved = store._prefs.getString('calendar');
    if (saved != null) store._use(saved);
    try {
      store._use(await rootBundle.loadString('assets/calendar/calendar.json'));
    } catch (_) {/* fabriqué sans calendrier embarqué */}
    return store;
  }

  /// Garde le calendrier le plus récent. Un fichier abîmé est ignoré.
  bool _use(String text) {
    try {
      final j = jsonDecode(text) as Map<String, dynamic>;
      final generated = j['generated'] as String;
      if (generated.compareTo(_generated) <= 0) return false;
      events = parseEvents(j);
      _generated = generated;
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Soirées pas encore terminées.
  List<Event> get upcoming => events.where((e) => e.end.isAfter(now())).toList();

  Future<void> refresh() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.getUrl(Uri.parse('${dataUrl}calendar.json'));
      final response = await request.close().timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) throw HttpException('${response.statusCode}');
      final text = await response.transform(utf8.decoder).join();
      if (_use(text)) await _prefs.setString('calendar', text);
      offline = false;
    } catch (_) {
      offline = true;
    } finally {
      client.close();
    }
    notifyListeners();
    await sync();
  }

  Future<void> setMode(Fight f, AlertMode m) async {
    await _prefs.setInt('mode_${f.id}', m.index);
    notifyListeners();
    await sync();
  }

  Future<void> setLead(int minutes) async {
    await _prefs.setInt('lead', minutes);
    notifyListeners();
    await sync();
  }

  Future<void> setFlag(String key, bool value) async {
    await _prefs.setBool(key, value);
    notifyListeners();
    await sync();
  }

  /// Moment où l'alerte partira, ou null si elle ne peut pas être programmée.
  /// Choisie trop tard pour l'avance prévue, elle part au début du combat.
  DateTime? alertTime(Event e, Fight f) {
    final begin = estimate(e, f);
    if (begin == null || isDone(e, f) || !begin.isAfter(now())) return null;
    final at = begin.subtract(Duration(minutes: lead));
    return at.isAfter(now()) ? at : begin;
  }

  static String _look(Fight f, bool red) {
    final look = Look.of(f, red: red);
    return '${look.build}/${look.head}';
  }

  Map<String, Object?> _alert(Fight f, AlertMode m, String id, String body) => {
        'id': id,
        'title': f.names,
        'body': body,
        'mode': m.name,
        'red': f.red.lastName,
        'blue': f.blue.lastName,
        'redLook': _look(f, true),
        'blueLook': _look(f, false),
      };

  Map<String, Object?>? _planned(Event e, Fight f, AlertMode mode) {
    final at = alertTime(e, f);
    return at == null
        ? null
        : {
            ..._alert(f, mode, f.id, 'Début estimé à ${frTime(estimate(e, f)!)}.'),
            'event': e.id,
            'at': at.millisecondsSinceEpoch,
          };
  }

  /// Le combat suivant de la soirée : déjà choisi, on l'annonce ; sinon, on le propose.
  Map<String, Object?> _following(Event e, Fight f) {
    final order = _order(e);
    final rest = order.skip(order.indexWhere((x) => x.id == f.id) + 1);
    for (final n in rest) {
      if (modeOf(n) != AlertMode.none) return {'after': 'Prochaine alerte : ${n.names}.'};
    }
    final next = rest.isEmpty ? null : _planned(e, rest.first, AlertMode.alarm);
    return {if (next != null) 'next': jsonEncode(next)};
  }

  static Map<String, Object?> _eventData(Event e) {
    final main = e.mainFight;
    return {
      'id': e.id,
      'title': e.title,
      'day': e.startOrDay.millisecondsSinceEpoch,
      'start': e.start?.millisecondsSinceEpoch,
      'end': e.end.millisecondsSinceEpoch,
      'times': {for (final t in e.times.entries) t.key: t.value.millisecondsSinceEpoch},
      'fights': [
        for (final f in e.fights.where((f) => f.section != 'announced'))
          {'id': f.id, 'red': f.red.name, 'blue': f.blue.name, 'section': f.section}
      ],
      if (main != null) ...{
        'red': main.red.lastName,
        'blue': main.blue.lastName,
        'redLook': _look(main, true),
        'blueLook': _look(main, false),
      },
    };
  }

  /// Donne au téléphone les alertes à programmer et les soirées à suivre.
  Future<void> sync() async {
    final list = <Map<String, Object?>>[];
    for (final e in upcoming) {
      for (final f in e.fights) {
        final mode = modeOf(f);
        final alert = mode == AlertMode.none ? null : _planned(e, f, mode);
        if (alert != null) list.add({...alert, ..._following(e, f)});
      }
    }
    await channel.invokeMethod<void>('sync', {
      'alerts': jsonEncode(list),
      'events': jsonEncode([for (final e in upcoming) _eventData(e)]),
      'lead': lead,
      'vibrate': vibrate,
      'ramp': ramp,
    });
  }

  /// Retour à une app neuve : plus aucun choix, plus aucune alerte.
  Future<void> erase() async {
    await channel.invokeMethod<void>('erase');
    final calendar = _prefs.getString('calendar');
    await _prefs.clear();
    if (calendar != null) await _prefs.setString('calendar', calendar);
    notifyListeners();
    await sync();
    await readStatus();
  }

  Future<void> test(AlertMode m) async {
    for (final e in upcoming) {
      if (e.fights.isEmpty) continue;
      final at = now().add(const Duration(seconds: 10));
      await channel.invokeMethod<void>('test', {
        'alert': jsonEncode({
          ..._alert(e.fights.last, m, 'test', 'Ceci est un essai.'),
          'at': at.millisecondsSinceEpoch,
        }),
      });
      return;
    }
  }

  Future<void> readStatus() async {
    await _prefs.reload(); // un choix a pu être fait depuis l'écran de réveil
    status = await channel.invokeMapMethod<String, dynamic>('status') ?? {};
    await readLive();
  }
}

Future<void> openUrl(String url) => channel.invokeMethod<void>('openUrl', {'url': url});
