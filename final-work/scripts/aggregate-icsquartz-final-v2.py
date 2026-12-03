#!/usr/bin/env python3
"""CSEC759 ICSQuartz final evaluation v2: read-only raw evidence audit and analysis.

Usage from the ICSQuartz repository root:
    python3 final-work/scripts/aggregate-icsquartz-final-v2.py

Reads final-work/formal/v2; writes new files under final-work/derived/.
No dependencies beyond Python 3's standard library. Raw evidence is never modified.
"""
from __future__ import annotations

import argparse
import csv
import hashlib
import json
import math
import statistics as st
from collections import defaultdict
from datetime import datetime, timezone
from pathlib import Path

CASES = ("p1", "c1", "v1", "w0", "t1", "t2")
POLICIES = ("b0", "b1", "h1")
SEEDS = tuple(range(1002, 1012))
BUDGET = 120.0
EXPECTED_PARAMS = {"b0": (1, 4), "b1": (2, 1000000), "h1": (4, 4)}


def kv(path: Path) -> dict[str, str]:
    result = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        if "=" in line:
            k, v = line.split("=", 1)
            result[k.strip()] = v.strip()
    return result


def number(x):
    return isinstance(x, (int, float)) and not isinstance(x, bool) and math.isfinite(x)


def runtime(r: dict) -> float | None:
    v = r.get("run_time")
    if isinstance(v, dict) and number(v.get("secs")) and number(v.get("nanos", 0)):
        return v["secs"] + v.get("nanos", 0) / 1e9
    return None


def final_snapshot(path: Path) -> dict:
    """Read a valid last monitor record without parsing the complete multi-GB file."""
    with path.open("rb") as f:
        size = f.seek(0, 2)
        if size == 0:
            raise ValueError("empty statistics file")
        span = min(size, 1024 * 1024)
        f.seek(size - span)
        data = f.read().splitlines()
        if size > span and data:
            data.pop(0)  # potentially partial leading line
    for line in reversed(data):
        try:
            r = json.loads(line)
        except (json.JSONDecodeError, UnicodeDecodeError):
            continue
        if isinstance(r, dict) and number(r.get("executions")) and number(r.get("objectives")):
            return r
    raise ValueError("no valid final statistics record in last MiB")


def first_objective(path: Path):
    with path.open("rb") as f:
        for line in f:
            if b'"objectives"' not in line:
                continue
            try:
                r = json.loads(line)
            except (json.JSONDecodeError, UnicodeDecodeError):
                continue
            if isinstance(r, dict) and number(r.get("objectives")) and r["objectives"] > 0:
                return r
    return None


def custom_counter(r: dict, key: str):
    clients = r.get("client_stats", [])
    active = [c for c in clients if isinstance(c, dict) and c.get("enabled") is True] if isinstance(clients, list) else []
    if len(active) != 1:
        return None, len(active)
    monitor = active[0].get("user_monitor", {})
    entry = monitor.get(key, {}) if isinstance(monitor, dict) else {}
    value = entry.get("value", {}) if isinstance(entry, dict) else {}
    n = value.get("Number") if isinstance(value, dict) else None
    return (n if number(n) else None), 1


def sha256_ok(dir: Path) -> tuple[bool, str]:
    manifest = dir / "checksums.sha256"
    if not manifest.is_file():
        return False, "missing checksums.sha256"
    entries = 0
    for line in manifest.read_text(encoding="utf-8").splitlines():
        if not line.strip():
            continue
        if len(line) < 67 or line[64:66] not in ("  ", " *"):
            return False, "malformed checksums.sha256"
        expected, filename = line[:64], line[66:]
        if any(p in ("", ".", "..") for p in Path(filename).parts) or Path(filename).is_absolute():
            return False, "unsafe checksum file name"
        target = dir / filename
        if not target.is_file():
            return False, f"checksum target absent: {filename}"
        h = hashlib.sha256()
        with target.open("rb") as f:
            for block in iter(lambda: f.read(2 * 1024 * 1024), b""):
                h.update(block)
        if h.hexdigest() != expected:
            return False, f"checksum mismatch: {filename}"
        entries += 1
    if entries < 2:
        return False, "fewer than two checksum entries"
    return True, "ok"


def intstr(value):
    try:
        return int(str(value).strip())
    except (ValueError, TypeError):
        return None


