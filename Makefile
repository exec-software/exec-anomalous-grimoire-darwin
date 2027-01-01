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

.PHONY: macho-reply macho-objects macho-library consumer-object c-objects c-link check-c
macho-reply:
	mkdir -p "$(OUT)"
	"$(NILCOMPILER)" --unmanaged --no-stdlib --no-bundle -o "$(OUT)/reply.nil" reply.ny
	"$(NILASSEMBLER)" --unmanaged --freestanding --no-red-zone --code-model large \
	    --target $(darwin_target) --export "$(export_name)" -o "$(OUT)/reply.o" "$(OUT)/reply.nil"

macho-objects: macho-reply
	$(clang_darwin) -Wa,-defsym,darwin_macho=1 -c x86_64.S -o "$(OUT)/bindings.o"

macho-library: macho-objects
	$(RM) "$(OUT)/libanomalous_darwin_macho.a"
	"$(LLVM_BIN)/llvm-ar" rcsD "$(OUT)/libanomalous_darwin_macho.a" "$(OUT)/bindings.o" "$(OUT)/reply.o"

compile_client = $(clang_darwin) -ffreestanding -nostdinc -I"$(kit_code)" -fno-stack-protector \
    -fno-unwind-tables -fno-asynchronous-unwind-tables -mno-red-zone -Os \
    -fno-omit-frame-pointer -std=c11 -Wall -Wextra -Werror -c "$(kit_code)/tests/$(1)" -o "$(OUT)/consumer.o"

.PHONY: kit-header discovery-object
kit-header:
	@test -n "$(ANOMALOUS_DARWIN_DIMENSION)" || { echo "Set ANOMALOUS_DARWIN_DIMENSION to the Dimension kit root" >&2; exit 1; }
	$(call check_digest,4eef41a9c406656da71d504a502eacfb6cb3f69f46bc07bfb9aec1bf638830fa,$(kit_code)/interop/darwin/open.h)

consumer-object: macho-reply kit-header
	$(call check_digest,0ce5243dcd80984508270b4191955f27c6796a11412c946c006ec93770f3bc17,$(kit_code)/tests/darwin.c)
	$(call compile_client,darwin.c)
	$(call check_digest,ce7dd9a0fd4841c23f4f9c88e92a5a0169fa64450cb576f0894ff7accf66351f,$(OUT)/consumer.o)

discovery-object: macho-reply kit-header
	$(call check_digest,ad08814beb994e153a120c6332c7b759e232a63fcdf10925f91e031a1bc908f3,$(kit_code)/tests/darwin_discovery.c)
	$(call compile_client,darwin_discovery.c)
	$(call check_digest,416c87548fa29bf28ecd8a5b61f882bc3232557b02d52f518af5a7a9cb4c485f,$(OUT)/consumer.o)

c-objects: consumer-object macho-objects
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

# These proofs use the same public filenames with different contents.
startup_goals := startup-link check-startup
discovery_goals := discovery-object discovery-link check-discovery
external_goals := link-client link-main
ifneq ($(filter startup-libraries check-providers $(external_goals) $(startup_goals) $(discovery_goals),$(MAKECMDGOALS)),)
ifneq ($(filter dylib dynamic-link check-dynamic,$(MAKECMDGOALS)),)
$(error Build the one- and two-library links separately with distinct OUT directories)
endif
endif

ifneq ($(filter $(discovery_goals),$(MAKECMDGOALS)),)
ifneq ($(filter consumer-object c-objects c-link check-c $(startup_goals),$(MAKECMDGOALS)),)
$(error Build the two C clients separately with distinct OUT directories)
endif
endif
ifneq ($(filter $(external_goals),$(MAKECMDGOALS)),)
ifneq ($(words $(filter $(external_goals) $(startup_goals) $(discovery_goals),$(MAKECMDGOALS))),1)
$(error Link an external client separately with a distinct OUT directory)
endif
endif

reply_dylib := libanomalous_reply.dylib

