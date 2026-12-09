#!/bin/sh
# Hellmate - join a network game:  ./hellmate-join.sh 192.168.1.20
cd "$(dirname "$0")"
HOST="$1"
if [ -z "$HOST" ]; then printf "Host's IP address: "; read HOST; fi
exec gzdoom -iwad doom2.wad -file hellmate.pk3 -join "$HOST"
