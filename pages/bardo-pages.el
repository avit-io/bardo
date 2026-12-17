;;; bardo-pages.el --- The verb `pages': a site on GitHub Pages  -*- lexical-binding: t; -*-

;; Package-Requires: ((emacs "30.1"))
;; Keywords: tools
;; URL: https://github.com/avit-io/bardo

;;; Commentary:
;; A site that is built, published: it becomes the branch gh-pages, which GitHub Pages serves.
;; The repository says where it is on GitHub, and who composes gives the site:
;;
;;   (concione-verb-main (list (bardo-package "site" "The site of the shop, built.")
;;                             (bardo-pages "avit-io/shop")))
;;
;;   (let ((at (pin shop "main")))
;;     (shop/pages :at at :site (shop/site :at at)))
;;
;; The branch has one commit, the site and nothing else: what it was before is not kept, the
;; repository keeps it.  It enters with the credential it is run with, as gh takes it:
;; GH_TOKEN, or GITHUB_TOKEN in an action.
;;
;; The push is followed by a request to build the site: GitHub Pages does not see by itself a
;; push made with the GITHUB_TOKEN of an action, which needs the permission pages: write.

;;; Code:

(require 'concione-verb)
(require 'bardo-steps)

(defun bardo--pages-url (repository)
  "Where GitHub Pages serves the REPOSITORY, OWNER/NAME."
  (pcase (split-string repository "/")
    (`(,owner ,name) (format "https://%s.github.io/%s/" (downcase owner) name))))

(defun bardo--pages-push (site text repository)
  "Make SITE the branch gh-pages of REPOSITORY: one commit, that says TEXT."
  ;; A repository of its own, out of the way, whose tree is the site.
  (let* ((dir (bardo-ask '("mktemp" "-d")))
         (git (lambda (&rest words)
                (bardo-live `("git" "--git-dir" ,dir "--work-tree" ,site
                              "-c" "user.name=bardo" "-c" "user.email=bardo@localhost"
                              "-c" "credential.helper=" "-c" "credential.helper=!gh auth git-credential"
                              ,@words)))))
    (funcall git "init" "--quiet")
    (funcall git "add" "--all")
    (funcall git "commit" "--quiet" "--message" text)
    (funcall git "push" "--force" "--quiet" (concat "https://github.com/" repository)
             "HEAD:refs/heads/gh-pages")))

(defun bardo-pages (repository)
  "The verb `pages' of the REPOSITORY on GitHub, OWNER/NAME.
For `concione-verb-main'."
  (cons `(:name "pages" :interface "1.0" :autonomy write
          :doc ,(format "A site, built, on the GitHub Pages of %s: the branch gh-pages. It gives where it is."
                        repository)
          :asks ((site string :doc "where the site is built, in the store, as site gives it"))
          :gives string
          :keeps "the branch gh-pages is one site, and nothing else")
        (bardo-steps
         (lambda (pairs input)
           (let ((site (alist-get 'site pairs))
                 (rev (plist-get (concione-self input) :rev)))
             (unless (string-match-p "\\`/nix/store/[^/[:space:]]+\\'" site)
               (bardo-fail (format "pages: site=%s is not one: a path of the store" site) 2))
             (unless rev
               (bardo-fail "pages: the tree has changes that are not committed: a site is of a commit"))
             (bardo--pages-push site (concat "The site at " rev) repository)
             (condition-case why
                 (bardo-live `("gh" "api" "--method" "POST" ,(format "repos/%s/pages/builds" repository)))
               (bardo-command
                (bardo-fail (format "pages: gh-pages of %s is pushed, but GitHub does not build it: %s
In Settings, Pages, the source must be the branch gh-pages"
                                    repository (string-trim (nth 3 why))))))
             (bardo--pages-url repository))))))

(provide 'bardo-pages)
;;; bardo-pages.el ends here
