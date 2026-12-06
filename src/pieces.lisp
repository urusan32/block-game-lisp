(in-package #:block-game)

;;; Pieces are drawn as ASCII art in their spawn orientation. DEFPIECE turns the
;;; art into cell offsets and computes all four clockwise rotations at
;;; macro-expansion time, so the rotation tables are never written by hand.

(defstruct (piece-def (:constructor make-piece-def (name size rotations spawn-row spawn-col)))
  name        ; keyword, e.g. :t
  size        ; side length of the rotation box
  rotations   ; vector of 4 lists of (row . col) offsets inside the box
  spawn-row   ; board row of the box's top edge when spawning
  spawn-col)  ; board column of the box's left edge when spawning

(defvar *pieces* (make-hash-table)
  "Piece definitions by name.")

(defvar *piece-order* '()
  "Piece names in definition order.")

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun art-cells (rows)
    "Return the (row . col) offsets of the '#' characters in ROWS."
    (loop for line in rows
          for r from 0
          nconc (loop for ch across line
                      for c from 0
                      when (char= ch #\#) collect (cons r c))))

  (defun rotate-cells-cw (cells size)
    "Rotate CELLS a quarter turn clockwise inside a SIZE x SIZE box."
    (sort (mapcar (lambda (cell)
                    (cons (cdr cell) (- size 1 (car cell))))
                  cells)
          (lambda (a b) (or (< (car a) (car b))
                            (and (= (car a) (car b)) (< (cdr a) (cdr b)))))))

  (defun all-rotations (cells size)
    (loop repeat 4
          for rot = cells then (rotate-cells-cw rot size)
          collect rot)))

(defmacro defpiece (name (&key spawn-row spawn-col) &body art)
  "Define piece NAME from ART, a list of equal-length strings forming a square box.
SPAWN-ROW and SPAWN-COL give the board position of the box when the piece spawns."
  (let ((size (length art)))
    (assert (every (lambda (line) (= (length line) size)) art) ()
            "Piece ~S: art must be square." name)
    `(progn
       (setf (gethash ,name *pieces*)
             (make-piece-def ,name ,size
                             ,(coerce (all-rotations (art-cells art) size) 'vector)
                             ,spawn-row ,spawn-col))
       (setf *piece-order* (append (remove ,name *piece-order*) (list ,name)))
       ,name)))

;;; The spawn positions put every piece in the top two rows, centred on
;;; columns 3-6. The I box starts one row above the board, so the flat I is in
;;; row 0 and has to fall a row before it has room to stand upright.

(defpiece :i (:spawn-row -1 :spawn-col 3)
  "...."
  "####"
  "...."
  "....")

(defpiece :o (:spawn-row 0 :spawn-col 4)
  "##"
  "##")

(defpiece :t (:spawn-row 0 :spawn-col 3)
  ".#."
  "###"
  "...")

(defpiece :s (:spawn-row 0 :spawn-col 3)
  ".##"
  "##."
  "...")

(defpiece :z (:spawn-row 0 :spawn-col 3)
  "##."
  ".##"
  "...")

(defpiece :j (:spawn-row 0 :spawn-col 3)
  "#.."
  "###"
  "...")

(defpiece :l (:spawn-row 0 :spawn-col 3)
  "..#"
  "###"
  "...")

(defun piece-names ()
  "The seven piece names, in a fixed order."
  *piece-order*)

(defun piece-def (name)
  (or (gethash name *pieces*)
      (error "Unknown piece ~S" name)))

(defun piece-cells (name rot)
  "Cell offsets of piece NAME in rotation ROT (0-3)."
  (aref (piece-def-rotations (piece-def name)) (mod rot 4)))

;;; The "bag of 7" randomizer. A bag can also be given a fixed sequence, which
;;; it repeats; tests use this to choose the pieces.

(defstruct (bag (:constructor %make-bag))
  (queue '())
  (random-state (make-random-state t))
  (fixed nil))

(defun make-bag (&key seed sequence)
  "Make a piece bag. SEED makes the shuffle repeatable; SEQUENCE (a list of
piece names) replaces the shuffle with that fixed, repeating order."
  (%make-bag :random-state (if seed
                               (sb-ext:seed-random-state seed)
                               (make-random-state t))
             :fixed (copy-list sequence)))

(defun shuffle (list state)
  (let ((v (coerce list 'vector)))
    (loop for i from (1- (length v)) downto 1
          do (rotatef (aref v i) (aref v (random (1+ i) state))))
    (coerce v 'list)))

(defun bag-pop (bag)
  "Take the next piece name from BAG, refilling it when empty."
  (when (null (bag-queue bag))
    (setf (bag-queue bag)
          (if (bag-fixed bag)
              (copy-list (bag-fixed bag))
              (shuffle (piece-names) (bag-random-state bag)))))
  (pop (bag-queue bag)))
