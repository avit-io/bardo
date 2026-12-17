;;; bardo-login.el --- The verb `login', made of the ways a repository enters by  -*- lexical-binding: t; -*-

;; Version: 0.2.0
;; Package-Requires: ((emacs "30.1"))
;; Keywords: tools
;; URL: https://github.com/avit-io/bardo

;;; Commentary:
;; To enter a place is a step of its own: it enters with the credential the verb is run with,
;; and gives the access as a secret.  It changes nothing.
;;
;; It knows no technology.  How a place is entered is a `bardo-login-way', and a module apart
;; has those of a provider: `bardo-login-ecr' and `bardo-login-eks' are of login-aws.  A
;; repository may have its own.  Which ones it offers it says:
;;
;;   (concione-verb-main (append shop-verbs (list (bardo-login bardo-login-ecr bardo-login-eks))))
;;
;; So the verb says the places it takes, and refuses any other.

;;; Code:

(require 'seq)
(require 'concione-verb)

(defun bardo-login-way (what pattern enter)
  "A way to enter a place: WHAT the place is, in words, and how it is written.
PATTERN is the regexp of the whole place.  ENTER takes the place and what each
group of PATTERN matched, nil if nothing, and gives the access."
  (list what pattern enter))

(defun bardo-login--by (ways)
  "The function of the verb `login' that enters by WAYS."
  (lambda (pairs _input)
    (let* ((to (alist-get 'to pairs))
           (way (seq-find (pcase-lambda (`(,_ ,pattern ,_)) (string-match pattern to)) ways)))
      (pcase way
        (`(,_ ,pattern ,enter)
         (string-match pattern to)
         (apply enter to (seq-map (lambda (group) (match-string group to))
                                  (number-sequence 1 (regexp-opt-depth pattern)))))
        (_ (concione-fail (format "login: no way into %s: it takes %s" to (bardo-login--places ways)) 2))))))

(defun bardo-login--places (ways)
  "The places that WAYS enter, in words."
  (string-join (seq-map #'car ways) ", or "))

(defun bardo-login (&rest ways)
  "The verb `login' that enters by WAYS, for `concione-verb-main'."
  (cons `(:name "login" :interface "1.0" :autonomy read
          :doc "The access to the place, a secret.  A reading: it enters, a dry run too."
          :asks ((to string :doc ,(concat "the place to enter: " (bardo-login--places ways))))
          :gives string :secret t
          :keeps "it enters with the credential the verb is run with; the access lasts as long as it lasts")
        (bardo-login--by ways)))

(provide 'bardo-login)
;;; bardo-login.el ends here
