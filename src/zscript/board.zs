// =====================================================================
//  HELLMATE - chess rules engine + AI
//  Pure logic, no actors. Square index = rank*8 + file, a1 = 0, h8 = 63.
//  Piece code = type (1..6) | colour (0 = white, 8 = black). 0 = empty.
// =====================================================================

class ChessBoard play
{
	const P_PAWN   = 1;
	const P_KNIGHT = 2;
	const P_BISHOP = 3;
	const P_ROOK   = 4;
	const P_QUEEN  = 5;
	const P_KING   = 6;
	const C_WHITE  = 0;
	const C_BLACK  = 8;

	// move flags (bits 16+)
	const MF_CAPTURE = 1;
	const MF_EP      = 2;
	const MF_CASTLE  = 4;
	const MF_DOUBLE  = 8;
	const MF_PROMO   = 16;

	const MATE  = 100000;
	const INF   = 1000000;

	int sq[64];
	int side;          // colour to move
	int castle;        // 1 = W O-O, 2 = W O-O-O, 4 = B O-O, 8 = B O-O-O
	int ep;            // en-passant target square or -1
	int halfmove;
	int fullmove;
	int kingSq[2];

	// undo stack
	Array<int> hMove;
	Array<int> hCap;
	Array<int> hCastle;
	Array<int> hEp;
	Array<int> hHalf;

	// game-level repetition record (only for moves actually played)
	Array<String> posKeys;

	int nodes;

	static const int VAL[] = { 0, 100, 320, 330, 500, 900, 0 };
	static const int KN_DF[] = { 1, 2, 2, 1, -1, -2, -2, -1 };
	static const int KN_DR[] = { 2, 1, -1, -2, -2, -1, 1, 2 };
	static const int DIR_DF[] = { 1, -1, 0, 0, 1, 1, -1, -1 };   // 0-3 orthogonal, 4-7 diagonal
	static const int DIR_DR[] = { 0, 0, 1, -1, 1, -1, 1, -1 };

	// Piece-square tables, written rank 8 first (white's view).
	static const int PST_P[] = {
		  0,  0,  0,  0,  0,  0,  0,  0,
		 50, 50, 50, 50, 50, 50, 50, 50,
		 10, 10, 20, 30, 30, 20, 10, 10,
		  5,  5, 10, 25, 25, 10,  5,  5,
		  0,  0,  0, 20, 20,  0,  0,  0,
		  5, -5,-10,  0,  0,-10, -5,  5,
		  5, 10, 10,-20,-20, 10, 10,  5,
		  0,  0,  0,  0,  0,  0,  0,  0 };
	static const int PST_N[] = {
		-50,-40,-30,-30,-30,-30,-40,-50,
		-40,-20,  0,  0,  0,  0,-20,-40,
		-30,  0, 10, 15, 15, 10,  0,-30,
		-30,  5, 15, 20, 20, 15,  5,-30,
		-30,  0, 15, 20, 20, 15,  0,-30,
		-30,  5, 10, 15, 15, 10,  5,-30,
		-40,-20,  0,  5,  5,  0,-20,-40,
		-50,-40,-30,-30,-30,-30,-40,-50 };
	static const int PST_B[] = {
		-20,-10,-10,-10,-10,-10,-10,-20,
		-10,  0,  0,  0,  0,  0,  0,-10,
		-10,  0,  5, 10, 10,  5,  0,-10,
		-10,  5,  5, 10, 10,  5,  5,-10,
		-10,  0, 10, 10, 10, 10,  0,-10,
		-10, 10, 10, 10, 10, 10, 10,-10,
		-10,  5,  0,  0,  0,  0,  5,-10,
		-20,-10,-10,-10,-10,-10,-10,-20 };
	static const int PST_R[] = {
		  0,  0,  0,  0,  0,  0,  0,  0,
		  5, 10, 10, 10, 10, 10, 10,  5,
		 -5,  0,  0,  0,  0,  0,  0, -5,
		 -5,  0,  0,  0,  0,  0,  0, -5,
		 -5,  0,  0,  0,  0,  0,  0, -5,
		 -5,  0,  0,  0,  0,  0,  0, -5,
		 -5,  0,  0,  0,  0,  0,  0, -5,
		  0,  0,  0,  5,  5,  0,  0,  0 };
	static const int PST_Q[] = {
		-20,-10,-10, -5, -5,-10,-10,-20,
		-10,  0,  0,  0,  0,  0,  0,-10,
		-10,  0,  5,  5,  5,  5,  0,-10,
		 -5,  0,  5,  5,  5,  5,  0, -5,
		  0,  0,  5,  5,  5,  5,  0, -5,
		-10,  5,  5,  5,  5,  5,  0,-10,
		-10,  0,  5,  0,  0,  0,  0,-10,
		-20,-10,-10, -5, -5,-10,-10,-20 };
	static const int PST_KM[] = {
		-30,-40,-40,-50,-50,-40,-40,-30,
		-30,-40,-40,-50,-50,-40,-40,-30,
		-30,-40,-40,-50,-50,-40,-40,-30,
		-30,-40,-40,-50,-50,-40,-40,-30,
		-20,-30,-30,-40,-40,-30,-30,-20,
		-10,-20,-20,-20,-20,-20,-20,-10,
		 20, 20,  0,  0,  0,  0, 20, 20,
		 20, 30, 10,  0,  0, 10, 30, 20 };
	static const int PST_KE[] = {
		-50,-40,-30,-20,-20,-30,-40,-50,
		-30,-20,-10,  0,  0,-10,-20,-30,
		-30,-10, 20, 30, 30, 20,-10,-30,
		-30,-10, 30, 40, 40, 30,-10,-30,
		-30,-10, 30, 40, 40, 30,-10,-30,
		-30,-10, 20, 30, 30, 20,-10,-30,
		-30,-30,  0,  0,  0,  0,-30,-30,
		-50,-30,-30,-30,-30,-30,-30,-50 };

