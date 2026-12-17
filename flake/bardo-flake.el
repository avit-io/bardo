;;; bardo-flake.el --- The verb `check': the checks of the flake of a repository  -*- lexical-binding: t; -*-

;; Package-Requires: ((emacs "30.1"))
;; Keywords: tools
;; URL: https://github.com/avit-io/bardo

;;; Commentary:
;; A repository whose flake has checks offers them as a verb, and its CI is a message:
;;
;;   (concione-verb-main (list (bardo-check)))
;;
;;   concione '(shop/check :at "main")'
;;
;; The checks are those of the repository at the commit the verb is asked at, as `nix flake
;; check' holds them, at the revisions its flake.lock names: what is pushed meanwhile does
;; not change what is checked.  It is a reading: a dry run checks too.

;;; Code:

(require 'concione-verb)

(defun bardo-check ()
  "The verb `check' of the repository that offers it, for `concione-verb-main'.
It gives the commit whose checks held; of a tree with changes that are not
committed, where its source is."
  (cons '(:name "check" :interface "1.0" :autonomy read
          :doc "The checks of the flake at this commit, as nix flake check holds them: it gives the commit, or fails."
          :asks ()
          :gives string
          :keeps "what is checked is the commit, at the revisions of its flake.lock; built once, a check is not built again")
        (lambda (_pairs input)
          (let ((self (concione-self input)))
            (if (not (plist-get self :root))
                (concione-fail "check: Nix does not say where the source is: run it as lib.object builds it")
              (concione-ask
               ;; The checks are long: who watches sees them as they go.
               (concione-told '(err) `("nix" "--extra-experimental-features" "nix-command flakes"
                                       "flake" "check" "--no-update-lock-file" "--print-build-logs"
                                       ,(plist-get self :root)))
               (lambda (_) (concione-give (or (plist-get self :rev) (plist-get self :root))))
               (lambda (code _out why)
                 (concione-fail (if code
                                    (format "check: the checks of %s do not hold"
                                            (or (plist-get self :rev) "the tree"))
                                  (format "check: nix does not start: %s" why))))))))))

(provide 'bardo-flake)
;;; bardo-flake.el ends here
