"""Turns the lines printed by measure.gd into the MEASURED table of TacticsEffects.

    python tools/tactics/summarise.py matches.csv [--table]

A change smaller than twice its standard error could be luck, so the table has 0 for it.
Without --table it prints each change with its standard error, to judge balance by.
"""
import collections
import statistics as st
import sys

NAMES = ["for", "ag", "gfor", "gag", "shots", "shag", "hand", "kick", "won", "high", "lost",
         "frees", "ko%", "poss", "quick", "metres", "energy"]


def main():
    rows = collections.defaultdict(list)
    for line in open(sys.argv[1]):
        parts = line.strip().split(",")
        if len(parts) == len(NAMES) + 1:
            rows[parts[0]].append([float(x) for x in parts[1:]])
    usual = [st.mean(c) for c in zip(*rows["balanced"])]
    # Two balanced teams are the same team, so what each side of theirs did is averaged.
    for a, b in ((0, 1), (2, 3), (4, 5), (8, 10)):
        usual[a] = usual[b] = (usual[a] + usual[b]) / 2
    usual[13] = 50.0
    spread = [st.stdev(c) / len(c) ** 0.5 for c in zip(*rows["balanced"])]
    if "--table" not in sys.argv:
        print(" " * 26 + "  n  margin   se " + "".join(f"{n:>7}" for n in NAMES))
        print(" " * 43 + "".join(f"{u:7.1f}" for u in usual))
    for key, matches in rows.items():
        change = [st.mean(c) - u for c, u in zip(zip(*matches), usual)]
        if "--table" in sys.argv:
            errors = [st.stdev(c) / len(c) ** 0.5 for c in zip(*matches)]
            change = [c if abs(c) > 2 * (e * e + s * s / 2) ** 0.5 else 0.0
                      for c, e, s in zip(change, errors, spread)]
            if key != "balanced":
                print(f'\t"{key}": [{", ".join(f"{c:.1f}" for c in change)}],')
            continue
        margins = [m[0] - m[1] for m in matches]
        error = st.stdev(margins) / len(margins) ** 0.5
        print(f"{key:26}{len(matches):3} {st.mean(margins):+6.1f} {error:4.1f} "
              + "".join(f"{c:+7.1f}" for c in change))


main()
