@echo off
rem Hellmate - host a two-player network game (forward UDP port 5029 for internet play).
rem Optional chess clock: add for example +chess_clock 2  (3 min + 2 sec a move)
gzdoom.exe -iwad doom2.wad -file hellmate.pk3 -host 2
