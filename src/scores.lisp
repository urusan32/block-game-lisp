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

(defun split-whitespace (string)
  (let ((words '()) (start nil))
    (loop for i from 0 to (length string)
          for ch = (if (< i (length string)) (char string i) #\Space)
          do (if (member ch '(#\Space #\Tab #\Return))
                 (when start
                   (push (subseq string start i) words)
                   (setf start nil))
                 (unless start (setf start i))))
    (nreverse words)))

(defun valid-initials-p (string)
  (and (= (length string) 3)
       (every (lambda (ch) (char<= #\A ch #\Z)) string)))

(defun parse-count (string)
  "Parse a non-negative integer made only of digits, or return NIL."
  (and (plusp (length string))
       (every #'digit-char-p string)
       (parse-integer string)))

(defun parse-score-line (line)
  (flet ((bad (reason)
           (error 'malformed-score-line :line line :reason reason)))
    (let ((words (split-whitespace line)))
      (unless (= (length words) 3) (bad "expected INITIALS SCORE LEVEL"))
      (destructuring-bind (initials score level) words
        (unless (valid-initials-p initials) (bad "initials must be three letters A-Z"))
        (let ((s (parse-count score))
              (l (parse-count level)))
          (unless s (bad "score is not a number"))
          (unless l (bad "level is not a number"))
          (make-score-entry initials s l))))))

(defun sort-scores (entries)
  "Highest score first; equal scores keep their order."
  (stable-sort (copy-list entries) #'> :key #'score-entry-score))

(defun top-scores (entries)
  (let ((sorted (sort-scores entries)))
    (subseq sorted 0 (min +max-scores+ (length sorted)))))

(defun read-scores (stream)
  "Read score entries from STREAM. Each bad line signals MALFORMED-SCORE-LINE,
with a SKIP-LINE restart available."
  (top-scores
   (loop for line = (read-line stream nil)
         while line
         for entry = (restart-case (parse-score-line line)
                       (skip-line ()
                         :report "Skip this line."
                         nil))
         when entry collect entry)))

(defun load-scores (path)
  "Load the high score list from PATH. A missing or unreadable file gives an
empty list; bad lines are skipped."
  (handler-case
      (with-open-file (in path :direction :input :if-does-not-exist nil
                               :external-format :latin-1)
        (when in
          (handler-bind ((malformed-score-line
                           (lambda (c)
                             (declare (ignore c))
                             (invoke-restart 'skip-line))))
            (read-scores in))))
    (error () '())))

(defun write-scores (entries stream)
  (dolist (e entries)
    (format stream "~A ~D ~D~%"
            (score-entry-initials e) (score-entry-score e) (score-entry-level e))))

(defun save-scores (entries path)
  "Write ENTRIES to PATH. Returns true on success; failures are ignored."
  (handler-case
      (with-open-file (out path :direction :output :if-exists :supersede
                                :if-does-not-exist :create)
        (write-scores entries out)
        t)
    (error () nil)))

(defun score-qualifies-p (score entries)
  "True if SCORE would make the top 10."
  (or (< (length entries) +max-scores+)
      (> score (score-entry-score (car (last entries))))))

(defun insert-score (entry entries)
  "Insert ENTRY below any equal scores. Returns the new top-10 list and the
0-based position of ENTRY in it (or NIL if it didn't make the list)."
  (let* ((pos (or (position-if (lambda (e) (< (score-entry-score e)
                                              (score-entry-score entry)))
                               entries)
                  (length entries)))
         (new (append (subseq entries 0 pos) (list entry) (subseq entries pos))))
    (if (< pos +max-scores+)
        (values (subseq new 0 (min +max-scores+ (length new))) pos)
        (values entries nil))))
