;;; bardo-aws.el --- AWS: the access to a registry of ECR, and to a cluster of EKS  -*- lexical-binding: t; -*-

;;; Commentary:
;; What `aws' gives, with the credential it finds.  For the verb `login' there is the module
;; login-aws.

;;; Code:

(require 'concione-verb)

(defun bardo-aws-ecr-password (region)
  "The password of the registries of ECR in REGION, for the user AWS."
  (concione-ask `("aws" "ecr" "get-login-password" "--region" ,region)))

(defun bardo-aws--kubeconfig (name server ca token)
  "A kubeconfig, in JSON on one line, that enters the cluster NAME with TOKEN.
SERVER is its address, and CA who signs for it, in base64."
  (json-serialize
   `((apiVersion . "v1") (kind . "Config") (current-context . ,name)
     (clusters . [((name . ,name)
                   (cluster . ((server . ,server) (certificate-authority-data . ,ca))))])
     (users . [((name . ,name) (user . ((token . ,token))))])
     (contexts . [((name . ,name) (context . ((cluster . ,name) (user . ,name))))]))))

(defun bardo-aws-eks-kubeconfig (region name context)
  "A kubeconfig for the cluster of EKS NAME in REGION, with a token of EKS.
CONTEXT is what it calls the cluster.  It is for kubectl to read on its standard
input."
  (let ((cluster (json-parse-string
                  (concione-ask
                   `("aws" "eks" "describe-cluster" "--region" ,region "--name" ,name
                     "--query" "cluster.{server: endpoint, ca: certificateAuthority.data}" "--output" "json"))
                  :object-type 'alist))
        (token (concione-ask
                `("aws" "eks" "get-token" "--region" ,region "--cluster-name" ,name
                  "--query" "status.token" "--output" "text"))))
    (bardo-aws--kubeconfig context (alist-get 'server cluster) (alist-get 'ca cluster) token)))

(provide 'bardo-aws)
;;; bardo-aws.el ends here
