// =====================================================================
//  HELLMATE - the pieces. Doom II monsters, puppeteered by the handler.
//  They have no AI of their own: the handler drives their states.
//  All sprites come from the loaded IWAD (Doom II's own frames).
//
//    Pawn   = Zombieman      Knight = Pinky Demon    Bishop = Revenant
//    Rook   = Mancubus       Queen  = Arch-vile      King   = Cyberdemon
// =====================================================================

class ChessPiece : Actor
{
	int ptype;          // ChessBoard.P_*
	int colour;         // ChessBoard.C_WHITE / C_BLACK
	int square;
	Actor victim;       // set by the handler before an attack
	bool impactDone;    // set by A_ChessFire at the moment of impact
	bool meleeCapture;  // knight: leaps in, then bites

	Default
	{
		+SHOOTABLE      // so the selector trace can hit us
		+NODAMAGE
		+NOGRAVITY
		+NOBLOOD
		+DONTTHRUST
		+NOTAUTOAIMED
		+DONTBLAST
		-SOLID          // the player walks through the army freely
		Health 1000;
		Radius 24;
		Height 64;
	}

	void A_FaceVictim()
	{
		if (victim) A_Face(victim, 0, 0);
	}

	// Melee frames when the victim is adjacent and this piece has them.
	statelabel AttackLabel(Actor v)
	{
		if (v && FindState("Melee") && (v.pos.xy - pos.xy).Length() < 180) return "Melee";
		return "Missile";
	}

	void A_ChessFire(Sound snd, class<Actor> fx)
	{
		A_StartSound(snd, CHAN_WEAPON);
		if (victim)
		{
			A_Face(victim, 0, 0);
			if (fx) Spawn(fx, victim.pos + (0, 0, victim.height * 0.5), ALLOW_REPLACE);
			// the blow lands: the victim flinches before it falls
			let vp = ChessPiece(victim);
			if (vp) vp.ChessFlinch();
		}
		impactDone = true;
	}

	void A_ChessFlames()
	{
		A_StartSound("vile/start", CHAN_VOICE);
		if (victim) Spawn("ChessFXFire", victim.pos, ALLOW_REPLACE);
	}

	void ChessFlinch()
	{
		if (FindState("Pain")) SetStateLabel("Pain");
	}

	// Captured: play the death. Heavy blasts (rook, queen, king) use the
	// gib frames where the monster has them.
	void ChessDie(bool gib)
	{
		bShootable = false;
		victim = null;
		if (gib && FindState("XDeath")) SetStateLabel("XDeath");
		else SetStateLabel("Death");
	}

	// Snap straight to the corpse frame (used when rebuilding after a take-back).
	void ChessCorpse()
	{
		bShootable = false;
		SetStateLabel("Dead");
	}
}

// ---------------------------------------------------------------- Pawn
class ChessPawn : ChessPiece
{
	Default
	{
		Height 70;
		Scale 1.25;
		SeeSound "grunt/sight";
		DeathSound "grunt/death";
		Tag "Pawn (Zombieman)";
	}
	States
	{
	Spawn:
		POSS AB 10;
		Loop;
	See:
		POSS AABBCCDD 4;
		Loop;
	Missile:
		POSS E 10 A_FaceVictim;
		POSS F 8 Bright A_ChessFire("grunt/attack", "BulletPuff");
		POSS E 8;
		Goto Spawn;
	Pain:
		POSS G 3;
		POSS G 3 A_Pain;
		Goto Spawn;
	Death:
		POSS H 5;
		POSS I 5 A_Scream;
		POSS J 5 A_NoBlocking;
		POSS K 5;
	Dead:
		POSS L -1;
		Stop;
	XDeath:
		POSS M 5;
		POSS N 5 A_XScream;
		POSS O 5 A_NoBlocking;
		POSS PQRST 5;
		POSS U -1;
		Stop;
	}
}

