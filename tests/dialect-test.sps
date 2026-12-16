(import (chezscheme) (md4c) (check) (html) (reference) (support))

(define every-flag (enum-set-universe markdown-default-flags))
(define flags (enum-set-constructor every-flag))

(define (spans blocks kind)
  (filter (lambda (i) (and (markdown-span? i) (eq? (markdown-span-kind i) kind))) (all-inlines blocks)))

(define (span? kind) (lambda (blocks) (pair? (spans blocks kind))))

(define (inline? predicate) (lambda (blocks) (exists predicate (all-inlines blocks))))

(define (block? predicate) (lambda (blocks) (exists predicate (all-blocks blocks))))

(define (autolink? blocks)
  (exists (lambda (i) (and (markdown-link? i) (markdown-link-autolink? i))) (all-inlines blocks)))

;; For each flag, a document whose records hold the predicate only with the
;; flag, so that a flag passed to md4c as another shows.
(define flag-cases
  `((collapse-whitespace "a \t  b\n"
      ,(inline? (lambda (i) (and (markdown-text? i) (not (markdown-inline-start i))))))
    (permissive-atx-headers "#h\n" ,(block? markdown-heading?))
    (permissive-url-autolinks "see https://x.org now\n" ,autolink?)
    (permissive-email-autolinks "mail a@b.org now\n" ,autolink?)
    (permissive-www-autolinks "see www.x.org now\n" ,autolink?)
    (no-indented-code "    code\n" ,(block? markdown-paragraph?))
    (no-html-blocks "<div>\nx\n</div>\n" ,(block? markdown-paragraph?))
    (no-html-spans "a <b>c</b>\n" ,(lambda (blocks) (not (exists markdown-html? (all-inlines blocks)))))
    (tables "| a |\n|---|\n| 1 |\n" ,(block? markdown-table?))
    (strikethrough "~~s~~\n" ,(span? 'strikethrough))
    (tasklists "- [x] a\n" ,(block? (lambda (b) (and (markdown-item? b) (markdown-item-task? b)))))
    (latex-math "$x$ $$y$$\n"
      ,(lambda (blocks) (and ((span? 'math) blocks) ((span? 'display-math) blocks))))
    (wiki-links "[[t|l]]\n" ,(inline? markdown-wiki-link?))
    (underline "_u_\n" ,(span? 'underline))
    (hard-soft-breaks "a\nb\n" ,(inline? (lambda (i) (and (markdown-line-break? i) (markdown-line-break-hard? i)))))
    (spoilers "||s||\n" ,(span? 'spoiler))
    (superscripts "^s^\n" ,(span? 'superscript))
    (subscripts "~s~\n" ,(span? 'subscript))
    (admonitions "> [!NOTE]\n> x\n" ,(block? markdown-admonition?))
    (footnotes "x[^1]\n\n[^1]: n\n"
      ,(lambda (blocks)
         (and (exists markdown-footnote-reference? (all-inlines blocks))
              (exists markdown-footnote-definition? blocks))))
    (highlight "==h==\n" ,(span? 'highlight))
    (insert "++i++\n" ,(span? 'insert))))

(test "each flag changes what md4c reads, as md2html's option of the same name does"
  (check-equal? (enum-set->list every-flag) (map car flag-cases))
  (let ([html (md2html "flags"
                (apply append
                  (map (lambda (case) (list (cons (cadr case) "") (cons (cadr case) (format "--f~a" (car case)))))
                       flag-cases)))])
    (let loop ([cases flag-cases] [html html])
      (unless (null? cases)
        (let* ([flag (caar cases)]
               [document (cadar cases)]
               [holds? (caddar cases)]
               [without (markdown-parse document (flags '()))]
               [with (markdown-parse document (flags (list flag)))])
          (check-equal? (list flag (car html) (cadr html))
            (list flag (blocks->html without) (blocks->html with)))
          (check-equal? (list flag #f #t) (list flag (holds? without) (holds? with)))
          (loop (cdr cases) (cddr html)))))))

(test "underline takes _ from emphasis, not *"
  (check-equal? '(underline emphasis)
    (map markdown-span-kind
         (filter markdown-span? (all-inlines (markdown-parse "_a_ *b*\n" (flags '(underline))))))))

(test "subscripts take ~ from strikethrough, which keeps ~~"
  (check-equal? '(strikethrough strikethrough)
    (map markdown-span-kind
         (filter markdown-span? (all-inlines (markdown-parse "~a~ ~~b~~\n" (flags '(strikethrough)))))))
  (check-equal? '(subscript strikethrough)
    (map markdown-span-kind
         (filter markdown-span?
                 (all-inlines (markdown-parse "~a~ ~~b~~\n" (flags '(strikethrough subscripts))))))))

(test "footnotes take [^x]: from link reference definitions"
  (let ([document "[a][^x]\n\n[^x]: /u\n"])
    (check-equal? '("/u") (map markdown-link-href (links document)))
    (let ([blocks (markdown-parse document (flags '(footnotes)))])
      (check-equal? '() (filter markdown-link? (all-inlines blocks)))
      (check-equal? '("x") (map markdown-footnote-reference-label
                                (filter markdown-footnote-reference? (all-inlines blocks))))
      (check-equal? '("x") (map markdown-footnote-definition-label
                                (filter markdown-footnote-definition? blocks))))))

(test "HTML blocks and HTML spans are turned off apart"
  (let ([document "<div>\nx\n</div>\n\na <b>c</b>\n"])
    (let ([blocks (markdown-parse document (flags '(no-html-blocks)))])
      (check-equal? '(#f #f) (map markdown-html-block? blocks))
      (check-equal? '("<div>" "</div>" "<b>" "</b>")
        (map markdown-html-text (filter markdown-html? (all-inlines blocks)))))
    (let ([blocks (markdown-parse document (flags '(no-html-spans)))])
      (check-equal? '(#t #f) (map markdown-html-block? blocks))
      (check-equal? "<div>\nx\n</div>\n" (markdown-html-block-text (car blocks)))
      (check-equal? '() (filter markdown-html? (all-inlines blocks))))))

(test "hard-soft-breaks makes every soft break hard"
  (check-equal? '(#t #t)
    (map markdown-line-break-hard?
         (filter markdown-line-break?
                 (all-inlines (markdown-parse "a\nb  \nc\n" (flags '(hard-soft-breaks))))))))

(test "a wiki link in a table cell keeps its label"
  (let* ([document "| [[a|b]] | c |\n|---|---|\n"]
         [table (car (markdown-parse document (flags '(tables wiki-links))))]
         [link (caar (markdown-table-header table))])
    (check-equal? 2 (length (markdown-table-header table)))
    (check-equal? "a" (markdown-wiki-link-target link))
    (check-equal? "b" (markdown-inlines-text (markdown-wiki-link-inlines link)))
    (check-equal? '("[[a" "b]]")
      (map markdown-inlines-text (markdown-table-header (car (markdown-parse document (flags '(tables)))))))))

(test "the default is GitHub's tables, task lists, strikethrough and autolinks, without HTML"
  (check-equal?
    '(permissive-url-autolinks permissive-email-autolinks permissive-www-autolinks no-html-blocks
      no-html-spans tables strikethrough tasklists)
    (enum-set->list markdown-default-flags))
  (let ([document "| a |\n|---|\n\n- [x] ~~b~~ www.x.org <i>c</i>\n"])
    (check-equal? (blocks->datum (markdown-parse document))
      (blocks->datum
        (markdown-parse document
          (markdown-flags tables strikethrough tasklists permissive-url-autolinks
            permissive-email-autolinks permissive-www-autolinks no-html-blocks no-html-spans))))))

(define-enumeration fewer-flag (tables footnotes) fewer-flags)

(test "flags are checked"
  (check-raises assertion-violation? (markdown-parse "| a |\n|---|\n" (fewer-flags tables)))
  (check-raises assertion-violation? (markdown-parse "x" '(tables)))
  (check-raises assertion-violation? (markdown-parse "x" 'tables))
  (check-raises assertion-violation? (markdown-parse "x" (file-options no-fail)))
  (check-raises assertion-violation? (markdown-parse 'x markdown-default-flags)))

(test-exit)
