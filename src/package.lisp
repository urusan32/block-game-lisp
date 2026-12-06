(defpackage #:block-game
  (:use #:cl)
  ;; The API the tests use, plus MAIN.
  (:export
   #:+rows+ #:+cols+ #:board-cell #:piece-names #:make-bag #:bag-pop
   #:game-board #:game-piece #:game-next #:game-score #:game-lines #:game-level
   #:game-over-p #:active-type #:game-current-interval #:game-board-strings
   #:set-current-piece
   #:score-entry #:make-score-entry #:score-entry-initials #:score-entry-score
   #:score-entry-level #:load-scores
   #:make-app #:app-key #:app-update #:app-theme #:app-screen #:app-game #:app-scores
   #:app-highlight #:app-initials #:app-menu-index #:app-option-index #:app-qualifies-p
   #:app-music-p #:app-volume #:app-start-level #:app-quit-p #:app-drain-sounds
   #:app-bag-factory #:start-game #:main-menu-items #:option-items #:option-value-string
   #:main))
