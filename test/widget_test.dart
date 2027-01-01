import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reveil_combat/fight_night.dart';
import 'package:reveil_combat/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('la soirée avance combat par combat puis se termine', () {
    final night = FightNight(demoCard);
    expect(night.notStarted, isTrue);
    for (final f in demoCard) {
      expect(night.advance(), f);
    }
    expect(night.advance(), isNull);
    expect(night.over, isTrue);
    expect(night.advance(), isNull);
  });

  testWidgets('seul le combat choisi programme un réveil', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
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

    await tester.pumpWidget(const ReveilApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Réveil').at(1)); // combat 2
    await tester.pumpAndSettle();

    await tester.tap(find.text('Simuler le début de la soirée'));
    await tester.pumpAndSettle();
    expect(scheduled, isEmpty);

    await tester.tap(find.text('Simuler la fin du combat 1'));
    await tester.pumpAndSettle();
    expect(scheduled, hasLength(1));
    expect(scheduled.single['title'], demoCard[1].title);
    expect(scheduled.single['mode'], 'alarm');
  });
}
