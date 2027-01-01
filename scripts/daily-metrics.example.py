#!/usr/bin/env python3
"""
Zero-token daily engineering & token metrics reporter template.
Generates <workspace>/workspace/reports/daily/<YYYY-MM-DD>.md covering:
  1. Codex token usage & auto-compaction trends (last 3 days)
  2. Task delivery & accuracy metrics
  3. Git reverts & "fix-A-break-B" consecutive fix(scope) alerts
  4. QA bot execution stats
  5. Conditional reflection trigger (REFLECT_TRIGGER=NEEDED|NONE)

Usage:
  python3 scripts/daily-metrics.example.py \
    --workspace /path/to/workspace \
    --repos backend-repo,frontend-repo \
    --base-branch origin/main \
    --date 2026-12-30
"""
import argparse
import glob
import json
import os
import re
import subprocess
from collections import defaultdict
from datetime import datetime, timedelta, timezone

CST = timezone(timedelta(hours=8))


def parse_args():
    default_date = (datetime.now(CST) - timedelta(days=1)).strftime("%Y-%m-%d")
    p = argparse.ArgumentParser(description="Generate zero-token daily metrics report")
    p.add_argument("--workspace", default=os.environ.get("PROJECT_WORKSPACE", os.getcwd()))
    p.add_argument("--repos", default=os.environ.get("PROJECT_REPOS", ""), help="Comma-separated sub-repo names")
    p.add_argument("--base-branch", default=os.environ.get("PROJECT_BASE_REF", "origin/main"))
    p.add_argument("--date", default=default_date, help="Target date YYYY-MM-DD (default: yesterday)")
    p.add_argument("--stdout-only", action="store_true")
    return p.parse_args()


def classify_role(cwd):
    low = cwd.lower()
    if "/bots/" in low and ("deploy" in low or "jenkins" in low):
        return "deploy-bot"
    if "/bots/" in low and "log" in low:
        return "log-bot"
    if "/bots/" in low and ("qa" in low or "test" in low):
        return "qa-bot"
    if "/bots/" in low and "bug" in low:
        return "triage-bot"
    return "dev/worker"


def scan_codex_sessions(target_dates):
    by_day = defaultdict(list)
    utc_dirs = set()
    for d in target_dates:
        dt = datetime.strptime(d, "%Y-%m-%d")
        for delta in (-1, 0, 1):
            utc_dirs.add((dt + timedelta(days=delta)).strftime("%Y/%m/%d"))

    seen = set()
    for ud in sorted(utc_dirs):
        for fp in sorted(glob.glob(os.path.expanduser(f"~/.codex/sessions/{ud}/*.jsonl"))):
            if fp in seen:
                continue
            seen.add(fp)
            ts = cwd = model = ""
            tot_in = peak = turns = comp = sleeps = 0
            mtime = datetime.fromtimestamp(os.path.getmtime(fp), CST)
            try:
                with open(fp, "r", errors="ignore") as f:
                    for line in f:
                        if '"type":"compacted"' in line:
                            comp += 1
                        if "sleep " in line and '"function_call"' in line:
                            sleeps += 1
                        try:
                            obj = json.loads(line)
                        except Exception:
                            continue
                        if not ts and obj.get("timestamp"):
                            ts = obj["timestamp"]
                        t = obj.get("type")
                        if t == "session_meta":
                            cwd = obj.get("payload", {}).get("cwd", "") or cwd
                        elif t == "turn_context":
                            model = obj.get("payload", {}).get("model", "") or model
                        elif t == "event_msg" and obj.get("payload", {}).get("type") == "token_count":
                            info = obj["payload"].get("info") or {}
                            tot = info.get("total_token_usage") or {}
                            last = info.get("last_token_usage") or {}
                            if tot:
                                tot_in = max(tot_in, tot.get("input_tokens", 0))
                            if last:
                                peak = max(peak, last.get("input_tokens", 0))
                                turns += 1
            except Exception:
                continue
            if tot_in == 0 or not ts:
                continue
            dt_cst = datetime.fromisoformat(ts.replace("Z", "+00:00")).astimezone(CST)
            day_str = dt_cst.strftime("%Y-%m-%d")
            if day_str not in target_dates:
                continue
            by_day[day_str].append({
                "dt": dt_cst, "mtime": mtime,
                "dur_min": max(0.0, (mtime - dt_cst).total_seconds() / 60.0),
                "role": classify_role(cwd), "model": model,
                "in": tot_in, "peak": peak, "turns": turns, "comp": comp, "sleeps": sleeps,
            })
    return by_day


