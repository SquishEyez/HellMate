// =====================================================================
//  HELLMATE - game controller.
//
//  Turns, player roles (vs AI / hotseat / network), input, the AI
//  scheduler, the battle animation director, clocks, requests between
//  network players, cameras, board highlighting and the HUD.
//
//  Network rule: everything that changes the game runs in play scope and
//  depends only on synchronised input (fire buttons, view angles and
//  netevents), so every machine computes exactly the same game. Anything
//  that differs per machine (whose screen this is) lives in ui scope.
// =====================================================================

class ChessHandler : EventHandler
{
	// geometry (must match build.py)
	const SQ    = 128;
	const HALF  = 512;

	// AI work per tic in network games (fixed, so all machines stay in step)
	const AI_NODES_PER_TIC = 3000;

	// game states
	const GS_HUMAN = 0;
	const GS_WAIT  = 1;   // short pause before the AI starts
	const GS_THINK = 2;
	const GS_ANIM  = 3;
	const GS_OVER  = 4;
	const GS_PROMO = 5;   // a human is choosing a promotion piece

	// modes: 0-4 are the chess_mode CVar, 5 is chosen automatically
	const MODE_AI_WHITE  = 0;
	const MODE_AI_BLACK  = 1;
	const MODE_HOTSEAT   = 2;
	const MODE_AI_AI     = 3;
	const MODE_AI_RANDOM = 4;
	const MODE_NET       = 5;

	// results
	const R_NONE      = 0;
	const R_MATE      = 1;
	const R_STALEMATE = 2;
	const R_FIFTY     = 3;
	const R_REPEAT    = 4;
	const R_MATERIAL  = 5;
	const R_TIME      = 6;
	const R_TIMEDRAW  = 7;
	const R_RESIGN    = 8;
	const R_AGREED    = 9;
	const R_LEFT      = 10;

	// requests between network players
	const REQ_NONE     = 0;
	const REQ_TAKEBACK = 1;
	const REQ_DRAW     = 2;
	const REQ_NEWGAME  = 3;

	// animation step types
	const ST_MOVE    = 0;
	const ST_ATTACK  = 1;
	const ST_KILL    = 2;
	const ST_GRAVE   = 3;
	const ST_PROMOTE = 4;
	const ST_IDLE    = 5;

	// clocks: off, 1+0, 3+2, 5+0, 5+3, 10+0, 10+5, 15+10, 30+0 (minutes + seconds)
	static const int CLOCK_BASE[] = { 0, 60, 180, 300, 300, 600, 600, 900, 1800 };
	static const int CLOCK_INC[]  = { 0, 0, 2, 0, 3, 0, 5, 10, 0 };

	ChessBoard board;
	ChessPiece pieceAt[64];
	int graveCount[2];

	int gstate;
	int mode;
	int strength;
	int controller[2];      // player number controlling white / black, -1 = AI
	bool netSwap;           // network rematches swap colours
	int gameNumber;
	int timer;
	int gameStartTic, turnTic, gameOverTic;

	int selected;
	Array<int> selMoves;
	int lastFrom, lastTo;
	int hover[MAXPLAYERS];  // what each player is aiming at: square, 64+n = promotion choice n, -1
	int litSquare;

	int resultCode, resultWinner;
	String resultText;
	String nameW, nameB;    // player names when the game started (for the PGN)
	Array<String> moveLog;

	String bannerText;
	int bannerTic, bannerColor;

	// AI
	ChessSearch search;
	int aiStartTic;

	// clocks (in tics)
	int clockMode;
	bool clocksOn;
	int clockLeft[2];

	// promotion picker
	int promoFrom, promoTo, promoPlayer;
	ChessPromoChoice promoActor[4];

	// requests and confirmations
	int reqType, reqColour, reqTic;
	bool rematchReady[2];
	int resignTic[MAXPLAYERS];
	int drawTic[MAXPLAYERS];

	// HUD data (computed here so the HUD only has to read it)
	int lost[14];           // captured pieces: colour index * 7 + type
	int material[2];

	// cameras
	bool flipView;
	int camPreset[MAXPLAYERS];
	int camTic[MAXPLAYERS], camLen[MAXPLAYERS];
	bool camOrbit[MAXPLAYERS];
	double camFX[MAXPLAYERS], camFY[MAXPLAYERS], camFZ[MAXPLAYERS], camFA[MAXPLAYERS], camFP[MAXPLAYERS];
	double camTX[MAXPLAYERS], camTY[MAXPLAYERS], camTZ[MAXPLAYERS], camTA[MAXPLAYERS], camTP[MAXPLAYERS];
	Vector3 viewPos;
	double viewAng, viewPitch;

	// animation queue
	Array<int> stType;
	Array<Actor> stA;
	Array<Actor> stB;
	Array<double> stX;
	Array<double> stY;
	Array<int> stI;
	bool stStarted;
	int stTimer, stTotal;
	Vector3 stFrom, stTo;
	bool stArc;

	// developer script state
	int scriptPos, scriptPhase;

	// ------------------------------------------------------------ helpers

	clearscope static String ModVersion() { return "1.0"; }

	static Vector3 SquarePos(int s)
	{
		return (-HALF + (s & 7) * SQ + SQ / 2, -HALF + (s >> 3) * SQ + SQ / 2, 0);
	}

	static int SquareAt(double x, double y)
	{
		int f = int(floor((x + HALF) / SQ));
		int r = int(floor((y + HALF) / SQ));
		if (f < 0 || f > 7 || r < 0 || r > 7) return -1;
		return r * 8 + f;
	}

	static Vector3 GravePos(int colour, int idx)
	{
		// White's lost pieces stack up on the east side, black's on the west.
		int col = idx / 8, row = idx % 8;
		double x = (colour == ChessBoard.C_WHITE) ? 760 + col * 96 : -760 - col * 96;
		double y = (colour == ChessBoard.C_WHITE) ? -448 + row * 128 : 448 - row * 128;
		return (x, y, 0);
	}

	static double FacingFor(int colour)
	{
		return (colour == ChessBoard.C_WHITE) ? 90 : 270;
	}

	clearscope static class<ChessPiece> PieceClass(int t)
	{
		switch (t)
		{
			case ChessBoard.P_PAWN:   return "ChessPawn";
			case ChessBoard.P_KNIGHT: return "ChessKnight";
			case ChessBoard.P_BISHOP: return "ChessBishop";
			case ChessBoard.P_ROOK:   return "ChessRook";
			case ChessBoard.P_QUEEN:  return "ChessQueen";
		}
		return "ChessKing";
	}

	clearscope static String PieceName(int t)
	{
		static const String names[] = { "", "PAWN", "KNIGHT", "BISHOP", "ROOK", "QUEEN", "KING" };
		static const String mons[] = { "", "ZOMBIEMAN", "PINKY", "REVENANT", "MANCUBUS", "ARCH-VILE", "CYBERDEMON" };
		if (t < 1 || t > 6) return "";
		return names[t] .. " (" .. mons[t] .. ")";
	}

	clearscope static int PromoType(int choice)
	{
		static const int t[] = { ChessBoard.P_QUEEN, ChessBoard.P_ROOK, ChessBoard.P_BISHOP, ChessBoard.P_KNIGHT };
		return t[clamp(choice, 0, 3)];
	}

	clearscope static String StrengthName(int s)
	{
		static const String n[] = { "", "PUSHOVER", "EASY", "NORMAL", "HARD", "BRUTAL" };
		return n[clamp(s, 1, 5)];
	}

	clearscope static String ClockName(int c)
	{
		static const String n[] = { "NO CLOCK", "1 MIN", "3+2", "5 MIN", "5+3", "10 MIN", "10+5", "15+10", "30 MIN" };
		return n[clamp(c, 0, 8)];
	}

	clearscope static int HumanCount()
	{
		int n = 0;
		for (int i = 0; i < MAXPLAYERS; i++) if (playeringame[i] && !players[i].bot) n++;
		return n;
	}

	bool IsHuman(int colour) { return controller[colour >> 3] >= 0; }

	// What a player controls: 0 white, 1 black, 2 both (hotseat), -1 nothing.
	clearscope int RoleOf(int pn)
	{
		if (pn < 0) return -1;
		bool w = controller[0] == pn, bl = controller[1] == pn;
		if (w && bl) return 2;
		if (w) return 0;
		if (bl) return 1;
		return -1;
	}

	clearscope String SideName(int c)
	{
		int pn = controller[c];
		if (pn < 0) return "AI  " .. StrengthName(strength);
		if (mode == MODE_HOTSEAT) return (c == 0) ? "WHITE" : "BLACK";
		if (pn < MAXPLAYERS && playeringame[pn]) return players[pn].GetUserName();
		return "PLAYER " .. (pn + 1);
	}

	void Banner(String txt, int col)
	{
		bannerText = txt;
		bannerColor = col;
		bannerTic = level.maptime;
	}

	// ------------------------------------------------------------ lifecycle

	override void WorldLoaded(WorldEvent e)
	{
		for (int i = 0; i < MAXPLAYERS; i++) { resignTic[i] = drawTic[i] = -1000; hover[i] = -1; }
		litSquare = -1;
		if (e.IsSaveGame) return;
		if (!(level.MapName ~== "MAP01")) return;
		StartNewGame(false);
	}

	override void PlayerEntered(PlayerEvent e)
	{
		if (board && board.hMove.Size() == 0) PlacePlayer(e.PlayerNumber, 0, false);
	}

	override void PlayerDisconnected(PlayerEvent e)
	{
		if (!board || mode != MODE_NET) return;
		int c = -1;
		if (controller[0] == e.PlayerNumber) c = 0;
		else if (controller[1] == e.PlayerNumber) c = 1;
		if (c < 0) return;
		if (gstate != GS_OVER) GameOver(R_LEFT, c ^ 1);
		controller[c] = -1;
	}

	// ------------------------------------------------------------ new game

