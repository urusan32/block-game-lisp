SBCL ?= sbcl

.PHONY: run build test clean

run:
	$(SBCL) --script run.lisp

build: block-game

block-game: block-game.asd build.lisp $(wildcard src/*.lisp)
	$(SBCL) --noinform --non-interactive --load build.lisp

test:
	$(SBCL) --script tests/run.lisp

clean:
	rm -f block-game
