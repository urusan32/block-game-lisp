;;;; Minimal SDL2 bindings, written directly with SBCL's built-in FFI (sb-alien).
;;;; Only the handful of functions the game needs are bound.

(defpackage #:block-game.sdl
  (:use #:cl #:sb-alien)
  (:nicknames #:sdl)
  (:export #:init #:shutdown #:set-color #:fill-rect #:clear #:present #:ticks #:delay
           #:poll-event #:event-type #:event-key #:event-repeat-p #:+quit+ #:+key-down+ #:+key-up+
           #:open-audio #:queue-audio #:queued-audio-samples #:read-pixels))

(in-package #:block-game.sdl)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (handler-case (load-shared-object "libSDL2-2.0.so.0")
    (error ()
      (load-shared-object "libSDL2.so"))))

;;; Constants

(defconstant +init-audio+ #x10)
(defconstant +init-video+ #x20)
(defconstant +window-centered+ #x2FFF0000)
(defconstant +window-shown+ #x4)
(defconstant +window-resizable+ #x20)
(defconstant +renderer-software+ #x1)
(defconstant +renderer-accelerated+ #x2)
(defconstant +renderer-present-vsync+ #x4)

(defconstant +quit+ #x100)
(defconstant +key-down+ #x300)
(defconstant +key-up+ #x301)

(defparameter *key-names*
  '((13 . :enter) (#x40000058 . :enter) (27 . :escape) (8 . :backspace) (32 . :space)
    (#x4000004F . :right) (#x40000050 . :left) (#x40000051 . :down) (#x40000052 . :up))
  "SDL key codes and the key names the screens use. Letters a-z become characters.")

(defconstant +audio-s16+ #x8010)
(defconstant +event-size+ 56)

;;; Foreign functions

(define-alien-routine ("SDL_Init" %init) int (flags unsigned-int))
(define-alien-routine ("SDL_InitSubSystem" %init-subsystem) int (flags unsigned-int))
(define-alien-routine ("SDL_Quit" %quit) void)
(define-alien-routine ("SDL_GetError" sdl-error) c-string)
(define-alien-routine ("SDL_CreateWindow" %create-window) system-area-pointer
  (title c-string) (x int) (y int) (w int) (h int) (flags unsigned-int))
(define-alien-routine ("SDL_DestroyWindow" %destroy-window) void (window system-area-pointer))
(define-alien-routine ("SDL_CreateRenderer" %create-renderer) system-area-pointer
  (window system-area-pointer) (index int) (flags unsigned-int))
(define-alien-routine ("SDL_DestroyRenderer" %destroy-renderer) void (renderer system-area-pointer))
(define-alien-routine ("SDL_RenderSetLogicalSize" %set-logical-size) int
  (renderer system-area-pointer) (w int) (h int))
(define-alien-routine ("SDL_SetRenderDrawColor" %set-draw-color) int
  (renderer system-area-pointer)
  (r unsigned-char) (g unsigned-char) (b unsigned-char) (a unsigned-char))
(define-alien-routine ("SDL_RenderClear" %render-clear) int (renderer system-area-pointer))
(define-alien-routine ("SDL_RenderFillRect" %render-fill-rect) int
  (renderer system-area-pointer) (rect system-area-pointer))
(define-alien-routine ("SDL_RenderPresent" %render-present) void (renderer system-area-pointer))
(define-alien-routine ("SDL_RenderReadPixels" %render-read-pixels) int
  (renderer system-area-pointer) (rect system-area-pointer) (format unsigned-int)
  (pixels system-area-pointer) (pitch int))
(define-alien-routine ("SDL_PollEvent" %poll-event) int (event system-area-pointer))
(define-alien-routine ("SDL_GetTicks" ticks) unsigned-int)
(define-alien-routine ("SDL_Delay" delay) void (ms unsigned-int))
(define-alien-routine ("SDL_OpenAudioDevice" %open-audio-device) unsigned-int
  (device system-area-pointer) (iscapture int)
  (desired system-area-pointer) (obtained system-area-pointer) (allowed-changes int))
(define-alien-routine ("SDL_CloseAudioDevice" %close-audio-device) void (dev unsigned-int))
(define-alien-routine ("SDL_PauseAudioDevice" %pause-audio-device) void
  (dev unsigned-int) (pause-on int))
(define-alien-routine ("SDL_QueueAudio" %queue-audio) int
  (dev unsigned-int) (data system-area-pointer) (len unsigned-int))
(define-alien-routine ("SDL_GetQueuedAudioSize" %queued-audio-size) unsigned-int
  (dev unsigned-int))

;;; State

(defvar *window* nil)
(defvar *renderer* nil)
(defvar *audio-device* 0)
(defvar *event* nil "Foreign buffer for SDL_Event, allocated by INIT.")
(defvar *rect* nil "Foreign buffer for SDL_Rect, allocated by INIT.")

(defun null-sap-p (sap) (zerop (sb-sys:sap-int sap)))

(defun checked (what sap)
  "SAP, unless it is null, which means the SDL function WHAT failed."
  (if (null-sap-p sap) (error "~A failed: ~A" what (sdl-error)) sap))

(defun init (title width height)
  "Open a window and renderer. Audio is optional: if it fails to start, the
game runs silently."
  (when (minusp (%init +init-video+))
    (error "SDL_Init failed: ~A" (sdl-error)))
  (setf *event* (make-alien (unsigned 8) +event-size+)
        *rect* (make-alien int 4)
        *window* (checked "SDL_CreateWindow"
                          (%create-window title +window-centered+ +window-centered+ width height
                                          (logior +window-shown+ +window-resizable+)))
        *renderer* (checked "SDL_CreateRenderer"
                            (let ((fast (%create-renderer *window* -1 (logior +renderer-accelerated+
                                                                               +renderer-present-vsync+))))
                              (if (null-sap-p fast)
                                  (%create-renderer *window* -1 +renderer-software+)
                                  fast))))
  (%set-logical-size *renderer* width height)
  t)

(defun open-audio (sample-rate)
  "Open a mono signed 16-bit audio device in queue mode. Returns true on success."
  (with-alien ((spec (array (unsigned 8) 32)))
    (let ((sap (alien-sap spec)))
      (dotimes (i 32) (setf (sb-sys:sap-ref-8 sap i) 0))
      (setf (sb-sys:sap-ref-32 sap 0) sample-rate    ; freq
            (sb-sys:sap-ref-16 sap 4) +audio-s16+    ; format
            (sb-sys:sap-ref-8 sap 6) 1               ; channels
            (sb-sys:sap-ref-16 sap 8) 1024)          ; samples (buffer size)
      (unless (minusp (%init-subsystem +init-audio+))
        (setf *audio-device* (%open-audio-device (sb-sys:int-sap 0) 0 sap (sb-sys:int-sap 0) 0))
        (when (plusp *audio-device*)
          (%pause-audio-device *audio-device* 0)
          t)))))

(defun shutdown ()
  (when (plusp *audio-device*)
    (%close-audio-device *audio-device*)
    (setf *audio-device* 0))
  (when *renderer* (%destroy-renderer *renderer*))
  (when *window* (%destroy-window *window*))
  (when *event* (free-alien *event*))
  (when *rect* (free-alien *rect*))
  (setf *renderer* nil *window* nil *event* nil *rect* nil)
  (%quit))

;;; Drawing

(declaim (inline set-color))
(defun set-color (r g b &optional (a 255))
  (%set-draw-color *renderer* r g b a))

(defun fill-rect (x y w h)
  (let ((sap (alien-sap *rect*)))
    (setf (sb-sys:signed-sap-ref-32 sap 0) (round x)
          (sb-sys:signed-sap-ref-32 sap 4) (round y)
          (sb-sys:signed-sap-ref-32 sap 8) (round w)
          (sb-sys:signed-sap-ref-32 sap 12) (round h))
    (%render-fill-rect *renderer* sap)))

(defun clear () (%render-clear *renderer*))
(defun present () (%render-present *renderer*))

(defun read-pixels (width height)
  "Read the current frame as a vector of 32-bit ARGB pixels (for screenshots)."
  (let ((pixels (make-array (* width height) :element-type '(unsigned-byte 32))))
    (sb-sys:with-pinned-objects (pixels)
      ;; SDL_PIXELFORMAT_ARGB8888 = 0x16362004
      (%render-read-pixels *renderer* (sb-sys:int-sap 0) #x16362004
                           (sb-sys:vector-sap pixels) (* 4 width)))
    pixels))

;;; Events

(defun poll-event ()
  "Fetch the next event into the event buffer. Returns true if there was one."
  (plusp (%poll-event (alien-sap *event*))))

(defun event-type ()
  (sb-sys:sap-ref-32 (alien-sap *event*) 0))

(defun event-key ()
  "The key of a keyboard event: a name from *KEY-NAMES*, an upper-case letter or NIL."
  (let ((code (sb-sys:signed-sap-ref-32 (alien-sap *event*) 20)))
    (if (<= (char-code #\a) code (char-code #\z))
        (char-upcase (code-char code))
        (cdr (assoc code *key-names*)))))

(defun event-repeat-p ()
  (plusp (sb-sys:sap-ref-8 (alien-sap *event*) 13)))

;;; Audio

(defun queue-audio (samples)
  "Queue a vector of (signed-byte 16) samples."
  (when (plusp *audio-device*)
    (sb-sys:with-pinned-objects (samples)
      (%queue-audio *audio-device* (sb-sys:vector-sap samples) (* 2 (length samples))))))

(defun queued-audio-samples ()
  (if (plusp *audio-device*)
      (floor (%queued-audio-size *audio-device*) 2)
      0))
