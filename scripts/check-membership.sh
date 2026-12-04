#!/usr/bin/env bash
# SPDX-License-Identifier: MPL-2.0
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

failures=0

# Report a membership validation error and increment the failure counter.
fail() {
  printf 'membership error: %s\n' "$1" >&2
  failures=$((failures + 1))
}

# An in-tree member must have the declared path and tracked files under it.
check_member() {
  local group="$1"
  local name="$2"
  local path="$3"
  local manifest=".machine_readable/descriptiles/ECOSYSTEM.a2ml"

  if ! grep -Fq "(member \"${name}\" (group \"${group}\") (path \"${path}\"))" "$manifest"; then
    fail "$manifest missing ${group}/${name} at ${path}"
  fi

  if ! git ls-files --stage -- "${path}/" | awk '$1 ~ /^100(644|755)$/ { found = 1 } END { exit !found }'; then
    fail "${path} has no tracked member files"
  fi
}

check_member implementations k9-rs rs
check_member implementations k9_ex ex
check_member implementations k9_gleam gleam
check_member implementations k9-deno deno
check_member implementations k9-haskell haskell
check_member tooling vscode-k9 editors/vscode
check_member tooling pandoc-k9 pandoc
check_member ci k9-validate-action validate-action
check_member examples k9-showcase showcase

# Obsolete gitlinks break GitHub checkout cleanup, even without submodule init.
gitlinks="$(git ls-files --stage | awk '$1 == "160000" { sub(/^[^\t]*\t/, ""); print }')"
if [[ -n "$gitlinks" ]]; then
  fail "unexpected submodule gitlinks:"$'\n'"${gitlinks}"
fi

if ! grep -Fq '(related "k9-svc"' .machine_readable/descriptiles/ECOSYSTEM.a2ml; then
  fail ".machine_readable/descriptiles/ECOSYSTEM.a2ml missing future k9-svc related reference"
fi

if [[ "${failures}" -gt 0 ]]; then
  exit 1
fi

printf 'membership integrity passed\n'