	void StartNewGame(bool again)
	{
		ClearPromo();
		search = null;
		strength = clamp(CVar.FindCVar('chess_depth').GetInt(), 1, 5);
		clockMode = clamp(CVar.FindCVar('chess_clock').GetInt(), 0, 8);
		flipView = CVar.FindCVar('chess_hotseat_flip').GetBool();

		Array<int> humans;
		for (int i = 0; i < MAXPLAYERS; i++)
			if (playeringame[i] && players[i].mo && !players[i].bot) humans.Push(i);
		int me = humans.Size() ? humans[0] : 0;

		if (multiplayer && humans.Size() >= 2)
		{
			mode = MODE_NET;
			if (again) netSwap = !netSwap;
			controller[0] = netSwap ? humans[1] : humans[0];
			controller[1] = netSwap ? humans[0] : humans[1];
		}
		else
		{
			mode = clamp(CVar.FindCVar('chess_mode').GetInt(), 0, 4);
			switch (mode)
			{
				case MODE_AI_WHITE: controller[0] = me; controller[1] = -1; break;
				case MODE_AI_BLACK: controller[0] = -1; controller[1] = me; break;
				case MODE_HOTSEAT:  controller[0] = me; controller[1] = me; break;
				case MODE_AI_AI:    controller[0] = -1; controller[1] = -1; break;
				case MODE_AI_RANDOM:
					if (random(0, 1)) { controller[0] = me; controller[1] = -1; }
					else { controller[0] = -1; controller[1] = me; }
					break;
			}
		}
		clocksOn = clockMode > 0 && controller[0] >= 0 && controller[1] >= 0;
		nameW = SideName(0);
		nameB = SideName(1);
		clockLeft[0] = clockLeft[1] = CLOCK_BASE[clockMode] * TICRATE;

		board = new("ChessBoard");
		board.Reset();
		moveLog.Clear();
		selected = -1;
		selMoves.Clear();
		lastFrom = lastTo = -1;
		resultCode = R_NONE;
		resultWinner = -1;
		resultText = "";
		reqType = REQ_NONE;
		reqColour = -1;
		rematchReady[0] = rematchReady[1] = false;
		for (int i = 0; i < MAXPLAYERS; i++) { resignTic[i] = drawTic[i] = -1000; }
		gameNumber++;
		ClearAnim();
		Rebuild();
		gameStartTic = level.maptime;
		for (int i = 0; i < MAXPLAYERS; i++) PlacePlayer(i, board && level.maptime > 5 ? 40 : 0, false);

		String title;
		switch (mode)
		{
			case MODE_NET:     title = "NETWORK GAME"; break;
			case MODE_HOTSEAT: title = "HOTSEAT - TWO PLAYERS"; break;
			case MODE_AI_AI:   title = "AI VS AI"; break;
			default:           title = (controller[0] >= 0) ? "YOU PLAY WHITE" : "YOU PLAY BLACK"; break;
		}
		Banner(title, Font.CR_GOLD);
		StartTurn();
	}

	// Load an arbitrary position (puzzles / testing):  netevent "chess_fen:<FEN>"
	void LoadPosition(String fen)
	{
		if (gstate == GS_ANIM) return;
		let nb = new("ChessBoard");
		if (!nb.LoadFEN(fen)) { Banner("BAD FEN", Font.CR_RED); return; }
		ClearPromo();
		search = null;
		board = nb;
		moveLog.Clear();
		lastFrom = lastTo = -1;
		resultCode = R_NONE;
		resultWinner = -1;
		resultText = "";
		reqType = REQ_NONE;
		ClearAnim();
		Rebuild();
		Banner("POSITION LOADED", Font.CR_GREEN);
		StartTurn();
	}

	// Destroy every piece/corpse and respawn the army from the board state.
	void Rebuild()
	{
		let it = ThinkerIterator.Create("ChessPiece");
		ChessPiece p;
		Array<ChessPiece> doomed;
		while ((p = ChessPiece(it.Next()))) doomed.Push(p);
		for (int i = 0; i < doomed.Size(); i++) doomed[i].Destroy();

		for (int s = 0; s < 64; s++)
		{
			pieceAt[s] = null;
			int code = board.sq[s];
			if (code) pieceAt[s] = SpawnPiece(code & 7, code & 8, s, SquarePos(s));
		}
		graveCount[0] = graveCount[1] = 0;
		for (int i = 0; i < board.hCap.Size(); i++)
		{
			int cap = board.hCap[i];
			if (!cap) continue;
			int c = cap & 8;
			let corpse = SpawnPiece(cap & 7, c, -1, GravePos(c, graveCount[c >> 3]++));
			corpse.ChessCorpse();
		}
		RefreshBoard();
	}

	ChessPiece SpawnPiece(int t, int colour, int s, Vector3 pos)
	{
		let p = ChessPiece(Actor.Spawn(PieceClass(t), pos, NO_REPLACE));
		p.ptype = t;
		p.colour = colour;
		p.square = s;
		p.angle = FacingFor(colour);
		p.A_SetTranslation(colour == ChessBoard.C_WHITE ? 'ChessWhite' : 'ChessBlack');
		return p;
	}

	// ------------------------------------------------------------ turn flow

	void StartTurn()
	{
		selected = -1;
		selMoves.Clear();
		int status = board.GameStatus();
		if (status != 0)
		{
			GameOver(status, status == R_MATE ? ((board.side >> 3) ^ 1) : -1);
			return;
		}
		turnTic = level.maptime;
		if (board.InCheck(board.side))
		{
			let k = pieceAt[board.kingSq[board.side >> 3]];
			if (k) k.A_StartSound(k.SeeSound, CHAN_VOICE);
			Banner("CHECK!", Font.CR_RED);
		}
		if (IsHuman(board.side)) gstate = GS_HUMAN;
		else { gstate = GS_WAIT; timer = (mode == MODE_AI_AI) ? 30 : 12; }
		// hotseat: turn the board round for the next player
		if (mode == MODE_HOTSEAT && flipView && board.hMove.Size() > 0) PlacePlayer(controller[0], 52, true);
		RefreshBoard();
	}

	void GameOver(int code, int winner)
	{
		if (stType.Size() > 0) { ClearAnim(); Rebuild(); }
		ClearPromo();
		search = null;
		selected = -1;
		selMoves.Clear();
		gstate = GS_OVER;
		gameOverTic = level.maptime;
		resultCode = code;
		resultWinner = winner;
		reqType = REQ_NONE;
		rematchReady[0] = rematchReady[1] = false;
		String w = (winner == 0) ? "WHITE" : "BLACK";
		String l = (winner == 0) ? "BLACK" : "WHITE";
		switch (code)
		{
			case R_MATE:      resultText = "CHECKMATE - " .. w .. " WINS"; break;
			case R_STALEMATE: resultText = "STALEMATE - DRAW"; break;
			case R_FIFTY:     resultText = "50-MOVE RULE - DRAW"; break;
			case R_REPEAT:    resultText = "THREEFOLD REPETITION - DRAW"; break;
			case R_MATERIAL:  resultText = "INSUFFICIENT MATERIAL - DRAW"; break;
			case R_TIME:      resultText = l .. " OUT OF TIME - " .. w .. " WINS"; break;
			case R_TIMEDRAW:  resultText = "TIME OUT, NO MATING MATERIAL - DRAW"; break;
			case R_RESIGN:    resultText = l .. " RESIGNS - " .. w .. " WINS"; break;
			case R_AGREED:    resultText = "DRAW AGREED"; break;
			case R_LEFT:      resultText = l .. " LEFT - " .. w .. " WINS"; break;
		}
		Banner(resultText, winner >= 0 ? Font.CR_RED : Font.CR_GOLD);
		PrintPGN();
		if (winner >= 0)
		{
			// The losing Cyberdemon dies; the winning army celebrates.
			let k = pieceAt[board.kingSq[winner ^ 1]];
			if (k) k.ChessDie(false);
			for (int s = 0; s < 64; s++)
			{
				let p = pieceAt[s];
				if (p && (p.colour >> 3) == winner) p.SetStateLabel("See");
			}
			S_StartSound("misc/secret", CHAN_AUTO, CHANF_UI);
		}
		RefreshBoard();
	}

	void PrintPGN()
	{
		String res = (resultWinner == 0) ? "1-0" : (resultWinner == 1) ? "0-1" : "1/2-1/2";
		String body = "";
		for (int i = 0; i < moveLog.Size(); i++) body = body .. moveLog[i] .. " ";
		// console only (no on-screen message), so it can be copied out after the game
		Console.PrintfEx(PRINT_HIGH | PRINT_NONOTIFY, "\n[Event \"Hellmate\"]\n[White \"%s\"]\n[Black \"%s\"]\n[Result \"%s\"]\n[Termination \"%s\"]\n\n%s%s\n",
			nameW, nameB, res, resultText, body, res);
	}

	// ------------------------------------------------------------ requests (keys)

	override void NetworkProcess(ConsoleEvent e)
	{
		if (!board) return;
		int pn = e.Player;
		String n = e.Name;
		if (n ~== "chess_new") RequestNewGame(pn);
		else if (n ~== "chess_undo") RequestUndo(pn);
		else if (n ~== "chess_draw") RequestDraw(pn);
		else if (n ~== "chess_resign") RequestResign(pn);
		else if (n ~== "chess_view") CycleView(pn);
		else if (n ~== "chess_lookat") LookAt(pn, e.Args[0]);
		else if (n ~== "chess_selftest") SelfTest();
		else if (n.Left(10) ~== "chess_fen:" && (mode != MODE_NET || pn == 0)) LoadPosition(n.Mid(10));
	}

	void RequestNewGame(int pn)
	{
		if (mode != MODE_NET || HumanCount() < 2) { StartNewGame(false); return; }
		int role = RoleOf(pn);
		if (role < 0) return;
		if (gstate == GS_OVER) { PlayAgain(pn); return; }
		if (reqType == REQ_NEWGAME && reqColour != role) { StartNewGame(false); return; }
		reqType = REQ_NEWGAME;
		reqColour = role;
		reqTic = level.maptime;
	}

	// Fire after a game ends.
	void PlayAgain(int pn)
	{
		if (level.maptime - gameOverTic < TICRATE) return;   // don't click straight through the result
		int role = RoleOf(pn);
		if (mode == MODE_NET && HumanCount() >= 2)
		{
			if (role != 0 && role != 1) return;
			rematchReady[role] = true;
			if (rematchReady[0] && rematchReady[1]) StartNewGame(true);
			return;
		}
		if (role < 0 && mode != MODE_AI_AI) return;
		StartNewGame(true);
	}

