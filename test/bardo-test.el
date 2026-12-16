;;; bardo-test.el --- The song of the bard, as tests  -*- lexical-binding: t; -*-

;;; Commentary:
;; Three contexts: shop takes the commit of the bard and declares its environments; billing
;; has a ref that is not the bard's; deploy declares the same environments.  Nothing is run.

;;; Code:

(require 'ert)
(require 'bardo-song)

(defconst bardo-test--objects
  `((shop ,bardo-commit (environment (staging) (prod)))
    (billing (amount :string (+ digit)) (ref :string (+ alnum)))
    (deploy (cents :string (+ digit)) (environment (staging) (prod)) ,bardo-commit))
  "The types of three contexts.")

(ert-deftest bardo-tells-what-each-context-declares ()
  (let ((song (bardo-song bardo-test--objects bardo-types)))
    (should (member `(declares shop (environment (staging) (prod))) song))
    (should (member '(declares billing (amount :string (+ digit))) song))
    (should (= (seq-count (lambda (line) (eq (car line) 'declares)) song) 7))))

(ert-deftest bardo-tells-who-takes-its-types-and-who-changes-them ()
  (let ((song (bardo-song bardo-test--objects bardo-types)))
    (should (member '(common shop commit) song))
    (should (member '(common deploy commit) song))
    ;; Billing calls ref what is not a ref of the bard: the same word, another type.
    (should (member '(diverges billing ref) song))
    (should (member '(taken commit 2 shop deploy) song))
    (should-not (seq-find (lambda (line) (and (eq (car line) 'taken) (eq (nth 1 line) 'ref))) song))))

(ert-deftest bardo-knows-its-types-under-another-name ()
  (let ((song (bardo-song '((deploy (sha :string (= 40 (any "0-9a-f")))) (shop (rev :string (= 40 (any "0-9a-f")))))
                          bardo-types)))
    (should (member '(same deploy sha commit) song))
    (should (member '(same shop rev commit) song))
    ;; It is the bard's: not a type said again.
    (should-not (assq 'again song))))

(ert-deftest bardo-counts-what-is-said-again ()
  (let ((again (seq-filter (lambda (line) (eq (car line) 'again))
                           (bardo-song bardo-test--objects bardo-types))))
    ;; A number of digits, under two names; and the environments, in two contexts.
    (should (member '(again 2 (:string (+ digit)) (billing amount) (deploy cents)) again))
    (should (member '(again 2 ((staging) (prod)) (shop environment) (deploy environment)) again))
    ;; What is the bard's, or diverges from it, is not said again.
    (should (= (length again) 2))))

(ert-deftest bardo-asks-only-concione ()
  (let* ((verbs (lambda (object types)
                  (format "(verb %s/x (:name \"x\" :interface \"1.0\" :autonomy read :asks ((a string)) :types %S))\n"
                          object types)))
         (world `((("concione" "(catalog)")
                   . (ok "(object shop \"git+ssh://h/shop\")\n(object deploy \"git+ssh://h/deploy\")\n(composition ship (s) \"\")\n"))
                  (("concione" "(verbs shop :at \"main\")") . (ok ,(funcall verbs 'shop (list bardo-commit))))
                  (("concione" "(verbs deploy :at \"dev\")")
                   . (ok ,(concat (funcall verbs 'deploy (list bardo-commit '(environment (staging) (prod))))
                                  (funcall verbs 'deploy (list '(environment (staging) (prod))))
                                  "(verb deploy/old (wrong \"interface 0.9\"))\n")))))
         (sing (lambda (world &rest argv)
                 (seq-take (sinopia-effect-denote (bardo-script (sinopia-script-input :argv argv))
                                                  (list :commands world))
                           3)))
         (result (funcall sing world "--at" "shop=main" "--at=deploy=dev"))
         (song (seq-map (lambda (line) (car (read-from-string line))) (split-string (car result) "\n" t))))
    (should (equal (cdr result) '("" 0)))
    (should (member '(taken commit 2 shop deploy) song))
    ;; A type a context uses in more verbs is one type of that context.
    (should (= (seq-count (lambda (line) (equal line '(declares deploy (environment (staging) (prod))))) song) 1))
    (should (equal (funcall sing (list (car world)) "--at" "shop=main" "--at" "deploy=dev")
                   '("" "[ERROR] concione does not say the verbs of shop: (no-answer (\"concione\" \"(verbs shop :at \\\"main\\\")\"))\n" 1)))
    ;; The branch is of who calls: an object without one is not asked, and it is said.
    (should (equal (funcall sing world "--at" "shop=main")
                   `(,(format "%S\n(common shop commit)\n(taken commit 1 shop)\n" `(declares shop ,bardo-commit))
                     "bardo: no --at for deploy: it is not asked\n" 0)))
    (should (equal (funcall sing world "--at" "moon=main")
                   '("" "bardo: --at moon: not in the catalog\n" 2)))
    (dolist (wrong '(() ("extra") ("--at" "shop") ("--at" "shop=") ("--at" "shop=a" "--at" "shop=b")
                     ("--at" "shop=main" "extra")))
      (should (= (nth 2 (apply sing world wrong)) 2)))))

(ert-deftest bardo-its-types-are-types-of-concione ()
  ;; Each a declaration of a string with a form of rx.
  (dolist (type bardo-types)
    (should (symbolp (car type)))
    (should (eq (nth 1 type) :string))
    (should (stringp (rx-to-string (nth 2 type) t))))
  (should (string-match-p (rx-to-string `(seq bos ,(nth 2 bardo-version) eos) t) "1.2.3-rc.1"))
  (should-not (string-match-p (rx-to-string `(seq bos ,(nth 2 bardo-ref) eos) t) "--upload-pack=x"))
  (should-not (string-match-p (rx-to-string `(seq bos ,(nth 2 bardo-repository) eos) t) "/etc")))

;;; bardo-test.el ends here
