#!/bin/sh
# Hellmate - host a two-player network game (forward UDP port 5029 for internet play).
# Optional chess clock: ./hellmate-host.sh +chess_clock 2   (3 min + 2 sec a move)
cd "$(dirname "$0")"
exec gzdoom -iwad doom2.wad -file hellmate.pk3 -host 2 "$@"
