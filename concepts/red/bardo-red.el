;;; bardo-red.el --- The traffic of the services, RED: rate, errors, duration  -*- lexical-binding: t; -*-

;;; Commentary:
;; RED is of every service behind one frontier, as who observes the traffic sees it:
;; `bardo-red-busy' the rate, `bardo-red-failing' the errors, `bardo-red-slow' the duration.
;; Each is what a verb gives, of its words as it has them, PAIRS; of WHERE, how Prometheus is
;; reached (`bardo-prometheus-query'); and of FRONTIER, a function of nothing that gives a plist:
;;
;;   (:requests SERIES :code LABEL :duration SERIES :label LABEL :select SELECTOR)
;;
;; the first three are of the observer, `bardo-red-traefik' or `bardo-red-nginx'; LABEL names the
;; service, and SELECTOR keeps the series that count.  Both are of who calls:
;;
;;   (defun shop-busy (pairs _input)
;;     (bardo-red-busy pairs shop-prometheus
;;                     (lambda () `(:label "service" :select "job=\"edge\"" ,@bardo-red-traefik))))
;;
;; FRONTIER is asked after the words are found right: a wrong call asks nothing.

;;; Code:

(require 'map)
(require 'seq)
(require 'subr-x)
(require 'concione-verb)
(require 'bardo-prometheus)

(defun bardo-red--round (number decimals)
  "NUMBER to DECIMALS."
  (let ((unit (expt 10.0 decimals))) (/ (round (* unit number)) unit)))

(defconst bardo-red-traefik
  '(:requests "traefik_service_requests_total" :code "code"
    :duration "traefik_service_request_duration_seconds_bucket")
  "The series of Traefik: the requests, the label of their code, their duration.")

(defconst bardo-red-nginx
  '(:requests "nginx_ingress_controller_requests" :code "status"
    :duration "nginx_ingress_controller_request_duration_seconds_bucket")
  "The series of ingress-nginx, as `bardo-red-traefik's of Traefik.")

(defun bardo-red--seconds (text)
  "The seconds of TEXT, a latency as 200ms or 1s; nil if it is not one."
  (when (string-match "\\`\\([0-9]+\\)\\(ms\\|s\\)\\'" text)
    (/ (string-to-number (match-string 1 text)) (if (equal (match-string 2 text) "ms") 1000.0 1))))

(defun bardo-red--share (text)
  "The share of TEXT, a percentage as 1% or 0.5%; nil if it is not one."
  (when (string-match "\\`\\([0-9]+\\(?:\\.[0-9]+\\)?\\)%\\'" text)
    (/ (string-to-number (match-string 1 text)) 100.0)))

(defun bardo-red--checked (verb pairs checks)
  "Nothing if each of CHECKS holds of PAIRS, else VERB fails as a wrong call.
A check is (WORD TEST WHAT): TEST is asked the value of WORD, and WHAT is said
of what it should be."
  (pcase-dolist (`(,word ,test ,what) checks)
    (unless (funcall test (alist-get word pairs))
      (concione-fail (format "%s: %s %s is not one: %s" verb word (alist-get word pairs) what) 2))))

(defun bardo-red--services (where access frontier query)
  "What QUERY gives by service of FRONTIER, an alist.
WHERE and ACCESS are those of `bardo-prometheus-query'."
  (bardo-prometheus-by (intern (plist-get frontier :label)) (bardo-prometheus-query where access query)))

(defun bardo-red-busy (pairs where frontier)
  "The requests a second of each service over a window, and the same a week before.
PAIRS has `window' and `access'; see the commentary for WHERE and FRONTIER.
It gives (:window :services), each (:service :rps :before-rps :change)."
  (bardo-prometheus-window "busy" (alist-get 'window pairs))
  (let-alist pairs
    (pcase-let* ((frontier (funcall frontier))
                 ((map :label :requests :select) frontier)
                 (rate (lambda (offset)
                         (bardo-red--services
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
                          (list :service name :rps (bardo-red--round rps 3)
                                :before-rps (and then (bardo-red--round then 3))
                                :change (and then (> then 0)
                                             (bardo-red--round (1- (/ rps (float then))) 3)))))
                      (seq-uniq (append (mapcar #'car now) (mapcar #'car before)))))))))

(defun bardo-red-failing (pairs where frontier)
  "The services whose share of answers 5xx is over a share, over a window.
PAIRS has `over', a percentage; `least', the requests a second below which a
service is not counted; `window' and `access'.  See the commentary for WHERE
and FRONTIER.  It gives (:over :least-rps :window :count :services), each
\(:service :errors-share :errors-rps :rps)."
  (bardo-prometheus-window "failing" (alist-get 'window pairs))
  (bardo-red--checked "failing" pairs
                 (list (list 'over #'bardo-red--share "a percentage, as 1% or 0.5%")
                       (list 'least (lambda (text) (string-match-p "\\`[0-9]+\\(\\.[0-9]+\\)?\\'" text))
                             "requests a second, as 0.1")))
  (let-alist pairs
    (pcase-let* ((frontier (funcall frontier))
                 ((map :label :requests :code :select) frontier)
                 (rate (lambda (select)
                         (bardo-red--services
                          where .access frontier
                          (format "sum by (%s) (rate(%s{%s}[%s]))" label requests select .window))))
                 (errors (funcall rate (format "%s, %s=~\"5..\"" select code)))
                 (all (funcall rate select))
                 (failing
                  (seq-keep (pcase-lambda (`(,name . ,bad))
                              (let ((rps (alist-get name all 0 nil #'equal)))
                                (and (>= rps (string-to-number .least)) (> rps 0)
                                     (> (/ bad (float rps)) (bardo-red--share .over))
                                     (list :service name :errors-share (bardo-red--round (/ bad (float rps)) 3)
                                           :errors-rps (bardo-red--round bad 3) :rps (bardo-red--round rps 3)))))
                            errors)))
      (list :over .over :least-rps (string-to-number .least) :window .window
            :count (length failing)
            :services (seq-sort-by (lambda (service) (plist-get service :errors-rps)) #'> failing)))))

(defun bardo-red-slow (pairs where frontier)
  "The services whose latency at a quantile is over a latency, over a window.
PAIRS has `quantile', `over', `window' and `access'; see the commentary for
WHERE and FRONTIER.  It gives (:quantile :over :window :count :services), each
\(:service :latency-seconds)."
  (bardo-prometheus-window "slow" (alist-get 'window pairs))
  (bardo-red--checked "slow" pairs
                 (list (list 'over #'bardo-red--seconds "a number and ms or s, as 200ms")
                       (list 'quantile (lambda (text) (< 0 (string-to-number text) 1))
                             "a number between 0 and 1, as 0.99")))
  (let-alist pairs
    (pcase-let* ((frontier (funcall frontier))
                 ((map :label :duration :select) frontier)
                 (slow (bardo-red--services
                        where .access frontier
                        (format "histogram_quantile(%s, sum by (le, %s) (rate(%s{%s}[%s]))) > %s"
                                (string-to-number .quantile) label duration select .window
                                (bardo-red--seconds .over)))))
      (list :quantile (string-to-number .quantile) :over .over :window .window :count (length slow)
            :services (seq-sort-by (lambda (service) (plist-get service :latency-seconds)) #'>
                                   (seq-map (pcase-lambda (`(,name . ,latency))
                                              (list :service name :latency-seconds (bardo-red--round latency 3)))
                                            slow))))))

(provide 'bardo-red)
;;; bardo-red.el ends here