	// ------------------------------------------------------------ helpers

	clearscope static int MoveFrom(int m)  { return m & 63; }
	clearscope static int MoveTo(int m)    { return (m >> 6) & 63; }
	clearscope static int MovePromo(int m) { return (m >> 12) & 15; }
	clearscope static int MoveFlags(int m) { return m >> 16; }
	static int MakeM(int from, int to, int promo, int flags) { return from | (to << 6) | (promo << 12) | (flags << 16); }

	clearscope static String SquareName(int s)
	{
		if (s < 0 || s > 63) return "--";
		String files = "abcdefgh";
		return files.Mid(s & 7, 1) .. ((s >> 3) + 1);
	}

	clearscope static String PieceLetter(int t)
	{
		switch (t)
		{
			case P_KNIGHT: return "N";
			case P_BISHOP: return "B";
			case P_ROOK:   return "R";
			case P_QUEEN:  return "Q";
			case P_KING:   return "K";
		}
		return "";
	}

	void Reset()
	{
		static const int back[] = { P_ROOK, P_KNIGHT, P_BISHOP, P_QUEEN, P_KING, P_BISHOP, P_KNIGHT, P_ROOK };
		for (int i = 0; i < 64; i++) sq[i] = 0;
		for (int f = 0; f < 8; f++)
		{
			sq[f]      = back[f] | C_WHITE;
			sq[8 + f]  = P_PAWN  | C_WHITE;
			sq[48 + f] = P_PAWN  | C_BLACK;
			sq[56 + f] = back[f] | C_BLACK;
		}
		side = C_WHITE;
		castle = 15;
		ep = -1;
		halfmove = 0;
		fullmove = 1;
		kingSq[0] = 4;
		kingSq[1] = 60;
		hMove.Clear(); hCap.Clear(); hCastle.Clear(); hEp.Clear(); hHalf.Clear();
		posKeys.Clear();
		posKeys.Push(PositionKey());
	}

