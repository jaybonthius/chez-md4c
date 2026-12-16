(import (chezscheme) (md4c) (check) (html) (reference) (support))

;; Written out rather than derived from the library, so that a change to the
;; dialect markdown-parse reads by default shows here.
(define default-options "--ftables --fstrikethrough --ftasklists --fpermissive-autolinks --fno-html")

(define every-flag (enum-set-universe markdown-default-flags))

(define every-option
  (apply string-append (map (lambda (flag) (format " --f~a" flag)) (enum-set->list every-flag))))

(define files
  '("spec.txt" "regressions.txt" "coverage.txt" "spec-admonitions.txt" "spec-footnotes.txt"
    "spec-hard-soft-breaks.txt" "spec-highlight.txt" "spec-insert.txt" "spec-latex-math.txt"
    "spec-permissive-autolinks.txt" "spec-preserve-blank-lines.txt" "spec-spoilers.txt"
    "spec-strikethrough.txt" "spec-subscripts.txt" "spec-superscripts.txt" "spec-tables.txt"
    "spec-tasklists.txt" "spec-underline.txt" "spec-wiki-links.txt"))

;; Each example is read with the options its file gives it, with
;; markdown-parse's default and with every flag. Blank lines kept as blocks
;; have no records, so an example that asks for them is read only the other
;; two ways.
(define (runs example)
  (let ([own (spec-example-options example)]
        [others (list (list default-options markdown-parse)
                      (list every-option (lambda (markdown) (markdown-parse markdown every-flag))))])
    (if (string-contains? own "--fpreserve-blank-lines")
        others
        (cons (list own (lambda (markdown) (markdown-parse markdown (options->flags own)))) others))))

(define (options->flags options)
  (let loop ([words (words options)] [flags '()])
    (if (null? words)
        ((enum-set-constructor every-flag) flags)
        (loop (cdr words) (append (option-flags (car words)) flags)))))

(define (option-flags option)
  (cond
    [(string=? option "--fpermissive-autolinks")
     '(permissive-url-autolinks permissive-email-autolinks permissive-www-autolinks)]
    [(string=? option "--fno-html") '(no-html-blocks no-html-spans)]
    [else (list (string->symbol (substring option 3 (string-length option))))]))

(define (words s)
  (let loop ([i 0] [start #f] [words '()])
    (cond
      [(= i (string-length s)) (reverse (if start (cons (substring s start i) words) words))]
      [(char=? (string-ref s i) #\space)
       (loop (+ i 1) #f (if start (cons (substring s start i) words) words))]
      [else (loop (+ i 1) (or start i) words)])))

(define (check-file file)
  (let* ([examples (spec-examples (string-append "vendor/md4c/test/" file))]
         [jobs (apply append
                 (map (lambda (example) (map (lambda (run) (cons example run)) (runs example)))
                      examples))]
         [expected (md2html file
                     (map (lambda (job) (cons (spec-example-markdown (car job)) (cadr job))) jobs))])
    (for-each
      (lambda (job html)
        (let ([example (car job)])
          (check-equal? (list file (spec-example-line example) (cadr job) html)
            (list file (spec-example-line example) (cadr job)
                  (blocks->html ((caddr job) (spec-example-markdown example)))))))
      jobs expected)
    (length jobs)))

;; How many readings of each file are compared, so that one left out shows.
(for-each
  (lambda (file compared)
    (test file (check-equal? compared (check-file file))))
  files
  '(1956 390 73 15 84 6 63 66 18 99 20 120 15 36 48 36 15 12 69))

(test-exit)
