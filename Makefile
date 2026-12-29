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

# The C client and its header are public Dimension kit inputs. Only the
# opt-in Mach-O targets require the additional assembler and LLVM tools.
LLVM_BIN ?= /usr/lib/llvm-18/bin
darwin_target := x86_64-apple-macos11
kit_code := $(ANOMALOUS_DARWIN_DIMENSION)/code
clang_darwin = "$(LLVM_BIN)/clang" --target=$(darwin_target)
check_digest = printf '%s  %s\n' '$(1)' "$(2)" | sha256sum -c -

.PHONY: macho-objects macho-library c-objects c-link check-c
macho-objects:
	mkdir -p "$(OUT)"
	"$(NILCOMPILER)" --unmanaged --no-stdlib --no-bundle -o "$(OUT)/reply.nil" reply.ny
	"$(NILASSEMBLER)" --unmanaged --freestanding --no-red-zone --code-model large \
	    --target $(darwin_target) --export "$(export_name)" -o "$(OUT)/reply.o" "$(OUT)/reply.nil"
	$(clang_darwin) -Wa,-defsym,darwin_macho=1 -c x86_64.S -o "$(OUT)/bindings.o"

macho-library: macho-objects
	$(RM) "$(OUT)/libanomalous_darwin_macho.a"
	"$(LLVM_BIN)/llvm-ar" rcsD "$(OUT)/libanomalous_darwin_macho.a" "$(OUT)/bindings.o" "$(OUT)/reply.o"

c-objects: macho-objects
	@test -n "$(ANOMALOUS_DARWIN_DIMENSION)" || { echo "Set ANOMALOUS_DARWIN_DIMENSION to the Dimension kit root" >&2; exit 1; }
	$(call check_digest,4eef41a9c406656da71d504a502eacfb6cb3f69f46bc07bfb9aec1bf638830fa,$(kit_code)/interop/darwin/open.h)
	$(call check_digest,0ce5243dcd80984508270b4191955f27c6796a11412c946c006ec93770f3bc17,$(kit_code)/tests/darwin.c)
	$(clang_darwin) -ffreestanding -nostdinc -I"$(kit_code)" -fno-stack-protector \
	    -fno-unwind-tables -fno-asynchronous-unwind-tables -mno-red-zone -Os \
	    -fno-omit-frame-pointer -std=c11 -Wall -Wextra -Werror -c "$(kit_code)/tests/darwin.c" -o "$(OUT)/consumer.o"
	$(call check_digest,ce7dd9a0fd4841c23f4f9c88e92a5a0169fa64450cb576f0894ff7accf66351f,$(OUT)/consumer.o)
	$(clang_darwin) -c c_start.S -o "$(OUT)/start.o"

c-link: c-objects macho-library
	"$(LLVM_BIN)/ld64.lld" -arch x86_64 -platform_version macos 11.0 11.0 \
	    -e _exec_anomalous_darwin_start -no_pie -no_uuid -no_function_starts \
	    -no_data_in_code_info -no_adhoc_codesign -no_exported_symbols -fatal_warnings \
	    -o "$(OUT)/linked.macho" "$(OUT)/start.o" "$(OUT)/consumer.o" "$(OUT)/libanomalous_darwin_macho.a"
	$(call check_digest,0300defa015894c694f1c64d1e62e0e0dbdab522d53edd581cb75876c0970413,$(OUT)/linked.macho)

check-c: c-link
	"$(LLVM_BIN)/llvm-nm" -j -u "$(OUT)/consumer.o" > "$(OUT)/imports.txt"
	test "$$(LC_ALL=C sort "$(OUT)/imports.txt" | paste -sd,)" = "___error,__exit,_write"
	"$(LLVM_BIN)/llvm-nm" -j -g --defined-only "$(OUT)/libanomalous_darwin_macho.a" > "$(OUT)/exports.txt"
	test "$$(sed '/^$$/d; /:$$/d' "$(OUT)/exports.txt" | LC_ALL=C sort | paste -sd,)" = "___error,__exit,_$(export_name),_write"
	"$(LLVM_BIN)/llvm-nm" -j -u "$(OUT)/linked.macho" > "$(OUT)/unresolved.txt"
	test ! -s "$(OUT)/unresolved.txt"
	"$(LLVM_BIN)/llvm-objdump" --macho --private-headers "$(OUT)/linked.macho" > "$(OUT)/load-commands.txt"
	test "$$(awk '$$1 == "sectname" {print $$2}' "$(OUT)/load-commands.txt" | paste -sd,)" = "__text,__const"
	test "$$(awk '$$1 == "entryoff" {print $$2}' "$(OUT)/load-commands.txt")" = 688
	test "$$(awk '$$1 ~ /^(rebase|bind|weak_bind|lazy_bind|export)_size$$/ {print $$2}' "$(OUT)/load-commands.txt" | paste -sd,)" = "0,0,0,0,0"

