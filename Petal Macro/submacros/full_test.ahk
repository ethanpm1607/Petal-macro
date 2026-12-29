/*
Full Test for Natro Macro (Modified)
Copyright © Natro Team (https://github.com/NatroTeam) for Natro Macro; this file is also GPL-3.0.

Goes to every quest giver, field and planter spot with the same paths and functions the macro uses, takes a picture of each
step and writes a report in the "test reports" folder.
Each part can be tested alone, and the fields can be picked one by one.
It never presses E (quest givers, planters), does not convert, does not gather, does not plant and uses no items.
Everything it changes is in memory only: when it ends (or with Stop) the macro reloads with the normal settings.
*/
class FullTest {
	static running := 0, win := 0, dir := "", num := 0, total := Map("OK", 0, "FAIL", 0, "NOT SEEN", 0), bad := ""
	static givers := ["Polar", "Black", "Brown", "Bucko", "Riley", "Honey"]
	static fields := ["Sunflower", "Dandelion", "Mushroom", "Blue Flower", "Clover", "Spider", "Strawberry", "Bamboo", "Pineapple"
		, "Stump", "Cactus", "Pumpkin", "Pine Tree", "Rose", "Mountain Top", "Coconut", "Pepper"]
	static readers := Map("Polar", nm_PolarQuestProg, "Black", nm_BlackQuestProg, "Brown", nm_BrownQuestProg, "Bucko", nm_BuckoQuestProg, "Riley", nm_RileyQuestProg)

	static planters := ["Plastic", "Candy", "Blue Clay", "Red Clay", "Tacky", "Pesticide", "Heat Treated", "Hydroponic", "Petal", "Paper", "Ticket", "Planter Of Plenty"]
	; [key, name]
	static parts := [["screen", "Screen and menus"], ["hive", "Sign of your hive"], ["log", "Quest log"], ["givers", "Quest givers"], ["fields", "Fields"], ["bag", "Planters in the bag"], ["spots", "Planter spots"]]

	; asks what to test
	static Ask(*) {
		if FullTest.running || !MainGui["StartButton"].Enabled
			return
		text := 'Tick the parts to test and press Start. "Fields..." lets you pick the fields. It never presses E, does not plant and uses no items.'
			. "`nYour character will reset many times. Do not touch the mouse or the keyboard. To stop: " StopHotkey "."
		FullTest.Form("Full Test", text, [["All", "Everything"], ["Ticked", "Start"], ["Pick", "Fields..."], ["Cancel", "Cancel"]], FullTest.parts, (key, on) => FullTest.Chosen(key, on))
	}
	static Chosen(key, on) {
		if (key = "Cancel")
			return
		all := Map()
		for part in FullTest.parts
			all[part[1]] := 1
		if (key = "All")
			return FullTest.Begin(all, FullTest.fields)
		if (key = "Pick") {
			; without Fields or Planter spots ticked, the picked fields are tested as Fields
			if !(on["fields"] || on["spots"])
				on["fields"] := 1
			list := []
			for field in FullTest.fields
				list.Push([StrReplace(field, " "), field])
			return FullTest.Form("Full Test: fields", "Tick the fields you want to test. They are used for: " FullTest.Names(on, ["fields", "spots"]) ".", [["Start", "Start"], ["Cancel", "Cancel"]], list, (key2, on2) => (key2 = "Start") && FullTest.Picked(on, on2))
		}
		for , ticked in on
			if ticked
				return FullTest.Begin(on, FullTest.fields)
		FullTest.Ask() ; nothing was ticked
	}
	static Picked(on, on2) {
		list := []
		for field in FullTest.fields
			if on2[StrReplace(field, " ")]
				list.Push(field)
		return list.Length ? FullTest.Begin(on, list) : FullTest.Chosen("Pick", on)
	}
	; the names of the ticked parts. only: just these keys
	static Names(on, only := 0) {
		names := ""
		for part in FullTest.parts
			if on[part[1]] && (!only || (part[1] = only[1]) || (part[1] = only[2]))
				names .= (names ? ", " : "") part[2]
		return names
	}