	void RequestUndo(int pn)
	{
		int role = RoleOf(pn);
		if (role < 0 || gstate == GS_ANIM || board.hMove.Size() == 0) return;
		if (mode == MODE_NET)
		{
			if (gstate == GS_OVER) return;
			if (reqType == REQ_TAKEBACK && reqColour != role) { TakeBack(reqColour); return; }
			reqType = REQ_TAKEBACK;
			reqColour = role;
			reqTic = level.maptime;
			return;
		}
		TakeBack(-1);
	}

	void RequestDraw(int pn)
	{
		int role = RoleOf(pn);
		if (role < 0 || gstate == GS_OVER) return;
		if (mode == MODE_NET)
		{
			if (reqType == REQ_DRAW && reqColour != role) { GameOver(R_AGREED, -1); return; }
			reqType = REQ_DRAW;
			reqColour = role;
			reqTic = level.maptime;
			return;
		}
		if (mode == MODE_HOTSEAT)
		{
			if (level.maptime - drawTic[pn] <= TICRATE * 3) GameOver(R_AGREED, -1);
			else drawTic[pn] = level.maptime;
			return;
		}
		// against the AI: it only accepts when it stands worse
		int ai = (controller[0] < 0) ? 0 : 1;
		int eval = board.Evaluate();
		if ((board.side >> 3) != ai) eval = -eval;
		if (eval <= -150) GameOver(R_AGREED, -1);
		else Banner("THE AI DECLINES YOUR DRAW OFFER", Font.CR_ORANGE);
	}

	void RequestResign(int pn)
	{
		int role = RoleOf(pn);
		if (role < 0 || gstate == GS_OVER) return;
		if (level.maptime - resignTic[pn] > TICRATE * 3) { resignTic[pn] = level.maptime; return; }
		resignTic[pn] = -1000;
		int loser = (role == 2) ? (board.side >> 3) : role;
		GameOver(R_RESIGN, loser ^ 1);
	}

	// Take moves back until it is 'toColour's turn (-1: until a human is to move).
	void TakeBack(int toColour)
	{
		if (board.hMove.Size() == 0) return;
		ClearPromo();
		search = null;
		int undone = 0;
		do
		{
			board.TakeBack();
			if (moveLog.Size()) moveLog.Delete(moveLog.Size() - 1);
			undone++;
		}
		while (board.hMove.Size() > 0 && undone < 2 &&
			(toColour >= 0 ? (board.side >> 3) != toColour : !IsHuman(board.side)));
		int n = board.hMove.Size();
		if (n > 0) { lastFrom = ChessBoard.MoveFrom(board.hMove[n - 1]); lastTo = ChessBoard.MoveTo(board.hMove[n - 1]); }
		else lastFrom = lastTo = -1;
		reqType = REQ_NONE;
		resultCode = R_NONE;
		resultWinner = -1;
		resultText = "";
		ClearAnim();
		Rebuild();
		Banner("MOVE TAKEN BACK", Font.CR_GREEN);
		StartTurn();
	}

	// ------------------------------------------------------------ cameras

	// Fills viewPos / viewAng / viewPitch for a player's current view preset.
	void ViewFor(int pn)
	{
		int role = RoleOf(pn);
		int c = role;
		if (role == 2) c = (mode == MODE_HOTSEAT && flipView) ? (board.side >> 3) : 0;
		int preset = camPreset[pn];
		if (c < 0)
		{
			// AI-vs-AI watchers (and any stray third connection) sit on the east side
			viewAng = 180;
			switch (preset)
			{
				default: viewPos = (980, 0, 420); viewPitch = 32; break;
				case 1:  viewPos = (150, 0, 1150); viewPitch = 75; break;
				case 2:  viewPos = (820, 0, 150); viewPitch = 12; break;
			}
			return;
		}
		double dir = (c == 0) ? -1 : 1;
		viewAng = (c == 0) ? 90 : 270;
		switch (preset)
		{
			default: viewPos = (0, 880 * dir, 390); viewPitch = 34; break;
			case 1:  viewPos = (0, 150 * dir, 1150); viewPitch = 75; break;
			case 2:  viewPos = (0, 760 * dir, 150); viewPitch = 12; break;
		}
	}

	void PlacePlayer(int pn, int tics, bool orbit)
	{
		if (pn < 0 || pn >= MAXPLAYERS || !playeringame[pn] || !players[pn].mo || !board) return;
		ViewFor(pn);
		let mo = players[pn].mo;
		if (tics <= 0)
		{
			mo.SetOrigin(viewPos, false);
			mo.angle = viewAng;
			mo.pitch = viewPitch;
			mo.vel = (0, 0, 0);
			camLen[pn] = 0;
			return;
		}
		camFX[pn] = mo.pos.x; camFY[pn] = mo.pos.y; camFZ[pn] = mo.pos.z;
		camFA[pn] = mo.angle; camFP[pn] = mo.pitch;
		camTX[pn] = viewPos.x; camTY[pn] = viewPos.y; camTZ[pn] = viewPos.z;
		camTA[pn] = viewAng; camTP[pn] = viewPitch;
		camTic[pn] = 0;
		camLen[pn] = tics;
		camOrbit[pn] = orbit;
	}

	void UpdateCam(int pn)
	{
		if (camLen[pn] <= 0) return;
		let mo = players[pn].mo;
		if (!mo) { camLen[pn] = 0; return; }
		camTic[pn]++;
		double t = clamp(double(camTic[pn]) / camLen[pn], 0.0, 1.0);
		double e = t * t * (3 - 2 * t);
		Vector3 p;
		double a;
		if (camOrbit[pn])
		{
			// swing round the board (always anticlockwise), looking at the centre
			double a0 = VectorAngle(camFX[pn], camFY[pn]);
			double a1 = VectorAngle(camTX[pn], camTY[pn]);
			double da = Actor.DeltaAngle(a0, a1);
			if (abs(da) > 179) da = 180;
			double r0 = (camFX[pn], camFY[pn]).Length();
			double r1 = (camTX[pn], camTY[pn]).Length();
			double aa = a0 + da * e;
			double r = r0 + (r1 - r0) * e;
			p = (cos(aa) * r, sin(aa) * r, camFZ[pn] + (camTZ[pn] - camFZ[pn]) * e + sin(t * 180) * 110);
			a = aa + 180;
		}
		else
		{
			p = (camFX[pn] + (camTX[pn] - camFX[pn]) * e,
			     camFY[pn] + (camTY[pn] - camFY[pn]) * e,
			     camFZ[pn] + (camTZ[pn] - camFZ[pn]) * e);
			a = camFA[pn] + Actor.DeltaAngle(camFA[pn], camTA[pn]) * e;
		}
		mo.SetOrigin(p, true);
		mo.vel = (0, 0, 0);
		mo.angle = a;
		mo.pitch = camFP[pn] + (camTP[pn] - camFP[pn]) * e;
		if (t >= 1.0) { camLen[pn] = 0; mo.angle = camTA[pn]; }
	}

	void CycleView(int pn)
	{
		if (pn < 0 || pn >= MAXPLAYERS || !playeringame[pn]) return;
		camPreset[pn] = (camPreset[pn] + 1) % 3;
		PlacePlayer(pn, 24, false);
	}

	// Point a player's view at a square (0-63) or a promotion choice (64-67).
	// Used by the automated tests; harmless to leave in.
	void LookAt(int pn, int t)
	{
		if (pn < 0 || pn >= MAXPLAYERS || !playeringame[pn] || !players[pn].mo) return;
		let mo = players[pn].mo;
		Vector3 p;
		if (t >= 64 && t < 68 && promoActor[t - 64]) p = promoActor[t - 64].pos + (0, 0, promoActor[t - 64].height * 0.5);
		else if (t >= 0 && t < 64)
		{
			p = SquarePos(t);
			if (pieceAt[t]) p.z = PICK_H[pieceAt[t].ptype] * 0.6;
			else
			{
				// an empty square: aim at its far half, which a piece in front can't hide
				Vector2 away = (p.x - mo.pos.x, p.y - mo.pos.y);
				if (away.Length() > 1) p.xy = p.xy + away.Unit() * 40;
			}
		}
		else return;
		Vector3 d = p - (mo.pos.x, mo.pos.y, mo.player.viewz);
		mo.angle = VectorAngle(d.x, d.y);
		mo.pitch = -VectorAngle(d.xy.Length(), d.z);
		camLen[pn] = 0;
	}

	// ------------------------------------------------------------ input

	// What a player is aiming at: a square, a promotion choice (64+n) or -1.
	//
	// Picking uses camera-facing rectangles roughly the size of each monster's
	// visible sprite, nearest first, then the floor. Collision boxes are much
	// bigger than the sprites, so tracing against them picked pieces you could
	// see past (a back-rank Cyberdemon "covered" the pawn behind it). The sizes
	// are fixed rather than read from the sprites, so players using different
	// IWADs still compute identical clicks in a network game.
	static const int PICK_HW[] = { 0, 18, 28, 18, 42, 24, 44 };   // half width, by piece type
	static const int PICK_H[]  = { 0, 66, 62, 100, 74, 125, 105 }; // height

	int TraceTarget(Actor mo)
	{
		if (!mo || !mo.player) return -1;
		double ang = mo.angle, pit = mo.pitch;
		Vector3 eye = (mo.pos.x, mo.pos.y, mo.player.viewz);
		Vector3 dir = (cos(ang) * cos(pit), sin(ang) * cos(pit), -sin(pit));
		Vector2 fwd = (cos(ang), sin(ang));
		double bestT = 1e12;
		int best = -1;
		for (int i = 0; i < 4; i++)
		{
			let c = promoActor[i];
			if (!c) continue;
			double t = BillboardHit(eye, dir, fwd, c.pos, 36, c.height);
			if (t > 0 && t < bestT) { bestT = t; best = 64 + i; }
		}
		for (int s = 0; s < 64; s++)
		{
			let p = pieceAt[s];
			if (!p) continue;
			double t = BillboardHit(eye, dir, fwd, p.pos, PICK_HW[p.ptype], PICK_H[p.ptype]);
			if (t > 0 && t < bestT) { bestT = t; best = s; }
		}
		if (dir.z < -0.001)
		{
			double t = -eye.z / dir.z;   // the board surface is at z = 0
			if (t > 0 && t < bestT)
			{
				Vector3 h = eye + dir * t;
				return SquareAt(h.x, h.y);
			}
		}
		return best;
	}

