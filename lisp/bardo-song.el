;;; bardo-song.el --- The bard tells of the types of the others  -*- lexical-binding: t; -*-

;; Package-Requires: ((emacs "30.1") (sinopia "0.1.0"))

;;; Commentary:
;; The bard asks concione what there is, (catalog), and the verbs of each object, (verbs
;; OBJECT): what each says of itself carries the declarations of the types it uses.  So it
;; knows the types of each context, without reading a repository, and tells of them, one line
;; each, to be read back:
;;
;;   (declares shop (environment (staging) (prod)))   a context declares a type
;;   (common shop commit)                            it is the one of the bard
;;   (diverges shop ref)                             the name of the bard, another type
;;   (same deploy sha commit)                        a type of the bard, under another name
;;   (again 3 (:string (= 40 (any "0-9a-f")))        the same type, in more contexts,
;;          (shop commit) (billing sha) (deploy rev))  under these names, and not the bard's
;;
;; The last one is what the bard is for: a type said again is one to say once, here.  The
;; ones of the bard are counted too, by name: how many contexts take each.
;;
;;   (taken commit 2 shop deploy)
;;
;; It only reads, and only through concione.

;;; Code:

(require 'seq)
(require 'subr-x)
(require 'sinopia-sum)
(require 'sinopia-codec)
(require 'sinopia-effect)
(require 'bardo)

;;;; The song: of the types of each object, the lines

(defun bardo-song (objects common)
  "The lines that tell of OBJECTS, with the types of the bard COMMON.
OBJECTS is an alist from the name of an object to the declarations of its types;
COMMON the declarations of the bard.  The lines are values: see the commentary."
  (let* ((declared
          (seq-mapcat (pcase-lambda (`(,object . ,declarations))
                        (seq-map (lambda (declaration) (list 'declares object declaration)) declarations))
                      objects))
         (judged
          (seq-mapcat
           (pcase-lambda (`(,object . ,declarations))
             (seq-keep (lambda (declaration)
                         (let ((theirs (assq (car declaration) common))
                               (same (seq-find (lambda (one) (equal (cdr one) (cdr declaration))) common)))
                           (cond ((equal declaration theirs) (list 'common object (car declaration)))
                                 (theirs (list 'diverges object (car declaration)))
                                 (same (list 'same object (car declaration) (car same))))))
                       declarations))
           objects))
         ;; The same body in more than one object, and not one of the bard's.
         (bodies
          (seq-reduce (lambda (bodies line)
                        (pcase-let* ((`(declares ,object (,name . ,body)) line)
                                     (entry (assoc body bodies)))
                          (if (or (assq name common) (seq-find (lambda (one) (equal (cdr one) body)) common))
                              bodies
                            (if entry
                                (progn (setcdr entry (append (cdr entry) (list (list object name)))) bodies)
                              (append bodies (list (list body (list object name))))))))
                      declared nil))
         (again
          (seq-keep (pcase-lambda (`(,body . ,where))
                      (let ((objects (seq-uniq (seq-map #'car where))))
                        (and (cdr objects) `(again ,(length objects) ,body ,@where))))
                    bodies))
         (taken
          (seq-keep (lambda (declaration)
                      (let ((objects (seq-uniq
                                      (seq-keep (pcase-lambda (`(,kind ,object ,name))
                                                  (and (eq kind 'common) (eq name (car declaration)) object))
                                                judged))))
                        (and objects `(taken ,(car declaration) ,(length objects) ,@objects))))
                    common)))
    (append declared judged again taken)))

;;;; What concione says

(defun bardo--lines (text)
  "The values of TEXT, one a line, as concione prints them.
The lines that do not read are left out."
  (seq-keep (lambda (line)
              (pcase (sinopia-try (lambda () (read-from-string line)))
                (`(ok (,value . ,_)) value)))
            (split-string text "\n" t)))

(defun bardo--types-of (text)
  "The declarations of the types of the verbs that TEXT, from (verbs OBJECT), says.
Each once, in the order they come."
  (seq-uniq (seq-mapcat (lambda (value)
                          (pcase value
                            (`(verb ,_ ,(and interface (pred plistp))) (plist-get interface :types))))
                        (bardo--lines text))))

(defun bardo--why (result)
  "Why RESULT, of a command, is not ok, on one line."
  (pcase result
    (`(err (exit ,code ,out ,error))
     (format "%s (%s)" (string-join (split-string (concat out "\n" error) "\n" t) " ") code))
    (`(err ,reason) (format "%S" reason))
    (_ (format "%S" result))))

(defun bardo-plan (concione)
  "The plan that asks CONCIONE, the command, of the types of the others.
Then it sings them."
  (let ((fail (lambda (text) (list (sinopia-effect-say (concat text "\n")) (sinopia-effect-exit 1)))))
    (list
     (sinopia-effect-ask
      (list concione "(catalog)")
      (lambda (result)
        (pcase result
          (`(ok ,text)
           (named-let each ((objects (seq-keep (lambda (value) (pcase value (`(object ,name ,_) name)))
                                               (bardo--lines text)))
                            (sung nil))
             (if (null objects)
                 (list (sinopia-effect-out
                        (mapconcat (lambda (line) (format "%S\n" line)) (bardo-song (reverse sung) bardo-types) "")))
               (list (sinopia-effect-ask
                      (list concione (format "(verbs %s)" (car objects)))
                      (lambda (result)
                        (pcase result
                          (`(ok ,text) (each (cdr objects) (cons (cons (car objects) (bardo--types-of text)) sung)))
                          (_ (funcall fail (format "[ERROR] concione does not say the verbs of %s: %s"
                                                   (car objects) (bardo--why result)))))))))))
          (_ (funcall fail (format "[ERROR] concione does not say what there is: %s" (bardo--why result))))))))))

(defconst bardo-options
  '((concione value "the command of concione"))
  "The options of the bard.")

(defun bardo-script (input)
  "The plan of the script bardo for INPUT."
  (pcase (sinopia-try (lambda () (sinopia-flags-parse bardo-options (sinopia-script-input-argv input))))
    (`(ok (,options nil)) (bardo-plan (or (alist-get 'concione options) "concione")))
    (_ (list (sinopia-effect-say "usage: bardo [--concione CMD]\n") (sinopia-effect-exit 2)))))

(provide 'bardo-song)
;;; bardo-song.el ends here
