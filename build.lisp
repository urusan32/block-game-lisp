;;;; Build a standalone executable: sbcl --non-interactive --load build.lisp

(require :asdf)

(defparameter *root* (make-pathname :name nil :type nil :defaults *load-truename*))

(asdf:load-asd (merge-pathnames "block-game.asd" *root*))
(asdf:load-system "block-game")

(setf (symbol-value (intern "*BUILT*" "BLOCK-GAME")) t)

(sb-ext:save-lisp-and-die (merge-pathnames "block-game" *root*)
                          :toplevel (intern "TOPLEVEL" "BLOCK-GAME")
                          :executable t)