	// Distance along a ray to an upright rectangle facing the viewer, or -1.
	static double BillboardHit(Vector3 eye, Vector3 dir, Vector2 fwd, Vector3 base, double hw, double h)
	{
		double denom = dir.x * fwd.x + dir.y * fwd.y;
		if (denom < 0.0001) return -1;
		double t = ((base.x - eye.x) * fwd.x + (base.y - eye.y) * fwd.y) / denom;
		if (t <= 0) return -1;
		Vector3 hit = eye + dir * t;
		double side = (hit.x - base.x) * -fwd.y + (hit.y - base.y) * fwd.x;
		if (abs(side) > hw || hit.z < base.z || hit.z > base.z + h) return -1;
		return t;
	}

	// Fire, from the selector weapon.
	void OnClick(Actor mo)
	{
		if (!board || !mo || !mo.player) return;
		int pn = mo.PlayerNumber();
		if (gstate == GS_OVER) { PlayAgain(pn); return; }
		if (gstate == GS_PROMO) { if (pn == promoPlayer) PromoClick(TraceTarget(mo)); return; }
		if (gstate != GS_HUMAN) return;
		if (controller[board.side >> 3] != pn)
		{
			if (RoleOf(pn) >= 0) mo.A_StartSound("*usefail", CHAN_VOICE, CHANF_DEFAULT, 0.5);
			return;
		}
		ClickSquare(mo, TraceTarget(mo));
	}

	// Alt-fire: cancel.
	void OnAltClick(Actor mo)
	{
		if (!board || !mo || !mo.player) return;
		int pn = mo.PlayerNumber();
		if (gstate == GS_PROMO && pn == promoPlayer) { CancelPromo(); return; }
		if (gstate == GS_HUMAN && controller[board.side >> 3] == pn && selected >= 0) Deselect();
	}

	void ClickSquare(Actor mo, int s)
	{
		if (s < 0 || s > 63) { Deselect(); return; }
		int code = board.sq[s];
		if (code && (code & 8) == board.side)
		{
			if (s == selected) Deselect();
			else Select(s);
			return;
		}
		if (selected >= 0)
		{
			int found = 0;
			bool promo = false;
			for (int i = 0; i < selMoves.Size(); i++)
			{
				int m = selMoves[i];
				if (ChessBoard.MoveTo(m) != s) continue;
				if (ChessBoard.MovePromo(m)) promo = true;
				else found = m;
			}
			if (promo)
			{
				int pn = mo ? mo.PlayerNumber() : controller[board.side >> 3];
				bool autoQ = pn >= 0 && pn < MAXPLAYERS && playeringame[pn]
					&& CVar.GetCVar('chess_autoqueen', players[pn]).GetBool();
				if (autoQ) ExecuteMove(FindPromo(selected, s, ChessBoard.P_QUEEN));
				else BeginPromo(pn, selected, s);
				return;
			}
			if (found) { ExecuteMove(found); return; }
			if (mo) mo.A_StartSound("*usefail", CHAN_VOICE, CHANF_DEFAULT, 0.5);
		}
		Deselect();
	}

	void Select(int s)
	{
		Deselect();
		selected = s;
		Array<int> all;
		board.GenLegal(all);
		for (int i = 0; i < all.Size(); i++)
			if (ChessBoard.MoveFrom(all[i]) == s) selMoves.Push(all[i]);
		let p = pieceAt[s];
		if (p)
		{
			p.SetStateLabel("See");          // the monster "wakes up"
			p.A_StartSound(p.SeeSound, CHAN_VOICE, CHANF_DEFAULT, 0.6);
		}
		RefreshBoard();
	}

	void Deselect()
	{
		if (selected >= 0 && pieceAt[selected]) pieceAt[selected].SetStateLabel("Spawn");
		selected = -1;
		selMoves.Clear();
		RefreshBoard();
	}

	int FindPromo(int from, int to, int t)
	{
		Array<int> all;
		board.GenLegal(all);
		for (int i = 0; i < all.Size(); i++)
		{
			int m = all[i];
			if (ChessBoard.MoveFrom(m) == from && ChessBoard.MoveTo(m) == to && ChessBoard.MovePromo(m) == t) return m;
		}
		return 0;
	}

	// ------------------------------------------------------------ promotion picker

	// The four candidate monsters appear in front of the player: aim and fire.
	void BeginPromo(int pn, int from, int to)
	{
		if (pn < 0 || pn >= MAXPLAYERS || !playeringame[pn] || !players[pn].mo)
		{
			ExecuteMove(FindPromo(from, to, ChessBoard.P_QUEEN));
			return;
		}
		gstate = GS_PROMO;
		promoFrom = from;
		promoTo = to;
		promoPlayer = pn;
		let mo = players[pn].mo;
		double ang = mo.angle, pit = clamp(mo.pitch, -30.0, 60.0);
		Vector3 eye = (mo.pos.x, mo.pos.y, mo.player.viewz);
		Vector3 c = eye + (cos(ang) * cos(pit), sin(ang) * cos(pit), -sin(pit)) * 260;
		Vector2 right = (sin(ang), -cos(ang));
		for (int i = 0; i < 4; i++)
		{
			double off = (i - 1.5) * 82;
			Vector3 p = (c.x + right.x * off, c.y + right.y * off, c.z - 30);
			let a = ChessPromoChoice(Actor.Spawn("ChessPromoChoice", p, NO_REPLACE));
			if (!a) continue;
			a.choice = i;
			a.angle = ang + 180;
			a.A_SetTranslation(board.side == ChessBoard.C_WHITE ? 'ChessWhite' : 'ChessBlack');
			a.SetChoice(PromoType(i));
			promoActor[i] = a;
		}
		mo.A_StartSound("misc/p_pkup", CHAN_ITEM, CHANF_DEFAULT, 0.7);
		RefreshBoard();
	}

	void PromoClick(int tgt)
	{
		if (tgt >= 64 && tgt < 68)
		{
			int m = FindPromo(promoFrom, promoTo, PromoType(tgt - 64));
			if (m)
			{
				ClearPromo();
				gstate = GS_HUMAN;
				ExecuteMove(m);
				return;
			}
		}
		CancelPromo();
	}

	void CancelPromo()
	{
		int from = promoFrom;
		ClearPromo();
		gstate = GS_HUMAN;
		Select(from);
	}

	void ClearPromo()
	{
		for (int i = 0; i < 4; i++)
		{
			if (promoActor[i]) promoActor[i].Destroy();
			promoActor[i] = null;
		}
	}

	// ------------------------------------------------------------ executing a move

	void ExecuteMove(int m)
	{
		if (!m) { Deselect(); return; }
		int from = ChessBoard.MoveFrom(m), to = ChessBoard.MoveTo(m);
		int promo = ChessBoard.MovePromo(m), flags = ChessBoard.MoveFlags(m);
		int mover = board.side >> 3;

		if (selected >= 0 && pieceAt[selected]) pieceAt[selected].SetStateLabel("Spawn");
		selected = -1;
		selMoves.Clear();
		// Moving answers (declines) the opponent's offer. Your own draw offer
		// stands for the opponent to accept, like offering as you press the clock.
		if (reqType != REQ_NONE && (reqColour != mover || reqType == REQ_TAKEBACK)) reqType = REQ_NONE;

		// log (notation needs the pre-move position)
		String note = board.Notation(m);
		if (board.side == ChessBoard.C_WHITE) moveLog.Push(String.Format("%d. %s", board.fullmove, note));
		else if (moveLog.Size() == 0) moveLog.Push(String.Format("%d... %s", board.fullmove, note));
		else moveLog.Push(note);

		if (clocksOn) clockLeft[mover] += CLOCK_INC[clockMode] * TICRATE;

		let att = pieceAt[from];
		int capSq = -1;
		if (flags & ChessBoard.MF_EP) capSq = (board.side == ChessBoard.C_WHITE) ? to - 8 : to + 8;
		else if (flags & ChessBoard.MF_CAPTURE) capSq = to;
		ChessPiece vic = null;
		if (capSq >= 0) vic = pieceAt[capSq];
		Vector3 dest = SquarePos(to);
		bool leap = att && att.ptype == ChessBoard.P_KNIGHT;

		if (att)
		{
			int gib = (att.ptype >= ChessBoard.P_ROOK) ? 1 : 0;
			// Knights always close in and bite; anything with a melee attack
			// (the Revenant's punch) closes in when its target is next to it.
			bool adjacent = max(abs((from & 7) - (to & 7)), abs((from >> 3) - (to >> 3))) == 1;
			bool closeIn = att.meleeCapture || (adjacent && att.FindState("Melee") != null);
			if (vic && !closeIn)
			{
				QStep(ST_ATTACK, att, vic);
				QStep(ST_KILL, vic, null); stI[stI.Size() - 1] = gib;
				QStep(ST_GRAVE, vic, null);
				QMove(att, dest, leap);
			}
			else if (vic)
			{
				// Close in, maul, then step onto the square.
				Vector3 start = SquarePos(from);
				Vector3 dir = dest - start;
				double len = dir.Length();
				Vector3 near = dest - dir / len * 60;
				QMove(att, near, leap);
				QStep(ST_ATTACK, att, vic);
				QStep(ST_KILL, vic, null); stI[stI.Size() - 1] = gib;
				QStep(ST_GRAVE, vic, null);
				QMove(att, dest, false);
			}
			else QMove(att, dest, leap);

			if (flags & ChessBoard.MF_CASTLE)
			{
				int rf = (to > from) ? from + 3 : from - 4;
				int rt = (to > from) ? from + 1 : from - 1;
				let rook = pieceAt[rf];
				if (rook)
				{
					QMove(rook, SquarePos(rt), false);
					QStep(ST_IDLE, rook, null);
					pieceAt[rt] = rook; rook.square = rt; pieceAt[rf] = null;
				}
			}
			if (promo) { QStep(ST_PROMOTE, att, null); stI[stI.Size() - 1] = promo; }
			QStep(ST_IDLE, att, null);
		}

		// mapping is updated immediately; actors catch up through the queue
		if (capSq >= 0) pieceAt[capSq] = null;
		pieceAt[from] = null;
		pieceAt[to] = att;
		if (att) att.square = to;

		board.PlayMove(m);
		lastFrom = from; lastTo = to;
		gstate = GS_ANIM;
		stStarted = false;
		RefreshBoard();
	}

