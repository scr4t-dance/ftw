# copyright (c) 2024, Guillaume Bury

SHELL := /bin/bash

FLAGS=
BINDIR=_build/install/default/bin

# Aliases
all: build

####################
# Main Build rules #
####################

clean:
	dune clean

conf-opam:
	test -d "_opam" || opam switch create . --empty
	opam install . --deps-only --with-test --with-doc

conf: conf-opam

build:
	dune build $(FLAGS)

######################
# Tests, Docs & misc #
######################

jj: build
	dune exec -- ftw -vv --db=tests/jj.sqlite --user-db=tests/jj-users.sqlite

run: build
	dune exec -- ftw -vv --db=tests/acorn-test.sqlite --user-db=tests/acorn-users.sqlite

demo: build
	dune exec -- ftw -vv --db=tests/demo.sqlite --user-db=tests/demo-users.sqlite

reset: build
	cp tests/acorn-test.sqlite tests/jj.sqlite
	cp tests/acorn-users.sqlite tests/jj-users.sqlite

backup:
	cp tests/jj.sqlite tests/backup.sqlite
	cp tests/jj-users.sqlite tests/backup-users.sqlite

test: build
	@dune runtest \
		|| (echo -e "\n\e[01;31m!!! TESTS FAILED !!!\e[0m\n-> run 'make promote' to update the tests result files\nRun 'make openapi' if tests fail"; \
		    exit 1 )

promote:
	dune promote

################
# Helper Rules #
################

top:
	dune utop

.PHONY: all clean conf-opam conf build run tests promote top
