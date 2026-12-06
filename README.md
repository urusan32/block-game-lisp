# Block Game

An original falling-block puzzle game written in Common Lisp. Graphics, text,
music and sound effects are all generated in code. There are no image, font or
audio files.

The full game rules are in [design.txt](design.txt).

## Requirements

- **SBCL** (Steel Bank Common Lisp) 2.2 or newer
- **SDL2**, the shared library (`libSDL2-2.0.so.0`)
- **make**

No Lisp libraries need to be downloaded. The game only uses what ships with
SBCL (ASDF, UIOP and SBCL's built-in way of calling C libraries).

### Installing on Debian, Ubuntu or Linux Mint

```
sudo apt install sbcl libsdl2-2.0-0 make
```

Most desktop systems already have SDL2 installed.

### Other Linux distributions

- Fedora: `sudo dnf install sbcl SDL2 make`
- Arch: `sudo pacman -S sbcl sdl2 make`

## Running

From the project directory:

```
make run
```

The first run compiles the source, which takes a few seconds. Compiled files
are cached in `~/.cache/common-lisp/`, so later runs start faster.

## Building a standalone executable

```
make build
./block-game
```

This writes a single executable, `block-game`, of about 45 MB because it
contains the whole Lisp runtime. It only needs the SDL2 library at run time,
not SBCL. Copy it anywhere you like; high scores are saved in `scores.txt`
next to it.

`make clean` removes the executable.

## Testing

```
make test
```

This runs the Gherkin scenarios in `features/*.feature`. They test the game
rules, high scores and menus without opening a window. The command prints
each scenario's result and exits with a non-zero status if any fail.

## Controls

| Key                 | Action                          |
|---------------------|---------------------------------|
| Left / Right        | Move (hold to repeat)           |
| Down                | Soft drop (hold)                |
| Space               | Hard drop                       |
| Z                   | Rotate counter-clockwise        |
| X or Up             | Rotate clockwise                |
| Esc or P            | Pause / resume                  |
| Q (while paused)    | Quit to the main menu           |
| Up / Down, Enter    | Choose and select in menus      |
| Esc (in menus)      | Go back                         |

## High scores

The top 10 scores are saved in `scores.txt`, one per line as
`INITIALS SCORE LEVEL`. When run with `make run`, the file is in the project
directory. The built executable keeps it next to itself. The file is listed in
`.gitignore`.

## Developing at the REPL

Start SBCL in the project directory, then:

```lisp
(require :asdf)
(asdf:load-asd (truename "block-game.asd"))
(asdf:load-system "block-game")
(block-game::start-in-thread)
```

The game runs in a background thread. Functions and methods you redefine at
the REPL take effect in the running game immediately.

## Project layout

```
block-game.asd      system definitions: block-game/core, block-game, block-game/tests
Makefile            run / build / test / clean
run.lisp            entry point for make run
build.lisp          entry point for make build
src/                the game (see design.txt for what each file does)
features/           Gherkin scenarios
tests/              the Gherkin parser and runner, and the step definitions
design.txt          game rules and technical design
```

## Troubleshooting

- **An error mentioning `libSDL2` when starting:** the SDL2 library isn't
  installed. Install the SDL2 package listed above.
- **No sound:** the game runs silently if no audio device can be opened.
  Check that sound works in other programs. Music and sound effects can also
  be switched off in Options.
