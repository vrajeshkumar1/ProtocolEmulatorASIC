#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
"""Summarise partial LibreLane runs (stopped after global routing) so that
synthesis recipes can be compared on how much wiring they need.
Timing comes from the SynthesisExploration table, not from here.

Usage: python3 tools/synth_explore_summary.py runs/grt_*
Reads only log and metric files inside each run folder.
"""
import glob
import json
import os
import re
import sys


def one(pattern):
    hits = sorted(glob.glob(pattern))
    return hits[-1] if hits else None


def read(path):
    try:
        with open(path, errors="replace") as f:
            return f.read()
    except (OSError, TypeError):
        return ""


def synth_area(run):
    m = re.search(r"Chip area for module .*?:\s*([\d.]+)",
                  read(one(os.path.join(run, "*-yosys-synthesis/reports/stat.rpt"))))
    return float(m.group(1)) if m else None


def strategy(run):
    try:
        cfg = json.load(open(os.path.join(run, "resolved.json")))
        return cfg.get("SYNTH_STRATEGY")
    except (OSError, ValueError):
        return None


def placed_wire(run):
    st = one(os.path.join(run, "*-openroad-detailedplacement/state_out.json"))
    try:
        m = json.load(open(st))["metrics"]
        return m.get("route__wirelength__estimated"), m.get("design__instance__area__stdcell")
    except (OSError, ValueError, TypeError, KeyError):
        return None, None


def hold_buffers(run):
    m = re.search(r"Inserted (\d+) hold buffers",
                  read(one(os.path.join(run, "*-openroad-resizertimingpostcts/*.log"))))
    return int(m.group(1)) if m else None


def grt(run):
    log = read(one(os.path.join(run, "*-openroad-globalrouting/*.log")))
    rep = log.split("Final congestion report")[-1] if "Final congestion report" in log else ""
    over = {}
    for l in rep.splitlines():
        m = re.match(r"^(Metal\d|TopMetal\d|Total)\s+\d+\s+\d+\s+([\d.]+)%\s+\d+\s*/\s*\d+\s*/\s*(\d+)", l)
        if m:
            over[m.group(1)] = (float(m.group(2)), int(m.group(3)))
    wl = re.findall(r"Total wirelength:\s*(\d+)", log)
    return over, int(wl[-1]) if wl else None


rows = []
for run in sys.argv[1:]:
    hb = hold_buffers(run)
    over, wl = grt(run)
    pw, area = placed_wire(run)
    rows.append([
        strategy(run) or os.path.basename(run),
        f"{synth_area(run):,.0f}" if synth_area(run) else "-",
        f"{area:,.0f}" if area else "-",
        f"{pw/1e6:.2f} m" if pw else "-",
        str(hb) if hb is not None else "-",
        f"{wl/1e6:.2f} m" if wl else "-",
        " / ".join(str(over.get(k, ("", "-"))[1]) for k in ("Metal2", "Metal3", "Metal4")),
        str(over.get("Total", ("", "-"))[1]),
    ])

head = ["Strategy", "Synth area um2", "Cell area um2", "Placed wire", "Hold bufs", "GRT wire", "Overflow M2/M3/M4", "Overflow total"]
w = [max(len(str(r[i])) for r in rows + [head]) for i in range(len(head))]
for r in [head] + rows:
    print("  ".join(str(c).ljust(w[i]) for i, c in enumerate(r)))