	void QStep(int type, Actor a, Actor b)
	{
		stType.Push(type); stA.Push(a); stB.Push(b);
		stX.Push(0); stY.Push(0); stI.Push(0);
	}

	void QMove(Actor a, Vector3 to, bool arc)
	{
		stType.Push(ST_MOVE); stA.Push(a); stB.Push(null);
		stX.Push(to.x); stY.Push(to.y); stI.Push(arc ? 1 : 0);
	}

	void ClearAnim()
	{
		stType.Clear(); stA.Clear(); stB.Clear(); stX.Clear(); stY.Clear(); stI.Clear();
		stStarted = false;
	}

	void PopStep()
	{
		stType.Delete(0); stA.Delete(0); stB.Delete(0); stX.Delete(0); stY.Delete(0); stI.Delete(0);
		stStarted = false;
	}

	void RunAnim()
	{
		// process steps; instantaneous steps chain within one tic
		for (int guard = 0; guard < 16; guard++)
		{
			if (stType.Size() == 0)
			{
				StartTurn();
				return;
			}
			int type = stType[0];
			Actor a = stA[0];
			Actor b = stB[0];
			if (!a) { PopStep(); continue; }

			if (!stStarted)
			{
				stStarted = true;
				stTimer = 0;
				BeginStep(type, a, b);
			}
			else stTimer++;

			if (!StepDone(type, a, b)) return;
			PopStep();
		}
	}

	void BeginStep(int type, Actor a, Actor b)
	{
		let pa = ChessPiece(a);
		switch (type)
		{
		case ST_MOVE:
			stFrom = a.pos;
			stTo = (stX[0], stY[0], 0);
			stArc = stI[0] != 0;
			stTotal = max(10, int((stTo - stFrom).Length() / (stArc ? 7.0 : 5.0)));
			if ((stTo - stFrom).Length() > 1) a.angle = VectorAngle(stTo.x - stFrom.x, stTo.y - stFrom.y);
			a.SetStateLabel("See");
			if (stArc) a.A_StartSound(a.SeeSound, CHAN_VOICE, CHANF_DEFAULT, 0.7);
			break;
		case ST_ATTACK:
			if (pa)
			{
				pa.victim = b;
				pa.impactDone = false;
				pa.A_Face(b, 0, 0);
				pa.SetStateLabel(pa.AttackLabel(b));
			}
			break;
		case ST_KILL:
			if (pa) pa.ChessDie(stI[0] != 0);
			break;
		case ST_GRAVE:
			if (pa)
			{
				Actor.Spawn("ChessFXTeleport", a.pos, NO_REPLACE);
				int c = pa.colour;
				Vector3 g = GravePos(c, graveCount[c >> 3]++);
				a.SetOrigin(g, false);
				a.angle = FacingFor(c) + 180;
				Actor.Spawn("ChessFXTeleport", g, NO_REPLACE);
			}
			break;
		case ST_PROMOTE:
			if (pa)
			{
				int s = pa.square;
				Actor.Spawn("ChessFXTeleport", a.pos, NO_REPLACE);
				let np = SpawnPiece(stI[0], pa.colour, s, a.pos);
				if (s >= 0 && pieceAt[s] == pa) pieceAt[s] = np;
				np.A_StartSound(np.SeeSound, CHAN_VOICE);
				// redirect the remaining queued steps to the new piece
				for (int i = 1; i < stA.Size(); i++) if (stA[i] == a) stA[i] = np;
				pa.Destroy();
				stA[0] = np;
			}
			break;
		case ST_IDLE:
			if (pa)
			{
				pa.angle = FacingFor(pa.colour);
				pa.SetStateLabel("Spawn");
			}
			break;
		}
	}

	bool StepDone(int type, Actor a, Actor b)
	{
		switch (type)
		{
		case ST_MOVE:
		{
			double t = min(1.0, double(stTimer) / stTotal);
			double e = t * t * (3 - 2 * t);   // smoothstep
			Vector3 p = stFrom + (stTo - stFrom) * e;
			if (stArc) p.z = sin(t * 180.0) * 56;
			a.SetOrigin(p, true);
			return t >= 1.0;
		}
		case ST_ATTACK:
		{
			let pa = ChessPiece(a);
			return !pa || pa.impactDone || stTimer > 140;
		}
		case ST_KILL:
			return stTimer >= 36;
		case ST_GRAVE:
			return stTimer >= 8;
		case ST_PROMOTE:
			return stTimer >= 24;
		}
		return true;
	}

	// ------------------------------------------------------------ AI

	// AI strength table:              PUSHOVER  EASY   NORMAL  HARD    BRUTAL
	clearscope static int AiDepth(int s)  { static const int v[] = { 0, 1, 2,     4,      5,      7 };       return v[clamp(s, 1, 5)]; }
	clearscope static int AiNodes(int s)  { static const int v[] = { 0, 5000, 20000, 150000, 600000, 2000000 }; return v[clamp(s, 1, 5)]; }
	clearscope static int AiJitter(int s) { static const int v[] = { 0, 240, 70,    18,     6,      0 };       return v[clamp(s, 1, 5)]; }

	void BeginAI()
	{
		int s = clamp(strength, 1, 5);
		search = new("ChessSearch");
		search.Init(board, AiDepth(s), AiNodes(s), AiJitter(s));
		aiStartTic = level.maptime;
		gstate = GS_THINK;
	}

	void ThinkAI()
	{
		if (!search) { BeginAI(); return; }
		if (multiplayer)
		{
			// network: a fixed amount of work per tic, so every machine agrees
			search.Step(AI_NODES_PER_TIC);
		}
		else
		{
			// single machine: use about 12 ms per tic, whatever the hardware
			int t0 = MSTime();
			while (!search.done && MSTime() - t0 < 12) search.Step(96);
		}
		if (search.done && level.maptime - aiStartTic >= 20)
		{
			int m = search.bestMove;
			search = null;
			if (m) ExecuteMove(m);
			else StartTurn();
		}
	}

	// ------------------------------------------------------------ tick

	override void WorldTick()
	{
		if (!board) return;
		int autotest = CVar.FindCVar('chess_devtest').GetInt();
		if (level.maptime == 10 && autotest == 1) SelfTest();
		if (autotest >= 2 && level.maptime > 20) RunScript(autotest);
		if (level.maptime == 2 && board.hMove.Size() == 0) for (int i = 0; i < MAXPLAYERS; i++) PlacePlayer(i, 0, false);

		for (int i = 0; i < MAXPLAYERS; i++)
		{
			if (!playeringame[i] || !players[i].mo) { hover[i] = -1; continue; }
			UpdateCam(i);
			hover[i] = TraceTarget(players[i].mo);
		}
		UpdateHoverLight();

		// chess clocks run for the side to move once both sides have moved
		if (clocksOn && (gstate == GS_HUMAN || gstate == GS_PROMO) && board.hMove.Size() >= 2)
		{
			int c = board.side >> 3;
			if (--clockLeft[c] <= 0)
			{
				clockLeft[c] = 0;
				if (board.CanMate((c ^ 1) << 3)) GameOver(R_TIME, c ^ 1);
				else GameOver(R_TIMEDRAW, -1);
			}
		}

		if (reqType != REQ_NONE && level.maptime - reqTic > TICRATE * 30) reqType = REQ_NONE;

		switch (gstate)
		{
		case GS_WAIT:
			if (--timer <= 0) BeginAI();
			break;
		case GS_THINK:
			ThinkAI();
			break;
		case GS_ANIM:
			RunAnim();
			break;
		}

		if (level.maptime % TICRATE == 0 && CVar.FindCVar('chess_syncdebug').GetBool())
			Console.Printf("HELLMATE SYNC %s", SyncString());
	}

	// Only the player whose move it is lights up the square under their aim.
	void UpdateHoverLight()
	{
		int want = -1;
		if (gstate == GS_HUMAN)
		{
			int pn = controller[board.side >> 3];
			if (pn >= 0 && pn < MAXPLAYERS && hover[pn] >= 0 && hover[pn] < 64) want = hover[pn];
		}
		if (want == litSquare) return;
		if (litSquare >= 0) SetSquareLight(litSquare, 200);
		litSquare = want;
		if (want >= 0) SetSquareLight(want, 255);
	}

	// A fingerprint of the game state, printed by chess_syncdebug so two
	// machines' logs can be compared line by line.
	String SyncString()
	{
		int h = 7;
		for (int s = 0; s < 64; s++) h = h * 31 + board.sq[s];
		for (int s = 0; s < 64; s++)
			if (pieceAt[s]) h = h * 31 + int(pieceAt[s].pos.x) * 3 + int(pieceAt[s].pos.y) * 5 + int(pieceAt[s].pos.z);
		for (int i = 0; i < MAXPLAYERS; i++)
			if (playeringame[i] && players[i].mo) h = h * 31 + int(players[i].mo.pos.x) + int(players[i].mo.pos.y) * 3 + hover[i];
		return String.Format("tic=%d game=%d ply=%d side=%d gs=%d sel=%d lit=%d req=%d/%d clk=%d/%d ctl=%d/%d res=%d hash=%d",
			level.maptime, gameNumber, board.hMove.Size(), board.side >> 3, gstate, selected, litSquare,
			reqType, reqColour, clockLeft[0], clockLeft[1], controller[0], controller[1], resultCode, h);
	}

	// ------------------------------------------------------------ board floor

	Sector SquareSector(int s)
	{
		Vector3 p = SquarePos(s);
		return level.PointInSector(p.xy);
	}

	void SetSquareLight(int s, int lvl)
	{
		let sec = SquareSector(s);
		if (sec) sec.SetLightLevel(lvl);
	}

