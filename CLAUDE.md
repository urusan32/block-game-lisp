# Block Game

An original falling-block puzzle game.
`design.txt` is the spec. When a game rule changes, update `design.txt` and the
feature files along with the code.

## Working with the user

- Don't install packages. Tell the user what to run (e.g. `sudo apt install ...`).
- Tests are high-level Gherkin scenarios. Add or change scenarios for any rule change.
- Commit only when asked.
- Keep it original: no "Tetris" name and no recognizable existing music or artwork.

## Stack

- Common Lisp on SBCL 2.2.9 (Debian package). Uses only ASDF and UIOP, which ship
  with SBCL. No Quicklisp, no CFFI, no Lisp libraries. Keep it that way unless the
  user agrees otherwise.
- SDL2 is called directly through sb-alien in `src/sdl.lisp`. To use another SDL
  function, add a `define-alien-routine` there. Struct fields are read with
  `sb-sys:sap-ref-*` at fixed offsets. For example, a key event's keycode is at
  byte 20 of SDL_Event.
- README.md has the user-facing build, run and test instructions. Keep it current.

## Commands

- `make test`: runs all features (`sbcl --script tests/run.lisp`). Takes a few
  seconds.
- `make run`: runs from source. `make build`: writes `./block-game` (gitignored).
- To compile and see warnings:
  `sbcl --noinform --non-interactive --eval '(require :asdf)' --eval '(asdf:load-asd (truename "block-game.asd"))' --eval '(asdf:load-system "block-game")'`
- Headless smoke test without a window or audio:
  `SDL_VIDEODRIVER=offscreen SDL_AUDIODRIVER=dummy timeout 3 ./block-game`
  (exit status 124 means it ran until the timeout, which is the expected result).
- Screenshots: with the offscreen driver, call `sdl:init`, `render-app` and
  `sdl:read-pixels 800 600` to get ARGB pixels. Write them as a PPM file in the
  scratchpad and convert with Python PIL (it is installed) to view.

## Gotchas

- Stale compiled files: ASDF caches fasls in `~/.cache/common-lisp/`. Restoring a
  source file from a backup with `cp` once left ASDF loading the old compiled
  code, and a test kept failing on correct source. If results don't match the
  source, `touch` the file (or delete the cache directory) and rerun.
- `make test` muffles compiler warnings. Use the compile command above to see them.
- The front end (synth, music, font, render) has no tests. Before refactoring it,
  save a baseline and compare after: dump `render-score` of `*menu-theme*`,
  `*game-theme*` and each entry of `*sound-scores*`, and take screenshots of each
  screen. Mask float traps around this the way `main` does
  (`sb-int:with-float-traps-masked`). Keep the script in the scratchpad.
- When adding a scenario that passes immediately, check that it can fail: break
  the code it guards, confirm the scenario fails, then restore (and `touch`).

## Architecture notes

- `block-game/core` (package, pieces, board, game, scores, screens) must stay
  SDL-free, because the tests load only that system. Drawing goes in
  `render.lisp` (`draw-screen` methods). Sounds are queued as keywords by
  `play-sound` and played by `main.lisp`.
- The game runs on game time: `game-advance` takes milliseconds. Auto-repeat,
  soft drop and gravity all live in `game.lisp`. The main loop caps each step at
  100 ms.
- The board is a vector of 20 rows of 10 cells, row 0 at the top. Use `board-cell`
  (setf-able) to access cells. The I piece's box spawns at
  row -1. That is how "I must fall one row before standing upright" works.
- The piece in play (`active`) is an immutable value. To move it, build candidate
  positions with `shifted` and pass them to `try-place`, which keeps the first
  one that fits. Wall kicks and the spawn scan both use `zigzag` offsets.
  `active-cells` gives the piece's board cells; collision, locking, the test board
  strings and drawing all go through it.
- Sideways auto-repeat: `game-held` is a stack of held directions (-1/+1), newest
  first. The top one repeats.
- Options are rows in `*options*` (label, app slot, number of values; 2 values
  means an on/off switch). To add one, add the app slot and a row. The main menu
  is `*main-menu*` (label . function).
- In the synth every note is `(from-freq to-freq beats)`. A plain note has equal
  frequencies, and a rest has NIL.
- Tests drive the APP (the screen state machine), not the game directly.
  Step definitions are in `tests/steps.lisp`, the parser and runner in
  `tests/gherkin.lisp`. Step patterns support `{int} {word} {string} {text}`.
  An ambiguous match is an error.
- Writing scenarios:
  - Expected boards show the current piece as `@`. Include the next piece's
    spawn rows when checking from the top.
  - Gravity at level N isn't 800 ms. Use "the piece falls one row" instead of a
    fixed time.
- `scores.txt` is next to the executable in built mode (`*built*`), otherwise in
  the project root.
