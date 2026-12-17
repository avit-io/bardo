;;; programs.el --- Whether the programs a module runs are there  -*- lexical-binding: t; -*-

;;; Commentary:
;; A module says in modules.nix what it runs, and nothing else would tell that it forgot one
;; before the verb is called.  Here it is run with only those on the path.

;;; Code:

(require 'seq)

(defun bardo-programs (form)
  "The programs that FORM, read from Lisp, asks for: the first word of each command."
  (pcase form
    (`(,(or 'concione-ask 'concione-live 'bardo-ask 'bardo-live) (,(or '\` 'quote) (,(and program (pred stringp)) . ,_)) . ,rest)
     (cons program (bardo-programs rest)))
    (`(,(or 'concione-input 'concione-told) ,_ (,(or '\` 'quote) (,(and program (pred stringp)) . ,_)))
     (list program))
    (`(,one . ,rest) (append (bardo-programs one) (bardo-programs rest)))))

(defun bardo-programs-batch ()
  "Exit with 1 if a file of the command line asks for a program that is not there."
  (dolist (file command-line-args-left)
    (with-temp-buffer
      (insert-file-contents file)
      (let ((forms (read (format "(%s\n)" (buffer-string)))))
        (when-let* ((missing (seq-remove #'executable-find (seq-uniq (bardo-programs forms)))))
          (message "%s runs %s, which modules.nix does not say" file (string-join missing ", "))
          (kill-emacs 1)))))
  (setq command-line-args-left nil))

(provide 'programs)
;;; programs.el ends here
