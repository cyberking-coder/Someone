import 'package:material_ui/material_ui.dart';

/// Design tokens from PRD §6. Light theme only for V1.
abstract final class AppColors {
  static const primary = Color(0xFF244B3B);
  static const secondary = Color(0xFF648E7C);
  static const primaryDark = Color(0xFF17382B);
  static const softGreen = Color(0xFFE0EBDF);
  static const background = Color(0xFFF7F8F4);
  static const surface = Color(0xFFFFFFFF);
  static const textPrimary = Color(0xFF172B22);
  static const textSecondary = Color(0xFF52645A);
  static const border = Color(0xFFDCE4DD);
  static const success = Color(0xFF15803D);
  static const warning = Color(0xFFA16207);

  /// Only for destructive actions, genuine errors and safety alerts.
  static const error = Color(0xFFB42318);
}

abstract final class AppSpacing {
  static const unit = 4.0;
  static const xs = unit; // 4
  static const sm = unit * 2; // 8
  static const md = unit * 3; // 12
  static const lg = unit * 4; // 16
  static const screen = 20.0;
  static const xl = unit * 6; // 24
  static const xxl = unit * 8; // 32
}

abstract final class AppRadii {
  static const card = 16.0;
  static const button = 14.0;
  static const input = 12.0;
}

abstract final class AppSizes {
  static const primaryButtonHeight = 52.0;
  static const minTouchTarget = 48.0;
}

abstract final class AppTypography {
  static const family = 'Inter';
  static const display = TextStyle(fontFamily: family, fontSize: 32, fontWeight: FontWeight.w600, height: 1.2);
  static const h1 = TextStyle(fontFamily: family, fontSize: 28, fontWeight: FontWeight.w600, height: 1.25);
  static const h2 = TextStyle(fontFamily: family, fontSize: 22, fontWeight: FontWeight.w600, height: 1.3);
  static const h3 = TextStyle(fontFamily: family, fontSize: 18, fontWeight: FontWeight.w600, height: 1.35);
  static const body = TextStyle(fontFamily: family, fontSize: 16, fontWeight: FontWeight.w400, height: 1.5);
  static const bodySecondary = TextStyle(fontFamily: family, fontSize: 14, fontWeight: FontWeight.w400, height: 1.45);
  static const caption = TextStyle(fontFamily: family, fontSize: 12, fontWeight: FontWeight.w400, height: 1.4);
  static const button = TextStyle(fontFamily: family, fontSize: 16, fontWeight: FontWeight.w500, height: 1.25);
}
