# agape-scanner

An IPv4 scanner written in [Binaric](https://github.com/lpreimesberger/binaric), for the everyday uses of
Angry IP Scanner. It finds hosts and open ports, and flags TLS and SSH that is obsolete or has no
post-quantum key exchange. Only scan networks you are allowed to scan.

Building needs `binaric` and `binaric-ui` 0.1+49 or later.

```sh
./build.sh
dist/agape 192.168.1.0/24                    # native CLI
dist/agape 10.0.0.5-10.0.0.40 -p 22,443,8022/ssh,4433/tls --json
dist/agape-ui                                # window
```

To sign the GUI bundle, set both variables (`SIGN_KEY` can also be a path):

```sh
SIGN_KEY=env:AUTHOR_KEY SIGN_PUB=path/to/author.bpub.json ./build.sh
```

The packed GUI then only runs a bundle signed by that key. `dist/agape` and the outer `dist/agape-ui` file
are not signed themselves.

Targets are one address, `first-last`, or a `/16` to `/32` block. Ports 443 and 8443 are checked as TLS and
22 as SSH; add `/tls` or `/ssh` to check another port. Other ports are only reported as open.

| Rating | Meaning |
| --- | --- |
| skull | accepts TLS 1.1, TLS 1.0, SSLv3 or SSH-1, or offers a SHA-1 key exchange |
| warning | modern, but no post-quantum key exchange |
| shield | hybrid post-quantum key exchange (ML-KEM, or `sntrup761` for SSH) |
| ? | open, but some check got no clear answer |

Limits:

- There is no ping. A host counts as up if a scanned port accepts or refuses, so a host that drops
  everything is not listed (`--json` reports it as `no answer`).
- Only key exchange is rated. A shield says nothing about certificates, host keys or ciphers.
- TLS is probed by address without SNI, so a server that needs a name may show `?`.
- The CLI exits 0 when the scan is complete, 1 when results are missing and 2 for bad arguments. A bad rating
  does not change the status.

Tests: `binaric project test` (parsers and rating, after a build) and `test/loopback.sh` (real and hostile
servers on 127.0.0.1; needs go). Compiler issues found on the way are in [FINDINGS.md](FINDINGS.md).