	// Minimal FEN loader (used by the self-test). Returns false on garbage.
	bool LoadFEN(String fen)
	{
		Array<String> parts;
		fen.Split(parts, " ");
		if (parts.Size() < 2) return false;
		for (int i = 0; i < 64; i++) sq[i] = 0;
		int r = 7, f = 0;
		String pieces = "pnbrqk";
		for (int i = 0; i < int(parts[0].Length()); i++)
		{
			int c = parts[0].ByteAt(i);
			if (c == 47) { r--; f = 0; continue; }                 // '/'
			if (c >= 49 && c <= 56) { f += c - 48; continue; }     // '1'..'8'
			bool white = (c >= 65 && c <= 90);
			int lc = white ? c + 32 : c;
			int t = 0;
			for (int k = 0; k < 6; k++) if (pieces.ByteAt(k) == lc) t = k + 1;
			if (t <= 0 || r < 0 || f > 7) return false;
			sq[r * 8 + f] = t | (white ? C_WHITE : C_BLACK);
			if (t == P_KING) kingSq[white ? 0 : 1] = r * 8 + f;
			f++;
		}
		side = (parts[1] == "b") ? C_BLACK : C_WHITE;
		castle = 0;
		if (parts.Size() > 2)
		{
			if (parts[2].IndexOf("K") >= 0) castle |= 1;
			if (parts[2].IndexOf("Q") >= 0) castle |= 2;
			if (parts[2].IndexOf("k") >= 0) castle |= 4;
			if (parts[2].IndexOf("q") >= 0) castle |= 8;
		}
		ep = -1;
		if (parts.Size() > 3 && parts[3].Length() == 2)
			ep = (parts[3].ByteAt(1) - 49) * 8 + (parts[3].ByteAt(0) - 97);
		halfmove = 0;
		fullmove = 1;
		hMove.Clear(); hCap.Clear(); hCastle.Clear(); hEp.Clear(); hHalf.Clear();
		posKeys.Clear();
		posKeys.Push(PositionKey());
		return true;
	}

	int Perft(int d)
	{
		if (d == 0) return 1;
		Array<int> mv;
		GenMoves(mv, false);
		int n = 0;
		for (int i = 0; i < mv.Size(); i++)
		{
			int mover = side;
			MakeMove(mv[i]);
			if (!InCheck(mover)) n += Perft(d - 1);
			UnmakeMove();
		}
		return n;
	}

	String PositionKey()
	{
		String k = "";
		for (int i = 0; i < 64; i++) k.AppendCharacter(65 + sq[i]);
		k.AppendFormat("%d%d%d", side, castle, ep);
		return k;
	}

	int RepetitionCount()
	{
		String k = PositionKey();
		int n = 0;
		for (int i = 0; i < posKeys.Size(); i++) if (posKeys[i] == k) n++;
		return n;
	}

	static int CastleMask(int s)
	{
		switch (s)
		{
			case 0:  return 15 & ~2;
			case 7:  return 15 & ~1;
			case 4:  return 15 & ~3;
			case 56: return 15 & ~8;
			case 63: return 15 & ~4;
			case 60: return 15 & ~12;
		}
		return 15;
	}

	// ------------------------------------------------------------ attacks

	bool Attacked(int s, int by)
	{
		int f = s & 7, r = s >> 3;
		// pawns
		int pr = (by == C_WHITE) ? r - 1 : r + 1;
		if (pr >= 0 && pr < 8)
		{
			if (f > 0 && sq[pr * 8 + f - 1] == (P_PAWN | by)) return true;
			if (f < 7 && sq[pr * 8 + f + 1] == (P_PAWN | by)) return true;
		}
		// knights
		for (int i = 0; i < 8; i++)
		{
			int nf = f + KN_DF[i], nr = r + KN_DR[i];
			if (nf >= 0 && nf < 8 && nr >= 0 && nr < 8 && sq[nr * 8 + nf] == (P_KNIGHT | by)) return true;
		}
		// king
		for (int i = 0; i < 8; i++)
		{
			int nf = f + DIR_DF[i], nr = r + DIR_DR[i];
			if (nf >= 0 && nf < 8 && nr >= 0 && nr < 8 && sq[nr * 8 + nf] == (P_KING | by)) return true;
		}
		// sliders
		for (int i = 0; i < 8; i++)
		{
			int df = DIR_DF[i], dr = DIR_DR[i];
			int nf = f + df, nr = r + dr;
			while (nf >= 0 && nf < 8 && nr >= 0 && nr < 8)
			{
				int p = sq[nr * 8 + nf];
				if (p != 0)
				{
					if ((p & 8) == by)
					{
						int t = p & 7;
						if (t == P_QUEEN) return true;
						if (i < 4 && t == P_ROOK) return true;
						if (i >= 4 && t == P_BISHOP) return true;
					}
					break;
				}
				nf += df; nr += dr;
			}
		}
		return false;
	}

