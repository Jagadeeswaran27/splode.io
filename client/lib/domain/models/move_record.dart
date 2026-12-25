import 'package:equatable/equatable.dart';

class MoveRecord extends Equatable {
  final String playerId;
  final int row;
  final int col;
  final int turnNumber;
  final bool causedExplosion;

  const MoveRecord({
    required this.playerId,
    required this.row,
    required this.col,
    required this.turnNumber,
    required this.causedExplosion,
  });

  /// Converts coordinates to algebraic notation (e.g. 0,0 -> "A1")
  String toAlgebraic() {
    final columnLetter = String.fromCharCode('A'.codeUnitAt(0) + col);
    final rowNumber = row + 1;
    final suffix = causedExplosion ? '💥' : '';
    return '$columnLetter$rowNumber$suffix';
  }

  /// Human-readable 1-indexed grid coordinate label (e.g. 0,1 -> "R1 · C2").
  String toGridLabel() => 'R${row + 1} · C${col + 1}';

  /// Tactical board zone for the move on a [rows]×[cols] grid.
  String zoneLabel(int rows, int cols) {
    final onRowEdge = row == 0 || row == rows - 1;
    final onColEdge = col == 0 || col == cols - 1;
    if (onRowEdge && onColEdge) return 'Corner';
    if (onRowEdge || onColEdge) return 'Edge';
    return 'Center';
  }

  MoveRecord copyWith({
    String? playerId,
    int? row,
    int? col,
    int? turnNumber,
    bool? causedExplosion,
  }) {
    return MoveRecord(
      playerId: playerId ?? this.playerId,
      row: row ?? this.row,
      col: col ?? this.col,
      turnNumber: turnNumber ?? this.turnNumber,
      causedExplosion: causedExplosion ?? this.causedExplosion,
    );
  }

  Map<String, dynamic> toJson() => {
    'playerId': playerId,
    'row': row,
    'col': col,
    'turnNumber': turnNumber,
    'causedExplosion': causedExplosion,
  };

  factory MoveRecord.fromJson(Map<String, dynamic> json) {
    return MoveRecord(
      playerId: json['playerId'] as String,
      row: json['row'] as int,
      col: json['col'] as int,
      turnNumber: json['turnNumber'] as int,
      causedExplosion: json['causedExplosion'] as bool? ?? false,
    );
  }

  @override
  List<Object?> get props => [playerId, row, col, turnNumber, causedExplosion];
}
