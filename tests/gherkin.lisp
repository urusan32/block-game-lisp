;;;; A small Gherkin parser and runner.
;;;;
;;;; Supports Feature, Background, Scenario, Scenario Outline / Template with
;;;; Examples, the step keywords Given/When/Then/And/But/*, doc strings
;;;; ("""), data tables (| a | b |), comments (#) and tags (@, ignored).
;;;;
;;;; Steps are defined with DEFSTEP using Cucumber-style patterns:
;;;;   {int}    an integer, passed as an integer
;;;;   {word}   a run of non-space characters, passed as a string
;;;;   {string} a "double-quoted" string, passed without the quotes
;;;;   {text}   any non-empty text, passed as a string
;;;; A step's doc string or data table, if it has one, is passed as an extra
;;;; final argument (a string, or a list of rows of strings).

(defpackage #:gherkin
  (:use #:cl)
  (:export #:defstep #:step-failed #:fail #:check #:check-equal
           #:*before-scenario* #:*after-scenario* #:run-features))

(in-package #:gherkin)

;;; Step definitions

(defvar *steps* '()
  "List of (pattern-string parts function), most recent last.")

(defvar *before-scenario* nil "Function called before each scenario.")
(defvar *after-scenario* nil "Function called after each scenario.")

(define-condition step-failed (error)
  ((message :initarg :message :reader step-failed-message))
  (:report (lambda (c s) (write-string (step-failed-message c) s))))

(defun fail (format &rest args)
  (error 'step-failed :message (apply #'format nil format args)))

(defmacro check (form &optional (format "Check failed: ~S") &rest args)
  `(unless ,form
     ,(if args
          `(fail ,format ,@args)
          `(fail ,format ',form))))

(defun check-equal (actual expected what)
  (unless (equalp actual expected)
    (fail "~A: expected ~S but got ~S" what expected actual)))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter *placeholders* '(("{int}" . :int) ("{word}" . :word)
                                 ("{string}" . :string) ("{text}" . :text)))

  (defun compile-pattern (pattern)
    "Split PATTERN into a list of literal strings and placeholder keywords."
    (let ((parts '()) (start 0))
      (loop
        (let ((best nil) (best-pos nil))
          (loop for (token . kind) in *placeholders*
                for pos = (search token pattern :start2 start)
                when (and pos (or (null best-pos) (< pos best-pos)))
                  do (setf best (cons token kind) best-pos pos))
          (unless best
            (when (< start (length pattern))
              (push (subseq pattern start) parts))
            (return (nreverse parts)))
          (when (> best-pos start)
            (push (subseq pattern start best-pos) parts))
          (push (cdr best) parts)
          (setf start (+ best-pos (length (car best)))))))))

(defun placeholder-ends (kind text start)
  "Possible end positions (longest first) for a placeholder of KIND at START,
with the value each would capture."
  (let ((len (length text)))
    (ecase kind
      (:int
       (let ((end start))
         (when (and (< end len) (char= (char text end) #\-)) (incf end))
         (let ((digits-start end))
           (loop while (and (< end len) (digit-char-p (char text end))) do (incf end))
           (when (> end digits-start)
             (list (cons end (parse-integer text :start start :end end)))))))
      (:word
       (let ((end start))
         (loop while (and (< end len) (not (char= (char text end) #\Space))) do (incf end))
         (loop for e from end above start
               collect (cons e (subseq text start e)))))
      (:string
       (when (and (< start len) (char= (char text start) #\"))
         (let ((close (position #\" text :start (1+ start))))
           (when close
             (list (cons (1+ close) (subseq text (1+ start) close)))))))
      (:text
       (loop for e from len above start
             collect (cons e (subseq text start e)))))))

(defun match-parts (parts text &optional (start 0))
  "Match TEXT against compiled PARTS. Returns (values T captures) on success."
  (cond ((null parts)
         (if (= start (length text)) (values t '()) nil))
        ((stringp (first parts))
         (let* ((lit (first parts)) (end (+ start (length lit))))
           (when (and (<= end (length text)) (string= lit text :start2 start :end2 end))
             (match-parts (rest parts) text end))))
        (t
         (dolist (candidate (placeholder-ends (first parts) text start) nil)
           (multiple-value-bind (ok captures)
               (match-parts (rest parts) text (car candidate))
             (when ok
               (return (values t (cons (cdr candidate) captures)))))))))

(defmacro defstep (pattern lambda-list &body body)
  "Define a step matching PATTERN. LAMBDA-LIST receives the captured values,
then the doc string or data table if the step has one."
  `(register-step ,pattern ',(compile-pattern pattern)
                  (lambda ,lambda-list ,@body)))

(defun register-step (pattern parts function)
  (setf *steps* (append (remove pattern *steps* :key #'first :test #'string=)
                        (list (list pattern parts function)))))

(defun find-step (text)
  "Return the step function and captured arguments for TEXT. Signals an error
if no step, or more than one, matches."
  (let ((matches '()))
    (loop for (pattern parts function) in *steps*
          do (multiple-value-bind (ok captures) (match-parts parts text)
               (when ok (push (list pattern function captures) matches))))
    (cond ((null matches) (fail "Undefined step: ~A" text))
          ((rest matches) (fail "Ambiguous step: ~A matches ~{~S~^, ~}"
                                text (mapcar #'first matches)))
          (t (values (second (first matches)) (third (first matches)))))))

;;; Parsing

(defstruct gstep keyword text argument line)
(defstruct scenario name steps line)
(defstruct feature name file background scenarios)

(defun trim (s) (string-trim '(#\Space #\Tab #\Return) s))

(defun starts-with (prefix s)
  (and (>= (length s) (length prefix)) (string= prefix s :end2 (length prefix))))

(defun after-colon (s)
  (trim (subseq s (1+ (position #\: s)))))

(defparameter *step-keywords* '("Given " "When " "Then " "And " "But " "* "))

(defun parse-table-row (line)
  (let ((cells (split-on-bars (trim line))))
    (mapcar #'trim cells)))

(defun split-on-bars (s)
  ;; "| a | b |" -> ("a" "b")
  (let ((parts '()) (start 1))
    (loop for pos = (position #\| s :start start)
          while pos
          do (push (subseq s start pos) parts)
             (setf start (1+ pos)))
    (nreverse parts)))

(defun read-lines (path)
  (with-open-file (in path :external-format :utf-8)
    (loop for line = (read-line in nil) while line collect line)))

(defun parse-feature (path)
  (let ((lines (coerce (read-lines path) 'vector))
        (feature (make-feature :file path))
        (current nil)          ; scenario or :background being filled
        (outline nil)          ; (scenario . header) while reading Examples
        (examples-header nil)
        (in-examples nil)
        (description-p nil)    ; free text allowed after a Feature/Scenario line
        (i 0))
    (labels ((add-step (step)
               (if (eq current :background)
                   (setf (feature-background feature)
                         (append (feature-background feature) (list step)))
                   (setf (scenario-steps current)
                         (append (scenario-steps current) (list step)))))
             (last-step ()
               (car (last (if (eq current :background)
                              (feature-background feature)
                              (scenario-steps current)))))
             (finish-outline ()
               (setf outline nil in-examples nil examples-header nil)))
      (loop while (< i (length lines))
            do (let* ((raw (aref lines i))
                      (line (trim raw))
                      (lineno (1+ i)))
                 (incf i)
                 (when (find-if (lambda (k) (starts-with k line))
                                '("Feature:" "Background:" "Scenario" "Example"))
                   (setf description-p t))
                 (when (find-if (lambda (k) (starts-with k line)) *step-keywords*)
                   (setf description-p nil))
                 (cond
                   ((or (string= line "") (starts-with "#" line) (starts-with "@" line)))
                   ((starts-with "Feature:" line)
                    (setf (feature-name feature) (after-colon line)))
                   ((starts-with "Background:" line)
                    (finish-outline)
                    (setf current :background))
                   ((or (starts-with "Scenario Outline:" line)
                        (starts-with "Scenario Template:" line))
                    (finish-outline)
                    (setf current (make-scenario :name (after-colon line) :line lineno)
                          outline current))
                   ((or (starts-with "Scenario:" line) (starts-with "Example:" line))
                    (finish-outline)
                    (setf current (make-scenario :name (after-colon line) :line lineno))
                    (setf (feature-scenarios feature)
                          (append (feature-scenarios feature) (list current))))
                   ((or (starts-with "Examples:" line) (starts-with "Scenarios:" line))
                    (unless outline
                      (error "~A:~D: Examples without a Scenario Outline" path lineno))
                    (setf in-examples t examples-header nil))
                   ((starts-with "|" line)
                    (let ((row (parse-table-row line)))
                      (cond (in-examples
                             (if examples-header
                                 (setf (feature-scenarios feature)
                                       (append (feature-scenarios feature)
                                               (list (expand-outline outline examples-header row))))
                                 (setf examples-header row)))
                            (t
                             (let ((step (last-step)))
                               (setf (gstep-argument step)
                                     (append (gstep-argument step) (list row))))))))
                   ((starts-with "\"\"\"" line)
                    (let ((indent (position #\" raw))
                          (body '()))
                      (loop while (< i (length lines))
                            do (let ((l (aref lines i)))
                                 (incf i)
                                 (when (starts-with "\"\"\"" (trim l)) (return))
                                 ;; Remove up to INDENT leading spaces.
                                 (let ((n (min indent
                                               (or (position #\Space l :test-not #'char=)
                                                   (length l)))))
                                   (push (string-right-trim '(#\Return) (subseq l n))
                                         body))))
                      (setf (gstep-argument (last-step))
                            (format nil "~{~A~^~%~}" (nreverse body)))))
                   ((find-if (lambda (k) (starts-with k line)) *step-keywords*)
                    (let ((k (find-if (lambda (k) (starts-with k line)) *step-keywords*)))
                      (unless current
                        (error "~A:~D: step outside a scenario" path lineno))
                      (add-step (make-gstep :keyword (trim k)
                                            :text (trim (subseq line (length k)))
                                            :line lineno))))
                   (description-p)        ; description text is ignored
                   (t (error "~A:~D: can't parse line: ~A" path lineno line)))))
      feature)))

(defun substitute-placeholders (string header row)
  (let ((s string))
    (loop for name in header
          for value in row
          do (let ((token (format nil "<~A>" name)))
               (loop for pos = (search token s)
                     while pos
                     do (setf s (concatenate 'string (subseq s 0 pos) value
                                             (subseq s (+ pos (length token))))))))
    s))

(defun expand-outline (outline header row)
  (flet ((sub (x)
           (cond ((stringp x) (substitute-placeholders x header row))
                 ((listp x) (mapcar (lambda (r) (mapcar (lambda (c) (substitute-placeholders c header row)) r)) x))
                 (t x))))
    (make-scenario
     :name (format nil "~A (~{~A~^, ~})" (scenario-name outline) row)
     :line (scenario-line outline)
     :steps (mapcar (lambda (s)
                      (make-gstep :keyword (gstep-keyword s)
                                  :text (sub (gstep-text s))
                                  :argument (sub (gstep-argument s))
                                  :line (gstep-line s)))
                    (scenario-steps outline)))))

;;; Running

(defun run-step (step)
  (multiple-value-bind (function captures) (find-step (gstep-text step))
    (apply function (append captures
                            (when (gstep-argument step) (list (gstep-argument step)))))))

(defun run-scenario (feature scenario)
  "Run SCENARIO. Returns NIL on success, or (step . message) on failure."
  (when *before-scenario* (funcall *before-scenario*))
  (unwind-protect
       (dolist (step (append (feature-background feature) (scenario-steps scenario)) nil)
         (handler-case (run-step step)
           (error (e)
             (return (cons step (princ-to-string e))))))
    (when *after-scenario* (funcall *after-scenario*))))

(defun run-features (paths &key (stream *standard-output*))
  "Run all scenarios in the feature files PATHS. Returns true if all passed."
  (let ((passed 0) (failed 0) (failures '()))
    (dolist (path paths)
      (let ((feature (parse-feature path)))
        (format stream "~&~%Feature: ~A~%" (feature-name feature))
        (dolist (scenario (feature-scenarios feature))
          (let ((failure (run-scenario feature scenario)))
            (cond (failure
                   (incf failed)
                   (push (list path scenario failure) failures)
                   (format stream "  FAIL  ~A~%" (scenario-name scenario)))
                  (t
                   (incf passed)
                   (format stream "  ok    ~A~%" (scenario-name scenario))))))))
    (when failures
      (format stream "~%Failures:~%")
      (loop for (path scenario (step . message)) in (reverse failures)
            do (format stream "~%  ~A~%    ~A:~D~%    ~A ~A~%    ~A~%"
                       (scenario-name scenario) (file-namestring path) (gstep-line step)
                       (gstep-keyword step) (gstep-text step) message)))
    (format stream "~%~D scenarios: ~D passed, ~D failed~%"
            (+ passed failed) passed failed)
    (zerop failed)))
