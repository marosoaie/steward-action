#!/usr/bin/env bash
# Checks which ids check-id.sh accepts, and what run.sh makes of one: the
# --id option only when it's set, and the report artifact's name.
#
# run.sh runs with a `swift` that prints its arguments, one a line, so
# nothing is built or run.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/bin"
printf '#!/bin/sh\nprintf "%%s\\n" "$@"\n' >"$work/bin/swift"
chmod +x "$work/bin/swift"
failures=0

fail() {
    echo "FAIL $1"
    failures=$((failures + 1))
}

# Expects check-id.sh to accept ID=$1 when $2 is `accepted`, and otherwise
# to fail with its error.
check() {
    local id=$1 expected=$2 output
    if output=$(ID=$id "$root/scripts/check-id.sh" 2>&1); then
        if [ "$expected" = accepted ] && [ -z "$output" ]; then echo "ok   \"$id\" accepted"; else fail "\"$id\": accepted"; fi
    elif [ "$expected" = refused ] && [[ $output == "::error title=Steward::id is 1 to 64 characters"* ]]; then
        echo "ok   \"$id\" refused"
    else
        fail "\"$id\": $output"
    fi
}

for id in "" a lint v1.2_x-Y "$(printf 'a%.0s' {1..64})"; do
    check "$id" accepted
done
for id in "-->" "two words" " " "$(printf 'a%.0s' {1..65})" café $'lint\n<!-- steward-summary -->' "lint%0A" \
    "\$(true)"; do
    check "$id" refused
done

# Runs run.sh with ID=$1 and REPORT_ARTIFACT=$2, and expects the arguments
# `swift` gets to hold --id=$1, or no --id when $1 is empty, and the
# artifact it names to be $3.
run() {
    local id=$1 artifact=$2 expected=$3 output
    : >"$work/output"
    output=$(PATH="$work/bin:$PATH" ID=$id REPORT_ARTIFACT=$artifact PACKAGE_PATH=Dangerfile PRODUCT=Dangerfile \
        FAIL_ON_POST_ERROR=false SUMMARY_AUTHOR='' DEFAULT_TOKEN=true RUNNER_TEMP=$work GITHUB_OUTPUT=$work/output \
        "$root/scripts/run.sh")
    local ids named
    ids=$(grep -c '^--id' <<<"$output" || true)
    named=$(sed -n 's/^artifact=//p' "$work/output")
    if [ -n "$id" ] && { [ "$ids" != 1 ] || ! grep -qx -- "--id=$id" <<<"$output"; }; then
        fail "\"$id\", \"$artifact\": arguments $output"
    elif [ -z "$id" ] && [ "$ids" != 0 ]; then
        fail "\"$id\", \"$artifact\": arguments $output"
    elif [ "$named" != "$expected" ]; then
        fail "\"$id\", \"$artifact\": artifact \"$named\", not \"$expected\""
    else
        echo "ok   \"$id\", \"$artifact\": artifact \"$named\""
    fi
}

run "" steward-report steward-report
run "" mine mine
run lint steward-report steward-report-lint
run lint mine mine
run lint "" ""
run "" "" ""

[ "$failures" = 0 ]