	bool InCheck(int colour)
	{
		return Attacked(kingSq[colour >> 3], colour ^ 8);
	}

	// ------------------------------------------------------------ move generation

	private void AddPawnMove(out Array<int> mv, int from, int to, int flags, bool promote, bool capsOnly)
	{
		if (promote)
		{
			mv.Push(MakeM(from, to, P_QUEEN, flags | MF_PROMO));
			if (!capsOnly)
			{
				mv.Push(MakeM(from, to, P_ROOK, flags | MF_PROMO));
				mv.Push(MakeM(from, to, P_BISHOP, flags | MF_PROMO));
				mv.Push(MakeM(from, to, P_KNIGHT, flags | MF_PROMO));
			}
		}
		else mv.Push(MakeM(from, to, 0, flags));
	}

	void GenMoves(out Array<int> mv, bool capsOnly)
	{
		mv.Clear();
		int us = side, them = side ^ 8;
		for (int s = 0; s < 64; s++)
		{
			int p = sq[s];
			if (p == 0 || (p & 8) != us) continue;
			int t = p & 7;
			int f = s & 7, r = s >> 3;

			if (t == P_PAWN)
			{
				int dir = (us == C_WHITE) ? 1 : -1;
				int r2 = r + dir;
				if (r2 < 0 || r2 > 7) continue;
				bool promote = (r2 == 0 || r2 == 7);
				int fwd = r2 * 8 + f;
				if (sq[fwd] == 0)
				{
					if (promote || !capsOnly) AddPawnMove(mv, s, fwd, 0, promote, capsOnly);
					int startRank = (us == C_WHITE) ? 1 : 6;
					if (!capsOnly && r == startRank && sq[(r + 2 * dir) * 8 + f] == 0)
						mv.Push(MakeM(s, (r + 2 * dir) * 8 + f, 0, MF_DOUBLE));
				}
				for (int df = -1; df <= 1; df += 2)
				{
					int f2 = f + df;
					if (f2 < 0 || f2 > 7) continue;
					int to = r2 * 8 + f2;
					int q = sq[to];
					if (q != 0 && (q & 8) == them) AddPawnMove(mv, s, to, MF_CAPTURE, promote, capsOnly);
					else if (to == ep) mv.Push(MakeM(s, to, 0, MF_CAPTURE | MF_EP));
				}
			}
			else if (t == P_KNIGHT || t == P_KING)
			{
				for (int i = 0; i < 8; i++)
				{
					int nf, nr;
					if (t == P_KNIGHT) { nf = f + KN_DF[i]; nr = r + KN_DR[i]; }
					else               { nf = f + DIR_DF[i]; nr = r + DIR_DR[i]; }
					if (nf < 0 || nf > 7 || nr < 0 || nr > 7) continue;
					int to = nr * 8 + nf;
					int q = sq[to];
					if (q == 0) { if (!capsOnly) mv.Push(MakeM(s, to, 0, 0)); }
					else if ((q & 8) == them) mv.Push(MakeM(s, to, 0, MF_CAPTURE));
				}
				if (t == P_KING && !capsOnly) GenCastles(mv, s);
			}
			else
			{
				int d0 = (t == P_BISHOP) ? 4 : 0;
				int d1 = (t == P_ROOK) ? 4 : 8;
				for (int i = d0; i < d1; i++)
				{
					int nf = f + DIR_DF[i], nr = r + DIR_DR[i];
					while (nf >= 0 && nf < 8 && nr >= 0 && nr < 8)
					{
						int to = nr * 8 + nf;
						int q = sq[to];
						if (q == 0) { if (!capsOnly) mv.Push(MakeM(s, to, 0, 0)); }
						else
						{
							if ((q & 8) == them) mv.Push(MakeM(s, to, 0, MF_CAPTURE));
							break;
						}
						nf += DIR_DF[i]; nr += DIR_DR[i];
					}
				}
			}
		}
	}

