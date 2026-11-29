#!/usr/bin/env bash
# Force-pushes the results/ folder to $RESULTS_BRANCH as a fresh, parentless
# commit, so only the latest run of each job is kept there.
set -euo pipefail

: "${RESULTS_BRANCH:?}"

cd "$GITHUB_WORKSPACE"
test -d results

git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"

git checkout --orphan "$RESULTS_BRANCH"
git rm -r -q --cached .
git add results
git commit -q -m "Spike results for run $GITHUB_RUN_NUMBER ($RESULTS_BRANCH)"
git push --force origin "HEAD:refs/heads/$RESULTS_BRANCH"

echo "results pushed to $RESULTS_BRANCH"
