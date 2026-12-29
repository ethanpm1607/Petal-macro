; AI Gather inside Petal: starts the eyes (gather.py), fixes the camera and says how far it may walk
class AI {
	static on := 0, tried := 0, placed := 0 ; placed = this gather uses the place of the AI, not the one of the Gather tab
	static tested := Map("pine tree", 1, "bamboo", 1, "blue flower", 1) ; the fields where it walks. The others use the normal pattern until they are tested
	static Dir() {
		for d in [A_WorkingDir "\AI Gather", A_WorkingDir "\..\AI Gather"]
			if FileExist(d "\gather.py")
				return d
		return ""
	}
	static Mem() {
		static p := 0
		if !p && (h := DllCall("OpenFileMapping", "UInt", 6, "Int", 0, "Str", "Local\PetalAIGather", "Ptr"))
			p := DllCall("MapViewOfFile", "Ptr", h, "UInt", 6, "UInt", 0, "UInt", 0, "UPtr", 0, "Ptr")
		return p
	}
	static Get(i) => (p := AI.Mem()) ? NumGet(p, i * 4, "Int") : 0
	static Set(i, v) => (p := AI.Mem()) ? NumPut("Int", Round(v), p, i * 4) : 0
	; it cannot answer while it loads another model, so then it has 25 s if its process (27) is still there
	static Running() => (AI.Get(0) = 0x4149) && (((A_TickCount & 0x7FFFFFFF) - AI.Get(1)) & 0x7FFFFFFF) < ((AI.Get(2) = 0 && ProcessExist(AI.Get(27))) ? 25000 : 3000)
	; it measures the field with 4 points of a 16:9 screen, so with another shape the distances are wrong
	static Allowed() => ScreenSize.Wide()
	static IsOn() => (NUI.AI()["on"] = "1") && AI.Allowed()
	; "off", "setup" (being installed), "none" (not installed), "screen" (not 16:9), "stopped", "starting", "ready", "nogame", "failed"
	static State() {
		if AISetup.Busy()
			return "setup"
		if !AISetup.Ready()
			return "none"
		if !AI.Allowed()
			return "screen"
		if AI.Running()
			return ["starting", "ready", "nogame", "failed"][Min(3, Max(0, AI.Get(2))) + 1]
		return (NUI.AI()["on"] != "1") ? "off" : (A_TickCount - AI.tried < 25000) ? "starting" : "stopped"
	}
	static Ensure() { ; opens it if it is on and not there yet
		if !AI.IsOn() || AI.Running() || ((AI.State() != "stopped") && (AI.State() != "starting")) || (AI.tried && A_TickCount - AI.tried < 25000)
			return
		AI.tried := A_TickCount, d := AI.Dir()
		try Run('"' d '\.venv\Scripts\pythonw.exe" "' d '\gather.py" --pid ' ProcessExist() ' --ini "' A_WorkingDir '\settings\ai_gather.ini"', d, "Hide")
	}
	; opens it when the macro opens, so it is ready before Start. After a reload the old one needs some seconds to close, so it looks 3 times
	static Warm() {
		for ms in [1500, 6000, 11000]
			SetTimer(ObjBindMethod(AI, "Ensure"), -ms) ; a new object each time: the same function would move the timer that is already there
	}
	static Wait() { ; opens it if it has to and gives it up to 25 s. 1 = it can be used
		AI.Ensure(), t := A_TickCount
		while (AI.State() = "starting") && (A_TickCount - t < 25000)
			Sleep 100
		return (AI.State() = "ready") || (AI.State() = "nogame")
	}
	; its own place in each field, so it does not use the Gather tab. The camera looks at that corner, so behind it there is only open field.
	; Pine Tree, Lower Right: there is only grass behind that corner, so it looks at the whole field from outside
	static Spot(field, &loc, &dist, &rdir, &rtimes) {
		static at := Map("pine tree", 0, "bamboo", 1, "blue flower", 2), turn := Map("Upper Left", ["Left", 1], "Left", ["Left", 2], "Lower Left", ["Left", 3], "Lower", ["Left", 4], "Upper Right", ["Right", 1], "Right", ["Right", 2], "Lower Right", ["Right", 3])
		AI.placed := 0, m := NUI.AI()
		if !AI.IsOn() || !at.Has(f := StrLower(field)) || (AI.State() = "none")
			return
		if !AI.Wait() ; it did not start: the normal pattern runs in the place of the Gather tab
			return
		AI.placed := 1
		loc := p := m["s" at[f]], dist := Integer(m["d" at[f]]), rdir := turn.Has(p) ? turn[p][1] : "None", rtimes := turn.Has(p) ? turn[p][2] : 1
		if (f = "pine tree") && (p = "Lower Right")
			rdir := "Left", rtimes := 1
		else if (f = "bamboo") && (p = "Upper Left")
			rtimes := 2
		else if (f = "blue flower") && (p = "Center")
			rdir := "Right", rtimes := 2
	}
	static Begin(field, loc, dist, rdir, rtimes) {
		; half of each field, in tiles: the same sizes Natro uses to place the sprinkler
		static size := Map("sunflower", [1250, 2000], "dandelion", [2500, 1000], "mushroom", [1250, 1750], "blue flower", [2750, 750], "clover", [2000, 1500], "spider", [2000, 2000], "strawberry", [1500, 2000]
			, "bamboo", [3000, 1250], "pineapple", [1750, 3000], "stump", [1500, 1500], "cactus", [1500, 2500], "pumpkin", [1500, 2500], "pine tree", [2500, 1750], "rose", [2500, 1500], "mountain top", [2250, 1500], "pepper", [1500, 2250], "coconut", [1500, 2250])
		AI.on := 0
		if (NUI.AI()["on"] != "1") || !size.Has(f := StrLower(field))
			return 0
		if !AI.tested.Has(f) {
			nm_setStatus("Using", "Normal pattern - AI Gather is not tested in " field)
			return 0
		}
		if !AI.Allowed() {
			nm_setStatus("Warning", "AI Gather needs a 16:9 screen, like 1920x1080. Using the normal pattern")
			return 0
		}
		if !AI.placed || !AI.Wait() {
			nm_setStatus("Warning", "AI Gather did not start. Using the normal pattern")
			return 0
		}
		k := 18 / 4000, ly := size[f][1] * k, lx := size[f][2] * k ; tiles from the middle to the edge
		sy := (InStr(loc, "Upper") ? 1 : InStr(loc, "Lower") ? -1 : 0) * ly * dist / 10, sx := (InStr(loc, "Right") ? 1 : InStr(loc, "Left") ? -1 : 0) * lx * dist / 10
		AI.Set(19, (-lx * 1.12 - sx) * 1000), AI.Set(20, (lx * 1.12 - sx) * 1000), AI.Set(21, (-ly * 1.12 - sy) * 1000), AI.Set(22, (ly * 1.12 - sy) * 1000)
		; Pine Tree, lower right: gather.py finds the two edges of the field (23 x 31 flowers) and keeps it in its place without the sprinkler
		AI.Set(31, 0)
		if (f = "pine tree") && (loc = "Lower Right") {
			e := 11.5 - 0.7875 * dist, n := 15.5 - 1.125 * dist
			AI.Set(31, Round(e * 100) * 10000 + Round(n * 100)), AI.Set(19, -(22.5 - e) * 1000), AI.Set(20, (e - 0.7) * 1000), AI.Set(21, -(n - 0.7) * 1000), AI.Set(22, (30.5 - n) * 1000)
		}
		AI.Set(24, (rdir = "Left") ? 45 * rtimes : (rdir = "Right") ? -45 * rtimes : 0), AI.Set(23, 0), AI.Set(25, 0)
		AI.on := 1, AI.NatroCamera(), AI.Camera()
		nm_setStatus("Using", "AI Gather - " NUI.AI()["mode"] " - " loc " " dist)
		return 1
	}
	; Natro's own camera, all the way out. The paths and the sprinkler search expect this one
	static NatroCamera() {
		Send "{" RotDown " 11}{" RotUp " 7}"
		Loop 8
			Send("{" ZoomOut "}"), Sleep(50)
	}
	; from Natro's camera to the one of the AI: more tilted, so it sees more field around you
	static Camera() {
		n := Integer(NUI.AI()["tilt"]), z := Integer(NUI.AI()["zoom"])
		if (n > 25)
			Send "{" RotUp " " (n - 25) // 15 "}"
		Loop z
			Send("{" ZoomIn "}"), Sleep(50)
		AI.Set(29, 54.5 * 0.69 ** z * 10), AI.Set(28, n) ; so gather.py measures with the same camera
	}
	static Drift() { ; after each round. The camera is never touched here
		if AI.on {
			if (SprinklerType != "Supreme") ; it is the only one nm_LocateSprinkler can find
				return
			if AI.Get(31) && ((((A_TickCount & 0x7FFFFFFF) - AI.Get(37)) & 0x7FFFFFFF) < 8000) ; it sees the edges of the field: it already knows where it is
				return
			if (nm_LocateSprinkler(&x, &y) != 1) || (Abs(x - windowWidth / 2) > windowWidth * 0.2) || (Abs(y - windowHeight / 2) > windowHeight * 0.25) ; too far to be the sprinkler: a bee or a balloon with the same color
				return
		}
		nm_fieldDriftCompensation()
	}
	static End() {
		if AI.on
			AI.NatroCamera()
		AI.on := 0
	}
	static Home() { ; before leaving the field it goes back to the sprinkler: the way home starts there. The normal pattern has to finish its round, or the camera stays turned
		AI.Set(23, 1), KeyWait("F14", "T30 L")
	}
	; the normal pattern without its camera tilts (Skillet looks at the floor): the AI needs its camera to stay still
	static NoTilt(code) => RegExReplace(RegExReplace(code, "i)\bSend(Input|Event|Play)?\b[^\r\n,)]*\bRot(Up|Down)\b[^\r\n,)]*\)?", "Sleep(0)"), "i)\bnm_cameraRotation\(\s*[`"'](up|down)[`"'][^\r\n)]*\)", "Sleep(0)")
	static Fallback(pattern) => (AI.on && patterns.Has(p := NUI.AI()["fa"])) ? p : pattern
	static Code(pattern) => AI.on ? 'if AiCycle() {`nSend "{F14 up}"`nreturn`n}`n' AI.NoTilt(patterns[AI.Fallback(pattern)]) : patterns[pattern]
	static Vars() => AI.on && (AI.Set(30, ShiftLockEnabled = 1), 1) ? 'aiNewWalk := ' NewWalk '`naiBase := ' MoveSpeedNum '`n#Include "%A_ScriptDir%\submacros\ai_walk.ahk"`n' : ''
}
