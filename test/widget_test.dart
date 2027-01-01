import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reveil_combat/art.dart';
import 'package:reveil_combat/calendar.dart';
import 'package:reveil_combat/main.dart';
import 'package:reveil_combat/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, Object?> fight(String section, String a, String b) => {
      'id': '$a-$b', 'section': section, 'category': 'Poids légers', 'rounds': 3,
      'title': false, 'done': false,
      'red': {'name': 'Un $a', 'code': 'BR', 'country': 'Brésil'},
      'blue': {'name': 'Un $b'},
    };

Map<String, dynamic> calendar() => jsonDecode(jsonEncode({
      'generated': '2099-01-01T00:00:00Z',
      'events': [
        {
          'id': 'e1', 'title': 'UFC 999: D vs. E', 'date': '2027-01-16', 'city': 'Dallas',
          'confirmed': true,
          'times': {
            'prelims': DateTime(2027, 1, 16, 23).toUtc().toIso8601String(),
            'main': DateTime(2027, 1, 17, 2).toUtc().toIso8601String(),
          },
          'fights': [
            fight('prelims', 'Alpha', 'Bravo'),
            fight('main', 'Charlie', 'Delta'),
            fight('main', 'Echo', 'Foxtrot'),
          ],
        },
        {'id': 'e2', 'title': 'UFC Fight Night 1', 'date': '2027-02-07', 'city': 'Sydney',
          'times': null, 'fights': <Object>[]},
      ],
    })) as Map<String, dynamic>;

