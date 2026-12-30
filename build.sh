#!/bin/bash
# SPDX-FileCopyrightText: 2026 Creative Artistic Technology Camp
# SPDX-License-Identifier: MIT
# Builds dist/agape (native CLI) and dist/agape-ui (single-file GUI).
# Overrides: COPPER_LIB (Copper cells), BINARIC, BINARIC_UI (tools)
# Signing: set both SIGN_KEY (a .bkey.json path or env:VAR) and SIGN_PUB (the matching .bpub.json).
# This signs the .bnr, and the packed GUI then only runs a bundle signed by that key.
# dist/agape and the outer dist/agape-ui file are not signed.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
COPPER_LIB=${COPPER_LIB:-../binaric-copper/lib}
BINARIC=${BINARIC:-binaric}
BINARIC_UI=${BINARIC_UI:-binaric-ui}
SIGN_KEY=${SIGN_KEY:-}
SIGN_PUB=${SIGN_PUB:-}
if [ "${SIGN_KEY:+set}" != "${SIGN_PUB:+set}" ]; then
  echo "build.sh: set both SIGN_KEY and SIGN_PUB, or neither" >&2; exit 1
fi
S=.build/store
mkdir -p dist .build
rm -rf "$S"; mkdir "$S"
run() { "$@" > .build/log 2>&1 || { echo "build.sh: failed: $*" >&2; tail -n 20 .build/log >&2; exit 1; }; }
for d in lib test "$COPPER_LIB" ui; do run "$BINARIC" project import-dir "$d" --store "$S"; done
run "$BINARIC" compile app/agape.sexpr --store "$S" -o dist/agape
run "$BINARIC" store put app/agape_ui.sexpr --name agape_ui --store "$S"
run "$BINARIC" store export agape_ui --store "$S" -o dist/agape_ui.bnr
trust=()
if [ -n "$SIGN_KEY" ]; then
  run "$BINARIC" bundle sign dist/agape_ui.bnr --key "$SIGN_KEY"
  trust=(--trust "$SIGN_PUB" --require-signed)
  run "$BINARIC" bundle verify dist/agape_ui.bnr "${trust[@]}"
fi
run "$BINARIC_UI" pack dist/agape_ui.bnr -o dist/agape-ui --root agape_ui --title "Agape Scanner" \
  --allow-net any --allow-sched --fuel unlimited "${trust[@]}"
ls -l dist
