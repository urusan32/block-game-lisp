(in-package #:block-game)

;;; Pieces are drawn as ASCII art in their spawn orientation, inside a square
;;; box. All four clockwise rotations are computed from the art, so the
;;; rotation tables are never written by hand.

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun art-cells (rows)
    "Return the (row . col) offsets of the '#' characters in ROWS."
    (loop for line in rows
          for r from 0
          nconc (loop for ch across line
                      for c from 0
                      when (char= ch #\#) collect (cons r c)))))

(defun art-rotations (art)
  "A vector of the cells of ART, a square of strings, in each of the four
clockwise rotations."
  (let ((size (length art)))
    (coerce (loop repeat 4
                  for cells = (art-cells art)
                    then (loop for (r . c) in cells collect (cons c (- size 1 r)))
                  collect cells)
            'vector)))

(defparameter *pieces*
  (mapcar (lambda (def) (cons (first def) (art-rotations (rest def))))
          '((:i "...."
                "####"
                "...."
                "....")
            (:o "##"
                "##")
            (:t ".#."
                "###"
                "...")
            (:s ".##"
                "##."
                "...")
            (:z "##."
                ".##"
                "...")
            (:j "#.."
                "###"
                "...")
            (:l "..#"
                "###"
                "...")))
  "Each piece name with its vector of four rotations.")

(defun piece-names ()
  "The seven piece names, in a fixed order."
  (mapcar #'car *pieces*))

(defun piece-cells (name rot)
  "Cell offsets of piece NAME in rotation ROT (0-3)."
  (aref (cdr (assoc name *pieces*)) (mod rot 4)))

;;; The "bag of 7" randomizer. A bag can also be given a fixed sequence, which
;;; it repeats; tests use this to choose the pieces. SEED makes the shuffle
;;; repeatable.

(defstruct (bag (:constructor make-bag
                    (&key seed sequence
                     &aux (random-state (sb-ext:seed-random-state (or seed t))))))
  (queue '())
  random-state
  sequence)

(defun shuffle (list state)
  (let ((v (coerce list 'vector)))
    (loop for i from (1- (length v)) downto 1
          do (rotatef (aref v i) (aref v (random (1+ i) state))))
    (coerce v 'list)))

(defun bag-pop (bag)
  "Take the next piece name from BAG, refilling it when empty."
  (unless (bag-queue bag)
    (setf (bag-queue bag) (if (bag-sequence bag)
                              (copy-list (bag-sequence bag))
                              (shuffle (piece-names) (bag-random-state bag)))))
  (pop (bag-queue bag)))