	void RefreshBoard()
	{
		int checkSq = -1;
		if (gstate != GS_OVER && board.InCheck(board.side)) checkSq = board.kingSq[board.side >> 3];
		for (int s = 0; s < 64; s++)
		{
			int lvl = 0;
			if (s == lastFrom || s == lastTo) lvl = 4;
			for (int i = 0; i < selMoves.Size(); i++)
			{
				int m = selMoves[i];
				if (ChessBoard.MoveTo(m) == s) lvl = (ChessBoard.MoveFlags(m) & ChessBoard.MF_CAPTURE) ? 3 : 2;
			}
			if (gstate == GS_PROMO && s == promoTo) lvl = 2;
			if (s == checkSq) lvl = 5;
			if (s == selected || (gstate == GS_PROMO && s == promoFrom)) lvl = 1;
			bool lightSq = (((s & 7) + (s >> 3)) & 1) == 1;
			String tex = String.Format("%s%d", lightSq ? "CHL" : "CHD", lvl);
			let sec = SquareSector(s);
			if (sec) sec.SetTexture(Sector.floor, TexMan.CheckForTexture(tex, TexMan.Type_Flat));
		}
		// HUD bookkeeping: captured pieces and material
		for (int i = 0; i < 14; i++) lost[i] = 0;
		for (int i = 0; i < board.hCap.Size(); i++)
		{
			int cap = board.hCap[i];
			if (cap) lost[((cap >> 3) & 1) * 7 + (cap & 7)]++;
		}
		material[0] = board.Material(ChessBoard.C_WHITE);
		material[1] = board.Material(ChessBoard.C_BLACK);
	}

	// ------------------------------------------------------------ developer tests

	String LogString()
	{
		String r = "";
		for (int i = 0; i < moveLog.Size(); i++) r = r .. moveLog[i] .. " ";
		return r;
	}

	// autotest 2: a scripted hotseat game through the real click path.
	// autotest 3: a scripted network game; each move is made by the player
	//             who owns that colour, plus takeback / draw / resign / rematch.
	void RunScript(int which)
	{
		static const String hotseat[] = {
			"e2e4","a7a6","e4e5","d7d5","e5d6","a6a5","d6c7","a5a4","c7b8q","a8b8",
			"g1f3","a4a3","f1c4","a3b2","e1g1","b2a1n","UNDO","b2a1q","NEW",
			"e2e4","e7e5","f1c4","b8c6","d1h5","g8f6","h5f7","END" };
		static const String net[] = {
			"e2e4","e7e5","g1f3","b8c6","f1b5","a7a6","TB1","TB0","g8f6",
			"DRAW0","e1g1","f6e4","DRAW1","DRAW0",
			"AGAIN0","AGAIN1",
			"d2d4","g8f6","c2c4","e7e6","RESIGN1","RESIGN1",
			"AGAIN1","AGAIN0","e2e4","END" };
		if (gstate != GS_HUMAN && gstate != GS_OVER && gstate != GS_PROMO) return;
		if (level.maptime % 8) return;
		int n = (which == 3) ? net.Size() : hotseat.Size();
		if (scriptPos >= n) return;
		String cmd = (which == 3) ? net[scriptPos] : hotseat[scriptPos];

		if (cmd == "END")
		{
			Console.Printf("HELLMATE script done: %s | log: %s", resultText, LogString());
			scriptPos++;
			return;
		}
		if (cmd == "UNDO") { int b = board.hMove.Size(); RequestUndo(controller[0]); Console.Printf("HELLMATE undo: %d -> %d plies", b, board.hMove.Size()); scriptPos++; return; }
		if (cmd == "NEW") { Console.Printf("HELLMATE game 1 log: %s", LogString()); RequestNewGame(controller[0]); scriptPos++; return; }
		// network requests: last character is the colour (0 white, 1 black) of the player acting
		int who = cmd.ByteAt(cmd.Length() - 1) - 48;
		int pn = (who == 0 || who == 1) ? controller[who] : -1;
		if (cmd.Left(2) == "TB")     { RequestUndo(pn); Console.Printf("HELLMATE takeback by %d: req=%d ply=%d", who, reqType, board.hMove.Size()); scriptPos++; return; }
		if (cmd.Left(4) == "DRAW")   { RequestDraw(pn); Console.Printf("HELLMATE draw by %d: req=%d res=%d", who, reqType, resultCode); scriptPos++; return; }
		if (cmd.Left(6) == "RESIGN") { RequestResign(pn); Console.Printf("HELLMATE resign by %d: res=%d %s", who, resultCode, resultText); scriptPos++; return; }
		if (cmd.Left(5) == "AGAIN")
		{
			if (level.maptime - gameOverTic < TICRATE + 2) return;
			Console.Printf("HELLMATE game %d log: %s", gameNumber, LogString());
			int g = gameNumber;
			PlayAgain(pn);
			Console.Printf("HELLMATE again by %d: game %d -> %d, white=%d black=%d", who, g, gameNumber, controller[0], controller[1]);
			scriptPos++;
			return;
		}

		int from = (cmd.ByteAt(1) - 49) * 8 + (cmd.ByteAt(0) - 97);
		int to = (cmd.ByteAt(3) - 49) * 8 + (cmd.ByteAt(2) - 97);
		int mover = controller[board.side >> 3];
		Actor mo = (mover >= 0 && playeringame[mover]) ? players[mover].mo : null;
		if (scriptPhase == 0) { ClickSquare(mo, from); scriptPhase = 1; return; }
		if (scriptPhase == 1)
		{
			int before = board.hMove.Size();
			ClickSquare(mo, to);
			if (gstate == GS_PROMO && cmd.Length() > 4) { scriptPhase = 2; return; }
			if (board.hMove.Size() == before) Console.Printf("HELLMATE script ILLEGAL at %s", cmd);
			scriptPhase = 0;
			scriptPos++;
			return;
		}
		// phase 2: choose the promotion piece in the picker
		int pc = cmd.ByteAt(4);
		int idx = (pc == 113) ? 0 : (pc == 114) ? 1 : (pc == 98) ? 2 : 3;
		PromoClick(64 + idx);
		scriptPhase = 0;
		scriptPos++;
	}

	// Move-generator, search and notation checks (chess_autotest 1).
	void SelfTest()
	{
		static const String fens[] = {
			"rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq -",
			"r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq -",
			"8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - -",
			"r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq -" };
		static const int depths[] = { 4, 3, 4, 3 };
		static const int expect[] = { 197281, 97862, 43238, 9467 };
		let t = new("ChessBoard");
		bool allOk = true;
		for (int i = 0; i < 4; i++)
		{
			t.LoadFEN(fens[i]);
			int ms = MSTime();
			int n = t.Perft(depths[i]);
			bool ok = (n == expect[i]);
			allOk &= ok;
			Console.Printf("HELLMATE perft %d depth %d: %d (expected %d) %s  [%d ms]", i, depths[i], n, expect[i], ok ? "OK" : "FAIL", MSTime() - ms);
		}

		// the resumable search must give exactly the same score for every
		// root move as the plain recursive search
		static const String sfens[] = {
			"r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq -",
			"r1bqkbnr/pppp1ppp/2n5/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R w KQkq -",
			"6k1/5ppp/8/8/8/8/5PPP/3R2K1 w - -",
			"8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - -" };
		for (int i = 0; i < 4; i++)
		{
			for (int d = 1; d <= 3; d++)
			{
				t.LoadFEN(sfens[i]);
				let s = new("ChessSearch");
				s.fullWindow = true;
				s.Init(t, d, 1 << 30, 0);
				while (!s.Step(1 << 20)) {}
				int bad = 0;
				for (int k = 0; k < s.rootMoves.Size(); k++)
				{
					int m = s.rootMoves[k];
					t.MakeMove(m);
					int ref = -t.Search(d - 1, -ChessBoard.INF, ChessBoard.INF, 1);
					t.UnmakeMove();
					if (ref != s.rootScores[k])
					{
						bad++;
						if (bad <= 3) Console.Printf("HELLMATE   mismatch %s: resumable %d, recursive %d", t.Notation(m), s.rootScores[k], ref);
					}
				}
				allOk &= (bad == 0);
				Console.Printf("HELLMATE search check pos %d depth %d: %d moves, %d mismatches %s", i, d, s.rootMoves.Size(), bad, bad == 0 ? "OK" : "FAIL");
			}
		}

		// standard algebraic notation
		static const String nfen[] = {
			"rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq -",
			"4k3/8/8/8/8/8/8/1N1K1N2 w - -",
			"4k3/8/8/8/8/8/8/1N1K1N2 w - -",
			"4k3/8/8/R7/8/8/8/R3K3 w - -",
			"4k3/8/8/3pP3/8/8/8/4K3 w - d6",
			"k7/4P3/8/8/8/8/8/4K3 w - -",
			"r3k2r/8/8/8/8/8/8/R3K2R w KQkq -",
			"r3k2r/8/8/8/8/8/8/R3K2R w KQkq -",
			"6k1/5ppp/8/8/8/8/5PPP/3R2K1 w - -" };
		static const String nmove[] = { "g1f3", "b1d2", "f1d2", "a5a3", "e5d6", "e7e8q", "e1g1", "e1c1", "d1d8" };
		static const String nwant[] = { "Nf3", "Nbd2", "Nfd2", "R5a3", "exd6", "e8=Q+", "O-O", "O-O-O", "Rd8#" };
		for (int i = 0; i < 9; i++)
		{
			t.LoadFEN(nfen[i]);
			String mv = nmove[i];
			int from = (mv.ByteAt(1) - 49) * 8 + (mv.ByteAt(0) - 97);
			int to = (mv.ByteAt(3) - 49) * 8 + (mv.ByteAt(2) - 97);
			int pr = mv.Length() > 4 ? ChessBoard.P_QUEEN : 0;
			Array<int> all;
			t.GenLegal(all);
			String got = "(illegal)";
			for (int k = 0; k < all.Size(); k++)
				if (ChessBoard.MoveFrom(all[k]) == from && ChessBoard.MoveTo(all[k]) == to && ChessBoard.MovePromo(all[k]) == pr) got = t.Notation(all[k]);
			bool ok = got == nwant[i];
			allOk &= ok;
			Console.Printf("HELLMATE notation %s: %s (expected %s) %s", mv, got, nwant[i], ok ? "OK" : "FAIL");
		}

		// AI speed at each strength
		static const String bfen[] = {
			"r1bq1rk1/pp2bppp/2n1pn2/3p4/2PP4/2N1PN2/PP3PPP/R2QKB1R w KQ -",
			"r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq -" };
		for (int p = 0; p < 2; p++)
		{
			for (int lv = 1; lv <= 5; lv++)
			{
				t.LoadFEN(bfen[p]);
				let s = new("ChessSearch");
				s.Init(t, AiDepth(lv), AiNodes(lv), 0);
				int ms = MSTime();
				while (!s.Step(4096)) {}
				ms = MSTime() - ms;
				Console.Printf("HELLMATE ai pos %d %s: depth %d, %d nodes, %d ms (%d nodes/ms), plays %s",
					p, StrengthName(lv), s.completedDepth, s.nodes, ms, s.nodes / max(1, ms), t.Notation(s.bestMove));
			}
		}
		Console.Printf("HELLMATE selftest %s", allOk ? "PASSED" : "FAILED");
	}

