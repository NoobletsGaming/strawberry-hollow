"""Summarize chibi_contact_baseline.gd JSONL without third-party packages."""

import argparse
import collections
import json
import math


def distance(a, b):
    return math.sqrt(sum((x - y) ** 2 for x, y in zip(a, b)))


def summarize(path):
    groups = collections.defaultdict(list)
    with open(path, encoding="utf-8") as source:
        for line in source:
            row = json.loads(line)
            key = (row["surface"], row["speed_requested"], row["mode"], row["trace"])
            groups[key].append(row)
    results = []
    for key, rows in sorted(groups.items()):
        surface, speed, mode, trace = key
        # Exclude initial acceleration and case transitions for steady comparisons.
        if trace == "steady":
            rows = [r for r in rows if 30 <= r["tick"] <= 78]
        counts = collections.Counter()
        worst = None
        previous = {}
        drift_max = 0.0
        for row in rows:
            feet = row["feet"]
            counts["frames"] += 1
            if all(f["expected"] in ("stance", "idle") for f in feet.values()):
                counts["nominal_double_support"] += 1
                if all(f["token"] and f["weight"] >= 0.95 for f in feet.values()):
                    counts["double_loaded"] += 1
            for slot, foot in feet.items():
                counts["limb_samples"] += 1
                loaded = bool(foot["token"] and foot["weight"] >= 0.95)
                expected = foot["expected"]
                counts["expected_" + expected] += 1
                if loaded:
                    counts["loaded"] += 1
                    if expected == "swing":
                        counts["loaded_nominal_swing"] += 1
                    if expected == "free":
                        counts["loaded_nominal_free"] += 1
                    if "error_m" in foot:
                        error = foot["error_m"]
                        if worst is None or error > worst["error_m"]:
                            worst = {"error_m": error, "tick": row["tick"], "slot": slot}
                if expected in ("stance", "idle") and "support_local_position" in foot:
                    prev = previous.get(slot)
                    if prev is not None and prev[0] == row["tick"] - 1:
                        drift_max = max(drift_max, distance(prev[1], foot["support_local_position"]))
                    previous[slot] = (row["tick"], foot["support_local_position"])
                else:
                    previous.pop(slot, None)
        results.append({"surface": surface, "requested_speed": speed, "mode": mode,
                        "trace": trace, "counts": dict(counts), "worst_loaded": worst,
                        "max_nominal_stance_step_drift_m": drift_max})
    return results


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("samples")
    args = parser.parse_args()
    print(json.dumps(summarize(args.samples), indent=2))
