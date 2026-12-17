;;; verbs.el --- The verbs of the bard itself  -*- lexical-binding: t; -*-

;;; Commentary:
;; The bard answers concione with verbs of its own modules, each a thing alone: its checks, its
;; site, where it is published, its release.  ci/functions.el binds them.

;;; Code:

(require 'bardo-github)
(require 'bardo-nix)

(concione-verb-main
 (list (bardo-nix-checks)
       (bardo-nix-check)
       (bardo-nix-package "site" "The site of the bard at this commit, built: where it is in the store.")
       (bardo-github-pages "avit-io/bardo")
       (bardo-github-release "avit-io/bardo")))

;;; verbs.el ends here
