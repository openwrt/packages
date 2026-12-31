# Unit tests for cfmon. Run with: make -C tests
#
# The test compiles cfmon.c directly (with main renamed), so it needs
# no OpenWrt SDK - any Linux box with gcc works.

CC     ?= gcc
CFLAGS ?= -O2 -Wall -Wextra -Werror

TESTS := test_nonroutable

all: $(TESTS)

test_nonroutable: test_nonroutable.c ../cfmon.c
	$(CC) $(CFLAGS) -o $@ $<

test: all
	@rc=0; for t in $(TESTS); do ./$$t || rc=1; done; exit $$rc

clean:
	rm -f $(TESTS)

.PHONY: all test clean
