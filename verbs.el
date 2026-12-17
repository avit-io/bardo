;;; verbs.el --- The verbs of the bard itself  -*- lexical-binding: t; -*-

;;; Commentary:
;; The bard answers concione with three verbs of its own modules: its checks, its release, and
;; the publishing of its site.  Its CI and its CD are messages to it, as ci/functions.el says them.

;;; Code:

(require 'bardo-flake)
(require 'bardo-github)
(require 'bardo-pages)

(concione-verb-main
 (list (bardo-check)
       (bardo-release "avit-io/bardo")
       (bardo-publish "avit-io/bardo")))

;;; verbs.el ends here
