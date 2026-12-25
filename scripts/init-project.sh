#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

TARGET_DIR=""
PROJECT_NAME=""
PROJECT_SLUG=""
BASE_BRANCH="main"
FORCE=0

usage() {
  cat <<'EOF'
Usage:
  ./scripts/init-project.sh --target <dir> --project-name <name> --project-slug <slug> [--base-branch <branch>] [--force]

Options:
  --target         Target project root directory (required)
  --project-name   Human-readable project name, e.g. "电商中台" (required)
  --project-slug   Short lowercase slug for secrets filename, e.g. "mall-core" (required)
  --base-branch    Default base branch written into .env.project (default: main)
  --force          Overwrite existing workflow files in target directory
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --target) TARGET_DIR="${2:-}"; shift 2 ;;
    --project-name) PROJECT_NAME="${2:-}"; shift 2 ;;
    --project-slug) PROJECT_SLUG="${2:-}"; shift 2 ;;
    --base-branch) BASE_BRANCH="${2:-}"; shift 2 ;;
    --force) FORCE=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage; exit 1 ;;
  esac
done

if [[ -z "$TARGET_DIR" || -z "$PROJECT_NAME" || -z "$PROJECT_SLUG" ]]; then
  echo "Error: --target, --project-name, and --project-slug are required." >&2
  usage
  exit 1
fi

case "$BASE_BRANCH" in
  dev|test|prod)
    echo "Error: --base-branch cannot be a protected environment branch ($BASE_BRANCH)." >&2
    exit 1
    ;;
esac

mkdir -p "$TARGET_DIR"

copy_template_file() {
  local rel="$1"
  local src="$ROOT_DIR/template/$rel"
  local dst="$TARGET_DIR/$rel"
  mkdir -p "$(dirname "$dst")"
  if [[ -e "$dst" && "$FORCE" -ne 1 ]]; then
    echo "Skip existing: $dst (use --force to overwrite)"
    return
  fi
  python3 - "$src" "$dst" "$PROJECT_NAME" "$PROJECT_SLUG" "$BASE_BRANCH" <<'PY'
import sys
from pathlib import Path
src, dst, name, slug, branch = sys.argv[1:]
text = Path(src).read_text(encoding="utf-8")
text = (
    text.replace("{{PROJECT_NAME}}", name)
    .replace("{{PROJECT_SLUG}}", slug)
    .replace("{{BASE_BRANCH}}", branch)
)
Path(dst).write_text(text, encoding="utf-8")
PY
  echo "Wrote: $dst"
}

while IFS= read -r -d '' file; do
  rel="${file#"$ROOT_DIR/template/"}"
  copy_template_file "$rel"
done < <(find "$ROOT_DIR/template" -type f -print0)

mkdir -p "$TARGET_DIR/workspace/tasks/active" \
         "$TARGET_DIR/workspace/tasks/paused" \
         "$TARGET_DIR/workspace/tasks/completed"

SECRETS_DIR="$HOME/.orca/secrets"
SECRETS_FILE="$SECRETS_DIR/${PROJECT_SLUG}-test.env"
mkdir -p "$SECRETS_DIR"
chmod 700 "$SECRETS_DIR"
if [[ ! -e "$SECRETS_FILE" ]]; then
  python3 - "$ROOT_DIR/secrets/project-test.env.example" "$SECRETS_FILE" "$PROJECT_NAME" "$PROJECT_SLUG" <<'PY'
import sys
from pathlib import Path
src, dst, name, slug = sys.argv[1:]
text = Path(src).read_text(encoding="utf-8")
text = text.replace("{{PROJECT_NAME}}", name).replace("{{PROJECT_SLUG}}", slug)
Path(dst).write_text(text, encoding="utf-8")
PY
  chmod 600 "$SECRETS_FILE"
  echo "Created local secrets template (chmod 600): $SECRETS_FILE"
else
  echo "Keep existing local secrets file: $SECRETS_FILE"
fi

echo ""
echo "Done! Next steps:"
echo "  1. Review $TARGET_DIR/.env.project (PROJECT_BASE_BRANCH=$BASE_BRANCH)"
echo "  2. Update repo/CI mappings in $TARGET_DIR/.agents/skills/dev-release/SKILL.md"
echo "  3. Fill test credentials in $SECRETS_FILE (never commit to Git)"
