;;; bardo-aws.el --- The ways into AWS: a registry of ECR, a cluster of EKS  -*- lexical-binding: t; -*-

;;; Commentary:
;; Each is a `bardo-way', for `bardo-login'.  The credential is the one `aws' finds.

;;; Code:

(require 'concione-verb)
(require 'bardo-login)

(defconst bardo-ecr
  (bardo-way
   "an ECR registry, REGISTRY/NAME"
   "\\`[0-9]+\\.dkr\\.ecr\\.\\([a-z0-9-]+\\)\\.amazonaws\\.com\\(?:/\\|\\'\\)"
   (lambda (_to region)
     (concione-ask `("aws" "ecr" "get-login-password" "--region" ,region)
                   (lambda (password) (concione-give password)))))
  "The way into a registry of ECR: the access is the password for its region.")

(defun bardo--kubeconfig (name server ca token)
  "A kubeconfig, in JSON on one line, that enters the cluster NAME with TOKEN.
SERVER is its address, and CA who signs for it, in base64."
  (json-serialize
   `((apiVersion . "v1") (kind . "Config") (current-context . ,name)
     (clusters . [((name . ,name)
                   (cluster . ((server . ,server) (certificate-authority-data . ,ca))))])
     (users . [((name . ,name) (user . ((token . ,token))))])
     (contexts . [((name . ,name) (context . ((cluster . ,name) (user . ,name))))]))))

(defconst bardo-eks
  (bardo-way
   "an EKS cluster, its ARN"
   "\\`arn:aws:eks:\\([a-z0-9-]+\\):[0-9]+:cluster/\\([A-Za-z0-9_-]+\\)\\'"
   (lambda (to region name)
     (concione-ask
      `("aws" "eks" "describe-cluster" "--region" ,region "--name" ,name
        "--query" "cluster.{server: endpoint, ca: certificateAuthority.data}" "--output" "json")
      (lambda (json)
        (let ((cluster (json-parse-string json :object-type 'alist)))
          (concione-ask
           `("aws" "eks" "get-token" "--region" ,region "--cluster-name" ,name
             "--query" "status.token" "--output" "text")
           (lambda (token)
             (concione-give (bardo--kubeconfig to (alist-get 'server cluster)
                                               (alist-get 'ca cluster) token)))))))))
  "The way into a cluster of EKS.
The access is a kubeconfig with a token of EKS, for kubectl to read on its
standard input.")

(provide 'bardo-aws)
;;; bardo-aws.el ends here
