# Changelog

## 1.0.0 (2026-12-09)
First public release.

- **Network play:** two players over the network (`-host 2` / `-join`).
  Colours are assigned automatically and rematches swap them. Take-backs, draw offers and new games mid-game are requests your
  opponent accepts. Resign with R (press twice). A chime plays when it becomes
  your move. If your opponent quits you win, and you can carry on against the AI.
- **Refined hotseat:** the camera swings round to the side to move after every
  move, big turn announcements, and a draw by agreement needs a second press.
- **Chess clocks** for hotseat and network games (1, 3+2, 5, 5+3, 10, 10+5,
  15+10, 30), with loss on time, or a draw when the opponent cannot mate.
- **Promotion picker:** the four candidate monsters appear in front of you;
  aim and fire. An option makes it always promote to a queen.
- **New Game menu** at the start: opponent, AI strength, clock, hotseat view.
- **A new AI:** resumable alpha-beta search with iterative deepening, killer
  moves and a history table. Smooth frame rate at every strength, deterministic
  in network games. Strengths: Pushover, Easy, Normal, Hard, Brutal
  (searches 6 to 7 plies ahead). The AI accepts a draw offer only when it is losing.
- **Selecting what you see:** clicks now pick against the monsters' visible
  size instead of their collision boxes, so a tall piece no longer "covers"
  the pawn you can see behind it.
- **Views:** V cycles your side, top-down and a low angle.
- **HUD:** player bars with names, clocks, captured pieces and material lead;
  move list in standard algebraic notation (e4, Nf3, exd6, O-O, e8=Q+); a
  prompt line for offers and confirmations; controls help (H).
- **PGN** of every finished game printed to the console.
- Revenants punch when their target is next to them; heavy pieces gib their
  victims; every hit makes the victim flinch.
- Requires GZDoom 4.14 or newer.

## 0.1.0
- First version: full chess rules, Doom II monsters as pieces, AI, hotseat,
  procedural board and arena.
