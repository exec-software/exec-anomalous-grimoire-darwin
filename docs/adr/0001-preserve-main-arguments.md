# ADR 0001 — Preserve arguments through the two Darwin initializers

- Status — Proposed
- Date — 2026-12-31

## Context

A returning C program needs its launch arguments after both libraries
have initialized. In the x86-64 C calling convention an ordinary callee
can overwrite RDI, RSI and RDX. The two private initializers in
[`startup.S`](../../startup.S) leave all three untouched.

## Decision

Require the reply initializer, the bindings initializer and the entry
shim to preserve the loader's EDI, RSI and RDX through the call to
`main`. They hold the argument count, argument vector and environment
vector respectively. The loader owns vector construction. A
`main(void)` client ignores these registers. The shim still forwards
the C return value in EDI to the exit binding.

## Alternatives and consequences

Saving registers around both calls would support ordinary C
initializers but change the admitted entry sequence and its stack
layout. The private convention keeps both libraries and the existing
entry shim byte-identical. It applies only to the two pinned
initializers. Introducing another initializer requires reviewing how
the arguments survive its call.

## Verification

Run `make check-main OUT=target/main` on x86-64 Linux. The test checks
the linked image digests before assembling [a harness](../../test_startup.S)
from the shim and initializer bytes. It supplies the reply pointer
rebase, compares all three incoming registers with the original stack
at the main entry point and checks that R12 and R13 are clear. Returning
42 tests status forwarding to the exit stub. The fixture offsets depend
on the pinned link. Updating an image digest requires checking the
corresponding offsets too.
