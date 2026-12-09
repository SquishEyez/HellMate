#!/bin/sh
# Hellmate - single player / hotseat. Put this next to hellmate.pk3.
cd "$(dirname "$0")"
exec gzdoom -iwad doom2.wad -file hellmate.pk3 "$@"
