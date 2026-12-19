#!/usr/bin/env bash
# SPDX-License-Identifier: MPL-2.0
# Smoke (SMK): the top-level test driver parses and the kit smoke helper runs it.
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 2
. tests/kit/lib/ptb.sh
[[ -f test.sh ]] || { echo "smoke: test.sh missing; absence is not a pass" >&2; exit 2; }
ptb_ok SMK-driver-syntax sh -n test.sh
ptb_ok SMK-kit-smoke tests/kit/lib/smoke.sh --expect 'K9!' -- head -1 conformance/valid/ci-config.k9.ncl
ptb_fails SMK-missing-binary-is-not-a-pass tests/kit/lib/smoke.sh --expect x -- /nonexistent/binary
# Dogfood consumer pilot (approved 2026-12-19): pinned copy of the estate
# dogfood-guard from hyperpolymath/proven-cicd-and-workflows main
# 5ea60c32f2503a53887cd612dfcba32df5bbd385, blob
# 332f45859ebe4cdb25249465778fc649edc3ed6d (byte-identical; re-pin by
# replacing the file and updating this receipt). Fail-closed: a missing
# deed or a .k9.ncl without a k9 marker fails this lane.
ptb_ok SMK-dogfood-guard bash scripts/dogfood-guard.sh .
ptb_done
