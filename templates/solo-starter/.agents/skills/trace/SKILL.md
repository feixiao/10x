---
name: trace
description: Read-only call-path, concurrency, and ownership trace for an unfamiliar symbol, packet flow, or bug entry point.
disable-model-invocation: true
---

Trace the target strictly in read-only mode before proposing any edit.

## Steps
1. Locate the entry point using LSP definitions/references or AST search; fall back to grep only for macros/dynamic dispatch.
2. Walk the execution path from entry to sink (e.g. packet/RPC ingress -> queue/scheduler -> state machine -> I/O or callback).
3. Record only verified code facts with exact `path:line` anchors. Mark anything inferred as `[INFERENCE]`.

## Required Output
- **Call chain**: compact numbered flow with `file:line` and key structs/interfaces.
- **State & concurrency/async**: which goroutine/thread/event-loop/store owns each state, locks held, channel/queue/async boundaries, and shutdown/cancel/unmount paths.
- **Ownership & lifetime**: allocation/acquire site, transfer/refcount point, and release/close/cleanup site (C/C++ handles, Python context managers, Frontend listeners/timers).
- **Blast radius**: callers, config/wire contracts, and existing tests covering this path.
- **Unknowns**: external callbacks, build flags, or runtime states not visible statically.
