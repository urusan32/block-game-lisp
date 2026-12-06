;;;; Run Block Game from source: sbcl --script run.lisp

(require :asdf)

(defparameter *root* (make-pathname :name nil :type nil :defaults *load-truename*))

(asdf:load-asd (merge-pathnames "block-game.asd" *root*))
(let ((*compile-verbose* nil) (*compile-print* nil))
  (asdf:load-system "block-game"))

(funcall (intern "MAIN" "BLOCK-GAME"))