def inspect_run(root: Path, case: str, seed: int, policy: str, main_manifest: dict[str, str] | None):
    d = root / case / f"seed-{seed}" / policy
    row = dict(benchmark=case, seed=seed, policy=policy, valid=0, reason="",
               total_executions="", objectives="", discovered="", first_seen_seconds="",
               first_seen_executions="", monitor_run_time_seconds="", exec_sec="",
               stale_state_raw="", custom_executions_raw="", saved_artifacts="",
               exit_code="", assigned_cpu="", image_id="", checksum_ok=0,
               first_observation_note="Monitor snapshot, not precise crash time")
    issues = []
    if not d.is_dir():
        row["reason"] = "missing policy directory"
        return row
    if main_manifest is None:
        issues.append("missing/invalid benchmark manifest")
    else:
        row["assigned_cpu"] = main_manifest.get("assigned_cpu", "")
        row["image_id"] = main_manifest.get("image_id", "")
    policyfile = d / "policy.txt"
    if not policyfile.is_file():
        issues.append("missing policy.txt")
    else:
        try:
            p = kv(policyfile)
            exp_m, exp_s = EXPECTED_PARAMS[policy]
            if p.get("policy") != policy or intstr(p.get("stale_max_patience")) != exp_m or intstr(p.get("stale_depth_step")) != exp_s:
                issues.append("wrong policy settings")
        except Exception as ex:
            issues.append(f"invalid policy.txt: {str(ex)[:80]}")

    exitfile = d / "exit-code.txt"
    if not exitfile.is_file():
        issues.append("missing exit code")
    else:
        code = intstr(exitfile.read_text(encoding="utf-8"))
        row["exit_code"] = "" if code is None else code
        if code != 124:
            issues.append(f"exit code {code}, expected 124")
    startfile = d / "docker-start-exit-code.txt"
    if not startfile.is_file():
        issues.append("missing Docker start code")
    elif intstr(startfile.read_text(encoding="utf-8")) not in (0, 124):
        issues.append("unexpected Docker start exit code")

    statspath = d / "fuzzer_stats.json"
    if not statspath.is_file():
        issues.append("missing fuzzer_stats.json")
    elif statspath.stat().st_size == 0:
        issues.append("empty fuzzer_stats.json")

    ok, reason = sha256_ok(d)
    row["checksum_ok"] = int(ok)
    if not ok:
        issues.append(reason)

    if statspath.is_file() and statspath.stat().st_size:
        try:
            last = final_snapshot(statspath)
            objective = int(last["objectives"])
            executions = int(last["executions"])
            row["total_executions"] = executions
            row["objectives"] = objective
            row["discovered"] = int(objective > 0)
            row["monitor_run_time_seconds"] = round(runtime(last), 3) if runtime(last) is not None else ""
            row["exec_sec"] = round(last["exec_sec"], 3) if number(last.get("exec_sec")) else ""
            counter, enabled = custom_counter(last, "stale_state_")
            custom, _ = custom_counter(last, "executions_")
            row["stale_state_raw"] = "" if counter is None else counter
            row["custom_executions_raw"] = "" if custom is None else custom
            if enabled != 1:
                issues.append(f"expected one enabled LibAFL client, found {enabled}")
            if executions <= 0:
                issues.append("zero final executions")
            rt = runtime(last)
            if rt is None or rt < 100.0:
                issues.append("monitor runtime under 100s or missing (check 120s completion)")
            if objective > 0:
                first = first_objective(statspath)
                if first is None:
                    issues.append("positive final objectives but no first observation")
                else:
                    t = runtime(first)
                    if t is not None:
                        row["first_seen_seconds"] = round(t, 3)
                    if number(first.get("executions")):
                        row["first_seen_executions"] = int(first["executions"])
            artifacts = d / "crashes"
            if artifacts.is_dir():
                row["saved_artifacts"] = sum(1 for p in artifacts.rglob("*") if p.is_file() and not p.name.startswith("."))
        except (ValueError, OSError, KeyError, TypeError) as ex:
            issues.append(f"statistics parse error: {str(ex)[:120]}")

    row["valid"] = int(len(issues) == 0)
    row["reason"] = "; ".join(issues)
    return row