	; a question with things to tick. done(key, on): on has 1 or 0 for each thing
	static Form(title, text, buttons, list, done) {
		checks := []
		for x in list
			checks.Push([x[1], x[2], 0, 1])
		NUI.Form({title: title, text: text, warn: 0, buttons: buttons, checks: checks, links: [], wait: 0, done: done, classic: () => FullTest.Classic(title, text, buttons, list, done)})
	}
	; the normal Windows window, for when the new one is not open
	static Classic(title, text, buttons, list, done) {
		FullTest.CloseClassic()
		win := FullTest.win := Gui("+AlwaysOnTop -MinimizeBox", title)
		win.SetFont("s9 cDefault Norm", "Tahoma")
		win.Add("Text", "x12 y10 w400", text)
		boxes := Map()
		for x in list
			boxes[x[1]] := win.Add("CheckBox", (Mod(A_Index, 3) = 1 ? "x12 y+8" : "x+4 yp") " w130 h18", x[2])
		for b in buttons
			win.Add("Button", (A_Index = 1 ? "x12 y+12 Default" : "x+6 yp") " w95 h28", b[2]).OnEvent("Click", Press.Bind(b[1]))
		win.Show("w424")

		Press(key, *) {
			on := Map()
			for k, box in boxes
				on[k] := box.Value
			FullTest.CloseClassic()
			done(key, on)
		}
	}
	static CloseClassic() {
		if FullTest.win
			try FullTest.win.Destroy()
		FullTest.win := 0
	}

	; on: which parts, fields: which fields
	static Begin(on, fields) {
		if FullTest.running || !MainGui["StartButton"].Enabled
			return
		FullTest.CloseClassic()
		if !GetRobloxHWND() {
			MsgBox "Open Bee Swarm Simulator first, then start the Full Test again.", "Full Test", 0x40030 " T60"
			return
		}
		FullTest.running := 1
		SetTimer(() => FullTest.Run(on, fields), -50)
	}

	static Run(on, fields) {
		FullTest.Prepare()
		FullTest.dir := A_WorkingDir "\test reports\" FormatTime(, "yyyy-MM-dd HH.mm.ss")
		DirCreate FullTest.dir
		FullTest.Write("Petal Macro - Full Test`r`nStarted " FormatTime(, "yyyy-MM-dd HH:mm:ss") "`r`nParts: " FullTest.Names(on) "`r`n"
			. "OK = it worked   FAIL = it did not work   NOT SEEN = it could not be tested`r`n"
			. "The macro can be wrong too: look at the pictures, mostly the ones of the fields and the planter spots.`r`n")

		if on["screen"] {
			FullTest.Write("`r`n--- Screen and menus ---`r`n")
			FullTest.Step("Top bar", () => FullTest.TopBar())
			FullTest.Step("Item list and Grid View", () => FullTest.Items())
			FullTest.Step("Quest log", () => FullTest.QuestLog())
			FullTest.Step("Speed", () => FullTest.Speed())
		}
		if on["hive"] {
			FullTest.Write("`r`n--- Hive ---`r`n")
			FullTest.Step("Sign of your hive", () => FullTest.HiveSign())
		}
		if on["log"] {
			FullTest.Write("`r`n--- Quests in the log ---`r`n")
			for giver in FullTest.givers
				FullTest.Step(FullTest.Name(giver) " quest", FullTest.ReadQuest.Bind(FullTest, giver))
		}
		if on["givers"] {
			FullTest.Write("`r`n--- Quest givers ---`r`n")
			for giver in FullTest.givers
				FullTest.Step("Go to " FullTest.Name(giver), FullTest.Giver.Bind(FullTest, giver))
		}
		if on["fields"] {
			FullTest.Write("`r`n--- Fields ---`r`n")
			for field in fields
				FullTest.Step(field " and back", FullTest.Field.Bind(FullTest, field))
		}
		if on["bag"] {
			FullTest.Write("`r`n--- Planters in the bag ---`r`n")
			for planter in FullTest.planters
				FullTest.Step(FullTest.PlanterName(planter), FullTest.Planter.Bind(FullTest, planter))
		}
		if on["spots"] {
			FullTest.Write("`r`n--- Planter spots ---`r`n")
			for field in fields
				FullTest.Step(field " planter spot", FullTest.Spot.Bind(FullTest, field))
		}
		FullTest.Finish()
	}

