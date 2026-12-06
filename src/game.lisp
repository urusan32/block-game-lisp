(in-package #:block-game)

;;; The game rules. Everything here runs on game time: GAME-ADVANCE moves the
;;; clock forward by a number of milliseconds and GAME-INPUT applies a key
;;; press or release. Nothing here touches SDL, so the rules are deterministic
;;; and the Gherkin tests can drive them directly.
;;;
;;; The game does not play sounds. It records events (:move, :rotate, :lock,
;;; (:clear n), :level-up, :game-over) which the front end drains each frame.

(defparameter *gravity-table*
  #(800 720 630 550 470 380 300 220 130 100 80 80 80 70 70 70)
  "Gravity interval in ms for levels 0-15. Level 16 and above use 50 ms.")

(defconstant +fastest-gravity+ 50)
(defconstant +soft-drop-interval+ 50)
(defconstant +auto-repeat-delay+ 170)
(defconstant +auto-repeat-interval+ 50)

(defparameter *line-clear-points* #(0 100 300 500 800))
(defparameter *kick-offsets* '(0 -1 1 -2 2))

(defun gravity-interval (level)
  (if (< level (length *gravity-table*))
      (aref *gravity-table* level)
      +fastest-gravity+))

(defstruct (active (:constructor make-active (type rot row col)))
  "The piece in play: its name, rotation and the board position of its box."
  type rot row col)

(defstruct (game (:constructor %make-game))
  (board (make-board))
  bag
  next                     ; name of the next piece
  piece                    ; the ACTIVE piece, or NIL once the game is over
  (score 0)
  (lines 0)
  (start-level 0)
  (gravity-ms 0)           ; ms since the last gravity tick
  (soft-drop-p nil)
  ;; Sideways auto-repeat
  (left-p nil)
  (right-p nil)
  (repeat-dir nil)         ; :left, :right or NIL
  (repeat-ms 0)            ; ms the current direction has been held
  (repeat-next 0)          ; ms at which the next repeat happens
  (over-p nil)
  (events '()))

(defun emit (game event)
  (push event (game-events game)))

(defun game-drain-events (game)
  "Return the events since the last drain, oldest first, and clear them."
  (prog1 (nreverse (game-events game))
    (setf (game-events game) '())))

(defun game-level (game)
  (+ (game-start-level game) (floor (game-lines game) 10)))

(defun game-current-interval (game)
  (let ((normal (gravity-interval (game-level game))))
    (if (game-soft-drop-p game)
        (min normal +soft-drop-interval+)
        normal)))

(defun make-game (&key (start-level 0) (bag (make-bag)))
  "Start a new game. The first piece spawns immediately."
  (let ((game (%make-game :start-level start-level :bag bag)))
    (setf (game-next game) (bag-pop bag))
    (spawn-next game)
    game))

;;; Spawning

(defun spawn-offsets ()
  "Column offsets to try when spawning: 0, -1, +1, -2, +2, ..."
  (cons 0 (loop for k from 1 to +cols+ nconc (list (- k) k))))

(defun spawn-piece (game name)
  "Put piece NAME in play at its start position, or at the nearest free column
in the same rows. If nothing fits, the game is over. Returns true on success."
  (let* ((def (piece-def name))
         (row (piece-def-spawn-row def))
         (col (piece-def-spawn-col def)))
    (dolist (offset (spawn-offsets))
      (when (fits-p (game-board game) name 0 row (+ col offset))
        (setf (game-piece game) (make-active name 0 row (+ col offset))
              (game-gravity-ms game) 0)
        (return-from spawn-piece t)))
    (setf (game-piece game) nil
          (game-over-p game) t)
    (emit game :game-over)
    nil))

(defun spawn-next (game)
  (let ((name (game-next game)))
    (setf (game-next game) (bag-pop (game-bag game)))
    (spawn-piece game name)))

(defun set-current-piece (game name)
  "Replace the piece in play with NAME at its start position (used by tests)."
  (setf (game-over-p game) nil)
  (spawn-piece game name))

;;; Moving

(defun piece-fits-at-p (game rot row col)
  (fits-p (game-board game) (active-type (game-piece game)) rot row col))

(defun try-move (game drow dcol)
  "Move the piece by (DROW, DCOL) if it fits. Returns true if it moved."
  (let ((p (game-piece game)))
    (when (and p (piece-fits-at-p game (active-rot p)
                                  (+ (active-row p) drow) (+ (active-col p) dcol)))
      (incf (active-row p) drow)
      (incf (active-col p) dcol)
      t)))

(defun try-sideways (game dcol)
  (when (try-move game 0 dcol)
    (emit game :move)))

(defun try-rotate (game direction)
  "Rotate by DIRECTION (+1 clockwise, -1 counter-clockwise), trying the kick
offsets in order. Does nothing if no offset fits."
  (let* ((p (game-piece game))
         (rot (mod (+ (active-rot p) direction) 4)))
    (dolist (dx *kick-offsets*)
      (when (piece-fits-at-p game rot (active-row p) (+ (active-col p) dx))
        (setf (active-rot p) rot)
        (incf (active-col p) dx)
        (emit game :rotate)
        (return t)))))

;;; Locking and scoring

(defun lock-piece (game)
  (let ((p (game-piece game))
        (old-level (game-level game)))
    (place-piece (game-board game) (active-type p) (active-rot p)
                 (active-row p) (active-col p))
    (emit game :lock)
    (let ((cleared (clear-full-rows (game-board game))))
      (when (plusp cleared)
        (incf (game-score game) (* (aref *line-clear-points* cleared) (1+ old-level)))
        (incf (game-lines game) cleared)
        (emit game (list :clear cleared))
        (when (> (game-level game) old-level)
          (emit game :level-up))))
    (spawn-next game)))

(defun gravity-tick (game)
  (if (try-move game 1 0)
      (when (game-soft-drop-p game)
        (incf (game-score game)))
      (lock-piece game)))

(defun hard-drop (game)
  (let ((rows (loop while (try-move game 1 0) count t)))
    (incf (game-score game) (* 2 rows))
    (lock-piece game)))

;;; Input

(defun direction-dx (dir)
  (ecase dir (:left -1) (:right 1)))

(defun start-repeat (game dir)
  (setf (game-repeat-dir game) dir
        (game-repeat-ms game) 0
        (game-repeat-next game) +auto-repeat-delay+))

(defun press-sideways (game dir)
  (try-sideways game (direction-dx dir))
  (start-repeat game dir))

(defun release-sideways (game dir)
  "On release, if the other direction is still held, it takes over repeating."
  (when (eq (game-repeat-dir game) dir)
    (let ((other (if (eq dir :left) :right :left)))
      (if (if (eq other :left) (game-left-p game) (game-right-p game))
          (start-repeat game other)
          (setf (game-repeat-dir game) nil)))))

(defun game-input (game action pressed-p)
  "Apply ACTION (:left :right :soft-drop :hard-drop :rotate-cw :rotate-ccw),
pressed or released."
  (unless (or (game-over-p game) (null (game-piece game)))
    (ecase action
      (:left
       (setf (game-left-p game) pressed-p)
       (if pressed-p (press-sideways game :left) (release-sideways game :left)))
      (:right
       (setf (game-right-p game) pressed-p)
       (if pressed-p (press-sideways game :right) (release-sideways game :right)))
      (:soft-drop
       (setf (game-soft-drop-p game) pressed-p))
      (:hard-drop
       (when pressed-p (hard-drop game)))
      (:rotate-cw
       (when pressed-p (try-rotate game 1)))
      (:rotate-ccw
       (when pressed-p (try-rotate game -1))))))

(defun game-release-all (game)
  "Forget all held keys (used when pausing)."
  (setf (game-left-p game) nil
        (game-right-p game) nil
        (game-soft-drop-p game) nil
        (game-repeat-dir game) nil))

;;; Time

(defun game-advance (game ms)
  "Advance the game clock by MS milliseconds, processing auto-repeat and
gravity ticks in time order. At the same instant, a sideways repeat happens
before a gravity tick."
  (loop while (and (plusp ms) (not (game-over-p game)))
        do (let* ((interval (game-current-interval game))
                  (to-gravity (max 0 (- interval (game-gravity-ms game))))
                  (dir (game-repeat-dir game))
                  (to-repeat (if dir
                                 (max 0 (- (game-repeat-next game) (game-repeat-ms game)))
                                 most-positive-fixnum))
                  (step (min ms to-gravity to-repeat)))
             (incf (game-gravity-ms game) step)
             (when dir (incf (game-repeat-ms game) step))
             (decf ms step)
             (when (and dir (>= (game-repeat-ms game) (game-repeat-next game)))
               (try-sideways game (direction-dx dir))
               (incf (game-repeat-next game) +auto-repeat-interval+))
             (when (>= (game-gravity-ms game) interval)
               (setf (game-gravity-ms game) 0)
               (gravity-tick game)))))

;;; Inspection

(defun game-board-strings (game)
  "The board as a list of row strings: '.' empty, '#' locked, '@' current piece."
  (let ((rows (loop for r below +rows+
                    collect (let ((s (make-string +cols+)))
                              (dotimes (c +cols+ s)
                                (setf (char s c)
                                      (if (board-cell (game-board game) r c) #\# #\.))))))
        (p (game-piece game)))
    (when p
      (loop for (r . c) in (piece-cells (active-type p) (active-rot p))
            for row = (+ r (active-row p))
            when (< -1 row +rows+)
              do (setf (char (nth row rows) (+ c (active-col p))) #\@)))
    rows))