def scan_git(workspace, repos, base_branch, target_date):
    since = f"{target_date} 00:00:00 +0800"
    until = f"{target_date} 23:59:59 +0800"
    reverts = []
    fix_clusters = []
    summary = {}
    for repo in repos:
        rp = os.path.join(workspace, repo)
        if not os.path.isdir(rp):
            continue
        merges = subprocess.run(
            ["git", "-C", rp, "log", base_branch, f"--since={since}", f"--until={until}", "--merges", "--oneline"],
            capture_output=True, text=True
        ).stdout.splitlines()
        commits = subprocess.run(
            ["git", "-C", rp, "log", base_branch, f"--since={since}", f"--until={until}", "--no-merges", "--format=%h|%ad|%s", "--date=format:%H:%M"],
            capture_output=True, text=True
        ).stdout.splitlines()
        summary[repo] = {"merges": len(merges), "commits": len(commits)}
        scope_fixes = defaultdict(list)
        for line in commits:
            parts = line.split("|", 2)
            if len(parts) != 3:
                continue
            sha, hm, subj = parts
            if re.search(r"\brevert\b|回滚|撤销", subj, re.I):
                reverts.append((repo, sha, hm, subj))
            m = re.match(r"^fix\(([^)]+)\):", subj)
            if m:
                scope_fixes[m.group(1)].append((sha, hm, subj))
        for scope, items in scope_fixes.items():
            if len(items) >= 3:
                fix_clusters.append((repo, scope, items))
    return summary, reverts, fix_clusters


def main():
    args = parse_args()
    repos = [r.strip() for r in args.repos.split(",") if r.strip()]
    dt0 = datetime.strptime(args.date, "%Y-%m-%d")
    recent_dates = [(dt0 - timedelta(days=i)).strftime("%Y-%m-%d") for i in (2, 1, 0)]

    by_day = scan_codex_sessions(set(recent_dates))
    git_summary, reverts, fix_clusters = scan_git(args.workspace, repos, args.base_branch, args.date)

    day_sessions = by_day.get(args.date, [])
    qa_sessions = [r for r in day_sessions if r["role"] == "qa-bot"]
    qa_over_100 = [r for r in qa_sessions if r["turns"] > 100]

    triggers = []
    if reverts:
        triggers.append(f"reverts={len(reverts)}")
    if fix_clusters:
        triggers.append(f"fix_clusters={len(fix_clusters)}")
    if qa_over_100:
        triggers.append(f"qa_over_100={len(qa_over_100)}")
    reflect = "NEEDED" if triggers else "NONE"

    lines = [
        f"# Daily Engineering & Token Metrics ({args.date})",
        "",
        "| Date | Sessions | Total Input (M) | Avg/Session (M) | Peak Ctx (k) | Compacted | Sleep |",
        "|---|---:|---:|---:|---:|---:|---:|",
    ]
    for d in recent_dates:
        rs = by_day.get(d, [])
        if not rs:
            lines.append(f"| {d} | 0 | 0.00 | 0.00 | 0.0 | 0 | 0 |")
            continue
        ti = sum(r["in"] for r in rs)
        lines.append(
            f"| {d} | {len(rs)} | {ti/1e6:.2f} | {ti/len(rs)/1e6:.2f} | "
            f"{max(r['peak'] for r in rs)/1e3:.1f} | {sum(r['comp'] for r in rs)} | {sum(r['sleeps'] for r in rs)} |"
        )

    lines += [
        "",
        f"- **Reverts**: {len(reverts)}",
        f"- **Consecutive `fix(scope)` >= 3 alerts**: {len(fix_clusters)}",
        f"- **QA bot runs**: {len(qa_sessions)} (over 100 turns: {len(qa_over_100)})",
        f"- **REFLECT_TRIGGER**: `{reflect}`" + (f" ({'; '.join(triggers)})" if triggers else " (0 extra tokens)"),
    ]
    report = "\n".join(lines) + "\n"
    if not args.stdout_only:
        out_dir = os.path.join(args.workspace, "workspace", "reports", "daily")
        os.makedirs(out_dir, exist_ok=True)
        out_path = os.path.join(out_dir, f"{args.date}.md")
        with open(out_path, "w", encoding="utf-8") as f:
            f.write(report)
        print(f"REPORT_WRITTEN={out_path}")
    print(f"SUMMARY {args.date}: sessions={len(day_sessions)} reverts={len(reverts)} fix_clusters={len(fix_clusters)} qa={len(qa_sessions)} reflect={reflect}")


if __name__ == "__main__":
    main()