	; same as Start, without farming: no timers, no field boost, no hotbar, no items
	static Prepare() {
		global AutoFieldBoostActive, AFBrollingDice, AFBuseGlitter, AFBuseBooster, ActiveHotkeys, CurrentField, HiveConfirmed, youDied, offsetY
			, QuestLadybugs, QuestRhinoBeetles, QuestSpider, QuestMantis, QuestScorpions, QuestWerewolf
			, BuckoRhinoBeetles, BuckoMantis, RileyLadybugs, RileyScorpions, RileyAll
		SetTimer Background, 0
		SetKeyDelay 100+KeyDelay
		nm_LockTabs()
		MainGui["StartButton"].Enabled := MainGui["PauseButton"].Enabled := 0
		try Hotkey StartHotkey, "Off"
		try Hotkey PauseHotkey, "Off"
		AutoFieldBoostActive := AFBrollingDice := AFBuseGlitter := AFBuseBooster := HiveConfirmed := youDied := 0
		QuestLadybugs := QuestRhinoBeetles := QuestSpider := QuestMantis := QuestScorpions := QuestWerewolf := 0
		BuckoRhinoBeetles := BuckoMantis := RileyLadybugs := RileyScorpions := RileyAll := 0
		ActiveHotkeys := [], CurrentField := "None"
		nm_setStatus("Full Test", "Started")
		ActivateRoblox()
		DisconnectCheck()
		GetRobloxClientPos(hwnd := GetRobloxHWND()), offsetY := GetYOffset(hwnd) ; Start does this too, and every part needs it
		nm_setShiftLock(0)
		nm_OpenMenu()
	}

	; does one step, takes a picture and writes the result. An error in a step never stops the test
	static Step(name, test) {
		nm_setStatus("Full Test", name)
		begin := A_TickCount
		try
			result := test()
		catch as e {
			try nm_endWalk()
			result := ["FAIL", "Error: " e.Message]
		}
		status := result[1], FullTest.total[status] += 1
		if (status = "FAIL")
			FullTest.bad .= "`n- " name
		pic := FullTest.Picture(name (status = "OK" ? "" : " " status), (status = "FAIL" || name = "Sign of your hive") ? "png" : "jpg")
		FullTest.Write(Format("{:-9} {} ({} s) {}{}`r`n", status, name, Round((A_TickCount - begin) / 1000), result[2], pic ? "  [" pic "]" : ""))
	}

