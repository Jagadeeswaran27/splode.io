import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:client/domain/engine/game_engine.dart';
import 'package:client/domain/models/cell.dart';
import 'package:client/domain/models/game_state.dart';

void main() {
  final fixtureFile = File('../testdata/parity_scenarios.json');
  final decoded =
      jsonDecode(fixtureFile.readAsStringSync()) as Map<String, dynamic>;
  final scenarios = (decoded['scenarios'] as List<dynamic>)
      .cast<Map<String, dynamic>>();

  group('Cross-Engine Parity (Dart vs Go)', () {
    for (final sc in scenarios) {
      final name = sc['name'] as String;
      test(name, () {
        final rows = sc['rows'] as int;
        final cols = sc['cols'] as int;
        final players = (sc['players'] as List<dynamic>).cast<String>();

        var state = GameEngine.createInitialState(rows, cols, players).copyWith(
          turnCount: sc['initial_turn_count'] as int,
          currentPlayerIndex: sc['initial_player_index'] as int,
        );

        final initialCells =
            (sc['initial_cells'] as List<dynamic>? ?? const [])
                .cast<Map<String, dynamic>>();
        if (initialCells.isNotEmpty) {
          final board = state.cloneBoard();
          for (final c in initialCells) {
            board[c['row'] as int][c['col'] as int] = Cell(
              ownerId: c['owner_id'] as String,
              orbCount: c['orb_count'] as int,
            );
          }
          state = state.copyWith(board: board);
        }

        final moves = (sc['moves'] as List<dynamic>)
            .cast<Map<String, dynamic>>();
        List<GameState> lastSteps = const [];
        for (final m in moves) {
          lastSteps = GameEngine.processMove(
            state,
            m['row'] as int,
            m['col'] as int,
            m['player_id'] as String,
          );
          expect(lastSteps, isNotEmpty, reason: 'expected valid move in $name');
          state = lastSteps.last;
        }

        expect(lastSteps.length, sc['expected_frame_count'] as int);

        final exp = sc['expected_final'] as Map<String, dynamic>;
        expect(state.currentPlayerIndex, exp['current_player_index'] as int);
        expect(state.turnCount, exp['turn_count'] as int);
        expect(state.isGameOver, exp['is_game_over'] as bool);
        expect(state.winner, exp['winner'] as String?);
        expect(state.lastMove?.causedExplosion, exp['caused_explosion'] as bool);
        final expectedEliminated =
            (exp['eliminated_players'] as List<dynamic>?)?.cast<String>();
        if (expectedEliminated != null) {
          expect(state.eliminatedPlayers, expectedEliminated);
        }

        final wantCells = <String, Map<String, dynamic>>{};
        for (final c in (exp['cells'] as List<dynamic>)
            .cast<Map<String, dynamic>>()) {
          wantCells['${c['row']},${c['col']}'] = c;
        }

        for (int r = 0; r < rows; r++) {
          for (int c = 0; c < cols; c++) {
            final got = state.board[r][c];
            final want = wantCells['$r,$c'];
            if (want == null) {
              expect(got.ownerId, isNull, reason: 'cell ($r,$c) owner');
              expect(got.orbCount, 0, reason: 'cell ($r,$c) orbs');
            } else {
              expect(got.ownerId, want['owner_id'], reason: 'cell ($r,$c) owner');
              expect(got.orbCount, want['orb_count'], reason: 'cell ($r,$c) orbs');
            }
          }
        }
      });
    }
  });
}
