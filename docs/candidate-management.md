# Candidate and note management

## Behavior in the application

`SudokuSolver.candidates` in `lib/features/sudoku/domain/engine/sudoku_solver.dart`
returns the legal digits for a correctly sized board's empty cell. It returns
an empty list for an occupied cell or invalid cell/board dimensions. It checks
each digit through the existing `isAllowed` rule check and does not write to
the board.

`_GameScreenState._cellMarks` in
`lib/features/sudoku/presentation/screens/game_screen.dart` derives candidates
from the current board while building an empty cell. No candidate table is
stored in game state, serialized, or included in undo snapshots. Therefore a
placement, clear, undo, or redo naturally displays candidates for the board
that is currently restored.

Manual notes remain in the separate `notes` grid (`List<List<Set<int>>>`). A
note can be added only to an empty, non-fixed cell and only if it is currently
a legal candidate. Tapping an existing note removes it. The `automaticNotes`
setting continues to control removal of a placed digit from manual notes in
peer cells; `showCandidates` independently controls whether calculated
candidates are visible. When both are shown, calculated-only values are muted
and manual notes use the primary color and heavier type.

Both settings are persisted through SharedPreferences. Manual notes continue
to be included in `_serialize`, SQLite save/restore payloads, and
`_GameSnapshot`; calculated candidates are derived again after restore/undo.

## Pseudocode

```text
function candidates(board, row, column, config):
    if board dimensions do not match config.size:
        return empty list
    if row or column is outside the board:
        return empty list
    if board[row][column] is occupied:
        return empty list

    result = empty list
    for digit in 1..config.size:
        if isAllowed(board, row, column, digit, config):
            append digit to result
    return result

function isAllowed(board, row, column, digit, config):
    reject if digit is outside 1..config.size
    reject if digit occurs elsewhere in this row
    reject if digit occurs elsewhere in this column
    if config has boxes:
        reject if digit occurs elsewhere in the configured box
    accept
```

The game's note-entry path checks the cell's existing manual-note set first,
so an already-present note can always be removed. A new note must be in the
result of `candidates`. The board itself is never changed by either candidate
calculation or note entry.

## Mode-specific constraints

| Mode | Row and column | Box checked by `isAllowed` |
|---|---|---|
| Mini 3×3 | Yes | No (`hasBoxes` is false) |
| Compact 6×6 | Yes | 2×3 cells |
| Classic 9×9 | Yes | 3×3 cells |

For Compact, the box starts at `row ~/ 2 * 2` and `column ~/ 3 * 3`. For
Classic it starts at `row ~/ 3 * 3` and `column ~/ 3 * 3`. Mini skips this
branch entirely.

## Complexity of the implemented code

Let `N` be the board dimension (3, 6, or 9), with `N` possible digits. For
one empty cell, `candidates` tests up to `N` values. Each `isAllowed` call
scans up to `N` row cells, `N` column cells, and, when present, up to
`boxRows × boxColumns` box cells. In these three configurations, the box area
is at most `N`, so worst-case time for one cell is **O(N²)**. Building the
candidate marks for all `N²` cells in a board render is therefore **O(N⁴)**
worst case. Early conflict returns can reduce actual work.

`candidates` uses **O(N)** additional space for its returned digit list and
does not retain a board-wide candidate matrix. The rendered widgets represent
the displayed values; the persistent manual-note model is separate and may
contain up to `N²` sets and `N³` note values in the unconstrained upper bound.

## Relationship to backtracking and MRV

The same candidate operation is used by `SudokuSolver._bestCell` to examine
empty cells. That routine chooses a cell with the fewest candidates (the MRV
heuristic), and `SudokuSolver.solve` tries those values recursively, restoring
an attempted assignment to zero after a failed branch. Candidate generation
has a bounded **O(N²)** cost per inspected cell; the recursive search can
still be exponential in the number of empty cells. This task reuses those
solver and MRV operations and does not change the search algorithm.
