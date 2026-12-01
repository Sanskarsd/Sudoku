# Puzzle generation and entry validation

## Easy clue distribution

`SudokuGenerator.generatePuzzle` in
`lib/features/sudoku/domain/engine/sudoku_generator.dart` continues to use the
same randomized backtracking solver and the existing `DifficultyEvaluator`.
For Easy, randomized removals are ordered so the first proposed blank is in
each required unit: one per row and column for Mini, or one per configured
box for Compact and Classic. This order is a preference; a removal is kept
only when `SudokuSolver.countSolutions(..., limit: 2)` proves the resulting
puzzle has exactly one solution. Before return, the generator also verifies
the actual blank count, required distribution, difficulty classification,
solution validity, and clue preservation. Failed candidates are retried only
up to `maxAttempts`.

The minimum useful Easy blank targets are 3 for Mini, 8 for Compact, and 20
for Classic. These targets require every row and column to contain a blank in
Mini and every 2×3 or 3×3 box to contain a blank in the boxed modes. The
maximum Easy blank budget is derived from the evaluator's existing Medium
score boundary: `ceil(size² × mediumScoreFraction) - 1`, since each logical
placement costs at least one score point. With the default 0.30 boundary,
that is 10 Compact blanks and 24 Classic blanks. Mini is intentionally exempt
from score classification and is capped at 3 blanks. These are generation
constraints, not changes to evaluator thresholds or technique order.

```text
generate Easy candidate:
    generate a randomized complete solution
    order removal positions to cover required rows/columns or boxes first
    for each position, while within the existing retry/removal bounds:
        tentatively remove its clue
        keep it only if capped solution count is exactly 1; otherwise restore
        evaluate with the existing logical difficulty evaluator
        accept only if Easy, minimum blanks, distribution, and full verification pass
    otherwise discard and retry; fail after maxAttempts
```

The number of proposed removals is at most `maxRemovals` per attempt. Each
uniqueness check is a backtracking search that stops after two solutions; its
worst case remains exponential in the number of empty cells. The outer
generation loop is bounded by `maxAttempts` and the removal cap.

## Number-entry validation

`_GameScreenState._enter` in
`lib/features/sudoku/presentation/screens/game_screen.dart` validates a normal
entry with `SudokuSolver.isAllowed` before writing to `board`. That check
excludes the selected cell and checks its row and column, plus the configured
box only when `SudokuConfig.hasBoxes` is true. Thus Mini uses Latin-square
row/column rules, Compact uses 2×3 boxes, and Classic uses 3×3 boxes. On
rejection `_entryConflictReason` reports the conflicting row, column, or
subgrid and leaves the board unchanged.

Entry validation does not compare a normal typed value with the stored
solution. A value can be accepted when it follows Sudoku rules even if it
differs from the final solution; solution comparison remains part of
`_isComplete` and hint/reveal behavior. Ordinary entries therefore do not
increase the mistake counter. This avoids using the counter or cell styling
to disclose whether a typed value matches the hidden solution. Existing
mistake values are still restored from saved games, and the configured limit
remains represented in settings; it is not advanced by ordinary entry under
this privacy-preserving rule-validation policy.

For an entry check, `isAllowed` scans at most `N` row cells and `N` column
cells, and at most one box of `N` cells for these configurations. Time is
`O(N)` and extra space is `O(1)`. The value is written only after validation,
so a rejected entry has no board or note side effects.
