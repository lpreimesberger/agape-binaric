#!/bin/bash
# SPDX-FileCopyrightText: 2026 Creative Artistic Technology Camp
# SPDX-License-Identifier: MIT
# Builds dist/agape (native CLI) and dist/agape-ui (single-file GUI).
# Overrides: COPPER_LIB (Copper cells), BINARIC, BINARIC_UI (tools)
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
COPPER_LIB=${COPPER_LIB:-../binaric-copper/lib}
BINARIC=${BINARIC:-binaric}
BINARIC_UI=${BINARIC_UI:-binaric-ui}
S=.build/store
mkdir -p dist .build
rm -rf "$S"; mkdir "$S"
run() { "$@" > .build/log 2>&1 || { echo "build.sh: failed: $*" >&2; tail -n 20 .build/log >&2; exit 1; }; }
for d in lib test "$COPPER_LIB" ui; do run "$BINARIC" project import-dir "$d" --store "$S"; done
run "$BINARIC" compile app/agape.sexpr --store "$S" -o dist/agape
run "$BINARIC" store put app/agape_ui.sexpr --name agape_ui --store "$S"
run "$BINARIC" store export agape_ui --store "$S" -o dist/agape_ui.bnr
run "$BINARIC_UI" pack dist/agape_ui.bnr -o dist/agape-ui --root agape_ui --title "Agape Scanner" \
  --allow-net any --allow-sched --fuel unlimited
ls -l dist
