# Contributing

1. Run `python3 build.py` to produce `dist/hellmate.pk3` (needs Pillow).
2. Test in GZDoom 4.14 or newer:
   `gzdoom -iwad doom2.wad -file dist/hellmate.pk3`
3. Self-tests (open the console afterwards and look for `HELLMATE` lines):
   - `+chess_devtest 1 +map MAP01`: perft move counts, AI search checks,
     notation and AI speed. Must end with `selftest PASSED`.
   - `+chess_mode 2 +chess_devtest 2 +chess_startmenu 0 +map MAP01`: a scripted
     hotseat game through the real click path (promotion picker, take-back,
     Scholar's Mate).
   - Network: start two copies, one with `-host 2 +chess_devtest 3 +chess_syncdebug 1`
     and one with `-join 127.0.0.1 -port 5030`. Both logs must show identical
     `HELLMATE SYNC` lines.
4. **Network safety rule:** anything that changes the game must run in play
   scope and depend only on synchronised input (fire buttons, view angles,
   netevents). Never read `consoleplayer`, wall-clock time or anything
   machine-specific there. Per-machine things (HUD, sounds, menus) belong in
   ui scope.
5. Keep ZScript compatible with `version "4.14"`.
