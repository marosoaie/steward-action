#!/usr/bin/env bash
# Runs the Dangerfile package's product, already built, with the Action's
# inputs as Steward's options; ID only when it's set. It checks ID with
# check-id.sh again, though an earlier step of the Action did, and refuses
# a REPORT_ARTIFACT with a line break, which would add lines to
# GITHUB_OUTPUT.
# Unless REPORT_ARTIFACT is empty, writes `report`, the path of the
# report it asks Steward for, and `artifact`, the name it's uploaded as, to
# GITHUB_OUTPUT first, so a failing run's report is still uploaded. The
# path is new for every run, so a second run in the job never uploads the
# first one's. With an ID, the default name, steward-report, becomes
# steward-report-<id>, so the jobs of a matrix don't replace each other's.
# Then writes `started`, the time it starts the product in seconds since
# the epoch, and once it's done, `status`, its exit status, which tells a
# run that reported (0 or 1) from one that ended first. From 129 up, as
# for a signal, it prints an error asking for a crash to be reported, as
# the summary comment does, so that runs that post none ask too.
set -euo pipefail

"$(dirname "$0")/check-id.sh"
case $REPORT_ARTIFACT in
*$'\n'* | *$'\r'*)
    echo "::error title=Steward::report-artifact names an artifact, on one line."
    exit 2
    ;;
esac

arguments=()
id=${ID:-}
if [ -n "$REPORT_ARTIFACT" ]; then
    report=$(mktemp -d "${RUNNER_TEMP:?}/steward.XXXXXX")/report.json
    artifact=$REPORT_ARTIFACT
    if [ -n "$id" ] && [ "$artifact" = steward-report ]; then
        artifact=steward-report-$id
    fi
    printf 'report=%s\nartifact=%s\n' "$report" "$artifact" >>"$GITHUB_OUTPUT"
    arguments+=("--report=$report")
fi
if [ -n "$id" ]; then
    arguments+=("--id=$id")
fi
case "$FAIL_ON_POST_ERROR" in
true) arguments+=(--fail-on-post-error) ;;
false) ;;
*)
    echo "::error title=Steward::fail-on-post-error is true or false, not \"$FAIL_ON_POST_ERROR\"."
    exit 2
    ;;
esac
if [ -n "$SUMMARY_AUTHOR" ]; then
    arguments+=("--summary-author=$SUMMARY_AUTHOR")
elif [ -n "${GITHUB_TOKEN:-}" ] && [ "$DEFAULT_TOKEN" != true ]; then
    echo "::warning title=Steward::The token isn't the workflow's own, so set summary-author to the login \
it posts as. Without it, Steward looks for summaries and review comments by github-actions[bot], finds none, \
and posts the summary again on every run, and, from Steward 0.5.1 on, no review comments."
fi

echo "started=$(date -u +%s)" >>"$GITHUB_OUTPUT"
# Not `exec`, so the status can be written. A cancelled job's signal goes to
# the step's own shell, whose child this script is, either way.
status=0
# The `+` form: bash 3.2, macOS's own, calls an empty array unbound.
swift run --skip-build --package-path "$PACKAGE_PATH" "$PRODUCT" ${arguments[@]+"${arguments[@]}"} || status=$?
echo "status=$status" >>"$GITHUB_OUTPUT"
if [ "$status" -ge 129 ]; then
    echo "::error title=Steward::The Dangerfile ended with status $status. A crash is a bug in Steward: please \
report it privately, with the commit, by choosing Report a vulnerability on swift-steward's Security tab, \
https://github.com/marosoaie/swift-steward/security; the pull request's changed files may be needed to \
reproduce it."
fi
exit "$status"
