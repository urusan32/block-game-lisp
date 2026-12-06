(in-package #:block-game)

;;; A tiny chiptune synthesizer. Music and sound effects are written as
;;; s-expressions (see music.lisp). DEFSCORE turns note names into frequencies
;;; at compile time; the MIXER renders every score into samples once at startup
;;; and plays them back in chunks for SDL's audio queue.

(defconstant +sample-rate+ 44100)

;;; Notes

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun note-frequency (note)
    "Frequency in Hz of a note symbol such as A4, C#5 or G2. R is a rest (NIL)."
    (let ((name (symbol-name note)))
      (if (string= name "R")
          nil
          (let* ((base (or (position (char name 0) "C D EF G A B") ; semitones above C
                           (error "Bad note ~S" note)))
                 (sharp (and (> (length name) 1) (char= (char name 1) #\#)))
                 (octave (parse-integer name :start (if sharp 2 1)))
                 (midi (+ 12 (* 12 octave) base (if sharp 1 0))))
            (* 440d0 (expt 2d0 (/ (- midi 69) 12d0)))))))

  (defun compile-notes (forms)
    "Expand a list of note forms into (FROM-FREQ TO-FREQ BEATS) events. A plain
note is a slide from a pitch to itself; a rest has NIL frequencies. Forms are
(NOTE BEATS), (:slide FROM TO BEATS) and (:repeat N FORMS...)."
    (loop for form in forms
          append (case (first form)
                   (:repeat (loop repeat (second form)
                                  append (compile-notes (cddr form))))
                   (:slide (destructuring-bind (from to beats) (rest form)
                             (list (list (note-frequency from) (note-frequency to)
                                         (rational beats)))))
                   (t (destructuring-bind (note beats) form
                        (let ((f (note-frequency note)))
                          (list (list f f (rational beats)))))))))

  (defun compile-voice (spec)
    "SPEC is ((WAVE &key DUTY VOLUME) NOTE-FORMS...)."
    (destructuring-bind ((wave &key (duty 0.5) (volume 0.15)) &rest notes) spec
      (list :wave wave :duty duty :volume volume :notes (compile-notes notes)))))

(defvar *sound-scores* (make-hash-table)
  "Scores of the music themes and sound effects, by name.")

(defmacro defscore (name (&key (tempo 120)) &body voices)
  "Define score NAME: VOICES played together at TEMPO beats per minute."
  `(setf (gethash ,name *sound-scores*)
         '(:tempo ,tempo :voices ,(mapcar #'compile-voice voices))))

;;; Rendering

(deftype samples () '(simple-array single-float (*)))

(defun beats-to-samples (beats tempo)
  (round (* beats 60 +sample-rate+) tempo))

(defun voice-length (voice tempo)
  (loop for (nil nil beats) in (getf voice :notes)
        sum (beats-to-samples beats tempo)))

(defun render-voice (voice tempo buffer)
  "Add VOICE into BUFFER."
  (declare (type samples buffer))
  (let ((wave (getf voice :wave))
        (duty (float (getf voice :duty) 1d0))
        (volume (float (getf voice :volume) 1d0))
        (phase 0d0)
        (pos 0))
    (declare (type double-float phase duty volume) (type fixnum pos))
    (loop for (f1 f2 beats) in (getf voice :notes)
          for n = (beats-to-samples beats tempo)
          for attack = (min (floor n 4) (round (* 0.004 +sample-rate+)))
          for release = (min (floor n 3) (round (* 0.03 +sample-rate+)))
          do (when f1
               ;; The frequency glides geometrically from F1 to F2, so each
               ;; sample multiplies it by the same ratio (1 for a plain note).
               (let ((freq (float f1 1d0))
                     (ratio (expt (/ f2 f1) (/ 1d0 n))))
                 (declare (type double-float freq ratio))
                 (dotimes (i n)
                   (let* ((frac (/ (float i 1d0) n))
                          (env (* (cond ((< i attack) (/ (float i 1d0) attack))
                                        ((> i (- n release)) (/ (float (- n i) 1d0) release))
                                        (t 1d0))
                                  ;; Square notes fade a little over their length.
                                  (if (eq wave :square) (- 1d0 (* 0.35d0 frac)) 1d0)))
                          (p (- phase (ffloor phase)))
                          (value (ecase wave
                                   (:square (if (< p duty) 1d0 -1d0))
                                   (:triangle (- (* 4d0 (abs (- p 0.5d0))) 1d0)))))
                     (declare (type double-float frac env p value))
                     (incf (aref buffer (+ pos i)) (coerce (* value env volume) 'single-float))
                     (setf phase (+ phase (/ freq +sample-rate+))
                           freq (* freq ratio))))))
             (incf pos n))
    buffer))

(defun render-score (score)
  "Render a theme or sound score into a vector of samples in -1..1."
  (let* ((tempo (getf score :tempo))
         (voices (getf score :voices))
         (len (reduce #'max voices :key (lambda (v) (voice-length v tempo))))
         (buffer (make-array len :element-type 'single-float :initial-element 0.0)))
    (dolist (v voices buffer)
      (render-voice v tempo buffer))))

;;; Mixer

(defstruct mixer
  (samples (make-hash-table)) ; every score in *SOUND-SCORES*, rendered, by name
  (music nil)                 ; name of the current theme, or NIL
  (music-pos 0)
  (music-gain 0.7)
  (sounds '()))               ; list of (samples . position)

(defun start-mixer ()
  (let ((mixer (make-mixer)))
    (maphash (lambda (name score)
               (setf (gethash name (mixer-samples mixer)) (render-score score)))
             *sound-scores*)
    mixer))

(defun mixer-set-music (mixer name)
  (unless (eq name (mixer-music mixer))
    (setf (mixer-music mixer) name
          (mixer-music-pos mixer) 0)))

(defun mixer-play (mixer name)
  (push (cons (gethash name (mixer-samples mixer)) 0) (mixer-sounds mixer)))

(defun mixer-fill (mixer count)
  "Mix the next COUNT samples into a new (signed-byte 16) vector."
  (let ((out (make-array count :element-type '(signed-byte 16)))
        (music (gethash (mixer-music mixer) (mixer-samples mixer)))
        (gain (float (mixer-music-gain mixer) 1.0)))
    (dotimes (i count)
      (let ((s 0.0))
        (declare (type single-float s))
        (when music
          (incf s (* gain (aref (the samples music) (mixer-music-pos mixer))))
          (setf (mixer-music-pos mixer)
                (mod (1+ (mixer-music-pos mixer)) (length music))))
        (dolist (snd (mixer-sounds mixer))
          (let ((buf (car snd)) (pos (cdr snd)))
            (declare (type samples buf) (type fixnum pos))
            (when (< pos (length buf))
              (incf s (aref buf pos))
              (setf (cdr snd) (1+ pos)))))
        (setf (aref out i) (round (* 30000 (max -1.0 (min 1.0 s)))))))
    (setf (mixer-sounds mixer)
          (delete-if (lambda (snd) (>= (cdr snd) (length (car snd)))) (mixer-sounds mixer)))
    out))
