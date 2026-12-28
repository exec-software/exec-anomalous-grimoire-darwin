# GNU binutils on x86-64 Linux. The caller and archive link separately.
NILCOMPILER ?= nilcompiler
NILASSEMBLER ?= nilassembler
OUT ?= target
export_name := anomalous_darwin_system__exec_anomalous_darwin_write_result

.PHONY: all library check
all: library
	$(AS) --64 -o "$(OUT)/caller.o" caller.S
	$(LD) --orphan-handling=error --no-undefined -static --build-id=none -nostdlib \
	    -z max-page-size=0x1000 -T fixture.ld -o "$(OUT)/fixture.elf" \
	    "$(OUT)/caller.o" "$(OUT)/libanomalous_darwin.a"
	objcopy -O binary --only-section=.text "$(OUT)/fixture.elf" "$(OUT)/payload.bin"

# Recompile for each invocation, including when the selected SDK changes.
library:
	mkdir -p "$(OUT)"
	"$(NILCOMPILER)" --unmanaged --no-stdlib --no-bundle -o "$(OUT)/reply.nil" reply.ny
	"$(NILASSEMBLER)" --unmanaged --freestanding --no-red-zone --code-model large \
	    --export "$(export_name)" -o "$(OUT)/reply.o" "$(OUT)/reply.nil"
	$(AS) --64 -o "$(OUT)/x86_64.o" x86_64.S
	$(RM) "$(OUT)/libanomalous_darwin.a"
	$(AR) rcsD "$(OUT)/libanomalous_darwin.a" "$(OUT)/x86_64.o" "$(OUT)/reply.o"

check: all
	$(LD) -r --whole-archive "$(OUT)/libanomalous_darwin.a" --no-whole-archive -o "$(OUT)/members.o"
	test "$$(nm -g --defined-only -P "$(OUT)/members.o" | cut -d' ' -f1 | LC_ALL=C sort | paste -sd,)" = "___error,__exit,_write,$(export_name)"
	test "$$(nm -u -P "$(OUT)/members.o" | cut -d' ' -f1)" = "exec_anomalous_darwin_errno_slot"
	test "$$(nm -u -P "$(OUT)/caller.o" | cut -d' ' -f1 | LC_ALL=C sort | paste -sd,)" = "___error,__exit,_write"
	test "$$(nm -g --defined-only -P "$(OUT)/reply.o" | cut -d' ' -f1)" = "$(export_name)"
	test -z "$$(nm -u "$(OUT)/fixture.elf")"
	test "$$(wc -c < "$(OUT)/payload.bin")" -eq 408
	printf '%s  %s\n' 30682c437f0df18f7d120d3206ef4ebf8a838bf319e2b33c677f1847c316b33b "$(OUT)/payload.bin" | sha256sum -c -
	$(AS) --64 -o "$(OUT)/test_reply.o" test_reply.S
	$(LD) -static -nostdlib -Ttext=0x100000000 -o "$(OUT)/test_reply" "$(OUT)/test_reply.o" "$(OUT)/reply.o"
	"$(OUT)/test_reply"