	// =================================================================
	//  HUD (ui scope: may differ per machine, never changes the game)
	// =================================================================

	ui double hudScale;
	ui bool showHelp;
	ui bool startMenuDone;
	ui int lastTurnSeen;

	override void ConsoleProcess(ConsoleEvent e)
	{
		if (e.Name ~== "chess_key_new")
		{
			if (multiplayer && HumanCount() >= 2) EventHandler.SendNetworkEvent("chess_new");
			else Menu.SetMenu('HellmateNewGame');
		}
		else if (e.Name ~== "chess_key_help") showHelp = !showHelp;
	}

	override void UiTick()
	{
		if (!board) return;
		// open the new-game menu when a single-player game begins
		if (!startMenuDone && level.maptime > 3)
		{
			startMenuDone = true;
			if (!multiplayer && board.hMove.Size() == 0 && gstate != GS_OVER && menuactive == Menu.Off
				&& CVar.GetCVar('chess_startmenu', players[consoleplayer]).GetBool())
				Menu.SetMenu('HellmateNewGame');
		}
		// network: a chime when it becomes your move
		if (mode == MODE_NET && gstate == GS_HUMAN && turnTic != lastTurnSeen)
		{
			lastTurnSeen = turnTic;
			if (RoleOf(consoleplayer) == (board.side >> 3)) Menu.MenuSound('misc/chat');
		}
	}

	ui void HText(Font f, int col, double x, double y, String txt, double alpha = 1.0, double scale = 1.0)
	{
		Screen.DrawText(f, col, x * hudScale, y * hudScale, txt,
			DTA_ScaleX, hudScale * scale, DTA_ScaleY, hudScale * scale, DTA_Alpha, alpha);
	}

	ui void HTextC(Font f, int col, double cx, double y, String txt, double alpha = 1.0, double scale = 1.0)
	{
		HText(f, col, cx - f.StringWidth(txt) * scale / 2, y, txt, alpha, scale);
	}

	ui void HRect(double x, double y, double w, double h, Color c)
	{
		Screen.Clear(int(x * hudScale), int(y * hudScale), int((x + w) * hudScale), int((y + h) * hudScale), c);
	}

	ui void HFrame(double x, double y, double w, double h, Color c)
	{
		HRect(x, y, w, 1, c);
		HRect(x, y + h - 1, w, 1, c);
		HRect(x, y, 1, h, c);
		HRect(x + w - 1, y, 1, h, c);
	}

	ui void HDim(double x, double y, double w, double h, Color c, double a)
	{
		Screen.Dim(c, a, int(x * hudScale), int(y * hudScale), int(w * hudScale), int(h * hudScale));
	}

	// a small monster icon (its front-facing spawn frame)
	ui double HIcon(int t, int colour, double x, double y, double h)
	{
		let def = GetDefaultByType(PieceClass(t));
		if (!def || !def.SpawnState) return 0;
		TextureID tex;
		bool flp;
		Vector2 sc;
		[tex, flp, sc] = def.SpawnState.GetSpriteTexture(0);
		if (!tex.IsValid()) return 0;
		Vector2 ts = TexMan.GetScaledSize(tex);
		if (ts.y <= 0) return 0;
		double w = h * ts.x / ts.y;
		Screen.DrawTexture(tex, false, x * hudScale, y * hudScale,
			DTA_DestWidthF, w * hudScale, DTA_DestHeightF, h * hudScale,
			DTA_TopOffset, 0, DTA_LeftOffset, 0,
			DTA_ColorOverlay, colour == 0 ? Color(0, 0, 0, 0) : Color(150, 60, 0, 0));
		return w;
	}

	ui String ClockText(int tics)
	{
		int secs = (tics + TICRATE - 1) / TICRATE;
		if (tics < TICRATE * 10) return String.Format("%d.%d", tics / TICRATE, (tics % TICRATE) * 10 / TICRATE);
		return String.Format("%d:%02d", secs / 60, secs % 60);
	}

	ui void DrawPlayerBox(int c, double x, double y, double w, double h)
	{
		Font sf = smallfont;
		bool toMove = (board.side >> 3) == c && gstate != GS_OVER;
		HDim(x, y, w, h, Color(255, 0, 0, 0), toMove ? 0.78 : 0.5);
		if (toMove) HFrame(x, y, w, h, Color(255, 255, 200, 60));
		HRect(x + 3, y + 3, 5, h - 6, c == 0 ? Color(255, 238, 232, 214) : Color(255, 160, 20, 12));
		String nm = SideName(c);
		if (nm.CodePointCount() > 14) nm = nm.Left(14);
		if (controller[c] == consoleplayer && mode != MODE_HOTSEAT) nm = nm .. " (YOU)";
		HText(sf, toMove ? Font.CR_GOLD : Font.CR_GRAY, x + 12, y + 4, nm);
		// clock or AI activity on the right
		if (clocksOn)
		{
			String ct = ClockText(clockLeft[c]);
			int cc = clockLeft[c] < TICRATE * 10 ? Font.CR_RED : (toMove ? Font.CR_WHITE : Font.CR_DARKGRAY);
			HText(sf, cc, x + w - 5 - sf.StringWidth(ct) * 1.5, y + 3, ct, 1.0, 1.5);
		}
		else if (toMove && (gstate == GS_THINK || gstate == GS_WAIT))
		{
			String th = "THINKING";
			for (int i = 0; i < (level.maptime / 8) % 4; i++) th = th .. ".";
			HText(sf, Font.CR_ORANGE, x + w - 5 - sf.StringWidth("THINKING..."), y + 4, th);
		}
		// pieces this side has captured, and material lead
		double ix = x + 12, iy = y + h - 13;
		static const int order[] = { ChessBoard.P_QUEEN, ChessBoard.P_ROOK, ChessBoard.P_BISHOP, ChessBoard.P_KNIGHT, ChessBoard.P_PAWN };
		for (int k = 0; k < 5; k++)
		{
			int t = order[k];
			int n = lost[(c ^ 1) * 7 + t];
			for (int j = 0; j < n && ix < x + w - 30; j++) ix += HIcon(t, c ^ 1, ix, iy, 10) * 0.6;
			if (n) ix += 3;
		}
		int lead = (material[c] - material[c ^ 1]) / 100;
		if (lead > 0) HText(sf, Font.CR_GREEN, ix + 2, iy + 1, "+" .. lead);
	}

	ui String PromptFor(int pn, out int col)
	{
		int role = RoleOf(pn);
		col = Font.CR_TAN;
		if (gstate == GS_OVER)
		{
			if (mode == MODE_NET && HumanCount() >= 2)
			{
				if (role == 0 || role == 1)
				{
					if (rematchReady[role]) return rematchReady[role ^ 1] ? "" : "WAITING FOR YOUR OPPONENT...";
					col = Font.CR_GOLD;
					return rematchReady[role ^ 1] ? "OPPONENT WANTS A REMATCH - FIRE TO ACCEPT" : "FIRE: REMATCH (COLOURS SWAP)";
				}
				return "";
			}
			if (mode == MODE_NET) return (role >= 0) ? "FIRE: PLAY THE AI    N: NEW GAME MENU" : "";
			if (role < 0 && mode != MODE_AI_AI) return "";
			if (mode == MODE_AI_AI) return "FIRE: WATCH AGAIN    N: NEW GAME MENU";
			return "FIRE: PLAY AGAIN    N: NEW GAME MENU    U: TAKE BACK";
		}
		if (level.maptime - resignTic[pn] <= TICRATE * 3) { col = Font.CR_RED; return "PRESS R AGAIN TO RESIGN"; }
		if (mode == MODE_HOTSEAT && level.maptime - drawTic[pn] <= TICRATE * 3) { col = Font.CR_GOLD; return "PRESS O AGAIN TO AGREE A DRAW"; }
		if (reqType != REQ_NONE && (role == 0 || role == 1))
		{
			bool mine = reqColour == role;
			col = mine ? Font.CR_GRAY : Font.CR_GOLD;
			switch (reqType)
			{
				case REQ_TAKEBACK: return mine ? "TAKEBACK REQUESTED - WAITING FOR REPLY" : "OPPONENT ASKS TO TAKE BACK - PRESS U TO ACCEPT";
				case REQ_DRAW:     return mine ? "DRAW OFFERED - WAITING FOR REPLY" : "OPPONENT OFFERS A DRAW - PRESS O TO ACCEPT";
				case REQ_NEWGAME:  return mine ? "NEW GAME REQUESTED - WAITING FOR REPLY" : "OPPONENT WANTS A NEW GAME - PRESS N TO ACCEPT";
			}
		}
		if (gstate == GS_PROMO)
		{
			if (pn == promoPlayer) { col = Font.CR_GOLD; return "PROMOTION! AIM AT A MONSTER AND FIRE  (ALT-FIRE: CANCEL)"; }
			return "OPPONENT IS CHOOSING A PROMOTION";
		}
		return "";
	}

