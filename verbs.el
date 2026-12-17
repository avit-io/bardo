;;; verbs.el --- The verbs of the bard itself  -*- lexical-binding: t; -*-

;;; Commentary:
;; The bard answers concione with verbs of its own modules, each a thing alone: its checks, its
;; site, where it is published, its release.  ci/functions.el binds them.

;;; Code:

(require 'bardo-flake)
(require 'bardo-github)
(require 'bardo-pages)

(concione-verb-main
 (list (bardo-checks)
       (bardo-check)
       (bardo-package "site" "The site of the bard at this commit, built: where it is in the store.")
       (bardo-pages "avit-io/bardo")
       (bardo-release "avit-io/bardo")))

;;; verbs.el ends here
