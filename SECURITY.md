# Security policy

The Action builds and runs a Dangerfile, which is the pull request's own
code, with the token it's given. It's built so that its inputs can't run
anything the workflow didn't ask for.

## What the Action guarantees

- **Inputs are data, never script.** They reach the Action's scripts
  through `env:`, never expanded into a `run:` script. `swift-version`
  must be a version or a snapshot's name, starting with a letter or a
  digit, so it can't reach swiftly as an option, and `id` 1 to 64
  characters from `A-Z`, `a-z`, `0-9`, `.`, `_` and `-`, so it can't end
  the comments' hidden first line or start another. `report-artifact` must
  be on one line, since its name goes to the step's outputs.
- **What it runs is pinned.** Every action it uses is pinned to a full
  commit SHA, so a moved tag can't change it.
- **What it installs is verified.** It checks swiftly's download against
  swift.org's signing keys before running it, and swiftly verifies the
  toolchains it installs.
- **The token goes to two steps.** The step that runs the Dangerfile
  gets `token` in its environment, and so does the one that replaces the
  summary comment when the Dangerfile didn't finish. That one runs after
  the Dangerfile, as the report's upload does, with the same token, so a
  pull request gains nothing from it. Its comment is fixed text, with the
  `id` when there is one, and only two things from the pull request go
  into it: the head commit's SHA, checked to be one, and the Dangerfile's
  exit status, used only when it's all digits and written as a number,
  with the name of the signal it stands for, from node's own table, when
  it stands for one.

## What the Action doesn't protect against

The Dangerfile is the pull request's code, so a pull request can change
its own check and read the token it runs with. Steward's
[security model](https://github.com/marosoaie/swift-steward/blob/main/docs/quickstart.md#security-model)
says what that means for branch protection and tokens.

## Reporting a vulnerability

Report it through swift-steward's private vulnerability reporting: on
[swift-steward's **Security** tab](https://github.com/marosoaie/swift-steward/security),
choose **Report a vulnerability**, and say it's about the Action. The
report stays private between you and the maintainer until a fix is
published. Include the workflow and inputs that trigger the problem, and
the Action's version or commit.

## Supported versions

The Action is pre-1.0. Fixes land on `main` and ship in the next
release; earlier releases don't get backported fixes.
