#!/usr/bin/env bash
# Runner for the harden sub-action. Uses the runner's python3; no installs.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tool="$here/src/harden_permissions/__init__.py"

mode="$(printf '%s' "${HP_MODE:-check}" | tr '[:upper:]' '[:lower:]' | tr -d '[:space:]')"
fail_on="$(printf '%s' "${HP_FAIL_ON:-findings}" | tr '[:upper:]' '[:lower:]' | tr -d '[:space:]')"
path="${HP_PATH:-.github/workflows}"

case "$mode" in
  check|diff) ;;
  fix)
    echo "::error title=harden-permissions::mode 'fix' is not available in the GitHub Action. The action never changes your CI: use mode check or diff here, and run 'harden-permissions fix' locally to apply additions."
    exit 2;;
  *) echo "::error::harden-permissions: unknown mode '$HP_MODE' (use check or diff)."; exit 2;;
esac
case "$fail_on" in findings|never) ;; *) echo "::error::harden: unknown fail-on '$HP_FAIL_ON' (use findings or never)."; exit 2;; esac

if ! command -v python3 >/dev/null 2>&1; then
  echo "::error::harden: python3 is required (preinstalled on GitHub-hosted runners)."
  exit 2
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

warn_flag=()
[ "$fail_on" = never ] && warn_flag=(--warn-only)

python3 "$tool" check "$path" --github --json > "$tmp/findings.json" 2> "$tmp/check.err"
python3 "$tool" check "$path" --github "${warn_flag[@]}" > "$tmp/check.txt" 2>&1 || true
grep -v '^\[' "$tmp/check.txt" || true

read -r count advisories < <(python3 - "$tmp/findings.json" <<'PY'
import json, sys
try:
    data = json.load(open(sys.argv[1]))
except Exception:
    data = []
adv = sum(1 for f in data if f.get("severity") == "advisory")
print(len(data) - adv, adv)
PY
)

diff_text=""
if [ "$mode" = diff ]; then
  python3 "$tool" diff "$path" > "$tmp/fix.diff" 2> "$tmp/fix.notes" || true
  diff_text="$(cat "$tmp/fix.diff")"
  if [ -n "$diff_text" ]; then
    echo "::group::Proposed additions (not written; nothing is ever removed)"
    printf '%s\n' "$diff_text"
    echo "::endgroup::"
  fi
  grep '^harden-permissions: skipped' "$tmp/fix.notes" || true
fi

result=pass
[ "$count" -gt 0 ] && result=findings

if [ -n "${GITHUB_OUTPUT:-}" ]; then
  {
    echo "findings=$count"
    echo "advisories=$advisories"
    echo "result=$result"
  } >> "$GITHUB_OUTPUT"
fi

if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "## harden-permissions"
    echo
    echo "Scanned: \`$path\`"
    echo
    if [ "$count" -eq 0 ] && [ "$advisories" -eq 0 ]; then
      echo "✅ No missing or overly broad \`permissions:\` found."
    else
      echo "Found **$count** finding(s) and **$advisories** advisory note(s)."
      echo
      echo "| Severity | File | Line | Job | Code | Detail |"
      echo "|---|---|---|---|---|---|"
      python3 - "$tmp/findings.json" <<'PY'
import json, sys
for f in json.load(open(sys.argv[1])):
    msg = f["message"].replace("|", "\\|")
    print(f"| {f.get('severity', 'finding')} | {f['file']} | {f['line']} | {f.get('job') or ''} | `{f['code']}` | {msg} |")
PY
      echo
      echo "Advisories never fail the check. Review proposed additions locally: \`harden-permissions diff\` (writes nothing; it only adds, never removes) or \`harden-permissions fix\` (edits local files only)."
    fi
    if [ "$mode" = diff ] && [ -n "$diff_text" ]; then
      echo
      echo "<details><summary>Proposed fix (diff)</summary>"
      echo
      echo '```diff'
      printf '%s\n' "$diff_text"
      echo '```'
      echo
      echo "</details>"
    fi
  } >> "$GITHUB_STEP_SUMMARY"
fi

# Failing on findings is decided by the "Combine results" step in action.yml, so the
# workflow-autofix step still runs and reports even when permissions has findings.
exit 0
