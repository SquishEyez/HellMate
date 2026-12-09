// =====================================================================
//  HELLMATE - resumable AI search.
//
//  Alpha-beta with quiescence, run on a private copy of the board using an
//  explicit stack, so it can stop after any number of nodes and carry on
//  next tic. That keeps the game rendering smoothly at every difficulty,
//  and because work is counted in nodes (not milliseconds) every machine in
//  a network game reaches exactly the same decision on exactly the same tic.
//
//  Iterative deepening: depth 1, 2, ... up to maxDepth, stopping early when
//  the node cap is reached. Root moves are re-ordered by the previous
//  iteration's scores; killer moves and a history table order the rest.
// =====================================================================

class ChessSearch play
{
	const STACK = 48;
	const INF  = 1000000;
	const MATE = 100000;

	ChessBoard b;
	int maxDepth;
	int nodeLimit;
	int jitterMax;     // random bonus added to root scores (weaker levels blunder more)
	bool fullWindow;   // self-test: search every root move with a full window

	int nodes;
	bool done;
	int bestMove, bestScore, completedDepth;

	// root
	Array<int> rootMoves;
	Array<int> rootScores;
	int iterDepth, rootIdx, iterBest, iterBestScore, iterBestRaw, iterAlpha;
	bool rootActive, childDone;
	int childResult;
	int made;          // moves made on b below the root position

	// explicit stack, index = ply (1 = position after the root move)
	int sp;
	int fDepth[STACK], fAlpha[STACK], fBeta[STACK], fBest[STACK], fLegal[STACK];
	int fIdx[STACK], fStart[STACK], fCount[STACK], fQd[STACK], fCur[STACK], fState[STACK];
	bool fQ[STACK], fChecked[STACK];
	Array<int> mstack;
	Array<int> tmp;
	Array<int> keys;
	int killer1[STACK], killer2[STACK];
	int hist[4096];

	void Init(ChessBoard src, int depthMax, int nodeCap, int jitter)
	{
		b = src.Clone();
		maxDepth = max(1, depthMax);
		nodeLimit = nodeCap;
		jitterMax = max(0, jitter);
		nodes = 0;
		done = false;
		sp = 0;
		made = 0;
		mstack.Clear();
		b.GenLegal(rootMoves);
		b.OrderMoves(rootMoves);
		rootScores.Clear();
		for (int i = 0; i < rootMoves.Size(); i++) rootScores.Push(0);
		bestMove = rootMoves.Size() ? rootMoves[0] : 0;
		bestScore = 0;
		completedDepth = 0;
		if (rootMoves.Size() <= 1 && !fullWindow) { done = true; return; }   // forced (or no) move
		iterDepth = 1;
		BeginIteration();
	}

	// Search until 'budget' more nodes are used or the decision is made.
	bool Step(int budget)
	{
		int nodeStop = nodes + budget;
		while (!done && nodes < nodeStop)
		{
			if (!rootActive) StartRootMove();
			else
			{
				StepFrame();
				if (childDone) FinishRootMove();
			}
			if (!done && nodes >= nodeLimit && completedDepth >= 1) Abort();
		}
		return done;
	}

	// ------------------------------------------------------------ root

	private void BeginIteration()
	{
		rootIdx = 0;
		iterBest = rootMoves[0];
		iterBestScore = -INF;
		iterBestRaw = -INF;
		iterAlpha = -INF;
		rootActive = false;
	}

	private void StartRootMove()
	{
		if (rootIdx >= rootMoves.Size()) { EndIteration(); return; }
		int m = rootMoves[rootIdx];
		b.MakeMove(m);
		made = 1;
		if (b.RepetitionCount() >= 2)   // this move would complete a threefold repetition
		{
			b.UnmakeMove();
			made = 0;
			RecordRoot(m, 0);
			return;
		}
		childDone = false;
		rootActive = true;
		sp = 0;
		PushFrame(iterDepth - 1, -INF, fullWindow ? INF : -iterAlpha, false, 0);
	}

	private void FinishRootMove()
	{
		int score = -childResult;
		b.UnmakeMove();
		made = 0;
		rootActive = false;
		childDone = false;
		RecordRoot(rootMoves[rootIdx], score);
	}

	private void RecordRoot(int m, int score)
	{
		rootScores[rootIdx] = score;
		int j = (jitterMax > 0 && abs(score) < MATE / 2) ? random(0, jitterMax) : 0;
		if (score + j > iterBestScore) { iterBestScore = score + j; iterBest = m; iterBestRaw = score; }
		// keep searching moves that come within 'jitter' of the best with an exact window,
		// so the random bonus can pick between them fairly
		if (!fullWindow && score - jitterMax > iterAlpha) iterAlpha = score - jitterMax;
		rootIdx++;
	}

	private void EndIteration()
	{
		completedDepth = iterDepth;
		bestMove = iterBest;
		bestScore = iterBestRaw;
		// stable sort root moves by this iteration's score, best first
		int n = rootMoves.Size();
		for (int i = 1; i < n; i++)
		{
			int ks = rootScores[i], km = rootMoves[i];
			int j = i - 1;
			while (j >= 0 && rootScores[j] < ks)
			{
				rootScores[j + 1] = rootScores[j];
				rootMoves[j + 1] = rootMoves[j];
				j--;
			}
			rootScores[j + 1] = ks;
			rootMoves[j + 1] = km;
		}
		if (iterDepth >= maxDepth || nodes >= nodeLimit || (!fullWindow && abs(bestScore) >= MATE - 200)) { done = true; return; }
		iterDepth++;
		BeginIteration();
	}

