#!/usr/bin/env bash
# SPDX-License-Identifier: MPL-2.0
# dogfood-guard: fail-closed estate dogfooding checks (deed + K9 presence/shape).
# Usage: dogfood-guard.sh [repo-root]
set -u
root="${1:-.}"
fail=0
deed=$(find "$root" -maxdepth 2 -name '*_chora.deed' -not -path '*/.git/*' | head -1)
a2ml=$(find "$root" -maxdepth 2 -name '*.a2ml' -not -path '*/.git/*' | head -1)
if [ -z "$deed" ]; then echo "FAIL: no *_chora.deed (dogfood deed missing)"; fail=1;
elif ! grep -q '(' "$deed"; then echo "FAIL: $deed has no deed form"; fail=1;
else echo "OK: deed $deed"; fi
[ -n "$a2ml" ] && echo "WARN: legacy .a2ml present: $a2ml (deprecated, convert family-by-family)"
for k in $(find "$root" -name '*.k9.ncl' -not -path '*/.git/*' | head -50); do
  grep -qi 'k9' "$k" || { echo "FAIL: $k lacks k9 marker"; fail=1; }
done
echo "dogfood-guard: $([ $fail -eq 0 ] && echo PASS || echo FAIL)"
exit $fail
