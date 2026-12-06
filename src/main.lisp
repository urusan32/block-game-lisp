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
                       (uiop:pathname-directory-pathname sb-ext:*runtime-pathname*)
                       *project-root*)))

;;; Audio

(defparameter *audio-buffer-ms* 70
  "How much audio to keep queued. Shorter means less delay for sound effects.")

(defun update-audio (mixer app)
  "Play APP's queued sounds and theme on MIXER, which is NIL if there is no audio."
  (let ((sounds (app-drain-sounds app)))
    (when mixer
      (dolist (name sounds)
        (mixer-play mixer name))
      (mixer-set-music mixer (app-theme app))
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
                    (let ((key (sdl:event-key)))
                      (when (and key (not (sdl:event-repeat-p)))
                        (app-key app key (= type sdl:+key-down+)))))))))

(defun run-loop (app mixer)
  (loop with last = (sdl:ticks)
        for frame-start = (sdl:ticks)
        until (app-quit-p app)
        do (handle-events app)
           (let ((now (sdl:ticks)))
             ;; Cap the step so a stall doesn't drop pieces several rows at once.
             (app-update app (min 100 (- now last)))
             (setf last now))
           (update-audio mixer app)
           (render-app app)
           ;; Frame limiter in case vsync isn't available.
           (sdl:delay (max 0 (- 15 (- (sdl:ticks) frame-start))))))

(defun main ()
  "Run Block Game."
  (sb-int:with-float-traps-masked (:overflow :invalid :divide-by-zero :inexact :underflow)
    (sdl:init "Block Game" +screen-width+ +screen-height+)
    (unwind-protect
         (let* ((path (scores-path))
                (app (make-app :scores-path path :scores (load-scores path)))
                (mixer (and (sdl:open-audio +sample-rate+) (start-mixer))))
           (run-loop app mixer))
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
