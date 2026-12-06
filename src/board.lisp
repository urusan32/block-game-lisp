(in-package #:block-game)

(defconstant +rows+ 20)
(defconstant +cols+ 10)

(defun make-board ()
  "An empty board. Each cell is NIL or the name of the piece that filled it."
  (make-array (list +rows+ +cols+) :initial-element nil))

(defun board-cell (board row col)
  (aref board row col))

(defun cell-free-p (board row col)
  "True if (ROW, COL) is inside the board and empty. Outside the board,
including above the top row, counts as blocked."
  (and (< -1 row +rows+)
       (< -1 col +cols+)
       (null (aref board row col))))

(defun fits-p (board name rot row col)
  "True if piece NAME in rotation ROT, with its box at (ROW, COL), fits."
  (loop for (r . c) in (piece-cells name rot)
        always (cell-free-p board (+ row r) (+ col c))))

(defun place-piece (board name rot row col)
  (loop for (r . c) in (piece-cells name rot)
        do (setf (aref board (+ row r) (+ col c)) name)))

(defun row-full-p (board row)
  (loop for c below +cols+ always (aref board row c)))

(defun clear-full-rows (board)
  "Remove full rows, moving the rows above down. Returns the number cleared."
  (let ((dest (1- +rows+))
        (cleared 0))
    ;; Copy non-full rows downward, bottom to top.
    (loop for src from (1- +rows+) downto 0
          do (if (row-full-p board src)
                 (incf cleared)
                 (progn
                   (unless (= src dest)
                     (dotimes (c +cols+)
                       (setf (aref board dest c) (aref board src c))))
                   (decf dest))))
    ;; Empty the rows left at the top.
    (loop for r from dest downto 0
          do (dotimes (c +cols+) (setf (aref board r c) nil)))
    cleared))
