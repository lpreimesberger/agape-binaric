# Binaric findings

Compiler and host issues met while building this, on `f46a354`.

1. **Typed channels do not compile natively.** `binaric compile` stops with "typed channels and event sources
   (v0.13, v0.14) have no native lowering". `check` and `store put` accept the same program, so it shows up
   last. Repro: compile any root using `(typed chan_new_t i64 %s)`.
   Worked around with `Bytes` channels, which do compile.
2. **`chan_try_recv_t` is documented but does not exist.** The skill tells window apps to drain results with it;
   `binaric skill --op chan_try_recv_t` says "unknown op".
   Worked around in `ui/ag_ui_drain.sexpr`: send yourself an empty message, then receive until it comes back.
3. **A full channel loses work by default.** `chan_send` returns `ENOBUFS` at 4096 messages and there is no
   blocking send, so the obvious worker pool drops results when the reader is slow. This is documented, but
   easy to miss. Repro: a pool that sends without limit, run with `--chan-max-msgs 4`.
   Worked around in `lib/ag_feed.sexpr`: at most 256 jobs in flight.
4. **No exit status.** I found no contract that sets the process exit code, so a usage error exits 0.
5. **No ICMP**, so no ping.

Worth noting: hand-built TLS and SSH handshakes, 128 concurrent workers and a 134 KB native binary all worked
without compiler changes.