.PHONY: startup-libraries check-providers startup-link check-startup discovery-link check-discovery $(external_goals)
startup-libraries: macho-reply
	$(clang_darwin) -DDARWIN_REPLY -Wa,-defsym,darwin_macho=1 -c x86_64.S -o "$(OUT)/errno.o"
	$(clang_darwin) -DDARWIN_BINDINGS -Wa,-defsym,darwin_macho=1 -c x86_64.S -o "$(OUT)/calls.o"
	$(clang_darwin) -DREPLY_INIT -c startup.S -o "$(OUT)/reply_init.o"
	$(clang_darwin) -DBINDINGS_INIT -c startup.S -o "$(OUT)/bindings_init.o"
	$(clang_darwin) -c startup.S -o "$(OUT)/startup.o"
	$(dynamic_ld) -dylib -install_name @rpath/$(reply_dylib) \
	    -exported_symbol ___error -exported_symbol _$(export_name) \
	    -o "$(OUT)/$(reply_dylib)" "$(OUT)/errno.o" "$(OUT)/reply.o" "$(OUT)/reply_init.o"
	$(dynamic_ld) -dylib -install_name @rpath/$(dylib_name) \
	    -exported_symbol __exit -exported_symbol _write \
	    -o "$(OUT)/$(dylib_name)" "$(OUT)/calls.o" "$(OUT)/bindings_init.o" "$(OUT)/$(reply_dylib)"
	$(call check_digest,288691ab88d038f5ae2f319d445d894874e63e4fe6a91311225bdd07b5c2fe2e,$(OUT)/$(dylib_name))
	$(call check_digest,f8534e61563c52db10e1bd27bf3f594cde5484a8021a4ac82f0fe38dca19122c,$(OUT)/$(reply_dylib))

startup-link: consumer-object startup-libraries
	$(dynamic_ld) -pie -no_exported_symbols -e _exec_anomalous_darwin_start \
	    -o "$(OUT)/consumer.macho" "$(OUT)/startup.o" "$(OUT)/consumer.o" "$(OUT)/$(dylib_name)" "$(OUT)/$(reply_dylib)"
	$(call check_digest,9d569ce0db62b7d09eb59dfe0e535dd62522ae73a36be497102166deb8745202,$(OUT)/consumer.macho)

# This executable has no direct reference to reply. Only the bindings
# library names that provider in its load commands.
discovery-link: discovery-object startup-libraries
	$(dynamic_ld) -pie -no_exported_symbols -e _exec_anomalous_darwin_start \
	    -o "$(OUT)/consumer.macho" "$(OUT)/startup.o" "$(OUT)/consumer.o" "$(OUT)/$(dylib_name)"
	$(call check_digest,66ee05ec0d0721a5598d31c6395e8a7cb069bf58acf6bd4b19e66b51ffecf082,$(OUT)/consumer.macho)

# Link a separately compiled C object without a kit checkout. Drop the
# direct load of reply unless the client itself imports ___error.
link_external = $(dynamic_ld) -pie -no_exported_symbols -dead_strip_dylibs -e _exec_anomalous_darwin_start \
    -o "$(OUT)/consumer.macho" "$(OUT)/$(1)" "$(CLIENT_OBJECT)" "$(OUT)/$(dylib_name)" "$(OUT)/$(reply_dylib)"

.PHONY: client-imports check-main
client-imports: startup-libraries
	@test -f "$(CLIENT_OBJECT)" || { echo "Set CLIENT_OBJECT to a Darwin C object" >&2; exit 1; }
	"$(LLVM_BIN)/llvm-nm" -j -u "$(CLIENT_OBJECT)" > "$(OUT)/client-imports.txt"

link-client: client-imports
	@case "$$(LC_ALL=C sort "$(OUT)/client-imports.txt" | paste -sd,)" in \
	    __exit,_write|___error,__exit,_write) ;; \
	    *) echo "Expected write, _exit and optionally __error" >&2; exit 1 ;; \
	esac
	$(call link_external,startup.o)

