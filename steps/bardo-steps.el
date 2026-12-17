;;; bardo-steps.el --- Verbs whose commands give their value where they are called  -*- lexical-binding: t; -*-

;; Package-Requires: ((emacs "30.1"))
;; Keywords: tools
;; URL: https://github.com/avit-io/bardo

;;; Commentary:
;; A verb written as a function of concione is: a command is called, and its answer is the
;; value of the call.
;;
;;   (defun shop-git (&rest words)
;;     (bardo-ask (cons "git" words)))
;;
;;   (bardo-steps
;;    (lambda (pairs _input)
;;      (let ((rev (shop-git "rev-parse" (alist-get 'ref pairs))))
;;        (shop-git "show" "--no-patch" "--format=%s" rev))))
;;
;; So the commands compose as Lisp does: in a `let*', in a `mapcar', in a function that helps.
;; A technology is a few functions as shop-git, here or in the repository that uses it.
;;
;; What the function gives is what the verb gives.  A command that fails ends the verb, which
;; says which one and why; who wants to go on catches it:
;;
;;   (condition-case why (bardo-ask '("git" "rev-parse" "v1"))
;;     (bardo-command nil))
;;
;; The error is (bardo-command CODE OUT ERR ARGV), CODE nil if it did not start.  Below, each
;; call is the one of concione: dry, predicted or in a test, it is as ever.

;;; Code:

(require 'seq)
(require 'concione-verb)

(define-error 'bardo-command "A command failed")

(defvar bardo--steps nil
  "How the verb that runs in this thread has a step done, and takes its value.")

(defun bardo--shown (argv)
  "ARGV as it is said when it fails: its first words, not its secret."
  (pcase argv
    (`(,(or 'input 'told) ,_ ,command) (bardo--shown command))
    (_ (string-join (seq-take argv 4) " "))))

(defun bardo--command (how argv)
  "The answer of ARGV, done by HOW: `concione-ask' or `concione-live'."
  (unless bardo--steps (error "%s: called outside `bardo-steps'" (bardo--shown argv)))
  (pcase (funcall bardo--steps
                  (lambda (k)
                    (funcall how argv
                             (lambda (text) (funcall k (list 'ok text)))
                             (lambda (code out why) (funcall k (list 'err code out why))))))
    (`(ok ,text) text)
    (`(err . ,why) (signal 'bardo-command (append why (list argv))))))

(defun bardo-ask (argv)
  "The answer of ARGV, a command that only reads, trimmed.
ARGV may be a `concione-input' or a `concione-told'."
  (bardo--command #'concione-ask argv))

(defun bardo-live (argv)
  "Run ARGV, a command that changes the world, and give what it printed.
Dry it is said and not run, and it gives the empty text."
  (bardo--command #'concione-live argv))

(defun bardo-fail (text &optional code)
  "End the verb, which says TEXT and exits with CODE, or with 1."
  (throw 'bardo--end (concione-fail text code)))

(defun bardo-steps (function)
  "The function of a verb that gives what FUNCTION gives, its commands run.
FUNCTION takes the pairs and the input.  A thread runs it and waits at each
command, while the plan goes on: the two take turns, SAID what the one says and
ANSWER, a list of the value, what it is answered.
shortcut: if the plan ends at a command, the thread waits until Emacs exits; end
it when verbs run in an Emacs that stays open."
  (lambda (pairs input)
    (let* ((mutex (make-mutex)) (turn (make-condition-variable mutex))
           (said nil) (answer nil) (next nil)
           (ask (lambda (step)
                  (with-mutex mutex
                    (setq answer nil said (list 'step step))
                    (condition-notify turn t)
                    (while (null answer) (condition-wait turn))
                    (car answer)))))
      (setq next
            (lambda ()
              (with-mutex mutex (while (null said) (condition-wait turn)))
              (pcase-exhaustive (prog1 said (setq said nil))
                (`(end ,plan) plan)
                (`(error (bardo-command ,code ,_ ,why ,argv))
                 (concione-fail (format "%s: %s" (bardo--shown argv)
                                        (if code (concione-why (list 'exit code)) why))))
                (`(error ,why) (signal (car why) (cdr why)))
                (`(step ,step)
                 (funcall step (lambda (value)
                                 (with-mutex mutex (setq answer (list value)) (condition-notify turn t))
                                 (funcall next)))))))
      (make-thread
       (lambda ()
         (let* ((bardo--steps ask)
                (end (condition-case why
                         (list 'end (catch 'bardo--end (concione-give (funcall function pairs input))))
                       (error (list 'error why)))))
           (with-mutex mutex (setq said end) (condition-notify turn t)))))
      (funcall next))))

(provide 'bardo-steps)
;;; bardo-steps.el ends here
