#!/usr/bin/env python3
"""Summarise monthly JSON files from a local stats directory."""

import argparse
import collections
import datetime
import json
import sys
from pathlib import Path

ACTIONS = ("copy_link", "copy_image", "share", "dl_png", "dl_webp", "dl_gif")


def load(months, stats_dir):
    root = Path(stats_dir)
    if not root.is_dir():
        sys.exit("Supply a readable stats directory")
    counts = {}
    for month in months:
        path = root / f"{month}.json"
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
        except FileNotFoundError:
            continue
        except (ValueError, OSError):
            sys.exit(f"Cannot read {path.name}")
        if not isinstance(data, dict) or any(
            key.count("|") != 3 or type(n) is not int or n < 0
            for key, n in data.items()
        ):
            sys.exit(f"Invalid counts in {path.name}")
        counts.update(data)
    return counts


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--days", type=int, default=28)
    ap.add_argument("--page")
    ap.add_argument("--stats-dir", required=True,
                    help="local folder containing monthly JSON files")
    args = ap.parse_args()

    if not 1 <= args.days <= 3650:
        ap.error("--days must be between 1 and 3650")
    today = datetime.date.today()
    first = today - datetime.timedelta(days=args.days - 1)
    months = sorted({(first + datetime.timedelta(days=i)).strftime("%Y-%m") for i in range(args.days)})
    rows = []
    for key, n in load(months, args.stats_dir).items():
        day, page, event, source = key.split("|")
        if first.isoformat() <= day <= today.isoformat() and page != "probe" and (not args.page or page == args.page):
            rows.append((day, page, event, source, n))
    if not rows:
        print(f"No counted events in the last {args.days} days.")
        return

    def table(title, pairs, limit=15):
        print(f"\n{title}")
        for label, n in pairs.most_common(limit):
            print(f"  {n:6d}  {label}")

    arrivals = [r for r in rows if r[2] in ("view", "read")]
    table("Visits by where they came from", collections.Counter({s: sum(r[4] for r in arrivals if r[3] == s)
                                                                   for s in {r[3] for r in arrivals}}))
    table("Most visited pages", collections.Counter({p: sum(r[4] for r in arrivals if r[1] == p)
                                                                   for p in {r[1] for r in arrivals}}))
    acts = [r for r in rows if r[2] in ACTIONS]
    if acts:
        table("Actions", collections.Counter({e: sum(r[4] for r in acts if r[2] == e)
                                                            for e in {r[2] for r in acts}}))
        table("Pages with the most actions", collections.Counter({p: sum(r[4] for r in acts if r[1] == p)
                                                         for p in {r[1] for r in acts}}))
    print(f"\n{sum(r[4] for r in rows)} counted events, {args.days} days. Totals only: nothing about any visitor is stored.")


if __name__ == "__main__":
    main()
