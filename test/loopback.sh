#!/bin/bash
# SPDX-FileCopyrightText: 2026 Creative Artistic Technology Camp
# SPDX-License-Identifier: MIT
# Runs dist/agape against one loopback server per rating, plus real openssl and sshd if installed.
# Needs go. Touches 127.0.0.1 only.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
AGAPE=${AGAPE:-dist/agape}
T=$(mktemp -d); PIDS=()
trap 'kill "${PIDS[@]}" 2>/dev/null; wait 2>/dev/null; rm -rf "$T"' EXIT
(cd test/servers && go build -o "$T/servers" main.go) || exit 1
"$T/servers" > "$T/ports" & PIDS+=($!)
for _ in $(seq 50); do grep -q ready "$T/ports" && break; sleep 0.1; done
free_port() { python3 -Ic 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1])'; }
if command -v openssl >/dev/null; then
  openssl req -x509 -newkey rsa:2048 -nodes -keyout "$T/k.pem" -out "$T/c.pem" -subj /CN=t -days 1 2>/dev/null
  for v in "ossl_13" "ossl_12 -tls1_2" "ossl_10 -tls1 -cipher ALL:@SECLEVEL=0"; do
    set -- $v; p=$(free_port); n=$1; shift
    openssl s_server -accept "127.0.0.1:$p" -key "$T/k.pem" -cert "$T/c.pem" -quiet "$@" >/dev/null 2>&1 </dev/null & PIDS+=($!)
    echo "$n $p" >> "$T/ports"
  done
fi
if [ -x /usr/sbin/sshd ]; then
  ssh-keygen -q -t ed25519 -N '' -f "$T/hk"
  for v in "sshd_default" "sshd_classic -oKexAlgorithms=curve25519-sha256" "sshd_sha1 -oKexAlgorithms=diffie-hellman-group14-sha1"; do
    set -- $v; p=$(free_port); n=$1; shift
    /usr/sbin/sshd -D -e -f /dev/null -h "$T/hk" -p "$p" -oListenAddress=127.0.0.1 -oPidFile=none "$@" 2>"$T/$n.log" & PIDS+=($!)
    echo "$n $p" >> "$T/ports"
  done
fi
sleep 1
expect() { # name rating text
  local port kind; port=$(awk -v n="$1" '$1==n{print $2}' "$T/ports"); [ -n "$port" ] || return 0
  case $1 in tls*|ossl*) kind=/tls;; ssh*) kind=/ssh;; *) kind=;; esac
  local out; out=$(timeout 40 "$AGAPE" 127.0.0.1 -p "$port$kind" --json 2>/dev/null)
  if python3 -Ic 'import json,sys
p=json.loads(sys.argv[1])["ports"][0]; sys.exit(not(p["rating"]==sys.argv[2] and sys.argv[3] in p["detail"]))' "$out" "$2" "$3" 2>/dev/null
  then echo "ok   $1"; else echo "FAIL $1: want $2 '$3', got $out"; fi
}
while IFS='|' read -r n r d; do expect "$n" "$r" "$d" & JOBS+=($!); done <<'CASES' > "$T/results"
tls_pq|shield|TLS1.3 X25519MLKEM768
tls_13|warning|TLS1.3, no PQC
tls_12|warning|TLS1.2, no PQC
tls_11|skull|accepts TLS1.1
tls_10pq|skull|accepts TLS1.0 TLS1.1
tls_10only|skull|accepts TLS1.0
tls_ssl3|skull|accepts SSLv3
tls_legacyhang|unknown|legacy check incomplete
tls_silent|unknown|no usable TLS reply
tls_http|unknown|no usable TLS reply
ssh_mlkem|shield|SSH-2.0-good
ssh_plain|warning|no PQC
ssh_sha1|skull|SHA-1
ssh_v1|skull|SSH-1
ssh_escape|warning|SSH-2.0-?[31m??evil
ssh_trickle|unknown|no usable SSH reply
ssh_flood|unknown|no usable SSH reply
plain|unrated|
ossl_13|warning|TLS1.3, no PQC
ossl_12|warning|TLS1.2, no PQC
ossl_10|skull|accepts TLS1.0
sshd_default|shield|PQC key exchange
sshd_classic|warning|no PQC
sshd_sha1|skull|SHA-1
CASES
wait "${JOBS[@]}"
sort -k2 "$T/results"
n=$(grep -c '^ok' "$T/results"); f=$(grep -c '^FAIL' "$T/results"); s=$((24 - n - f))
echo "$n passed, $f failed, $s skipped"
x=0
status() { # name wanted-status stdout-file, then arguments
  local n=$1 w=$2 o=$3 got; shift 3; timeout 40 "$AGAPE" "$@" >"$o" 2>/dev/null; got=$?
  if [ "$got" = "$w" ]; then echo "ok   exit_$n"; else echo "FAIL exit_$n: want $w, got $got"; x=1; fi
}
status usage 2 /dev/null nonsense
status complete 0 /dev/null 127.0.0.1-127.0.0.9 -p 1
status cut_short 1 /dev/full 127.0.0.1-127.0.0.9 -p 1 --json
status last_write 1 /dev/full 127.0.0.1 -p 1 --json
[ "$f" -eq 0 ] && [ "$n" -gt 0 ] && [ "$x" -eq 0 ]
