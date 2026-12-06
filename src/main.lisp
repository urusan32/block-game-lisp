(in-package #:block-game)

;;; Entry point and main loop.

(defvar *built* nil
  "True in the standalone executable made by `make build`.")

(defvar *project-root*
  (asdf:system-source-directory "block-game")
  "Where scores.txt lives when running from source.")

(defun scores-path ()
  "scores.txt next to the executable, or in the project root when run from source."
  (merge-pathnames "scores.txt"
                   (if *built*
                       (make-pathname :name nil :type nil
                                      :defaults (pathname sb-ext:*runtime-pathname*))
                       *project-root*)))

(defun translate-key (code)
  "Map an SDL key code to the key names used by the screens."
  (cond ((= code sdl:+key-left+) :left)
        ((= code sdl:+key-right+) :right)
        ((= code sdl:+key-up-arrow+) :up)
        ((= code sdl:+key-down-arrow+) :down)
        ((or (= code sdl:+key-return+) (= code sdl:+key-kp-enter+)) :enter)
        ((= code sdl:+key-escape+) :escape)
        ((= code sdl:+key-backspace+) :backspace)
        ((= code sdl:+key-space+) :space)
        ((<= (char-code #\a) code (char-code #\z)) (char-upcase (code-char code)))
        (t nil)))

;;; Audio

(defstruct audio
  (ok nil)
  (mixer (make-mixer))
  (themes '())    ; (:menu . samples) (:game . samples)
  (sounds (make-hash-table)))

(defparameter *audio-buffer-ms* 70
  "How much audio to keep queued. Shorter means less delay for sound effects.")

(defun start-audio ()
  (let ((audio (make-audio)))
    (when (sdl:open-audio +sample-rate+)
      (setf (audio-ok audio) t
            (audio-themes audio) (list (cons :menu (render-score *menu-theme*))
                                       (cons :game (render-score *game-theme*))))
      (maphash (lambda (name score)
                 (setf (gethash name (audio-sounds audio)) (render-score score)))
               *sound-scores*))
    audio))

(defun update-audio (audio app)
  (let ((mixer (audio-mixer audio))
        (sounds (app-drain-sounds app)))
    (when (audio-ok audio)
      (dolist (name sounds)
        (let ((samples (gethash name (audio-sounds audio))))
          (when samples (mixer-play mixer samples))))
      (mixer-set-music mixer (cdr (assoc (app-theme app) (audio-themes audio))))
      (setf (mixer-music-gain mixer)
            (if (app-music-p app) (/ (app-volume app) 10.0) 0.0))
      (let* ((target (floor (* *audio-buffer-ms* +sample-rate+) 1000))
             (missing (- target (sdl:queued-audio-samples))))
        (when (plusp missing)
          (sdl:queue-audio (mixer-fill mixer missing)))))))

;;; Main loop

(defun handle-events (app)
  (loop while (sdl:poll-event)
        do (let ((type (sdl:event-type)))
             (cond ((= type sdl:+quit+)
                    (setf (app-quit-p app) t))
                   ((or (= type sdl:+key-down+) (= type sdl:+key-up+))
                    ;; SDL's own key repeat is ignored; auto-repeat is in the game.
                    (let ((key (translate-key (sdl:event-key))))
                      (when (and key (not (sdl:event-repeat-p)))
                        (app-key app key (= type sdl:+key-down+)))))))))

(defun run-loop (app audio)
  (let ((last (sdl:ticks)))
    (loop until (app-quit-p app)
          do (let ((frame-start (sdl:ticks)))
               (handle-events app)
               (let* ((now (sdl:ticks))
                      ;; Cap the step so a stall doesn't drop pieces several rows at once.
                      (dt (min 100 (- now last))))
                 (setf last now)
                 (app-update app dt))
               (update-audio audio app)
               (render-app app)
               ;; Frame limiter in case vsync isn't available.
               (let ((elapsed (- (sdl:ticks) frame-start)))
                 (when (< elapsed 15)
                   (sdl:delay (- 15 elapsed))))))))

(defun main ()
  "Run Block Game."
  (sb-int:with-float-traps-masked (:overflow :invalid :divide-by-zero :inexact :underflow)
    (sdl:init "Block Game" +screen-width+ +screen-height+)
    (unwind-protect
         (let* ((path (scores-path))
                (app (make-app :scores-path path :scores (load-scores path)))
                (audio (start-audio)))
           (run-loop app audio))
      (sdl:shutdown))))

(defun start-in-thread ()
  "Run the game in a background thread, leaving the REPL free. Functions and
methods redefined at the REPL take effect in the running game immediately."
  (sb-thread:make-thread #'main :name "Block Game"))

(defun toplevel ()
  "Entry point of the standalone executable."
  (handler-case (main)
    (sb-sys:interactive-interrupt ()
      (sb-ext:exit :code 130 :abort t))
    (error (e)
      (format *error-output* "Block Game: ~A~%" e)
      (sb-ext:exit :code 1 :abort t)))
  (sb-ext:exit :code 0))
