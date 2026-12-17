;;; functions.el --- La CI e la CD del bardo, dette a concione  -*- lexical-binding: t; -*-

;; Ciò che fa una GitHub Action è una di queste, e la stessa si chiama a mano:
;;
;;   nix run .#ci -- '(check :at "main")'
;;   nix run .#ci -- --dry-run '(release :version "0.3.0")'
;;   nix run .#ci -- --dry-run '(publish)'

(cl-defun check (&key (at "main"))
  "Le prove del bardo ad AT: un commit, un ramo o un tag."
  (bardo/check :at at))

(cl-defun release (&key version (from "main"))
  "Rilascia VERSION del bardo all'ultimo commit di FROM, se lì le sue prove tengono."
  ;; Una versione sbagliata si dice prima delle prove, che sono lunghe.
  (unless (string-match-p "\\`[0-9]+\\.[0-9]+\\.[0-9]+\\'" version)
    (fail (format "release: version=%s non è MAJOR.MINOR.PATCH, come 1.2.0" version) 2))
  (let* ((at (pin bardo from)))
    (bardo/check :at at)
    (bardo/release :at at :version version)))

(cl-defun publish (&key)
  "Pubblica il sito dell'ultimo commit di main, se lì le prove tengono.
Solo main: il ramo non è una parola, e chi chiama non lo sceglie."
  (let* ((at (pin bardo "main")))
    (bardo/check :at at)
    (bardo/publish :at at)))
