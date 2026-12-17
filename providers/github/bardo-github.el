;;; bardo-github.el --- GitHub: the release of a version, and a site on Pages  -*- lexical-binding: t; -*-

;; Package-Requires: ((emacs "30.1"))
;; Keywords: tools
;; URL: https://github.com/avit-io/bardo

;;; Commentary:
;; What a repository does on GitHub, as verbs: it says where it is, and offers them.
;;
;;   (concione-verb-main (list (bardo-github-release "avit-io/shop")
;;                             (bardo-github-pages "avit-io/shop")))
;;
;; They enter with the credential they are run with, as gh takes it: GH_TOKEN, or GITHUB_TOKEN
;; in an action.
;;
;; A version is a tag, vMAJOR.MINOR.PATCH, on a commit, and a release of GitHub that says it.
;; Who depends on the repository takes the tag.  The release is of the commit the verb is asked
;; at, and of no other.  A version is released once: if its tag is there, on whatever commit,
;; nothing is touched.
;;
;; A site that is built becomes the branch gh-pages, which GitHub Pages serves.  Who composes
;; gives the site, whoever built it:
;;
;;   (let ((at (pin shop "main")))
;;     (shop/pages :at at :site (shop/site :at at)))
;;
;; The branch has one commit, the site and nothing else: what it was before is not kept, the
;; repository keeps it.  The push is followed by a request to build the site: GitHub Pages does
;; not see by itself a push made with the GITHUB_TOKEN of an action, which needs the permission
;; pages: write.

;;; Code:

(require 'concione-verb)

;;;; A version

(defconst bardo-github--version "\\`[0-9]+\\.[0-9]+\\.[0-9]+\\'"
  "A version: MAJOR.MINOR.PATCH, without the v of its tag.")

(defun bardo-github--tag-there-p (repository tag)
  "Whether REPOSITORY has TAG: GitHub answers 404 if it has not."
  (condition-case why
      (concione-ask `("gh" "api" ,(format "repos/%s/git/ref/tags/%s" repository tag)))
    (concione-command
     (pcase-let ((`(,code ,_ ,text . ,_) (cdr why)))
       (unless (and code (string-match-p "HTTP 404" text))
         (concione-fail (format "release: GitHub does not say whether %s is there: %s" tag (string-trim text))))
       nil))))

(defun bardo-github-release (repository)
  "The verb `release' of the REPOSITORY on GitHub, OWNER/NAME.
For `concione-verb-main'."
  (cons `(:name "release" :interface "1.0" :autonomy write
          :doc ,(format "The version of %s at this commit: its tag vVERSION, and a release of GitHub." repository)
          :asks ((version string :doc "the version, MAJOR.MINOR.PATCH, as 1.2.0"))
          :gives string
          :keeps "a version is released once: if its tag is there, nothing is touched")
        (lambda (pairs input)
          (let* ((version (alist-get 'version pairs))
                 (tag (concat "v" version))
                 (rev (plist-get (concione-self input) :rev)))
            (unless (string-match-p bardo-github--version version)
              (concione-fail (format "release: version=%s is not one: MAJOR.MINOR.PATCH, as 1.2.0" version) 2))
            (unless rev
              (concione-fail "release: the tree has changes that are not committed: a version is of a commit"))
            (when (bardo-github--tag-there-p repository tag)
              (concione-fail (format "release: %s of %s is there already: a version is released once"
                                     tag repository)))
            (concione-live `("gh" "release" "create" ,tag "--repo" ,repository "--target" ,rev
                             "--title" ,tag "--generate-notes"))
            tag))))

;;;; A site

(defun bardo-github--pages-url (repository)
  "Where GitHub Pages serves the REPOSITORY, OWNER/NAME."
  (pcase (split-string repository "/")
    (`(,owner ,name) (format "https://%s.github.io/%s/" (downcase owner) name))))

(defun bardo-github--pages-push (site text repository)
  "Make SITE the branch gh-pages of REPOSITORY: one commit, that says TEXT."
  ;; A repository of its own, out of the way, whose tree is the site.
  (let* ((dir (concione-ask '("mktemp" "-d")))
         (git (lambda (&rest words)
                (concione-live `("git" "--git-dir" ,dir "--work-tree" ,site
                                  "-c" "user.name=bardo" "-c" "user.email=bardo@localhost"
                                  "-c" "credential.helper=" "-c" "credential.helper=!gh auth git-credential"
                                  ,@words)))))
    (funcall git "init" "--quiet")
    (funcall git "add" "--all")
    (funcall git "commit" "--quiet" "--message" text)
    (funcall git "push" "--force" "--quiet" (concat "https://github.com/" repository)
             "HEAD:refs/heads/gh-pages")))

(defun bardo-github--pages-source (repository)
  "What GitHub Pages serves of REPOSITORY, \"legacy BRANCH\"; nil if nothing.
Only legacy, Deploy from a branch, serves a branch.  From another branch the
build goes well too, and what is online is another site."
  (condition-case nil
      (concione-ask `("gh" "api" ,(format "repos/%s/pages" repository)
                      "--jq" ".build_type + \" \" + .source.branch"))
    (concione-command nil)))

(defun bardo-github-pages (repository)
  "The verb `pages' of the REPOSITORY on GitHub, OWNER/NAME.
For `concione-verb-main'."
  (cons `(:name "pages" :interface "1.0" :autonomy write
          :doc ,(format "A site, built, on the GitHub Pages of %s: the branch gh-pages. It gives where it is."
                        repository)
          :asks ((site string :doc "where the site is built, in the store, as site gives it"))
          :gives string
          :keeps "the branch gh-pages is one site, and nothing else")
        (lambda (pairs input)
          (let ((site (alist-get 'site pairs))
                (rev (plist-get (concione-self input) :rev)))
            (unless (string-match-p "\\`/nix/store/[^/[:space:]]+\\'" site)
              (concione-fail (format "pages: site=%s is not one: a path of the store" site) 2))
            (unless rev
              (concione-fail "pages: the tree has changes that are not committed: a site is of a commit"))
            (bardo-github--pages-push site (concat "The site at " rev) repository)
            (unless (equal (bardo-github--pages-source repository) "legacy gh-pages")
              (concione-fail (format "pages: GitHub does not serve the branch gh-pages of %s:
in Settings, Pages, the source must be: Deploy from a branch, gh-pages, / (root)" repository)))
            (concione-live `("gh" "api" "--method" "POST" ,(format "repos/%s/pages/builds" repository)))
            (bardo-github--pages-url repository)))))

(provide 'bardo-github)
;;; bardo-github.el ends here
