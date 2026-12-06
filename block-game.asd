;;;; Block Game system definitions.
;;;;
;;;; block-game/core   game rules, high scores and the screen state machine (no SDL)
;;;; block-game        the full game: core + SDL front end, rendering and audio
;;;; block-game/tests  Gherkin runner and step definitions (depends on core only)

(defsystem "block-game/core"
  :description "Block Game rules and screens, independent of SDL."
  :pathname "src/"
  :serial t
  :components ((:file "package")
               (:file "pieces")
               (:file "board")
               (:file "game")
               (:file "scores")
               (:file "screens")))

(defsystem "block-game"
  :description "Block Game, an original falling-block puzzle game."
  :depends-on ("block-game/core")
  :pathname "src/"
  :serial t
  :components ((:file "sdl")
               (:file "font")
               (:file "render")
               (:file "synth")
               (:file "music")
               (:file "main")))

(defsystem "block-game/tests"
  :description "Gherkin feature tests for Block Game."
  :depends-on ("block-game/core")
  :pathname "tests/"
  :serial t
  :components ((:file "gherkin")
               (:file "steps")))
