(import (chezscheme) (md4c) (check) (html) (reference) (support))

(define pieces
  '#("*" "**" "_" "`" "```" "~" "~~" "[" "]" "(" ")" "![" "](" "<" ">" "> " "#" "# " "-" "- " "---"
     "|" "|-|" ":" "1. " "- [x] " "- [ ] " "&amp;" "&#" "&#x" ";" "&ngE;" "\\" "\n" "\n\n" "\r" "\r\n"
     " " "  " "\t" "    " "a" "bc" "é" "日本" "😀" "\x0;" "https://x.org" "www.y.org" "a@b.org"
     "javascript:" "\"" "'" "=" "===" "\xa0;" "\x3000;" "\f" "\v" "+ " "2) " "~~~" "\\*" "\\_"
     "\\[" "\\`" ">>" "    > "
     "[[" "]]" "$" "$$" "==" "++" "^" "||" "[^1]" "[^a]" "[^1]: " "[^a]: " "]:" "> [!NOTE]\n"
     "[!TIP]" "<b>" "</b>" "<!--" "-->" "<div>\n" "<a\n" "href=x>" "- [X]\n"))

(define (random-document length)
  (let-values ([(port document) (open-string-output-port)])
    (do ([i 0 (+ i 1)]) ((= i length) (document))
      (put-string port (vector-ref pieces (random (vector-length pieces)))))))

(define every-flag (enum-set-universe markdown-default-flags))

(define (random-flags)
  ((enum-set-constructor every-flag) (filter (lambda (flag) (= (random 2) 0)) (enum-set->list every-flag))))

(define (options flags)
  (apply string-append (map (lambda (flag) (format " --f~a" flag)) (enum-set->list flags))))

(define (prefix? p s) (and (<= (string-length p) (string-length s)) (string=? p (substring s 0 (string-length p)))))

(define (suffix? p s)
  (let ([n (string-length s)] [m (string-length p)])
    (and (<= m n) (string=? p (substring s (- n m) n)))))

