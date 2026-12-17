;;; bardo-test.el --- The verbs of the bard, as tests  -*- lexical-binding: t; -*-

;;; Commentary:
;; With no world: what the commands answer is declared.

;;; Code:

(require 'ert)
(require 'bardo-aws)
(require 'bardo-azure)
(require 'bardo-slo)
(require 'bardo-steps)
(require 'bardo-flake)
(require 'bardo-github)
(require 'bardo-pages)
(require 'concione-world)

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

;;;; Steps

(defun bardo-test--steps (function commands &rest argv)
  "What a verb of FUNCTION, by `bardo-steps', gives where COMMANDS answer: (OUT ERR CODE)."
  (concione-verb-try '(:name "v" :interface "1.0" :autonomy write) (bardo-steps function)
                     argv (list :commands commands :stdin "TOKEN")))

(ert-deftest bardo-steps-compose-as-lisp-does ()
  (let* ((git (lambda (&rest words) (bardo-ask (cons "git" words))))
         (world '((("git" "a") . (ok "1\n")) (("git" "b") . (ok "2\n")) (("git" "1" "2") . (ok "3"))
                  (("git" "no") . (err (exit 7 "" "why\n"))) (("push" "3") . (ok "story"))
                  ((input "SECRET" ("enter")) . (ok "in"))))
         (try (lambda (function &rest argv) (apply #'bardo-test--steps function world argv))))
    ;; In a `mapcar', in a function that helps, and the answer of one in another.
    (should (equal (funcall try (lambda (_ _) (apply git (mapcar git '("a" "b"))))) '("\"3\"\n" "" 0)))
    ;; A secret goes on the standard input, and what fails does not say it.
    (should (equal (funcall try (lambda (_ _) (bardo-ask (concione-input (sinopia-secret "s" "SECRET") '("enter")))))
                   '("\"in\"\n" "" 0)))
    (should-not (string-search "SECRET" (bardo--shown (concione-input (sinopia-secret "s" "SECRET") '("enter")))))
    ;; Dry, a change is said and not made.
    (should (equal (nth 2 (funcall try (lambda (_ _) (bardo-live '("not-there")) "done") "--dry-run")) 0))
    ;; A command that fails ends the verb, unless it is caught.
    (should (equal (funcall try (lambda (_ _) (funcall git "no") (funcall git "a")))
                   '("" "why\ngit no: it exits with 7\n" 1)))
    (should (equal (car (funcall try (lambda (_ _) (condition-case why (funcall git "no")
                                                     (bardo-command (nth 1 why))))))
                   "7\n"))
    ;; The end is the end, from any depth, also where errors are ignored.
    (should (equal (funcall try (lambda (_ _) (ignore-errors (mapc (lambda (_) (bardo-fail "stop" 2)) '(1))) 1))
                   '("" "stop\n" 2)))
    (should-error (bardo-ask '("git" "a")))))

;;;; The bard's own: its checks, its site and its release

(defconst bardo-test--rev "0123456789abcdef0123456789abcdef01234567")

(defun bardo-test--self (rev)
  "What Nix says to the verbs of a repository in the store at REV, nil if not committed."
  (list (cons "CONCIONE_SELF" (format "{\"root\":\"/nix/store/x-source\",\"rev\":%s,\"count\":7}"
                                      (if rev (format "%S" rev) "null")))))

(defun bardo-test--nix (command &rest words)
  "How nix COMMAND is asked, with WORDS."
  `("nix" "--extra-experimental-features" "nix-command flakes" ,command "--no-update-lock-file" ,@words))

(defun bardo-test--build (attribute)
  "How ATTRIBUTE of the repository is built."
  (bardo-test--nix "build" "--no-link" "--print-out-paths" "--print-build-logs"
                   (concat "/nix/store/x-source#" attribute)))

(defun bardo-test--verb (made argv commands &optional rev)
  "What the verb MADE gives with ARGV, where COMMANDS answer, at REV: (OUT ERR CODE)."
  (concione-verb-try (car made) (cdr made) argv (list :commands commands)
                     (bardo-test--self rev)))

(ert-deftest bardo-checks-are-the-names-the-flake-says ()
  (should (equal (bardo-test--verb (bardo-checks) nil
                                   `((,(bardo-test--nix "eval" "--json" "/nix/store/x-source#checks.x86_64-linux"
                                                        "--apply" "builtins.attrNames")
                                      . (ok "[\"site\",\"test\"]\n"))))
                 '("(\"site\" \"test\")\n" "" 0)))
  ;; Called as no object: Nix said nothing, and nothing is run.
  (should (equal (concione-verb-try (car (bardo-checks)) (cdr (bardo-checks)) nil nil nil)
                 '("" "Nix does not say where the source is: run it as lib.object builds it\n" 1))))

(ert-deftest bardo-check-is-one-and-holds-or-fails ()
  (let ((check (lambda (answer &rest argv)
                 (bardo-test--verb (bardo-check) argv `((,(bardo-test--build "checks.x86_64-linux.test") . ,answer))))))
    ;; A dry run checks as well: it is a reading.
    (dolist (more '(nil ("--dry-run")))
      (should (equal (apply check '(ok "/nix/store/x-test\n") "name=test" more) '("\"/nix/store/x-test\"\n" "" 0))))
    (should (equal (funcall check '(err (exit 1 "" "a test fails\n")) "name=test")
                   '("" "a test fails\ncheck: test does not hold\n" 1)))
    (should (equal (nth 2 (funcall check nil "name=a b")) 2))))

(ert-deftest bardo-package-gives-where-it-is-built ()
  (should (equal (bardo-test--verb (bardo-package "site" "") nil
                                   `((,(bardo-test--build "site") . (ok "/nix/store/x-site\n"))))
                 '("\"/nix/store/x-site\"\n" "" 0))))

(defconst bardo-test--tag '("gh" "api" "repos/avit-io/bardo/git/ref/tags/v0.3.0"))

(defconst bardo-test--create
  `("gh" "release" "create" "v0.3.0" "--repo" "avit-io/bardo" "--target" ,bardo-test--rev
    "--title" "v0.3.0" "--generate-notes"))

(defconst bardo-test--no-tag
  `(,bardo-test--tag . (err (exit 1 "" "gh: Not Found (HTTP 404)\n"))))

(ert-deftest bardo-release-tags-the-commit-it-is-asked-at ()
  (let ((release (bardo-release "avit-io/bardo")))
    ;; The story says that GitHub has no such tag, and what gh tells of the release.
    (should (equal (bardo-test--verb release '("version=0.3.0")
                                     `(,bardo-test--no-tag (,bardo-test--create . (ok "https://github.com/…\n")))
                                     bardo-test--rev)
                   '("\"v0.3.0\"\n" "gh: Not Found (HTTP 404)\nhttps://github.com/…\n" 0)))
    ;; Predicted, the tag is asked for real, and the release is said and not made.
    (should (equal (car (bardo-test--verb release '("version=0.3.0" "--predict") (list bardo-test--no-tag)
                                          bardo-test--rev))
                   "\"v0.3.0\"\n"))))

(ert-deftest bardo-a-version-is-released-once ()
  (pcase-let ((`(,out ,err ,code)
               (bardo-test--verb (bardo-release "avit-io/bardo") '("version=0.3.0")
                                 `((,bardo-test--tag . (ok "{\"ref\":\"refs/tags/v0.3.0\"}\n")))
                                 bardo-test--rev)))
    (should (equal (list out code) '("" 1)))
    (should (string-search "v0.3.0 of avit-io/bardo is there already" err))))

(ert-deftest bardo-release-asks-a-version-and-a-commit ()
  (let ((release (bardo-release "avit-io/bardo")))
    (pcase-let ((`(,out ,err ,code) (bardo-test--verb release '("version=v0.3") nil bardo-test--rev)))
      (should (equal (list out code) '("" 2)))
      (should (string-search "version=v0.3 is not one" err)))
    (should (equal (bardo-test--verb release '("version=0.3.0") nil)
                   '("" "release: the tree has changes that are not committed: a version is of a commit\n" 1)))
    ;; If GitHub does not answer, it is not taken for a tag that is not there.
    (should (equal (nth 2 (bardo-test--verb release '("version=0.3.0")
                                            `((,bardo-test--tag . (err (exit 4 "" "HTTP 401: Bad credentials\n"))))
                                            bardo-test--rev))
                   1))))

(defconst bardo-test--git "/tmp/tmp.git")
(defconst bardo-test--site "/nix/store/x-bardo-site")

(defconst bardo-test--pages-build
  '("gh" "api" "--method" "POST" "repos/avit-io/bardo/pages/builds"))

(defconst bardo-test--published
  (let ((git `("git" "--git-dir" ,bardo-test--git "--work-tree" ,bardo-test--site
               "-c" "user.name=bardo" "-c" "user.email=bardo@localhost"
               "-c" "credential.helper=" "-c" "credential.helper=!gh auth git-credential")))
    `((("mktemp" "-d") . (ok ,(concat bardo-test--git "\n")))
      ((,@git "init" "--quiet") . (ok ""))
      ((,@git "add" "--all") . (ok ""))
      ((,@git "commit" "--quiet" "--message" ,(concat "The site at " bardo-test--rev)) . (ok ""))
      ((,@git "push" "--force" "--quiet" "https://github.com/avit-io/bardo" "HEAD:refs/heads/gh-pages") . (ok ""))
      (,bardo-test--pages-build . (ok ""))))
  "The world in which the site of the bard is published.")

(defun bardo-test--pages (commands &optional rev &rest more)
  "What `pages' gives for the site, where COMMANDS answer, at REV, with MORE words."
  (bardo-test--verb (bardo-pages "avit-io/bardo") (cons (concat "site=" bardo-test--site) more) commands rev))

(ert-deftest bardo-pages-makes-the-site-the-branch-gh-pages ()
  (should (equal (bardo-test--pages bardo-test--published bardo-test--rev)
                 '("\"https://avit-io.github.io/bardo/\"\n" "" 0)))
  ;; Predicted, nothing is pushed: what is missing from the world is not asked.
  (should (equal (car (bardo-test--pages (seq-take bardo-test--published 1) bardo-test--rev "--predict"))
                 "\"https://avit-io.github.io/bardo/\"\n"))
  ;; A tree with changes not committed has no site to publish, and a site is one of the store.
  (should (equal (bardo-test--pages bardo-test--published)
                 '("" "pages: the tree has changes that are not committed: a site is of a commit\n" 1)))
  (should (equal (nth 2 (bardo-test--verb (bardo-pages "avit-io/bardo") '("site=/home") nil bardo-test--rev)) 2)))

(ert-deftest bardo-pages-says-that-github-does-not-build ()
  (pcase-let ((`(,out ,err ,code)
               (bardo-test--pages `((,bardo-test--pages-build . (err (exit 1 "" "gh: Not Found (HTTP 404)\n")))
                                    ,@(butlast bardo-test--published))
                                  bardo-test--rev)))
    (should (equal (list out code) '("" 1)))
    (should (string-search "is pushed, but GitHub does not build it: gh: Not Found (HTTP 404)" err))))

;;;; The functions of ci/, through the gateway

(defun bardo-test--ci (message &optional test)
  "What the gateway gives for MESSAGE, with --yes, where the check test answers TEST."
  (concione-world
   message
   :objects (list (concione-world-object
                   "bardo"
                   `(,(car (bardo-checks)) (nil . ("module-aws" "test")))
                   `(,(car (bardo-check)) (("name=module-aws") . "/nix/store/x-aws")
                     (("name=test") . ,(or test "/nix/store/x-test")))
                   `(,(car (bardo-package "site" "")) (nil . ,bardo-test--site))
                   `(,(car (bardo-release "avit-io/bardo")) (("version=0.3.0") . "v0.3.0"))
                   `(,(car (bardo-pages "avit-io/bardo"))
                     ((,(concat "site=" bardo-test--site)) . "https://avit-io.github.io/bardo/"))))
   :functions (with-temp-buffer
                (insert-file-contents (getenv "BARDO_FUNCTIONS"))
                (buffer-string))
   :options '("--yes")))

(defun bardo-test--asked (out)
  "The verbs of the steps of OUT, in order."
  (seq-keep (lambda (step) (pcase step (`(step (,verb . ,_) . ,_) verb)))
            (car (read-from-string (format "(%s)" out)))))

(ert-deftest bardo-ci-releases-and-publishes-where-the-checks-hold ()
  (pcase-dolist (`(,message ,done . ,then)
                 '(("(check :at \"main\")" "(done (\"/nix/store/x-aws\" \"/nix/store/x-test\"))")
                   ("(release :version \"0.3.0\")" "(done \"v0.3.0\")" bardo/release)
                   ("(publish)" "(done \"https://avit-io.github.io/bardo/\")" bardo/site bardo/pages)))
    (pcase-let ((`(,out ,_ ,code) (bardo-test--ci message)))
      (should (equal code 0))
      (should (string-search done out))
      ;; Every check is a step, and only then what follows.
      (should (equal (remq 'pin (bardo-test--asked out))
                     `(bardo/checks bardo/check bardo/check ,@then))))))

(ert-deftest bardo-ci-touches-nothing-where-a-check-does-not-hold ()
  (dolist (message '("(release :version \"0.3.0\")" "(publish)"))
    (pcase-let ((`(,out ,err ,code) (bardo-test--ci message '(fails 1 "it does not hold\n"))))
      (should (equal code 1))
      (should (string-search "bardo/check" err))
      (should (equal (remq 'pin (bardo-test--asked out)) '(bardo/checks bardo/check))))))

(ert-deftest bardo-ci-refuses-a-wrong-version-before-the-checks ()
  (pcase-let ((`(,out ,_ ,code) (bardo-test--ci "(release :version \"v0.3\")")))
    (should (equal code 2))
    (should-not (bardo-test--asked out))))

(provide 'bardo-test)
;;; bardo-test.el ends here