# The entry shim alone imports __exit. The client returns an int to it.
link-main: client-imports
	"$(LLVM_BIN)/llvm-nm" -g --defined-only -P "$(CLIENT_OBJECT)" > "$(OUT)/client-definitions.txt"
	@test "$$(awk '{print $$1,$$2}' "$(OUT)/client-definitions.txt")" = "_main T" || \
	    { echo "Expected main as the only external definition" >&2; exit 1; }
	@case "$$(LC_ALL=C sort "$(OUT)/client-imports.txt" | paste -sd,)" in \
	    _write|___error,_write) ;; \
	    *) echo "Expected write and optionally __error. The main shim supplies _exit." >&2; exit 1 ;; \
	esac
	$(clang_darwin) -DDARWIN_MAIN -c startup.S -o "$(OUT)/startup-main.o"
	$(call check_digest,b80245a790bb352be8a98916af4754dd93ef76a849c87edf3e9f0d92b6ae92d5,$(OUT)/startup-main.o)
	$(call link_external,startup-main.o)

# Link both client shapes without SDK headers. Reading the errno cell
# adds a direct dependency on reply.
main_test_cc = $(clang_darwin) -ffreestanding -nostdinc -fno-stack-protector -fno-unwind-tables \
    -fno-asynchronous-unwind-tables -mno-red-zone -Os -fno-omit-frame-pointer -std=c11 -Wall -Wextra -Werror

# Require the intended refusal. A failed compiler or missing tool cannot pass.
define reject_main
	$(main_test_cc) $(1) -c test_main.c -o "$(OUT)/rejected.o"
	@if $(MAKE) link-main CLIENT_OBJECT="$(OUT)/rejected.o" OUT="$(OUT)/rejected" > "$(OUT)/rejected.log" 2>&1; then \
	    echo "Unexpectedly linked $(1)" >&2; exit 1; \
	fi
	grep -Fxq "$(2)" "$(OUT)/rejected.log"
endef

check-main:
	mkdir -p "$(OUT)"
	$(main_test_cc) -c test_main.c -o "$(OUT)/main.o"
	$(MAKE) link-main CLIENT_OBJECT="$(OUT)/main.o" OUT="$(OUT)/transitive"
	$(call check_digest,db35ef11a8d68f2fa0ab8e72883e3b1dea4bd3600bcffc34ee8226492ac3a934,$(OUT)/transitive/consumer.macho)
	(cd "$(OUT)/transitive" && $(AS) --64 -o ../test_startup.o) < test_startup.S
	$(LD) -static -nostdlib -o "$(OUT)/test_startup" "$(OUT)/test_startup.o"
	env -i "$(OUT)/test_startup"
	env -i NAME=Darwin EMPTY= "$(OUT)/test_startup" "" "two words"
	$(call inspect_image,transitive/consumer.macho)
	test "$$(awk '$$1 == "entryoff" {print $$2}' "$(OUT)/transitive/consumer.macho.txt")" = 960
	test "$$($(call image_names,transitive/consumer.macho))" = "/usr/lib/dyld,@rpath/$(dylib_name)"
	test "$$($(call image_binds,transitive/consumer.macho))" = \
	    "0x100001000 bind 0x0 libanomalous_darwin __exit,0x100001008 bind 0x0 libanomalous_darwin _write"
	$(main_test_cc) -DCHECK_ERRNO -c test_main.c -o "$(OUT)/main-errno.o"
	$(MAKE) link-main CLIENT_OBJECT="$(OUT)/main-errno.o" OUT="$(OUT)/direct"
	$(call inspect_image,direct/consumer.macho)
	test "$$(awk '$$1 == "entryoff" {print $$2}' "$(OUT)/direct/consumer.macho.txt")" = 1016
	test "$$($(call image_names,direct/consumer.macho))" = "/usr/lib/dyld,@rpath/$(dylib_name),@rpath/$(reply_dylib)"
	test "$$($(call image_binds,direct/consumer.macho))" = \
	    "0x100001000 bind 0x0 libanomalous_darwin __exit,0x100001008 bind 0x0 libanomalous_reply ___error,0x100001010 bind 0x0 libanomalous_darwin _write"
	$(main_test_cc) -c test_writes.c -o "$(OUT)/writes.o"
	$(MAKE) link-main CLIENT_OBJECT="$(OUT)/writes.o" OUT="$(OUT)/writes"
	$(call check_digest,d3ebbc3d366d0af676a109cceae662c1bd3275755d098385e9c65d1be7d6dd15,$(OUT)/writes/consumer.macho)
	$(call inspect_image,writes/consumer.macho)
	test "$$(awk '$$1 == "entryoff" {print $$2}' "$(OUT)/writes/consumer.macho.txt")" = 1016
	test "$$($(call image_names,writes/consumer.macho))" = "$$($(call image_names,direct/consumer.macho))"
	test "$$($(call image_binds,writes/consumer.macho))" = "$$($(call image_binds,direct/consumer.macho))"
	cmp "$(OUT)/writes/$(dylib_name)" "$(OUT)/direct/$(dylib_name)"
	cmp "$(OUT)/writes/$(reply_dylib)" "$(OUT)/direct/$(reply_dylib)"
	$(call reject_main,-Dmain=other_entry,Expected main as the only external definition)
	$(call reject_main,-DCALL_EXIT,Expected write and optionally __error. The main shim supplies _exit.)