	override void RenderOverlay(RenderEvent e)
	{
		if (!board) return;
		if (automapactive || menuactive != Menu.Off) return;   // keep menus readable
		hudScale = max(1.0, Screen.GetHeight() / 360.0);
		double vw = Screen.GetWidth() / hudScale;
		double vh = Screen.GetHeight() / hudScale;
		Font sf = smallfont;
		Font bf = bigfont;
		int lh = sf.GetHeight() + 2;
		int me = consoleplayer;
		int role = RoleOf(me);
		int myHover = (me >= 0 && me < MAXPLAYERS) ? hover[me] : -1;
		bool myTurn = (gstate == GS_HUMAN && controller[board.side >> 3] == me) || (gstate == GS_PROMO && promoPlayer == me);

		// ---- the two players (top centre)
		double bw = 156, bh = 26;
		DrawPlayerBox(0, vw / 2 - bw - 3, 4, bw, bh);
		DrawPlayerBox(1, vw / 2 + 3, 4, bw, bh);

		// ---- status (top left)
		String line1;
		int c1 = Font.CR_WHITE;
		String sideName = (board.side == ChessBoard.C_WHITE) ? "WHITE" : "BLACK";
		switch (gstate)
		{
		case GS_HUMAN:
		case GS_PROMO:
			if (mode == MODE_NET && (role == 0 || role == 1))
			{
				line1 = myTurn ? "YOUR MOVE" : "OPPONENT'S MOVE";
				c1 = myTurn ? Font.CR_GOLD : Font.CR_GRAY;
			}
			else if (role >= 0 && mode != MODE_HOTSEAT) { line1 = "YOUR MOVE"; c1 = Font.CR_GOLD; }
			else { line1 = sideName .. " TO MOVE"; c1 = (board.side == ChessBoard.C_WHITE) ? Font.CR_WHITE : Font.CR_RED; }
			break;
		case GS_WAIT:
		case GS_THINK:
		{
			line1 = "AI IS PLOTTING";
			for (int i = 0; i < (level.maptime / 8) % 4; i++) line1 = line1 .. ".";
			c1 = Font.CR_ORANGE;
			break;
		}
		case GS_ANIM: line1 = "..."; c1 = Font.CR_DARKGRAY; break;
		case GS_OVER: line1 = "GAME OVER"; c1 = Font.CR_GOLD; break;
		}
		double sy = 46;   // below the engine's message / chat lines
		HDim(4, sy - 3, 150, lh * 3 + 6, Color(255, 0, 0, 0), 0.55);
		HText(sf, c1, 8, sy, line1);
		String aim = "AIM: --";
		if (myHover >= 64) aim = "AIM: " .. PieceName(PromoType(myHover - 64));
		else if (myHover >= 0)
		{
			aim = "AIM: " .. ChessBoard.SquareName(myHover);
			int code = board.sq[myHover];
			if (code) aim = aim .. " " .. PieceName(code & 7);
		}
		HText(sf, Font.CR_GRAY, 8, sy + lh, aim);
		String ml;
		switch (mode)
		{
			case MODE_NET:     ml = (role < 0) ? "TWO-PLAYER GAME - WATCHING" : "NETWORK GAME"; break;
			case MODE_HOTSEAT: ml = "HOTSEAT"; break;
			case MODE_AI_AI:   ml = "AI VS AI - " .. StrengthName(strength); break;
			default:           ml = "VS AI - " .. StrengthName(strength); break;
		}
		if (clocksOn) ml = ml .. " - " .. ClockName(clockMode);
		HText(sf, Font.CR_DARKGRAY, 8, sy + lh * 2, ml);

		// ---- crosshair
		if (gstate != GS_OVER)
		{
			double cx = vw / 2, cy = vh / 2;
			Color ch = myTurn ? Color(255, 255, 208, 64) : Color(255, 120, 110, 100);
			HRect(cx - 5, cy - 0.5, 4, 1, ch);
			HRect(cx + 1, cy - 0.5, 4, 1, ch);
			HRect(cx - 0.5, cy - 5, 1, 4, ch);
			HRect(cx - 0.5, cy + 1, 1, 4, ch);
		}

		// ---- mini board + move list (top right)
		if (CVar.GetCVar('chess_minimap', players[me]).GetBool())
		{
			double cell = 13;
			double bx = vw - cell * 8 - 14, by = 14;
			HDim(bx - 10, by - 8, cell * 8 + 20, cell * 8 + 18, Color(255, 0, 0, 0), 0.6);
			bool flip = (role == 1) || (role == 2 && mode == MODE_HOTSEAT && flipView && board.side == ChessBoard.C_BLACK);
			for (int s = 0; s < 64; s++)
			{
				int f = s & 7, r = s >> 3;
				int df = flip ? 7 - f : f;
				int dr = flip ? r : 7 - r;
				double x = bx + df * cell, y = by + dr * cell;
				bool lightSq = ((f + r) & 1) == 1;
				Color c = lightSq ? Color(255, 200, 190, 165) : Color(255, 70, 40, 40);
				if (s == lastFrom || s == lastTo) c = lightSq ? Color(255, 150, 170, 220) : Color(255, 50, 70, 130);
				if (s == selected) c = Color(255, 230, 180, 30);
				HRect(x, y, cell, cell, c);
				for (int i = 0; i < selMoves.Size(); i++)
					if (ChessBoard.MoveTo(selMoves[i]) == s) HRect(x + cell / 2 - 1.5, y + cell / 2 - 1.5, 3, 3, Color(255, 48, 255, 96));
				if (s == myHover) HFrame(x, y, cell, cell, Color(255, 255, 255, 255));
				int code = board.sq[s];
				if (code)
				{
					bool blk = (code & 8) != 0;
					HRect(x + 1.5, y + 1.5, cell - 3, cell - 3, blk ? Color(255, 20, 0, 0) : Color(255, 90, 90, 90));
					HRect(x + 2, y + 2, cell - 4, cell - 4, blk ? Color(255, 150, 16, 10) : Color(255, 240, 236, 225));
					String g = (code & 7) == ChessBoard.P_PAWN ? "P" : ChessBoard.PieceLetter(code & 7);
					Font gf = NewSmallFont;
					double gs = 0.5;
					Screen.DrawText(gf, blk ? Font.CR_GOLD : Font.CR_BLACK,
						(x + (cell - gf.StringWidth(g) * gs) / 2) * hudScale, (y + (cell - gf.GetHeight() * gs) / 2) * hudScale, g,
						DTA_ScaleX, hudScale * gs, DTA_ScaleY, hudScale * gs);
				}
			}
			for (int i = 0; i < 8; i++)
			{
				String fl = ChessBoard.SquareName(flip ? 7 - i : i).Left(1);
				String rl = String.Format("%d", flip ? i + 1 : 8 - i);
				HText(sf, Font.CR_DARKGRAY, bx + i * cell + 4, by + cell * 8 + 1, fl, 0.8);
				HText(sf, Font.CR_DARKGRAY, bx - 8, by + i * cell + 3, rl, 0.8);
			}

			// move list, two plies per row
			double ly = by + cell * 8 + 14;
			int n = moveLog.Size();
			int first = max(0, n - 12);
			if (first % 2 == 1) first--;
			int rows = 0;
			for (int i = first; i < n; i += 2) rows++;
			if (rows > 0) HDim(bx - 10, ly - 3, cell * 8 + 20, rows * lh + 6, Color(255, 0, 0, 0), 0.5);
			for (int i = first; i < n; i += 2)
			{
				String row = moveLog[i];
				if (i + 1 < n) row = row .. "  " .. moveLog[i + 1];
				HText(sf, (i + 2 >= n) ? Font.CR_GOLD : Font.CR_GRAY, bx - 6, ly, row);
				ly += lh;
			}
		}

		// ---- banner
		int age = level.maptime - bannerTic;
		bool resultUp = gstate == GS_OVER && bannerText == resultText;
		if (bannerText.Length() && (age < 105 || resultUp))
		{
			double a = resultUp ? 1.0 : clamp((105 - age) / 20.0, 0.0, 1.0);
			double bs = min(1.0, vw * 0.6 / max(1, bf.StringWidth(bannerText)));   // long results shrink to fit
			HTextC(bf, bannerColor, vw / 2, vh * 0.2, bannerText, a, bs);
		}
		// turn announcements
		int tAge = level.maptime - turnTic;
		if (gstate == GS_HUMAN && tAge < 70 && !(age < 105 && bannerText == "CHECK!"))
		{
			double a = clamp((70 - tAge) / 15.0, 0.0, 1.0);
			if (mode == MODE_NET && myTurn) HTextC(bf, Font.CR_GOLD, vw / 2, vh * 0.28, "YOUR MOVE", a);
			else if (mode == MODE_HOTSEAT && board.hMove.Size() > 0)
				HTextC(bf, board.side == ChessBoard.C_WHITE ? Font.CR_WHITE : Font.CR_RED, vw / 2, vh * 0.28, sideName .. " TO MOVE", a);
		}

		// ---- prompt (bottom centre)
		int pc;
		String prompt = PromptFor(me, pc);
		if (prompt.Length())
		{
			double pw = sf.StringWidth(prompt) + 16;
			HDim(vw / 2 - pw / 2, vh - 58, pw, lh + 8, Color(255, 0, 0, 0), 0.6);
			HTextC(sf, pc, vw / 2, vh - 54, prompt);
		}

		// ---- controls help
		int helpMode = CVar.GetCVar('chess_help', players[me]).GetInt();
		if (showHelp || helpMode == 2 || (helpMode == 1 && level.maptime - gameStartTic < TICRATE * 30))
		{
			static const String help[] = {
				"FIRE ............ SELECT / MOVE / CHOOSE",
				"ALT-FIRE ........ CANCEL",
				"MOVE / JUMP / CROUCH  FLY",
				"V ............... CHANGE VIEW",
				"U ............... TAKE BACK",
				"O ............... OFFER / ACCEPT DRAW",
				"R ............... RESIGN (PRESS TWICE)",
				"N ............... NEW GAME / REMATCH",
				"H ............... SHOW / HIDE HELP" };
			int nh = 9;
			double hy = vh - nh * lh - 70;
			HDim(4, hy - 4, 200, nh * lh + 6, Color(255, 0, 0, 0), 0.5);
			for (int i = 0; i < nh; i++) HText(sf, Font.CR_TAN, 8, hy + i * lh, help[i]);
		}
	}
}
