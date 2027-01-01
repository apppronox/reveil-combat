import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'calendar.dart';

/// Dessin d'un combattant : carrure et tête. Personnages génériques, pas des portraits.
class Look {
  const Look(this.build, this.head);
  final String build, head;
  bool get woman => head.startsWith('w-');

  /// Toujours le même dessin pour un même combattant dans une catégorie.
  static Look of(Fight f, {required bool red}) {
    final women = f.category.contains('femmes');
    final heads = women ? _women : _men;
    final a = _seed(f.red.name) % heads.length;
    var i = red ? a : _seed(f.blue.name) % heads.length;
    if (!red && i == a) i = (i + 1) % heads.length; // jamais deux sosies face à face
    return Look(_build(f.category), heads[i]);
  }

  static const _men = ['short-beard', 'curly', 'bald-beard', 'short', 'curly-beard', 'bald', 'mohawk'];
  static const _women = ['w-braid', 'w-bun'];

  static String _build(String category) {
    if (RegExp('pailles|mouches|coqs').hasMatch(category)) return 'light';
    if (category.contains('mi-moyens')) return 'medium';
    return RegExp('moyens|lourds').hasMatch(category) ? 'heavy' : 'medium';
  }

  static int _seed(String s) =>
      s.codeUnits.fold(7, (h, c) => (h * 31 + c) & 0xFFFFFF);

  @override
  bool operator ==(Object other) =>
      other is Look && other.build == build && other.head == head;
  @override
  int get hashCode => Object.hash(build, head);
}

typedef _Shape = (Path, String);

class _Body {
  _Body(Map<String, dynamic> j)
      : torso = _shapes(j['torso']),
        top = _shapes(j['top']),
        neck = _shapes(j['neck']),
        shift = (j['shift'] as num).toDouble();
  final List<_Shape> torso, top, neck;
  final double shift;
}

List<_Shape> _shapes(Object? list) =>
    [for (final s in list as List) (_path((s as List)[0] as String), s[1] as String)];

Path _path(String d) {
  final t = d.split(' ');
  final p = Path();
  var i = 0;
  double n() => double.parse(t[i++]);
  while (i < t.length) {
    switch (t[i++]) {
      case 'M':
        p.moveTo(n(), n());
      case 'L':
        p.lineTo(n(), n());
      case 'Q':
        p.quadraticBezierTo(n(), n(), n(), n());
      case 'C':
        p.cubicTo(n(), n(), n(), n(), n(), n());
      default:
        p.close();
    }
  }
  return p;
}

/// Dessins chargés une fois au démarrage.
class Art {
  static Map<String, _Body> _bodies = {};
  static Map<String, List<_Shape>> _heads = {};
  static List<_Shape> _left = [], _right = [];

  static bool has(Look l) => _bodies.containsKey(l.build) && _heads.containsKey(l.head);

  static Future<void> load() async {
    final j = jsonDecode(await rootBundle.loadString('assets/fighters.json')) as Map<String, dynamic>;
    _bodies = (j['bodies'] as Map<String, dynamic>)
        .map((k, v) => MapEntry(k, _Body(v as Map<String, dynamic>)));
    _heads = (j['heads'] as Map<String, dynamic>).map((k, v) => MapEntry(k, _shapes(v)));
    _left = _shapes(j['leftArm']);
    _right = _shapes(j['rightArm']);
  }
}

const _redInk = {
  'back': Color(0xFFD93A44), 'shade': Color(0xFFB92A3A),
  'd': Color(0xFF3A1230), 'm': Color(0xFF7A1B38), 'l': Color(0xFFF0785F), 'h': Color(0xFFFFC9A3),
};
const _blueInk = {
  'back': Color(0xFF2F6BEB), 'shade': Color(0xFF2455C4),
  'd': Color(0xFF151A4A), 'm': Color(0xFF213C96), 'l': Color(0xFF6FA4FF), 'h': Color(0xFFCFE3FF),
};

/// Un combattant en garde sur la couleur de son coin. [breath] le fait respirer.
class FighterPainter extends CustomPainter {
  FighterPainter(this.look, {required this.red, this.breath}) : super(repaint: breath);
  final Look look;
  final bool red;
  final Animation<double>? breath;

  @override
  void paint(Canvas canvas, Size s) {
    final ink = red ? _redInk : _blueInk;
    final brush = Paint();
    canvas.clipRect(Offset.zero & s);
    canvas.drawRect(Offset.zero & s, brush..color = ink['back']!);
    canvas.drawPath(
      Path()
        ..moveTo(s.width * 0.66, 0)
        ..lineTo(s.width, 0)
        ..lineTo(s.width, s.height)
        ..lineTo(s.width * 0.3, s.height)
        ..close(),
      brush..color = ink['shade']!,
    );
    final body = Art._bodies[look.build];
    final head = Art._heads[look.head];
    if (body == null || head == null) return;

    void draw(List<_Shape> shapes) {
      for (final (path, c) in shapes) {
        canvas.drawPath(path, brush..color = ink[c]!);
      }
    }

    void layer(double dx, double dy, List<_Shape> shapes) {
      canvas.save();
      canvas.translate(dx, dy);
      draw(shapes);
      canvas.restore();
    }

    final t = (breath?.value ?? 0) * 2 * math.pi;
    final scale = s.width / 330;
    canvas.translate(s.width * (red ? 0.44 : 0.56), s.height * 0.05 - 28 * scale);
    canvas.scale(red ? -scale : scale, scale); // les deux ont la lumière au centre
    canvas.translate(-200, 0);

    final lift = math.sin(t) * 3;
    layer(0, lift, body.torso);
    if (look.woman) layer(0, lift, body.top);
    layer(0, lift, body.neck);
    layer(0, math.sin(t - 0.5) * 4, head);
    layer(body.shift, 10 + math.sin(t - 0.9) * 8, Art._left);
    canvas.translate(400, 0);
    canvas.scale(-1, 1);
    layer(body.shift, 34 + math.sin(t - 1.8) * 8, Art._right);
  }

  @override
  bool shouldRepaint(FighterPainter old) =>
      old.look != look || old.red != red || old.breath != breath;
}

class Portrait extends StatelessWidget {
  const Portrait(this.fight, {super.key, required this.red, this.breath});
  final Fight fight;
  final bool red;
  final Animation<double>? breath;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: FighterPainter(Look.of(fight, red: red), red: red, breath: breath),
        ),
      );
}
