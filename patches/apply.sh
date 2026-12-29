#!/usr/bin/env bash
# Apply the patches in this folder to a touchHLE v0.3.0 source tree.
#
#   bash apply.sh <touchHLE source folder>
#
# A copy of what was applied is kept in .git/mc2-applied.patch, so that an older
# version of the patches can be taken out before the new one goes in.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
cd "$1"
applied=$(git rev-parse --absolute-git-dir)/mc2-applied.patch
new=$(mktemp)
trap 'rm -f "$new"' EXIT

# No two patches change the same file, so they can be treated as one.
cat "$here"/0*.patch | tr -d '\r' > "$new"

if git apply --reverse --check "$new" 2>/dev/null; then
  echo "already applied"
else
  if [ -f "$applied" ]; then
    git apply --reverse "$applied" || {
      echo "The source in $1 has other changes, so the old patches can't be removed." >&2
      echo "Undo those changes (see 'git status' and 'git diff' there) and try again." >&2
      exit 1
    }
    rm "$applied"
    echo "removed the previous version"
  fi
  git apply "$new"
  echo "applied $(ls "$here"/0*.patch | wc -l) patches"
fi
cp "$new" "$applied"
