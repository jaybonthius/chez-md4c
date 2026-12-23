;; The binding calls the md4c a program is linked with, and a file's only
;; where there is none.
(import (chezscheme) (md4c) (check))

(define (object-base address)
  (let ([info (make-bytevector 32 0)])
    ((foreign-procedure "dladdr" (uptr u8*) int) address info)
    (bytevector-u64-native-ref info 8)))

(define (in-program? name)
  (= (object-base (foreign-entry name)) (object-base (foreign-entry "(cs)load_shared_object"))))

(test "md4c is the program's own exactly when it is linked with it"
  (check-equal? (equal? (getenv "CHEZ_MD4C_LINKED") "required") (in-program? "chez_md4c_parse"))
  (check (markdown-paragraph? (car (markdown-parse "a")))))

(test-exit)
