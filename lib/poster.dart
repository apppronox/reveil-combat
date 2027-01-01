import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'art.dart';
import 'calendar.dart';
import 'look.dart';
import 'store.dart';

/// Affiche 1080 × 1350, fabriquée sur le téléphone.
Future<Uint8List> posterPng(Event e, Fight f) async {
  const w = 1080.0, h = 1350.0, art = 960.0, lean = 150.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, w, h));
  canvas.drawColor(night, BlendMode.src);

  void corner(bool red) {
    const half = w / 2 + lean / 2 - 5;
    canvas.save();
    if (!red) canvas.translate(w - half, 0);
    canvas.clipPath(Slant(left: red, lean: lean).getClip(const Size(half, art)));
    FighterPainter(Look.of(f, red: red), red: red).paint(canvas, const Size(half, art));
    canvas.restore();
  }

  corner(true);
  corner(false);
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, w, art + 2),
    Paint()
      ..shader = ui.Gradient.linear(
          const Offset(0, art * 0.5), const Offset(0, art * 0.97), [night.withAlpha(0), night]),
  );

  void text(String s, TextStyle style, double y, {bool right = false}) {
    final p = TextPainter(
        text: TextSpan(text: s, style: style), textDirection: TextDirection.ltr, maxLines: 1)
      ..layout();
    const room = w - 128;
    final k = p.width > room ? room / p.width : 1.0;
    canvas.save();
    canvas.translate(right ? w - 64 - p.width * k : 64, y);
    canvas.scale(k);
    p.paint(canvas, Offset.zero);
    canvas.restore();
    p.dispose();
  }

  final t = e.estimate(f) ?? e.start;
  const small = TextStyle(fontFamily: 'FiraSans', color: bone, fontSize: 44);
  text(f.red.lastName, poster(150), 720);
  text(f.blue.lastName, poster(150), 890, right: true);
  text(e.title.split(':').first, small.copyWith(fontWeight: FontWeight.w600), 1098);
  text(t == null ? cap(frDay(e.date)) : '${cap(frDay(t))} vers ${frTime(t)}', small, 1156);
  text('Réveil Combat', poster(46, color: bell), 1244);

  final picture = recorder.endRecording();
  final image = await picture.toImage(w.toInt(), h.toInt());
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List();
}

Future<void> sharePoster(Event e, Fight f) async {
  final png = await posterPng(e, f);
  await SharePlus.instance.share(ShareParams(
    files: [XFile.fromData(png, mimeType: 'image/png', name: 'affiche-combat.png')],
    fileNameOverrides: ['affiche-combat.png'],
  ));
}

/// Grille de pronostics à envoyer, sans révéler aucun résultat.
Future<Uint8List> picksPng(Store store, Event e) async {
  const w = 1080.0, top = 290.0, line = 96.0;
  final fights = e.fights.reversed.where((f) => store.pickOf(f) != null).toList();
  final h = top + fights.length * line + 130;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, w, h));
  canvas.drawColor(night, BlendMode.src);

  void text(String s, TextStyle style, Rect box, {bool center = false}) {
    final p = TextPainter(
        text: TextSpan(text: s, style: style), textDirection: TextDirection.ltr, maxLines: 1)
      ..layout();
    final k = p.width > box.width ? box.width / p.width : 1.0;
    canvas.save();
    canvas.translate(center ? box.center.dx - p.width * k / 2 : box.left,
        box.center.dy - p.height * k / 2);
    canvas.scale(k);
    p.paint(canvas, Offset.zero);
    canvas.restore();
    p.dispose();
  }

  text('Mes pronostics', poster(96), const Rect.fromLTWH(64, 56, w - 128, 120));
  text(e.title, const TextStyle(fontFamily: 'FiraSans', color: dim, fontSize: 42),
      const Rect.fromLTWH(64, 186, w - 128, 60));
  for (final (i, f) in fights.indexed) {
    final y = top + i * line;
    for (final red in const [true, false]) {
      final x = red ? f.red : f.blue;
      final on = store.pickOf(f) == x.name;
      final box = Rect.fromLTWH(red ? 64 : w / 2 + 6, y, w / 2 - 70, line - 14);
      canvas.drawRRect(RRect.fromRectAndRadius(box, const Radius.circular(14)),
          Paint()..color = on ? (red ? redCorner : blueCorner) : mat);
      text(x.lastName, poster(42, color: on ? bone : dim), box.deflate(18), center: true);
    }
  }
  text('Réveil Combat', poster(46, color: bell), Rect.fromLTWH(64, h - 104, w - 128, 60));

  final picture = recorder.endRecording();
  final image = await picture.toImage(w.toInt(), h.toInt());
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List();
}

Future<void> sharePicks(Store store, Event e) async {
  final png = await picksPng(store, e);
  await SharePlus.instance.share(ShareParams(
    files: [XFile.fromData(png, mimeType: 'image/png', name: 'mes-pronostics.png')],
    fileNameOverrides: ['mes-pronostics.png'],
  ));
}
