;;;; Step definitions for the Block Game features.
;;;;
;;;; Scenarios drive the game through the APP (the screen state machine), just
;;;; like the real front end, but without SDL: keys are delivered with APP-KEY
;;;; and time passes with APP-UPDATE.

(defpackage #:block-game-tests
  (:use #:cl #:gherkin #:block-game)
  (:export #:run))

(in-package #:block-game-tests)

(defvar *app* nil)
(defvar *scores-file* nil)
(defvar *sounds* '() "Every sound requested during the scenario, oldest first.")

(defun temp-scores-path ()
  (merge-pathnames (format nil "block-game-test-~36R.txt" (random (expt 36 8) (make-random-state t)))
                   (uiop:temporary-directory)))

(setf *before-scenario*
      (lambda ()
        (setf *scores-file* (temp-scores-path)
              *sounds* '()
              *app* (make-app :scores-path *scores-file*)))
      *after-scenario*
      (lambda ()
        (when (probe-file *scores-file*)
          (delete-file *scores-file*))))

;;; Helpers

(defun game ()
  (or (app-game *app*) (fail "No game is in progress")))

(defun collect-sounds ()
  (setf *sounds* (append *sounds* (app-drain-sounds *app*))))

(defun key-named (name)
  (let ((n (string-downcase name)))
    (cond ((string= n "left") :left)
          ((string= n "right") :right)
          ((string= n "up") :up)
          ((string= n "down") :down)
          ((string= n "space") :space)
          ((string= n "enter") :enter)
          ((or (string= n "esc") (string= n "escape")) :escape)
          ((string= n "backspace") :backspace)
          ((= (length n) 1) (char-upcase (char n 0)))
          (t (fail "Unknown key ~S" name)))))

(defun press (name)
  (let ((key (key-named name)))
    (app-key *app* key t)
    (app-key *app* key nil)
    (collect-sounds)))

(defun piece-named (name)
  (let ((kw (intern (string-upcase name) :keyword)))
    (unless (member kw (piece-names)) (fail "Unknown piece ~S" name))
    kw))

(defun parse-piece-list (text)
  "\"T, O, I\" -> (:t :o :i)"
  (mapcar #'piece-named
          (remove "" (mapcar (lambda (s) (string-trim " " s))
                             (uiop:split-string text :separator ","))
                  :test #'string=)))

(defun doc-lines (doc)
  (remove "" (mapcar (lambda (s) (string-trim " " s))
                     (uiop:split-string doc :separator '(#\Newline)))
          :test #'string=))

(defun check-row-strings (rows)
  (dolist (r rows)
    (unless (= (length r) +cols+)
      (fail "Board rows must be ~D characters wide: ~S" +cols+ r))))

(defun set-board-rows (rows first-row)
  "Fill the board from ROWS ('.' empty, anything else filled) starting at FIRST-ROW.
Rows not given are emptied. The current piece is left where it is, so a
scenario can fill cells under it and then spawn a new piece."
  (check-row-strings rows)
  (let ((board (block-game::game-board (game))))
    (dotimes (r +rows+)
      (dotimes (c +cols+)
        (setf (board-cell board r c) nil)))
    (loop for line in rows
          for r from first-row
          do (loop for ch across line
                   for c from 0
                   unless (char= ch #\.)
                     do (setf (board-cell board r c) :o)))))

(defun compare-rows (expected actual what)
  (unless (equal expected actual)
    (fail "~A differs.~%      expected:~{~%        ~A~}~%      actual:~{~%        ~A~}"
          what expected actual)))

(defun screen-named (name)
  (intern (string-upcase name) :keyword))

(defun score-rows ()
  (mapcar (lambda (e) (list (score-entry-initials e)
                            (princ-to-string (score-entry-score e))
                            (princ-to-string (score-entry-level e))))
          (app-scores *app*)))

;;; Setting up a game

(defun start-with (sequence &key (level 0))
  (setf (app-start-level *app*) level
        (app-bag-factory *app*) (lambda () (make-bag :sequence sequence)))
  (start-game *app*)
  (collect-sounds))

(defstep "a new game with the pieces {text}" (pieces)
  (start-with (parse-piece-list pieces)))

(defstep "a new game starting at level {int} with the pieces {text}" (level pieces)
  (start-with (parse-piece-list pieces) :level level))

(defstep "the board is:" (doc)
  (let ((rows (doc-lines doc)))
    (set-board-rows rows (- +rows+ (length rows)))))

(defstep "the top of the board is:" (doc)
  (set-board-rows (doc-lines doc) 0))

(defstep "the bottom {int} rows are filled except column {int}" (n col)
  (let ((row (make-string +cols+ :initial-element #\#)))
    (setf (char row col) #\.)
    (set-board-rows (make-list n :initial-element row) (- +rows+ n))))

(defstep "{int} lines have already been cleared" (n)
  (setf (block-game::game-lines (game)) n))

(defstep "a random bag with seed {int}" (seed)
  (setf (app-bag-factory *app*) (lambda () (make-bag :seed seed))))

;;; Actions

(defstep "the player presses {word}" (key)
  (press key))

(defstep "the player presses {word} {int} times" (key n)
  (dotimes (i n) (press key)))

(defstep "the player holds {word}" (key)
  (app-key *app* (key-named key) t)
  (collect-sounds))

(defstep "the player releases {word}" (key)
  (app-key *app* (key-named key) nil)
  (collect-sounds))

(defstep "the player types {word}" (letters)
  (loop for ch across letters do (press (string ch))))

(defun pass-time (ms)
  (app-update *app* ms)
  (collect-sounds))

(defstep "{int} ms pass" (ms) (pass-time ms))
(defstep "{int} ms passes" (ms) (pass-time ms))

(defstep "the piece falls one row" ()
  (pass-time (game-current-interval (game))))

(defstep "a new {word} piece spawns" (piece)
  (set-current-piece (game) (piece-named piece))
  (app-update *app* 0)
  (collect-sounds))

(defstep "the game ends with a score of {int} at level {int}" (score level)
  (let ((g (game)))
    (setf (block-game::game-score g) score
          (block-game::game-start-level g) level)
    ;; Fill the top rows so the next piece can't spawn, then hard drop.
    (set-board-rows (make-list 2 :initial-element "#.#.#.#.#.") 0)
    (setf (block-game::game-piece g) nil)
    (block-game::spawn-next g)
    (app-update *app* 0)
    (collect-sounds)
    (check (game-over-p g) "The game should have ended")))

;;; Checks: pieces and board

(defstep "the top of the board should be:" (doc)
  (let ((expected (doc-lines doc)))
    (compare-rows expected (subseq (game-board-strings (game)) 0 (length expected))
                  "Top of the board")))

(defstep "the bottom of the board should be:" (doc)
  (let ((expected (doc-lines doc))
        (rows (game-board-strings (game))))
    (compare-rows expected (subseq rows (- +rows+ (length expected)))
                  "Bottom of the board")))

(defstep "the board should be empty" ()
  (compare-rows (make-list +rows+ :initial-element "..........")
                (let ((g (game)))
                  (loop for r below +rows+
                        collect (coerce (loop for c below +cols+
                                              collect (if (board-cell (game-board g) r c) #\# #\.))
                                        'string)))
                "Board"))

(defstep "the current piece should be {word}" (piece)
  (check-equal (active-type (game-piece (game))) (piece-named piece) "Current piece"))

(defstep "the next piece should be {word}" (piece)
  (check-equal (game-next (game)) (piece-named piece) "Next piece"))

(defstep "each group of 7 among the first {int} pieces contains every shape once" (n)
  (let ((bag (funcall (app-bag-factory *app*))))
    (loop repeat (ceiling n 7)
          for group = (loop repeat 7 collect (bag-pop bag))
          do (check-equal (sort (mapcar #'symbol-name group) #'string<)
                          (sort (mapcar #'symbol-name (piece-names)) #'string<)
                          "Shapes in a group of 7"))))

(defstep "two bags with seeds {int} and {int} give different orders" (a b)
  (flet ((first-pieces (seed)
           (let ((bag (make-bag :seed seed)))
             (loop repeat 21 collect (bag-pop bag)))))
    (check (not (equal (first-pieces a) (first-pieces b)))
           "Bags with different seeds gave the same order")))

;;; Checks: numbers

(defstep "the score should be {int}" (n)
  (check-equal (game-score (game)) n "Score"))

(defstep "the level should be {int}" (n)
  (check-equal (game-level (game)) n "Level"))

(defstep "the lines cleared should be {int}" (n)
  (check-equal (game-lines (game)) n "Lines cleared"))

(defstep "the gravity interval should be {int} ms" (n)
  (check-equal (game-current-interval (game)) n "Gravity interval"))

(defstep "the game should be over" ()
  (check (game-over-p (game)) "The game is not over"))

(defstep "the game should not be over" ()
  (check (not (game-over-p (game))) "The game is over"))

;;; Checks: sounds

(defstep "the {word} sound should have played" (name)
  (check (member (screen-named name) *sounds*)
         "The ~A sound did not play (sounds: ~S)" name *sounds*))

(defstep "the {word} sound should not have played" (name)
  (check (not (member (screen-named name) *sounds*))
         "The ~A sound played (sounds: ~S)" name *sounds*))

(defstep "no sounds have played yet" ()
  (setf *sounds* '()))

;;; Screens and options

(defstep "the screen should be {word}" (name)
  (check-equal (app-screen *app*) (screen-named name) "Screen"))

(defstep "the menu selection should be {string}" (item)
  (check-equal (nth (app-menu-index *app*) (main-menu-items)) item "Menu selection"))

(defstep "the selected option should be {string}" (item)
  (check-equal (nth (app-option-index *app*) (option-items)) item "Selected option"))

(defstep "the option {string} should be {string}" (item value)
  (let ((index (position item (option-items) :test #'string=)))
    (check index "No option named ~S" item)
    (check-equal (option-value-string *app* index) value item)))

(defstep "the {word} theme should be playing" (name)
  (check-equal (app-theme *app*) (screen-named name) "Music theme"))

(defstep "no music should be playing" ()
  (check-equal (app-theme *app*) nil "Music theme"))

(defstep "the game should quit" ()
  (check (app-quit-p *app*) "The game did not quit"))

;;; High scores

(defstep "the scores file contains:" (doc)
  (with-open-file (out *scores-file* :direction :output :if-exists :supersede)
    (write-string doc out)
    (terpri out)))

(defstep "there is no scores file" ()
  (when (probe-file *scores-file*) (delete-file *scores-file*)))

(defstep "the high scores are loaded" ()
  (setf (app-scores *app*) (load-scores *scores-file*)))

(defstep "the high score list is:" (table)
  (setf (app-scores *app*)
        (mapcar (lambda (row)
                  (destructuring-bind (initials score level) row
                    (make-score-entry initials (parse-integer score) (parse-integer level))))
                (rest table))))

(defstep "the high score list has 10 scores of {int}" (score)
  (setf (app-scores *app*)
        (loop repeat 10 collect (make-score-entry "AAA" score 1))))

(defstep "the high score list should be:" (table)
  (check-equal (score-rows) (rest table) "High score list"))

(defstep "the high score list should be empty" ()
  (check-equal (score-rows) '() "High score list"))

(defstep "the high score list should have {int} entries" (n)
  (check-equal (length (app-scores *app*)) n "Number of high scores"))

(defstep "the scores file should contain:" (doc)
  (let ((actual (with-open-file (in *scores-file* :if-does-not-exist nil)
                  (if in
                      (loop for line = (read-line in nil) while line collect line)
                      (fail "There is no scores file")))))
    (compare-rows (doc-lines doc) actual "Scores file")))

(defstep "entry {int} should be highlighted" (n)
  (check-equal (app-highlight *app*) (1- n) "Highlighted entry"))

(defstep "no entry should be highlighted" ()
  (check-equal (app-highlight *app*) nil "Highlighted entry"))

(defstep "the initials should be {string}" (s)
  (check-equal (app-initials *app*) s "Initials"))

(defstep "the player should be asked for initials" ()
  (check (app-qualifies-p *app*) "The score did not qualify for the high score list"))

(defstep "the player should not be asked for initials" ()
  (check (not (app-qualifies-p *app*)) "The score qualified for the high score list"))

;;; Entry point

(defun run (root)
  "Run every feature file under ROOT/features/. Returns true if all pass."
  (run-features (sort (directory (merge-pathnames "features/*.feature" root))
                      #'string< :key #'namestring)))
