// =============================================================================
// ARENA — Échiquier interactif (sélection au toucher, coups légaux, promotion).
// =============================================================================
// Toucher une pièce de son camp affiche ses coups légaux ; toucher une case
// cible joue le coup (choix de la pièce si promotion). Le coup part au serveur
// via `onMove` ; l'état affiché vient toujours du serveur (Realtime).
// =============================================================================

import 'package:arena/core/theme/arena_theme.dart';
import 'package:arena/core/theme/chess_board_theme.dart';
import 'package:arena/features_user/chess/chess_position.dart';
import 'package:flutter/material.dart';

/// Glyphe pleine (U+265A…U+265F) + sélecteur de variation « texte » : évite
/// le rendu emoji sur Android.
String chessGlyph(ChessPieceKind kind) => switch (kind) {
      ChessPieceKind.king => '♚︎',
      ChessPieceKind.queen => '♛︎',
      ChessPieceKind.rook => '♜︎',
      ChessPieceKind.bishop => '♝︎',
      ChessPieceKind.knight => '♞︎',
      ChessPieceKind.pawn => '♟︎',
    };

class ChessBoardView extends StatefulWidget {
  const ChessBoardView({
    required this.position,
    required this.interactive,
    required this.onMove,
    this.flip = false,
    this.lastMoveFrom,
    this.lastMoveTo,
    super.key,
  });

  final ChessPosition position;

  /// Le joueur peut-il jouer (son tour, partie active, temps restant) ?
  final bool interactive;

  /// Noirs en bas (le joueur noir voit l'échiquier de son côté).
  final bool flip;
  final String? lastMoveFrom;
  final String? lastMoveTo;
  final ValueChanged<ChessMoveIntent> onMove;

  @override
  State<ChessBoardView> createState() => _ChessBoardViewState();
}

class _ChessBoardViewState extends State<ChessBoardView> {
  String? _selected;
  List<ChessMoveIntent> _targets = const [];

  @override
  void didUpdateWidget(covariant ChessBoardView old) {
    super.didUpdateWidget(old);
    // Nouvelle position (coup joué) ou tour perdu : on efface la sélection.
    if (old.position.fen != widget.position.fen || !widget.interactive) {
      _selected = null;
      _targets = const [];
    }
  }

  Future<void> _onTap(String square) async {
    if (!widget.interactive) return;
    final piece = widget.position.pieceAt(square);
    final turn = widget.position.turn;

    final moves = _targets.where((m) => m.to == square).toList();
    if (_selected != null && moves.isNotEmpty) {
      final from = _selected!;
      String? promotion;
      if (moves.any((m) => m.promotion != null)) {
        promotion = await _askPromotion(turn);
        if (promotion == null) return; // choix annulé
      }
      setState(() {
        _selected = null;
        _targets = const [];
      });
      widget.onMove(ChessMoveIntent(from, square, promotion: promotion));
      return;
    }

    setState(() {
      if (piece != null && piece.side == turn && _selected != square) {
        _selected = square;
        _targets = widget.position.legalMovesFrom(square);
      } else {
        _selected = null;
        _targets = const [];
      }
    });
  }

