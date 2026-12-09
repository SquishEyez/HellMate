// =====================================================================
//  HELLMATE - the player: a floating commander with a selector, no gun.
// =====================================================================

class ChessPlayer : DoomPlayer
{
	Default
	{
		Player.DisplayName "Commander";
		Player.StartItem "ChessSelector";
		Player.ViewBob 0.0;
		+NODAMAGE
		-SOLID
		-SHOOTABLE      // other players never block your aim at the board
	}

	override void GiveDefaultInventory()
	{
		Super.GiveDefaultInventory();
		// Strip anything inherited from DoomPlayer; keep only the selector.
		TakeInventory("Pistol", 1);
		TakeInventory("Fist", 1);
		TakeInventory("Clip", 999);
		if (!FindInventory("ChessSelector")) GiveInventory("ChessSelector", 1);
		let w = Weapon(FindInventory("ChessSelector"));
		if (w && player)
		{
			player.ReadyWeapon = null;
			player.PendingWeapon = w;
		}
	}

	override void PostBeginPlay()
	{
		Super.PostBeginPlay();
		// Permanent flight: Jump rises, Crouch descends.
		bFly = true;
		bNoGravity = true;
	}

	override void Tick()
	{
		Super.Tick();
		if (!bFly) { bFly = true; bNoGravity = true; }
	}
}

class ChessSelector : Weapon
{
	Default
	{
		Weapon.SelectionOrder 1;
		Weapon.SlotNumber 1;
		Weapon.BobStyle "Smooth";
		Weapon.BobSpeed 0.0;
		+WEAPON.NOALERT
		+WEAPON.CHEATNOTWEAPON
		+WEAPON.DONTBOB
		+WEAPON.NOAUTOFIRE
		+INVENTORY.UNDROPPABLE
		+INVENTORY.UNTOSSABLE
		Tag "Selector";
	}

	action void A_ChessClick()
	{
		let h = ChessHandler(EventHandler.Find("ChessHandler"));
		if (h && player) h.OnClick(player.mo);
	}

	action void A_ChessAlt()
	{
		let h = ChessHandler(EventHandler.Find("ChessHandler"));
		if (h && player) h.OnAltClick(player.mo);
	}

	States
	{
	Ready:
		TNT1 A 1 A_WeaponReady;
		Loop;
	Deselect:
		TNT1 A 1 A_Lower;
		Loop;
	Select:
		TNT1 A 1 A_Raise;
		Loop;
	Fire:
		TNT1 A 6 A_ChessClick;
		TNT1 A 4;
		Goto Ready;
	AltFire:
		TNT1 A 6 A_ChessAlt;
		TNT1 A 6;
		Goto Ready;
	}
}

// Minimal status bar: the chess HUD is drawn by ChessHandler.RenderOverlay.
class ChessStatusBar : BaseStatusBar
{
	override void Draw(int state, double TicFrac)
	{
		Super.Draw(state, TicFrac);
	}
}
