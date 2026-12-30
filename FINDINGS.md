# Binaric findings

Compiler and host issues met while building this on `f46a354`, retried on release 0.1+49 (`c62f9c5`).

1. **Typed channels do not compile natively. Open, now documented.** `check` and `store put` accept a root that
   uses `(typed chan_new_t i64 %s)` and `compile` refuses it. `binaric check --native` now reports this early
   and names the op. This project uses `Bytes` channels, which do compile.
2. **`chan_try_recv_t` was documented but did not exist. Fixed**, along with a bytes version, `chan_try_recv`,
   which `ui/ag_ui_drain.sexpr` now uses.
3. **A full channel loses work by default. By design, now documented.** `chan_send` returns `ENOBUFS` at 4096
   messages and never waits, so a pool must limit the jobs in flight. `lib/ag_feed.sexpr` allows 256.
4. **No exit status. Fixed** by `exit_set`, which `app/agape.sexpr` now uses.
5. **No ICMP**, so no ping. Open.

Signing: `bundle sign` covers `.bnr` files. I found no equivalent for native binaries or packed GUI files.

Worth noting: hand-built TLS and SSH handshakes, 128 concurrent workers and a 134 KB native binary all worked
without compiler changes.
