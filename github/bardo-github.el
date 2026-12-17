;;; bardo-github.el --- The verb `release': a version of a repository on GitHub  -*- lexical-binding: t; -*-

;; Package-Requires: ((emacs "30.1"))
;; Keywords: tools
;; URL: https://github.com/avit-io/bardo

;;; Commentary:
;; A version is a tag, vMAJOR.MINOR.PATCH, on a commit, and a release of GitHub that says it.
;; Who depends on the repository takes the tag.  The repository says where it is on GitHub:
;;
;;   (concione-verb-main (list (bardo-check) (bardo-release "avit-io/shop")))
;;
;;   concione --yes '(let* ((at (pin shop "main")))
;;                     (shop/release :at at :version "1.2.0"))'
;;
;; The release is of the commit the verb is asked at, and of no other.  A version is released
;; once: if its tag is there, on whatever commit, nothing is touched.  It enters with the
;; credential it is run with, as gh takes it: GH_TOKEN, or GITHUB_TOKEN in an action.

;;; Code:

(require 'concione-verb)

(defconst bardo--version "\\`[0-9]+\\.[0-9]+\\.[0-9]+\\'"
  "A version: MAJOR.MINOR.PATCH, without the v of its tag.")

(defun bardo--release (repository)
  "The function of the verb `release' of the REPOSITORY on GitHub, OWNER/NAME."
  (lambda (pairs input)
    (let* ((version (alist-get 'version pairs))
           (tag (concat "v" version))
           (rev (plist-get (concione-self input) :rev)))
      (cond
       ((not (string-match-p bardo--version version))
        (concione-fail (format "release: version=%s is not one: MAJOR.MINOR.PATCH, as 1.2.0" version) 2))
       ((not rev)
        (concione-fail "release: the tree has changes that are not committed: a version is of a commit"))
       (t
        ;; Is the tag there?  GitHub answers 404 if it is not, and that is the way on.
        (concione-ask
         `("gh" "api" ,(format "repos/%s/git/ref/tags/%s" repository tag))
         (lambda (_) (concione-fail (format "release: %s of %s is there already: a version is released once"
                                            tag repository)))
         (lambda (code _out why)
           (if (and code (string-match-p "HTTP 404" why))
               (concione-live
                `("gh" "release" "create" ,tag "--repo" ,repository "--target" ,rev
                  "--title" ,tag "--generate-notes")
                (lambda (_) (concione-give tag)))
             (concione-fail (format "release: GitHub does not say whether %s is there: %s"
                                    tag (if code (string-trim why) why)))))))))))

(defun bardo-release (repository)
  "The verb `release' of the REPOSITORY on GitHub, OWNER/NAME.
For `concione-verb-main'."
  (cons `(:name "release" :interface "1.0" :autonomy write
          :doc ,(format "The version of %s at this commit: its tag vVERSION, and a release of GitHub." repository)
          :asks ((version string :doc "the version, MAJOR.MINOR.PATCH, as 1.2.0"))
          :gives string
          :keeps "a version is released once: if its tag is there, nothing is touched")
        (bardo--release repository)))

(provide 'bardo-github)
;;; bardo-github.el ends here
