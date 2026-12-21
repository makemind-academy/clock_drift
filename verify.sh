#!/bin/bash
# clock-drift — verified in AppPlayer. Prerequisites: tools/appplayer.py header.
set -euo pipefail
cd "$(dirname "$0")"
echo "   [build] doors (C stand-in for the two door sensors)"
( cd doors && cc -O2 -o doors doors.c )
echo "   [1/2] drift_server (dart analyze)"
( cd drift_server && dart pub get >/dev/null && dart analyze | tail -1 )
echo "   [2/2] open in AppPlayer, drive it, capture"
rm -f captures/*.png
python3 verify.py
COUNT=$(ls captures/*.png | wc -l | tr -d ' ')
[ "$COUNT" -eq 2 ] || { echo "   expected 2 captures, got $COUNT"; exit 1; }
