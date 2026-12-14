import 'package:flutter/material.dart';

/// Colors taken from the Lovable prototype (src/index.css),
/// converted from HSL to hex, so the Flutter app looks the same.
class AppColors {
  AppColors._(); // Only static members; never instantiated.

  static const Color oceanDeep = Color(0xFF0C2441); // header, main buttons
  static const Color oceanMid = Color(0xFF194B6B); // header gradient
  static const Color oceanTeal = Color(0xFF2D8E9F); // primary color
  static const Color oceanMint = Color(0xFF61B8B3); // accents
  static const Color background = Color(0xFFF8FAFC);
  static const Color success = Color(0xFF21C45D);

  // Marker colors per parking type (same as the prototype map).
  static const Color parkingFree = Color(0xFF21C45D); // green
  static const Color parkingMetered = Color(0xFF0B64F4); // blue
  static const Color parkingPaidLot = Color(0xFFF59F0A); // orange
  static const Color parkingPrivate = Color(0xFFA73CDD); // purple
}
