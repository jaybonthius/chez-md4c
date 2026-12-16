(import (chezscheme) (md4c) (check) (support))

(test "text offsets are characters, also past multi-byte UTF-8"
  (let ([document "é 日本 😀 *ü* `ß` [ñ](https://x.org)\n\n- ö\n\n| α | β |\n|---|---|\n| γ | δ |\n"])
    (for-each (lambda (t) (check-equal? (markdown-text-string t) (source document t)))
              (texts document))
    (check-equal? '("é 日本 😀 " "ü" " " "ß" " " "ñ" "ö" "α" "β" "γ" "δ")
      (map markdown-text-string (texts document)))))

(test "an entity's run covers the entity"
  (let* ([document "a &amp; b"] [runs (texts document)])
    (check-equal? '("a " "&" " b") (map markdown-text-string runs))
    (check-equal? "&amp;" (source document (cadr runs)))))

(test "text md4c made up has no offsets"
  (let ([inlines (markdown-paragraph-inlines (car (markdown-parse (string #\a #\nul #\b #\newline #\c))))])
    (check-equal? '((0 1) (#f #f) (2 3) (3 4) (4 5))
      (map (lambda (i) (list (markdown-inline-start i) (markdown-inline-end i))) inlines))))

(test "spans and links cover their delimiters"
  (let ([document "x **b** *e* _u_ ~~s~~ ~t~ ``c`d`` ` p ` [l](https://x.org \"t\") <https://y.org> https://z.org ![i](https://i.org) é**ü** ***n*** [r][ref] [s]\n\n[ref]: https://r.org\n[s]: https://s.org\n"])
    (check-equal?
      '("**b**" "*e*" "_u_" "~~s~~" "~t~" "``c`d``" "` p `" "[l](https://x.org \"t\")"
        "<https://y.org>" "https://z.org" "![i](https://i.org)" "**ü**" "***n***" "**n**" "[r][ref]" "[s]")
      (map (lambda (i) (source document i))
           (filter (lambda (i) (not (markdown-text? i))) (all-inlines (markdown-parse document)))))))

(test "a link's destination and title end where md4c's do"
  (for-each
    (lambda (document link-source)
      (check-equal? (list document link-source)
        (list document (source document (car (links document))))))
    '("[a](https://x.org/(p) \"t (u\") z"
      "[a](<https://x.org/a)b> 't\\'') z"
      "[a](  https://x.org\n  (t)  ) z"
      "> [a](\n> https://x.org\n> \"t\") z"
      "[a] (b)\n\n[a]: https://x.org"
      "[a](b c) z\n\n[a]: https://x.org"
      "**[a](https://x.org)** z")
    '("[a](https://x.org/(p) \"t (u\")"
      "[a](<https://x.org/a)b> 't\\'')"
      "[a](  https://x.org\n  (t)  )"
      "[a](\n> https://x.org\n> \"t\")"
      "[a]"
      "[a]"
      "[a](https://x.org)")))

(test "an escape at the start of a span, link or image is inside it"
  (for-each
    (lambda (document)
      (check-equal? document
        (source document (car (filter (lambda (i) (not (markdown-text? i)))
                                      (all-inlines (markdown-parse document)))))))
    '("*\\*a*" "[\\*a](https://x.org)" "![\\*](https://x.org)" "[\\[1\\]](https://x.org)"))
  (let ([document "# \\*a\n---\n"])
    (check-equal? '("# \\*a" "---") (map (lambda (b) (source document b)) (markdown-parse document)))))

(define every-flag (enum-set-universe markdown-default-flags))

(define (with . flags) ((enum-set-constructor every-flag) flags))

(define (sources document blocks)
  (map (lambda (x) (and (markdown-inline-start x) (source document x)))
       (filter (lambda (i) (not (markdown-text? i))) (all-inlines blocks))))

(test "each extension's span or link covers its delimiters"
  (let ([document "x [[t]] [[t|l *b*]] [[a|]] [[a&amp;b|l]] [[a\\]b]] $m$ $$d$$ ==h== ++i++ ^p^ ~b~ ||s|| _u_ $a\nb$ $$\nx\n$$\n"])
    (check-equal?
      '("[[t]]" "[[t|l *b*]]" "*b*" "[[a|]]" "[[a&amp;b|l]]" "[[a\\]b]]" "$m$" "$$d$$" "==h==" "++i++"
        "^p^" "~b~" "||s||" "_u_" "$a\nb$" "$$\nx\n$$")
      (sources document
        (markdown-parse document
          (with 'wiki-links 'latex-math 'highlight 'insert 'superscripts 'subscripts 'spoilers
                'underline))))))

(test "an HTML tag is md4c's text, from its < to its >"
  (for-each
    (lambda (document tags texts)
      (let ([html (filter markdown-html? (all-inlines (markdown-parse document (with))))])
        (check-equal? (list document tags) (list document (map (lambda (h) (source document h)) html)))
        (check-equal? (list document texts) (list document (map markdown-html-text html)))))
    '("<b><i>x</i></b> <!-- c --> <?p?>" "a <a\n  href>z" "> <a\n> href>\n")
    '(("<b>" "<i>" "</i>" "</b>" "<!-- c -->" "<?p?>") ("<a\n  href>") ("<a\n> href>"))
    '(("<b>" "<i>" "</i>" "</b>" "<!-- c -->" "<?p?>") ("<a\nhref>") ("<a\nhref>"))))

(test "an HTML block runs to its last line, also past blank lines md4c keeps in it"
  (let ([document "<!--\na\n\nb\n-->\n\n<div>\nx\n\n</div>\n"])
    (check-equal? '("<!--\na\n\nb\n-->" "<div>\nx" "</div>")
      (map (lambda (b) (source document b)) (markdown-parse document (with))))))

(test "footnote references and definitions cover their labels"
  (let* ([document "x[^1] y[^1]\n\n[^1]: n *e*\n\n> q[^2]\n>\n> [^2]: m\n\nz[^a\\b] [^a&amp;b]\n\n[^a\\b]: c\n[^a&amp;b]: d\n"]
         [blocks (markdown-parse document (with 'footnotes))])
    (check-equal? '("[^1]" "[^1]" "[^2]" #f #f)
      (map (lambda (r) (and (markdown-inline-start r) (source document r)))
           (filter markdown-footnote-reference? (all-inlines blocks))))
    (check-equal? '("[^1]: n *e*" "[^2]: m" #f #f)
      (map (lambda (d) (and (markdown-footnote-definition-start d) (source document d)))
           (filter markdown-footnote-definition? blocks)))))

(test "a link before footnotes ends where its own source does"
  (for-each
    (lambda (document link-sources)
      (check-equal? (list document link-sources)
        (list document
              (map (lambda (l) (source document l))
                   (filter (lambda (i) (or (markdown-link? i) (markdown-image? i) (markdown-footnote-reference? i)))
                           (all-inlines (markdown-parse document (with 'footnotes))))))))
    '("[^1]: n\n\nx[^1] [a](/u) ![b](/i)\n"
      "x[^1]\n\n[^1]: n [c](/v)\n\nsee [a](/u) ![b](/i)\n"
      "[a][^1] ![b][^1]\n\n[a]: /u\n[b]: /i\n[^1]: n\n"
      "x[^2] y[^1]\n\n[^1]: [a]\n\n[^2]: [b]\n\n[a]: /u\n[b]: /v\n")
    '(("[^1]" "[a](/u)" "![b](/i)")
      ("[^1]" "[a](/u)" "![b](/i)" "[c](/v)")
      ("[^1]" "[^1]")
      ("[^2]" "[^1]" "[b]" "[a]"))))

(test "an admonition starts at its tag, and its blocks after it"
  (for-each
    (lambda (document sources)
      (check-equal? (list document sources)
        (list document
              (map (lambda (b) (source document b)) (all-blocks (markdown-parse document (with 'admonitions)))))))
    '("> [!NOTE]\n\nx\n"
      "> [!NOTE]\n>\n>\n> p\n"
      "> [!NOTE]\n> > [!TIP]\n> > x\n"
      "> [!NOTE]\nlazy\n"
      "- > [!NOTE]\n  > ---\n")
    '(("> [!NOTE]" "x")
      ("> [!NOTE]\n>\n>\n> p" "> p")
      ("> [!NOTE]\n> > [!TIP]\n> > x" "> > [!TIP]\n> > x" "> > x")
      ("> [!NOTE]" "lazy")
      ("- > [!NOTE]\n  > ---" "- > [!NOTE]\n  > ---" "- > [!NOTE]\n  > ---" "  > ---"))))

(test "a task box starts at its ["
  (let* ([document "日本\n\n- [X] é a\n  - [ ]   deep\n- [ ]\n- c\n\n> 1. [x] q\n\n- [ ]\n  1. [X] n\n"]
         [items (filter markdown-item? (all-blocks (markdown-parse document)))])
    (check-equal? '(6 18 31 #f 45 54 63) (map markdown-item-task-start items))
    (check-equal? '("[X]" "[ ]" "[ ]" "[x]" "[ ]" "[X]")
      (map (lambda (i) (substring document (markdown-item-task-start i) (+ 3 (markdown-item-task-start i))))
           (filter markdown-item-task? items)))
    (check-equal? (make-list 7 #f)
      (map markdown-item-task-start (filter markdown-item? (all-blocks (markdown-parse document (with))))))))

(test "a line break covers the spaces, backslash and line ending md4c dropped"
  (for-each
    (lambda (document breaks)
      (check-equal? (list document breaks)
        (list document
              (map (lambda (i) (and (markdown-inline-start i) (list (markdown-line-break-hard? i) (source document i))))
                   (filter markdown-line-break? (all-inlines (markdown-parse document (with 'footnotes))))))))
    '("a  \nb" "a\\\nb" "a \nb" "a\t\nb" "a\r\nb" "a  \r\nb" "a\rb" "> a\n> b" "> a  \n> b" "a\n   b"
      "a\\\\\\\nb" "a\\\\\nb" "a *b*  \nc" "`a`\nb" "a [l](u)\nb" "x[^1]\ny\n\n[^1]: n"
      "[a\nb](u)" "[\nb](u)" "[a\n](u)" "x ![](a)\ny" "![](a)\n![](b)")
    '(((#t "  \n")) ((#t "\\\n")) ((#f " \n")) ((#f "\t\n")) ((#f "\r\n")) ((#t "  \r\n")) ((#f "\r"))
      ((#f "\n")) ((#t "  \n")) ((#f "\n"))
      ((#t "\\\n")) ((#f "\n")) ((#t "  \n")) ((#f "\n")) ((#f "\n")) ((#f "\n"))
      ((#f "\n")) ((#f "\n")) ((#f "\n")) ((#f "\n")) (#f)))
  (let ([document "a  \nb\\\nc \nd"])
    (check-equal? '((1 4) (5 7) (8 10))
      (map (lambda (i) (list (markdown-inline-start i) (markdown-inline-end i)))
           (filter markdown-line-break? (all-inlines (markdown-parse document)))))))

(test "a soft break made hard keeps its place"
  (let ([document "a\nb  \nc\n"])
    (check-equal? '((#t "\n") (#t "  \n"))
      (map (lambda (i) (list (markdown-line-break-hard? i) (source document i)))
           (filter markdown-line-break? (all-inlines (markdown-parse document (with 'hard-soft-breaks))))))))

(test "an item starts on its marker's line, also when nothing follows the marker there"
  (for-each
    (lambda (document sources)
      (check-equal? (list document sources)
        (list document
              (map (lambda (b) (source document b))
                   (filter markdown-item? (all-blocks (markdown-parse document)))))))
    '("- [ ] one\n- [x] *two*\n- [ ]\n  1. [X] n\n"
      "- a\n-\n  foo\n"
      "-\n  - a\n"
      "- -\n    - a\n"
      "-\n  -\n    - a\n"
      "-\n  > - a\n"
      "-\n      - x\n"
      "> -\n>   foo\n"
      "x\n\n1.\n   b\n2. c\n"
      "-\n  ```\n  x\n  ```\n- b\n"
      "- [ ]\n  # h\n")
    '(("- [ ] one" "- [x] *two*" "- [ ]\n  1. [X] n" "  1. [X] n")
      ("- a" "-\n  foo")
      ("-\n  - a" "  - a")
      ("- -\n    - a" "- -\n    - a" "    - a")
      ("-\n  -\n    - a" "  -\n    - a" "    - a")
      ("-\n  > - a" "  > - a")
      ("-\n      - x")
      ("> -\n>   foo")
      ("1.\n   b" "2. c")
      ("-\n  ```\n  x\n  ```" "- b")
      ("- [ ]\n  # h"))))

(test "a span or link leaves a delimiter character to the text before it"
  (for-each
    (lambda (document expected)
      (check-equal? (list document expected)
        (list document
              (map (lambda (i) (source document i))
                   (filter (lambda (i) (not (markdown-text? i)))
                           (all-inlines (markdown-parse document (with 'wiki-links 'strikethrough
                                                                       'permissive-url-autolinks))))))))
    '("x [https://x.org" "\\``a`" "\\````a```" "\\~~a~" "[[a|b\n  ]]")
    '(("https://x.org") ("`a`") ("```a```") ("~a~") ("[[a|b\n  ]]" "\n"))))

(test "a code span, equation or spoiler covers delimiters on the lines around its contents"
  (for-each
    (lambda (document expected)
      (check-equal? (list document expected)
        (list document
              (map (lambda (i) (source document i))
                   (filter (lambda (i) (not (markdown-text? i)))
                           (all-inlines (markdown-parse document (with 'spoilers 'latex-math))))))))
    '("`\nfoo`" "`foo\n`" "``\nfoo\n``" "> `\n> foo`" "`` `a` ``" "` a `" "$\nx$" "||a\n ||")
    '(("`\nfoo`") ("`foo\n`") ("``\nfoo\n``") ("`\n> foo`") ("`` `a` ``") ("` a `") ("$\nx$") ("||a\n ||" "\n"))))

(test "footnote offsets stay in characters when md4c jumps a kilobyte back and forth"
  (define (joined n f) (apply string-append (map f (iota n))))
  (let* ([n 300]
         [document (string-append
                     (joined n (lambda (i) (format "[^a~a]: é ~a 😀\n\n" i i)))
                     (joined n (lambda (i) (format "日本[^a~a] é[^b~a] " i i)))
                     "\n\n" (joined 400 (lambda (i) "é日😀 ")) "\n\n"
                     (joined n (lambda (i) (format "[^b~a]: 日 ~a é\n\n" i i))))]
         [blocks (markdown-parse document (with 'footnotes))]
         [definitions (filter markdown-footnote-definition? blocks)]
         [references (filter markdown-footnote-reference? (all-inlines blocks))])
    (check (> (bytevector-length (string->utf8 document)) (* 4 1024)))
    (check-equal? (* 2 n) (length definitions))
    (check-equal? (* 2 n) (length references))
    (for-each
      (lambda (d)
        (check-equal? (string-append "[^" (markdown-footnote-definition-label d) "]:")
          (let ([source (source document d)])
            (substring source 0 (+ 4 (string-length (markdown-footnote-definition-label d)))))))
      definitions)
    (for-each
      (lambda (r)
        (check-equal? (string-append "[^" (markdown-footnote-reference-label r) "]") (source document r)))
      references)
    (for-each
      (lambda (t) (check-equal? (markdown-text-string t) (source document t)))
      (filter markdown-text? (all-inlines definitions)))))

(test "a block ends after white space md4c keeps as text"
  (for-each
    (lambda (document)
      (check-equal? (list document) (map (lambda (b) (source document b)) (markdown-parse document))))
    '("a\xa0;" "> a\x3000;" "a\f" "a\v" "- a\x2028;")))

(test "an emphasis around a link covers the link"
  (let ([document "**[a](javascript:x)** z"])
    (check-equal? '("**[a](javascript:x)**")
      (map (lambda (i) (source document i)) (filter markdown-span? (all-inlines (markdown-parse document)))))))

(test "blocks run from their first line to the next block, without trailing space"
  (let* ([document "# Hé\n\npara\ngraph\n\n```js\nx\n```\n---\n- a\n- b\n\n  more\n\n> q\n> r\n\n    indented\n\n| a |\n|---|\n| 1 |\n\n- \n\n***\n"]
         [blocks (markdown-parse document)])
    (check-equal?
      '("# Hé" "para\ngraph" "```js\nx\n```" "---" "- a\n- b\n\n  more" "> q\n> r" "    indented"
        "| a |\n|---|\n| 1 |" "-" "***")
      (map (lambda (b) (source document b)) blocks))
    (check-equal? '("- a" "- b\n\n  more")
      (map (lambda (b) (source document b)) (markdown-list-items (list-ref blocks 4))))))

(test "empty blocks start after the block before them"
  (for-each
    (lambda (document sources)
      (check-equal? (list document sources)
        (list document (map (lambda (b) (source document b)) (markdown-parse document)))))
    '("```\n```\n***\n\n```\nx\n\n```\n- \n-\n> \n"
      "Foo\n---\n***\n\nBar\nbaz\n===\n- \n"
      "> a\n>\n> ---\n>\n> > \n\n---\n"
      "- a\n-\n\n  -\n***\n"
      "| a |\n|---|\n| |\n| |\n***\n"
      "| |\n|-|\n| |\n***\n"
      "```\n\n\nx\n```\n***\n"
      "# \n#\n***\n"
      ">\n\n>\n(")
    '(("```\n```" "***" "```\nx\n\n```" "- \n-" ">")
      ("Foo\n---" "***" "Bar\nbaz\n===" "-")
      ("> a\n>\n> ---\n>\n> >" "---")
      ("- a\n-\n\n  -" "***")
      ("| a |\n|---|\n| |\n| |" "***")
      ("| |\n|-|\n| |" "***")
      ("```\n\n\nx\n```" "***")
      ("#" "#" "***")
      (">" ">" "(")))
  (let* ([document "> a\n>\n> ---\n>\n> > \n"]
         [inner (markdown-quote-blocks (car (markdown-parse document)))])
    (check-equal? '("> a" "> ---" "> >") (map (lambda (b) (source document b)) inner))))

(test "a lazy line that looks blank inside a quote stays in its paragraph"
  (let* ([document ">g\n    >"]
         [paragraph (car (markdown-quote-blocks (car (markdown-parse document))))])
    (check-equal? ">g\n    >" (source document paragraph))
    (check-equal? "g >" (markdown-inlines-text (markdown-paragraph-inlines paragraph)))))

(test "nested blocks lie inside their containers"
  (let* ([document "> - a\n>   > b\n>\n>   c\n> - ```\n>   d\n>   ```\n\n1. x\n   1. y\n      - z\n"]
         [blocks (markdown-parse document)])
    (let walk ([blocks blocks] [start 0] [end (string-length document)])
      (for-each
        (lambda (b)
          (check (<= start (markdown-block-start b) (markdown-block-end b) end))
          (walk (cond
                  [(markdown-quote? b) (markdown-quote-blocks b)]
                  [(markdown-list? b) (markdown-list-items b)]
                  [(markdown-item? b) (markdown-item-blocks b)]
                  [else '()])
                (markdown-block-start b) (markdown-block-end b)))
        blocks))))

(test "a document being typed or streamed parses at every length"
  (let ([document "# Title\n\nSome **bold** and `code` with [a link](https://x.org \"t\").\n\n```scheme\n(define x 1)\n```\n\n| a | b |\n|---|---|\n| 1 | 2 |\n\n> - [x] é *ü* ![i](https://i.org)\n"])
    (let loop ([n 0])
      (when (<= n (string-length document))
        (let* ([prefix (substring document 0 n)] [blocks (markdown-parse prefix)])
          (for-each
            (lambda (b) (check (<= 0 (markdown-block-start b) (markdown-block-end b) n)))
            (all-blocks blocks))
          (for-each
            (lambda (i)
              (when (markdown-inline-start i)
                (check (<= 0 (markdown-inline-start i) (markdown-inline-end i) n))))
            (all-inlines blocks)))
        (loop (+ n 1))))))

(test-exit)
