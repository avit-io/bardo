;;; bardo-prometheus.el --- How a Prometheus is asked, and how far back it keeps  -*- lexical-binding: t; -*-

;;; Commentary:
;; Where a Prometheus is, is a value, said once:
;;
;;   (defconst shop-prometheus
;;     (bardo-in-pod "monitoring" "statefulset/prometheus" "prometheus"))
;;
;; and who has the access to its cluster, as `login' gives it, asks it a query:
;;
;;   (bardo-query shop-prometheus access "sum by (service) (rate(requests_total[1h]))")
;;
;; Which series there are is of who records them, and is not said here.

;;; Code:

(require 'seq)
(require 'url-util)
(require 'concione-verb)

(defun bardo-in-pod (namespace workload container)
  "The Prometheus of CONTAINER of WORKLOAD, as statefulset/NAME, in NAMESPACE.
It is asked from inside, at localhost:9090, with the wget of its image.  Exec
goes by the kubelet, as logs do: the control plane need not reach the pod."
  `("--namespace" ,namespace "exec" ,workload "--container" ,container "--"))

(defun bardo--prometheus (where access path)
  "What Prometheus WHERE answers at PATH, its data.
ACCESS is a kubeconfig, which kubectl reads on its standard input."
  (let ((answer (json-parse-string
                 (concione-ask
                  (concione-input access `("kubectl" "--kubeconfig" "/dev/stdin" ,@where
                                           "wget" "-qO-" ,(concat "http://localhost:9090" path))))
                 :object-type 'alist :array-type 'list)))
    (unless (equal (alist-get 'status answer) "success")
      (concione-fail (format "prometheus: %s" (or (alist-get 'error answer) "no answer"))))
    (alist-get 'data answer)))

(defun bardo-query (where access query)
  "The vector that QUERY gives now: the samples, (LABELS . VALUE), LABELS an alist.
It asks Prometheus WHERE, a `bardo-in-pod', with ACCESS.  A sample that is no
number, as NaN where there was nothing to divide by, is not known, and is left
out: it is not 0."
  (seq-keep (lambda (sample)
              (let ((value (cadr (alist-get 'value sample))))
                (and (string-match-p "\\`[-+0-9.e]+\\'" value)
                     (cons (alist-get 'metric sample) (string-to-number value)))))
            (alist-get 'result (bardo--prometheus where access
                                                  (concat "/api/v1/query?query=" (url-hexify-string query))))))

(defun bardo-by (label samples)
  "SAMPLES by LABEL, a symbol: an alist from its text to the value."
  (seq-map (pcase-lambda (`(,labels . ,value)) (cons (alist-get label labels) value)) samples))

(defun bardo-horizon (where)
  "The verb `horizon' of the Prometheus WHERE, for `concione-verb-main'."
  (cons '(:name "horizon" :interface "1.0" :autonomy read
          :doc "How far back Prometheus keeps its series, as 7d: the longest window to ask for."
          :asks ((access string :doc "the access to the cluster of Prometheus, as login gives it" :secret t))
          :gives string
          :keeps "it is what Prometheus says now")
        (lambda (pairs _input)
          (pcase (alist-get 'storage.tsdb.retention.time
                            (bardo--prometheus where (alist-get 'access pairs) "/api/v1/status/flags"))
            ((and time (pred stringp) (guard (not (string-empty-p time)))) time)
            (_ (concione-fail "horizon: prometheus does not say how long it keeps"))))))

(defun bardo-checked (verb pairs checks)
  "Nothing if each of CHECKS holds of PAIRS, else VERB fails as a wrong call.
A check is (WORD TEST WHAT): TEST is asked the value of WORD, and WHAT is said
of what it should be."
  (pcase-dolist (`(,word ,test ,what) checks)
    (unless (funcall test (alist-get word pairs))
      (concione-fail (format "%s: %s %s is not one: %s" verb word (alist-get word pairs) what) 2))))

(defconst bardo-window
  (list 'window (lambda (text) (string-match-p "\\`[1-9][0-9]*[mhdw]\\'" text))
        "a number and m, h, d or w, as 7d")
  "The word `window', as a check of `bardo-checked'.")

(provide 'bardo-prometheus)
;;; bardo-prometheus.el ends here
