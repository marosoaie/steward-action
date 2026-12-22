#!/usr/bin/env bash
# Checks what GITHUB_TOKEN may do with the pull request's comments, and
# what Steward left there, for this repository's CI.
#
#   comments.sh probe allowed|forbidden
#       Creates, updates and deletes a comment, and checks GitHub's answers:
#       201, 200 and 204, or a creation refused with 403.
#   comments.sh plant
#       Posts two summary comments, as racing runs would, so the newer is a
#       duplicate even when the pull request has no summary yet, and writes
#       the newer one's id to GITHUB_OUTPUT as `id`.
#   comments.sh gone <id>
#       Checks that the comment is deleted and one summary comment is left.
#   comments.sh says <text>...
#       Checks that the oldest summary comment holds each text, and, when
#       ID is set, that its id is that. Writes its id and the time it was
#       last written to GITHUB_OUTPUT, as `id` and `updated`.
#   comments.sh clear [<id>]
#       Deletes every summary comment, or with <id> every comment whose
#       first line is the marker for <id>, so the next one is created.
#   comments.sh touch
#       Rewrites the oldest summary comment, or posts one, as Steward posting
#       would; run by the Dangerfile tests/unfinished's STOP=touch.
#   comments.sh kept <id> <updated>
#       Checks that one summary comment is left, the one with this id, that
#       it was written after <updated>, and that it says neither that
#       Steward didn't finish nor what `touch` planted.
#   comments.sh review-comment
#       Checks that Steward left one review comment, that it's on COMMIT,
#       and that it's at the line its text names in a code span, as the
#       Dangerfile `OneReviewComment` posts it.
#   comments.sh no-review-comments
#       Checks that Steward left no review comment.
#   comments.sh keyed <id> <text>...
#       Checks that one comment's first line is the marker for <id>, that
#       it holds each text, and, when KEYED is set, that its id is that.
#       Writes its id to GITHUB_OUTPUT as `keyed`.
#
# Needs GITHUB_TOKEN, PULL_REQUEST, the variables Actions sets, and gh.
set -euo pipefail

marker='<!-- steward-summary -->'
planted="Planted by a Dangerfile that then exits with 2, as Steward does when it posts and then can't finish."
response=$(mktemp)
list=$(mktemp)

# Prints the status of a request to the repository's API, and keeps the
# response's body in $response.
api() {
    local method=$1 path=$2
    shift 2
    curl -sS -o "$response" -w '%{http_code}' -X "$method" \
        -H "Authorization: Bearer $GITHUB_TOKEN" \
        -H 'Accept: application/vnd.github+json' \
        -H 'X-GitHub-Api-Version: 2022-11-28' \
        "$GITHUB_API_URL/repos/$GITHUB_REPOSITORY/$path" "$@"
}

expect() {
    local what=$1 expected=$2 status=$3
    echo "$what: $status"
    if [ "$status" != "$expected" ]; then
        echo "::error::$what answered $status, not $expected: $(command_message "$(cat "$response")")"
        exit 1
    fi
}

body() {
    jq -n --arg body "$1" '{body: $body}'
}

# Lists Steward's comments of a kind, `issues` for the summary or `pulls`
# for review comments, whose first line, less a CR, is the marker $2 or,
# without it, the one with no id, in $list, oldest first, one JSON object a
# line, from every page, as Steward reads them. A file, not a pipe into
# `head`, which under pipefail can fail on SIGPIPE. jq rather than gh's
# --jq, which has no --arg, so the marker stays data.
stewards() {
    GH_TOKEN=$GITHUB_TOKEN gh api --paginate "repos/$GITHUB_REPOSITORY/$1/$PULL_REQUEST/comments?per_page=100" |
        jq -c --arg marker "${2:-$marker}" '.[] | select(.user.login == "github-actions[bot]"
            and (.body | split("\n")[0] | rtrimstr("\r")) == $marker)
            | {id, body, updated_at, path, line, commit_id}' \
            >"$list"
}

summaries() {
    stewards issues
}

