#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
#
# Compare LibreLane synthesis recipes (SYNTH_STRATEGY) before a full harden.
#
#   tools/synth_explore.sh synth                  stage 1: all recipes, synthesis + timing only
#   tools/synth_explore.sh route "AREA 0" "AREA 3"  stage 2: each recipe up to global routing
#   tools/synth_explore.sh summary                 stage 2 table again
#
# Run from anywhere; it works in the repository root. Needs the venv with
# librelane==3.1.0.dev4 and Docker, as for a normal harden.
set -euo pipefail
cd "$(dirname "$0")/.."

PDK=ihp-sg13cmos5l
LL="python -m librelane --docker-no-tty --dockerized --pdk $PDK"

./tt/tt_tool.py --create-user-config --pdk "$PDK" >/dev/null

case "${1:-}" in
synth)
    # SynthesisExploration runs only synthesis and timing, so the project's
    # power-grid steps (which hook into a later step) are dropped from a copy
    # of the config for this flow.
    python3 - <<'PY'
import json
c = json.load(open("src/config_merged.json"))
c["meta"] = {"flow": "SynthesisExploration"}
json.dump(c, open("src/config_synthx.json", "w"), indent=2)
PY
    rm -rf runs/synthx
    mkdir -p runs/synthx   # LibreLane requires the folder to exist
    $LL --run-tag synthx --force-run-dir runs/synthx --flow SynthesisExploration src/config_synthx.json
    echo
    echo "Table saved in runs/synthx/summary.rpt"
    ;;
route)
    shift
    [ $# -gt 0 ] || { echo "give one or more strategies, e.g. \"AREA 0\" \"DELAY 3\""; exit 1; }
    for s in "$@"; do
        tag="grt_${s// /_}"
        rm -rf "runs/$tag"
        mkdir -p "runs/$tag"
        echo "=== $s -> runs/$tag"
        $LL --run-tag "$tag" --force-run-dir "runs/$tag" -T OpenROAD.GlobalRouting \
            -c "SYNTH_STRATEGY=$s" src/config_merged.json || echo "!!! $s stopped with an error, see runs/$tag/flow.log"
    done
    python3 tools/synth_explore_summary.py runs/grt_*/ | tee runs/grt_summary.txt
    ;;
summary)
    python3 tools/synth_explore_summary.py runs/grt_*/ | tee runs/grt_summary.txt
    ;;
*)
    sed -n '4,10p' "$0"; exit 1 ;;
esac
