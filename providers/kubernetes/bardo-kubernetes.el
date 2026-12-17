;;; bardo-kubernetes.el --- Kubernetes: what a container answers, asked from inside  -*- lexical-binding: t; -*-

;;; Commentary:
;; The access to a cluster is a kubeconfig, as a verb gets it in a secret word; it goes to
;; kubectl on its standard input.

;;; Code:

(require 'concione-verb)

(defun bardo-kubernetes-http (namespace workload container port)
  "How to ask by HTTP CONTAINER of WORKLOAD, as statefulset/NAME, in NAMESPACE.
It is a function of the access to the cluster and of a path, which gives what is
answered there at localhost:PORT.  It is asked from inside, with the wget of its
image: exec goes by the kubelet, as logs do, and the control plane need not
reach the pod."
  (lambda (access path)
    (concione-ask
     (concione-input access `("kubectl" "--kubeconfig" "/dev/stdin" "--namespace" ,namespace
                              "exec" ,workload "--container" ,container "--"
                              "wget" "-qO-" ,(format "http://localhost:%d%s" port path))))))

(provide 'bardo-kubernetes)
;;; bardo-kubernetes.el ends here
