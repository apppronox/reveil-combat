// ignore_for_file: invalid_use_of_visible_for_testing_member
// Fabrique des captures d'écran de l'app : flutter test tool/apercu_test.dart --update-goldens
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reveil_combat/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _fonts() async {
  final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
  for (final family in manifest) {
    final loader = FontLoader(family['family'] as String);
    for (final font in family['fonts'] as List) {
      loader.addFont(rootBundle.load(font['asset'] as String));
    }
    await loader.load();
  }
  final emoji = File('/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf');
  if (emoji.existsSync()) {
    final loader = FontLoader('Emoji')
      ..addFont(Future.value(ByteData.sublistView(emoji.readAsBytesSync())));
    await loader.load();
  }
}

void main() {
  testWidgets('aperçus', (tester) async {
    await tester.runAsync(_fonts);
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final card = (await tester.runAsync(loadCard))!;
    final n = card.fights.length;
    SharedPreferences.setMockInitialValues({
      'mode_${card.fights[n - 2].id}': 2,
      'mode_${card.fights[n - 3].id}': 1,
    });
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('reveil/alerts'),
      (call) async => call.method == 'status'
          ? <String, bool>{'notifications': true, 'fullScreen': true, 'volume': true}
          : null,
    );
    Future<void> shot(String name) async {
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        for (final e in find.byType(Image).evaluate()) {
          await precacheImage((e.widget as Image).image, e);
        }
      });
      await tester.pumpAndSettle();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('apercu/$name.png'));
    }

    await tester.pumpWidget(ReveilApp(card: card));
    await shot('1-accueil');
    await tester.drag(find.byType(ListView), const Offset(0, -560));
    await shot('2-carte');
    await tester.tap(find.text(card.fights[n - 3].red.lastName).first);
    await shot('3-combat');
  });
}
