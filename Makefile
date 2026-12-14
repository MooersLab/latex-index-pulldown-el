# Makefile for latex-index-pulldown
#
#   make           byte-compile, run the tests and build the manual
#   make test      run the ERT test suite
#   make compile   byte-compile with warnings treated as errors
#   make checkdoc  check the documentation strings
#   make lint      compile and checkdoc together
#   make info      build latex-index-pulldown.info and the dir file
#   make html      build the manual as one HTML page
#   make pdf       build the manual as a PDF (needs TeX)
#   make clean     remove generated files

EMACS    ?= emacs
MAKEINFO ?= makeinfo
INSTALL_INFO ?= install-info
TEXI2PDF ?= texi2pdf

PKG   = latex-index-pulldown
EL    = $(PKG).el
TESTS = test/$(PKG)-test.el
BATCH = $(EMACS) -Q --batch -L . -L test

.PHONY: all test compile checkdoc lint info html pdf clean

all: compile test info

test:
	$(BATCH) -l $(TESTS) -f ert-run-tests-batch-and-exit

compile:
	$(BATCH) --eval '(setq byte-compile-error-on-warn t)' \
	         -f batch-byte-compile $(EL)

checkdoc:
	$(BATCH) --eval '(progn (require (quote checkdoc)) (setq checkdoc-diagnostic-buffer "*warn*") (checkdoc-file "$(EL)"))'

lint: compile checkdoc

info: $(PKG).info dir

$(PKG).info: $(PKG).texi
	$(MAKEINFO) --no-split $< -o $@

dir: $(PKG).info
	$(INSTALL_INFO) --dir-file=dir $<

html: $(PKG).texi
	$(MAKEINFO) --html --no-split $< -o $(PKG).html

pdf: $(PKG).texi
	$(TEXI2PDF) --clean $<

clean:
	rm -f *.elc $(PKG).info dir $(PKG).html $(PKG).pdf
