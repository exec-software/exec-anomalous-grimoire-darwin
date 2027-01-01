# Anomalous Darwin runtime

This pre-alpha dimension implements a small part of the x86-64 Darwin C
interface for [Anomalous](https://github.com/exec-software/exec-anomalous).
Freestanding C11 clients can link to an archive or use Mach-O dynamic
libraries. A [returning C main](#link-a-returning-c-main) can receive
[arguments and an environment](#pass-arguments-and-an-environment),
write to stdout up to eight times and leave process exit to the runtime.

The original C client and the assembly test write
`anomalous\n` after a deliberate failure. A second C client writes
`relocated\n` with only one direct dependency. The loader must discover
the second library through the first. Developers can also
[link a separate object](#link-a-separate-c-object).

| C interface | External symbol | Behavior exercised by the caller |
| --- | --- | --- |
| `write` | `_write` | Descriptor -1 returns -1 and sets errno to EBADF (9). A successful write to descriptor 1 returns the accepted byte count and preserves errno. |
| `__error` | `___error` | Returns the address of the single thread’s four-byte errno slot. |
| `_exit` | `__exit` | The runtime passes the return value of main to the exit binding. The guest requires status zero. |

## Boundary

The assembly application in `caller.S` has no syscall instructions. The bindings
in `x86_64.S` issue Darwin traps and capture carry before tail-calling
the Ny function in `reply.ny`. Ny translates the register reply into a
signed 64-bit result and stores a 32-bit error on failure. Anomalous
dispatches those traps to a separate Ny service.

The caller reserves the top 32 bytes of its private, zeroed stack.
The link assigns the word 16 bytes below the initial stack pointer to
errno. This arrangement supports one thread at a fixed stack address.
The guest checks an adjacent guard word. A returning `darwin_consumer`
traps. The `main` entry routine forwards the result to `_exit`.
Thread-local storage, general dynamic
loading, arbitrary file descriptors, Objective-C, Swift and application
frameworks remain outside this release.

## Build and verify

Use x86-64 Linux, GNU Make, GNU binutils, coreutils and the NIL tools.
Use the Anomalous vessel SDK's `nilcompiler` and an LLVM-enabled
[`nilassembler` with freestanding exports](https://github.com/exec-software/exec-nilf/blob/8ca1ef5d4fd177c39d0cf52c877ba5c23417c47b/docs/design/NIL-0237-darwin-freestanding-export.md).
Build the assembler from NIL Framework revision
`8ca1ef5d4fd177c39d0cf52c877ba5c23417c47b` with its pinned compiler
backend and LLVM 18.1.3. Set the tools by absolute path
or place both commands on PATH.

```sh
make check NILCOMPILER=/path/to/nilcompiler NILASSEMBLER=/path/to/nilassembler
```

`make library` builds `target/libanomalous_darwin.a`. The only external data symbol is
`exec_anomalous_darwin_errno_slot`. The archive contains ELF relocatable
objects for the internal static linker. `make all` adds the
caller and emits the resolved RX bytes in `target/payload.bin`. The parent
constructs the Mach-O header and enters it through `LC_UNIXTHREAD`.
Do not run the link intermediate as a Linux program.

`make check` checks the imported and exported symbols, pins the resolved
bytes and runs a Linux harness linked only to the Ny function. It checks
a successful result above 4 GiB, failure, retry and both adjacent words.
For the end-to-end test, use the matching Anomalous checkout with this
project pinned at `grimoire/darwin`. Set `ANOMALOUS_DARWIN_NILASSEMBLER`
to the export-capable tool and run `./djinn run -- darwin-runtime-smoke`
from the parent root.

## Mach-O archive and C consumer

The opt-in Mach-O build uses the same Ny function and instruction bodies
as the ELF archive above. NIL emits a Darwin object with the target's
external symbol prefix. The Mach-O bindings name the fixed stack word
locally, so errno needs no runtime relocation. `c_start.S` reserves
the stack space, sets a guard and calls the Dimension kit's C11 consumer.
A returning consumer indicates failure.

Install LLVM 18.1.3 including Clang, LLD, llvm-ar, llvm-nm and llvm-objdump.
Set `LLVM_BIN` if their directory differs from `/usr/lib/llvm-18/bin`.
Use an assembler with Mach-O freestanding exports and the pinned
Anomalous guest compiler. Build against the [Dimension kit inputs](https://github.com/exec-software/exec-anomalous-dimension/tree/fa3b8a3516798589b028517a5456bce19b7d67cb/code)
from that revision.

```sh
export ANOMALOUS_DARWIN_DIMENSION=/absolute/path/to/exec-anomalous-dimension
make check-c OUT=target/c NILCOMPILER=/path/to/nilcompiler NILASSEMBLER=/path/to/nilassembler
```

`make macho-library` builds `libanomalous_darwin_macho.a` independently
of the kit. `make check-c` also verifies the header, C source, compiled
consumer, archive symbols and final link. It requires exactly three
imports in the client and no unresolved imports in the result.
`linked.macho` is a private LLD intermediate. Anomalous preserves the
addresses of its two resolved sections and supplies its own static
thread header. Use `./djinn run -- darwin-c-smoke` in the matching
parent checkout to run that image. No dynamic loader runs in the guest.

## Dynamic library and C consumer

Use the same tools and kit as the static C build. To produce the
library on its own, run `make dylib` with the NIL tools selected as
above. To build and verify both files together, run

```sh
export ANOMALOUS_DARWIN_DIMENSION=/absolute/path/to/exec-anomalous-dimension
make check-dynamic OUT=target/dynamic NILCOMPILER=/path/to/nilcompiler NILASSEMBLER=/path/to/nilassembler
```

The build uses the same C, entry, assembly and Ny objects for both
links. For the dynamic pair, LLD targets macOS 12 with chained fixups.
The executable is position independent. Its preferred base is
`0x100000000`. The test uses that base and a separately placed library.

| File | Link contract |
| --- | --- |
| `consumer.macho` | `LC_MAIN` entry offset 960, one `LC_LOAD_DYLIB`, three non-lazy binds in `__DATA_CONST,__got`. |
| `libanomalous_darwin.dylib` | Install name `@rpath/libanomalous_darwin.dylib`, three public symbols, no imports or pointer fixups. The Ny function is private. |

`make dynamic-link` pins the complete files, including their load commands
and link metadata. `make check-dynamic` also checks both sides of the
symbol boundary, install name, entry offset and the three bind locations
using LLVM tools. The two files are separate inputs to Anomalous. The
executable still needs the loader to resolve its imports. Neither the
install name nor the `/usr/lib/dyld` command authorizes a host file lookup.

With the matching Anomalous checkout and its pinned guest SDK, export
`ANOMALOUS_DARWIN_NILASSEMBLER` and `ANOMALOUS_DARWIN_DIMENSION` as for
the static C image. Run `./djinn run -- darwin-dynamic-smoke` from that
checkout to exercise the guest. The proof covers only this paired client
and library.

## Two libraries and ordered startup

Use the same kit and LLVM tools in a separate output directory. The
dynamic builds share filenames. Run them in separate Make invocations.

```sh
export ANOMALOUS_DARWIN_DIMENSION=/absolute/path/to/exec-anomalous-dimension
make check-startup OUT=target/startup NILCOMPILER=/path/to/nilcompiler NILASSEMBLER=/path/to/nilassembler
```

`make startup-link` links the unchanged C object with the entry routine
in `startup.S` and pins all three files. The client loads the bindings
first and the reply library second. The bindings also depend on the
reply library, so the reply initializer must run first and only once.

| File | Link contract |
| --- | --- |
| `consumer.macho` | `LC_MAIN` entry offset 1016. Imports `_write` and `__exit` from the bindings and `___error` from the reply library. |
| `libanomalous_darwin.dylib` | Exports `_write` and `__exit`. After a write trap it jumps through a stub to the Ny result function in the reply library. |
| `libanomalous_reply.dylib` | Exports `___error` and the Ny result function. Its initializer uses a rebased pointer in `__DATA_CONST,__const` to read a constant in `__TEXT`. |

LLD converts both `__mod_init_func` entries into `__init_offsets`.
The Anomalous startup contract passes the resolved reply and bindings
initializer addresses in R12 and R13 respectively. The shim calls them
in that order and clears both registers before calling C. Each initializer
checks and advances a marker eight bytes below the initial stack pointer.
The reply initializer also compares its rebased pointer with the expected
address before reading it. An invalid pointer, marker or order traps.

`make check-startup` checks dependency order, exports, four chained binds,
the rebase and both initializer offsets with LLVM tools. To run the guest,
use `./djinn run -- darwin-startup-smoke` in the matching Anomalous
checkout with the same environment as the single-library test. The second
library and register contract are private to the startup and discovery tests.

## Dependency discovery

Use the [Dimension kit](https://github.com/exec-software/exec-anomalous-dimension/tree/codex/darwin-discovery/code)
containing `tests/darwin_discovery.c`. The earlier three-import client
remains in `tests/darwin.c`. Use a separate directory for each build.

```sh
export ANOMALOUS_DARWIN_DIMENSION=/absolute/path/to/exec-anomalous-dimension
make check-discovery OUT=target/discovery NILCOMPILER=/path/to/nilcompiler NILASSEMBLER=/path/to/nilassembler
```

The discovery client imports only `_write` and `__exit`. Its executable
has a single `LC_LOAD_DYLIB` for `@rpath/libanomalous_darwin.dylib`.
The bindings library still imports the Ny result function from
`@rpath/libanomalous_reply.dylib`. Both libraries retain the same
bytes as the three-import startup test. The build checks the public
header, C source, object, complete images, direct dependencies,
exports, chained pointers and initializer offsets.

The executable uses the same entry shim. Its entry offset is 960.
It checks the two signed results and leaves errno verification to the
guest. Run `./djinn run -- darwin-discovery-smoke` in the matching
Anomalous checkout to test both programs at different placements.

## Link a returning C main

Use `link-main` for a freestanding `int main(void)` or
`int main(int argc, char **argv, char **envp)`. The x86-64 entry shim
initializes reply and bindings, checks the marker, clears R12 and R13,
then calls `main`. When C returns, the shim passes the 32-bit
result from EAX to `_exit` in EDI. A return from `_exit` traps.

The C object must define only `main` externally. It imports `write`
and may also import `__error`. The shim supplies the reference to
`_exit`. Both library files are identical to the discovery providers.

The matching Anomalous discovery guest accepts one to eight successful
writes to descriptor 1 and a zero return from `main`. Use one static
constant array in `__TEXT,__const` with 1 to 256 payload bytes and a
trailing NUL. Start at the first byte and write nonempty, contiguous
slices in order. Exclude the terminator. After the last payload byte
you can return or start again at byte zero. Finish on a complete payload
and keep the combined output within 256 bytes.

The guest checks each buffer and count at execution time. A short
sequence that ends partway through the array fails, as do gaps,
overlapping slices and a ninth write. The runtime supplies no exit
handlers.

Save this example as `main.c` in your working directory.

```c
#include <interop/darwin/open.h>

int main(void) {
    static const char text[] = "Hello, Darwin!\n";
    return write(1, text, sizeof text - 1) == (long)(sizeof text - 1) ? 0 : 1;
}
```

Set `DARWIN_RUNTIME` to this source tree and select the tools and
Dimension kit as above. The object can be compiled independently.

```sh
export LLVM_BIN=/usr/lib/llvm-18/bin
"$LLVM_BIN/clang" --target=x86_64-apple-macos11 -ffreestanding -nostdinc \
    -I"$ANOMALOUS_DARWIN_DIMENSION/code" -fno-stack-protector \
    -fno-unwind-tables -fno-asynchronous-unwind-tables -mno-red-zone \
    -Os -fno-omit-frame-pointer -std=c11 -Wall -Wextra -Werror -c main.c -o main.o
make -C "$DARWIN_RUNTIME" link-main CLIENT_OBJECT="$PWD/main.o" OUT="$PWD/main-build"
```

From the matching Anomalous root, run
`./djinn run -- darwin-discovery-run /absolute/path/to/main-build/consumer.macho`.
The example writes 15 bytes including the newline.

### Pass arguments and an environment

With a matching Anomalous checkout, launch a three-argument `main`
using `./djinn run -- darwin-process-run PROGRAM INPUT`. The launcher
supplies `argc` in EDI, `argv` in RSI and `envp` in RDX. Each vector ends
with a null pointer. The guest receives only the supplied strings.
The earlier `darwin-discovery-run` command remains for `main(void)`.

For example, the following input supplies three arguments and two
environment entries. The second argument and the value of `EMPTY`
are empty. Spaces remain part of the third argument.

```text
arg=example
arg=
arg=two words
env=NAME=Darwin
env=EMPTY=
```

Use one to eight argument lines with a nonempty first argument, then
zero to eight environment lines. Names must be unique and match
`[A-Za-z_][A-Za-z0-9_]*`. Use printable ASCII and end every line with
LF, including the last. The file can contain up to 512 bytes. For
offline verification, supply the original inputs to
`./djinn run -- verify-darwin-process-log PROGRAM INPUT LOG`.

The [private startup convention](docs/adr/0001-preserve-main-arguments.md)
requires both initializers to preserve the three registers. Run
`make check-main OUT=target/main` on x86-64 Linux to test the linked
shim and both initializers with an empty and a populated environment.
The harness supplies its own callee and exit code so it can run
without the guest.

### Split and repeat one message

The [four-write client](test_writes.c) prints `split and repeat` twice,
each time followed by a newline. It writes six bytes and then eleven
bytes per line, checking both the return value and errno after each
call. The second line starts at the same address as the first.

With the tools above, build the standalone tests from this repository.
They need no Dimension checkout. Run the resulting program from the
matching Anomalous checkout with the repeated-write guest support.

```sh
make check-main OUT=target/main
program="$PWD/target/main/writes/consumer.macho"
cd "$ANOMALOUS_ROOT"
./djinn run -- darwin-discovery-run "$program"
```

Expect four successful replies, 34 output bytes and one zero exit.
`check-main` verifies the shim digest, both dependency graphs, the entry
offsets and bind locations. It also pins the four-write executable,
compares both providers against the single-write client with the same
imports, and rejects a missing main or a direct exit import.

## Link a separate C object

The `link-client` target accepts an independently compiled x86-64
Darwin object that defines `darwin_consumer`. Its imports must be
`write` and `_exit`, optionally with `__error`. LLD drops the direct
dependency on reply when the object does not reference `__error`.
The producer verifies both runtime libraries without pinning a client
digest. The guest separately validates the Mach-O layout and startup
contract. A successful link alone does not imply guest compatibility.

The `darwin_consumer` guest test expects one failed write on descriptor -1,
a retry on descriptor 1 using the same ten-byte static buffer, and
`_exit(0)`. Save this example as `client.c` in your working directory.

```c
#include <interop/darwin/open.h>

int darwin_consumer(void) {
    static const char text[] = "third pie\n";
    if (write(-1, text, 10) != -1 || *__error() != 9) {
        return 1;
    }
    if (write(1, text, 10) != 10 || *__error() != 9) {
        return 2;
    }
    _exit(0);
}
```

Set `NILCOMPILER`, `NILASSEMBLER` and `ANOMALOUS_DARWIN_DIMENSION` as
above. Set `DARWIN_RUNTIME` to this source directory. The kit is
required to compile the example. Linking the object uses only this
runtime and the build tools.

```sh
export LLVM_BIN=/usr/lib/llvm-18/bin
"$LLVM_BIN/clang" --target=x86_64-apple-macos11 -ffreestanding -nostdinc \
    -I"$ANOMALOUS_DARWIN_DIMENSION/code" -fno-stack-protector \
    -fno-unwind-tables -fno-asynchronous-unwind-tables -mno-red-zone \
    -Os -fno-omit-frame-pointer -std=c11 -Wall -Wextra -Werror -c client.c -o client.o
make -C "$DARWIN_RUNTIME" link-client CLIENT_OBJECT="$PWD/client.o" OUT="$PWD/client-build"
```

Run `./djinn run -- darwin-discovery-run /absolute/path/to/client-build/consumer.macho`
from the matching Anomalous root with its fixture SDK, assembler and
Dimension environment configured. This example writes `third pie\n`.
Arbitrary Mach-O layouts and general process startup remain outside
the test.

## Interface references

This independent MIT implementation uses published
[write](https://developer.apple.com/library/archive/documentation/System/Conceptual/ManPages_iPhoneOS/man2/write.2.html)
and [_exit](https://developer.apple.com/library/archive/documentation/System/Conceptual/ManPages_iPhoneOS/man2/_exit.2.html)
behavior, the Darwin [errno interface](https://github.com/apple-oss-distributions/xnu/blob/f6217f891ac0bb64f3d375211650a4c1ff8ca1ea/bsd/sys/errno.h)
and the register contract recorded in Anomalous ADR 0273. The build uses
no Apple SDK, runtime binaries, shared cache or implementation source.