	private void GenCastles(out Array<int> mv, int k)
	{
		int us = side, them = side ^ 8;
		int home = (us == C_WHITE) ? 4 : 60;
		if (k != home) return;
		int kBit = (us == C_WHITE) ? 1 : 4;
		int qBit = (us == C_WHITE) ? 2 : 8;
		if ((castle & kBit) && sq[home + 1] == 0 && sq[home + 2] == 0 && sq[home + 3] == (P_ROOK | us)
			&& !Attacked(home, them) && !Attacked(home + 1, them) && !Attacked(home + 2, them))
			mv.Push(MakeM(home, home + 2, 0, MF_CASTLE));
		if ((castle & qBit) && sq[home - 1] == 0 && sq[home - 2] == 0 && sq[home - 3] == 0 && sq[home - 4] == (P_ROOK | us)
			&& !Attacked(home, them) && !Attacked(home - 1, them) && !Attacked(home - 2, them))
			mv.Push(MakeM(home, home - 2, 0, MF_CASTLE));
	}

	void GenLegal(out Array<int> mv)
	{
		Array<int> pseudo;
		GenMoves(pseudo, false);
		mv.Clear();
		for (int i = 0; i < pseudo.Size(); i++)
		{
			int mover = side;
			MakeMove(pseudo[i]);
			if (!InCheck(mover)) mv.Push(pseudo[i]);
			UnmakeMove();
		}
	}

	// ------------------------------------------------------------ make / unmake

	void MakeMove(int m)
	{
		int from = m & 63, to = (m >> 6) & 63, promo = (m >> 12) & 15, flags = m >> 16;
		int p = sq[from];
		int cap = sq[to];
		int us = side;

		if (flags & MF_EP)
		{
			int cs = (us == C_WHITE) ? to - 8 : to + 8;
			cap = sq[cs];
			sq[cs] = 0;
		}
		hMove.Push(m); hCap.Push(cap); hCastle.Push(castle); hEp.Push(ep); hHalf.Push(halfmove);

		sq[to] = promo ? (promo | us) : p;
		sq[from] = 0;
		if (flags & MF_CASTLE)
		{
			if (to > from) { sq[from + 1] = sq[from + 3]; sq[from + 3] = 0; }
			else           { sq[from - 1] = sq[from - 4]; sq[from - 4] = 0; }
		}
		if ((p & 7) == P_KING) kingSq[us >> 3] = to;
		castle &= CastleMask(from) & CastleMask(to);
		ep = (flags & MF_DOUBLE) ? (from + to) / 2 : -1;
		halfmove = ((p & 7) == P_PAWN || cap != 0) ? 0 : halfmove + 1;
		if (us == C_BLACK) fullmove++;
		side = us ^ 8;
	}

	void UnmakeMove()
	{
		int n = hMove.Size() - 1;
		if (n < 0) return;
		int m = hMove[n], cap = hCap[n];
		int from = m & 63, to = (m >> 6) & 63, promo = (m >> 12) & 15, flags = m >> 16;
		side ^= 8;
		int us = side;
		int p = promo ? (P_PAWN | us) : sq[to];
		sq[from] = p;
		if (flags & MF_EP)
		{
			sq[to] = 0;
			sq[(us == C_WHITE) ? to - 8 : to + 8] = cap;
		}
		else sq[to] = cap;
		if (flags & MF_CASTLE)
		{
			if (to > from) { sq[from + 3] = sq[from + 1]; sq[from + 1] = 0; }
			else           { sq[from - 4] = sq[from - 1]; sq[from - 1] = 0; }
		}
		if ((p & 7) == P_KING) kingSq[us >> 3] = from;
		castle = hCastle[n]; ep = hEp[n]; halfmove = hHalf[n];
		if (us == C_BLACK) fullmove--;
		hMove.Delete(n); hCap.Delete(n); hCastle.Delete(n); hEp.Delete(n); hHalf.Delete(n);
	}

	// A move played in the actual game (records repetition history).
	void PlayMove(int m)
	{
		MakeMove(m);
		posKeys.Push(PositionKey());
	}

	void TakeBack()
	{
		if (hMove.Size() == 0) return;
		UnmakeMove();
		if (posKeys.Size() > 1) posKeys.Delete(posKeys.Size() - 1);
	}

	// ------------------------------------------------------------ game status

	bool InsufficientMaterial()
	{
		int minors = 0;
		for (int i = 0; i < 64; i++)
		{
			int t = sq[i] & 7;
			if (t == P_PAWN || t == P_ROOK || t == P_QUEEN) return false;
			if (t == P_KNIGHT || t == P_BISHOP) minors++;
		}
		return minors <= 1;
	}

