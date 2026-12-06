(in-package #:block-game)

;;; The screen state machine. The APP holds everything outside a single game:
;;; the current screen, menu selections, options and high scores. Keys arrive
;;; as keywords (:up :down :left :right :enter :escape :backspace :space) or
;;; upper-case characters for letters. Nothing here draws or plays audio:
;;; drawing is done by render.lisp, and sounds are queued as keywords for the
;;; front end to play. That keeps every screen testable without SDL.

(defparameter *main-menu-items* '("Start" "High Scores" "Options" "Exit"))
(defparameter *option-items* '("Music" "Music volume" "Sound effects" "Starting level"))

(defun main-menu-items () *main-menu-items*)
(defun option-items () *option-items*)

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

(defun wrap (n count)
  (mod n count))

;;; Main menu

(defun start-game (app)
  (setf (app-game app) (make-game :start-level (app-start-level app)
                                  :bag (funcall (app-bag-factory app))))
  (go-to app :playing))

(define-screen :main-menu
  (:theme :menu)
  (:on-key (app key)
    (let ((count (length *main-menu-items*)))
      (case key
        (:up (setf (app-menu-index app) (wrap (1- (app-menu-index app)) count))
         (play-sound app :move))
        (:down (setf (app-menu-index app) (wrap (1+ (app-menu-index app)) count))
         (play-sound app :move))
        (:enter
         (play-sound app :rotate)
         (ecase (app-menu-index app)
           (0 (start-game app))
           (1 (go-to app :high-scores))
           (2 (setf (app-option-index app) 0)
              (go-to app :options))
           (3 (setf (app-quit-p app) t))))))))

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

;;; Options

(defun option-value-string (app index)
  (ecase index
    (0 (if (app-music-p app) "on" "off"))
    (1 (princ-to-string (app-volume app)))
    (2 (if (app-sfx-p app) "on" "off"))
    (3 (princ-to-string (app-start-level app)))))

(defun change-option (app index delta &key wrap)
  "Change option INDEX. Switches toggle; numbers move by DELTA, clamped to
their range, or wrapping around if WRAP is true."
  (flet ((adjust (value max)
           (if wrap
               (mod (+ value delta) (1+ max))
               (max 0 (min max (+ value delta))))))
    (ecase index
      (0 (setf (app-music-p app) (not (app-music-p app))))
      (1 (setf (app-volume app) (adjust (app-volume app) 10)))
      (2 (setf (app-sfx-p app) (not (app-sfx-p app))))
      (3 (setf (app-start-level app) (adjust (app-start-level app) 9))))))

(define-screen :options
  (:theme :menu)
  (:on-key (app key)
    (let ((count (length *option-items*))
          (index (app-option-index app)))
      (case key
        (:up (setf (app-option-index app) (wrap (1- index) count))
         (play-sound app :move))
        (:down (setf (app-option-index app) (wrap (1+ index) count))
         (play-sound app :move))
        (:left (change-option app index -1) (play-sound app :rotate))
        (:right (change-option app index 1) (play-sound app :rotate))
        (:enter (change-option app index 1 :wrap t) (play-sound app :rotate))
        (:escape (go-to app :main-menu))))))
