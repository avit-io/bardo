;;; bardo.el --- The value objects every context says the same way  -*- lexical-binding: t; -*-

;; Version: 0.1.0
;; Package-Requires: ((emacs "30.1"))
;; Keywords: tools
;; URL: https://github.com/avit-io/bardo

;;; Commentary:
;; The types that are not of one context, declared once, as `concione-type' has them: each a
;; constant, its declaration.  A context takes the ones it needs beside its own:
;;
;;   (require 'bardo)
;;   (concione-verb-main verbs (list bardo-commit bardo-ref '(environment (staging) (prod))))
;;
;; A type is here when more than one context says it, and says it the same way: the song of
;; the bard (`bardo-song') tells which.

;;; Code:

(defconst bardo-commit '(commit :string (= 40 (any "0-9a-f")))
  "A commit of git, whole.")

(defconst bardo-ref '(ref :string (seq (any "a-zA-Z0-9_") (* (any "a-zA-Z0-9_./-"))))
  "A branch, a tag or a commit of git, that does not start as an option.")

(defconst bardo-repository
  '(repository :string (seq (or "https://" "ssh://" (seq "git@" (+ (any "a-zA-Z0-9.-")) ":"))
                            (+ (any "a-zA-Z0-9._/~:@-"))))
  "A repository that git clones by https or ssh, never one of this machine.")

(defconst bardo-version
  '(version :string (seq (+ digit) "." (+ digit) "." (+ digit) (opt "-" (+ (any "0-9A-Za-z.-")))))
  "A version of three numbers, and what comes before a release.")

(defconst bardo-hostname
  '(hostname :string (seq (any "a-zA-Z0-9") (* (any "a-zA-Z0-9.-"))))
  "The name of a host.")

(defconst bardo-types
  (list bardo-commit bardo-ref bardo-repository bardo-version bardo-hostname)
  "The value objects of the bard, all of them.")

(provide 'bardo)
;;; bardo.el ends here
