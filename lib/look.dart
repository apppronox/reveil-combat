import 'package:flutter/material.dart';

import 'calendar.dart';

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
