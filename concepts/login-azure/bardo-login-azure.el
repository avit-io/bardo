;;; bardo-login-azure.el --- The ways of `login' into Azure: a cluster of AKS  -*- lexical-binding: t; -*-

;;; Commentary:
;; It is a `bardo-login-way': what `bardo-azure' gives, for the place that is asked.
;;
;;   (concione-verb-main (append shop-verbs (list (bardo-login bardo-login-aks))))

;;; Code:

(require 'bardo-login)
(require 'bardo-azure)

(defconst bardo-login-aks
  (bardo-login-way
   "an AKS cluster, its resource ID"
   (concat "\\`\\(?:/subscriptions/\\([0-9a-f-]+\\)/\\)?resourceGroups/\\([A-Za-z0-9_.-]+\\)"
           "/providers/Microsoft\\.ContainerService/managedClusters/\\([A-Za-z0-9_-]+\\)\\'")
   (lambda (_to subscription group name) (bardo-azure-aks-kubeconfig group name subscription)))
  "The way into a cluster of AKS: the access is the kubeconfig that az gives.
The subscription is the one the ID names, or else the one of the login.")

(provide 'bardo-login-azure)
;;; bardo-login-azure.el ends here
