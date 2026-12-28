#!/bin/bash
# DC-0169: writes the user manual as the website's pages.
#
# The manual is one set of Markdown chapters bundled in the app
# (DirectorsChairServices/Sources/DirectorsChairServices/Manual/Chapters).
# This writes them as static pages, plus each chapter as Markdown and an
# llms.txt index for AI agents, into the website's source:
#
#   ../directorschair-server/nginx/site/manual     served at https://directorschair.app/manual/
#
# Usage: scripts/build-manual-site.sh [output folder] [address the pages are served at]
# It only writes files. Publishing the site is a server deployment and is the owner's call.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${1:-$(cd .. && pwd)/directorschair-server/nginx/site/manual}"
BASE="${2:-https://directorschair.app/manual/}"
# Start clean, so a chapter that was removed or renamed leaves no page behind.
if [ -d "$OUT" ]; then find "$OUT" -maxdepth 1 -type f \( -name '*.html' -o -name '*.md' -o -name '*.css' -o -name '*.js' -o -name 'llms.txt' \) -delete; fi
mkdir -p "$OUT"
( cd DirectorsChairServices && DC_MANUAL_SITE="$OUT" DC_MANUAL_SITE_BASE="$BASE" \
    swift test --filter ManualTests/testWritesTheShippedManualWhenAsked 2>&1 | grep -E "error:|failed|Executed" | tail -1 )
test -f "$OUT/index.html" || { echo "the manual was not written to $OUT" >&2; exit 1; }
echo "manual: $(ls "$OUT"/*.html | wc -l | tr -d ' ') pages, $(ls "$OUT"/*.md | wc -l | tr -d ' ') Markdown chapters, llms.txt -> $OUT"
