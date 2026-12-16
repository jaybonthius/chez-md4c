(import (chezscheme) (md4c) (check) (html) (reference))

;; Written out rather than derived from the library, so that a change to the
;; dialect markdown-parse reads by default shows here.
(define default-options "--ftables --fstrikethrough --ftasklists --fpermissive-autolinks --fno-html")

(define files
  '("spec.txt" "regressions.txt" "coverage.txt" "spec-admonitions.txt" "spec-footnotes.txt"
    "spec-hard-soft-breaks.txt" "spec-highlight.txt" "spec-insert.txt" "spec-latex-math.txt"
    "spec-permissive-autolinks.txt" "spec-preserve-blank-lines.txt" "spec-spoilers.txt"
    "spec-strikethrough.txt" "spec-subscripts.txt" "spec-superscripts.txt" "spec-tables.txt"
    "spec-tasklists.txt" "spec-underline.txt" "spec-wiki-links.txt"))

(define (check-file file)
  (let* ([examples (spec-examples (string-append "vendor/md4c/test/" file))]
         [expected (md2html file
                     (map (lambda (example) (cons (spec-example-markdown example) default-options))
                          examples))])
    (for-each
      (lambda (example html)
        (check-equal? (list file (spec-example-line example) html)
          (list file (spec-example-line example)
                (blocks->html (markdown-parse (spec-example-markdown example))))))
      examples expected)
    (length examples)))

;; How many examples of each file are compared, so that one left out shows.
(for-each
  (lambda (file compared)
    (test file (check-equal? compared (check-file file))))
  files
  '(652 130 27 5 28 2 21 22 6 33 10 40 5 12 16 12 5 4 23))

(test-exit)
