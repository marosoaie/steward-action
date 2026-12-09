#!/usr/bin/env bash
# Checks the id input: as the Action's step before anything is built, and
# again in run.sh before it passes the id on. Steward marks the comments
# of a run with an id `<!-- steward-summary:<id> -->`, so the id is empty,
# or 1 to 64 characters from A-Z, a-z, 0-9, `.`, `_` and `-`, as Steward's
# --id takes: nothing that could end the marker or another line.
set -euo pipefail

# The C locale, so the ranges are ASCII and the length counts bytes.
LC_ALL=C
if [ -n "${ID:-}" ] && [[ ! $ID =~ ^[A-Za-z0-9._-]{1,64}$ ]]; then
    echo "::error title=Steward::id is 1 to 64 characters from A-Z, a-z, 0-9, '.', '_' and '-'."
    exit 2
fi
