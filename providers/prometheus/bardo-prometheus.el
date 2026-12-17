;;; bardo-prometheus.el --- How a Prometheus is asked, and how far back it keeps  -*- lexical-binding: t; -*-

;;; Commentary:
;; How a Prometheus is reached is of who calls: a function of the access and of a path, that
;; gives what it answers there.  In a pod, it is of `bardo-kubernetes':
;;
;;   (defconst shop-prometheus
;;     (bardo-kubernetes-http "monitoring" "statefulset/prometheus" "prometheus" 9090))
;;
;; and who has the access, as `login' gives it, asks it a query:
;;
;;   (bardo-prometheus-query shop-prometheus access "sum by (service) (rate(requests_total[1h]))")
;;
;; Which series there are is of who records them, and is not said here.

;;; Code:

(require 'seq)
(require 'url-util)
(require 'concione-verb)

(defun bardo-prometheus--data (where access path)
  "What Prometheus WHERE answers at PATH, its data; with ACCESS it is reached."
  (let ((answer (json-parse-string (funcall where access path) :object-type 'alist :array-type 'list)))
    (unless (equal (alist-get 'status answer) "success")
      (concione-fail (format "prometheus: %s" (or (alist-get 'error answer) "no answer"))))
    (alist-get 'data answer)))

(defun bardo-prometheus-query (where access query)
  "The vector that QUERY gives now: the samples, (LABELS . VALUE), LABELS an alist.
It asks Prometheus WHERE, reached with ACCESS.  A sample that is no number, as
NaN where there was nothing to divide by, is not known, and is left out: it is
not 0."
  (seq-keep (lambda (sample)
              (let ((value (cadr (alist-get 'value sample))))
                (and (string-match-p "\\`[-+0-9.e]+\\'" value)
                     (cons (alist-get 'metric sample) (string-to-number value)))))
            (alist-get 'result (bardo-prometheus--data where access
                                                       (concat "/api/v1/query?query=" (url-hexify-string query))))))

(defun bardo-prometheus-by (label samples)
  "SAMPLES by LABEL, a symbol: an alist from its text to the value."
  (seq-map (pcase-lambda (`(,labels . ,value)) (cons (alist-get label labels) value)) samples))

(defun bardo-prometheus-horizon (where)
  "The verb `horizon' of the Prometheus WHERE, for `concione-verb-main'."
  (cons '(:name "horizon" :interface "1.0" :autonomy read
          :doc "How far back Prometheus keeps its series, as 7d: the longest window to ask for."
          :asks ((access string :doc "the access to the cluster of Prometheus, as login gives it" :secret t))
          :gives string
          :keeps "it is what Prometheus says now")
        (lambda (pairs _input)
          (pcase (alist-get 'storage.tsdb.retention.time
                            (bardo-prometheus--data where (alist-get 'access pairs) "/api/v1/status/flags"))
            ((and time (pred stringp) (guard (not (string-empty-p time)))) time)
            (_ (concione-fail "horizon: prometheus does not say how long it keeps"))))))

(defun bardo-prometheus-window (verb text)
  "TEXT, a window as 7d; if it is not one, VERB, its name, ends as a wrong call."
  (if (string-match-p "\\`[1-9][0-9]*[mhdw]\\'" text) text
    (concione-fail (format "%s: window %s is not one: a number and m, h, d or w, as 7d" verb text) 2)))

(provide 'bardo-prometheus)
;;; bardo-prometheus.el ends here
