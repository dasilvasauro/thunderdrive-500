#!/usr/bin/env python3
"""THUNDERDRIVE 500 - procedural texture generator.

Usage:
    python3 tools/textures/gen_textures.py            # everything
    python3 tools/textures/gen_textures.py backdrops  # one or more groups

Groups: backdrops, scenery, brands, ui.  All randomness uses fixed seeds, so the
output is deterministic.  Writes PNGs + README.md into assets/textures/.
"""
import os
import sys
import json

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import common  # noqa: E402

GROUPS = ["backdrops", "scenery", "brands", "ui", "car_uv"]
TOPS_FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), ".backdrop_tops.json")


def main(argv):
    groups = argv or GROUPS
    tops = {}
    if os.path.exists(TOPS_FILE):
        tops = json.load(open(TOPS_FILE))
    for g in groups:
        mod = __import__(g)
        res = mod.run()
        if g == "backdrops":
            tops.update(res)
            json.dump(tops, open(TOPS_FILE, "w"), indent=1)
    import readme
    readme.write(tops)


if __name__ == "__main__":
    main(sys.argv[1:])
