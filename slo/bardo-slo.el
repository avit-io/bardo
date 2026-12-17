;;; bardo-slo.el --- The budget of a promise, and the traffic of the services: RED  -*- lexical-binding: t; -*-

;;; Commentary:
;; A burn is the error of a promise over a window against its budget, over the same window:
;; `bardo-burn'.
;;
;; RED is of every service behind one frontier, as who observes the traffic sees it:
;; `bardo-busy' the rate, `bardo-failing' the errors, `bardo-slow' the duration.  Each is what
;; a verb gives, of its words as it has them, PAIRS; of where Prometheus is, a
;; `bardo-in-pod'; and of FRONTIER, a function of nothing that gives a plist:
;;
;;   (:requests SERIES :code LABEL :duration SERIES :label LABEL :select SELECTOR)
;;
;; the first three are of the observer, `bardo-traefik' or `bardo-nginx'; LABEL names the
;; service, and SELECTOR keeps the series that count.  Both are of who calls:
;;
;;   (defun shop-busy (pairs _input)
;;     (bardo-busy pairs shop-prometheus
;;                 (lambda () `(:label "service" :select "job=\"edge\"" ,@bardo-traefik))))
;;
;; FRONTIER is asked after the words are found right: a wrong call asks nothing.

;;; Code:

(require 'map)
(require 'seq)
(require 'subr-x)
(require 'concione-verb)
(require 'bardo-prometheus)

(defun bardo--round (number decimals)
  "NUMBER to DECIMALS."
  (let ((unit (expt 10.0 decimals))) (/ (round (* unit number)) unit)))

(defun bardo-burn (error budget)
  "How much of BUDGET is spent by ERROR, both from 0 to 1: (:burn BURN :left LEFT).
BURN 1 spends exactly the budget of the window that ERROR is of; LEFT is 1
minus it.  Both are nil if ERROR is, or if there is no budget: not known."
  (let ((burn (and error (> budget 0) (/ error (float budget)))))
    (list :burn (and burn (bardo--round burn 2))
          :left (and burn (bardo--round (- 1 burn) 2)))))

(defconst bardo-traefik
  '(:requests "traefik_service_requests_total" :code "code"
    :duration "traefik_service_request_duration_seconds_bucket")
  "The series of Traefik: the requests, the label of their code, their duration.")

(defconst bardo-nginx
  '(:requests "nginx_ingress_controller_requests" :code "status"
    :duration "nginx_ingress_controller_request_duration_seconds_bucket")
  "The series of ingress-nginx, as `bardo-traefik's of Traefik.")

(defun bardo--seconds (text)
  "The seconds of TEXT, a latency as 200ms or 1s; nil if it is not one."
  (when (string-match "\\`\\([0-9]+\\)\\(ms\\|s\\)\\'" text)
    (/ (string-to-number (match-string 1 text)) (if (equal (match-string 2 text) "ms") 1000.0 1))))

(defun bardo--share (text)
  "The share of TEXT, a percentage as 1% or 0.5%; nil if it is not one."
  (when (string-match "\\`\\([0-9]+\\(?:\\.[0-9]+\\)?\\)%\\'" text)
    (/ (string-to-number (match-string 1 text)) 100.0)))

(defun bardo--services (where access frontier query)
  "What QUERY gives by service of FRONTIER, an alist.
WHERE and ACCESS are those of `bardo-query'."
  (bardo-by (intern (plist-get frontier :label)) (bardo-query where access query)))

(defun bardo-busy (pairs where frontier)
  "The requests a second of each service over a window, and the same a week before.
PAIRS has `window' and `access'; see the commentary for WHERE and FRONTIER.
It gives (:window :services), each (:service :rps :before-rps :change)."
  (bardo-checked "busy" pairs (list bardo-window))
  (let-alist pairs
    (pcase-let* ((frontier (funcall frontier))
                 ((map :label :requests :select) frontier)
                 (rate (lambda (offset)
                         (bardo--services
                          where .access frontier
                          (format "sum by (%s) (rate(%s{%s}[%s]%s))" label requests select .window offset))))
                 (now (funcall rate ""))
                 (before (funcall rate " offset 7d")))
      (list :window .window
            :services
            (seq-sort-by
             (lambda (service) (plist-get service :rps)) #'>
             (seq-map (lambda (name)
                        (let ((rps (alist-get name now 0 nil #'equal))
                              (then (alist-get name before nil nil #'equal)))
                          (list :service name :rps (bardo--round rps 3)
                                :before-rps (and then (bardo--round then 3))
                                :change (and then (> then 0)
                                             (bardo--round (1- (/ rps (float then))) 3)))))
                      (seq-uniq (append (mapcar #'car now) (mapcar #'car before)))))))))

(defun bardo-failing (pairs where frontier)
  "The services whose share of answers 5xx is over a share, over a window.
PAIRS has `over', a percentage; `least', the requests a second below which a
service is not counted; `window' and `access'.  See the commentary for WHERE
and FRONTIER.  It gives (:over :least-rps :window :count :services), each
\(:service :errors-share :errors-rps :rps)."
  (bardo-checked "failing" pairs
                 (list bardo-window
                       (list 'over #'bardo--share "a percentage, as 1% or 0.5%")
                       (list 'least (lambda (text) (string-match-p "\\`[0-9]+\\(\\.[0-9]+\\)?\\'" text))
                             "requests a second, as 0.1")))
  (let-alist pairs
    (pcase-let* ((frontier (funcall frontier))
                 ((map :label :requests :code :select) frontier)
                 (rate (lambda (select)
                         (bardo--services
                          where .access frontier
                          (format "sum by (%s) (rate(%s{%s}[%s]))" label requests select .window))))
                 (errors (funcall rate (format "%s, %s=~\"5..\"" select code)))
                 (all (funcall rate select))
                 (failing
                  (seq-keep (pcase-lambda (`(,name . ,bad))
                              (let ((rps (alist-get name all 0 nil #'equal)))
                                (and (>= rps (string-to-number .least)) (> rps 0)
                                     (> (/ bad (float rps)) (bardo--share .over))
                                     (list :service name :errors-share (bardo--round (/ bad (float rps)) 3)
                                           :errors-rps (bardo--round bad 3) :rps (bardo--round rps 3)))))
                            errors)))
      (list :over .over :least-rps (string-to-number .least) :window .window
            :count (length failing)
            :services (seq-sort-by (lambda (service) (plist-get service :errors-rps)) #'> failing)))))

(defun bardo-slow (pairs where frontier)
  "The services whose latency at a quantile is over a latency, over a window.
PAIRS has `quantile', `over', `window' and `access'; see the commentary for
WHERE and FRONTIER.  It gives (:quantile :over :window :count :services), each
\(:service :latency-seconds)."
  (bardo-checked "slow" pairs
                 (list bardo-window
                       (list 'over #'bardo--seconds "a number and ms or s, as 200ms")
                       (list 'quantile (lambda (text) (< 0 (string-to-number text) 1))
                             "a number between 0 and 1, as 0.99")))
  (let-alist pairs
    (pcase-let* ((frontier (funcall frontier))
                 ((map :label :duration :select) frontier)
                 (slow (bardo--services
                        where .access frontier
                        (format "histogram_quantile(%s, sum by (le, %s) (rate(%s{%s}[%s]))) > %s"
                                (string-to-number .quantile) label duration select .window
                                (bardo--seconds .over)))))
      (list :quantile (string-to-number .quantile) :over .over :window .window :count (length slow)
            :services (seq-sort-by (lambda (service) (plist-get service :latency-seconds)) #'>
                                   (seq-map (pcase-lambda (`(,name . ,latency))
                                              (list :service name :latency-seconds (bardo--round latency 3)))
                                            slow))))))

(provide 'bardo-slo)
;;; bardo-slo.el ends here
