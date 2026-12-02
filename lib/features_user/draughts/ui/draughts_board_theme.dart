// =============================================================================
// ARENA — Plateau de dames : palette de rendu (jeu).
// =============================================================================
// Même style que l'échiquier (voir `ChessBoardTheme`) : bois sombre, cadre et
// accents or, pions ivoire et ébène liserés d'or. Les cases sombres sont les
// cases JOUABLES (les pièces s'y posent). Le peintre applique lui-même les
// transparences : les couleurs ci-dessous restent opaques.
// =============================================================================

import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/chess_board_theme.dart';
import 'package:flutter/material.dart';

class DraughtsBoardTheme {
  DraughtsBoardTheme._();

  // ─── Damier (bois) ────────────────────────────────────────────────────
  static const Color darkSquare = ChessBoardTheme.darkSquare;
  static final Color darkSquareLo =
      Color.lerp(ChessBoardTheme.darkSquare, ChessBoardTheme.frame, 0.45)!;
  static const Color lightSquare = ChessBoardTheme.lightSquare;
  static final Color lightSquareLo =
      Color.lerp(ChessBoardTheme.lightSquare, ChessBoardTheme.darkSquare, 0.25)!;
  static final Color squareLine = ArenaColors.blackPure.withValues(alpha: 0.25);

  // ─── Cadre / tranche (profondeur) ─────────────────────────────────────
  static const Color frame = ChessBoardTheme.frame;
  static final Color frameHi =
      ChessBoardTheme.selection.withValues(alpha: 0.55);

  // ─── Pièces : ivoire / ébène liseré d'or ──────────────────────────────
  static const Color whiteTop = ChessBoardTheme.whitePiece;
  static final Color whiteRim =
      Color.lerp(ChessBoardTheme.whitePiece, ChessBoardTheme.selection, 0.25)!;
  static final Color whiteShade =
      Color.lerp(ChessBoardTheme.whitePiece, ChessBoardTheme.lightSquare, 0.55)!;
  static const Color darkTop = ChessBoardTheme.ebonyGlint;
  static const Color darkRim = ChessBoardTheme.blackPieceEdge;
  static const Color darkShade = ChessBoardTheme.blackPiece;
  static final Color specular = ArenaColors.bone.withValues(alpha: 0.55);

  // ─── Accents ──────────────────────────────────────────────────────────
  static const Color selection = ChessBoardTheme.selection; // pièce choisie
  static const Color legalTarget = ChessBoardTheme.cream; // case jouable
  static const Color lastMove = ChessBoardTheme.selection; // dernier coup
  static const Color kingMark = ChessBoardTheme.selection; // couronne de dame

  static Color shadow(double alpha) =>
      ArenaColors.blackPure.withValues(alpha: alpha);
}
