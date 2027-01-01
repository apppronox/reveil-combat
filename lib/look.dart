import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'calendar.dart';
import 'store.dart';

/// Coin rouge, coin bleu, et l'aubergine qu'ils donnent une fois mélangés.
const night = Color(0xFF1D1630);
const mat = Color(0xFF2B2145);
const redCorner = Color(0xFFD93A44);
const blueCorner = Color(0xFF2F6BEB);
const bone = Color(0xFFF5F0E8);
const dim = Color(0xFFB9AECF);
const bell = Color(0xFFFFCB45);

TextStyle poster(double size, {Color color = bone}) =>
    TextStyle(fontFamily: 'Anton', fontSize: size, height: 1.15, color: color);

ThemeData buildTheme() => ThemeData(
      brightness: Brightness.dark,
      fontFamily: 'FiraSans',
      scaffoldBackgroundColor: night,
      colorScheme: const ColorScheme.dark(
        primary: bell,
        onPrimary: night,
        surface: night,
        onSurface: bone,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: mat,
        indicatorColor: bell,
        height: 68,
        iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
            color: s.contains(WidgetState.selected) ? night : dim)),
        labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
            fontFamily: 'FiraSans',
            fontSize: 13,
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w400,
            color: s.contains(WidgetState.selected) ? bone : dim)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: mat,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(54),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: const TextStyle(
              fontFamily: 'FiraSans', fontSize: 17, fontWeight: FontWeight.w600),
        ),
      ),
    );

/// Drapeau et pays. 'Emoji' n'existe que dans les aperçus ; sur le téléphone,
/// la police d'emojis du système prend le relais.
class CountryLine extends StatelessWidget {
  const CountryLine(this.fighter, {super.key, this.size = 15});
  final Fighter fighter;
  final double size;

  @override
  Widget build(BuildContext context) => fighter.country == null
      ? const SizedBox.shrink()
      : Text.rich(
        TextSpan(children: [
          if (fighter.flag.isNotEmpty)
            TextSpan(
                text: '${fighter.flag} ',
                style: const TextStyle(fontFamilyFallback: ['Emoji'])),
          TextSpan(text: fighter.country),
        ]),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: size, color: bone),
      );
}

/// Photo du combattant, ou silhouette à la couleur de son coin.
class Portrait extends StatelessWidget {
  const Portrait(this.fighter, {super.key, required this.red});
  final Fighter fighter;
  final bool red;

  @override
  Widget build(BuildContext context) {
    final color = red ? redCorner : blueCorner;
    final silhouette = CustomPaint(painter: _Silhouette(color), size: Size.infinite);
    final photo = fighter.photo;
    return ColoredBox(
      color: color,
      child: photo == null
          ? silhouette
          // Photo embarquée, sinon téléchargée une fois puis gardée, sinon silhouette.
          : Image.asset('assets/calendar/$photo',
              fit: BoxFit.cover,
              alignment: const Alignment(0, -0.7),
              width: double.infinity,
              height: double.infinity,
              excludeFromSemantics: true,
              errorBuilder: (_, __, ___) => CachedNetworkImage(
                    imageUrl: '$dataUrl$photo',
                    fit: BoxFit.cover,
                    width: double.infinity,
                    height: double.infinity,
                    alignment: const Alignment(0, -0.7),
                    placeholder: (_, __) => silhouette,
                    errorWidget: (_, __, ___) => silhouette,
                  )),
    );
  }
}

class _Silhouette extends CustomPainter {
  _Silhouette(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size s) {
    final paint = Paint()..color = Color.lerp(color, night, 0.5)!;
    final u = s.shortestSide;
    final cx = s.width / 2;
    final top = s.height * 0.16;
    final head = Rect.fromCenter(
        center: Offset(cx, top + u * 0.21), width: u * 0.33, height: u * 0.42);
    canvas.drawOval(head, paint);
    final neck = top + u * 0.34;
    final shoulder = top + u * 0.58;
    canvas.drawPath(
      Path()
        ..moveTo(cx - u * 0.12, neck)
        ..lineTo(cx - u * 0.13, neck + u * 0.12)
        ..quadraticBezierTo(cx - u * 0.42, shoulder - u * 0.08, cx - u * 0.5, shoulder + u * 0.16)
        ..lineTo(cx - u * 0.58, s.height)
        ..lineTo(cx + u * 0.58, s.height)
        ..lineTo(cx + u * 0.5, shoulder + u * 0.16)
        ..quadraticBezierTo(cx + u * 0.42, shoulder - u * 0.08, cx + u * 0.13, neck + u * 0.12)
        ..lineTo(cx + u * 0.12, neck)
        ..close(),
      paint,
    );
  }

  @override
  bool shouldRepaint(_Silhouette old) => old.color != color;
}

/// Coupe en biais : le bord penché regarde l'adversaire.
class Slant extends CustomClipper<Path> {
  const Slant({required this.left, required this.lean});
  final bool left;
  final double lean;

  @override
  Path getClip(Size s) => left
      ? (Path()
        ..lineTo(s.width, 0)
        ..lineTo(s.width - lean, s.height)
        ..lineTo(0, s.height)
        ..close())
      : (Path()
        ..moveTo(lean, 0)
        ..lineTo(s.width, 0)
        ..lineTo(s.width, s.height)
        ..lineTo(0, s.height)
        ..close());

  @override
  bool shouldReclip(Slant old) => old.left != left || old.lean != lean;
}
