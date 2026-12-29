/*
Screen size check for Natro Macro (Modified)
Copyright © Natro Team (https://github.com/NatroTeam) for Natro Macro; this file is also GPL-3.0.

Only tells: it never changes the screen. The macro is made and tested in 1920x1080. The rest of Petal uses the size of the
Roblox window, but AI Gather needs a 16:9 screen, so it cannot be turned on with another shape (see AI.Allowed).
"Do not show again" is kept in settings\screen_size.ini and only for that size.
*/
class ScreenSize {
	static W := 1920, H := 1080, ini := "settings\screen_size.ini"

	; called once when the macro opens
	static Check() {
		; an older version could change the screen while the macro was open: put the normal size back, only once
		if (IniRead(ScreenSize.ini, "Screen", "Changed", 0) = 1) {
			now := ScreenSize.Mode(-1), saved := ScreenSize.Mode(-2)
			if now && saved && (now.w = ScreenSize.W) && (now.h = ScreenSize.H) && !(saved.w = now.w && saved.h = now.h)
				ScreenSize.Undo()
			IniWrite 0, ScreenSize.ini, "Screen", "Changed"
		}
	}

	; called when the macro finished loading
	static Ready() {
		; not after a reload, or when it was opened by itself (auto-start, restart after a crash): nobody may be there
		if !A_Args.Has(1) && (EnvGet("NATRO_SCREEN_ASKED") != 1)
			NUI.When(() => ScreenSize.Tell())
	}

	static Tell() {
		if !(now := ScreenSize.Mode(-1)) || (now.w = ScreenSize.W && now.h = ScreenSize.H)
			return
		size := now.w "x" now.h
		if (IniRead(ScreenSize.ini, "Screen", "Hide", "") = size)
			return
		EnvSet "NATRO_SCREEN_ASKED", 1 ; a reload keeps this, closing the macro does not
		text := "Your screen is " size ". This macro is made and tested in " ScreenSize.W "x" ScreenSize.H ", so something may fail."
		if (small := ScreenSize.Small(now))
			text .= "`n`nYour screen is too small: Petal may not work well."
		text .= "`n`n" (ScreenSize.Wide(now) ? "AI Gather can be used, but it is not tested in this size." : "AI Gather is off: it needs a 16:9 screen, like " ScreenSize.W "x" ScreenSize.H ".")
			. " You can change the size in the Windows display settings."
		NUI.Form({title: "Screen size", text: text, warn: small, buttons: [["OK", "OK"]], checks: [["never", "Do not show again", 0, 1]], links: [], wait: 0
			, done: (key, on) => on["never"] && ScreenSize.Hide(size), classic: () => ScreenSize.Classic(text, size)})
	}
	static Hide(size) => IniWrite(size, ScreenSize.ini, "Screen", "Hide")

	; the normal Windows window, for when the new one is not open
	static Classic(text, size) {
		win := Gui("+AlwaysOnTop -MinimizeBox", "Screen size")
		win.SetFont("s9 cDefault Norm", "Tahoma")
		win.Add("Text", "x12 y12 w330", text)
		never := win.Add("CheckBox", "x12 y+12", "Do not show again")
		win.Add("Button", "x12 y+12 w330 h28 Default", "OK").OnEvent("Click", (*) => (never.Value && ScreenSize.Hide(size), win.Destroy()))
		win.OnEvent("Close", (*) => win.Destroy()), win.OnEvent("Escape", (*) => win.Destroy())
		win.Show("w354")
	}

	; 1 = the screen is 16:9 (1920x1080, 2560x1440, 3840x2160...). 1366x768 is also sold as 16:9
	static Wide(now := ScreenSize.Mode(-1)) => now ? (Abs(now.w / now.h - 16 / 9) < 0.01) : 1
	; the same limits Natro uses in its debug report
	static Small(now) => (now.w <= 1300) || (now.h <= 600)

	; n: -1 = the size now, -2 = the one saved in Windows. Returns 0 if it cannot be read
	static Mode(n) {
		dm := Buffer(220, 0), NumPut("UShort", 220, dm, 68)
		if !DllCall("EnumDisplaySettingsW", "Ptr", 0, "Int", n, "Ptr", dm)
			return 0
		return {w: NumGet(dm, 172, "UInt"), h: NumGet(dm, 176, "UInt")}
	}
	; back to the size saved in Windows
	static Undo() => DllCall("ChangeDisplaySettingsExW", "Ptr", 0, "Ptr", 0, "Ptr", 0, "UInt", 0, "Ptr", 0)
}
