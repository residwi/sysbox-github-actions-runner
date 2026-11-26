#!/usr/bin/env bash
# Removes each setup-* tool version (<repo>/<tool>/<version>) whose files no job has read in TOOLCACHE_TTL_DAYS days.
# Run daily as root by ci-toolcache-clean.timer. Relies on atime, which Ubuntu's default relatime updates once a day.
set -euo pipefail

TOOLCACHE_DIR=${TOOLCACHE_DIR:-/var/lib/ci-runner/toolcache}
TOOLCACHE_TTL_DAYS=${TOOLCACHE_TTL_DAYS:-14}
if ! [[ $TOOLCACHE_TTL_DAYS =~ ^[1-9][0-9]{0,3}$ ]]; then
  echo "TOOLCACHE_TTL_DAYS must be a whole number of days, got '$TOOLCACHE_TTL_DAYS'" >&2
  exit 1
fi
[ -d "$TOOLCACHE_DIR" ] || exit 0
root=$(realpath -- "$TOOLCACHE_DIR")

# Jobs own everything below <repo> and run while this does. cd -P pins each <repo>/<tool> directory, and the check
# reads the pinned one: a path component a job swaps for a symlink later cannot redirect this root-run deletion.
# Inside it, find and rm never follow symlinks; rm on a swapped ./<version> removes only the link.
find "$root" -mindepth 2 -maxdepth 2 -type d -print0 | while IFS= read -r -d '' tooldir; do
  (
    cd -P -- "$tooldir" 2>/dev/null || exit 0
    case $(pwd -P) in "$root"/*) ;; *) echo "skipping $tooldir: resolves outside $root" >&2; exit 0 ;; esac
    find . -mindepth 1 -maxdepth 1 -type d -print0 | while IFS= read -r -d '' version; do
      if [ -z "$(find "$version" -type f -atime "-$TOOLCACHE_TTL_DAYS" -print -quit)" ]; then
        echo "removing $tooldir/${version#./} (unused for $TOOLCACHE_TTL_DAYS days)"
        rm -rf -- "$version"
      fi
    done
  )
done
