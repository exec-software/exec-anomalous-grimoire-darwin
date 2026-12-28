# Anomalous Darwin runtime

This pre-alpha dimension implements a small part of the x86-64 Darwin C
interface for [Anomalous](https://github.com/exec-software/exec-anomalous).
An assembly caller and a freestanding C11 caller each use three functions
in a static archive.
Its only output is the ten bytes `anomalous\n` after a deliberate failure.

| C interface | External symbol | Behavior exercised by the caller |
| --- | --- | --- |
| `write` | `_write` | Descriptor -1 returns -1 and sets errno to EBADF (9). Descriptor 1 returns 10 and leaves errno at 9. |
| `__error` | `___error` | Returns the same pointer to a four-byte errno slot before and after both writes. |
| `_exit` | `__exit` | Requests exit with status zero. A return stops the test. |

## Boundary

The assembly application in `caller.S` has no syscall instructions. The bindings
in `x86_64.S` issue Darwin traps and capture carry before tail-calling
the Ny function in `reply.ny`. Ny translates the register reply into a
signed 64-bit result and stores a 32-bit error on failure. Anomalous
dispatches those traps to a separate Ny service.

The caller reserves the top 32 bytes of its private, zeroed stack.
The link assigns the word 16 bytes below the initial stack pointer to
errno. This arrangement supports one thread in one fixed image. The
fixture checks an adjacent guard word and traps on a wrong result.
Thread-local storage, dynamic linking, general file descriptors,
Objective-C, Swift and application frameworks remain outside this release.

## Build and verify

Use x86-64 Linux, GNU Make, GNU binutils, coreutils and the NIL tools.
Use the Anomalous vessel SDK's `nilcompiler` and an LLVM-enabled
[`nilassembler` with freestanding exports](https://github.com/exec-software/exec-nilf/blob/4be8eb5e6a2621c97211e92e3691c37daef4379a/docs/design/NIL-0236-freestanding-export.md).
Build the assembler from NIL Framework revision
`4be8eb5e6a2621c97211e92e3691c37daef4379a` with its pinned compiler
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
locally, so the link needs no runtime relocation. `c_start.S` reserves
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

## Interface references

This independent MIT implementation uses published
[write](https://developer.apple.com/library/archive/documentation/System/Conceptual/ManPages_iPhoneOS/man2/write.2.html)
and [_exit](https://developer.apple.com/library/archive/documentation/System/Conceptual/ManPages_iPhoneOS/man2/_exit.2.html)
behavior, the Darwin [errno interface](https://github.com/apple-oss-distributions/xnu/blob/f6217f891ac0bb64f3d375211650a4c1ff8ca1ea/bsd/sys/errno.h)
and the register contract recorded in Anomalous ADR 0273. The build uses
no Apple SDK, runtime binaries, shared cache or implementation source.