// ---------------------------------------------------------------- Knight
class ChessKnight : ChessPiece
{
	Default
	{
		Radius 36;
		Height 68;
		Scale 1.2;
		SeeSound "demon/sight";
		DeathSound "demon/death";
		Tag "Knight (Pinky Demon)";
	}
	override void PostBeginPlay()
	{
		Super.PostBeginPlay();
		meleeCapture = true;
	}
	States
	{
	Spawn:
		SARG AB 10;
		Loop;
	See:
		SARG AABBCCDD 2;
		Loop;
	Melee:
		SARG EF 8 A_FaceVictim;
		SARG G 8 A_ChessFire("demon/melee", null);
		SARG G 6;
		Goto Spawn;
	Pain:
		SARG H 2;
		SARG H 2 A_Pain;
		Goto Spawn;
	Death:
		SARG I 8;
		SARG J 8 A_Scream;
		SARG KLM 4;
	Dead:
		SARG N -1;
		Stop;
	}
}

// ---------------------------------------------------------------- Bishop
class ChessBishop : ChessPiece
{
	Default
	{
		Height 90;
		Scale 1.1;
		SeeSound "skeleton/sight";
		DeathSound "skeleton/death";
		Tag "Bishop (Revenant)";
	}
	States
	{
	Spawn:
		SKEL AB 10;
		Loop;
	See:
		SKEL AABBCCDDEEFF 2;
		Loop;
	Melee:
		SKEL G 6 A_FaceVictim;
		SKEL H 6 A_ChessFire("skeleton/melee", null);
		SKEL I 6;
		Goto Spawn;
	Missile:
		SKEL J 10 Bright A_FaceVictim;
		SKEL K 10 A_ChessFire("skeleton/attack", "ChessFXTracer");
		SKEL K 10;
		Goto Spawn;
	Pain:
		SKEL L 5;
		SKEL L 5 A_Pain;
		Goto Spawn;
	Death:
		SKEL LM 7;
		SKEL N 7 A_Scream;
		SKEL O 7 A_NoBlocking;
		SKEL P 7;
	Dead:
		SKEL Q -1;
		Stop;
	}
}

// ---------------------------------------------------------------- Rook
class ChessRook : ChessPiece
{
	Default
	{
		Radius 44;
		Height 64;
		Scale 1.0;
		SeeSound "fatso/sight";
		DeathSound "fatso/death";
		Tag "Rook (Mancubus)";
	}
	States
	{
	Spawn:
		FATT AB 15;
		Loop;
	See:
		FATT AABBCCDDEEFF 4;
		Loop;
	Missile:
		FATT G 20 { A_FaceVictim(); A_StartSound("fatso/raiseguns", CHAN_WEAPON); }
		FATT H 10 Bright A_ChessFire("fatso/attack", "ChessFXBlast");
		FATT IG 5;
		Goto Spawn;
	Pain:
		FATT J 3;
		FATT J 3 A_Pain;
		Goto Spawn;
	Death:
		FATT K 6;
		FATT L 6 A_Scream;
		FATT MNOPQRS 6;
	Dead:
		FATT T -1;
		Stop;
	}
}

// ---------------------------------------------------------------- Queen
class ChessQueen : ChessPiece
{
	Default
	{
		Height 100;
		Scale 1.25;
		SeeSound "vile/sight";
		DeathSound "vile/death";
		Tag "Queen (Arch-vile)";
	}
	States
	{
	Spawn:
		VILE AB 10;
		Loop;
	See:
		VILE AABBCCDDEEFF 2;
		Loop;
	Missile:
		VILE G 10 Bright A_FaceVictim;
		VILE H 8 Bright A_ChessFlames;
		VILE IJKLMN 8 Bright;
		VILE O 8 Bright A_ChessFire("vile/stop", "ChessFXBlast");
		VILE P 20 Bright;
		Goto Spawn;
	Pain:
		VILE Q 5;
		VILE Q 5 A_Pain;
		Goto Spawn;
	Death:
		VILE Q 7;
		VILE R 7 A_Scream;
		VILE S 7 A_NoBlocking;
		VILE TUVWXY 7;
	Dead:
		VILE Z -1;
		Stop;
	}
}