	// Node cap reached part-way through an iteration.
	private void Abort()
	{
		while (made > 0) { b.UnmakeMove(); made--; }
		sp = 0;
		mstack.Clear();
		rootActive = false;
		// The first root move searched is last iteration's best, so once it has
		// been completed at this depth the partial result is at least as good.
		if (rootIdx > 0 && iterBestRaw > -INF) { bestMove = iterBest; bestScore = iterBestRaw; }
		done = true;
	}

	// ------------------------------------------------------------ tree

	private void PushFrame(int depth, int alpha, int beta, bool q, int qd)
	{
		sp++;
		fDepth[sp] = depth;
		fAlpha[sp] = alpha;
		fBeta[sp] = beta;
		fQ[sp] = q;
		fQd[sp] = qd;
		fState[sp] = 0;
		fIdx[sp] = 0;
		fCount[sp] = 0;
		fStart[sp] = mstack.Size();
	}

	private void StepFrame()
	{
		int k = sp;
		if (fState[k] == 0)
		{
			// ---- entering the node
			fState[k] = 1;
			if (!fQ[k])
			{
				if (b.halfmove >= 100) { PopNode(0); return; }
				if (fDepth[k] <= 0) { fQ[k] = true; fQd[k] = 0; }
			}
			nodes++;
			if (fQ[k])
			{
				int stand = b.Evaluate();
				if (stand >= fBeta[k]) { PopNode(stand); return; }
				if (stand > fAlpha[k]) fAlpha[k] = stand;
				if (fQd[k] >= 5 || k >= STACK - 4) { PopNode(fAlpha[k]); return; }
				Generate(k, true);
			}
			else
			{
				bool chk = b.InCheck(b.side);
				fChecked[k] = chk;
				if (chk && k < 6) fDepth[k]++;   // check extension (bounded)
				fLegal[k] = 0;
				fBest[k] = -INF;
				if (k >= STACK - 4) { PopNode(b.Evaluate()); return; }
				Generate(k, false);
			}
			return;
		}
		// ---- try the next move
		while (fIdx[k] < fCount[k])
		{
			int m = mstack[fStart[k] + fIdx[k]];
			fIdx[k]++;
			int mover = b.side;
			b.MakeMove(m);
			if (b.InCheck(mover)) { b.UnmakeMove(); continue; }
			made++;
			fCur[k] = m;
			if (fQ[k]) PushFrame(0, -fBeta[k], -fAlpha[k], true, fQd[k] + 1);
			else
			{
				fLegal[k]++;
				PushFrame(fDepth[k] - 1, -fBeta[k], -fAlpha[k], false, 0);
			}
			return;
		}
		// ---- out of moves
		if (fQ[k]) PopNode(fAlpha[k]);
		else if (fLegal[k] == 0) PopNode(fChecked[k] ? -MATE + k : 0);
		else PopNode(fBest[k]);
	}

	// Pop the current node and hand its score to the parent.
	private void PopNode(int v)
	{
		while (true)
		{
			mstack.Resize(fStart[sp]);
			sp--;
			if (sp == 0) { childResult = v; childDone = true; return; }
			b.UnmakeMove();
			made--;
			int k = sp;
			int s = -v;
			if (fQ[k])
			{
				if (s >= fBeta[k]) { v = s; continue; }   // cutoff: this node returns too
				if (s > fAlpha[k]) fAlpha[k] = s;
				return;
			}
			if (s > fBest[k]) fBest[k] = s;
			if (s >= fBeta[k])
			{
				int m = fCur[k];
				if (!(ChessBoard.MoveFlags(m) & (ChessBoard.MF_CAPTURE | ChessBoard.MF_PROMO)))
				{
					if (killer1[k] != m) { killer2[k] = killer1[k]; killer1[k] = m; }
					int hi = (m & 63) * 64 + ((m >> 6) & 63);
					hist[hi] += fDepth[k] * fDepth[k];
					if (hist[hi] > 50000) for (int i = 0; i < 4096; i++) hist[i] >>= 1;
				}
				v = s;
				continue;
			}
			if (s > fAlpha[k]) fAlpha[k] = s;
			return;
		}
	}

	private void Generate(int k, bool capsOnly)
	{
		b.GenMoves(tmp, capsOnly);
		int n = tmp.Size();
		keys.Clear();
		for (int i = 0; i < n; i++)
		{
			int m = tmp[i];
			int fl = m >> 16;
			int key;
			if (fl & ChessBoard.MF_CAPTURE)
			{
				int victim = (fl & ChessBoard.MF_EP) ? ChessBoard.P_PAWN : (b.sq[(m >> 6) & 63] & 7);
				key = 1000000 + 10 * ChessBoard.PieceValue(victim) - ChessBoard.PieceValue(b.sq[m & 63] & 7);
			}
			else if (m == killer1[k]) key = 900000;
			else if (m == killer2[k]) key = 899000;
			else key = hist[(m & 63) * 64 + ((m >> 6) & 63)];
			if (fl & ChessBoard.MF_PROMO) key += 500000 + ChessBoard.PieceValue((m >> 12) & 15);
			keys.Push(key);
		}
		for (int i = 1; i < n; i++)
		{
			int kk = keys[i], mm = tmp[i];
			int j = i - 1;
			while (j >= 0 && keys[j] < kk)
			{
				keys[j + 1] = keys[j];
				tmp[j + 1] = tmp[j];
				j--;
			}
			keys[j + 1] = kk;
			tmp[j + 1] = mm;
		}
		fStart[k] = mstack.Size();
		for (int i = 0; i < n; i++) mstack.Push(tmp[i]);
		fCount[k] = n;
	}
}
