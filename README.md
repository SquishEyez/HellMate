# HELLMATE

**Chess in the Doom engine.** A GZDoom mod by **Squisheyez**.

Every rule of chess, played with Doom II's monsters on a marble board under a
hell sky. Each capture is a small battle: the attacker shoots, bites or burns
its victim, and the victim flinches, dies (heavy pieces gib it) and teleports to
the graveyard beside the board.

Play against the computer at five strengths, hotseat with a friend on one PC,
or over the network.

| Piece  | Monster      | How it captures                                     |
|--------|--------------|-----------------------------------------------------|
| Pawn   | Zombieman    | rifle shot                                          |
| Knight | Pinky Demon  | leaps in an arc, lands beside its prey and bites    |
| Bishop | Revenant     | homing rocket, or a punch when it is right next to its target |
| Rook   | Mancubus     | raises its arm cannons and fires                    |
| Queen  | Arch-vile    | sets the victim on fire, then blasts it             |
| King   | Cyberdemon   | rocket; and if checkmated, it dies in full          |

Both armies keep the original monster sprites, with a light tint for White
and a dark tint for Black.

## What you need

- **GZDoom 4.14 or newer** (tested on 4.14.2).
- **Doom II** (`doom2.wad`). The mod uses the monster sprites, attacks, deaths
  and sounds from the game you load, so Doom II gives the original look.
  `freedoom2.wad` (free) also works, with Freedoom's monsters.

## Playing

```
gzdoom -iwad doom2.wad -file hellmate.pk3
```

Choose **New Game**. The Hellmate menu opens: pick who you play against, the
AI strength and an optional chess clock, then **Start game**. (Press Esc to
skip it and play White against a Normal AI.)

Or use the included launch scripts (see *Launch scripts* below).

### Controls

| Input              | Action                                                  |
|--------------------|---------------------------------------------------------|
| Mouse + crosshair  | Aim at a piece or a square (the square you aim at lights up) |
| **Fire**           | Select a piece, then fire on a highlighted square to move |
| **Alt-fire**       | Cancel the selection                                    |
| Move / Jump / Crouch | Fly around (you float above the board)                |
| **V**              | Change view: your side, top-down, low angle             |
| **U**              | Take back a move (in network games: ask your opponent)  |
| **O**              | Offer a draw, or accept your opponent's offer           |
| **R**              | Resign (press twice)                                    |
| **N**              | New game menu (network games: ask for a new game)       |
| **H**              | Show or hide the controls                               |

All of these can be rebound in *Options â†’ Customize Controls â†’ Hellmate Chess*.

**Promotion:** when a pawn reaches the last rank, the four choices (Arch-vile,
Mancubus, Revenant, Pinky) appear in front of you. Aim at one and fire.
(*Options â†’ Hellmate Chess Options â†’ Always promote to a queen* skips this.)

**Floor colours:** gold = selected piece, green orb = a move, red brackets = a
capture, blue = the last move, red glow = a king in check.

The HUD shows both players with their clocks and captured pieces, a mini
board, and the move list in standard notation. When a game ends, its PGN is
printed to the console (press `~`) so you can copy it into any chess program.

## Game modes

- **You vs the AI:** play White, Black or a random colour. Strengths:
  Pushover, Easy, Normal, Hard, Brutal. Pushover blunders on purpose; Brutal
  looks 6 to 7 plies (half-moves) ahead and thinks for a few seconds.
- **Hotseat:** two players on one PC. After each move the camera swings round
  to the other side of the board (you can turn this off in the menu).
- **AI vs AI:** sit back and watch.
- **Network:** two players on two PCs (below).

Chess clocks (1, 3+2, 5, 5+3, 10, 10+5, 15+10, 30 minutes) are available in
hotseat and network games. Clocks start after both sides have made their
first move.

## Network play

Network games are for two players and start by themselves when both are
connected. Both players need
**the same `hellmate.pk3`** and **the same IWAD**.

**The host:**
```
gzdoom -iwad doom2.wad -file hellmate.pk3 -host 2
```
**The other player:**
```
gzdoom -iwad doom2.wad -file hellmate.pk3 -join HOST_IP_ADDRESS
```

- The host plays White in the first game. Rematches swap colours.
- The host's settings are used. To set a clock, the host adds it to the
  command line, for example `+chess_clock 2` for 3 minutes + 2 seconds
  (values: 1 = 1 min, 2 = 3+2, 3 = 5 min, 4 = 5+3, 5 = 10 min, 6 = 10+5,
  7 = 15+10, 8 = 30 min).
- Over the internet the host must forward **UDP port 5029** on their router
  (or use a virtual LAN such as ZeroTier, Tailscale or Radmin VPN, then join
  the host's address on that network).
- Take-backs, draw offers and new games mid-game are requests: your opponent
  accepts with the same key. Making a move declines an offer.
- You hear a chime when it becomes your move. Chat with **T**, as in any Doom
  multiplayer game.
- If your opponent quits, you win, and you can carry on against the AI.

## Rules implemented

All of FIDE chess: castling (including not castling out of, through or into
check, and losing the right when the king or rook moves), en passant,
promotion to any piece, check, checkmate, stalemate, threefold repetition,
the 50-move rule, draws by insufficient material, and losing on time (a draw
if the opponent has no mating material). Plus resignation and draws by
agreement.

The move generator is checked against the standard perft positions on every
self-test, and the notation and AI search have their own checks:
`gzdoom -iwad doom2.wad -file hellmate.pk3 +chess_devtest 1 +map MAP01`,
then open the console.

## Launch scripts

The release includes ready-made scripts. Put them in the same folder as
`gzdoom` and `hellmate.pk3` (and `doom2.wad`, unless GZDoom already knows where
it is):

| Windows                 | Linux / macOS          | What it does                    |
|-------------------------|------------------------|---------------------------------|
| `hellmate.bat`          | `hellmate.sh`          | single player / hotseat         |
| `hellmate-host.bat`     | `hellmate-host.sh`     | host a network game             |
| `hellmate-join.bat`     | `hellmate-join.sh`     | join a network game (asks for the address) |

## Extras

- **Load any position** (puzzles, or continuing a game): open the console and
  type `netevent "chess_fen:<FEN>"`, for example
  `netevent "chess_fen:r1bqkbnr/pppp1ppp/2n5/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR w KQkq -"`
- The AI's thinking is spread over many frames, so the game never stutters,
  even on Brutal.

## Building from source

Every custom asset is generated by `build.py`: the marble board, the highlight
tiles, the coordinate labels, the title screen and the arena map. The mod
ships no art of its own; monster sprites and sounds come from your IWAD.

```
python3 build.py        # needs Pillow; writes dist/hellmate.pk3
```

```
build.py                 textures, map (UDMF), pk3 packing
src/MAPINFO CVARINFO MENUDEF KEYCONF TRNSLATE
src/zscript/board.zs     rules, move generation, notation, evaluation
src/zscript/search.zs    the AI: resumable alpha-beta search
src/zscript/handler.zs   turns, players, network, animation, cameras, HUD
src/zscript/pieces.zs    the six monster pieces, effects, promotion picker
src/zscript/player.zs    the floating commander and the selector
```

**For contributors:** everything that changes the game runs in play scope and
depends only on synchronised input, so network games stay in step. Never
read `consoleplayer`, the clock or anything machine-specific in play scope.
`+chess_syncdebug 1` prints a state fingerprint every second; compare two
players' logs to find a desync.

## Licence

GPL-3.0-or-later. See `LICENSE`.

Hellmate by Squisheyez.