(define (span-delimiter kind)
  (case kind
    [(underline) "_"]
    [(math) "$"]
    [(display-math) "$$"]
    [(spoiler) "||"]
    [(superscript) "^"]
    [(subscript) "~"]
    [(highlight) "=="]
    [(insert) "++"]
    [else #f]))

(define (break-source? s)
  (let loop ([i 0])
    (cond
      [(and (< i (string-length s)) (memv (string-ref s i) '(#\space #\tab))) (loop (+ i 1))]
      [else
       (let ([rest (substring s (if (and (< i (string-length s)) (char=? (string-ref s i) #\\)) (+ i 1) i)
                              (string-length s))])
         (member rest '("\n" "\r\n" "\r")))])))

(define (broken document flags)
  (define problems '())
  (define (problem! what x) (set! problems (cons (list what x) problems)))
  (define n (string-length document))
  (define (source-of s e) (substring document s e))
  ;; md4c gives text it made up, such as a NUL's replacement, no place, and
  ;; collapse-whitespace drops white space beside a delimiter, so a
  ;; delimiter is looked for only beside placed contents, and not past white
  ;; space when that flag is on.
  (define (delimited? inline contents open close)
    (let* ([s (markdown-inline-start inline)] [e (markdown-inline-end inline)] [source (source-of s e)]
           [dropped? (lambda (i)
                       (and (enum-set-member? 'collapse-whitespace flags) (<= 0 i) (< i n)
                            (memv (string-ref document i) '(#\space #\tab #\newline #\return #\vtab #\page))))])
      (and (or (not (placed-edge? contents car)) (prefix? open source) (dropped? (- s 1)))
           (or (not (placed-edge? contents (lambda (l) (car (last-pair l))))) (suffix? close source)
               (dropped? e)))))
  (define (placed-edge? contents edge)
    (or (null? contents)
        (let ([i (edge contents)])
          (and (markdown-inline-start i)
               (placed-edge? (cond
                               [(markdown-span? i) (markdown-span-inlines i)]
                               [(markdown-wiki-link? i) (markdown-wiki-link-inlines i)]
                               [else '()])
                             edge)))))
  (define (check-inlines inlines start end)
    (let loop ([inlines inlines] [previous-end start])
      (unless (null? inlines)
        (let* ([i (car inlines)] [s (markdown-inline-start i)] [e (markdown-inline-end i)])
          (when s
            (unless (<= start s e end) (problem! 'inline-outside-parent (list s e start end)))
            (unless (<= previous-end s) (problem! 'inline-overlaps-the-one-before (list previous-end s e))))
          (when (markdown-text? i)
            (when (and s (not (string=? (source-of s e) (markdown-text-string i)))
                       (not (char=? (string-ref document s) #\&)))
              (problem! 'text-not-its-source (list s e (markdown-text-string i)))))
          (when (and s (markdown-line-break? i) (not (break-source? (source-of s e))))
            (problem! 'break-not-a-line-ending (list s e)))
          (when (and s (markdown-html? i))
            (let ([source (source-of s e)])
              (unless (and (prefix? "<" source) (suffix? ">" source))
                (problem! 'html-not-a-tag (list s e)))
              (unless (or (string=? source (markdown-html-text i))
                          (exists (lambda (c) (memv c '(#\newline #\return))) (string->list source)))
                (problem! 'html-not-its-source (list s e)))))
          (when (and s (markdown-span? i) (span-delimiter (markdown-span-kind i)))
            (unless (delimited? i (markdown-span-inlines i) (span-delimiter (markdown-span-kind i))
                      (span-delimiter (markdown-span-kind i)))
              (problem! 'span-without-delimiters (list s e (markdown-span-kind i)))))
          (when (and s (markdown-wiki-link? i))
            (unless (delimited? i (markdown-wiki-link-inlines i) "[[" "]]")
              (problem! 'wiki-link-without-brackets (list s e))))
          (when (and s (markdown-footnote-reference? i))
            (unless (string=? (source-of s e) (string-append "[^" (markdown-footnote-reference-label i) "]"))
              (problem! 'footnote-reference-not-its-label (list s e))))
          (let ([children (cond
                            [(markdown-span? i) (markdown-span-inlines i)]
                            [(markdown-link? i) (markdown-link-inlines i)]
                            [(markdown-image? i) (markdown-image-inlines i)]
                            [(markdown-wiki-link? i) (markdown-wiki-link-inlines i)]
                            [else '()])])
            (if s (check-inlines children s e) (check-inlines children start end)))
          (loop (cdr inlines) (or e previous-end)))))
    (markdown-inlines-text inlines))
  (define (check-blocks blocks start end)
    (let loop ([blocks blocks] [previous-end start])
      (unless (null? blocks)
        (let* ([b (car blocks)] [s (markdown-block-start b)] [e (markdown-block-end b)])
          (unless (<= start previous-end s e end)
            (problem! 'block-out-of-order (list previous-end s e start end)))
          (cond
            [(markdown-paragraph? b) (check-inlines (markdown-paragraph-inlines b) s e)]
            [(markdown-heading? b) (check-inlines (markdown-heading-inlines b) s e)]
            [(markdown-table? b)
             (for-each (lambda (cell) (check-inlines cell s e))
                       (apply append (markdown-table-header b) (markdown-table-rows b)))]
            [(markdown-quote? b) (check-blocks (markdown-quote-blocks b) s e)]
            [(markdown-admonition? b) (check-blocks (markdown-admonition-blocks b) s e)]
            [(markdown-list? b) (check-blocks (markdown-list-items b) s e)]
            [(markdown-item? b)
             (let ([box (markdown-item-task-start b)])
               (unless (eq? (not box) (not (markdown-item-task? b)))
                 (problem! 'task-box-without-task (list s e)))
               (when box
                 (let ([mark (string-ref document (+ box 1))])
                   (unless (and (char=? (string-ref document box) #\[)
                                (memv mark '(#\space #\x #\X))
                                (char=? (string-ref document (+ box 2)) #\])
                                (eq? (markdown-item-checked? b) (and (memv mark '(#\x #\X)) #t)))
                     (problem! 'task-box-not-its-source (list box))))))
             (check-blocks (markdown-item-blocks b) s e)])
          (loop (cdr blocks) e)))))
  ;; md4c counts in REFERENCE-COUNT the references outside the definitions
  ;; and goes on numbering those inside them. It also counts and numbers a
  ;; reference inside an equation, which it then reports as the equation's
  ;; text.
  (define (check-definitions definitions body-references)
    (define definition-references (filter markdown-footnote-reference? (all-inlines definitions)))
    (for-each
      (lambda (d)
        (let ([s (markdown-footnote-definition-start d)] [e (markdown-footnote-definition-end d)]
              [id (markdown-footnote-definition-id d)])
          (if s
              (begin
                (unless (prefix? (string-append "[^" (markdown-footnote-definition-label d) "]:") (source-of s e))
                  (problem! 'footnote-definition-not-its-label (list s e)))
                (check-inlines (markdown-footnote-definition-inlines d) s e))
              (check-inlines (markdown-footnote-definition-inlines d) 0 n))
          (let* ([to-this (lambda (r) (= (markdown-footnote-reference-id r) id))]
                 [occurrences (map markdown-footnote-reference-occurrence
                                   (filter to-this (append body-references definition-references)))])
            (unless (if (enum-set-member? 'latex-math flags)
                        (and (apply < 0 occurrences)
                             (>= (markdown-footnote-definition-reference-count d)
                                 (length (filter to-this body-references))))
                        (and (equal? occurrences (map add1 (iota (length occurrences))))
                             (= (markdown-footnote-definition-reference-count d)
                                (length (filter to-this body-references)))))
              (problem! 'footnote-references-miscounted (list id occurrences))))))
      definitions)
    (unless (for-all (lambda (r) (exists (lambda (d) (= (markdown-footnote-definition-id d)
                                                        (markdown-footnote-reference-id r)))
                                         definitions))
                     (append body-references definition-references))
      (problem! 'footnote-reference-without-definition document)))
  (let ([blocks (markdown-parse document flags)])
    (let-values ([(blocks definitions) (partition markdown-block? blocks)])
      (check-blocks blocks 0 n)
      (check-definitions definitions (filter markdown-footnote-reference? (all-inlines blocks))))
    (unless (equal? (blocks->datum blocks) (blocks->datum (markdown-parse document flags)))
      (problem! 'parses-differ document)))
  problems)

;; md2html runs for the first of them only, since a process for each of
;; 20,000 would take most of the test's time.
(test "random documents, half in the default dialect and half in random ones, keep every invariant"
  (random-seed 20261111)
  (let loop ([i 0] [compared '()])
    (if (= i 20000)
        (let ([compared (reverse compared)])
          (for-each
            (lambda (job expected)
              (check-equal? (list (car job) (cadr job) expected) (list (car job) (cadr job) (caddr job))))
            compared
            (md2html "random" (map (lambda (job) (cons (car job) (cadr job))) compared))))
        (let ([document (random-document (+ 1 (random 40)))]
              [flags (if (even? i) markdown-default-flags (random-flags))])
          (check-equal? (list document (enum-set->list flags) '())
            (list document (enum-set->list flags) (broken document flags)))
          (loop (+ i 1)
                (if (< i 2000)
                    (cons (list document (options flags) (blocks->html (markdown-parse document flags))) compared)
                    compared))))))

(test-exit)
