;;; sito.el --- The site of the bard  -*- lexical-binding: t; -*-

;;; Commentary:
;; The site is sito/index.org and a page for every module, written by Org's own HTML export in
;; the colours of Ocra, as the site of concione.  A page of a module is not written by hand: it
;; is what the module says of itself in its code, the commentary on top and what it offers,
;; each public function and constant with its documentation.  So it does not fall behind.
;;
;;   emacs --batch -Q -l tools/sito.el -f bardo-sito-build DEST OCRA.CSS
;;
;; In the index, the line `# moduli' becomes the list of the modules.

;;; Code:

(require 'ox-html)
(require 'seq)
(require 'subr-x)

(defconst bardo-sito-root
  (expand-file-name "../" (file-name-directory (or load-file-name buffer-file-name)))
  "The repository.")

(defconst bardo-sito-head
  (concat "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n"
          "<link rel=\"stylesheet\" href=\"ocra.css\">\n"
          "<link rel=\"stylesheet\" href=\"style.css\">")
  "What every page has in its head.")

(defconst bardo-sito-preamble
  "<nav><a href=\"index.html\">Bardo</a></nav>"
  "What every page has on top: the way back to the index.")

;;;; The modules, as they say themselves

(defun bardo-sito-modules ()
  "The modules: an alist from each name to its main file, by name.
They are those that modules.nix declares, NAME = { lisp = ./NAME; ... }, and
the main file of each is NAME/bardo-NAME.el."
  (with-temp-buffer
    (insert-file-contents (expand-file-name "modules.nix" bardo-sito-root))
    (let ((modules nil))
      (while (re-search-forward "^ *\\([a-z]+\\) = { lisp = \\./\\1;" nil t)
        (let ((name (match-string 1)))
          (push (cons name (expand-file-name (format "%s/bardo-%s.el" name name) bardo-sito-root)) modules)))
      (sort modules (lambda (a b) (string< (car a) (car b)))))))

(defun bardo-sito--forms (file)
  "The forms of FILE, read and never evaluated."
  (with-temp-buffer
    (insert-file-contents file)
    (let ((forms nil))
      (condition-case nil
          (while t (push (read (current-buffer)) forms))
        (end-of-file nil))
      (nreverse forms))))

(defun bardo-sito--summary (file)
  "What the first line of FILE says it is."
  (with-temp-buffer
    (insert-file-contents file)
    (and (looking-at ";;; [^ ]+ --- \\(.*?\\)\\(?:  +-\\*-.*\\)?$") (match-string 1))))

(defun bardo-sito--commentary (file)
  "The lines of the commentary of FILE, without their semicolons."
  (with-temp-buffer
    (insert-file-contents file)
    (let ((start (and (re-search-forward "^;;; Commentary:\n" nil t) (point)))
          (end (and (re-search-forward "^;;; Code:" nil t) (match-beginning 0))))
      (and start end
           (seq-map (lambda (line) (replace-regexp-in-string "\\`;; ?" "" line))
                    (split-string (string-trim-right (buffer-substring start end)) "\n"))))))

(defun bardo-sito--prose (text)
  "TEXT of a comment or a documentation, as Org: `name' is =name=."
  (replace-regexp-in-string "`\\([^`']+\\)'" "=\\1=" text))

(defun bardo-sito--blocks (lines)
  "LINES of a commentary as Org: an indented run is code, the rest prose.
Code that opens with a parenthesis is Emacs Lisp; any other is an example."
  (let ((out nil))
    (while lines
      (if (string-match-p "\\`  " (car lines))
          (let ((run nil))
            (while (and lines (or (string-match-p "\\`  " (car lines))
                                  (and (string-empty-p (car lines)) (cdr lines)
                                       (string-match-p "\\`  " (cadr lines)))))
              (push (string-remove-prefix "  " (pop lines)) run))
            (let ((lisp (string-prefix-p "(" (string-trim-left (car (last run))))))
              (push (concat (if lisp "#+begin_src elisp" "#+begin_example") "\n"
                            (string-join (nreverse run) "\n") "\n"
                            (if lisp "#+end_src" "#+end_example"))
                    out)))
        (push (bardo-sito--prose (pop lines)) out)))
    (string-join (nreverse out) "\n")))

