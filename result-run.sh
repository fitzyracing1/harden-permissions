#!/usr/bin/env bash
# Final step of the harden-permissions action: combine the permissions result with the
# workflow-autofix result (if it ran), write the one sponsor line, and fail if either part
# found issues and fail-on is findings. Report only: never writes repo files.
set -uo pipefail

fail_on="$(printf '%s' "${HP_FAIL_ON:-findings}" | tr '[:upper:]' '[:lower:]' | tr -d '[:space:]')"
checks="$(printf '%s' "${HP_CHECKS:-pin,injection,credentials}" | tr '[:upper:]' '[:lower:]' | tr -d '[:space:]')"

num() { case "${1:-}" in ''|*[!0-9]*) echo 0;; *) echo "$1";; esac; }
perm="$(num "${HP_PERM_FINDINGS:-0}")"
adv="$(num "${HP_PERM_ADVISORIES:-0}")"
auto="$(num "${HP_AUTOFIX_FINDINGS:-0}")"
autofix_ran=true
[ "$checks" = none ] && autofix_ran=false

if [ "${HP_PERM_OUTCOME:-success}" != success ]; then
  echo "::error::harden-permissions: the permissions step failed; see its log above."
  exit 2
fi
if [ "$autofix_ran" = false ]; then
  auto=0
elif [ "${HP_AUTOFIX_OUTCOME:-}" != success ] && [ "${HP_AUTOFIX_OUTCOME:-}" != failure ]; then
  echo "::error::harden-permissions: the workflow-autofix step did not run (outcome: ${HP_AUTOFIX_OUTCOME:-unknown})."
  exit 2
elif [ "${HP_AUTOFIX_OUTCOME:-}" = failure ] && [ "$auto" -eq 0 ]; then
  # failed without reporting findings: configuration or scan error
  echo "::error::harden-permissions: the workflow-autofix step failed without reporting findings; see its log above."
  exit 2
fi

total=$((perm + auto))
result=pass
[ "$total" -gt 0 ] && result=findings

if [ -n "${GITHUB_OUTPUT:-}" ]; then
  {
    echo "autofix-findings=$auto"
    echo "total-findings=$total"
    echo "result=$result"
  } >> "$GITHUB_OUTPUT"
fi

if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    if [ "$autofix_ran" = true ]; then
      echo "harden-permissions: **$perm** permissions finding(s) and **$adv** advisory note(s); workflow-autofix: **$auto** finding(s)."
    fi
    sponsor="$(printf '%s' "${HP_SPONSOR_NOTE:-true}" | tr '[:upper:]' '[:lower:]' | tr -d '[:space:]')"
    if [ "$sponsor" != false ] && [ "$sponsor" != 0 ] && [ "$sponsor" != no ] && [ "$sponsor" != off ]; then
      echo
      echo "<sub>harden-permissions is maintained by @fitzyracing1. Sponsor: https://github.com/sponsors/fitzyracing1</sub>"
    fi
  } >> "$GITHUB_STEP_SUMMARY"
fi

echo "harden-permissions: permissions findings=$perm (advisories=$adv), workflow-autofix findings=$auto, result=$result"
if [ "$total" -gt 0 ] && [ "$fail_on" = findings ]; then
  exit 1
fi
exit 0