	// 0 = ongoing, 1 = checkmate, 2 = stalemate, 3 = 50-move, 4 = repetition, 5 = material
	int GameStatus()
	{
		Array<int> mv;
		GenLegal(mv);
		if (mv.Size() == 0) return InCheck(side) ? 1 : 2;
		if (halfmove >= 100) return 3;
		if (RepetitionCount() >= 3) return 4;
		if (InsufficientMaterial()) return 5;
		return 0;
	}

	// Standard algebraic notation (e4, Nbd7, exd6, O-O, e8=Q+, Qh7#).
	// Must be generated BEFORE the move is played.
	String Notation(int m)
	{
		int from = MoveFrom(m), to = MoveTo(m), promo = MovePromo(m), flags = MoveFlags(m);
		int t = sq[from] & 7;
		String files = "abcdefgh";
		String s;
		if (flags & MF_CASTLE) s = (to > from) ? "O-O" : "O-O-O";
		else if (t == P_PAWN)
		{
			if (flags & MF_CAPTURE) s = files.Mid(from & 7, 1) .. "x" .. SquareName(to);
			else s = SquareName(to);
			if (promo) s = s .. "=" .. PieceLetter(promo);
		}
		else
		{
			s = PieceLetter(t);
			// disambiguate when another piece of the same kind can reach 'to'
			Array<int> legal;
			GenLegal(legal);
			bool clash = false, sameFile = false, sameRank = false;
			for (int i = 0; i < legal.Size(); i++)
			{
				int o = MoveFrom(legal[i]);
				if (o == from || MoveTo(legal[i]) != to || (sq[o] & 7) != t) continue;
				clash = true;
				if ((o & 7) == (from & 7)) sameFile = true;
				if ((o >> 3) == (from >> 3)) sameRank = true;
			}
			if (clash)
			{
				if (!sameFile) s = s .. files.Mid(from & 7, 1);
				else if (!sameRank) s = s .. ((from >> 3) + 1);
				else s = s .. SquareName(from);
			}
			if (flags & MF_CAPTURE) s = s .. "x";
			s = s .. SquareName(to);
		}
		MakeMove(m);
		if (InCheck(side))
		{
			Array<int> rep;
			GenLegal(rep);
			s = s .. (rep.Size() == 0 ? "#" : "+");
		}
		UnmakeMove();
		return s;
	}

	// A private copy of the position for the AI to search on (the real board
	// must stay intact while the AI thinks across many tics).
	ChessBoard Clone()
	{
		let c = new("ChessBoard");
		for (int i = 0; i < 64; i++) c.sq[i] = sq[i];
		c.side = side;
		c.castle = castle;
		c.ep = ep;
		c.halfmove = halfmove;
		c.fullmove = fullmove;
		c.kingSq[0] = kingSq[0];
		c.kingSq[1] = kingSq[1];
		for (int i = 0; i < posKeys.Size(); i++) c.posKeys.Push(posKeys[i]);
		return c;
	}

	clearscope static int PieceValue(int t)
	{
		static const int v[] = { 0, 100, 320, 330, 500, 900, 0 };
		return v[clamp(t, 0, 6)];
	}

	// Material on the board for one colour (promotions count at full value).
	int Material(int colour)
	{
		int n = 0;
		for (int i = 0; i < 64; i++)
			if (sq[i] && (sq[i] & 8) == colour) n += PieceValue(sq[i] & 7);
		return n;
	}

	// Can this colour still deliver mate at all? (used when the opponent's flag falls)
	bool CanMate(int colour)
	{
		int minors = 0;
		for (int i = 0; i < 64; i++)
		{
			int p = sq[i];
			if (!p || (p & 8) != colour) continue;
			int t = p & 7;
			if (t == P_PAWN || t == P_ROOK || t == P_QUEEN) return true;
			if (t == P_KNIGHT || t == P_BISHOP) minors++;
		}
		return minors >= 2;
	}

	// ------------------------------------------------------------ evaluation

