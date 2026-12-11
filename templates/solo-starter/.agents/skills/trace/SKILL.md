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
- **Call chain**: compact numbered flow with `file:line` and key types/interfaces.
- **State & concurrency**: owning execution context, locks/synchronization boundaries, and shutdown/cancel/cleanup paths.
<!-- @lang:go -->
  - Go: goroutine ownership, `context.Context` cancellation, channel close responsibility, and lock-vs-IO boundaries.
<!-- @endlang -->
<!-- @lang:cpp -->
  - C/C++: thread affinity, mutex/atomic ordering, and raw handle ownership/refcount (`AVFrame`/`AVPacket`, C callbacks, CGO boundaries).
<!-- @endlang -->
<!-- @lang:rust -->
  - Rust: ownership/borrowing across threads (`Send`/`Sync`), async task cancellation, and blocking-in-async boundaries.
<!-- @endlang -->
<!-- @lang:python -->
  - Python: resource/session lifetime (`with`/`async with`), event-loop task cancellation (`asyncio.CancelledError`), and shared mutable state.
<!-- @endlang -->
<!-- @lang:frontend -->
  - Frontend (TS): typed state/store ownership, effect/listener/timer cleanup, unmount paths, and async race guards (`AbortController`).
<!-- @endlang -->
<!-- @lang:android -->
  - Android: main-thread vs coroutine dispatcher (`Dispatchers.Main`/`IO`/`Default`), `Activity`/`Fragment`/`ViewModel` lifecycle & `CoroutineScope` ownership, `Context`/listener release, and JNI/NDK `JNIEnv*`/ref boundary.
<!-- @endlang -->
- **Blast radius**: callers, config/API/wire contracts, and existing tests covering this path.
- **Unknowns**: external callbacks, build/feature flags, or runtime states not visible statically.
