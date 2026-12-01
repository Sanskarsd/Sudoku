# Logical hint evidence and explanations

## What the evaluator records

Before this change, `TechniqueStep` held only a technique enum, a count of
candidate eliminations, and an optional placement tuple. That was enough for
difficulty scoring, but it did not retain the cells, candidate values, unit,
or exact candidates removed. A technique name by itself was not enough to
explain why a deduction followed.

`DifficultyEvaluator.evaluate` now attaches a `TechniqueReasoning` evidence
object at the moment it applies each existing step. It records:

- The row, column, or box used by the deduction, when applicable.
- The pattern cells and their candidate lists before the deduction mutates
  those candidate sets.
- The digits that form the pattern.
- Each exact `(row, column, digit)` candidate removed.
- For fish patterns, whether rows or columns are the base units and the
  selected base and cover indexes.
- The placement remains in `TechniqueStep.placement` for single deductions.

The evaluator still uses the same board clone, candidate grid, placement and
elimination operations, safety limit, difficulty thresholds, and technique
priority. The attempt order on each iteration is:

1. Naked single, then hidden single.
2. Naked pair, then hidden pair.
3. Pointing, then box-line reduction (inside the intersection search).
4. Naked triple, then hidden triple.
5. Naked quad, then hidden quad.
6. X-Wing, then Swordfish.
7. Repeat after each applied deduction until solved, contradictory, or no
   supported technique applies.

The evaluator itself applies only a single placement when it finds a naked or
hidden single. Subsets, intersections, and fish produce candidate eliminations
which can enable a later placement.

## Explanation construction

`TechniqueExplanation.fromStep` in
`lib/features/sudoku/domain/engine/technique_explainer.dart` formats the
recorded evidence. It does not search the board or infer a technique from the
technique label. Examples of the exact recorded relationships it describes:

- Naked single: the target cell's captured candidate list contains one digit.
- Hidden single: the evaluator found that digit at one position in the
  recorded unit (row, column, or box).
- Naked subset: the captured pattern-cell candidate union has the subset size;
  those digits are removed only from the exact recorded peer cells.
- Hidden subset: the selected digits' locations were confined to the captured
  cells; other recorded candidates were removed from those cells.
- Pointing: the candidate spots captured inside one box share a row or column;
  the recorded removals are outside the box on that line.
- Box-line reduction: the spots in one row or column all lie in one box; the
  recorded removals are in that box outside the line.
- X-Wing and Swordfish: the captured base units have candidate positions
  restricted to the captured cover units; the listed candidates are the
  removals outside the selected base units. Fish recognition verifies that
  every cover unit intersects at least two selected base units before it
  accepts the pattern.

The game takes the evaluator's steps through the selected placement and shows
each step in a bottom sheet. Thus eliminations that enabled the placement are
explained before the final placement. The selected-cell action chooses a
placement for that cell; the next-step action chooses the first logical
placement and names its actual target.

Solution reveal is a separate action. It reads the stored completed solution,
checks that the revealed value does not conflict with the current row, column,
or box, and labels the bottom sheet **Solution reveal**. It explicitly says
the value came from the stored solution and is not a logical deduction.

## DAA complexity

Let `N` be the board dimension, `P` the number of pattern cells, `E` the
number of candidate eliminations in a recorded step, and `k` the number of
steps shown before a placement.

Recording reasoning adds **O(P × N + E)** time and space for a step: each
pattern cell copies at most `N` candidates and each actual removal contributes
one evidence record. These copies occur only after the existing technique has
found a deduction and do not add a board search.

Formatting one explanation takes **O(P × N log N + E log E)** time in the
worst case. Candidate sets and per-cell removed digit lists are sorted for
stable, readable output; grouping the `E` eliminations is linear before that
sorting. The explanation stores **O(P × N + E)** references and strings. A
bottom sheet for `k` steps has the sum of those per-step costs. The solver's
candidate scans and technique searches remain part of evaluator complexity and
are unchanged by explanation formatting.

The solution reveal is not a logical search. It takes a value from the
immutable puzzle solution and performs a legality check. It is intentionally
reported as a different action so it cannot be mistaken for evidence produced
by the logical evaluator.
