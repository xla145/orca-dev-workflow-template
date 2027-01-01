#!/usr/bin/env bash
# 1-second zero-token git diff ratchet.
# Blocks:
#   1) Environment branch backflow (dev/test/prod merged into feature branch)
#   2) Feature branch behind latest base_ref (BASE-BEHIND)
#   3) Forbidden Java JDBC / inline SQL annotations in added non-test Java lines
#   4) Potential hardcoded Bearer/token secrets in added lines
# Usage: diff-ratchet.sh <repo_or_worktree_path> [base_ref]
set -euo pipefail

repo="${1:-.}"
base_ref="${2:-}"

if ! git -C "$repo" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo "RATCHET ERROR: not a git worktree: $repo" >&2
  exit 2
fi

fail=0

# 1. Environment branch backflow guard & base-branch sync guard
cur_branch=$(git -C "$repo" rev-parse --abbrev-ref HEAD 2>/dev/null || echo "HEAD")
if [ -n "$base_ref" ] && git -C "$repo" rev-parse --verify "$base_ref" >/dev/null 2>&1; then
  bad_merges=$(git -C "$repo" log --merges --oneline "${base_ref}..HEAD" | grep -iE "branch '(origin/)?(dev|test|prod)'|Merge (remote-tracking )?branch '(origin/)?(dev|test|prod)'" || true)
  if [ -n "$bad_merges" ]; then
    echo "BLOCKER [BRANCH]: detected forbidden env branch merge into $cur_branch:"
    echo "$bad_merges" | head -n 5
    fail=1
  fi
  if ! git -C "$repo" merge-base --is-ancestor "$base_ref" HEAD; then
    behind_cnt=$(git -C "$repo" rev-list --count "HEAD..${base_ref}" 2>/dev/null || echo "?")
    echo "BLOCKER [BASE-BEHIND]: $cur_branch is behind $base_ref by $behind_cnt commit(s). Merge latest $base_ref into $cur_branch first."
    fail=1
  fi
fi

diff_java=$(
  if [ -n "$base_ref" ] && [ -z "$(git -C "$repo" status --porcelain)" ]; then
    git -C "$repo" diff -U0 "${base_ref}...HEAD" -- '*.java'
  else
    { git -C "$repo" diff -U0 --cached -- '*.java'; git -C "$repo" diff -U0 -- '*.java'; }
  fi
)

diff_all=$(
  if [ -n "$base_ref" ] && [ -z "$(git -C "$repo" status --porcelain)" ]; then
    git -C "$repo" diff -U0 "${base_ref}...HEAD"
  else
    { git -C "$repo" diff -U0 --cached; git -C "$repo" diff -U0; }
  fi
)

# 2. Java JDBC / inline SQL annotation redline (added non-comment, non-test lines)
if [ -n "$diff_java" ]; then
  jdbc_hits=$(printf '%s\n' "$diff_java" | awk '
    /^\+\+\+ b\// { file = substr($0, 7); next }
    /^\+[^+]/ {
      line = substr($0, 2)
      if (line ~ /^[[:space:]]*(\/\/|\*|\/\*)/) next
      if (file ~ /src\/test\//) next
      if (line ~ /(JdbcTemplate|NamedParameterJdbcTemplate|DriverManager\.getConnection|getConnection\(|PreparedStatement|createStatement\(|@(Select|Insert|Update|Delete)\()/) {
        print file ": " line
      }
    }
  ' | head -n 10)
  if [ -n "$jdbc_hits" ]; then
    echo "BLOCKER [JAVA-SQL]: forbidden JDBC or inline SQL annotation in added Java code:"
    echo "$jdbc_hits"
    fail=1
  fi
fi

# 3. Hardcoded secret/token leak check in added lines
if [ -n "$diff_all" ]; then
  secret_hits=$(printf '%s\n' "$diff_all" | awk '
    /^\+\+\+ b\// { file = substr($0, 7); next }
    /^\+[^+]/ {
      line = substr($0, 2)
      if (line ~ /\$\{|\*\*\*|REDACTED|example|placeholder|your_|<[^>]+>/) next
      if (file ~ /(Test\.java|\.spec\.ts|\.test\.ts|\.md)$/) next
      if (line ~ /(Authorization:[[:space:]]*Bearer[[:space:]]+[A-Za-z0-9._-]{16,}|(\?|&)token=[A-Za-z0-9._-]{16,})/) {
        print file ": [potential hardcoded token/Bearer]"
      }
    }
  ' | head -n 5)
  if [ -n "$secret_hits" ]; then
    echo "BLOCKER [SECRET]: potential hardcoded token/Bearer in added lines:"
    echo "$secret_hits"
    fail=1
  fi
fi

if [ "$fail" -ne 0 ]; then
  exit 1
fi

echo "RATCHET PASS ($cur_branch)"
