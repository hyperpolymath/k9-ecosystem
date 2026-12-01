#!/usr/bin/env bash
# SPDX-License-Identifier: MPL-2.0

set -euo pipefail

ACTION_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
FIXTURE_DIR=$(mktemp -d)
trap 'rm -rf "$FIXTURE_DIR"' EXIT

# The validator's error for a Hunt-level file without a signature field.
HUNT_SIGNATURE_ERROR="Hunt-level K9 file must include a 'signature'"

# Write valid Nickel-dialect K9 test fixtures demonstrating various pedigree
# patterns: imported schema, base contract with magic_number, and schema application.
write_valid_nickel() {
    mkdir -p "$FIXTURE_DIR/contracts"
    cat > "$FIXTURE_DIR/contracts/imported.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
let base = import "./base.k9.ncl" in
base.pedigree_schema & {
  name = "imported-contract",
  version = "1.0.0",
  leash = 'Yard,
}
EOF
    cat > "$FIXTURE_DIR/contracts/base.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
{
  magic_number = "K9!",
  pedigree = { name = "base-contract", version = "1.0.0", leash = 'Kennel },
  trust_level = "data-only",
}
EOF
    cat > "$FIXTURE_DIR/contracts/schema-application.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
let pedigree = import "./pedigree.ncl" in
pedigree.K9Pedigree {
  metadata = { name = "schema-application", version = "1.0.0" },
  policy = { trust_level = 'Yard },
}
EOF
}

# Write a valid plain-dialect K9 test fixture with metadata block and security_level.
write_valid_plain() {
    cat > "$FIXTURE_DIR/contracts/plain.k9" <<'EOF'
K9!
# SPDX-License-Identifier: MPL-2.0
metadata:
  name: plain-contract
  version: 1.0.0
  security_level: yard
EOF
}

# Write K9-suffixed files that should be skipped by default ignore rules:
# estate coordination files, session configs, and generated contractiles.
write_default_ignored_non_contracts() {
    mkdir -p "$FIXTURE_DIR/session" "$FIXTURE_DIR/.machine_readable/self-validating"
    cat > "$FIXTURE_DIR/coordination.k9" <<'EOF'
K9!
session_management:
  source_of_truth: standards/session-management-standards
EOF
    cat > "$FIXTURE_DIR/session/custom-checks.k9" <<'EOF'
K9!
checks:
  - id: session-state-has-next-action
EOF
    cat > "$FIXTURE_DIR/.machine_readable/self-validating/methodology-guard.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
{ rules = [ "guard methodology" ] }
EOF
    mkdir -p "$FIXTURE_DIR/generated/k9iser"
    cat > "$FIXTURE_DIR/generated/k9iser/container-build.k9" <<'EOF'
# Auto-generated contractiles policy. This shares a suffix but is not a K9
# pedigree contract.
[must]
security.non-root : bool { == true }
EOF
    cat > "$FIXTURE_DIR/contracts/comment-only.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
# magic_number = "K9!"
# pedigree = { name = "commented", version = "1.0.0", leash = 'Hunt }
# signature = "not-reachable"
{ unrelated = true }
EOF
    cat > "$FIXTURE_DIR/contracts/quoted-schema-note.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
{ note = "K9Pedigree and pedigree_schema are documentation here" }
EOF
}

# Write an invalid K9 pedigree contract (has K9! marker but missing required
# pedigree fields) to test validation failure paths.
write_invalid_target() {
    cat > "$FIXTURE_DIR/contracts/invalid-target.k9" <<'EOF'
K9!
# SPDX-License-Identifier: MPL-2.0
settings:
  enabled: true
EOF
}

write_commented_required_field_target() {
    cat > "$FIXTURE_DIR/contracts/commented-required.k9" <<'EOF'
K9!
# SPDX-License-Identifier: MPL-2.0
metadata:
  # name: this-comment-must-not-satisfy-the-gate
  version: 1.0.0
  leash: yard
EOF
}

write_commented_signature_target() {
    cat > "$FIXTURE_DIR/contracts/commented-signature.k9" <<'EOF'
K9!
# SPDX-License-Identifier: MPL-2.0
metadata:
  name: unsigned-hunt
  version: 1.0.0
  leash: hunt
  # signature: this-comment-must-not-satisfy-the-gate
EOF
}

write_legacy_trust_target() {
    cat > "$FIXTURE_DIR/contracts/legacy-trust.k9" <<'EOF'
K9!
# SPDX-License-Identifier: MPL-2.0
metadata:
  name: legacy-trust-metadata
  version: 1.0.0
  trust_level: internal
EOF
}

write_valid_nickel
write_valid_plain
write_default_ignored_non_contracts

pass_output=$(INPUT_PATH="$FIXTURE_DIR" "$ACTION_DIR/validate-k9.sh")
grep -q 'Files scanned: 4' <<< "$pass_output"
grep -q 'Files skipped: 6' <<< "$pass_output"
grep -q '3 by path, 3 without a pedigree signal' <<< "$pass_output"
grep -q 'Errors:        0' <<< "$pass_output"

# Positive control: default exclusions must not turn the validator into a
# blanket pass. An unexcluded malformed pedigree contract must still fail.
write_invalid_target
if INPUT_PATH="$FIXTURE_DIR" "$ACTION_DIR/validate-k9.sh" > "$FIXTURE_DIR/invalid.log" 2>&1; then
    echo 'expected invalid-target.k9 to fail validation' >&2
    exit 1
fi
grep -q 'Missing pedigree' "$FIXTURE_DIR/invalid.log"
rm "$FIXTURE_DIR/contracts/invalid-target.k9"

# Commented fields are not reachable syntax and cannot satisfy required fields
# or the Hunt signature requirement.
write_commented_required_field_target
if INPUT_PATH="$FIXTURE_DIR" "$ACTION_DIR/validate-k9.sh" \
    > "$FIXTURE_DIR/commented-required.log" 2>&1; then
    echo 'expected a commented name field not to satisfy the pedigree gate' >&2
    exit 1
fi
grep -q "missing 'name' field" "$FIXTURE_DIR/commented-required.log"
rm "$FIXTURE_DIR/contracts/commented-required.k9"

write_commented_signature_target
if INPUT_PATH="$FIXTURE_DIR" "$ACTION_DIR/validate-k9.sh" \
    > "$FIXTURE_DIR/commented-signature.log" 2>&1; then
    echo 'expected a commented signature not to satisfy a Hunt contract' >&2
    exit 1
fi
grep -q "must include a 'signature'" "$FIXTURE_DIR/commented-signature.log"
rm "$FIXTURE_DIR/contracts/commented-signature.k9"

# A legacy pedigree-level trust_level is descriptive metadata, not the
# schema-v1 policy.trust_level leash fallback.
write_legacy_trust_target
legacy_output=$(INPUT_PATH="$FIXTURE_DIR" "$ACTION_DIR/validate-k9.sh")
grep -q 'No security level (leash/security_level)' <<< "$legacy_output"
if grep -q "Invalid security level 'internal'" <<< "$legacy_output"; then
    echo 'legacy trust_level was incorrectly treated as a security level' >&2
    exit 1
fi
rm "$FIXTURE_DIR/contracts/legacy-trust.k9"

# An explicitly empty override disables all defaults, so the non-contract
# coordination files become visible and make the lexical pedigree gate fail.
if INPUT_PATH="$FIXTURE_DIR" INPUT_PATHS_IGNORE='' \
    "$ACTION_DIR/validate-k9.sh" > "$FIXTURE_DIR/no-ignore.log" 2>&1; then
    echo 'expected empty paths-ignore override to scan and reject non-contract files' >&2
    exit 1
fi
grep -q 'coordination.k9' "$FIXTURE_DIR/no-ignore.log"

# --- Regression cases from the 2026-11 review of the vendored copies ---
# Each case runs in a directory of its own so it is judged alone.
run_case() {
    local name="$1"
    CASE_DIR="$FIXTURE_DIR/case-$name"
    mkdir -p "$CASE_DIR"
}

# A template placeholder level, quoted or not, reaches the placeholder notice
# whole. The capture used to stop at the first '}', so "{{LEVEL}}" became
# '{{level' and failed as an invalid level.
run_case placeholder
cat > "$CASE_DIR/quoted.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
{
  magic_number = "K9!",
  pedigree = { name = "{{SERVICE}}", version = "1.0.0", leash = "{{LEVEL}}" },
}
EOF
cat > "$CASE_DIR/plain.k9" <<'EOF'
K9!
# SPDX-License-Identifier: MPL-2.0
metadata:
  name: templated
  version: 1.0.0
  security_level: {{ level }}
EOF
placeholder_output=$(INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh")
grep -q 'Errors:        0' <<< "$placeholder_output"
[[ $(grep -c 'template placeholder' <<< "$placeholder_output") -ge 2 ]]

# A last line without a trailing newline is still read. It used to be
# dropped, so a final-line signature was invisible to the Hunt check.
run_case no-trailing-newline
printf 'K9!\n# SPDX-License-Identifier: MPL-2.0\nmetadata:\n  name: last-line\n  version: 1.0.0\n  leash: hunt\n  signature: abc123' \
    > "$CASE_DIR/last-line.k9"
INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log"
grep -q 'Errors:        0' "$CASE_DIR/out.log"

# A Hunt level is not cancelled by a later, lower level elsewhere in the
# file. Every level seen is validated, and any Hunt needs a signature.
run_case hunt-then-kennel
cat > "$CASE_DIR/hunt.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
{
  magic_number = "K9!",
  pedigree = { name = "unsigned-hunt", version = "1.0.0", leash = 'Hunt },
  app = { leash = 'Kennel },
}
EOF
if INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1; then
    echo 'expected a later Kennel leash not to waive the Hunt signature rule' >&2
    exit 1
fi
grep -q "must include a 'signature'" "$CASE_DIR/out.log"

# Nickel contract application with a pipe, `{ ... } | X.K9Pedigree`, is a
# pedigree and a format marker, as the marker error message promises.
run_case pipe-application
cat > "$CASE_DIR/pipe.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
let schemas = import "./schemas.ncl" in
{
  metadata = { name = "piped", version = "1.0.0" },
  leash = 'Yard,
} | schemas.K9Pedigree
EOF
INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log"
grep -q 'Errors:        0' "$CASE_DIR/out.log"

# A brace inside a quoted string does not end the policy block, so a later
# policy trust_level of Hunt is still seen and still needs a signature.
run_case quoted-brace
cat > "$CASE_DIR/policy.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
{
  magic_number = "K9!",
  pedigree = { name = "quoted-brace", version = "1.0.0" },
  policy = {
    description = "}",
    trust_level = 'Hunt,
  },
}
EOF
if INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1; then
    echo 'expected a quoted brace not to hide a Hunt policy trust_level' >&2
    exit 1
fi
grep -q "must include a 'signature'" "$CASE_DIR/out.log"

# `let leash = import ...` binds a module; it is not a leash value. It used to
# be read as the level 'import ../leash.ncl in' and fail as invalid.
run_case let-binding
cat > "$CASE_DIR/let.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
let leash = import "../leash.ncl" in
{
  magic_number = "K9!",
  pedigree = { name = "let-binding", version = "1.0.0", leash = 'Yard },
}
EOF
INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log"
grep -q 'Errors:        0' "$CASE_DIR/out.log"

# A binding and its body on one line: only the binding is dropped, so the
# body's Hunt level is still seen and still needs a signature.
run_case let-binding-same-line
cat > "$CASE_DIR/inline.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
let leash = import "../leash.ncl" in { leash = 'Hunt,
  magic_number = "K9!",
  metadata = { name = "inline", version = "1.0.0" },
} | K9Pedigree
EOF
if INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1; then
    echo 'expected a same-line binding not to hide the body Hunt level' >&2
    exit 1
fi
grep -q "must include a 'signature'" "$CASE_DIR/out.log"

# Every level field on a line is recorded: a Hunt after a Kennel on the same
# line still needs a signature.
run_case two-levels-one-line
cat > "$CASE_DIR/oneline.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
{
  magic_number = "K9!",
  pedigree = { name = "x", version = "1", leash = 'Kennel }, app = { leash = 'Hunt },
}
EOF
if INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1; then
    echo 'expected a second same-line level of Hunt to need a signature' >&2
    exit 1
fi
grep -q "must include a 'signature'" "$CASE_DIR/out.log"

# A schema name inside a quoted string is prose, not a pipe application, so
# it does not count as a pedigree.
run_case quoted-pipe
cat > "$CASE_DIR/prose.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
{
  magic_number = "K9!",
  description = "example | schemas.K9Pedigree",
  name = "prose",
  version = "1.0.0",
  leash = 'Yard,
}
EOF
if INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1; then
    echo 'expected a quoted pipe application not to count as a pedigree' >&2
    exit 1
fi
grep -q 'Missing pedigree' "$CASE_DIR/out.log"

# A level written inside a quoted string is prose, not a field: it must not
# turn a Yard file into one that needs a signature.
run_case quoted-level-prose
cat > "$CASE_DIR/prose-level.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
{
  magic_number = "K9!",
  pedigree = { name = "x", version = "1", leash = 'Yard }, description = "example leash = Hunt",
}
EOF
INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log"
grep -q 'Errors:        0' "$CASE_DIR/out.log"

# A policy trust_level after a leash is still recorded, so an unsigned Hunt
# policy is caught whichever order the declarations come in.
run_case leash-then-policy
cat > "$CASE_DIR/order.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
{
  magic_number = "K9!",
  pedigree = { name = "order", version = "1.0.0", leash = 'Kennel },
  policy = {
    trust_level = 'Hunt,
  },
}
EOF
if INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1; then
    echo 'expected a Hunt policy after a Kennel leash to need a signature' >&2
    exit 1
fi
grep -q "must include a 'signature'" "$CASE_DIR/out.log"

run_case leash-and-policy-one-line
cat > "$CASE_DIR/same-line.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
{
  magic_number = "K9!",
  pedigree = { name = "same-line", version = "1.0.0", leash = 'Kennel }, policy = { trust_level = 'Hunt },
}
EOF
if INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1; then
    echo 'expected a Hunt policy on the same line as a Kennel leash to need a signature' >&2
    exit 1
fi
grep -q "must include a 'signature'" "$CASE_DIR/out.log"

run_case two-policies-one-line
cat > "$CASE_DIR/two.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
{
  magic_number = "K9!",
  pedigree = { name = "two", version = "1.0.0", leash = 'Kennel },
  policies = { first = { policy = { trust_level = 'Kennel } }, second = { policy = { trust_level = 'Hunt } } },
}
EOF
if INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1; then
    echo 'expected the second, Hunt, policy on one line to need a signature' >&2
    exit 1
fi
grep -q "must include a 'signature'" "$CASE_DIR/out.log"

run_case quoted-policy-prose
cat > "$CASE_DIR/prose.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
{
  magic_number = "K9!",
  pedigree = { name = "prose", version = "1.0.0", leash = 'Kennel },
  description = "policy.trust_level = 'Hunt",
}
EOF
INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1 || {
    echo 'quoted prose naming a policy trust_level is not a security level' >&2
    cat "$CASE_DIR/out.log" >&2
    exit 1
}

run_case plain-single-quoted-prose
cat > "$CASE_DIR/sq.k9" <<'EOF'
K9!
# SPDX-License-Identifier: MPL-2.0
metadata:
  name: sq
  version: 1.0.0
  description: 'this example says leash: hunt'
leash: kennel
EOF
INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1 || {
    echo 'a single-quoted plain scalar naming a leash is prose, not a level' >&2
    cat "$CASE_DIR/out.log" >&2
    exit 1
}

run_case plain-single-quoted-level
cat > "$CASE_DIR/sqlevel.k9" <<'EOF'
K9!
# SPDX-License-Identifier: MPL-2.0
metadata:
  name: sqlevel
  version: 1.0.0
leash: 'hunt'
EOF
if INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1; then
    echo "expected a single-quoted plain leash: 'hunt' to need a signature" >&2
    exit 1
fi
grep -q "must include a 'signature'" "$CASE_DIR/out.log"

run_case policy-scope-ends-at-its-brace
cat > "$CASE_DIR/scope.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
{
  magic_number = "K9!",
  pedigree = { name = "scope", version = "1.0.0", policy = {
      trust_level = 'Kennel,
    },
    trust_level = 'Hunt,
    leash = 'Kennel,
  },
}
EOF
INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1 || {
    echo 'a pedigree-level trust_level after the policy record closes is not a policy level' >&2
    cat "$CASE_DIR/out.log" >&2
    exit 1
}

run_case policy-opened-after-record-on-line
cat > "$CASE_DIR/open.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
{
  magic_number = "K9!",
  pedigree = { name = "open", version = "1.0.0", leash = 'Kennel, policy = {
      trust_level = 'Hunt,
    },
  },
}
EOF
if INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1; then
    echo 'expected a Hunt policy trust_level inside a policy opened mid-line to need a signature' >&2
    exit 1
fi
grep -q "must include a 'signature'" "$CASE_DIR/out.log"

run_case pedigree-trust-before-policy-opener
cat > "$CASE_DIR/before.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
{
  magic_number = "K9!",
  pedigree = { name = "x", version = "1", leash = 'Kennel, trust_level = 'Hunt }, policy = { trust_level = 'Kennel },
}
EOF
INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1 || {
    echo 'a pedigree trust_level before a same-line policy opener is not a policy level' >&2
    cat "$CASE_DIR/out.log" >&2
    exit 1
}

run_case other-policy-dotted
cat > "$CASE_DIR/other.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
{
  magic_number = "K9!",
  pedigree = { name = "x", version = "1", leash = 'Kennel, other_policy.trust_level = 'Hunt },
}
EOF
INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1 || {
    echo 'other_policy.trust_level is not policy.trust_level' >&2
    cat "$CASE_DIR/out.log" >&2
    exit 1
}

run_case quoted-level-with-comma
cat > "$CASE_DIR/comma.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
{
  magic_number = "K9!",
  pedigree = { name = "x", version = "1", leash = "Yard, pending" },
}
EOF
if INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1; then
    echo 'expected "Yard, pending" to be read whole and rejected' >&2
    exit 1
fi
grep -qi 'invalid' "$CASE_DIR/out.log"

run_case let-binding-after-let
cat > "$CASE_DIR/lets.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
let other = 0 in let leash = import "../leash.ncl" in {
  magic_number = "K9!",
  pedigree = { name = "x", version = "1", leash = 'Yard },
}
EOF
INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1 || {
    echo 'a let-bound leash import after an earlier let is not a level' >&2
    cat "$CASE_DIR/out.log" >&2
    exit 1
}

run_case dotted-schema-application
cat > "$CASE_DIR/dotted.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
let schemas = import "../schemas.ncl" in
{
  magic_number = "K9!",
  name = "x", version = "1", leash = 'Kennel,
} | schemas.v1.K9Pedigree
EOF
INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1 || {
    echo 'a doubly qualified K9Pedigree application is a pedigree' >&2
    cat "$CASE_DIR/out.log" >&2
    exit 1
}

run_case record-after-closed-policy
cat > "$CASE_DIR/after.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
{
  magic_number = "K9!",
  pedigree = { name = "x", version = "1", leash = 'Kennel, policy = {}, metadata = { trust_level = 'Hunt } },
}
EOF
INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1 || {
    echo 'a record opened after the policy closes is not inside the policy' >&2
    cat "$CASE_DIR/out.log" >&2
    exit 1
}

run_case comma-inside-quoted-level
cat > "$CASE_DIR/comma2.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
{
  magic_number = "K9!",
  pedigree = { name = "x", version = "1", leash = "Yar,d" },
}
EOF
if INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1; then
    echo 'expected "Yar,d" to be rejected, not read as Yard' >&2
    exit 1
fi
grep -qi 'invalid' "$CASE_DIR/out.log"

run_case plain-doubled-single-quote
cat > "$CASE_DIR/dq.k9" <<'EOF'
K9!
# SPDX-License-Identifier: MPL-2.0
metadata:
  name: dq
  version: 1.0.0
leash: 'Yard'', pending'
EOF
if INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1; then
    echo "expected 'Yard'', pending' to be read whole and rejected" >&2
    exit 1
fi
grep -qi 'invalid' "$CASE_DIR/out.log"

run_case plain-apostrophe-inside-plain-scalar
cat > "$CASE_DIR/apos.k9" <<'EOF'
K9!
# SPDX-License-Identifier: MPL-2.0
metadata:
  name: apos
  version: 1.0.0
settings: {note: build-'label, leash: Hunt}
EOF
if INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1; then
    echo "an apostrophe inside a plain scalar must not hide a later Hunt leash" >&2
    exit 1
fi
grep -q "must include a 'signature'" "$CASE_DIR/out.log"

run_case plain-hash-inside-single-quotes
cat > "$CASE_DIR/hash.k9" <<'EOF'
K9!
# SPDX-License-Identifier: MPL-2.0
metadata:
  name: hash
  version: 1.0.0
settings: {note: 'release #2', leash: Hunt}
EOF
if INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1; then
    echo "a # inside a single-quoted value must not end the line before a Hunt leash" >&2
    exit 1
fi
grep -q "must include a 'signature'" "$CASE_DIR/out.log"

run_case separator-inside-quoted-level
cat > "$CASE_DIR/sep.k9" <<'EOF'
K9!
# SPDX-License-Identifier: MPL-2.0
metadata:
  name: sep
  version: 1.0.0
leash: 'invalid, =Yard'
EOF
if INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1; then
    echo "expected 'invalid, =Yard' to be rejected, not cut to Yard" >&2
    exit 1
fi
grep -qi 'invalid' "$CASE_DIR/out.log"

run_case policy-closed-before-record-opens
cat > "$CASE_DIR/carry.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
{
  magic_number = "K9!",
  pedigree = { name = "carry", version = "1", leash = 'Yard, policy = {}, legacy = {
    trust_level = 'Hunt,
  } },
}
EOF
INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1 || {
    echo 'a policy closed on its own line must not carry into the next record' >&2
    cat "$CASE_DIR/out.log" >&2
    exit 1
}

run_case schema-name-boundary
cat > "$CASE_DIR/draft.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
let schemas = import "../schemas.ncl" in
{
  magic_number = "K9!",
  leash = 'Kennel,
} | schemas.v1.K9PedigreeDraft
EOF
if INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1; then
    echo 'K9PedigreeDraft is not K9Pedigree' >&2
    exit 1
fi
grep -q 'Missing pedigree' "$CASE_DIR/out.log"

run_case ncl-multiline-string-before-leash
cat > "$CASE_DIR/multi.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
{
  magic_number = "K9!",
  pedigree = { name = "multi", version = "1",
    description = m%"
      see #4 for the background
    "%, leash = 'Hunt,
  },
}
EOF
if INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1; then
    echo 'a level after a multiline string must still be read' >&2
    exit 1
fi
grep -qF "$HUNT_SIGNATURE_ERROR" "$CASE_DIR/out.log"

run_case ncl-multiline-string-hides-its-text
cat > "$CASE_DIR/inner.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
{
  magic_number = "K9!",
  pedigree = { name = "inner", version = "1",
    description = m%%"
      a "% here does not close it, leash = 'Hunt
    "%%, leash = 'Kennel,
  },
}
EOF
INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1 || {
    echo 'text inside a multiline string is not a level' >&2
    cat "$CASE_DIR/out.log" >&2
    exit 1
}
grep -q 'Warnings:      0' "$CASE_DIR/out.log"

run_case second-policy-on-one-line
cat > "$CASE_DIR/second-policy.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
{
  magic_number = "K9!",
  pedigree = { name = "two", version = "1", leash = 'Kennel,
    policies = { first = { policy = { trust_level = 'Kennel } }, second = { policy = { nested = { x = 1 }, trust_level = 'Hunt } } },
  },
}
EOF
if INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1; then
    echo 'the second policy on a line must be scanned as a policy' >&2
    exit 1
fi
grep -qF "$HUNT_SIGNATURE_ERROR" "$CASE_DIR/out.log"

run_case policy-nested-record-across-lines
cat > "$CASE_DIR/nested-record.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
{
  magic_number = "K9!",
  pedigree = { name = "nested", version = "1", leash = 'Kennel,
    policy = { limits = {
      x = 1 },
      trust_level = 'Hunt,
    },
  },
}
EOF
if INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1; then
    echo 'closing a nested record must not end the policy' >&2
    exit 1
fi
grep -qF "$HUNT_SIGNATURE_ERROR" "$CASE_DIR/out.log"

run_case trust-level-after-both-policies-close
cat > "$CASE_DIR/after-policies.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
{
  magic_number = "K9!",
  pedigree = { name = "after", version = "1", leash = 'Kennel,
    policies = { a = { policy = { trust_level = 'Kennel } }, b = { policy = { trust_level = 'Kennel } } }, legacy = { trust_level = 'Hunt },
  },
}
EOF
INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1 || {
    echo 'a trust_level outside every policy is descriptive' >&2
    cat "$CASE_DIR/out.log" >&2
    exit 1
}

run_case signature-word-inside-quoted-text
cat > "$CASE_DIR/sigtext.k9" <<'EOF'
K9!
# SPDX-License-Identifier: MPL-2.0
metadata:
  name: sigtext
  version: 1.0.0
  leash: Hunt
  note: 'release # signature: example'
EOF
if INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1; then
    echo 'signature: inside quoted text is not a signature field' >&2
    exit 1
fi
grep -qF "$HUNT_SIGNATURE_ERROR" "$CASE_DIR/out.log"

run_case plain-apostrophe-after-space-mid-scalar
cat > "$CASE_DIR/midscalar.k9" <<'EOF'
K9!
# SPDX-License-Identifier: MPL-2.0
metadata:
  name: midscalar
  version: 1.0.0
  leash: Yard
settings: {note: build 'label # ignored', leash: Hunt}
EOF
INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1 || {
    echo "an apostrophe inside a plain scalar must not keep a comment's text" >&2
    cat "$CASE_DIR/out.log" >&2
    exit 1
}

run_case policy-reopened-after-merge
cat > "$CASE_DIR/reopened.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
{
  magic_number = "K9!",
  pedigree = { name = "reopened", version = "1", leash = 'Yard, policy = {} } & { policy = {
    trust_level = 'Hunt,
  } },
}
EOF
if INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1; then
    echo 'a policy opened after an earlier one closed on the same line must be scanned' >&2
    exit 1
fi
grep -qF "$HUNT_SIGNATURE_ERROR" "$CASE_DIR/out.log"

run_case policy-opened-after-enclosing-records-close
cat > "$CASE_DIR/negdepth.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
{
  magic_number = "K9!",
  pedigree = { name = "negdepth", version = "1", leash = 'Yard },
  outer = { inner = { policy = {
  } } }, policy = {
    trust_level = 'Hunt,
  },
}
EOF
if INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1; then
    echo 'a policy opened after its enclosing records close must be scanned' >&2
    exit 1
fi
grep -qF "$HUNT_SIGNATURE_ERROR" "$CASE_DIR/out.log"

run_case record-after-enclosing-records-close
cat > "$CASE_DIR/negrecord.k9.ncl" <<'EOF'
# SPDX-License-Identifier: MPL-2.0
{
  magic_number = "K9!",
  pedigree = { name = "negrecord", version = "1", leash = 'Yard },
  outer = { inner = { policy = {
  } } }, legacy = {
    trust_level = 'Hunt,
  },
}
EOF
INPUT_PATH="$CASE_DIR" "$ACTION_DIR/validate-k9.sh" > "$CASE_DIR/out.log" 2>&1 || {
    echo 'an ordinary record after a closed policy is not a policy' >&2
    cat "$CASE_DIR/out.log" >&2
    exit 1
}

echo 'K9 validator regression tests passed'
