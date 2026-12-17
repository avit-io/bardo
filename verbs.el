;;; verbs.el --- The verbs of the bard itself  -*- lexical-binding: t; -*-

;;; Commentary:
;; The bard answers concione with two verbs of its own modules: its checks, and its release.
;; Its CI and its CD are messages to it, as ci/functions.el says them.

;;; Code:

(require 'bardo-flake)
(require 'bardo-github)

(concione-verb-main
 (list (bardo-check)
       (bardo-release "avit-io/bardo")))

;;; verbs.el ends here