void main() {
  tearDown(() => now = DateTime.now);

  test('heures estimées et nuit à cheval sur deux jours', () {
    final e = parseEvents(calendar()).first;
    expect(e.estimate(e.fights[0]), DateTime(2027, 1, 16, 23));
    expect(e.estimate(e.fights[2]), DateTime(2027, 1, 17, 2, 25));
    expect(e.isOn(DateTime(2027, 1, 15, 22)), isFalse);
    expect(e.isOn(DateTime(2027, 1, 16, 9)), isTrue);
    expect(e.isOn(DateTime(2027, 1, 17, 3)), isTrue);
    expect(e.isOn(DateTime(2027, 1, 17, 12)), isFalse);
  });

  test('carte incomplète : la soirée garde son premier horaire', () {
    final j = calendar();
    (j['events'][0]['fights'] as List).removeAt(0);
    expect(parseEvents(j).first.start, DateTime(2027, 1, 16, 23));
  });

  testWidgets('dessins lisibles, stables et jamais deux sosies face à face', (tester) async {
    await tester.runAsync(Art.load);
    Map<String, Object?> between(String a, String b, String category) =>
        {...fight('main', a, b), 'category': category};
    for (final c in ['Poids coqs', 'Poids mi-moyens', 'Poids lourds', 'Poids mouches femmes']) {
      for (final names in [('Alpha', 'Alpha'), ('Bravo', 'Charlie'), ('Delta', 'Echo')]) {
        final f = Fight.fromJson(jsonDecode(jsonEncode(between(names.$1, names.$2, c)))
            as Map<String, dynamic>);
        final red = Look.of(f, red: true), blue = Look.of(f, red: false);
        expect(red == blue, isFalse);
        expect(red, Look.of(f, red: true));
        expect(red.woman, c.contains('femmes'));
        expect(Art.has(red) && Art.has(blue), isTrue);
      }
    }
  });

  test('soirée sans horaire et textes', () {
    final e = parseEvents(calendar()).last;
    expect(e.start, isNull);
    expect(e.isOn(DateTime(2027, 2, 7, 15)), isTrue);
    expect(countdown(const Duration(days: 15, hours: 7)), '15 jours');
    expect(countdown(const Duration(days: 1, hours: 4)), '1 jour 4 h');
    expect(countdown(const Duration(minutes: 200)), '3 h 20 min');
    expect(frDay(DateTime(2027, 1, 1)), 'vendredi 1er janvier');
  });

  testWidgets('choisir un réveil le programme 10 minutes avant', (tester) async {
    now = () => DateTime(2027, 1, 1, 16);
    tester.view.physicalSize = const Size(1080, 3600);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    SharedPreferences.setMockInitialValues({'calendar': jsonEncode(calendar())});
    var alerts = <dynamic>[];
    String? live;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'sync') {
        alerts = jsonDecode((call.arguments as Map)['alerts'] as String) as List;
      }
      if (call.method == 'live') return live;
      return call.method == 'status' ? <String, Object?>{'notifications': true} : null;
    });
    final store = (await tester.runAsync(Store.open))!;
    await tester.pumpWidget(ReveilApp(store: store));
    await tester.pumpAndSettle();
    expect(find.text('15 jours'), findsOneWidget);

    await tester.tap(find.text('Me prévenir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Réveil'));
    await tester.pumpAndSettle();
    expect(alerts, hasLength(1));
    expect(alerts.single['title'], 'Echo contre Foxtrot');
    expect(alerts.single['redLook'], startsWith('medium/'));
    expect(alerts.single['at'], DateTime(2027, 1, 17, 2, 15).millisecondsSinceEpoch);

    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    await tester.tap(find.text('À venir'));
    await tester.pumpAndSettle();
    expect(find.text('Février 2027'), findsOneWidget);
    expect(find.text('1 alerte'), findsOneWidget);
    await tester.tap(find.text('Paramètres'));
    await tester.pumpAndSettle();
    expect(find.text('Sonnerie du réveil'), findsOneWidget);

    // Favori : réveil automatique ; « Rien » reste prioritaire.
    final e = store.events.first;
    await store.toggleFavorite('Un Alpha');
    expect(store.modeOf(e.fights[0]), AlertMode.alarm);
    expect(alerts.map((a) => a['title']), ['Alpha contre Bravo', 'Echo contre Foxtrot']);
    expect(alerts.first['after'], 'Prochaine alerte : Echo contre Foxtrot.');
    await store.setMode(e.fights[2], AlertMode.none);
    expect(jsonDecode(alerts.single['next'] as String)['title'], 'Charlie contre Delta');
    await store.setMode(e.fights[0], AlertMode.none);
    expect(alerts, isEmpty);

    // Direct : l'heure recalée remplace l'estimation, sans dire qui a gagné.
    now = () => DateTime(2027, 1, 16, 23, 50);
    final expected = DateTime(2027, 1, 17, 2, 40);
    live = jsonEncode({
      e.id: {
        'done': 1,
        'expect': {e.fights[2].id: expected.millisecondsSinceEpoch},
      }
    });
    await store.readLive();
    expect(store.isDone(e, e.fights[0]), isTrue);
    expect(store.currentFight(e), e.fights[1]);
    expect(store.estimate(e, e.fights[2]), expected);
    expect(store.alertTime(e, e.fights[2]), DateTime(2027, 1, 17, 2, 30));
    await tester.tap(find.text('Aujourd’hui'));
    await tester.pumpAndSettle();
    expect(find.text('Combat 2 : Charlie contre Delta'), findsOneWidget);
    await tester.tap(find.text('Mode nuit'));
    await tester.pumpAndSettle();
    expect(find.text('23:50'), findsOneWidget);
    await tester.tap(find.text('Quitter le mode nuit'));
    await tester.pumpAndSettle();

    // Pronostics : fermés une fois le combat commencé, vainqueurs sur demande.
    expect(store.picksLocked(e, e.fights[0]), isTrue);
    expect(store.picksLocked(e, e.fights[2]), isFalse);
    await tester.ensureVisible(find.text('Faire mes pronostics'));
    await tester.tap(find.text('Faire mes pronostics'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alpha'));
    await tester.tap(find.text('Foxtrot'));
    await tester.pumpAndSettle();
    expect(store.pickOf(e.fights[0]), isNull);
    expect(store.pickOf(e.fights[2]), 'Un Foxtrot');
    expect(find.text('Voir les résultats'), findsNothing);

    final after = calendar();
    after['generated'] = '2099-01-02T00:00:00Z';
    final fights = after['events'][0]['fights'] as List;
    fights[2].addAll(<String, Object?>{
      'done': true, 'winner': 'Un Foxtrot', 'method': 'KO', 'endRound': 1, 'time': '0:58',
    });
    fights[1].addAll(<String, Object?>{
      'done': true, 'winner': null, 'method': 'Match nul', 'endRound': 3, 'time': '5:00',
    });
    store.events = parseEvents(after);
    expect(store.score(store.events.first), (1, 1));
    now = () => DateTime(2027, 1, 18);
    expect(store.past.single.id, 'e1');
    await store.readLive(); // rafraîchit l'écran
    await tester.pumpAndSettle();
    await tester.tap(find.text('Voir les résultats'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.emoji_events), findsNothing);
    expect(find.text('KO, round 1, 0:58'), findsNothing);
    await tester.tap(find.text('Foxtrot'));
    await tester.pumpAndSettle();
    expect(find.text('KO, round 1, 0:58'), findsOneWidget);
    expect(find.text('Ton prono : Foxtrot, gagné'), findsOneWidget);
    expect(find.text('Match nul, round 3, 5:00'), findsNothing);
    await tester.tap(find.text('Tout afficher, avec mon score'));
    await tester.pumpAndSettle();
    expect(find.text('Match nul, round 3, 5:00'), findsOneWidget);
    expect(find.text('bon prono sur 1'), findsOneWidget);
    expect(find.byIcon(Icons.emoji_events), findsOneWidget);
  });
}
