// ignore_for_file: invalid_use_of_visible_for_testing_member
// Fabrique des captures d'écran de l'app : flutter test tool/apercu_test.dart --update-goldens
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reveil_combat/art.dart';
import 'package:reveil_combat/calendar.dart';
import 'package:reveil_combat/main.dart';
import 'package:reveil_combat/poster.dart';
import 'package:reveil_combat/store.dart';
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
    await tester.runAsync(Art.load);
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    SharedPreferences.setMockInitialValues({});
    String? live;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async => switch (call.method) {
        'status' => <String, Object?>{'notifications': true},
        'live' => live,
        _ => null,
      },
    );
    final store = (await tester.runAsync(Store.open))!;
    final e = store.upcoming.firstWhere((e) => e.mainFight != null);
    final n = e.fights.length;
    await store.setMode(e.fights[n - 2], AlertMode.alarm);
    await store.setMode(e.fights[n - 3], AlertMode.notification);

    Future<void> shot(String name) async {
      await tester.pumpAndSettle();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('apercu/$name.png'));
    }

    await tester.pumpWidget(ReveilApp(store: store));
    await shot('1-aujourdhui');
    await tester.tap(find.text('À venir'));
    await shot('2-a-venir');
    await tester.tap(find.text('Paramètres'));
    await shot('3-parametres');
    final day = e.startOrDay;
    now = () => DateTime(day.year, day.month, day.day, 9);
    await tester.tap(find.text('Aujourd’hui'));
    await shot('4-jour-de-combat');
    await tester.drag(find.byType(ListView), const Offset(0, -640));
    await shot('5-carte');
    await tester.tap(find.text(e.fights[n - 2].red.lastName).first);
    await shot('6-fiche');
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    // Soirée en cours, simulée : 9 combats finis.
    final order = e.fights.where((f) => f.section != 'announced').toList();
    final m = order.length;
    final t = e.start!.add(const Duration(hours: 3, minutes: 50));
    now = () => t;
    live = jsonEncode({
      e.id: {
        'done': m - 5,
        'expect': {
          for (var i = m - 5; i < m; i++)
            order[i].id: t.add(Duration(minutes: 27 * (i - m + 5) - 4)).millisecondsSinceEpoch,
        }
      }
    });
    await store.toggleFavorite(e.fights[n - 3].blue.name);
    await store.readLive();
    await tester.drag(find.byType(ListView), const Offset(0, 260));
    await shot('7-en-direct');
    await tester.drag(find.byType(ListView), const Offset(0, 3000));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mode nuit'));
    await shot('8-mode-nuit');
    final png = (await tester.runAsync(() => posterPng(e, e.fights.last)))!;
    File('tool/apercu/9-affiche.png').writeAsBytesSync(png);
    now = () => DateTime(day.year, day.month, day.day, 9);
    live = null;
    await store.readLive();
    await tester.tap(find.text('Quitter le mode nuit'));
    await tester.pumpAndSettle();
    for (final (i, f) in e.fights.indexed) {
      if (i != 4) await store.setPick(f, i % 3 == 0 ? f.blue.name : f.red.name);
    }
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.textContaining('Mes pronostics :'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Mes pronostics :'));
    await shot('10-pronostics');
    final grid = (await tester.runAsync(() => picksPng(store, e)))!;
    File('tool/apercu/11-grille.png').writeAsBytesSync(grid);
    now = DateTime.now;
    // Dernière vraie soirée, avec des pronostics d'exemple.
    final old = store.past.first;
    for (final (i, f) in old.fights.indexed) {
      await store.setPick(f, i % 3 == 0 ? f.blue.name : f.red.name);
    }
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('À venir'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -5000));
    await shot('12-liste-resultats');
    await tester.tap(find.text(old.title));
    await tester.pumpAndSettle();
    await tester.tap(find.text(old.fights.last.red.lastName));
    await shot('13-resultat-cache');
    await tester.tap(find.text('Tout afficher, avec mon score'));
    await shot('14-resultats');
  });
}