  Future<String?> _askPromotion(ChessSide side) {
    const options = [
      (ChessPieceKind.queen, 'q', 'Dame'),
      (ChessPieceKind.rook, 'r', 'Tour'),
      (ChessPieceKind.bishop, 'b', 'Fou'),
      (ChessPieceKind.knight, 'n', 'Cavalier'),
    ];
    return showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text('Promotion', style: ArenaText.section),
        children: [
          for (final (kind, code, label) in options)
            SimpleDialogOption(
              key: ValueKey('promote-$code'),
              onPressed: () => Navigator.of(ctx).pop(code),
              child: Row(
                children: [
                  SizedBox(
                    width: 40,
                    height: 40,
                    child: _PieceGlyph(piece: ChessPiece(kind, side)),
                  ),
                  const SizedBox(width: ArenaSpacing.md),
                  Text(label, style: ArenaText.body),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pos = widget.position;
    final checkSquare = pos.inCheck ? pos.kingSquareOf(pos.turn) : null;
    final targetSquares = {for (final m in _targets) m.to};

    return DecoratedBox(
      decoration: BoxDecoration(
        color: ChessBoardTheme.frame,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: ChessBoardTheme.selection.withValues(alpha: 0.5)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Column(
          children: [
            for (var row = 0; row < 8; row++)
              Expanded(
                child: Row(
                  children: [
                    for (var col = 0; col < 8; col++)
                      Expanded(child: _square(row, col, checkSquare, targetSquares)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _square(
    int row,
    int col,
    String? checkSquare,
    Set<String> targetSquares,
  ) {
    // Rangée 8 en haut (blancs en bas) ; inversé pour les noirs.
    final rank = widget.flip ? row : 7 - row;
    final file = widget.flip ? 7 - col : col;
    final square = chessSquare(file, rank);
    final isLight = (file + rank).isOdd;
    final piece = widget.position.pieceAt(square);
    final isLast = square == widget.lastMoveFrom || square == widget.lastMoveTo;
    final isTarget = targetSquares.contains(square);

    return GestureDetector(
      key: ValueKey('sq-$square'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _onTap(square),
      child: ColoredBox(
        color: isLight ? ChessBoardTheme.lightSquare : ChessBoardTheme.darkSquare,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (isLast) const ColoredBox(color: ChessBoardTheme.lastMove),
            if (square == checkSquare)
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    colors: [ChessBoardTheme.check, ChessBoardTheme.checkFade],
                  ),
                ),
              ),
            if (square == _selected)
              DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: ChessBoardTheme.selection, width: 3),
                ),
              ),
            if (piece != null) _PieceGlyph(piece: piece),
            if (isTarget)
              Center(
                child: FractionallySizedBox(
                  widthFactor: piece == null ? 0.3 : 0.9,
                  heightFactor: piece == null ? 0.3 : 0.9,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: piece == null ? ChessBoardTheme.target : null,
                      border: piece == null
                          ? null
                          : Border.all(color: ChessBoardTheme.target, width: 3),
                    ),
                  ),
                ),
              ),
            // Coordonnées sur les bords (colonne en bas, rangée à gauche).
            if (row == 7)
              Positioned(
                right: 2,
                bottom: 0,
                child: Text(
                  kChessFiles[file],
                  style: ArenaText.monoSmall.copyWith(
                    fontSize: 9,
                    color: ChessBoardTheme.coordinate,
                  ),
                ),
              ),
            if (col == 0)
              Positioned(
                left: 2,
                top: 0,
                child: Text(
                  '${rank + 1}',
                  style: ArenaText.monoSmall.copyWith(
                    fontSize: 9,
                    color: ChessBoardTheme.coordinate,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PieceGlyph extends StatelessWidget {
  const _PieceGlyph({required this.piece});

  final ChessPiece piece;

  @override
  Widget build(BuildContext context) {
    final white = piece.side == ChessSide.white;
    final glyph = chessGlyph(piece.kind);
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.maxHeight * 0.78;
        final base = ArenaText.body.copyWith(fontSize: size, height: 1);
        return Center(
          child: Stack(
            children: [
              // Contour : lisible sur les deux couleurs de case.
              Text(
                glyph,
                style: base.copyWith(
                  foreground: Paint()
                    ..style = PaintingStyle.stroke
                    ..strokeWidth = size * 0.07
                    ..color = white
                        ? ChessBoardTheme.whitePieceEdge
                        : ChessBoardTheme.blackPieceEdge,
                ),
              ),
              Text(
                glyph,
                style: base.copyWith(
                  color: white
                      ? ChessBoardTheme.whitePiece
                      : ChessBoardTheme.blackPiece,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
