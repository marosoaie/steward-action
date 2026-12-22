# Steward Action

Runs a [Steward](https://github.com/marosoaie/swift-steward) Dangerfile on a
pull request and posts what its rules find as one comment, kept up to date
on every push, and as review comments on their lines where the rules opt
in. Steward is a pure-Swift Danger: the rules are Swift, in a `Dangerfile/`
package beside your own, and there's no Node or separate binary. The
[quickstart](https://github.com/marosoaie/swift-steward/blob/main/docs/quickstart.md)
sets up the package; this Action runs it.

**Versions.** Pin an exact tag, as the usage below does, or a full commit
SHA: under 0.x a minor release may break, and a branch name would run
whatever lands there next. A moving `v1` tag waits for 1.0.

## Usage

Save this as `.github/workflows/steward.yml`:

```yaml
name: Steward

on:
  pull_request:
    types: [opened, synchronize, reopened, edited, ready_for_review]

permissions:
  contents: read
  pull-requests: write

concurrency:
  group: ${{ github.workflow }}-${{ github.event.pull_request.number }}
  cancel-in-progress: true

jobs:
  steward:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7
      - uses: marosoaie/steward-action@v0.3.0
```

With the package at `Dangerfile/` and its executable called `Dangerfile`,
as the template has them, it needs no `with:`. The Action:

1. Stops with an error on any event but `pull_request`.
2. Uses the runner's Swift, or installs one with
   [swiftly](https://github.com/swiftlang/swiftly) (see
   [Runners](#runners)).
3. Trusts the workspace for git (`safe.directory`), which a container job
   needs.
4. Fetches the history Steward needs (see [History](#history)).
5. Builds the executable, from scratch on every run (see
   [Building](#building)).
6. Runs it with `swift run`. Steward posts or updates the summary comment
   and any review comments (see [Review comments](#review-comments)),
   writes the job summary, and exits with 1 when a rule finds a failure,
   which fails the step.
7. Uploads Steward's JSON report as an artifact, which a summary too long
   for the comment points at.
8. Unless the Dangerfile ended with 0 or 1, having reported, replaces the
   summary comment with one that says Steward didn't finish (see
   [When the Dangerfile doesn't finish](#when-the-dangerfile-doesnt-finish)).

## Inputs

| Input | Default | What it does |
|---|---|---|
| `package-path` | `Dangerfile` | The Dangerfile package's directory, relative to the repository's root |
| `product` | `Dangerfile` | The package's executable product, which runs the rules |
| `token` | `${{ github.token }}` | The token Steward posts with. Empty posts nothing, with a warning |
| `summary-author` | Steward's, `github-actions[bot]` | The login the token posts as, whose summary and review comments Steward updates (`--summary-author`) |
| `fail-on-post-error` | `false` | `true` fails the step when the summary or the review comments can't be posted (`--fail-on-post-error`) |
| `id` | none | Keeps this run's summary and review comments apart from other Steward runs' on the pull request (`--id`); see [Several Steward jobs](#several-steward-jobs) |
| `report-artifact` | `steward-report` | The name of the report's artifact, `steward-report-<id>` by default with an `id`; empty writes no report |
| `swift-version` | runner's | On Linux, the Swift version to install with swiftly, such as `6.2` or `6.2.1`, unless the runner's Swift is that version already |

The output `report` is the report's path, empty when `report-artifact` is.

**Another token.** With a personal access token or a GitHub App's
installation token as `token`, set `summary-author` to the account it
posts as (a user's login, or `<app-slug>[bot]` for an app). Steward only
updates the summaries and review comments that account wrote, so without
it, it finds none and posts the summary again on every run. Steward 0.5.1
or later then warns, naming the account to set, and posts no review
comments, which it would post again too. With `fail-on-post-error: true`
the step then fails, whether or not the Dangerfile asks for review
comments. The Action warns too when `token` isn't the workflow's and
`summary-author` is empty.

**The token is visible to the pull request's code.** The step that runs
the Dangerfile, which is the pull request's code, gets `token` in its
environment, so a pull request can read it. Give a token of your own only
what a pull request's author may do: comment on this repository's pull
requests, and nothing more. Steward's
[security model](https://github.com/marosoaie/swift-steward/blob/main/docs/quickstart.md#security-model)
has the rest.

**Posting failures.** When posting fails, for a missing permission, an
outage or a rate limit, Steward warns, and the findings alone decide the
step's outcome; the job summary and the report have them either way.
`fail-on-post-error: true` makes a failed post fail the step instead.

## Review comments

With Steward 0.5.0 or later, a Dangerfile can also have findings posted
as review comments on their lines in Files changed, where people can
reply to them. It opts in with `.postingReviewComments()` on a rule or a
group of rules, or `.postingReviewComment()` on one finding:

```swift
static var rules: [Rule] {
    Rule.diagnosticsOnChangedLines(in: [.swiftLint("swiftlint.log")])
        .postingReviewComments()
}
```

Only a finding on a line the pull request adds or rewrites gets one, at
most 25 a run, normally in one review. Later runs edit and delete them
as the findings change. The summary comment shows every finding either
way; from Steward 0.5.2 on, a finding with a review comment in place
gets no annotation. The workflow needs nothing more:
`pull-requests: write` covers review comments, and with another token,
`summary-author` names the account whose review comments Steward keeps
too. A pull request from a fork gets none, as it gets no summary comment.
Steward's
[quickstart](https://github.com/marosoaie/swift-steward/blob/v0.6.0/docs/quickstart.md#2-write-the-rules)
shows the opt-in, and its
[design, section 9](https://github.com/marosoaie/swift-steward/blob/v0.6.0/docs/danger.md#9-review-comments-step-54)
has the rest.

## When the Dangerfile doesn't finish

Posting the summary is Steward's last act. When the Dangerfile doesn't
build, ends with a status other than 0 or 1 (a crash, another signal, or
Steward's 2, for a run it couldn't complete), or never runs because an
earlier step failed, there's no summary for the commit, and the comment
from an earlier push would read as current beside the red check. So the
Action replaces it with this:

> **Steward didn't finish** on 4c95447: the Dangerfile didn't build.
>
> This commit hasn't been checked. The [workflow run](#) has the log.

With an `id`, the first line starts with it, as Steward's own summary
does: "`lint`: **Steward didn't finish** on 4c95447: …".

The reason is one of:

- the Dangerfile didn't build
- the Dangerfile was stopped by SIGILL (status 132), or another signal: a
  crash traps with SIGILL on x86-64 and SIGTRAP on arm64
- the Dangerfile exited with status 2, Steward's for a run it couldn't
  complete
- the Dangerfile exited with status *n*, for any other status
- the Action stopped before the Dangerfile ran

When a signal stopped it, the comment also asks for the crash, a bug in
Steward, to be reported privately, with the commit, through
**Report a vulnerability** on
[swift-steward's **Security** tab](https://github.com/marosoaie/swift-steward/security).
For any status from 129 up, the run's log has an error asking the same,
so a run that posts no comment asks too.

It finds the comment as Steward does, by `summary-author` and the hidden
first line, which names the `id` when there is one, and keeps that line,
so the next run that reports updates the same comment. With no summary
comment yet, it posts one. It writes
nothing when:

- the job was cancelled, or `token` is empty. A job that reaches its
  `timeout-minutes` counts as cancelled too, so its comment stays as it
  was until the next run;
- the `id` is one the Action refuses: it stops with an error before it
  builds anything, and leaves every summary comment as it was, with a
  warning;
- the pull request's head has moved on: the newer commit's run posts;
- a summary comment was written since the Dangerfile started, as when
  Steward posted and then exited with 2. The start is taken on the
  runner's clock and compared on GitHub's, so a runner whose clock is off
  doesn't change the answer.

The step runs `scripts/crash-comment.js` with
[actions/github-script](https://github.com/actions/github-script), on the
node every runner has for actions: a `swift` container has no `curl` or
`jq`. The job has failed already, so it can't change the outcome, and when
it can't post, with a read-only token such as a fork's, it warns.

## Permissions

```yaml
permissions:
  contents: read
  pull-requests: write
```

`pull-requests: write` is the only permission Steward needs for its
comments: with it alone, the workflow's token creates, updates and deletes
a pull request's comments, review comments included. GitHub's REST
documentation lists `issues: write` as enough too, but on a pull request
it isn't: the token gets 403, "Resource not accessible by integration".
This repository's CI checks all three, and that `pull-requests: read`
can't post (see [Development](#development)).
`contents: read` lets the job check out a private repository. Set both
explicitly: new repositories give `GITHUB_TOKEN` read-only permissions by
default.

A pull request from a fork gets a read-only token: the rules run, the job
summary has the findings, and Steward posts nothing, with a notice. A
Dependabot pull request gets a read-only token too, and posting fails
with a warning.

## One run per pull request

The `concurrency` group is part of the usage, and the Action can't set it
itself: GitHub reads `concurrency` from the workflow, not from an action.
It cancels a pull request's running Steward job when a newer one starts.
GitHub's comment API has no locking, so two runs posting to one pull
request at the same time can leave a duplicate summary, or none until the
next run; without the group, that's unsupported. The group's name starts
with the workflow's, because the names are shared by every workflow in the
repository. For the same reason, several Dangerfiles, workflows, jobs or
matrix entries posting to one pull request need an `id` each (see
[Several Steward jobs](#several-steward-jobs)); without one, they'd
overwrite each other's summary.

## Several Steward jobs

Each job, workflow or matrix entry that runs Steward on a pull request
needs its own `id` to keep its own summary and review comments; one of
them may go without. A run with an id marks its comments with
`<!-- steward-summary:<id> -->` and touches only the comments whose first
line is that, and a run without one only those with the plain
`<!-- steward-summary -->`, so giving an existing job an id leaves its old
summary and review comments behind, for you to delete. An id is 1 to 64
characters from `A-Z`, `a-z`, `0-9`, `.`, `_` and `-`; the Action stops
with an error before building anything when it isn't. With an id, the
report's artifact is `steward-report-<id>` unless `report-artifact` names
one other than `steward-report`, so the entries of a matrix don't replace
each other's.

It needs Steward 0.6.0 or later: an earlier Steward stops with an error
about the unknown option, and the Action then posts, or replaces, that
id's summary with one saying Steward didn't finish. Each run posts its
review comments in a review of its own, as the same account, and two
reviews at once haven't been tried: if GitHub refuses a run's review,
that run warns, or fails with `fail-on-post-error`, and posts those
review comments on its next run. Steward's
[quickstart](https://github.com/marosoaie/swift-steward/blob/v0.6.0/docs/quickstart.md#several-dangerfiles-on-one-pull-request)
has the rest.

For a matrix, give each entry its id, quoted when YAML would read it as
a number: `'1.10'`, since `1.10` reaches the Action as `1.1`. An entry
without an `id` key passes an empty one, so such entries share the plain
marker and the `steward-report` artifact, and overwrite each other's:

```yaml
    strategy:
      fail-fast: false
      matrix:
        include:
          - { id: app, package-path: Dangerfile }
          - { id: tools, package-path: Tools/Dangerfile }
```

and pass it to the Action's step:

```yaml
        with:
          package-path: ${{ matrix.package-path }}
          id: ${{ matrix.id }}
```

## Events

`pull_request` with the default activity types (`opened`, `synchronize`,
`reopened`) and two more: `edited`, so rules about the title and
description run again when those change, and `ready_for_review`, for rules
that treat drafts differently. From Steward 0.6.1 on, it also runs on
`stacked`, which GitHub sends when a pull request joins a stack, as it
does on `synchronize`. Steward refuses every other activity type and
event, `push` and `pull_request_target` included.

## History

Steward reads the pull request as GitHub's Files changed tab shows it,
from the merge base to the head, and maps build logs from the merge
commit `actions/checkout` checks out to the head. So it needs the base and
head commits, with their history back to the merge base on every path.
The Action fetches them itself:

- With `actions/checkout`'s default `fetch-depth: 1`, or any shallow
  checkout, it fetches the whole history of the base and head commits
  (`git fetch --unshallow`), by SHA, so a fork's head comes too.
- With `fetch-depth: 0`, it fetches nothing.

The fetch uses the credentials `actions/checkout` keeps by default. In a
private repository checked out with `persist-credentials: false`, use
`fetch-depth: 0` instead.

## Runners

- **Ubuntu.** GitHub's Ubuntu images have Swift preinstalled (6.4 in
  October 2026), which the Action uses unless `swift-version` asks for
  another. `swift-version` needs a build for the runner's Ubuntu:
  `ubuntu-latest` is Ubuntu 26.04, whose first Swift release is 6.4, so
  an older Swift needs `runs-on: ubuntu-24.04` or a `swift` container.
  A runner without Swift gets the latest release from swiftly,
  which needs `curl`, `gpg` and the toolchain's system packages (the
  Action installs those with `sudo` when it can). The Action puts that
  toolchain itself on `PATH`, for the rest of the job too, so a
  `.swift-version` file in the repository doesn't send swiftly's `swift`
  to another one. Swift 6.4's `swift run` logs two warnings there before
  Steward's output:
  `safeExec: signal(32, SIG_DFL) failed: Invalid argument`, and the same
  for 33. They're harmless: SwiftPM resets every signal's handler before
  it starts the Dangerfile, and glibc keeps those two signals for itself.
- **A container job** (`container: swift:6.2`) uses the image's Swift. The
  image needs `git`, so that `actions/checkout` makes a real checkout.
- **macOS** (`macos-26`, as Steward needs macOS 26) uses the selected
  Xcode's Swift; `swift-version` is an error there.

Steward needs Swift 6.2 or later.

## Build logs

Steward's built-in rule, `Rule.diagnosticsOnChangedLines(in:)`, reads
build and lint logs that earlier steps of the same job wrote. Build before
the Action, and run it even when the build fails, so it reports a broken
build's errors. Colours, which Swift 6.4 writes even into a pipe, are
fine: Steward reads past them.

```yaml
steps:
  - uses: actions/checkout@v7
  - name: Build
    shell: bash
    run: swift build 2>&1 | tee build.log
  - uses: marosoaie/steward-action@v0.3.0
    if: ${{ !cancelled() }}
```

## Building

The Action builds the Dangerfile from scratch on every run, and caches
nothing between runs. The template's rules build in about half a minute
on an Ubuntu runner; rules that build swift-syntax take about two
minutes. A build restored from a cache is code the job runs with its
token, and a pull request's own runs can write that cache, so a later
run could execute a build its own commit's source didn't produce. Don't
cache the package's `.build` in the Steward job either. Commit
`Package.resolved`: it pins the Steward revision the rules run with.

## Development

This repository's own pull requests run the Action from their checkout
(`uses: ./`), on the fixture `Dangerfile/` package at the root, which is
also this repository's own checks: actions pinned to commit SHAs, and every
input documented here.

- **Steward** (`.github/workflows/steward.yml`) is the usage above, and
  posts the pull request's summary comment. With the `check-permissions`
  label, from the next push or edit on, it also checks what the workflow's token can do with comments
  under `pull-requests: write` alone (create, update and delete, and
  Steward deleting a planted second summary), and that `issues: write`
  alone and `pull-requests: read` can't create one. Then it runs the
  Action on `tests/unfinished`, Dangerfiles that crash, exit with 2, don't
  build, and post before exiting with 2, and checks what each leaves in the
  summary comment, that a run with an `id` posts a comment of its own and
  leaves the summary alone, that Steward with that `id` replaces that
  comment and uploads its report as `steward-report-<id>`, and that the
  next run without one that reports updates the summary. Last, it runs
  the fixture's `OneReviewComment`, whose one
  finding opts in, checks that its review comment is on the head commit
  and the line its text names, and checks that a run of the fixture's own
  checks, which don't opt in, deletes it.
- **CI** (`.github/workflows/ci.yml`) lints the workflows and scripts with
  actionlint and ShellCheck, checks which `swift-version` values the
  setup script accepts, which `id` values `scripts/check-id.sh` accepts,
  what `scripts/run.sh` makes of one, and that it refuses a bad `id` or a
  `report-artifact` with a line break (`tests/id.sh`, on macOS too),
  runs the fixture's tests and
  `scripts/crash-comment.js`'s (`node --test tests/*.test.js`), and runs
  the Action in a `swift:6.2` container, on macOS, with Swift 6.2 from
  swiftly, and with a token that can't post, with and without
  `fail-on-post-error`. In the container, on macOS and with that token, it
  also runs a Dangerfile that crashes and checks that the step fails; on
  macOS, it then runs `scripts/run.sh` itself and checks that it asks for
  a report after a crash and not after a 2; in the container and with
  that token, it runs the script that replaces the comment directly and checks
  that it only warns, and, with that token, that for a head that moved on
  it writes nothing. On macOS, before anything is built, it also runs the
  Action with an invalid `id` and checks that `scripts/check-id.sh`'s step
  stopped it before Swift was set up: no report, and no
  `Dangerfile/.build`. `scripts/run.sh` checks the id again, as
  `tests/id.sh` shows.

[AGENTS.md](AGENTS.md) has the conventions, and [SECURITY.md](SECURITY.md)
what the Action guarantees and how to report a vulnerability.
