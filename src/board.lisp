(in-package #:block-game)

(defconstant +rows+ 20)
(defconstant +cols+ 10)

(defun make-row ()
  (make-array +cols+ :initial-element nil))

(defun make-board ()
  "An empty board: a vector of rows, top row first. Each cell is NIL or the
name of the piece that filled it."
  (map-into (make-array +rows+) #'make-row))

(defun board-cell (board row col)
  (aref (aref board row) col))

(defun (setf board-cell) (value board row col)
  (setf (aref (aref board row) col) value))

(defun cell-free-p (board row col)
  "True if (ROW, COL) is inside the board and empty. Outside the board,
including above the top row, counts as blocked."
  (and (< -1 row +rows+)
       (< -1 col +cols+)
       (null (board-cell board row col))))

(defun cells-free-p (board cells)
  "True if every (row . col) in CELLS is free."
  (loop for (r . c) in cells always (cell-free-p board r c)))

(defun fill-cells (board cells name)
  (loop for (r . c) in cells
        do (setf (board-cell board r c) name)))

(defun row-full-p (row)
  (every #'identity row))

(defun clear-full-rows (board)
  "Remove full rows, moving the rows above down. Returns the number cleared."
  (let* ((kept (remove-if #'row-full-p board))
         (cleared (- +rows+ (length kept))))
    (replace board kept :start1 cleared)
    (dotimes (r cleared cleared)
      (setf (aref board r) (make-row)))))
