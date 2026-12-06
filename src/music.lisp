(in-package #:block-game)

;;; Original compositions for Block Game. Durations are in beats (1 = a
;;; quarter note). Each voice is (WAVE [:duty D] [:volume V] notes...).

;;; Menu theme: a relaxed loop in C major.
;;; Chords: C | Am | F | G | C | Am | Dm | G
(deftheme *menu-theme* (:tempo 100)
  (:square :duty 0.25 :volume 0.10
   (e5 1) (g5 1) (c6 3/2) (b5 1/2)
   (a5 2) (e5 1) (c5 1)
   (f5 1) (a5 1) (c6 1) (a5 1)
   (g5 3) (r 1)
   (e5 1/2) (f5 1/2) (g5 1) (c6 1) (e6 1)
   (d6 1) (c6 1) (a5 2)
   (f5 1) (a5 1) (d6 1) (c6 1)
   (b5 2) (g5 1) (d5 1))
  (:square :duty 0.5 :volume 0.04
   (e4 4) (c4 4) (a4 4) (b4 4)
   (g4 4) (e4 4) (f4 4) (d4 4))
  (:triangle :volume 0.22
   (c3 1) (g3 1) (e3 1) (g3 1)
   (a2 1) (e3 1) (c3 1) (e3 1)
   (f2 1) (c3 1) (a2 1) (c3 1)
   (g2 1) (d3 1) (b2 1) (d3 1)
   (c3 1) (g3 1) (e3 1) (g3 1)
   (a2 1) (e3 1) (c3 1) (e3 1)
   (d3 1) (a3 1) (f3 1) (a3 1)
   (g2 1) (d3 1) (b2 1) (d3 1)))

;;; Gameplay theme: a driving loop in A minor, two 8-bar sections.
;;; A: Am | F | C | G | Am | F | G | E     B: C | G | Am | Em | F | C | Dm | E
(deftheme *game-theme* (:tempo 150)
  (:square :duty 0.5 :volume 0.09
   ;; A section
   (e5 1/2) (a5 1/2) (c6 1/2) (b5 1/2) (a5 1) (e5 1)
   (f5 1/2) (a5 1/2) (c6 1) (a5 1/2) (f5 1/2) (a5 1)
   (g5 1/2) (e5 1/2) (c5 1/2) (e5 1/2) (g5 1) (c6 1)
   (b5 1/2) (a5 1/2) (g5 1/2) (d5 1/2) (g5 2)
   (c6 1/2) (b5 1/2) (a5 1/2) (e5 1/2) (a5 1) (c6 1)
   (d6 1/2) (c6 1/2) (a5 1/2) (f5 1/2) (a5 1) (c6 1/2) (d6 1/2)
   (b5 1) (g5 1/2) (a5 1/2) (b5 1) (d6 1)
   (e6 1) (d6 1/2) (b5 1/2) (g#5 2)
   ;; B section
   (e6 1) (g6 1) (e6 1/2) (d6 1/2) (c6 1)
   (d6 1) (b5 1) (g5 1) (b5 1)
   (c6 1/2) (d6 1/2) (e6 1) (a5 1) (c6 1)
   (b5 2) (g5 1) (e5 1)
   (a5 1/2) (c6 1/2) (f6 1) (e6 1/2) (d6 1/2) (c6 1)
   (g5 1/2) (c6 1/2) (e6 1) (d6 1/2) (c6 1/2) (g5 1)
   (f5 1/2) (a5 1/2) (d6 1) (c6 1/2) (b5 1/2) (a5 1)
   (g#5 1) (b5 1) (e6 1) (r 1))
  (:square :duty 0.25 :volume 0.035
   (c5 2) (e5 2)  (a4 2) (c5 2)  (g4 2) (e4 2)  (b4 2) (d5 2)
   (c5 2) (e5 2)  (a4 2) (c5 2)  (b4 2) (d5 2)  (g#4 2) (b4 2)
   (e5 2) (g5 2)  (d5 2) (b4 2)  (e5 2) (c5 2)  (g4 2) (b4 2)
   (a4 2) (c5 2)  (g4 2) (e4 2)  (f4 2) (a4 2)  (g#4 2) (b4 2))
  (:triangle :volume 0.25
   (:repeat 4 (a2 1/2) (a3 1/2))
   (:repeat 4 (f2 1/2) (f3 1/2))
   (:repeat 4 (c3 1/2) (c4 1/2))
   (:repeat 4 (g2 1/2) (g3 1/2))
   (:repeat 4 (a2 1/2) (a3 1/2))
   (:repeat 4 (f2 1/2) (f3 1/2))
   (:repeat 4 (g2 1/2) (g3 1/2))
   (:repeat 4 (e2 1/2) (e3 1/2))
   (:repeat 4 (c3 1/2) (c4 1/2))
   (:repeat 4 (g2 1/2) (g3 1/2))
   (:repeat 4 (a2 1/2) (a3 1/2))
   (:repeat 4 (e2 1/2) (e3 1/2))
   (:repeat 4 (f2 1/2) (f3 1/2))
   (:repeat 4 (c3 1/2) (c4 1/2))
   (:repeat 4 (d3 1/2) (d4 1/2))
   (:repeat 4 (e2 1/2) (e3 1/2))))

;;; Sound effects. At tempo 120 one beat is 500 ms, so 1/32 is about 16 ms.

(defsound :move (:wave :square :duty 0.5 :volume 0.08)
  (c6 1/32))

(defsound :rotate (:wave :square :duty 0.25 :volume 0.09)
  (g5 1/32) (d6 1/32))

(defsound :lock (:wave :triangle :volume 0.35)
  (:slide g3 c3 1/8))

(defsound :clear (:wave :square :duty 0.25 :volume 0.18)
  (e5 1/16) (a5 1/16) (e6 1/8))

(defsound :clear-four (:wave :square :duty 0.25 :volume 0.18)
  (c5 1/16) (e5 1/16) (g5 1/16) (c6 1/16) (e6 1/16) (g6 1/16) (c7 1/4))

(defsound :level-up (:wave :square :duty 0.5 :volume 0.16)
  (g5 1/16) (b5 1/16) (d6 1/16) (g6 1/8) (r 1/16) (d6 1/16) (g6 1/4))

(defsound :game-over (:wave :square :duty 0.5 :volume 0.16 :tempo 100)
  (g4 1/4) (r 1/8) (e4 1/4) (r 1/8) (c4 1/4) (r 1/8) (:slide g3 c3 1))