def wilson(successes, n, z=1.959963984540054):
    if n == 0:
        return (None, None)
    p = successes / n
    den = 1 + z*z/n
    center = (p + z*z/(2*n)) / den
    margin = z / den * math.sqrt(p*(1-p)/n + z*z/(4*n*n))
    return (100*(center-margin), 100*(center+margin))


def avg(xs):
    return round(st.mean(xs), 3) if xs else ""


def med(xs):
    return round(st.median(xs), 3) if xs else ""


def summarize(rows):
    summaries = []
    for case in CASES:
        for policy in POLICIES:
            subset = [r for r in rows if r["benchmark"] == case and r["policy"] == policy]
            good = [r for r in subset if r["valid"]]
            found = [r for r in good if r["discovered"]]
            k, n = len(found), len(good)
            lo, hi = wilson(k, n)
            summaries.append(dict(benchmark=case, policy=policy, valid_runs=n, expected_runs=len(SEEDS),
                                  discovered=k, discovery_pct=round(100*k/n, 1) if n else "",
                                  ci95_low=round(lo, 1) if lo is not None else "",
                                  ci95_high=round(hi, 1) if hi is not None else "",
                                  first_seen_median_s=med([r["first_seen_seconds"] for r in found if r["first_seen_seconds"] != ""]),
                                  budget_capped_mean_monitor_s=avg([min(BUDGET, r["first_seen_seconds"]) if r["discovered"] and r["first_seen_seconds"] != "" else BUDGET for r in good]),
                                  median_exec_sec=med([r["exec_sec"] for r in good if r["exec_sec"] != ""]),
                                  mean_exec_sec=avg([r["exec_sec"] for r in good if r["exec_sec"] != ""]),
                                  mean_reported_stale_counter=avg([r["stale_state_raw"] for r in good if r["stale_state_raw"] != ""]),
                                  total_reported_objectives=sum(r["objectives"] for r in good)))
    paired = []
    for case in CASES:
        for a, b in (("b0", "h1"), ("b1", "h1"), ("b0", "b1")):
            byseed = {(r["seed"], r["policy"]): r for r in rows if r["benchmark"] == case and r["valid"]}
            groups = {"both": 0, "left_only": 0, "right_only": 0, "neither": 0}
            for seed in SEEDS:
                left, right = byseed.get((seed, a)), byseed.get((seed, b))
                if left is None or right is None:
                    continue
                da, db = bool(left["discovered"]), bool(right["discovered"])
                groups["both" if da and db else "left_only" if da else "right_only" if db else "neither"] += 1
            paired.append(dict(benchmark=case, left_policy=a, right_policy=b,
                               matched_seeds=sum(groups.values()), **groups))
    return summaries, paired


