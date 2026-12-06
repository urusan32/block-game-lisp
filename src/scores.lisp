(in-package #:block-game)

;;; High scores, stored one per line as "INITIALS SCORE LEVEL".
;;;
;;; A malformed line signals MALFORMED-SCORE-LINE with a SKIP-LINE restart.
;;; LOAD-SCORES invokes that restart, so bad lines are skipped as the spec
;;; requires, but code that wants to see the problem can handle the condition
;;; itself. The file is parsed by hand and never with READ, so a scores file
;;; can't run code.

(defconstant +max-scores+ 10)

(defstruct (score-entry (:constructor make-score-entry (initials score level)))
  initials score level)

(define-condition malformed-score-line (error)
  ((line :initarg :line :reader malformed-line)
   (reason :initarg :reason :reader malformed-reason))
  (:report (lambda (c stream)
             (format stream "Bad high score line ~S: ~A"
                     (malformed-line c) (malformed-reason c)))))

(defun parse-count (string)
  "Parse a non-negative integer made only of digits, or return NIL."
  (and (every #'digit-char-p string) (parse-integer string :junk-allowed t)))

(defun parse-score-line (line)
  (flet ((bad (reason)
           (error 'malformed-score-line :line line :reason reason)))
    (let ((words (remove "" (uiop:split-string line :separator '(#\Space #\Tab #\Return))
                         :test #'string=)))
      (unless (= (length words) 3) (bad "expected INITIALS SCORE LEVEL"))
      (destructuring-bind (initials score level) words
        (unless (and (= (length initials) 3) (every (lambda (ch) (char<= #\A ch #\Z)) initials))
          (bad "initials must be three letters A-Z"))
        (let ((s (parse-count score))
              (l (parse-count level)))
          (unless s (bad "score is not a number"))
          (unless l (bad "level is not a number"))
          (make-score-entry initials s l))))))

(defun top-scores (entries)
  "The best 10 of ENTRIES, highest score first; equal scores keep their order."
  (let ((sorted (stable-sort (copy-list entries) #'> :key #'score-entry-score)))
    (subseq sorted 0 (min +max-scores+ (length sorted)))))

(defun read-scores (stream)
  "Read score entries from STREAM. Each bad line signals MALFORMED-SCORE-LINE,
with a SKIP-LINE restart available."
  (top-scores
   (loop for line = (read-line stream nil)
         while line
         for entry = (restart-case (parse-score-line line)
                       (skip-line () :report "Skip this line." nil))
         when entry collect entry)))

(defun load-scores (path)
  "Load the high score list from PATH. A missing or unreadable file gives an
empty list; bad lines are skipped."
  (ignore-errors
   (with-open-file (in path :if-does-not-exist nil :external-format :latin-1)
     (when in
       (handler-bind ((malformed-score-line (lambda (c) (invoke-restart (find-restart 'skip-line c)))))
         (read-scores in))))))

(defun save-scores (entries path)
  "Write ENTRIES to PATH. Returns true on success; failures are ignored."
  (ignore-errors
   (with-open-file (out path :direction :output :if-exists :supersede)
     (dolist (e entries t)
       (format out "~A ~D ~D~%"
               (score-entry-initials e) (score-entry-score e) (score-entry-level e))))))

(defun insert-score (entry entries)
  "Insert ENTRY below any equal scores (the sort is stable). Returns the new
top-10 list and the 0-based position of ENTRY in it (or NIL if it didn't make
the list)."
  (let ((new (top-scores (append entries (list entry)))))
    (values new (position entry new))))

(defun score-qualifies-p (score entries)
  "True if SCORE would make the top 10."
  (and (nth-value 1 (insert-score (make-score-entry "" score 0) entries)) t))
