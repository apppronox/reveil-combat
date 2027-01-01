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

  AlertMode modeOf(Fight f) =>
      AlertMode.values[(_prefs.getInt('mode_${f.id}') ?? 0).clamp(0, 2)];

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
  DateTime? alertTime(Event e, Fight f) {
    final at = e.estimate(f)?.subtract(Duration(minutes: lead));
    return at == null || f.done || !at.isAfter(now()) ? null : at;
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

  /// Remplace toutes les alertes programmées sur le téléphone.
  Future<void> sync() async {
    final list = <Map<String, Object?>>[];
    for (final e in upcoming) {
      for (final f in e.fights) {
        final mode = modeOf(f);
        final at = alertTime(e, f);
        if (mode == AlertMode.none || at == null) continue;
        list.add({
          ..._alert(f, mode, f.id, 'Début estimé à ${frTime(e.estimate(f)!)}.'),
          'at': at.millisecondsSinceEpoch,
        });
      }
    }
    await channel.invokeMethod<void>('sync', {
      'alerts': jsonEncode(list),
      'vibrate': vibrate,
      'ramp': ramp,
    });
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
    status = await channel.invokeMapMethod<String, dynamic>('status') ?? {};
    notifyListeners();
  }
}

Future<void> openUrl(String url) => channel.invokeMethod<void>('openUrl', {'url': url});