// ---------------------------------------------------------------- King
class ChessKing : ChessPiece
{
	Default
	{
		Radius 40;
		Height 110;
		Scale 1.0;
		SeeSound "cyber/sight";
		DeathSound "cyber/death";
		Tag "King (Cyberdemon)";
	}
	States
	{
	Spawn:
		CYBR AB 10;
		Loop;
	See:
		CYBR A 3 A_StartSound("cyber/hoof", CHAN_BODY);
		CYBR ABBCC 3;
		CYBR D 3 A_StartSound("spider/walk", CHAN_BODY);
		CYBR D 3;
		Loop;
	Missile:
		CYBR E 6 A_FaceVictim;
		CYBR F 12 A_ChessFire("weapons/rocklf", "ChessFXBlast");
		CYBR E 12;
		Goto Spawn;
	Pain:
		CYBR G 10;
		CYBR G 10 A_Pain;
		Goto Spawn;
	Death:
		CYBR H 10;
		CYBR I 10 A_Scream;
		CYBR JKLMNO 10;
	Dead:
		CYBR P -1;
		Stop;
	}
}

// =====================================================================
//  Harmless visual effects (no damage, no collision)
// =====================================================================

class ChessFX : Actor
{
	Default
	{
		+NOINTERACTION
		+NOGRAVITY
		+NOBLOCKMAP
		RenderStyle "Add";
		Alpha 1.0;
	}
}

class ChessFXBlast : ChessFX
{
	States
	{
	Spawn:
		MISL B 8 Bright A_StartSound("weapons/rocklx", CHAN_AUTO);
		MISL C 6 Bright;
		MISL D 4 Bright;
		Stop;
	}
}

class ChessFXTracer : ChessFX
{
	States
	{
	Spawn:
		FBXP A 8 Bright A_StartSound("skeleton/tracex", CHAN_AUTO);
		FBXP B 6 Bright;
		FBXP C 4 Bright;
		Stop;
	}
}

class ChessFXFire : ChessFX
{
	States
	{
	Spawn:
		FIRE A 2 Bright A_StartSound("vile/firestrt", CHAN_AUTO);
		FIRE BABCBCDCDEDEFEFGFGH 2 Bright;
		FIRE H 2 Bright A_StartSound("vile/firecrkl", CHAN_AUTO);
		Stop;
	}
}

class ChessFXTeleport : ChessFX
{
	Default
	{
		RenderStyle "Translucent";
		Alpha 0.8;
	}
	States
	{
	Spawn:
		TFOG A 6 Bright NoDelay A_StartSound("misc/teleport", CHAN_AUTO);
		TFOG BABCDEFGHIJ 6 Bright;
		Stop;
	}
}

// =====================================================================
//  Promotion picker: the four candidates float in front of the player
//  who is promoting. Aim at one and fire.
// =====================================================================

class ChessPromoChoice : Actor
{
	int choice;
	int ptype;

	Default
	{
		+SHOOTABLE      // so the selector trace can hit it
		+NODAMAGE
		+NOGRAVITY
		+NOBLOOD
		+DONTTHRUST
		+NOTAUTOAIMED
		+DONTBLAST
		-SOLID
		Health 1000;
		Radius 28;
		Height 62;
	}

	void SetChoice(int t)
	{
		ptype = t;
		switch (t)
		{
			case ChessBoard.P_QUEEN:  A_SetScale(0.50); SetStateLabel("Queen"); break;
			case ChessBoard.P_ROOK:   A_SetScale(0.52); SetStateLabel("Rook"); break;
			case ChessBoard.P_BISHOP: A_SetScale(0.55); SetStateLabel("Bishop"); break;
			default:                  A_SetScale(0.80); SetStateLabel("Knight"); break;
		}
	}

	States
	{
	Spawn:
		TNT1 A -1;
		Stop;
	Queen:
		VILE AB 10 Bright;
		Loop;
	Rook:
		FATT AB 12 Bright;
		Loop;
	Bishop:
		SKEL AB 10 Bright;
		Loop;
	Knight:
		SARG AB 10 Bright;
		Loop;
	}
}
