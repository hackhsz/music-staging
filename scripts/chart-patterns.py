#!/usr/bin/env python3
"""Lay the songs' floor charts from the pattern library.

    python scripts/chart-patterns.py                          every song, easy, normal and hard
    python scripts/chart-patterns.py do-you-read-me --check   report only
    python scripts/chart-patterns.py our-hearts --difficulties hard --seed 7

Each song is a folder under Shared/Music/Songs (see music/songfile.py). A rerun keeps a chart's
seed, overrides and highway steps, so a chart only changes when the library, the sets or the tier
dials do. --reseed draws a new seed.
"""

import argparse
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from music import patterns, songfile  # noqa: E402

def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("songs", nargs="*", help="song ids; every song when none")
    parser.add_argument("--difficulties", default=",".join(patterns.TIERS), help="comma-separated")
    parser.add_argument("--seed", type=int)
    parser.add_argument("--reseed", action="store_true")
    parser.add_argument("--check", action="store_true", help="report, write nothing")
    args = parser.parse_args()
    difficulties = [name.strip() for name in args.difficulties.split(",") if name.strip()]

    for name in difficulties:
        if name not in patterns.TIERS:
            parser.error("unknown difficulty %r" % name)

    library = patterns.Library()
    folders = songfile.folders()

    if args.songs:
        wanted = {songfile.folder_name(song) for song in args.songs}
        folders = [folder for folder in folders if os.path.basename(folder) in wanted]

        if len(folders) != len(wanted):
            parser.error("no song folder for some of %s" % ", ".join(args.songs))

    failures = sum(
        patterns.chart_song(library, folder, difficulties, args.seed, args.reseed, check_only=args.check)
        for folder in folders
    )

    if failures:
        raise SystemExit("\n%d unfair step(s); those charts were not written." % failures)


if __name__ == "__main__":
    sys.exit(main())
