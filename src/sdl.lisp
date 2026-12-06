;;;; Minimal SDL2 bindings, written directly with SBCL's built-in FFI (sb-alien).
;;;; Only the handful of functions the game needs are bound.

(defpackage #:block-game.sdl
  (:use #:cl #:sb-alien)
  (:nicknames #:sdl)
  (:export #:init #:shutdown #:window #:renderer
           #:set-color #:fill-rect #:clear #:present #:ticks #:delay
           #:poll-event #:event-type #:event-key #:event-repeat-p
           #:+quit+ #:+key-down+ #:+key-up+
           #:+key-right+ #:+key-left+ #:+key-down-arrow+ #:+key-up-arrow+
           #:+key-return+ #:+key-kp-enter+ #:+key-escape+ #:+key-backspace+ #:+key-space+
           #:open-audio #:queue-audio #:queued-audio-samples #:audio-device
           #:read-pixels #:sdl-error))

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

(defconstant +key-return+ 13)
(defconstant +key-escape+ 27)
(defconstant +key-backspace+ 8)
(defconstant +key-space+ 32)
(defconstant +key-right+ #x4000004F)
(defconstant +key-left+ #x40000050)
(defconstant +key-down-arrow+ #x40000051)
(defconstant +key-up-arrow+ #x40000052)
(defconstant +key-kp-enter+ #x40000058)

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

(defun window () *window*)
(defun renderer () *renderer*)
(defun audio-device () *audio-device*)

(defun null-sap-p (sap) (zerop (sb-sys:sap-int sap)))

(defun init (title width height)
  "Open a window and renderer. Audio is optional: if it fails to start, the
game runs silently."
  (when (minusp (%init +init-video+))
    (error "SDL_Init failed: ~A" (sdl-error)))
  (setf *event* (make-alien (unsigned 8) +event-size+)
        *rect* (make-alien int 4))
  (let ((window (%create-window title +window-centered+ +window-centered+ width height
                                (logior +window-shown+ +window-resizable+))))
    (when (null-sap-p window)
      (error "SDL_CreateWindow failed: ~A" (sdl-error)))
    (setf *window* window)
    (let ((renderer (%create-renderer window -1 (logior +renderer-accelerated+
                                                         +renderer-present-vsync+))))
      (when (null-sap-p renderer)
        (setf renderer (%create-renderer window -1 +renderer-software+)))
      (when (null-sap-p renderer)
        (error "SDL_CreateRenderer failed: ~A" (sdl-error)))
      (setf *renderer* renderer)
      (%set-logical-size renderer width height)))
  t)

(defun open-audio (sample-rate)
  "Open a mono signed 16-bit audio device in queue mode. Returns true on success."
  (when (minusp (%init-subsystem +init-audio+))
    (return-from open-audio nil))
  (let* ((spec (make-alien (unsigned 8) 32))
         (sap (alien-sap spec)))
    (unwind-protect
         (progn
           (dotimes (i 32) (setf (sb-sys:sap-ref-8 sap i) 0))
           (setf (sb-sys:sap-ref-32 sap 0) sample-rate    ; freq
                 (sb-sys:sap-ref-16 sap 4) +audio-s16+    ; format
                 (sb-sys:sap-ref-8 sap 6) 1               ; channels
                 (sb-sys:sap-ref-16 sap 8) 1024)          ; samples (buffer size)
           (let ((dev (%open-audio-device (sb-sys:int-sap 0) 0 sap (sb-sys:int-sap 0) 0)))
             (when (plusp dev)
               (setf *audio-device* dev)
               (%pause-audio-device dev 0)
               t)))
      (free-alien spec))))

(defun shutdown ()
  (when (plusp *audio-device*)
    (%close-audio-device *audio-device*)
    (setf *audio-device* 0))
  (when *renderer* (%destroy-renderer *renderer*) (setf *renderer* nil))
  (when *window* (%destroy-window *window*) (setf *window* nil))
  (when *event* (free-alien *event*) (setf *event* nil))
  (when *rect* (free-alien *rect*) (setf *rect* nil))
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
  "The key code (SDL_Keycode) of a keyboard event."
  (sb-sys:signed-sap-ref-32 (alien-sap *event*) 20))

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