(defun bardo-sito--offered (file)
  "What FILE offers: each public function and constant, (KIND NAME ARGS DOC).
A name with -- in it is of the module itself, and is not said."
  (seq-keep (lambda (form)
              (pcase form
                (`(defun ,name ,args ,(and doc (pred stringp)) . ,_)
                 (unless (string-search "--" (symbol-name name)) (list 'defun name args doc)))
                (`(,(or 'defconst 'defvar) ,name ,_ ,(and doc (pred stringp)))
                 (unless (string-search "--" (symbol-name name)) (list 'defconst name nil doc)))))
            (bardo-sito--forms file)))

(defun bardo-sito--signature (kind name args)
  "How NAME, a function of ARGS or a constant (KIND), is written."
  (if (eq kind 'defun)
      (format "(%s)" (string-join (cons (symbol-name name) (seq-map #'symbol-name args)) " "))
    (symbol-name name)))

(defun bardo-sito-module-org (name file)
  "The page of the module NAME, whose main file is FILE, in Org."
  (concat
   (format "#+title: %s\n" name)
   (format "#+subtitle: %s\n\n" (bardo-sito--prose (or (bardo-sito--summary file) "")))
   (format "Il modulo =bardo.lib.modules.%s=, in [[https://github.com/avit-io/bardo/tree/main/%s][%s/]].\n\n"
           name name name)
   (bardo-sito--blocks (bardo-sito--commentary file))
   "\n\n* Che cosa offre\n"
   (mapconcat (pcase-lambda (`(,kind ,name ,args ,doc))
                (format "\n** =%s=\n\n%s\n"
                        (bardo-sito--signature kind name args)
                        (bardo-sito--prose doc)))
              (bardo-sito--offered file)
              "")))

(defun bardo-sito-index-org ()
  "The index, in Org: sito/index.org with the list of the modules in it."
  (let ((list (mapconcat (pcase-lambda (`(,name . ,file))
                           (format "- [[file:%s.org][=%s=]]: %s" name name
                                   (bardo-sito--prose (or (bardo-sito--summary file) ""))))
                         (bardo-sito-modules)
                         "\n")))
    (with-temp-buffer
      (insert-file-contents (expand-file-name "sito/index.org" bardo-sito-root))
      (unless (search-forward "\n# moduli\n" nil t)
        (error "sito/index.org has no line `# moduli'"))
      (replace-match (concat "\n" list "\n") t t)
      (buffer-string))))

;;;; The pages

(defun bardo-sito-html (org &optional index)
  "ORG, a page, as HTML; INDEX if it is the index, which has no table of contents."
  (with-temp-buffer
    (insert org)
    (let ((org-export-use-babel nil)
          (org-html-htmlize-output-type nil))
      (delay-mode-hooks (org-mode))
      (org-export-as
       'html nil nil nil
       (list :language "it"
             :html-doctype "html5"
             :html-html5-fancy t
             :html-head bardo-sito-head
             :html-head-include-default-style nil
             :html-head-include-scripts nil
             :html-preamble bardo-sito-preamble
             :html-postamble nil
             :section-numbers nil
             :with-toc (if index nil 2))))))

(defun bardo-sito-build ()
  "Write the site into DEST, with OCRA.CSS, the two arguments of the command line."
  (pcase-let ((`(,dest ,ocra) command-line-args-left))
    (setq command-line-args-left nil)
    (unless (and dest ocra) (error "Usage: -f bardo-sito-build DEST OCRA.CSS"))
    (make-directory dest t)
    (let ((write (lambda (page html)
                   (with-temp-file (expand-file-name page dest) (insert html))
                   (message "%s" page))))
      (funcall write "index.html" (bardo-sito-html (bardo-sito-index-org) t))
      (pcase-dolist (`(,name . ,file) (bardo-sito-modules))
        (funcall write (concat name ".html") (bardo-sito-html (bardo-sito-module-org name file)))))
    (copy-file ocra (expand-file-name "ocra.css" dest) t)
    (copy-file (expand-file-name "sito/style.css" bardo-sito-root) (expand-file-name "style.css" dest) t)))

(provide 'sito)
;;; sito.el ends here
