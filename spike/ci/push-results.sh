#!/usr/bin/env bash
# Force-pushes the results/ folder to $RESULTS_BRANCH as a fresh, parentless
# commit, so only the latest run of each job is kept there.
#
# Depends on nothing earlier in the job: if no results were produced it still
# pushes a note saying so.
set -uo pipefail

: "${WORKSPACE:?}" "${RESULTS_BRANCH:?}"

cd "$WORKSPACE" || exit 1
mkdir -p results
if [[ -z "$(ls -A results)" ]]; then
  echo "The job produced no results before this step ran." > results/NO-RESULTS.txt
fi

git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"

git checkout --orphan "$RESULTS_BRANCH" || exit 1
git rm -r -q --cached . || exit 1
git add results || exit 1
git commit -q -m "Spike results ($RESULTS_BRANCH)" || exit 1
if git push --force origin "HEAD:refs/heads/$RESULTS_BRANCH"; then
  echo "::notice title=spike-results::pushed to $RESULTS_BRANCH"
else
  echo "::error title=spike-results::could not push $RESULTS_BRANCH"
  exit 1
fi

echo "results pushed to $RESULTS_BRANCH"
