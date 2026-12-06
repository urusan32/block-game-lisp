(in-package #:block-game)

;;; The screen state machine. The APP holds everything outside a single game:
;;; the current screen, menu selections, options and high scores. Keys arrive
;;; as keywords (:up :down :left :right :enter :escape :backspace :space) or
;;; upper-case characters for letters. Nothing here draws or plays audio:
;;; drawing is done by render.lisp, and sounds are queued as keywords for the
;;; front end to play. That keeps every screen testable without SDL.

(defparameter *main-menu*
  '(("Start" . start-game)
    ("High Scores" . show-high-scores)
    ("Options" . open-options)
    ("Exit" . quit-app))
  "Main menu items and the function each one calls with the app.")

(defparameter *options*
  '(("Music" app-music-p 2)
    ("Music volume" app-volume 11)
    ("Sound effects" app-sfx-p 2)
    ("Starting level" app-start-level 10))
  "Each option: its label, the app slot holding it, and how many values it has.
An option with 2 values is a switch (NIL or T); the others count from 0.")

(defun main-menu-items () (mapcar #'car *main-menu*))
(defun option-items () (mapcar #'first *options*))

(defstruct app
  (screen :main-menu)
  (menu-index 0)
  (option-index 0)
  (game nil)
  ;; Options (not saved)
  (music-p t)
  (volume 7)
  (sfx-p t)
  (start-level 0)
  ;; High scores
  (scores '())
  (scores-path nil)
  (highlight nil)          ; index of the newly entered score, or NIL
  (qualifies-p nil)        ; did the last game make the top 10?
  (initials "")
  ;; Output to the front end
  (sounds '())
  (quit-p nil)
  ;; Function returning a new piece bag; tests replace it to fix the order.
  (bag-factory #'make-bag))

(defun play-sound (app name)
  (when (app-sfx-p app)
    (push name (app-sounds app))))

(defun app-drain-sounds (app)
  (prog1 (nreverse (app-sounds app))
    (setf (app-sounds app) '())))

;;; Screen protocol, with DEFINE-SCREEN to declare a screen's behaviour in one place.

(defgeneric screen-key (screen app key)
  (:method (screen app key) (declare (ignore screen app key))))
(defgeneric screen-release (screen app key)
  (:method (screen app key) (declare (ignore screen app key))))
(defgeneric screen-update (screen app ms)
  (:method (screen app ms) (declare (ignore screen app ms))))
(defgeneric screen-theme (screen)
  (:documentation "The music theme for SCREEN: :menu, :game or NIL for silence.")
  (:method (screen) (declare (ignore screen)) :menu))

(defmacro define-screen (name &body clauses)
  "Define the behaviour of screen NAME. Clauses:
  (:theme THEME)
  (:on-key (APP KEY) BODY...)
  (:on-release (APP KEY) BODY...)
  (:on-update (APP MS) BODY...)"
  (let ((s (gensym "SCREEN")))
    `(progn
       ,@(loop for (kind . rest) in clauses
               collect
               (ecase kind
                 (:theme
                  `(defmethod screen-theme ((,s (eql ,name)))
                     ,(first rest)))
                 ((:on-key :on-release :on-update)
                  (destructuring-bind ((app arg) &body body) rest
                    `(defmethod ,(ecase kind
                                   (:on-key 'screen-key)
                                   (:on-release 'screen-release)
                                   (:on-update 'screen-update))
                         ((,s (eql ,name)) ,app ,arg)
                       (declare (ignorable ,app ,arg))
                       ,@body)))))
       ',name)))

(defun app-key (app key pressed-p)
  "Deliver a key press or release to the current screen."
  (if pressed-p
      (screen-key (app-screen app) app key)
      (screen-release (app-screen app) app key)))

(defun app-update (app ms)
  (screen-update (app-screen app) app ms))

(defun app-theme (app)
  (screen-theme (app-screen app)))

(defun go-to (app screen)
  (setf (app-screen app) screen))

(defun go-main-menu (app)
  (setf (app-game app) nil
        (app-highlight app) nil)
  (go-to app :main-menu))

(defun cycle-cursor (index key count)
  "Move a menu cursor up or down, wrapping around the COUNT items."
  (mod (+ index (ecase key (:up -1) (:down 1))) count))

;;; Main menu

(defun start-game (app)
  (setf (app-game app) (make-game :start-level (app-start-level app)
                                  :bag (funcall (app-bag-factory app))))
  (go-to app :playing))

(defun show-high-scores (app) (go-to app :high-scores))

(defun open-options (app)
  (setf (app-option-index app) 0)
  (go-to app :options))

(defun quit-app (app) (setf (app-quit-p app) t))

(define-screen :main-menu
  (:theme :menu)
  (:on-key (app key)
    (case key
      ((:up :down)
       (setf (app-menu-index app) (cycle-cursor (app-menu-index app) key (length *main-menu*)))
       (play-sound app :move))
      (:enter
       (play-sound app :rotate)
       (funcall (cdr (nth (app-menu-index app) *main-menu*)) app)))))

;;; Playing

(defun collect-game-events (app)
  "Turn the game's events into sounds, and switch to the game over screen when
the game ends."
  (let* ((game (app-game app))
         (events (game-drain-events game))
         (clear (find-if #'consp events)))
    (dolist (e events)
      (case (if (consp e) (car e) e)
        (:move (play-sound app :move))
        (:rotate (play-sound app :rotate))
        (:lock (unless clear (play-sound app :lock)))
        (:clear (play-sound app (if (= (second e) 4) :clear-four :clear)))
        (:level-up (play-sound app :level-up))
        (:game-over (play-sound app :game-over))))
    (when (game-over-p game)
      (setf (app-qualifies-p app) (score-qualifies-p (game-score game) (app-scores app))
            (app-initials app) "")
      (go-to app :game-over))))

(defparameter *game-keys*
  '((:left . :left) (:right . :right) (:down . :soft-drop) (:space . :hard-drop)
    (#\Z . :rotate-ccw) (#\X . :rotate-cw) (:up . :rotate-cw))
  "Keys used in play and the game actions they map to.")

(define-screen :playing
  (:theme :game)
  (:on-key (app key)
    (let ((game (app-game app))
          (action (cdr (assoc key *game-keys*))))
      (cond (action
             (game-input game action t)
             (collect-game-events app))
            ((member key '(:escape #\P))
             (game-release-all game)
             (go-to app :paused)))))
  (:on-release (app key)
    (let ((action (cdr (assoc key *game-keys*))))
      (when action
        (game-input (app-game app) action nil))))
  (:on-update (app ms)
    (game-advance (app-game app) ms)
    (collect-game-events app)))

;;; Paused

(define-screen :paused
  (:theme :game)
  (:on-key (app key)
    (case key
      ((:escape #\P) (go-to app :playing))
      (#\Q (go-main-menu app)))))

;;; Game over and initials entry

(defun submit-high-score (app)
  (let* ((game (app-game app))
         (entry (make-score-entry (app-initials app) (game-score game) (game-level game))))
    (multiple-value-bind (scores pos) (insert-score entry (app-scores app))
      (setf (app-scores app) scores
            (app-highlight app) pos)
      (when (app-scores-path app)
        (save-scores scores (app-scores-path app)))
      (setf (app-game app) nil)
      (go-to app :high-scores))))

(define-screen :game-over
  (:theme nil)
  (:on-key (app key)
    (if (app-qualifies-p app)
        (let ((initials (app-initials app)))
          (cond ((and (characterp key) (char<= #\A key #\Z) (< (length initials) 3))
                 (setf (app-initials app) (concatenate 'string initials (string key))))
                ((and (eq key :backspace) (plusp (length initials)))
                 (setf (app-initials app) (subseq initials 0 (1- (length initials)))))
                ((and (eq key :enter) (= (length initials) 3))
                 (submit-high-score app))))
        (when (member key '(:enter :escape))
          (go-main-menu app)))))

;;; High scores

(define-screen :high-scores
  (:theme :menu)
  (:on-key (app key)
    (when (member key '(:enter :escape))
      (go-main-menu app))))

;;; Options. A switch is the cyclic group of 2 values, so stepping it by +1
;;; or -1 with wrap-around toggles it. Numbers wrap with Enter but stop at
;;; their ends with Left and Right.

(defun option-value (app index)
  "The value of option INDEX as a number 0..size-1 (a switch is 0 or 1)."
  (let ((value (funcall (second (nth index *options*)) app)))
    (case value ((nil) 0) ((t) 1) (otherwise value))))

(defun option-value-string (app index)
  (destructuring-bind (label accessor size) (nth index *options*)
    (declare (ignore label))
    (let ((value (funcall accessor app)))
      (if (= size 2)
          (if value "on" "off")
          (princ-to-string value)))))

(defun change-option (app index delta &key wrap)
  "Step option INDEX by DELTA, wrapping around if WRAP is true or the option is
a switch, and otherwise stopping at its ends."
  (destructuring-bind (label accessor size) (nth index *options*)
    (declare (ignore label))
    (let* ((n (+ (option-value app index) delta))
           (new (if (or wrap (= size 2))
                    (mod n size)
                    (max 0 (min (1- size) n)))))
      (funcall (fdefinition (list 'setf accessor))
               (if (= size 2) (= new 1) new)
               app))))

(define-screen :options
  (:theme :menu)
  (:on-key (app key)
    (let ((index (app-option-index app)))
      (case key
        ((:up :down)
         (setf (app-option-index app) (cycle-cursor index key (length *options*)))
         (play-sound app :move))
        (:left (change-option app index -1) (play-sound app :rotate))
        (:right (change-option app index 1) (play-sound app :rotate))
        (:enter (change-option app index 1 :wrap t) (play-sound app :rotate))
        (:escape (go-to app :main-menu))))))
