// =============================================================================
// ARENA — Palette de l'échiquier (bois sombre + or, comme le visuel du jeu).
// =============================================================================

import 'package:flutter/material.dart';

class ChessBoardTheme {
  ChessBoardTheme._();

  static const Color lightSquare = Color(0xFF8A6A45);
  static const Color darkSquare = Color(0xFF3A2A1C);
  static const Color frame = Color(0xFF1A120B);
  static const Color coordinate = Color(0xB3F2E6D0);

  static const Color whitePiece = Color(0xFFF4ECDD);
  static const Color whitePieceEdge = Color(0xFF2B2118);
  static const Color blackPiece = Color(0xFF14100C);
  static const Color blackPieceEdge = Color(0xFFD9B45A);

  static const Color selection = Color(0xFFC9A227);
  static const Color lastMove = Color(0x66C9A227);
  static const Color target = Color(0x8CF2E6D0);
  static const Color cream = Color(0xFFF2E6D0);
  static const Color ebonyGlint = Color(0xFF4A3B2C);
  static const Color check = Color(0xCCFF2D55);
  static const Color checkFade = Color(0x00FF2D55);
}