# Read the loader's view of the images, including the exported addresses
# and the dylib selected by each bind. LLD encodes the inits as LE offsets.
image_names = awk '$$1 == "name" {print $$2}' "$(OUT)/$(1).txt" | paste -sd,
image_exports = awk '/^0x/ {print $$1,$$2}' "$(OUT)/$(1).txt" | paste -sd,
image_binds = awk '/^__/ {print $$3,$$5,$$6,$$7,$$8}' "$(OUT)/$(1).txt" | paste -sd,

inspect_image = "$(LLVM_BIN)/llvm-objdump" --macho --private-headers --dyld-info --exports-trie \
    "$(OUT)/$(1)" > "$(OUT)/$(1).txt"

check-providers: startup-libraries
	$(call inspect_image,$(dylib_name))
	$(call inspect_image,$(reply_dylib))
	test "$$($(call image_names,$(dylib_name)))" = "@rpath/$(dylib_name),@rpath/$(reply_dylib)"
	test "$$($(call image_names,$(reply_dylib)))" = "@rpath/$(reply_dylib)"
	test "$$($(call image_exports,$(dylib_name)))" = "0x00000378 _write,0x000003A7 __exit"
	test "$$($(call image_exports,$(reply_dylib)))" = "0x00000350 _$(export_name),0x00000340 ___error"
	test "$$($(call image_binds,$(dylib_name)))" = "0x1000 bind 0x0 libanomalous_reply _$(export_name)"
	test "$$(awk '/^__/ {print $$1,$$2,$$3,$$5,$$6}' "$(OUT)/$(reply_dylib).txt")" = "__DATA_CONST __const 0x1000 rebase 0x3B0"
	"$(LLVM_BIN)/llvm-objdump" -s --section=__init_offsets "$(OUT)/$(dylib_name)" "$(OUT)/$(reply_dylib)" > "$(OUT)/init-offsets.txt"
	test "$$(awk '/^ [0-9a-f]/ {print $$1,$$2}' "$(OUT)/init-offsets.txt" | paste -sd,)" = "03ec bf030000,03ac 86030000"

check-startup: startup-link check-providers
	$(call inspect_image,consumer.macho)
	test "$$(awk '$$1 == "entryoff" {print $$2}' "$(OUT)/consumer.macho.txt")" = 1016
	test "$$($(call image_names,consumer.macho))" = "/usr/lib/dyld,@rpath/$(dylib_name),@rpath/$(reply_dylib)"
	test "$$($(call image_binds,consumer.macho))" = \
	    "0x100001000 bind 0x0 libanomalous_darwin __exit,0x100001008 bind 0x0 libanomalous_reply ___error,0x100001010 bind 0x0 libanomalous_darwin _write"

check-discovery: discovery-link check-providers
	$(call inspect_image,consumer.macho)
	test "$$(awk '$$1 == "entryoff" {print $$2}' "$(OUT)/consumer.macho.txt")" = 960
	test "$$($(call image_names,consumer.macho))" = "/usr/lib/dyld,@rpath/$(dylib_name)"
	test "$$($(call image_binds,consumer.macho))" = \
	    "0x100001000 bind 0x0 libanomalous_darwin __exit,0x100001008 bind 0x0 libanomalous_darwin _write"
