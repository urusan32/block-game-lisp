(in-package #:block-game)

;;; The game rules. Everything here runs on game time: GAME-ADVANCE moves the
;;; clock forward by a number of milliseconds and GAME-INPUT applies a key
;;; press or release. Nothing here touches SDL, so the rules are deterministic
;;; and the Gherkin tests can drive them directly.
;;;
;;; The game does not play sounds. It records events (:move, :rotate, :lock,
;;; (:clear n), :level-up, :game-over) which the front end drains each frame.

(defparameter *gravity-table*
  #(800 720 630 550 470 380 300 220 130 100 80 80 80 70 70 70 50)
  "Gravity interval in ms by level. Levels past the end use the last entry.")

(defconstant +soft-drop-interval+ 50)
(defconstant +auto-repeat-delay+ 170)
(defconstant +auto-repeat-interval+ 50)

(defparameter *line-clear-points* #(0 100 300 500 800))

(defun zigzag (n)
  "The first N integers in the order 0, -1, 1, -2, 2, ..."
  (loop for i below n collect (if (oddp i) (- (ceiling i 2)) (floor i 2))))

(defparameter *kick-offsets* (zigzag 5)
  "Column offsets tried when rotating: 0, -1, +1, -2, +2.")

(defun gravity-interval (level)
  (aref *gravity-table* (min level (1- (length *gravity-table*)))))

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
  ;; Sideways auto-repeat. The most recently pressed direction still held
  ;; is the one that repeats.
  (held '())               ; held column directions (-1 or 1), newest first
  (repeat-due 0)           ; ms until that direction next repeats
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

;;; Placing pieces. A piece in play is an immutable ACTIVE value. Every way of
;;; moving it (shifting, rotating with kicks, spawning) offers a list of
;;; candidate positions and keeps the first one that fits.

(defun shifted (p &key (dr 0) (dc 0) (drot 0))
  "P moved by (DR, DC) and turned DROT quarter turns clockwise."
  (make-active (active-type p) (mod (+ (active-rot p) drot) 4)
               (+ (active-row p) dr) (+ (active-col p) dc)))

(defun active-cells (p)
  "The board (row . col) positions covered by piece P."
  (loop for (r . c) in (piece-cells (active-type p) (active-rot p))
        collect (cons (+ r (active-row p)) (+ c (active-col p)))))

(defun visible-piece-cells (game)
  "The board positions of the piece in play that are on the board (an I piece
can start partly above it)."
  (let ((p (game-piece game)))
    (and p (remove-if #'minusp (active-cells p) :key #'car))))

(defun try-place (game candidates)
  "Put the first of CANDIDATES that fits the board in play. Returns it, or NIL."
  (let ((p (find-if (lambda (p) (cells-free-p (game-board game) (active-cells p)))
                    candidates)))
    (when p
      (setf (game-piece game) p))))

;;; Spawning

(defun spawn-piece (game name)
  "Put piece NAME in play at its start position, or at the nearest free column
in the same rows. If nothing fits, the game is over. Returns true on success."
  (let* ((def (piece-def name))
         (start (make-active name 0 (piece-def-spawn-row def) (piece-def-spawn-col def))))
    (cond ((try-place game (loop for dc in (zigzag (1+ (* 2 +cols+)))
                                 collect (shifted start :dc dc)))
           (setf (game-gravity-ms game) 0)
           t)
          (t
           (setf (game-piece game) nil
                 (game-over-p game) t)
           (emit game :game-over)
           nil))))

(defun spawn-next (game)
  (let ((name (game-next game)))
    (setf (game-next game) (bag-pop (game-bag game)))
    (spawn-piece game name)))

(defun set-current-piece (game name)
  "Replace the piece in play with NAME at its start position (used by tests)."
  (setf (game-over-p game) nil)
  (spawn-piece game name))

;;; Moving

(defun try-move (game &key (dr 0) (dc 0))
  "Move the piece by (DR, DC) if it fits. Returns true if it moved."
  (let ((p (game-piece game)))
    (and p (try-place game (list (shifted p :dr dr :dc dc))))))

(defun try-sideways (game dc)
  (when (try-move game :dc dc)
    (emit game :move)))

(defun try-rotate (game direction)
  "Rotate by DIRECTION (+1 clockwise, -1 counter-clockwise), trying the kick
offsets in order. Does nothing if no offset fits."
  (let ((p (game-piece game)))
    (when (try-place game (loop for dc in *kick-offsets*
                                collect (shifted p :dc dc :drot direction)))
      (emit game :rotate))))

;;; Locking and scoring

(defun lock-piece (game)
  (let ((p (game-piece game))
        (old-level (game-level game)))
    (fill-cells (game-board game) (active-cells p) (active-type p))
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
  (if (try-move game :dr 1)
      (when (game-soft-drop-p game)
        (incf (game-score game)))
      (lock-piece game)))

(defun hard-drop (game)
  (let ((rows (loop while (try-move game :dr 1) count t)))
    (incf (game-score game) (* 2 rows))
    (lock-piece game)))

;;; Input

(defun press-sideways (game dc)
  (setf (game-held game) (cons dc (remove dc (game-held game)))
        (game-repeat-due game) +auto-repeat-delay+)
  (try-sideways game dc))

(defun release-sideways (game dc)
  "If the repeating direction is released and the other is still held, the
other one starts repeating."
  (let ((top (first (game-held game))))
    (setf (game-held game) (remove dc (game-held game)))
    (unless (eql top (first (game-held game)))
      (setf (game-repeat-due game) +auto-repeat-delay+))))

(defun game-input (game action pressed-p)
  "Apply ACTION (:left :right :soft-drop :hard-drop :rotate-cw :rotate-ccw),
pressed or released."
  (unless (or (game-over-p game) (null (game-piece game)))
    (ecase action
      ((:left :right)
       (let ((dc (if (eq action :left) -1 1)))
         (if pressed-p (press-sideways game dc) (release-sideways game dc))))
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
  (setf (game-held game) '()
        (game-soft-drop-p game) nil))

;;; Time

(defun game-advance (game ms)
  "Advance the game clock by MS milliseconds, processing auto-repeat and
gravity ticks in time order. At the same instant, a sideways repeat happens
before a gravity tick."
  (loop while (and (plusp ms) (not (game-over-p game)))
        do (let* ((interval (game-current-interval game))
                  (to-gravity (max 0 (- interval (game-gravity-ms game))))
                  (dc (first (game-held game)))
                  (to-repeat (if dc (game-repeat-due game) most-positive-fixnum))
                  (step (min ms to-gravity to-repeat)))
             (incf (game-gravity-ms game) step)
             (decf ms step)
             (when dc
               (decf (game-repeat-due game) step)
               (when (<= (game-repeat-due game) 0)
                 (try-sideways game dc)
                 (incf (game-repeat-due game) +auto-repeat-interval+)))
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
                                      (if (board-cell (game-board game) r c) #\# #\.)))))))
    (loop for (r . c) in (visible-piece-cells game)
          do (setf (char (nth r rows) c) #\@))
    rows))
