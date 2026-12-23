# chez-md4c

Markdown for threaded Chez Scheme 10.4.1: md4c parses CommonMark, with the extensions the caller chooses, into records with source offsets.

```sh
git submodule update --init vendor/md4c
make SCHEME=/path/to/chez-10.4.1/scheme build
make SCHEME=/path/to/chez-10.4.1/scheme test
make SCHEME=/path/to/chez-10.4.1/scheme sanitize
make SCHEME=/path/to/chez-10.4.1/scheme bench
```

It builds and runs on Linux and on macOS 11 or later, with a C compiler as `cc` (on macOS, Xcode's command-line tools). `make sanitize` preloads the sanitizer runtimes with `LD_PRELOAD`, which macOS ignores, so it runs on Linux only.

`make static` builds `build/static/libchez-md4c.a`, for a program that links this library's C; `CC`, `AR` and `CFLAGS` choose the compiler. The program must keep its names where `dlsym` finds them: `-rdynamic` and `--whole-archive` on Linux, `-force_load` on macOS, and no `strip` that removes them. `make test-static` links such a Chez and runs the tests on it.

md4c (MIT) is the submodule `vendor/md4c`, unmodified, pinned to `f9e5eb232b95b737373ae706648cb75bd259ed1a`.
