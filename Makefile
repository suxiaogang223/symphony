EMACS ?= emacs

LISP_FILES := symphony-models.el symphony-workflow.el symphony-rpc.el symphony-dashboard.el symphony.el
TEST_LOAD_FLAGS := -l test/symphony-workflow-test.el -l test/symphony-rpc-test.el

.PHONY: build compile test clean

build: compile test

compile:
	$(EMACS) -Q --batch -L . -f batch-byte-compile $(LISP_FILES)

test:
	$(EMACS) -Q --batch -L . -L test -l test/symphony-test-helper.el $(TEST_LOAD_FLAGS) -f ert-run-tests-batch-and-exit

clean:
	rm -f *.elc test/*.elc
