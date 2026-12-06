(in-package #:block-game)

;;; Drawing. Everything is filled rectangles: blocks, panels and the bitmap
;;; font. Each screen has a DRAW-SCREEN method.

(defconstant +screen-width+ 800)
(defconstant +screen-height+ 600)
(defconstant +cell+ 26)
(defconstant +board-x+ 270)
(defconstant +board-y+ 40)

(defun hex-color (hex)
  (list (ldb (byte 8 16) hex) (ldb (byte 8 8) hex) (ldb (byte 8 0) hex)))

(defparameter *colors*
  (loop for (name hex) in '((:background #x14162B)
                            (:board #x1C1F3D)
                            (:grid #x242851)
                            (:frame #x5A5F99)
                            (:panel #x1C1F3D)
                            (:text #xE8E9F5)
                            (:dim #x8C90BF)
                            (:accent #xF7D154)
                            (:highlight #x49BEAA)
                            ;; Piece colours
                            (:i #xE86A92)
                            (:o #xF7D154)
                            (:t #x49BEAA)
                            (:s #x8F6FD8)
                            (:z #xF28C38)
                            (:j #x4C86D9)
                            (:l #x7BC950))
        collect (cons name (hex-color hex))))

(defun color (name)
  (or (cdr (assoc name *colors*)) (error "No colour ~S" name)))

(defun use-color (color)
  (destructuring-bind (r g b) (if (keywordp color) (color color) color)
    (sdl:set-color r g b)))

(defun shade (color factor)
  "Lighten (FACTOR > 1) or darken (FACTOR < 1) a colour."
  (mapcar (lambda (c) (max 0 (min 255 (round (* c factor))))) (if (keywordp color) (color color) color)))

(defun rect (color x y w h)
  (use-color color)
  (sdl:fill-rect x y w h))

(defun frame (color x y w h &optional (thickness 2))
  (rect color x y w thickness)
  (rect color x (- (+ y h) thickness) w thickness)
  (rect color x y thickness h)
  (rect color (- (+ x w) thickness) y thickness h))

;;; Text

(defun draw-text (string x y &key (scale 3) (color :text) (align :left))
  (let* ((string (string-upcase string))
         (x (ecase align
              (:left x)
              (:center (- x (floor (text-width string scale) 2)))
              (:right (- x (text-width string scale))))))
    (use-color color)
    (loop for ch across string
          for gx from x by (* (1+ +glyph-width+) scale)
          for bits = (glyph ch)
          when bits
            do (dotimes (row +glyph-height+)
                 (dotimes (col +glyph-width+)
                   (when (= 1 (sbit bits (+ col (* row +glyph-width+))))
                     (sdl:fill-rect (+ gx (* col scale)) (+ y (* row scale)) scale scale)))))))

;;; Blocks

(defun draw-block (name x y size)
  "A bevelled block: lighter top and left edges, darker bottom and right."
  (let ((base (color name))
        (edge (max 2 (floor size 8))))
    (rect (shade base 0.6) x y size size)
    (rect (shade base 1.35) x y (- size edge) (- size edge))
    (rect base (+ x edge) (+ y edge) (- size (* 2 edge)) (- size (* 2 edge)))))

(defun draw-piece-shape (name rot x y size)
  (loop for (r . c) in (piece-cells name rot)
        do (draw-block name (+ x (* c size)) (+ y (* r size)) size)))

;;; Playing field

(defun draw-board-background ()
  (rect :frame (- +board-x+ 4) (- +board-y+ 4) (+ (* +cols+ +cell+) 8) (+ (* +rows+ +cell+) 8))
  (rect :board +board-x+ +board-y+ (* +cols+ +cell+) (* +rows+ +cell+))
  ;; Faint grid
  (use-color :grid)
  (loop for c from 1 below +cols+
        do (sdl:fill-rect (+ +board-x+ (* c +cell+)) +board-y+ 1 (* +rows+ +cell+)))
  (loop for r from 1 below +rows+
        do (sdl:fill-rect +board-x+ (+ +board-y+ (* r +cell+)) (* +cols+ +cell+) 1)))

(defun draw-board (game)
  (draw-board-background)
  (let ((board (game-board game)))
    (dotimes (r +rows+)
      (dotimes (c +cols+)
        (let ((cell (board-cell board r c)))
          (when cell
            (draw-block cell (+ +board-x+ (* c +cell+)) (+ +board-y+ (* r +cell+)) +cell+))))))
  (let ((p (game-piece game)))
    (when p
      (loop for (r . c) in (piece-cells (active-type p) (active-rot p))
            for row = (+ r (active-row p))
            when (>= row 0)
              do (draw-block (active-type p)
                             (+ +board-x+ (* (+ c (active-col p)) +cell+))
                             (+ +board-y+ (* row +cell+))
                             +cell+)))))

(defun draw-next (name x y)
  "Draw piece NAME centred in a 4x3-cell preview box at (X, Y)."
  (let* ((size 22)
         (w (* 5 size)) (h (* 4 size)))
    (rect :panel x y w h)
    (frame :frame x y w h)
    (when name
      (let* ((cells (piece-cells name 0))
             (min-r (reduce #'min cells :key #'car)) (max-r (reduce #'max cells :key #'car))
             (min-c (reduce #'min cells :key #'cdr)) (max-c (reduce #'max cells :key #'cdr))
             (pw (* size (1+ (- max-c min-c))))
             (ph (* size (1+ (- max-r min-r))))
             (ox (- (+ x (floor (- w pw) 2)) (* min-c size)))
             (oy (- (+ y (floor (- h ph) 2)) (* min-r size))))
        (draw-piece-shape name 0 ox oy size)))))

(defun draw-stat (label value y)
  (draw-text label 560 y :scale 2 :color :dim)
  (draw-text (princ-to-string value) 560 (+ y 22) :scale 3))

(defun draw-side-panels (game &key (show-next t))
  ;; Left: title and controls
  (draw-text "BLOCK" 40 40 :scale 5 :color :accent)
  (draw-text "GAME" 40 80 :scale 5 :color :accent)
  (loop for line in '("LEFT/RIGHT  MOVE" "DOWN  SOFT DROP" "SPACE  HARD DROP"
                      "Z / X  ROTATE" "P / ESC  PAUSE")
        for y from 420 by 22
        do (draw-text line 40 y :scale 2 :color :dim))
  ;; Right: next piece and numbers
  (draw-text "NEXT" 560 40 :scale 2 :color :dim)
  (draw-next (and show-next (game-next game)) 560 64)
  (draw-stat "SCORE" (game-score game) 200)
  (draw-stat "LEVEL" (game-level game) 270)
  (draw-stat "LINES" (game-lines game) 340))

(defun draw-overlay-box (x y w h)
  (rect (shade :background 0.8) x y w h)
  (frame :frame x y w h 3))

;;; Screens

(defgeneric draw-screen (screen app))

(defun draw-menu-list (items selected y &key (scale 4) (spacing 50) values)
  (loop for item in items
        for i from 0
        for value = (nth i values)
        for label = (if value (format nil "~A  ~A" item value) item)
        for yy from y by spacing
        do (let ((sel (= i selected)))
             (when sel
               (draw-text ">" (- 400 (floor (text-width label scale) 2) (* 9 scale)) yy
                          :scale scale :color :accent))
             (draw-text label 400 yy :scale scale :align :center
                                     :color (if sel :accent :text)))))

(defun draw-title-decoration (y)
  "A row of blocks, one of each piece colour, under the title."
  (let* ((names (piece-names))
         (size 24)
         (x0 (- 400 (floor (* size (length names)) 2))))
    (loop for name in names
          for x from x0 by size
          do (draw-block name x y size))))

(defmethod draw-screen ((screen (eql :main-menu)) app)
  (draw-text "BLOCK GAME" 400 110 :scale 8 :color :accent :align :center)
  (draw-title-decoration 190)
  (draw-menu-list (main-menu-items) (app-menu-index app) 270)
  (draw-text "UP/DOWN TO CHOOSE, ENTER TO SELECT" 400 540 :scale 2 :color :dim :align :center))

(defmethod draw-screen ((screen (eql :playing)) app)
  (let ((game (app-game app)))
    (draw-board game)
    (draw-side-panels game)))

(defmethod draw-screen ((screen (eql :paused)) app)
  (let ((game (app-game app)))
    ;; The play area and next piece are hidden while paused.
    (draw-board-background)
    (draw-side-panels game :show-next nil)
    (draw-overlay-box 276 220 248 150)
    (draw-text "PAUSED" 400 245 :scale 6 :color :accent :align :center)
    (draw-text "ESC OR P TO RESUME" 400 305 :scale 2 :align :center)
    (draw-text "Q TO QUIT TO MENU" 400 335 :scale 2 :align :center)))

(defmethod draw-screen ((screen (eql :game-over)) app)
  (let ((game (app-game app)))
    (draw-board game)
    (draw-side-panels game)
    ;; The message box covers the play area only, so the score stays visible.
    (draw-overlay-box 276 170 248 250)
    (draw-text "GAME OVER" 400 192 :scale 4 :color :accent :align :center)
    (draw-text (format nil "SCORE ~D" (game-score game)) 400 240 :scale 3 :align :center)
    (cond ((app-qualifies-p app)
           (draw-text "NEW HIGH SCORE!" 400 290 :scale 2 :color :highlight :align :center)
           (draw-text "ENTER YOUR INITIALS" 400 315 :scale 2 :align :center)
           (let ((shown (with-output-to-string (s)
                          (loop for i below 3
                                do (write-char (if (< i (length (app-initials app)))
                                                   (char (app-initials app) i)
                                                   #\_)
                                               s)
                                   (when (< i 2) (write-char #\Space s))))))
             (draw-text shown 400 350 :scale 5 :color :accent :align :center)))
          (t
           (draw-text "PRESS ENTER" 400 320 :scale 3 :align :center)))))

(defmethod draw-screen ((screen (eql :high-scores)) app)
  (draw-text "HIGH SCORES" 400 40 :scale 6 :color :accent :align :center)
  (draw-text "RANK  NAME      SCORE  LEVEL" 400 110 :scale 2 :color :dim :align :center)
  (let ((scores (app-scores app)))
    (if (null scores)
        (draw-text "NO SCORES YET" 400 250 :scale 3 :align :center)
        (loop for e in scores
              for i from 0
              for y from 140 by 36
              do (let ((color (if (eql i (app-highlight app)) :accent :text)))
                   (when (eql i (app-highlight app))
                     (rect (shade :highlight 0.45) 170 (- y 6) 460 32))
                   (draw-text (format nil "~2D." (1+ i)) 250 y :scale 3 :color color :align :right)
                   (draw-text (score-entry-initials e) 290 y :scale 3 :color color)
                   (draw-text (princ-to-string (score-entry-score e)) 530 y :scale 3
                                                                         :color color :align :right)
                   (draw-text (princ-to-string (score-entry-level e)) 610 y :scale 3
                                                                         :color color :align :right)))))
  (draw-text "PRESS ENTER" 400 560 :scale 2 :color :dim :align :center))

(defmethod draw-screen ((screen (eql :options)) app)
  (draw-text "OPTIONS" 400 60 :scale 7 :color :accent :align :center)
  (draw-menu-list (option-items) (app-option-index app) 200
                  :scale 3 :spacing 56
                  :values (loop for i below (length (option-items))
                                collect (string-upcase (option-value-string app i))))
  (draw-text "LEFT/RIGHT OR ENTER TO CHANGE, ESC TO GO BACK" 400 540
             :scale 2 :color :dim :align :center))

(defun render-app (app)
  (use-color :background)
  (sdl:clear)
  (draw-screen (app-screen app) app)
  (sdl:present))
