# Convenience wrappers for Stack, ormolu, HLint and the small Node.js check;
# the Makefile exists so that `make check` names the exact set of gates that
# should pass before a commit.

HS_FILES := $(shell find src app test study -name '*.hs')

.PHONY: build repl install test test-fast test-slow fmt fmt-check lint study-js-check check examples clean

build:
	stack build

# REPL with the library loaded. Picks up ./.ghci, which quiets the
# compiled-code warning set that is unhelpful at a prompt.
repl:
	stack ghci senbazuru:lib

# Put the senbazuru executable on your PATH (~/.local/bin by default), so it
# can be run without the `stack run --` dance.
install:
	stack install

# Every example, the slow ones included: what CI's two test jobs run between
# them.
test:
	stack test

# The two halves CI runs as separate jobs, with CI's own arguments. A group
# named "slow" holds the examples too slow for the job every push waits on
# (test/Test/Slow.hs); test-fast leaves those out and test-slow runs only them.
test-fast:
	stack test --test-arguments="--skip /slow/ --fail-on=empty --jobs=4 --print-slow-items=20 +RTS -N4 -RTS"

test-slow:
	stack test --test-arguments="--match /slow/ --fail-on=empty --jobs=4 --print-slow-items=20 +RTS -N4 -RTS"

# Rewrite sources in place. Formatting is not up for debate; run this.
fmt:
	ormolu --mode inplace $(HS_FILES)

fmt-check:
	ormolu --mode check $(HS_FILES)

lint:
	hlint src app test study

# Fast browser-data checks for illustration masks, paper lighting and the
# paper screen's reading on a page (Node.js).
study-js-check:
	node study/fold-material/check-illustration-metrics.mjs
	node study/fold-material/check-paper-lighting.mjs
	node study/fold-material/check-paper-screen.mjs

# What CI runs: its four jobs between them. `test` is one run of every example
# where CI splits them in two, so nothing CI checks is left out here.
check: fmt-check lint study-js-check test

# Re-render every example into build/, for eyeballing changes to the renderer.
examples: build
	mkdir -p build
	@for f in examples/*.fold; do \
		name=$$(basename $$f .fold); \
		stack exec -- senbazuru render $$f -o build/$$name.svg && echo "build/$$name.svg"; \
	done

clean:
	stack clean
	rm -rf build