def write_csv(path: Path, data: list[dict]):
    with path.open("w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=list(data[0]))
        writer.writeheader()
        writer.writerows(data)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", default="final-work/formal/v2", type=Path,
                        help="Input directory containing case/seed/policy directories")
    parser.add_argument("--out-dir", type=Path, default=None,
                        help="Optional output directory; must not already exist")
    args = parser.parse_args()
    root = args.root.resolve()
    if not root.is_dir():
        parser.error(f"Input results directory does not exist: {root}")
    if args.out_dir:
        out = args.out_dir.resolve()
        out.mkdir(parents=True, exist_ok=False)
    else:
        base = Path("final-work/derived").resolve()
        base.mkdir(parents=True, exist_ok=True)
        stem = datetime.now(timezone.utc).strftime("final-v2-analysis-%Y%m%dT%H%M%SZ")
        out = base / stem
        i = 2
        while out.exists():
            out = base / f"{stem}-{i}"
            i += 1
        out.mkdir()

    rows = []
    errors = []
    image_ids = defaultdict(set)
    for case in CASES:
        for seed in SEEDS:
            d = root / case / f"seed-{seed}"
            manifest = None
            if (d / "manifest.txt").is_file():
                try:
                    manifest = kv(d / "manifest.txt")
                    expected_image = {"p1": "icsquartz-a3-rebuilt:p1", "c1": "icsquartz-a3-rebuilt:c1",
                                      "v1": "icsquartz-a3-rebuilt:v1", "w0": "icsquartz-final:w0-a3",
                                      "t1": "icsquartz-final:t1-a3", "t2": "icsquartz-final:t2-a3"}[case]
                    checks = {"case": case, "seed": str(seed), "budget_seconds": "120", "worker_cores": "1",
                              "network": "bridge", "execution_mode": "parallel6_libafl_affinity",
                              "docker_cpuset": "none", "image_tag": expected_image}
                    for k, value in checks.items():
                        if manifest.get(k) != value:
                            errors.append(f"{case}/{seed}: manifest {k}: expected {value}, got {manifest.get(k)}")
                    if not manifest.get("finish_utc") or not manifest.get("start_utc"):
                        errors.append(f"{case}/{seed}: missing start/finish timestamp")
                    cpu = intstr(manifest.get("assigned_cpu"))
                    if cpu not in range(1, 7):
                        errors.append(f"{case}/{seed}: wrong CPU assignment: {cpu}")
                    image_ids[case].add(manifest.get("image_id", ""))
                except Exception as ex:
                    errors.append(f"{case}/{seed}: invalid manifest: {str(ex)[:100]}")
            else:
                errors.append(f"{case}/{seed}: missing manifest")
            for policy in POLICIES:
                row = inspect_run(root, case, seed, policy, manifest)
                rows.append(row)
                if not row["valid"]:
                    errors.append(f"{case}/{seed}/{policy}: {row['reason']}")
    for case, ids in image_ids.items():
        if len(ids) != 1 or "" in ids:
            errors.append(f"{case}: multiple/missing container image IDs across seeds: {sorted(ids)}")

    summary, paired = summarize(rows)
    write_csv(out / "all-runs.csv", rows)
    write_csv(out / "benchmark-policy-summary.csv", summary)
    write_csv(out / "paired-seeds.csv", paired)
    (out / "audit-issues.txt").write_text("\n".join(errors) + ("\n" if errors else "PASS: no audit issues\n"), encoding="utf-8")
    complete = len(errors) == 0 and sum(int(r["valid"]) for r in rows) == 180
    (out / "audit.json").write_text(json.dumps({
        "source_root": str(root), "expected_runs": 180, "valid_runs": sum(int(r["valid"]) for r in rows),
        "problems": len(errors), "complete": complete,
        "methods": "120s cap; one worker; primary seeds 1002-1011; first objective = earliest monitor snapshot with objectives>0",
        "warnings": ["Objectives have not been classified as unique vulnerabilities.",
                     "First-seen times are monitor observations, not exact crash timestamps.",
                     "Reported stale counters are feedback-monitor values, not global reset rates.",
                     "B1/H1 differ in maximum patience as well as depth step."],
    }, indent=2) + "\n", encoding="utf-8")

    print("=== CSEC759 FINAL PRIMARY DATASET AUDIT ===")
    print(f"Expected: 180; valid: {sum(int(r['valid']) for r in rows)}; issues: {len(errors)}")
    print("STATUS:", "COMPLETE — ready for interpretation" if complete else "INCOMPLETE — review audit-issues.txt before formal conclusions")
    print("\n=== OBJECTIVE DISCOVERY BY BENCHMARK (n=10 expected per cell) ===")
    print(f"{'Case':<6} {'B0':>10} {'B1':>10} {'H1':>10}")
    for case in CASES:
        fields = []
        for policy in POLICIES:
            s = next(s for s in summary if s["benchmark"] == case and s["policy"] == policy)
            fields.append(f"{s['discovered']}/{s['valid_runs']}".rjust(10))
        print(f"{case:<6} " + " ".join(fields))
    print("\n=== MEAN BUDGET-CAPPED FIRST-OBSERVED TIME (seconds; nondetection assigned 120) ===")
    print(f"{'Case':<6} {'B0':>10} {'B1':>10} {'H1':>10}")
    for case in CASES:
        vals = []
        for policy in POLICIES:
            s = next(s for s in summary if s["benchmark"] == case and s["policy"] == policy)
            vals.append(str(s["budget_capped_mean_monitor_s"]).rjust(10))
        print(f"{case:<6} " + " ".join(vals))
    print("\nPaired comparisons, CI95, throughput and counter summaries saved as CSV.")
    print("Interpret discovery as *unclassified objective detection* until crash verification.")
    print("Data written to:", out)
    if errors:
        print("First audit issues:")
        for e in errors[:12]:
            print(" -", e)
        if len(errors) > 12:
            print(f" - ... and {len(errors)-12} more (see audit-issues.txt)")
    return 0 if complete else 1


if __name__ == "__main__":
    raise SystemExit(main())
