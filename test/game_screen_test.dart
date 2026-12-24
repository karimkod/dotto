// End-to-end tests for the game screen, using World 1 level 2 (3x3, one Up
// arrow; solution = Up at (2,2)). Level 1 has no toolkit, so the interactive
// drag/tap tests target level 2.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dotto/data/level_definitions.dart';
import 'package:dotto/data/levels.dart';
import 'package:dotto/models/grid_cell.dart';
import 'package:dotto/models/level.dart';
import 'package:dotto/models/level_data.dart';
import 'package:dotto/widgets/game_grid.dart';
import 'package:dotto/screens/game_screen.dart';
import 'package:dotto/widgets/bouncy_button.dart';

/// Drags from [source] to [target] in several steps so onPanStart/Update/End
/// all fire, mimicking a real finger drag.
Future<void> _dragArrow(
    WidgetTester tester, Offset source, Offset target) async {
  final gesture = await tester.startGesture(source);
  await tester.pump(const Duration(milliseconds: 16));
  await gesture.moveTo(Offset.lerp(source, target, 0.33)!);
  await tester.pump(const Duration(milliseconds: 16));
  await gesture.moveTo(Offset.lerp(source, target, 0.66)!);
  await tester.pump(const Duration(milliseconds: 16));
  await gesture.moveTo(target);
  await tester.pump(const Duration(milliseconds: 16));
  await gesture.up();
  // A continuous glow animation runs (so no pumpAndSettle), and a valid drop
  // plays a ~110ms magnet-snap before the piece commits — pump past both.
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

void main() {
  // Level 2: 3x3, start (2,0)→right, exit (0,2), 1× Up arrow, solution Up (2,2).
  const level2 = Level(
    id: 2,
    number: 2,
    title: 'One Turn',
    difficulty: Difficulty.easy,
    status: LevelStatus.unlocked,
  );
  const gridN = 3;

  Future<void> runToWin(WidgetTester tester) async {
    await tester.tap(find.text('Play'));
    await tester.pump();
    // Enough ticks for the longest run in the game (level 91's ~44-tick
    // clockwork) plus the ~2.2s celebration.
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  testWidgets('Level 2 is solvable end to end (tap)', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: GameScreen(level: level2)));
    await tester.pump();

    final boardRect = tester.getRect(find.byKey(const ValueKey('gameBoard')));
    final geo = GridGeometry(boardRect.width, gridN);
    // The single Up arrow (auto-selected) goes at (2,2).
    await tester.tapAt(boardRect.topLeft + geo.center(2, 2));
    await tester.pump();

    await runToWin(tester);

    // Win → the celebration plays and the Continue button appears.
    expect(find.text('Continue'), findsOneWidget);
  });

  testWidgets('Level 2 is solvable by dragging the arrow onto the grid',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: GameScreen(level: level2)));
    await tester.pump();

    final boardRect = tester.getRect(find.byKey(const ValueKey('gameBoard')));
    final geo = GridGeometry(boardRect.width, gridN);
    final target = boardRect.topLeft + geo.center(2, 2);

    await _dragArrow(tester, tester.getCenter(find.text('UP')), target);

    await runToWin(tester);

    // Win → the celebration plays and the Continue button appears.
    expect(find.text('Continue'), findsOneWidget);
  });

  testWidgets('drag-drop registers anywhere on the grid, not just near the dot',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: GameScreen(level: level2)));
    await tester.pump();

    final boardRect = tester.getRect(find.byKey(const ValueKey('gameBoard')));
    final geo = GridGeometry(boardRect.width, gridN);
    // Cell (1,1): empty and not adjacent to the dot's start (2,0).
    final target = boardRect.topLeft + geo.center(1, 1);

    await _dragArrow(tester, tester.getCenter(find.text('UP')), target);

    // The single Up arrow was consumed → its count badge now reads 0.
    expect(find.text('0'), findsOneWidget);
  });

  testWidgets('a second placement during the snap cannot drive the count '
      'negative', (tester) async {
    // Regression: the kit is not decremented until the ~110ms magnet-snap
    // lands, so a quick second placement (here a tap) slipped past the
    // _canPlace guard while the first drop was still mid-flight — both commits
    // decremented, taking the single-arrow count to -1 and stranding Play.
    await tester.pumpWidget(const MaterialApp(home: GameScreen(level: level2)));
    await tester.pump();

    final boardRect = tester.getRect(find.byKey(const ValueKey('gameBoard')));
    final geo = GridGeometry(boardRect.width, gridN);
    final cellA = boardRect.topLeft + geo.center(2, 2);
    final cellB = boardRect.topLeft + geo.center(1, 1);

    // Drag the single UP arrow onto cellA and release, but pump only PART of the
    // way through the snap — the kit still reads 1 because the drop hasn't
    // committed yet.
    final g = await tester.startGesture(tester.getCenter(find.text('UP')));
    await tester.pump(const Duration(milliseconds: 16));
    await g.moveTo(cellA);
    await tester.pump(const Duration(milliseconds: 16));
    await g.up();
    await tester.pump(const Duration(milliseconds: 20)); // snap still animating

    // While that snap is in flight, tap a different empty cell to place again.
    await tester.tapAt(cellB);
    await tester.pump(const Duration(milliseconds: 20));

    // Let the snap (and the glow loop) settle.
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }

    // The counter must land at 0 — never -1 — with exactly one arrow consumed,
    // and the footer must read as ready rather than still counting pieces.
    expect(find.text('-1'), findsNothing,
        reason: 'the kit count must never go negative');
    expect(find.text('0'), findsOneWidget, reason: 'one arrow consumed, kit 0');
    expect(find.text('Ready! Hit Play'), findsOneWidget,
        reason: 'all pieces placed → nothing left to count');
  });

  testWidgets('a placed element can be dragged to another cell', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: GameScreen(level: level2)));
    await tester.pump();

    final boardRect = tester.getRect(find.byKey(const ValueKey('gameBoard')));
    final geo = GridGeometry(boardRect.width, gridN);
    final wrongCell = boardRect.topLeft + geo.center(1, 1);
    final solutionCell = boardRect.topLeft + geo.center(2, 2);

    // Place on the wrong cell first, then move it to the solution cell.
    await _dragArrow(tester, tester.getCenter(find.text('UP')), wrongCell);
    await _dragArrow(tester, wrongCell, solutionCell);

    await runToWin(tester);

    // Win → the celebration plays and the Continue button appears.
    expect(find.text('Continue'), findsOneWidget);
  });

  testWidgets('dragging a placed element off-grid returns it to the toolkit',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: GameScreen(level: level2)));
    await tester.pump();

    final boardRect = tester.getRect(find.byKey(const ValueKey('gameBoard')));
    final geo = GridGeometry(boardRect.width, gridN);
    final cell = boardRect.topLeft + geo.center(2, 2);

    await _dragArrow(tester, tester.getCenter(find.text('UP')), cell);
    expect(find.text('0'), findsOneWidget); // arrow consumed

    // Drag it from the grid onto the toolbar (off-grid) → removed.
    await _dragArrow(tester, cell, tester.getCenter(find.text('UP')));

    expect(find.text('1'), findsOneWidget); // refunded
  });

  testWidgets('Reset asks for confirmation before clearing', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: GameScreen(level: level2)));
    await tester.pump();

    final boardRect = tester.getRect(find.byKey(const ValueKey('gameBoard')));
    final geo = GridGeometry(boardRect.width, gridN);
    await _dragArrow(tester, tester.getCenter(find.text('UP')),
        boardRect.topLeft + geo.center(2, 2));
    expect(find.text('0'), findsOneWidget); // arrow placed

    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    // Tap RESET → confirmation dialog; Cancel keeps the piece.
    await tester.tap(find.text('RESET'));
    await settle();
    expect(find.text('Reset all pieces?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle();
    expect(find.text('0'), findsOneWidget);

    // Tap RESET → confirm Reset clears the board (arrow refunded → 1).
    await tester.tap(find.text('RESET'));
    await settle();
    await tester.tap(find.text('Reset'));
    await settle();
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('Level 2 fails when the arrow is placed wrong', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: GameScreen(level: level2)));
    await tester.pump();

    final boardRect = tester.getRect(find.byKey(const ValueKey('gameBoard')));
    final geo = GridGeometry(boardRect.width, gridN);
    // Place the arrow off the dot's path so it never turns and runs off-edge.
    await _dragArrow(tester, tester.getCenter(find.text('UP')),
        boardRect.topLeft + geo.center(1, 1));

    await tester.tap(find.text('Play'));
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 400));
    }

    expect(find.text('Try Again'), findsOneWidget);
    // The fail overlay names why the dot died.
    expect(find.text('Ran off the edge!'), findsOneWidget);
  });

  testWidgets('Play runs the dot with pieces still in the kit', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: GameScreen(level: level2)));
    await tester.pump();

    // Level 2's arrow is untouched, and Play is live anyway: seeing where the
    // dot goes unaided is how a player works out where the arrow belongs.
    expect(find.textContaining('1 left'), findsOneWidget);
    final play = tester.widget<BouncyButton>(find.ancestor(
      of: find.text('Play'),
      matching: find.byType(BouncyButton),
    ));
    expect(play.onTap, isNotNull, reason: 'the kit does not gate Play');

    await tester.tap(find.text('Play'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 400));
    }

    // The run really happened: the dot had no arrow to turn it, so it left the
    // board, and the fail overlay says so. Nothing is lost but a tap.
    expect(find.text('Try Again'), findsOneWidget);
    expect(find.text('Ran off the edge!'), findsOneWidget);

    // Place the arrow → the line switches to "Ready!", keeping the same space
    // so the button doesn't shift.
    await tester.tap(find.text('Try Again'));
    await tester.pump(const Duration(milliseconds: 40));
    final boardRect = tester.getRect(find.byKey(const ValueKey('gameBoard')));
    final geo = GridGeometry(boardRect.width, gridN);
    await _dragArrow(tester, tester.getCenter(find.text('UP')),
        boardRect.topLeft + geo.center(2, 2));
    expect(find.textContaining('left —'), findsNothing);
    expect(find.text('Ready! Hit Play'), findsOneWidget);
  });

  testWidgets('Next Level button loads the next level', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: GameScreen(level: level2)));
    await tester.pump();

    final boardRect = tester.getRect(find.byKey(const ValueKey('gameBoard')));
    final geo = GridGeometry(boardRect.width, gridN);
    await tester.tapAt(boardRect.topLeft + geo.center(2, 2));
    await tester.pump();
    await runToWin(tester);

    // Win → the Continue button appears after the celebration.
    expect(find.text('Continue'), findsOneWidget);

    await tester.tap(find.text('Continue'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    // Now on the third level players meet: id 4, since 3 is retired. The
    // header shows its number, not its id.
    expect(find.text('Level 3'), findsOneWidget);
    expect(
        find.byWidgetPredicate((w) => w is GameScreen && w.level.id == 4),
        findsOneWidget);
  });

  // Keyed off the last level id rather than a hardcoded number, so adding a
  // level moves this test with it instead of quietly asserting the wrong thing.
  testWidgets('the last level shows Back to Menu, not Continue', (tester) async {
    final lastLevel = Level(
      id: levelIds.last,
      number: kLevelCount,
      title: levelDataFor(levelIds.last)!.title,
      difficulty: Difficulty.easy,
      status: LevelStatus.unlocked,
    );
    await tester
        .pumpWidget(MaterialApp(home: GameScreen(level: lastLevel)));
    await tester.pump();

    final boardRect = tester.getRect(find.byKey(const ValueKey('gameBoard')));
    final geo =
        GridGeometry(boardRect.width, levelDataFor(levelIds.last)!.size);
    Offset cell(int r, int c) => boardRect.topLeft + geo.center(r, c);
    // Level 117 "Hall of Mirrors": the backslash at (5,1) and the slash at
    // (5,2) bring the dot back up under the start row, and the slash at (1,1)
    // drops it down column 1. Both kinds of bouncer turn the dot through the
    // real widget, and so do the ones the level fixes in place.
    await _dragArrow(
        tester, tester.getCenter(find.text('BOUNCE \u005C')), cell(5, 1));
    await _dragArrow(
        tester, tester.getCenter(find.text('BOUNCE /')), cell(5, 2));
    await _dragArrow(
        tester, tester.getCenter(find.text('BOUNCE /')), cell(1, 1));

    await runToWin(tester);

    // Last level → no Continue; the button is Back to Menu.
    expect(find.text('Continue'), findsNothing);
    expect(find.text('Back to Menu'), findsOneWidget);
  });

  // The World 7 finale. It used to be the last level, and it is still the one
  // run that puts one-shot consumption, pause holds, warp AND rotor through the
  // real widget together.
  testWidgets('level 110 plays one-shot, pause, warp and rotor to a win',
      (tester) async {
    const finale = Level(
      id: 110,
      number: 103,
      title: 'Once and For All',
      difficulty: Difficulty.hard,
      status: LevelStatus.unlocked,
    );
    await tester
        .pumpWidget(const MaterialApp(home: GameScreen(level: finale)));
    await tester.pump();

    final boardRect = tester.getRect(find.byKey(const ValueKey('gameBoard')));
    final geo = GridGeometry(boardRect.width, levelDataFor(110)!.size);
    Offset cell(int r, int c) => boardRect.topLeft + geo.center(r, c);
    // Once-up at (7,3), the doorstep pause at (7,2), and the portal pair
    // (0,6)->(3,4), placed in that order so the placement-order pairing
    // matches the recorded solution.
    await _dragArrow(
        tester, tester.getCenter(find.text('ONCE UP')), cell(7, 3));
    await _dragArrow(tester, tester.getCenter(find.text('PAUSE')), cell(7, 2));
    await _dragArrow(tester, tester.getCenter(find.text('WARP')), cell(0, 6));
    await _dragArrow(tester, tester.getCenter(find.text('WARP')), cell(3, 4));

    await runToWin(tester);
    // 110 ends World 7 but no longer the game, so the win card offers Continue.
    expect(find.text('Continue'), findsOneWidget);
  });

  // The board shows a bounce when the dot reaches the middle of the bouncer,
  // where the turn happens. Shown as the dot set off towards it, the bend it
  // would not use faded out while the dot was still a cell away.
  testWidgets('a bouncer lights its bend only once the dot arrives',
      (tester) async {
    const bounce = Level(
      id: 111,
      number: 104,
      title: 'Bounce',
      difficulty: Difficulty.easy,
      status: LevelStatus.unlocked,
    );
    await tester.pumpWidget(const MaterialApp(home: GameScreen(level: bounce)));
    await tester.pump();

    final boardRect = tester.getRect(find.byKey(const ValueKey('gameBoard')));
    final geo = GridGeometry(boardRect.width, 5);
    Offset cell(int r, int c) => boardRect.topLeft + geo.center(r, c);
    GameGridPainter grid() => tester
        .widgetList<CustomPaint>(find.descendant(
            of: find.byKey(const ValueKey('gameBoard')),
            matching: find.byType(CustomPaint)))
        .map((p) => p.painter)
        .whereType<GameGridPainter>()
        .single;

    await _dragArrow(
        tester, tester.getCenter(find.text('BOUNCE /')), cell(4, 3));
    await tester.tap(find.text('Play'));
    await tester.pump();

    const key = 4 * 5 + 3;
    var setOff = -1, lit = -1;
    for (var i = 0; i < 200 && lit < 0; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      final g = grid();
      if (setOff < 0 && g.trail.isNotEmpty && g.trail.last == key) setOff = i;
      if (g.bounceLit.containsKey(key)) lit = i;
    }
    expect(setOff, isNonNegative, reason: 'the dot must head for the bouncer');
    expect(lit, greaterThan(setOff + 10),
        reason: 'the bend lights after the glide into the cell, not before');

    await runToWin(tester);
  });

  // A one-shot leaves the board as the dot turns on it — but only for the run.
  // Retry has to put it back, or the player loses a piece they still own.
  testWidgets('a one-shot vanishes from the board when the dot uses it',
      (tester) async {
    const once = Level(
      id: 92,
      number: 92,
      title: 'Once Only',
      difficulty: Difficulty.easy,
      status: LevelStatus.unlocked,
    );
    await tester.pumpWidget(const MaterialApp(home: GameScreen(level: once)));
    await tester.pump();

    final boardRect = tester.getRect(find.byKey(const ValueKey('gameBoard')));
    final geo = GridGeometry(boardRect.width, 5);
    Offset cell(int r, int c) => boardRect.topLeft + geo.center(r, c);

    GameGridPainter grid() => tester
        .widgetList<CustomPaint>(find.descendant(
            of: find.byKey(const ValueKey('gameBoard')),
            matching: find.byType(CustomPaint)))
        .map((p) => p.painter)
        .whereType<GameGridPainter>()
        .single;

    await _dragArrow(
        tester, tester.getCenter(find.text('ONCE UP')), cell(2, 2));
    expect(grid().placed.keys, [2 * 5 + 2]);

    await tester.tap(find.text('Play'));
    await tester.pump();
    // Sample every frame: once the dot has turned, the painter must stop being
    // given the arrow, even though the player still owns it.
    var disappeared = false;
    for (var i = 0; i < 120 && !disappeared; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (grid().placed.isEmpty) disappeared = true;
    }
    expect(disappeared, isTrue,
        reason: 'the one-shot must leave the board once the dot has used it');

    // ...and it must go BEHIND the dot, not under it: on the frame the arrow
    // disappears, the dot has already moved off that cell. The trail's last
    // entry is the dot's cell, so this is directly checkable.
    expect(grid().trail.last, isNot(2 * 5 + 2),
        reason: 'the arrow must not vanish while the dot is still standing on it');

    await runToWin(tester);
    // 92 opens World 7 but no longer ends it, so the win card offers Continue.
    expect(find.text('Continue'), findsOneWidget);
  });

  // Consuming a one-shot is a fact about the RUN, not about the player's kit —
  // a failed attempt has to hand the piece back exactly as Retry does for
  // everything else.
  testWidgets('Retry puts a spent one-shot back on the board', (tester) async {
    const once = Level(
      id: 92,
      number: 92,
      title: 'Once Only',
      difficulty: Difficulty.easy,
      status: LevelStatus.unlocked,
    );
    await tester.pumpWidget(const MaterialApp(home: GameScreen(level: once)));
    await tester.pump();

    final boardRect = tester.getRect(find.byKey(const ValueKey('gameBoard')));
    final geo = GridGeometry(boardRect.width, 5);
    Offset cell(int r, int c) => boardRect.topLeft + geo.center(r, c);

    GameGridPainter grid() => tester
        .widgetList<CustomPaint>(find.descendant(
            of: find.byKey(const ValueKey('gameBoard')),
            matching: find.byType(CustomPaint)))
        .map((p) => p.painter)
        .whereType<GameGridPainter>()
        .single;

    // (2,1) turns the dot up a column the pinned arrow does not cover, so it
    // runs off the top — a loss, after the one-shot has already been spent.
    await _dragArrow(
        tester, tester.getCenter(find.text('ONCE UP')), cell(2, 1));
    await tester.tap(find.text('Play'));
    await tester.pump();
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (find.text('Try Again').evaluate().isNotEmpty) break;
    }
    expect(find.text('Try Again'), findsOneWidget, reason: 'the run should fail');

    await tester.tap(find.text('Try Again'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(grid().placed.keys, [2 * 5 + 1],
        reason: 'the spent one-shot must come back for the next attempt');
  });

  // A rotating arrow is pinned to the board like a fixed arrow, so its cell must
  // refuse placements. The regression: _canPlace/_canDropAt gated on the _forced
  // map, which buildForcedPieces() fills — and that never carried rotating
  // arrows, so the one cell in the level the player must not touch was the one
  // cell they could drop a piece on, burying the dial under an arrow.
  testWidgets('a rotating arrow cell refuses a placement', (tester) async {
    const rotor = Level(
      id: 71,
      number: 71,
      title: 'Rotor',
      difficulty: Difficulty.easy,
      status: LevelStatus.unlocked,
    );
    await tester.pumpWidget(const MaterialApp(home: GameScreen(level: rotor)));
    await tester.pump();

    final boardRect = tester.getRect(find.byKey(const ValueKey('gameBoard')));
    final geo = GridGeometry(boardRect.width, 5);
    Offset cell(int r, int c) => boardRect.topLeft + geo.center(r, c);

    GameGridPainter grid() => tester
        .widgetList<CustomPaint>(find.descendant(
            of: find.byKey(const ValueKey('gameBoard')),
            matching: find.byType(CustomPaint)))
        .map((p) => p.painter)
        .whereType<GameGridPainter>()
        .single;

    // Drag onto the dial at (2,2) — refused, and the piece goes back to the kit.
    await _dragArrow(
        tester, tester.getCenter(find.text('DOWN')), cell(2, 2));
    expect(grid().placed, isEmpty,
        reason: 'a piece was placed on top of the rotating arrow');
    expect(find.text('1'), findsOneWidget,
        reason: 'the refused piece must still be in the toolkit');
    // The footer still counts the refused piece — it is in the kit, not on the
    // board. (Play would run the dot anyway; that is not what this test is
    // about.)
    expect(find.textContaining('1 left'), findsOneWidget);

    // The same piece drops fine on a free cell.
    await _dragArrow(
        tester, tester.getCenter(find.text('DOWN')), cell(0, 2));
    expect(grid().placed.keys, [0 * 5 + 2]);
  });

  // A rotating arrow turns BEHIND the dot: it redirects the dot, the dot leaves
  // on the same beat, and only then does the arrow swing to its next heading.
  // So whenever a turn is on screen, the dot must already be off that cell —
  // which also pins down that the beat is never held for the turn, since a held
  // beat would leave the dot standing on the arrow while it swung.
  testWidgets('a rotating arrow turns only after the dot has left it',
      (tester) async {
    const rotor = Level(
      id: 71,
      number: 71,
      title: 'Rotor',
      difficulty: Difficulty.easy,
      status: LevelStatus.unlocked,
    );
    await tester.pumpWidget(const MaterialApp(home: GameScreen(level: rotor)));
    await tester.pump();

    final boardRect = tester.getRect(find.byKey(const ValueKey('gameBoard')));
    final geo = GridGeometry(boardRect.width, 5);
    await _dragArrow(tester, tester.getCenter(find.text('DOWN')),
        boardRect.topLeft + geo.center(0, 2));

    GameGridPainter grid() => tester
        .widgetList<CustomPaint>(find.descendant(
            of: find.byKey(const ValueKey('gameBoard')),
            matching: find.byType(CustomPaint)))
        .map((p) => p.painter)
        .whereType<GameGridPainter>()
        .single;

    await tester.tap(find.text('Play'));
    await tester.pump();

    // Sample every frame. The trail's last cell IS the dot's cell, so "a turn is
    // playing somewhere the dot no longer is" is directly checkable.
    int? turning;
    var spins = 0;
    for (var i = 0; i < 250 && spins < 2; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      final g = grid();
      if (g.spinCell != null) {
        expect(g.trail.last, isNot(g.spinCell),
            reason: 'the arrow must not turn while the dot is still on it');
        if (g.spinCell != turning) spins++;
      }
      turning = g.spinCell;
    }
    expect(spins, 2, reason: 'level 71 sends the dot through its rotor twice');
  });

  testWidgets('level 50 is no longer last, so it offers Continue',
      (tester) async {
    const level50 = Level(
      id: 50,
      number: 50,
      title: 'The Summit',
      difficulty: Difficulty.hard,
      status: LevelStatus.unlocked,
    );
    await tester.pumpWidget(const MaterialApp(home: GameScreen(level: level50)));
    await tester.pump();

    final boardRect = tester.getRect(find.byKey(const ValueKey('gameBoard')));
    final geo = GridGeometry(boardRect.width, 9); // the 9x9 Summit
    Offset cell(int r, int c) => boardRect.topLeft + geo.center(r, c);
    // Turn down and back along row 4, collecting a shield, and pause so the
    // shielded hit lands on the patrol sharing the sealed box — that blast opens
    // the column-2 wall. Climb the freed left edge, then run row 0 home.
    await _dragArrow(tester, tester.getCenter(find.text('DOWN')), cell(3, 6));
    await _dragArrow(tester, tester.getCenter(find.text('LEFT')), cell(4, 6));
    await _dragArrow(tester, tester.getCenter(find.text('SHIELD')), cell(4, 4));
    await _dragArrow(tester, tester.getCenter(find.text('PAUSE')), cell(4, 3));
    await _dragArrow(tester, tester.getCenter(find.text('UP')), cell(4, 0));
    await _dragArrow(tester, tester.getCenter(find.text('RIGHT')), cell(0, 0));
    await _dragArrow(tester, tester.getCenter(find.text('SHIELD')), cell(0, 3));

    await runToWin(tester);

    expect(find.text('Continue'), findsOneWidget);
  });

  testWidgets('shield + chain explosion clears the wall and wins (L24)',
      (tester) async {
    // Level 24: shielded hit on the destroyer blasts the wall to the exit.
    const level24 = Level(
      id: 24,
      number: 24,
      title: 'Break Through',
      difficulty: Difficulty.medium,
      status: LevelStatus.unlocked,
    );
    await tester.pumpWidget(const MaterialApp(home: GameScreen(level: level24)));
    await tester.pump();

    final boardRect = tester.getRect(find.byKey(const ValueKey('gameBoard')));
    final geo = GridGeometry(boardRect.width, 5);
    Offset cell(int r, int c) => boardRect.topLeft + geo.center(r, c);
    // Solution: Up(2,1), Shield(1,1), Right(0,1) → the shielded hit on the
    // destroyer at (0,2) blasts the wall (0,3) blocking the exit.
    await _dragArrow(tester, tester.getCenter(find.text('UP')), cell(2, 1));
    await _dragArrow(tester, tester.getCenter(find.text('SHIELD')), cell(1, 1));
    await _dragArrow(tester, tester.getCenter(find.text('RIGHT')), cell(0, 1));

    await runToWin(tester);

    // The wall blasted open and the dot reached the exit.
    expect(find.text('Continue'), findsOneWidget);
  });

  testWidgets('hitting a destroyer explodes, then shows Try Again',
      (tester) async {
    // Level 16: 4x4, start (3,0)→right, exit (0,1), destroyer at (3,2), 1× Up.
    const level16 = Level(
      id: 16,
      number: 16,
      title: 'First Danger',
      difficulty: Difficulty.easy,
      status: LevelStatus.unlocked,
    );
    await tester.pumpWidget(const MaterialApp(home: GameScreen(level: level16)));
    await tester.pump();

    final boardRect = tester.getRect(find.byKey(const ValueKey('gameBoard')));
    final geo = GridGeometry(boardRect.width, 4);
    // Place the Up arrow OFF the dot's path so it still runs into the destroyer.
    await _dragArrow(tester, tester.getCenter(find.text('UP')),
        boardRect.topLeft + geo.center(0, 0));

    await tester.tap(find.text('Play'));
    await tester.pump();
    // Run past the destroyer hit (~2 ticks) and the ~0.5s explosion delay.
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    // The explosion resolved into the fail card (not a win), naming the cause.
    expect(find.text('Try Again'), findsOneWidget);
    expect(find.text('Destroyed!'), findsOneWidget);
    expect(find.text('Continue'), findsNothing);
  });

  testWidgets('Level 2 shows a tutorial hand that stops on interaction',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: GameScreen(level: level2)));
    await tester.pump();

    // Hidden initially; appears after the ~2s delay.
    expect(find.text('👆'), findsNothing);
    await tester.pump(const Duration(milliseconds: 2100));
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('👆'), findsOneWidget);

    // Placing a piece stops the hand for good.
    final boardRect = tester.getRect(find.byKey(const ValueKey('gameBoard')));
    final geo = GridGeometry(boardRect.width, gridN);
    await _dragArrow(tester, tester.getCenter(find.text('UP')),
        boardRect.topLeft + geo.center(2, 2));
    expect(find.text('👆'), findsNothing);
  });

  testWidgets('debug build shows the edit-in-designer pencil', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: GameScreen(level: level2)));
    await tester.pump();
    expect(find.byIcon(Icons.edit_rounded), findsOneWidget);
  });

  testWidgets('Level 1 has no toolkit and just needs Play', (tester) async {
    const level1 = Level(
      id: 1,
      number: 1,
      title: 'First Steps',
      difficulty: Difficulty.easy,
      status: LevelStatus.completed,
    );
    await tester.pumpWidget(const MaterialApp(home: GameScreen(level: level1)));
    await tester.pump();

    // No toolkit → a "Press Play!" hint instead.
    expect(find.text('Press Play!'), findsOneWidget);

    await runToWin(tester);

    // Win → Continue appears.
    expect(find.text('Continue'), findsOneWidget);
  });

  // Surviving a patrol with a shield must NOT skip what is on the floor of that
  // cell. Row 2: the dot runs right from (2,0) collecting a shield at (2,1);
  // the patrol starting at (2,4) heading left lands on (2,2) on the same beat
  // the dot does. The exit is UP at (0,2), so the ONLY way to win is for the
  // arrow at (2,2) to still turn the dot after the shield blows the patrol away.
  //
  // The game used to return early from the beat after a shielded patrol kill,
  // skipping the placed piece entirely — the dot ploughed on east and off the
  // board. The simulator always applied the arrow, so the solver was verifying
  // solutions the player could not actually execute.
  testWidgets('an arrow under a patrol still turns the dot after a shield kill',
      (tester) async {
    const level = LevelData(
      id: 905,
      size: 5,
      title: 'arrow under a patrol',
      tip: '',
      start: StartSpec(2, 0, Direction.right),
      exit: Pos(0, 2),
      movers: [MovingDestroyer(2, 4, horizontal: true, dir: -1)],
      toolkit: [
        ToolkitEntry(ToolType.shield, 1),
        ToolkitEntry(ToolType.arrowUp, 1),
      ],
    );
    const meta = Level(
      id: 905,
      number: 905,
      title: 'arrow under a patrol',
      difficulty: Difficulty.hard,
      status: LevelStatus.unlocked,
    );

    await tester.pumpWidget(const MaterialApp(
        home: GameScreen(level: meta, levelOverride: level)));
    await tester.pump();

    final boardRect = tester.getRect(find.byKey(const ValueKey('gameBoard')));
    final geo = GridGeometry(boardRect.width, 5);

    // Shield at (2,1), then the Up arrow at (2,2) — under the patrol's path.
    await tester.tap(find.text('SHIELD'));
    await tester.pump();
    await tester.tapAt(boardRect.topLeft + geo.center(2, 1));
    await tester.pump();
    await tester.tap(find.text('UP'));
    await tester.pump();
    await tester.tapAt(boardRect.topLeft + geo.center(2, 2));
    await tester.pump();

    await runToWin(tester);

    // Assert on the footer, not the celebration text: the win message is picked
    // at random from six, so matching it would make this test flaky. An override
    // level has no next level, so a win ends on "Back to Menu" and a loss would
    // offer "Retry".
    expect(find.text('Back to Menu'), findsOneWidget,
        reason: 'the arrow under the patrol must still redirect the dot');
    expect(find.text('Retry'), findsNothing, reason: 'the dot should not die');
  });

  // The fail overlay offers a hint, but not on the first loss: losing once is
  // how a level teaches itself, and offering help before the player has thought
  // about it reads as the game assuming they cannot do it.
  testWidgets('the hint offer waits for the second fail', (tester) async {
    const level16 = Level(
      id: 16,
      number: 16,
      title: 'First Danger',
      difficulty: Difficulty.easy,
      status: LevelStatus.unlocked,
    );
    await tester.pumpWidget(const MaterialApp(home: GameScreen(level: level16)));
    await tester.pump();

    final boardRect = tester.getRect(find.byKey(const ValueKey('gameBoard')));
    final geo = GridGeometry(boardRect.width, 4);

    Future<void> failOnce() async {
      await tester.tap(find.text('Play'));
      await tester.pump();
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    // Park the arrow off the dot's path so the run always ends on the
    // destroyer, leaving the kit empty — and a hint still to give, because the
    // arrow is in the wrong place rather than the right one.
    await _dragArrow(tester, tester.getCenter(find.text('UP')),
        boardRect.topLeft + geo.center(0, 0));

    await failOnce();
    expect(find.text('Try Again'), findsOneWidget);
    expect(find.text('Use Hint'), findsNothing,
        reason: 'the first fail is left alone');

    await tester.tap(find.text('Try Again'));
    await tester.pump(const Duration(milliseconds: 40));
    await failOnce();

    // Second fail: both options, with the hint leading.
    expect(find.text('Try Again'), findsOneWidget);
    expect(find.text('Use Hint'), findsOneWidget,
        reason: 'by the second loss a hand is worth offering');
  });
}
