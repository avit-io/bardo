;;; bardo-pages.el --- The verb `publish': the site of a repository on GitHub Pages  -*- lexical-binding: t; -*-

;; Package-Requires: ((emacs "30.1"))
;; Keywords: tools
;; URL: https://github.com/avit-io/bardo

;;; Commentary:
;; The site of a repository is the package `site' of its flake, and to publish it is to make
;; it the branch gh-pages, which GitHub Pages serves.  The repository says where it is on
;; GitHub:
;;
;;   (concione-verb-main (list (bardo-check) (bardo-publish "avit-io/shop")))
;;
;; The site published is the one of the commit the verb is asked at: which commit that is,
;; and when, is of who composes, as `(pin shop "main")'.  The branch has one commit, the site
;; and nothing else: what it was before is not kept, the repository keeps it.  It enters with
;; the credential it is run with, as gh takes it: GH_TOKEN, or GITHUB_TOKEN in an action.
;;
;; The push is followed by a request to build the site: GitHub Pages does not see by itself a
;; push made with the GITHUB_TOKEN of an action, which needs the permission pages: write.

;;; Code:

(require 'concione-verb)

(defun bardo--pages-url (repository)
  "Where GitHub Pages serves the REPOSITORY, OWNER/NAME."
  (pcase (split-string repository "/")
    (`(,owner ,name) (format "https://%s.github.io/%s/" (downcase owner) name))))

(defun bardo--pages-build (repository)
  "The plan that has GitHub Pages build the REPOSITORY, and gives where it is."
  (concione-live
   `("gh" "api" "--method" "POST" ,(format "repos/%s/pages/builds" repository))
   (lambda (_) (concione-give (bardo--pages-url repository)))
   (lambda (_code _out why)
     (concione-fail (format "publish: gh-pages of %s is pushed, but GitHub does not build it: %s
In Settings, Pages, the source must be the branch gh-pages"
                            repository (string-trim why))))))

(defun bardo--publish (repository)
  "The function of the verb `publish' of the REPOSITORY on GitHub, OWNER/NAME."
  (lambda (_pairs input)
    (let* ((self (concione-self input))
           (root (plist-get self :root))
           (rev (plist-get self :rev)))
      (if (not (and root rev))
          (concione-fail "publish: the tree has changes that are not committed: a site is of a commit")
        ;; The site, built: a reading, and built once for a commit.
        (concione-ask
         `("nix" "--extra-experimental-features" "nix-command flakes"
           "build" "--no-update-lock-file" "--no-link" "--print-out-paths" ,(concat root "#site"))
         (lambda (site)
           ;; A repository of its own, out of the way, whose tree is the site.
           (concione-ask
            '("mktemp" "-d")
            (lambda (git)
              (let ((here `("git" "--git-dir" ,git "--work-tree" ,site
                            "-c" "user.name=bardo" "-c" "user.email=bardo@localhost")))
                (concione-live
                 `("git" "--git-dir" ,git "init" "--quiet")
                 (lambda (_)
                   (concione-live
                    `(,@here "add" "--all")
                    (lambda (_)
                      (concione-live
                       `(,@here "commit" "--quiet" "--message" ,(concat "The site at " rev))
                       (lambda (_)
                         (concione-live
                          `("git" "--git-dir" ,git
                            "-c" "credential.helper=" "-c" "credential.helper=!gh auth git-credential"
                            "push" "--force" "--quiet" ,(format "https://github.com/%s" repository)
                            "HEAD:refs/heads/gh-pages")
                          (lambda (_) (bardo--pages-build repository))))))))))))))))))

(defun bardo-publish (repository)
  "The verb `publish' of the REPOSITORY on GitHub, OWNER/NAME.
For `concione-verb-main'."
  (cons `(:name "publish" :interface "1.0" :autonomy write
          :doc ,(format "The site of %s at this commit, its package site, on GitHub Pages: the branch gh-pages."
                        repository)
          :asks ()
          :gives string
          :keeps "the branch gh-pages is the site of one commit, and nothing else")
        (bardo--publish repository)))

(provide 'bardo-pages)
;;; bardo-pages.el ends here
