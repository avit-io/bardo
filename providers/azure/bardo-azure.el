;;; bardo-azure.el --- Azure: the access to a cluster of AKS  -*- lexical-binding: t; -*-

;;; Commentary:
;; What `az' gives, with its own login.  For the verb `login' there is the module login-azure.

;;; Code:

(require 'concione-verb)

(defun bardo-azure-aks-kubeconfig (group name &optional subscription)
  "The kubeconfig that az gives for the cluster of AKS NAME, in the resource GROUP.
It is of SUBSCRIPTION, or else of the one of the login.
shortcut: it is as az gives it; with Entra ID it calls kubelogin, which then
wants the az login of who uses it.  When that is needed, a token as for EKS."
  (concione-ask
   `("az" "aks" "get-credentials" "--resource-group" ,group "--name" ,name
     ,@(and subscription (list "--subscription" subscription)) "--file" "-")))

(provide 'bardo-azure)
;;; bardo-azure.el ends here
