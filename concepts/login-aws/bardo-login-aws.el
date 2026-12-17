;;; bardo-login-aws.el --- The ways of `login' into AWS: a registry of ECR, a cluster of EKS  -*- lexical-binding: t; -*-

;;; Commentary:
;; Each is a `bardo-login-way': what `bardo-aws' gives, for the place that is asked.
;;
;;   (concione-verb-main (append shop-verbs (list (bardo-login bardo-login-ecr bardo-login-eks))))

;;; Code:

(require 'bardo-login)
(require 'bardo-aws)

(defconst bardo-login-ecr
  (bardo-login-way
   "an ECR registry, REGISTRY/NAME"
   "\\`[0-9]+\\.dkr\\.ecr\\.\\([a-z0-9-]+\\)\\.amazonaws\\.com\\(?:/\\|\\'\\)"
   (lambda (_to region) (bardo-aws-ecr-password region)))
  "The way into a registry of ECR: the access is the password for its region.")

(defconst bardo-login-eks
  (bardo-login-way
   "an EKS cluster, its ARN"
   "\\`arn:aws:eks:\\([a-z0-9-]+\\):[0-9]+:cluster/\\([A-Za-z0-9_-]+\\)\\'"
   (lambda (to region name) (bardo-aws-eks-kubeconfig region name to)))
  "The way into a cluster of EKS: the access is a kubeconfig with a token of EKS.")

(provide 'bardo-login-aws)
;;; bardo-login-aws.el ends here
