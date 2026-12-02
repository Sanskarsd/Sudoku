# Sudoku Master

Sudoku Master is an offline-first Flutter Sudoku game for Android, iOS, macOS,
and Windows. It combines a polished local game experience with an interactive
DAA demonstration of Sudoku backtracking.

## Features

- Mini 3×3, Compact 6×6, and Classic 9×9 boards.
- Difficulty-aware puzzle generation and logical hint explanations.
- Persistent games, notes, undo/redo, pause/resume, mistakes, hints, and stats.
- Responsive gameplay layout with an always-visible keypad.
- Optional keypad hiding with animated swipe-from-5 directional number entry.
- AMOLED, dark, light, and system themes with configurable accent color.
- Persisted sound-effect and haptic-feedback preferences wired into gameplay.
- Custom Puzzle validation, uniqueness checking, and solving.
- Achievement screen derived from genuine wins, streaks, times, hints, and mistakes.
- Learning Mode with evaluator-backed technique lessons and highlighted evidence.
- Statistics CSV export to the device clipboard.
- Algorithm Lab with step-through traces for basic first-empty-cell and MRV
  (Minimum Remaining Values) backtracking, a bitmask-backed variant, and DLX /
  Algorithm X exact-cover search.
- Measured comparison of recursive calls, candidate checks, backtracks, depth,
  and execution time on the same fixed puzzle.

## Algorithm Lab

Both Algorithm Lab solvers operate on the same immutable fixture puzzle. The
solver emits candidate, assignment, rejection, backtrack, and solution events.
The UI replays those events without mutating the original puzzle, so the board
can be started, paused, stepped, or reset safely.

Basic backtracking selects the first empty cell. MRV scans all empty cells and
selects the one with the fewest legal candidates. This is a genuine heuristic
difference, not two visualizations of the same algorithm.

The comparison table reports medians from five measured trials after one warm-up
run for each algorithm. Execution time is machine-dependent and is shown as an
observation, not a theoretical claim.

## Architecture

```text
lib/
  app/                         Theme, routing, reusable components
  data/                        SQLite database and repositories
  features/
    home/                      Game setup and progress dashboard
    sudoku/domain/             Config, generation, solving, hints, models
    sudoku/presentation/       Gameplay UI
    algorithm_lab/             Traced solvers and visualizer
    custom_puzzle/             Manual puzzle entry and validation
    settings/                  Persisted appearance and gameplay preferences
    statistics/                Local analytics dashboard
```

Sudoku rules and solving remain in domain classes rather than screen widgets.
SQLite and shared preferences keep the application usable without an account or
network connection.

## Screenshots

Captured from the iOS Simulator build:

![Fresh install home screen](docs/screenshots/home-fresh.png)

![Home screen with saved progress](docs/screenshots/home.png)

![Redesigned home screen](docs/screenshots/home-redesign.png)

![Settings control room](docs/screenshots/settings-redesign.png)

## Development

Install Flutter, then run from the project directory:

```sh
flutter pub get
flutter analyze
flutter test
```

Run a desktop target on the matching platform:

```sh
flutter run -d macos
flutter run -d windows
flutter run -d <ios-simulator-id>
```

Build examples:

```sh
flutter build macos
flutter build ios --simulator
flutter build windows
```

Windows builds require Windows and Visual Studio with Desktop development with
C++ enabled. Apple targets require Xcode.

## Verification

The current test suite covers Sudoku rules, candidate management, generation,
settings persistence, gameplay interactions, hints, undo/redo, saved games,
statistics recording, and all four Algorithm Lab solvers. The suite currently
passes 102 tests. `flutter analyze` currently reports no issues.

## Known limitations

- Algorithm Lab currently compares four solvers on one deterministic puzzle;
  broader difficulty datasets are not yet included.
- Statistics export currently copies CSV to the clipboard rather than writing a file.