	int Evaluate()
	{
		int score = 0;
		int npm = 0;
		int wMat = 0, bMat = 0;
		int wB = 0, bB = 0;
		for (int i = 0; i < 64; i++)
		{
			int t = sq[i] & 7;
			if (t >= P_KNIGHT && t <= P_QUEEN) npm += VAL[t];
		}
		bool endgame = npm <= 2600;
		for (int i = 0; i < 64; i++)
		{
			int p = sq[i];
			if (p == 0) continue;
			int t = p & 7;
			bool white = (p & 8) == 0;
			int idx = white ? (7 - (i >> 3)) * 8 + (i & 7) : i;
			int v = VAL[t];
			switch (t)
			{
				case P_PAWN:   v += PST_P[idx]; break;
				case P_KNIGHT: v += PST_N[idx]; break;
				case P_BISHOP: v += PST_B[idx]; if (white) wB++; else bB++; break;
				case P_ROOK:   v += PST_R[idx]; break;
				case P_QUEEN:  v += PST_Q[idx]; break;
				case P_KING:   v += endgame ? PST_KE[idx] : PST_KM[idx]; break;
			}
			if (white) { score += v; wMat += VAL[t]; }
			else       { score -= v; bMat += VAL[t]; }
		}
		if (wB >= 2) score += 30;
		if (bB >= 2) score -= 30;
		// mop-up: when clearly ahead in the endgame, drive kings together
		if (endgame && abs(wMat - bMat) >= 300)
		{
			int wk = kingSq[0], bk = kingSq[1];
			int dist = abs((wk & 7) - (bk & 7)) + abs((wk >> 3) - (bk >> 3));
			int bonus = (14 - dist) * 6;
			score += (wMat > bMat) ? bonus : -bonus;
		}
		return (side == C_WHITE) ? score : -score;
	}

	// ------------------------------------------------------------ search

	void OrderMoves(out Array<int> mv)
	{
		Array<int> keys;
		int n = mv.Size();
		for (int i = 0; i < n; i++)
		{
			int m = mv[i];
			int k = 0;
			int fl = m >> 16;
			if (fl & MF_CAPTURE)
			{
				int victim = (fl & MF_EP) ? P_PAWN : (sq[(m >> 6) & 63] & 7);
				k = 10 * VAL[victim] - VAL[sq[m & 63] & 7] + 10000;
			}
			if (fl & MF_PROMO) k += VAL[(m >> 12) & 15] + 5000;
			keys.Push(k);
		}
		// insertion sort, descending
		for (int i = 1; i < n; i++)
		{
			int km = keys[i], mm = mv[i];
			int j = i - 1;
			while (j >= 0 && keys[j] < km)
			{
				keys[j + 1] = keys[j];
				mv[j + 1] = mv[j];
				j--;
			}
			keys[j + 1] = km;
			mv[j + 1] = mm;
		}
	}

	int Quiesce(int alpha, int beta, int qd)
	{
		nodes++;
		int stand = Evaluate();
		if (stand >= beta) return stand;
		if (stand > alpha) alpha = stand;
		if (qd >= 5) return alpha;
		Array<int> mv;
		GenMoves(mv, true);
		OrderMoves(mv);
		for (int i = 0; i < mv.Size(); i++)
		{
			int mover = side;
			MakeMove(mv[i]);
			if (InCheck(mover)) { UnmakeMove(); continue; }
			int s = -Quiesce(-beta, -alpha, qd + 1);
			UnmakeMove();
			if (s >= beta) return s;
			if (s > alpha) alpha = s;
		}
		return alpha;
	}

	int Search(int depth, int alpha, int beta, int ply)
	{
		if (halfmove >= 100) return 0;
		if (depth <= 0) return Quiesce(alpha, beta, 0);
		nodes++;
		bool checked = InCheck(side);
		if (checked && ply < 6) depth++;   // check extension (bounded)
		Array<int> mv;
		GenMoves(mv, false);
		OrderMoves(mv);
		int legal = 0;
		int best = -INF;
		for (int i = 0; i < mv.Size(); i++)
		{
			int mover = side;
			MakeMove(mv[i]);
			if (InCheck(mover)) { UnmakeMove(); continue; }
			legal++;
			int s = -Search(depth - 1, -beta, -alpha, ply + 1);
			UnmakeMove();
			if (s > best) best = s;
			if (s >= beta) return s;
			if (s > alpha) alpha = s;
		}
		if (legal == 0) return checked ? -MATE + ply : 0;
		return best;
	}
}
