;;; bardo-test.el --- The verbs of the bard, as tests  -*- lexical-binding: t; -*-

;;; Commentary:
;; With no world: what the commands answer is declared.

;;; Code:

(require 'ert)
(require 'bardo-aws)
(require 'bardo-azure)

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

(provide 'bardo-test)
;;; bardo-test.el ends here
