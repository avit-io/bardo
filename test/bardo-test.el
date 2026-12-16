;;; bardo-test.el --- The verbs of the bard, as tests  -*- lexical-binding: t; -*-

;;; Commentary:
;; With no world: what the commands answer is declared.

;;; Code:

(require 'ert)
(require 'bardo-aws)
(require 'bardo-azure)
(require 'bardo-slo)

(defconst bardo-test--arn "arn:aws:eks:eu-west-1:1234:cluster/shop-blue")
(defconst bardo-test--aks
  "resourceGroups/shop-rg/providers/Microsoft.ContainerService/managedClusters/shop-aks")

(defconst bardo-test--world
  '(:commands
    ((("aws" "ecr" "get-login-password" "--region" "eu-west-1") . (ok "PASS\n"))
     (("aws" "eks" "describe-cluster" "--region" "eu-west-1" "--name" "shop-blue"
       "--query" "cluster.{server: endpoint, ca: certificateAuthority.data}" "--output" "json")
      . (ok "{\"server\": \"https://k.example\", \"ca\": \"Q0E=\"}\n"))
     (("aws" "eks" "get-token" "--region" "eu-west-1" "--cluster-name" "shop-blue"
       "--query" "status.token" "--output" "text")
      . (ok "k8s-aws-v1.TOKEN\n"))
     (("az" "aks" "get-credentials" "--resource-group" "shop-rg" "--name" "shop-aks" "--file" "-")
      . (ok "apiVersion: v1\nkind: Config\n"))
     (("az" "aks" "get-credentials" "--resource-group" "shop-rg" "--name" "shop-aks"
       "--subscription" "0000-1111" "--file" "-")
      . (ok "apiVersion: v1\n")))))

(defun bardo-test--login (ways to)
  "What `login' by WAYS gives for the place TO: (OUT ERR CODE)."
  (pcase-let ((`(,verb . ,function) (apply #'bardo-login ways)))
    (concione-verb-try verb function (list (concat "to=" to)) bardo-test--world nil)))

(ert-deftest bardo-a-registry-gives-its-password ()
  (dolist (to '("1234.dkr.ecr.eu-west-1.amazonaws.com/shop-api" "1234.dkr.ecr.eu-west-1.amazonaws.com"))
    (should (equal (bardo-test--login (list bardo-eks bardo-ecr) to) '("\"PASS\"\n" "" 0)))))

(ert-deftest bardo-a-cluster-of-eks-gives-a-kubeconfig-on-one-line ()
  (pcase-let* ((`(,out ,err ,code) (bardo-test--login (list bardo-eks) bardo-test--arn))
               (config (json-parse-string (read out) :object-type 'alist)))
    (should (equal (list err code) '("" 0)))
    (should (= (seq-count (lambda (c) (eq c ?\n)) out) 1))
    (let-alist config
      (should (equal .current-context bardo-test--arn))
      (should (equal (let-alist (aref .clusters 0) .cluster.server) "https://k.example"))
      (should (equal (let-alist (aref .users 0) .user.token) "k8s-aws-v1.TOKEN")))))

(ert-deftest bardo-a-cluster-of-aks-gives-the-kubeconfig-of-az ()
  (should (equal (bardo-test--login (list bardo-aks) bardo-test--aks)
                 '("\"apiVersion: v1\\nkind: Config\"\n" "" 0)))
  (should (equal (bardo-test--login (list bardo-aks) (concat "/subscriptions/0000-1111/" bardo-test--aks))
                 '("\"apiVersion: v1\"\n" "" 0))))

(ert-deftest bardo-login-takes-the-places-it-says-and-no-other ()
  (let ((interface (car (bardo-login bardo-ecr bardo-eks))))
    (should (equal (plist-get interface :asks)
                   '((to string :doc "the place to enter: an ECR registry, REGISTRY/NAME, or an EKS cluster, its ARN"))))
    (should (plist-get interface :secret)))
  (pcase-let ((`(,out ,err ,code) (bardo-test--login (list bardo-ecr) bardo-test--aks)))
    (should (equal (list out code) '("" 2)))
    (should (string-search "it takes an ECR registry, REGISTRY/NAME" err))))

(defconst bardo-test--where (bardo-in-pod "monitoring" "statefulset/prometheus" "prometheus"))

(defun bardo-test--prometheus (path data)
  "The command that asks Prometheus PATH with the access KUBE, answered with DATA, JSON."
  `((input "KUBE" ("kubectl" "--kubeconfig" "/dev/stdin" "--namespace" "monitoring" "exec"
                   "statefulset/prometheus" "--container" "prometheus" "--"
                   "wget" "-qO-" ,(concat "http://localhost:9090/api/v1/" path)))
    . (ok ,(format "{\"status\":\"success\",\"data\":%s}" data))))

(defun bardo-test--query (query &rest samples)
  "The command that asks QUERY, answered with SAMPLES, (SERVICE . VALUE)."
  (bardo-test--prometheus
   (concat "query?query=" (url-hexify-string query))
   (format "{\"result\":[%s]}"
           (mapconcat (pcase-lambda (`(,service . ,value))
                        (format "{\"metric\":{\"service\":%S},\"value\":[1,%S]}" service value))
                      samples ","))))

(defun bardo-test--red (red pairs &rest commands)
  "What RED, as `bardo-busy', gives of PAIRS in a world of COMMANDS: (OUT ERR CODE).
The frontier is that of Traefik, its service in the label service."
  (let ((result (concione-verb-try
                 '(:name "red" :interface "1.0" :autonomy read :doc "Red."
                   :asks ((access string :doc "" :secret t)))
                 (lambda (given _input)
                   (funcall red (append pairs given) bardo-test--where
                            (lambda (k) (funcall k `(:label "service" :select "job=\"edge\"" ,@bardo-traefik)))))
                 nil (list :commands commands :stdin "KUBE") nil)))
    (if (equal (nth 2 result) 0) (read (car result)) (cdr (seq-take result 3)))))

(ert-deftest bardo-what-is-no-number-is-not-known ()
  (should (equal (bardo-test--red
                  (lambda (pairs where _frontier)
                    (bardo-query where (alist-get 'access pairs) "up" (lambda (samples) (concione-give samples))))
                  nil (bardo-test--query "up" '("a" . "0.5") '("b" . "NaN") '("c" . "+Inf") '("d" . "1e-05")))
                 '((((service . "a")) . 0.5) (((service . "d")) . 1e-05)))))

(ert-deftest bardo-the-error-of-prometheus-is-said ()
  (pcase-let ((`(,argv . ,_) (bardo-test--query "up")))
    (should (equal (bardo-test--red
                    (lambda (pairs where _frontier) (bardo-query where (alist-get 'access pairs) "up" #'concione-give))
                    nil (cons argv '(ok "{\"status\":\"error\",\"error\":\"parse error\"}")))
                   '("prometheus: parse error\n" 1)))))

(ert-deftest bardo-horizon-is-how-long-prometheus-keeps ()
  (pcase-let ((`(,verb . ,function) (bardo-horizon bardo-test--where)))
    (dolist (case '(("7d" "\"7d\"\n" "" 0) ("" "" "horizon: prometheus does not say how long it keeps\n" 1)))
      (should (equal (seq-take (concione-verb-try
                                verb function nil
                                (list :stdin "KUBE"
                                      :commands (list (bardo-test--prometheus
                                                       "status/flags"
                                                       (format "{\"storage.tsdb.retention.time\":%S}" (car case)))))
                                nil)
                               3)
                     (cdr case))))))

(ert-deftest bardo-a-burn-is-the-error-against-the-budget ()
  (should (equal (bardo-burn 0.0004 0.001) '(:burn 0.4 :left 0.6)))
  ;; More than the budget: what is left is less than nothing.
  (should (equal (bardo-burn 0.0021 0.001) '(:burn 2.1 :left -1.1)))
  (should (equal (bardo-burn 0 0.001) '(:burn 0.0 :left 1.0)))
  ;; Not known is not 0.
  (dolist (case '((nil 0.001) (0.1 0))) (should (equal (apply #'bardo-burn case) '(:burn nil :left nil)))))

(ert-deftest bardo-busy-is-the-rate-now-and-a-week-before ()
  (let ((rate "sum by (service) (rate(traefik_service_requests_total{job=\"edge\"}[1h]%s))"))
    (should (equal (bardo-test--red #'bardo-busy '((window . "1h"))
                                    (bardo-test--query (format rate "") '("a" . "10") '("new" . "1"))
                                    (bardo-test--query (format rate " offset 7d") '("a" . "20") '("gone" . "5")))
                   '(:window "1h"
                     :services ((:service "a" :rps 10.0 :before-rps 20.0 :change -0.5)
                                (:service "new" :rps 1.0 :before-rps nil :change nil)
                                (:service "gone" :rps 0.0 :before-rps 5.0 :change -1.0)))))))

(ert-deftest bardo-failing-is-the-share-of-5xx-where-there-is-traffic ()
  (let ((rate "sum by (service) (rate(traefik_service_requests_total{job=\"edge\"%s}[1h]))"))
    ;; few fails almost always, on too little traffic; fine is under 1%.
    (should (equal (bardo-test--red #'bardo-failing '((over . "1%") (least . "0.1") (window . "1h"))
                                    (bardo-test--query (format rate ", code=~\"5..\"")
                                                       '("a" . "1") '("b" . "3") '("few" . "0.04") '("fine" . "0.01"))
                                    (bardo-test--query (format rate "")
                                                       '("a" . "2") '("b" . "100") '("few" . "0.05") '("fine" . "10")))
                   '(:over "1%" :least-rps 0.1 :window "1h" :count 2
                     :services ((:service "b" :errors-share 0.03 :errors-rps 3.0 :rps 100.0)
                                (:service "a" :errors-share 0.5 :errors-rps 1.0 :rps 2.0)))))))

(ert-deftest bardo-slow-is-the-latency-at-a-quantile ()
  (should (equal (bardo-test--red
                  #'bardo-slow '((quantile . "0.99") (over . "200ms") (window . "1h"))
                  (bardo-test--query
                   (concat "histogram_quantile(0.99, sum by (le, service) "
                           "(rate(traefik_service_request_duration_seconds_bucket{job=\"edge\"}[1h]))) > 0.2")
                   '("a" . "0.2504") '("b" . "0.9")))
                 '(:quantile 0.99 :over "200ms" :window "1h" :count 2
                   :services ((:service "b" :latency-seconds 0.9) (:service "a" :latency-seconds 0.25))))))

(ert-deftest bardo-a-wrong-word-asks-nothing ()
  (pcase-dolist (`(,red ,pairs ,why)
                 '((bardo-busy ((window . "a week")) "busy: window a week is not one: a number and m, h, d or w, as 7d\n")
                   (bardo-failing ((window . "1h") (over . "0.01") (least . "0.1"))
                                  "failing: over 0.01 is not one: a percentage, as 1% or 0.5%\n")
                   (bardo-slow ((window . "1h") (over . "200ms") (quantile . "99"))
                               "slow: quantile 99 is not one: a number between 0 and 1, as 0.99\n")))
    (should (equal (bardo-test--red red pairs) (list why 2)))))

(provide 'bardo-test)
;;; bardo-test.el ends here
