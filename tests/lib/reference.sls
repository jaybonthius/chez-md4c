(library (reference)
  (export md2html)
  (import (chezscheme))

  ;; One shell runs every job, since a process started from Scheme for each
  ;; would fork this one. The sanitizer runtimes a sanitized run preloads
  ;; are for this library's C, and a shell built against another C library
  ;; fails to load them.
  (define (md2html name jobs)
    (let* ([program (or (getenv "MD2HTML") (error 'md2html "MD2HTML does not name the program"))]
           [directory (string-append (path-parent program) "/md2html-" name)]
           [file (lambda (i extension) (format "~a/~a.~a" directory i extension))])
      (unless (file-directory? directory) (mkdir directory))
      (call-with-port
        (open-file-output-port (string-append directory "/run.sh") (file-options no-fail)
          (buffer-mode block) (make-transcoder (utf-8-codec) (eol-style none)))
        (lambda (script)
          (do ([jobs jobs (cdr jobs)] [i 0 (+ i 1)]) ((null? jobs))
            (call-with-port (open-file-output-port (file i "md") (file-options no-fail))
              (lambda (port) (put-bytevector port (string->utf8 (caar jobs)))))
            (format script "'~a' ~a < '~a' > '~a' || exit 1\n"
              program (cdar jobs) (file i "md") (file i "html")))))
      (putenv "LD_PRELOAD" "")
      (unless (eqv? (system (string-append "sh '" directory "/run.sh'")) 0)
        (error 'md2html "md2html failed" name))
      (do ([jobs jobs (cdr jobs)] [i 0 (+ i 1)]
           [outputs '()
            (cons (let ([bytes (call-with-port (open-file-input-port (file i "html")) get-bytevector-all)])
                    (if (eof-object? bytes) "" (utf8->string bytes)))
                  outputs)])
          ((null? jobs) (reverse outputs))))))