# $1 as a workflow command's message: `%`, CR and LF percent-encoded, so
# text from the API, such as a path, can't end the command or start another.
command_message() {
    local text=${1//%/%25}
    text=${text//$'\r'/%0D}
    printf '%s' "${text//$'\n'/%0A}"
}

case $1 in
probe)
    status=$(api POST "issues/$PULL_REQUEST/comments" --data "$(body "A permissions probe, deleted right away.")")
    if [ "$2" = forbidden ]; then
        expect "Creating a comment" 403 "$status"
        exit 0
    fi
    expect "Creating a comment" 201 "$status"
    id=$(jq -r .id "$response")
    expect "Updating it" 200 "$(api PATCH "issues/comments/$id" --data "$(body "A permissions probe, updated.")")"
    expect "Deleting it" 204 "$(api DELETE "issues/comments/$id")"
    ;;
plant)
    for which in older newer; do
        status=$(api POST "issues/$PULL_REQUEST/comments" \
            --data "$(body "$marker
A summary comment planted for Steward to keep, if it's the oldest, or delete.")")
        expect "Planting the $which summary" 201 "$status"
    done
    echo "id=$(jq -r .id "$response")" >>"$GITHUB_OUTPUT"
    ;;
gone)
    expect "Reading the planted summary" 404 "$(api GET "issues/comments/$2")"
    summaries
    expect "Summary comments left" 1 "$(($(wc -l <"$list")))"
    ;;
says)
    shift
    summaries
    oldest=$(head -n 1 "$list")
    if [ -z "$oldest" ]; then
        echo "::error::The pull request has no summary comment."
        exit 1
    fi
    text=$(jq -r .body <<<"$oldest")
    echo "$text"
    for expected in "$@"; do
        if [[ $text != *"$expected"* ]]; then
            echo "::error::The summary comment doesn't say \"$expected\"."
            exit 1
        fi
    done
    id=$(jq -r .id <<<"$oldest")
    updated=$(jq -r .updated_at <<<"$oldest")
    expect "The summary comment's id" "${ID:-$id}" "$id"
    printf 'id=%s\nupdated=%s\n' "$id" "$updated" >>"$GITHUB_OUTPUT"
    ;;
clear)
    stewards issues "${2:+<!-- steward-summary:$2 -->}"
    while read -r id; do
        expect "Deleting the summary $id" 204 "$(api DELETE "issues/comments/$id")"
    done < <(jq -r .id <"$list")
    ;;
touch)
    summaries
    id=$(head -n 1 "$list" | jq -r .id)
    summary=$(body "$marker
$planted")
    if [ -n "$id" ]; then
        expect "Rewriting the summary" 200 "$(api PATCH "issues/comments/$id" --data "$summary")"
    else
        expect "Posting a summary" 201 "$(api POST "issues/$PULL_REQUEST/comments" --data "$summary")"
    fi
    ;;
kept)
    summaries
    expect "Summary comments left" 1 "$(($(wc -l <"$list")))"
    expect "The summary comment's id" "$2" "$(jq -r .id <"$list")"
    text=$(jq -r .body <"$list")
    updated=$(jq -r .updated_at <"$list")
    echo "$text"
    echo "Last written at $updated, after $3?"
    # ISO 8601 times in UTC sort as strings.
    if [[ ! $updated > $3 ]]; then
        echo "::error::The summary comment wasn't written since $3."
        exit 1
    fi
    for stale in "Steward didn't finish" "$planted"; do
        if [[ $text == *"$stale"* ]]; then
            echo "::error::The summary comment still says \"$stale\"."
            exit 1
        fi
    done
    ;;
review-comment)
    stewards pulls
    cat "$list"
    expect "Steward's review comments" 1 "$(($(wc -l <"$list")))"
    expect "The review comment's commit" "$COMMIT" "$(jq -r .commit_id <"$list")"
    place=$(jq -r '"\(.path):\(.line)"' <"$list")
    # codeSpan's spelling for most paths: one backtick each side, no
    # padding. A backtick in the path makes the fence longer, a leading
    # space pads it, and a line break becomes a space, so for those this
    # check fails though the comment is right.
    if [[ $(jq -r .body <"$list") != *"at \`$place\`."* ]]; then
        echo "::error::The review comment at $(command_message "$place") doesn't name that line."
        exit 1
    fi
    ;;
no-review-comments)
    stewards pulls
    cat "$list"
    expect "Steward's review comments left" 0 "$(($(wc -l <"$list")))"
    ;;
keyed)
    keyed="<!-- steward-summary:$2 -->"
    shift 2
    stewards issues "$keyed"
    cat "$list"
    expect "Comments with $keyed" 1 "$(($(wc -l <"$list")))"
    text=$(jq -r .body <"$list")
    for expected in "$@"; do
        if [[ $text != *"$expected"* ]]; then
            echo "::error::The comment with $keyed doesn't say \"$expected\"."
            exit 1
        fi
    done
    id=$(jq -r .id <"$list")
    expect "The comment's id" "${KEYED:-$id}" "$id"
    echo "keyed=$id" >>"$GITHUB_OUTPUT"
    ;;
*)
    echo "Usage: comments.sh probe allowed|forbidden | plant | gone <id> | says <text>... | clear [<id>] | touch \
| kept <id> <updated> | review-comment | no-review-comments | keyed <id> <text>..." >&2
    exit 2
    ;;
esac
