# agape-scanner design

A Binaric replacement for the everyday use of Angry IP Scanner: find hosts and open ports, and flag
remotes whose TLS or SSH is obsolete or not post-quantum. It is also a stress test of the Binaric
compiler, so compiler problems are a deliverable (`FINDINGS.md`, each with a minimal repro).

Order of work: shared library, then native CLI, then Copper GUI on the same library.

## Layers

| Layer | Contents | Effects |
| --- | --- | --- |
| `lib/` wire | ClientHello builder; ServerHello, alert and KEXINIT parsers; target and port parsing; rating | none |
| `lib/` probes | connect, TLS probe, SSH probe, worker, pool | `net sched` |
| `app/agape` | CLI, native binary | adds `io` |
| `app/agape_ui` | Copper GUI, packed with `binaric-ui pack` | adds `ui` |

## CLI

`agape <targets> [-p <ports>] [--json]`

- Targets: one IPv4 address, `a-b` range, or CIDR. At most 65536 addresses per run.
- Ports: comma list, default `22,80,443,8443`. `/tls` or `/ssh` after a port sets how it is checked.
- Per host: status, open ports, TLS/SSH detail, rating. `--json` prints one JSON object per host.
- Bad arguments: message on output, no scanning.

## Host status

`up` if any port accepts or refuses. Otherwise `no answer`, which does not mean the host is off: there is
no ICMP in Binaric, so a host that drops everything looks the same as an empty address.

## Probes

Each probe uses a new connection with a connect timeout and a `conn_set_deadline` over everything after.
Replies are size-capped and treated as hostile. No probe authenticates or completes a handshake.

Protocol is chosen by port: SSH on 22, TLS on 443 and 8443, or as given by the suffix. Other ports are
reported open and not rated.

TLS, one connection each:

1. PQC: TLS 1.3, offering only hybrid ML-KEM groups (X25519MLKEM768 0x11EC, SecP256r1MLKEM768 0x11EB,
   SecP384r1MLKEM1024 0x11ED) with an empty key_share. A supporting server answers in plaintext with a
   HelloRetryRequest naming the group. A classical-only server sends an alert.
2. Modern: TLS 1.3 and 1.2 with classical groups. Records the negotiated version.
3. TLS 1.1, TLS 1.0 and SSLv3, each offered as the maximum version. Accepted only if a ServerHello
   carries exactly that version.

SSH: read the identification line, send ours, read KEXINIT, disconnect. Records the key exchange list.

## Rating

Checked in this order; a host takes its worst port.

| Rating | Rule |
| --- | --- |
| skull | TLS 1.1, 1.0 or SSLv3 accepted; SSH protocol 1 (`SSH-1.99` included); any SHA-1 key exchange |
| shield | hybrid PQC group selected, or an `mlkem*` / `sntrup761*` SSH key exchange offered |
| warning | TLS 1.2/1.3 or SSH-2 works, but no PQC key exchange |
| unknown | port open but the reply was not understood or timed out |

Only key exchange is rated. A shield does not mean the certificate or host key is post-quantum.
A failed legacy probe that was not clearly refused is reported as incomplete, never as a pass.

## Concurrency

A bounded pool of workers, each with its own `(cap net_scoped)`, taking addresses from a job
channel and sending results on a `Bytes` channel (typed channels do not compile natively). At most 256 jobs are
in flight, so the result queue cannot overflow. The GUI polls events with a 50 ms timeout while scanning and
drains results between polls.

## Testing

- Byte fixtures for every parser, including truncated, oversized and malformed input.
- Loopback servers for each rating, run against both the interpreter-side engine and the native binary.
- Nothing off loopback is scanned without the user's say-so.

## Not in v1

Ping, MAC vendor, NetBIOS, IPv6, certificate checks, STARTTLS, host-key rating.
