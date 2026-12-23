SCHEME ?= scheme
CC ?= cc
CAP ?=
OBJ ?= build/obj
LIBDIRS := src::$(OBJ)/src:tests/lib::$(OBJ)/tests/lib
RUN := $(SCHEME) --libdirs $(LIBDIRS) --program
TEST_ENV ?=
TESTS := $(sort $(wildcard tests/*-test.sps))

MD4C := vendor/md4c/src
SHARED_OBJECT := $(OBJ)/src/md4c/libchez-md4c.so
C_SOURCES := src/md4c/events.c $(MD4C)/md4c.c $(MD4C)/entity.c
CFLAGS ?= -O2
# The shared object keeps the name .so on macOS too, which dlopen takes, so
# the loader and a build line naming the file are the same on every system.
# The deployment target makes a call newer than the README's floor fail the
# build rather than the load.
ifeq ($(shell uname -s),Darwin)
SHARED := -dynamiclib -mmacosx-version-min=11.0 -Werror=unguarded-availability
else
SHARED := -fPIC -shared
endif
# Hidden symbols keep md4c's own md_parse bound inside the shared object,
# whatever other md4c the process loads.
SHARED_CFLAGS := -std=gnu99 $(SHARED) -fvisibility=hidden -Wall -I$(MD4C)
SANITIZE_CFLAGS := -O1 -g -fno-omit-frame-pointer -fsanitize=address,undefined \
  -fno-sanitize-recover=all
# Chez itself is not built with the sanitizers, so their runtimes are
# preloaded; Chez frees its heap only at exit, so leaks are not reported.
SANITIZE_ENV := ASAN_OPTIONS=detect_leaks=0 \
  LD_PRELOAD=$(shell $(CC) -print-file-name=libasan.so):$(shell $(CC) -print-file-name=libubsan.so)

# md4c's CMake build gives md2html its version, which only --version
# prints. CFLAGS are left out, since the sanitizers are for this library's
# C, not the reference's.
MD2HTML := $(OBJ)/tests/md2html
MD2HTML_SOURCES := vendor/md4c/md2html/md2html.c vendor/md4c/md2html/cmdline.c \
  $(MD4C)/md4c.c $(MD4C)/md4c-html.c $(MD4C)/entity.c

.PHONY: build test sanitize static test-static bench clean $(TESTS:%=run/%)

# Phony so that Chez, which tracks what each object was built against,
# decides what is stale.
build: $(SHARED_OBJECT)
	$(CAP) $(SCHEME) -q --script build.ss $(OBJ)

$(SHARED_OBJECT): $(C_SOURCES) $(MD4C)/md4c.h $(MD4C)/entity.h
	@mkdir -p $(@D)
	$(CAP) $(CC) $(CFLAGS) $(SHARED_CFLAGS) -o $@ $(C_SOURCES)

$(MD2HTML): $(MD2HTML_SOURCES) $(MD4C)/md4c.h $(MD4C)/md4c-html.h
	@mkdir -p $(@D)
	$(CAP) $(CC) -O2 -I$(MD4C) -DMD_VERSION_MAJOR=0 -DMD_VERSION_MINOR=0 -DMD_VERSION_RELEASE=0 \
	  -o $@ $(MD2HTML_SOURCES)

# One process per test file, so a crash or leaked global state stays inside
# its file.
test: $(TESTS:%=run/%)

$(TESTS:%=run/%): run/%: build $(MD2HTML)
	@$(CAP) env MD2HTML=$(MD2HTML) $(TEST_ENV) $(RUN) ./$(OBJ)/$(*:.sps=.so)

# A build of its own, so that the ordinary one is never left sanitized.
sanitize:
	@$(MAKE) --no-print-directory test OBJ=build/sanitize CFLAGS="$(SANITIZE_CFLAGS)" \
	  TEST_ENV="$(SANITIZE_ENV)"

# The shared object's C for a program that links it. CC, AR and CFLAGS name
# another system's compiler.
STATIC := build/static
STATIC_LIBRARY := $(STATIC)/libchez-md4c.a

static:
	@rm -rf $(STATIC) && mkdir -p $(STATIC)
	for source in $(C_SOURCES); do \
	  $(CC) $(CFLAGS) -std=gnu99 -fPIC -fvisibility=hidden -Wall -I$(MD4C) \
	    -c -o $(STATIC)/$$(basename $$source .c).o $$source || exit 1; done
	$(AR) rcs $(STATIC_LIBRARY) $(STATIC)/*.o

# A Chez with the archive inside, from the kernel that make install puts
# beside Chez's boot files. The linker drops an archive's unused members and
# hides a program's names from dlsym unless told otherwise.
SCHEME_FOLDER = $(dir $(shell command -v $(SCHEME)))
CHEZ_FOLDER = $(patsubst %/,%,$(dir $(firstword $(wildcard $(SCHEME_FOLDER)main.o $(SCHEME_FOLDER)../lib/csv*/*/main.o))))
ifeq ($(shell uname -s),Darwin)
LINK_WHOLE = -Wl,-force_load,$(1) -liconv -lncurses -lm
else
LINK_WHOLE = -rdynamic -Wl,--whole-archive $(1) -Wl,--no-whole-archive -ltinfo -lm
endif

$(STATIC)/scheme: static
	$(CC) -o $@ $(CHEZ_FOLDER)/main.o $(CHEZ_FOLDER)/libkernel.a $(CHEZ_FOLDER)/liblz4.a $(CHEZ_FOLDER)/libz.a \
	  $(call LINK_WHOLE,$(STATIC_LIBRARY))
	ln -sf $(CHEZ_FOLDER)/petite.boot $(CHEZ_FOLDER)/scheme.boot $(STATIC)

test-static: build $(STATIC)/scheme
	@$(MAKE) --no-print-directory test SCHEME='$(CURDIR)/$(STATIC)/scheme' \
	  TEST_ENV=CHEZ_MD4C_LINKED=required

bench: build
	$(CAP) $(RUN) ./$(OBJ)/bench/bench.so

clean:
	rm -rf build
