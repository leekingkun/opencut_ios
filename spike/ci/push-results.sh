#!/usr/bin/env bash
# Force-pushes the results/ folder to $RESULTS_BRANCH as a fresh, parentless
# commit, so only the latest run of each job is kept there.
#
# Depends on nothing earlier in the job: if no results were produced it still
# pushes a note saying so. The commit is assembled in a separate index file,
# so the job's own checkout (rewritten lockfile, build directory) is neither
# touched nor able to get in the way.
set -uo pipefail

: "${WORKSPACE:?}" "${TEMP_DIR:?}" "${RESULTS_BRANCH:?}"

cd "$WORKSPACE" || exit 1
mkdir -p results
if [[ -z "$(ls -A results)" ]]; then
  echo "The job produced no results before this step ran." > results/NO-RESULTS.txt
fi

export GIT_INDEX_FILE="$TEMP_DIR/spike-results-index"
export GIT_AUTHOR_NAME="github-actions[bot]"
export GIT_AUTHOR_EMAIL="41898282+github-actions[bot]@users.noreply.github.com"
export GIT_COMMITTER_NAME="$GIT_AUTHOR_NAME"
export GIT_COMMITTER_EMAIL="$GIT_AUTHOR_EMAIL"
rm -f "$GIT_INDEX_FILE"

git read-tree --empty || exit 1
git add results || exit 1
tree="$(git write-tree)" || exit 1
commit="$(git commit-tree "$tree" -m "Spike results ($RESULTS_BRANCH)")" || exit 1

echo "results commit $commit contains:"
git ls-tree -r -l "$commit" | awk '{print $4, $5}' | head -n 40

if git push --force origin "$commit:refs/heads/$RESULTS_BRANCH"; then
  echo "::notice title=spike-results::pushed to $RESULTS_BRANCH"
else
  echo "::error title=spike-results::could not push $RESULTS_BRANCH"
  exit 1
fi

echo "results pushed to $RESULTS_BRANCH"
