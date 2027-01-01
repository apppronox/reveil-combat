import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reveil_combat/card.dart';
import 'package:reveil_combat/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

FightCard demo() => FightCard.fromJson(
    jsonDecode(File('assets/card/demo.json').readAsStringSync()) as Map<String, dynamic>);

void main() {
  test('la soirée avance combat par combat puis se termine', () {
    final card = demo();
    final evening = FightNight(card.fights);
    for (final f in card.fights) {
      expect(evening.advance(), f);
    }
    expect(evening.advance(), isNull);
    expect(evening.over, isTrue);
  });

  test('drapeau et date en français', () {
    expect(demo().fights.last.blue.flag, '🇧🇷');
    expect(frenchDate(DateTime(2027, 1, 1, 23)), 'Vendredi 1er janvier à 23 h');
    expect(frenchDate(DateTime(2027, 1, 10, 4, 30)), 'Dimanche 10 janvier à 4 h 30');
  });

  testWidgets('seul le combat choisi programme un réveil', (tester) async {
    tester.view.physicalSize = const Size(1080, 3600);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final scheduled = <Map<Object?, Object?>>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('reveil/alerts'),
      (call) async {
        if (call.method == 'schedule') scheduled.add(call.arguments as Map<Object?, Object?>);
        if (call.method == 'status') {
          return <String, bool>{'notifications': true, 'fullScreen': true, 'volume': true};
        }
        return null;
      },
    );
    await tester.pumpWidget(ReveilApp(card: demo()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Brandt')); // combat 2
    await tester.pumpAndSettle();
    await tester.tap(find.text('Réveil'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.text('1 réveil'), findsOneWidget);

    await tester.tap(find.text('Tester'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Commencer la soirée'));
    await tester.pumpAndSettle();
    expect(scheduled, isEmpty);
    await tester.tap(find.text('Terminer le combat 1 sur 6'));
    await tester.pumpAndSettle();
    expect(scheduled.single['title'], 'Brandt contre Keller');
    expect(scheduled.single['mode'], 'alarm');
  });
}