# The same objects can cross a real library boundary. Chained fixups
# require a PIE. The Anomalous test maps the caller at its preferred base.
dylib_name := libanomalous_darwin.dylib
dynamic_ld = "$(LLVM_BIN)/ld64.lld" -arch x86_64 -platform_version macos 12.0 12.0 \
    -fixup_chains -no_uuid -no_function_starts -no_data_in_code_info -no_adhoc_codesign -fatal_warnings

.PHONY: dylib dynamic-link check-dynamic
dylib: macho-objects
	$(dynamic_ld) -dylib -install_name @rpath/$(dylib_name) \
	    -exported_symbol ___error -exported_symbol __exit -exported_symbol _write \
	    -o "$(OUT)/$(dylib_name)" "$(OUT)/bindings.o" "$(OUT)/reply.o"
	$(call check_digest,818ea0ea83e0ecf70d2eab4abe28a6626a61146fd90b88b192cb83efc07d22cf,$(OUT)/$(dylib_name))

dynamic-link: c-objects dylib
	$(dynamic_ld) -pie -no_exported_symbols -e _exec_anomalous_darwin_start \
	    -o "$(OUT)/consumer.macho" "$(OUT)/start.o" "$(OUT)/consumer.o" "$(OUT)/$(dylib_name)"
	$(call check_digest,c646455e3e36e84df81a4e7a3d81946018757e198a6f27454fc0c6f47a8e9fa3,$(OUT)/consumer.macho)

check-dynamic: dynamic-link
	"$(LLVM_BIN)/llvm-nm" -j -u "$(OUT)/consumer.macho" > "$(OUT)/dynamic-imports.txt"
	"$(LLVM_BIN)/llvm-nm" -j -g --defined-only "$(OUT)/$(dylib_name)" > "$(OUT)/dynamic-exports.txt"
	"$(LLVM_BIN)/llvm-nm" -j -u "$(OUT)/$(dylib_name)" > "$(OUT)/dylib-imports.txt"
	test ! -s "$(OUT)/dylib-imports.txt"
	test "$$(LC_ALL=C sort "$(OUT)/dynamic-imports.txt" | paste -sd,)" = "___error,__exit,_write"
	test "$$(LC_ALL=C sort "$(OUT)/dynamic-exports.txt" | paste -sd,)" = "___error,__exit,_write"
	"$(LLVM_BIN)/llvm-objdump" --macho --private-headers "$(OUT)/consumer.macho" > "$(OUT)/consumer-headers.txt"
	test "$$(awk '$$1 == "entryoff" {print $$2}' "$(OUT)/consumer-headers.txt")" = 960
	test "$$(awk '$$1 == "name" {print $$2}' "$(OUT)/consumer-headers.txt" | paste -sd,)" = "/usr/lib/dyld,@rpath/$(dylib_name)"
	"$(LLVM_BIN)/llvm-objdump" --macho --dylib-id "$(OUT)/$(dylib_name)" > "$(OUT)/dylib-id.txt"
	test "$$(tail -n +2 "$(OUT)/dylib-id.txt")" = "@rpath/$(dylib_name)"
	"$(LLVM_BIN)/llvm-objdump" --macho --dyld-info "$(OUT)/consumer.macho" > "$(OUT)/consumer-fixups.txt"
	"$(LLVM_BIN)/llvm-objdump" --macho --dyld-info "$(OUT)/$(dylib_name)" > "$(OUT)/dylib-fixups.txt"
	test "$$(awk '/^__/ {print $$3,$$5,$$6,$$8}' "$(OUT)/consumer-fixups.txt" | paste -sd,)" = \
	    "0x100001000 bind 0x0 __exit,0x100001008 bind 0x0 ___error,0x100001010 bind 0x0 _write"
	awk '/^__/ {exit 1}' "$(OUT)/dylib-fixups.txt"
