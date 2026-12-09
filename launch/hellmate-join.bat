@echo off
rem Hellmate - join a network game.
set /p HOST="Host's IP address: "
gzdoom.exe -iwad doom2.wad -file hellmate.pk3 -join %HOST%
