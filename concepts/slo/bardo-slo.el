;;; bardo-slo.el --- The budget of a promise, and how fast it is spent  -*- lexical-binding: t; -*-

;;; Commentary:
;; A burn is the error of a promise over a window against its budget, over the same window.
;; Who measured the error, and how, is not asked:
;;
;;   (bardo-slo-burn 0.0004 0.001)  ; (:burn 0.4 :left 0.6)

;;; Code:

(defun bardo-slo--round (number)
  "NUMBER to two decimals."
  (/ (round (* 100.0 number)) 100.0))

(defun bardo-slo-burn (error budget)
  "How much of BUDGET is spent by ERROR, both from 0 to 1: (:burn BURN :left LEFT).
BURN 1 spends exactly the budget of the window that ERROR is of; LEFT is 1
minus it.  Both are nil if ERROR is, or if there is no budget: not known."
  (let ((burn (and error (> budget 0) (/ error (float budget)))))
    (list :burn (and burn (bardo-slo--round burn))
          :left (and burn (bardo-slo--round (- 1 burn))))))

(provide 'bardo-slo)
;;; bardo-slo.el ends here
