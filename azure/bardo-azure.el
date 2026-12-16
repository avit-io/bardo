;;; bardo-azure.el --- The way into Azure: a cluster of AKS  -*- lexical-binding: t; -*-

;;; Commentary:
;; It is a `bardo-way', for `bardo-login'.  The credential is the login of `az'.

;;; Code:

(require 'concione-verb)
(require 'bardo-login)

(defconst bardo-aks
  (bardo-way
   "an AKS cluster, its resource ID"
   (concat "\\`\\(?:/subscriptions/\\([0-9a-f-]+\\)/\\)?resourceGroups/\\([A-Za-z0-9_.-]+\\)"
           "/providers/Microsoft\\.ContainerService/managedClusters/\\([A-Za-z0-9_-]+\\)\\'")
   ;; shortcut: the kubeconfig of az as it is; with Entra ID it calls kubelogin, which then
   ;; wants the az login of who uses the access.  When that is needed, a token as for EKS.
   (lambda (_to subscription group name)
     (concione-ask
      `("az" "aks" "get-credentials" "--resource-group" ,group "--name" ,name
        ,@(and subscription (list "--subscription" subscription)) "--file" "-")
      (lambda (config) (concione-give config)))))
  "The way into a cluster of AKS.
The access is the kubeconfig that az gives, for the subscription that the ID
names, or else the one of the login.")

(provide 'bardo-azure)
;;; bardo-azure.el ends here
