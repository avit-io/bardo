;;; bardo-flake.el --- The flake of a repository: its checks, one by one, and its packages  -*- lexical-binding: t; -*-

;; Package-Requires: ((emacs "30.1"))
;; Keywords: tools
;; URL: https://github.com/avit-io/bardo

;;; Commentary:
;; What the flake of a repository has, as verbs: which checks, each of them, and a package.
;; Each does one thing and gives its value, and who composes binds them:
;;
;;   (concione-verb-main (list (bardo-checks) (bardo-check)
;;                             (bardo-package "site" "The site of the shop, built.")))
;;
;;   (cl-defun check (&key at)
;;     (mapcar (lambda (name) (shop/check :at at :name name)) (shop/checks :at at)))
;;
;; They are of the commit the verb is asked at, at the revisions its flake.lock names: what is
;; pushed meanwhile does not change what is built.  They are readings: a dry run builds too.

;;; Code:

(require 'concione-verb)
(require 'bardo-steps)

(defun bardo-nix (command &rest words)
  "What nix COMMAND answers with WORDS, for a verb of `bardo-steps'."
  (bardo-ask `("nix" "--extra-experimental-features" "nix-command flakes" ,command
               "--no-update-lock-file" ,@words)))

(defun bardo--flake (input attribute)
  "The address of ATTRIBUTE in the flake of the repository that answers INPUT."
  (let ((root (plist-get (concione-self input) :root)))
    (unless root (bardo-fail "Nix does not say where the source is: run it as lib.object builds it"))
    (concat root "#" attribute)))

(defun bardo--build (input attribute)
  "Where ATTRIBUTE of the flake of the repository that answers INPUT is built."
  (bardo-nix "build" "--no-link" "--print-out-paths" "--print-build-logs" (bardo--flake input attribute)))

(defconst bardo--flake-checks "checks.x86_64-linux"
  "Where the checks of a flake are.
shortcut: of one system; a word of the verbs when a repository has another.")

(defun bardo-checks ()
  "The verb `checks', the names of the checks, for `concione-verb-main'."
  (cons '(:name "checks" :interface "1.0" :autonomy read
          :doc "The names of the checks of the flake at this commit: a list. None is done."
          :asks ()
          :keeps "they are those that the flake says at that commit")
        (bardo-steps
         (lambda (_pairs input)
           (json-parse-string (bardo-nix "eval" "--json" (bardo--flake input bardo--flake-checks)
                                         "--apply" "builtins.attrNames")
                              :array-type 'list)))))

(defun bardo-check ()
  "The verb `check', one check of the flake, for `concione-verb-main'."
  (cons '(:name "check" :interface "1.0" :autonomy read
          :doc "One check of the flake at this commit: it gives what it built, or fails."
          :asks ((name string :doc "the check, as checks names it"))
          :gives string
          :keeps "what is checked is the commit; built once, a check is not built again")
        (bardo-steps
         (lambda (pairs input)
           (let ((name (alist-get 'name pairs)))
             (unless (string-match-p "\\`[A-Za-z0-9_-]+\\'" name)
               (bardo-fail (format "check: name=%s is not one: letters, digits, - and _" name) 2))
             (condition-case why
                 (bardo--build input (concat bardo--flake-checks "." name))
               (bardo-command
                (bardo-fail (if (nth 1 why) (format "check: %s does not hold" name)
                              (format "check: nix does not start: %s" (nth 3 why)))))))))))

(defun bardo-package (name doc)
  "The verb NAME, which builds the package NAME of the flake; DOC says what it is.
For `concione-verb-main'."
  (cons `(:name ,name :interface "1.0" :autonomy read
          :doc ,doc :asks () :gives string
          :keeps "it is the package of that commit; built once, it is not built again")
        (bardo-steps (lambda (_pairs input) (bardo--build input name)))))

(provide 'bardo-flake)
;;; bardo-flake.el ends here
