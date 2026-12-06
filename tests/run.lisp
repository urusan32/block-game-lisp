;;;; Run the Gherkin feature tests: sbcl --script tests/run.lisp

(require :asdf)

(defparameter *root*
  (merge-pathnames "../" (make-pathname :name nil :type nil :defaults *load-truename*)))

(asdf:load-asd (merge-pathnames "block-game.asd" *root*))

(handler-bind ((warning #'muffle-warning))
  (let ((*compile-verbose* nil) (*compile-print* nil))
    (asdf:load-system "block-game/tests")))

(sb-ext:exit :code (if (funcall (intern "RUN" "BLOCK-GAME-TESTS") (truename *root*)) 0 1))