	static Picture(name, type := "jpg") {
		file := Format("{:02} {}.{}", ++FullTest.num, name, type), saved := -1
		try {
			if GetRobloxClientPos() && (windowWidth > 0) {
				pBM := Gdip_BitmapFromScreen(windowX "|" windowY "|" windowWidth "|" windowHeight)
				saved := Gdip_SaveBitmapToFile(pBM, FullTest.dir "\" file)
				Gdip_DisposeImage(pBM)
			}
		}
		return (saved = 0) ? file : ""
	}

	static Write(text) => FileAppend(text, FullTest.dir "\report.txt", "UTF-8")

	; ---- screen
	static TopBar() {
		global offsetY
		offsetY := GetYOffset(GetRobloxHWND(), &failed, 1)
		return failed ? ["FAIL", "The Pollen bar was not found"] : ["OK", "Height " offsetY]
	}

	static MenuIsOpen(tab) {
		global offsetY
		GetRobloxClientPos(hwnd := GetRobloxHWND()), offsetY := GetYOffset(hwnd)
		pBMScreen := Gdip_BitmapFromScreen(windowX "|" windowY+offsetY+72 "|350|80")
		found := Gdip_ImageSearch(pBMScreen, bitmaps[tab], , , , , , 2)
		Gdip_DisposeImage(pBMScreen)
		return found = 1
	}

	static Items() {
		nm_OpenMenu("itemmenu")
		if !FullTest.MenuIsOpen("itemmenu")
			return ["FAIL", "The item menu did not open"]
		return nm_GridViewOff(GetRobloxHWND(), offsetY) ? ["OK", "The items are a list with names"] : ["FAIL", "The items are not a list with names"]
	}

	static QuestLog() {
		nm_OpenMenu("questlog")
		return FullTest.MenuIsOpen("questlog") ? ["OK", ""] : ["FAIL", "The quest log did not open"]
	}

	; the speed is read by the walk script, so ask it
	static Speed() {
		nm_OpenMenu()
		if !NewWalk
			return ["NOT SEEN", "MoveSpeed Correction is off, the macro does not read the speed"]
		file := FullTest.dir "\speed.tmp", speed := ""
		nm_createWalk('Loop 5`n{`nspeed := DetectMovespeed(&s, &f)`nSleep 100`n}`nFileAppend Round(speed, 1), "' file '"')
		KeyWait("F14", "D T5 L") && KeyWait("F14", "T10 L")
		nm_endWalk()
		try speed := FileRead(file), FileDelete(file)
		if !IsNumber(speed) || (speed <= 0) || (speed > 1000)
			return ["FAIL", "The speed could not be read"]
		return ["OK", "Reads " speed " with the buffs you have now, " MoveSpeedNum " without. Compare it with the game"]
	}

	; after a reset the character stands at the hive, so the sign has to be there (with pollen or with an empty bag)
	static HiveSign() {
		global HiveConfirmed
		HiveConfirmed := 0
		nm_Reset(0, 2000, 0)
		GetRobloxClientPos(GetRobloxHWND())
		Loop 10 {
			if nm_ConfirmAtHive()
				return ["OK", "The macro sees it"]
			Sleep 100
		}
		return ["FAIL", "The macro does not see it"]
	}

	; ---- quests
	static Name(giver) => giver ((giver ~= "^(Polar|Black|Brown)$") ? " Bear" : " Bee")

	static ReadQuest(giver) {
		global PolarQuestCheck, BlackQuestCheck, BrownQuestCheck, BuckoQuestCheck, RileyQuestCheck
			, PolarStart, BlackStart, BrownStart, BuckoStart, RileyStart
		if (giver = "Honey")
			return FullTest.ReadHoney()
		%giver "QuestCheck"% := 1, %giver "Start"% := 0 ; the reader does nothing if the quest is off, and sets Start only if it finds the title
		try
			(FullTest.readers[giver])()
		catch as e {
			if IsObject(%giver "Start"%)
				return ["FAIL", "The quest is in the log but the macro does not know which one it is"]
			throw e
		}
		if !IsObject(%giver "Start"%)
			return ["NOT SEEN", "No " FullTest.Name(giver) " quest in the log"]
		tasks := StrReplace(StrReplace(MainGui[giver "QuestProgress"].Text, "`r"), "`n", "; ")
		if (%giver "Start"%[1] = 1) || (Trim(tasks, "; ") = "") || InStr(tasks, ": Unknown") ; Brown Bear leaves it empty if no task was read
			return ["FAIL", "The quest is in the log but not all of it could be read: " tasks]
		return ["OK", tasks]
	}

	; nm_HoneyQuest also goes to the giver and talks to it, so here only the title is searched
	static ReadHoney() {
		nm_setShiftLock(0)
		nm_OpenMenu("questlog")
		if !FullTest.MenuIsOpen("questlog")
			return ["FAIL", "The quest log did not open"]
		last := 0
		Loop 70 {
			if (nm_imgSearch("honeyhunt.png", 50, "quest")[1] = 0) {
				if last
					Gdip_DisposeImage(last)
				return ["OK", "Honey Hunt is in the log"]
			}
			ActivateRoblox()
			GetRobloxClientPos()
			MouseMove windowX+30, windowY+offsetY+200, 5
			if !last
				Loop 50 { ; first go all the way up
					SendInput "{WheelUp}"
					Sleep 50
				}
			else
				SendInput "{WheelDown}"
			Sleep 500
			now := Gdip_BitmapFromScreen(windowX+30 "|" windowY+offsetY+180 "|30|400"), same := 0
			if last
				same := (Gdip_ImageSearch(now, last, , , , , , 50) = 1), Gdip_DisposeImage(last)
			last := now
			if same ; end of the quest log
				break
		}
		Gdip_DisposeImage(last)
		return ["NOT SEEN", "No Honey Bee quest in the log"]
	}

	; like nm_gotoQuestgiver, but only looks at the E button and does not press it
	static Giver(giver) {
		global HiveConfirmed
		Loop 2 {
			try_n := A_Index
			nm_Reset(0, 2000, 0, 1)
			HiveConfirmed := 0
			nm_setStatus("Traveling", "Questgiver: " giver)
			if (why := FullTest.Walk("gtq", giver, (try_n = 2) ? FullTest.Name(giver) " way" : ""))
				continue
			Loop 2 {
				Sleep 500
				if (nm_imgSearch("e_button.png", 30, "high")[1] = 0)
					return ["OK", "The E button is there" (try_n > 1 ? ", but only on the second try" : "")]
			}
			why := "No E button at the end of the path"
		}
		return ["FAIL", why ", 2 tries. The pictures called `"" FullTest.Name(giver) " way`" are the second try"]
	}

	; ---- fields
	static Field(field) {
		result := FullTest.FieldOnce(field)
		if (result[1] != "FAIL")
			return result
		pic := FullTest.Picture(field " first try FAIL", "png")
		again := FullTest.FieldOnce(field, 1)
		return [again[1], (again[1] = "FAIL" ? "2 tries. " : "Only on the second try. ") "First: " result[2] "  [" pic "]  Second: " again[2] "  The pictures called `"" field " way`" are the second try"]
	}
	static FieldOnce(field, photos := 0) {
		global HiveConfirmed
		nm_Reset(0, 2000, 0)
		HiveConfirmed := 0
		nm_setStatus("Traveling", field)
		if (why := FullTest.Walk("gtf", field, photos ? field " way going" : ""))
			return ["FAIL", "Going: " why]
		Sleep 500
		pic := FullTest.Picture(field)
		nm_setStatus("Traveling", "Hive")
		if (why := FullTest.Walk("wf", field, photos ? field " way back" : ""))
			return ["FAIL", "Coming back: " why "  [" pic "]"]
		if !nm_SearchHive() ; the same search the macro uses
			return ["FAIL", "Did not find the hive when coming back  [" pic "]"]
		HiveConfirmed := 1
		return ["OK", "Came back to the hive. Check that this picture is the field: [" pic "]"]
	}

	; ---- planters
	static PlanterName(planter) => planter (planter = "Planter Of Plenty" ? "" : " Planter")

	; the same search the macro does before planting. It does not click the planter
	static Planter(planter) {
		nm_OpenMenu("itemmenu")
		if !FullTest.MenuIsOpen("itemmenu")
			return ["FAIL", "The item menu did not open"]
		return nm_InventorySearch(StrReplace(FullTest.PlanterName(planter), " "), "up", 4) ? ["OK", "Found. Check it in the picture"]
			: ["NOT SEEN", "Not found. That is normal if you do not have it, or if it is placed. If it is in your bag, tell it: it is a fail"]
	}

	; the path to the place where the planter goes. If the macro has a planter there, it also looks for it, without pressing E
	static Spot(field) {
		global HiveConfirmed
		nm_Reset(0, 2000, 0)
		HiveConfirmed := 0
		nm_setStatus("Traveling", "Planter spot: " field)
		if (why := FullTest.Walk("gtp", field))
			return ["FAIL", why]
		planter := ""
		Loop 3
			if (PlanterField%A_Index% = field) && (PlanterName%A_Index% != "None")
				planter := PlanterName%A_Index%
		Loop 5 {
			if (e := (nm_imgSearch("e_button.png", 10)[1] = 0))
				break
			Sleep 200
		}
		if (planter = "")
			return ["OK", "The path finished" (e ? ", and there is an E button" : "") ". Check that the picture is the place for the planter"]
		if !e
			return ["FAIL", "The macro has a " planter " here, but its E button was not seen"]
		return ["OK", "The E button of the " planter " is there. Growth bar: " ((grown := nm_PlanterDetection()) ? Round(grown * 100) "%, compare it with the picture" : "not read from here")]
	}

	; does one path. Returns: "" = it finished; text = what went wrong
	; photos: name for the pictures to take every 1.5 seconds on the way, "" = none
	static Walk(kind, name, photos := "") {
		nm_setShiftLock(0)
		nm_createPath(paths[kind][StrReplace(name, " ")])
		if !KeyWait("F14", "D T5 L")
			why := "The path did not start"
		else {
			; the path runs in its own script, so taking pictures does not change it
			Loop (photos = "") ? 1 : 80
				if (ended := KeyWait("F14", (photos = "") ? "T120 L" : "T1.5 L"))
					break
				else if (photos != "")
					FullTest.Picture(photos)
			why := ended ? "" : "The path took more than 2 minutes"
			if (photos != "")
				FullTest.Picture(photos " end")
		}
		nm_endWalk()
		return why
	}

	static Finish() {
		try nm_OpenMenu()
		t := FullTest.total, text := t["OK"] " OK, " t["FAIL"] " FAIL, " t["NOT SEEN"] " NOT SEEN"
		FullTest.Write("`r`nFinished " FormatTime(, "yyyy-MM-dd HH:mm:ss") "`r`n" text "`r`n")
		nm_setStatus("Full Test", "Finished: " text)
		if (MsgBox("Full Test finished: " text (FullTest.bad ? "`n`nFailed:" FullTest.bad : "") "`n`nOpen the folder with the report and the pictures?", "Full Test", 0x40044) = "Yes")
			try Run('explorer.exe "' FullTest.dir '"')
		stop() ; reloads the macro with the normal settings
	}
}
