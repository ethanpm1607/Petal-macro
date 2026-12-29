/* 2>nul & @echo off & cls
title Petal Config
if exist "%~dp0submacros\AutoHotkey32.exe" goto run
echo Put this file in your Petal folder, next to START.bat, and open it again.
pause
exit /b 1
:run
start "" "%~dp0submacros\AutoHotkey32.exe" /script "%~f0" %*
exit /b 0
*/

; ============================================================================
; CONFIG.bat: move settings and patterns from one Natro to another.
; Works the same in normal Natro and in the one with the new window: both use the same files.
; It never shares or receives: token, webhook, private server, Discord IDs, stats,
; or anything about your account and PC (move speed, hive slot, hotkeys).
; ============================================================================
#Requires AutoHotkey v2.0
#SingleInstance Off
#NoTrayIcon
SetWorkingDir A_ScriptDir
DetectHiddenWindows true
SetTitleMatchMode 2

class CFG {
	static Dir := A_ScriptDir
	static Quiet := 0, Log := ""
	static Main := "settings\nm_config.ini", Fields := "settings\field_config.ini", Planters := "settings\manual_planters.ini"
	; Settings and Status are not shared: they belong to the account, the PC and Discord
	static Shared := "i)^(Gather|Collect|Shrine|Blender|Boost|Quests|Planters)$"
	; counters and timers of each Natro, not settings
	static State := "i)^(Last.*|.*Progress|CurrentFieldNum|VBLastKilled|InputSnailHealth|InputChickHealth|SnailTime|ChickTime|ChickLevel|MondoSecs"
		. "|MonsterRespawnTime|ShrineRot|BlenderRot|BlenderCount\d|BlenderTime\d|BlenderEnd|TimerInterval|FieldLastBoosted|FieldLastBoostedBy|FieldNextBoostedBy"
		. "|FieldBoostStacks|AFBdiceUsed|AFBglitterUsed|AutoFieldBoostActive|Planter(Name|Field|HarvestTime|Nectar|EstPercent|Glitter|GlitterC|HarvestFull|ManualCycle|HarvestNow|SS)\d"
		. "|MPlanter(Hold|Smoking)\d|TimerGuiTransparency|TimerX|TimerY|TimersOpen)$"
	static Private := "i)^(BotToken|Webhook|NightAnnouncementWebhook|PrivServer|FallbackServer\d)$"
	static Std := "|Auryn|CornerXSnake|Diamonds|Fork|Lines|Slimline|Snake|Squares|Stationary|SuperCat|XSnake|e_lol|"
	static Odd := ["DllCall", "ComObj", "Download", "http", "FileDelete", "FileAppend", "FileOpen", "FileRead", "DirDelete", "RegWrite", "Run(", "Run ", "RunWait", "#Include", "BotToken", "Webhook", "Shutdown", "A_Clipboard"]

	static Say(t, icon := "Iconi") => this.Quiet ? (this.Log .= t "`n----`n") : MsgBox(t, "Petal Config", icon " 0x40000")
	static Ask(t, icon := "Icon?") => this.Quiet ? (this.Log .= "QUESTION: " t "`n----`n", 1) : (MsgBox(t, "Petal Config", "YesNo Default2 " icon " 0x40000") = "Yes")

	static Read(path) => (f := FileOpen(path, "r"), t := f.Read(), f.Close(), t)

	; "section|key" -> value
	static Parse(text) {
		m := Map(), m.CaseSense := 0, sec := ""
		Loop Parse text, "`n", "`r" {
			l := Trim(A_LoopField, " `t")
			if RegExMatch(l, "^\[(.+)\]$", &r)
				sec := r[1]
			else if (p := InStr(l, "=")) && !(SubStr(l, 1, 1) = ";")
				m[sec "|" SubStr(l, 1, p - 1)] := SubStr(l, p + 1)
		}
		return m
	}

	static Kind(m) {
		for k in m {
			if k = "Gather|FieldName1"
				return "main"
			if RegExMatch(k, "i)\|MSlot\d+Cycle")
				return "planters"
			if RegExMatch(k, "i)^(Pine Tree|Sunflower|Dandelion|Clover)\|")
				return "fields"
		}
		return ""
	}

	static CanShare(kind, sec, key) => kind != "main" || (sec ~= this.Shared && !(key ~= this.State) && !(key ~= this.Private))

	static Running() => WinExist(this.Dir "\submacros\natro_macro.ahk ahk_class AutoHotkey")
	static Closed() {
		while this.Running() {
			if this.Quiet
				return 0
			if MsgBox("This Petal is open. Close it and click Retry.", "Petal Config", "RetryCancel Icon! 0x40000") != "Retry"
				return 0
		}
		return 1
	}

	static Backup() {
		static done := ""
		if done
			return done
		d := this.Dir "\settings\backup\" FormatTime(, "yyyy-MM-dd HH.mm.ss")
		DirCreate(d)
		for f in [this.Main, this.Fields, this.Planters]
			if FileExist(this.Dir "\" f)
				FileCopy(this.Dir "\" f, d "\", 1)
		return done := d
	}

	; only changes keys that already exist in the file of this Natro
	static Merge(rel, kind, src) {
		path := this.Dir "\" rel, n := 0, sec := "", out := ""
		f := FileOpen(path, "r"), text := f.Read(), enc := f.Encoding, f.Close()
		lines := StrSplit(text, "`n", "`r")
		for i, l in lines {
			if RegExMatch(l, "^\s*\[(.+)\]\s*$", &r)
				sec := r[1]
			else if (p := InStr(l, "=")) {
				k := SubStr(l, 1, p - 1)
				if src.Has(sec "|" k) && this.CanShare(kind, sec, k) {
					v := src[sec "|" k]
					if StrLen(v) < 200 && v !== SubStr(l, p + 1)
						l := k "=" v, n++
				}
			}
			out .= (i > 1 ? "`r`n" : "") l
		}
		if n {
			this.Backup()
			f := FileOpen(path, "w", enc), f.Write(out), f.Close()
		}
		return n
	}

	; ---------- import ----------
	static Import(items) {
		if !this.Closed()
			return
		files := [], res := "", newPat := 0, missing := ""
		for it in items {
			if !(a := FileExist(it))
				continue
			if !InStr(a, "D") {
				files.Push(it)
				continue
			}
			it := RTrim(it, "\")
			if FileExist(it "\settings\nm_config.ini") { ; a whole Petal folder
				for f in [this.Main, this.Fields, this.Planters]
					if FileExist(it "\" f)
						files.Push(it "\" f)
				Loop Files it "\patterns\*.ahk"
					if !InStr(this.Std, "|" SubStr(A_LoopFileName, 1, -4) "|")
						files.Push(A_LoopFileFullPath)
			} else
				Loop Files it "\*.*"
					if A_LoopFileExt ~= "i)^(ini|ahk)$"
						files.Push(A_LoopFileFullPath)
		}
		for f in files {
			SplitPath f, &name, , &ext, &stem
			switch StrLower(ext) {
				case "ahk":
					r := this.AddScript(f, name, stem)
					newPat += (r = 1)
					res .= name ": " (r = 1 ? "installed" : r = 2 ? "you already have it" : r = 3 ? "path replaced" : r = -1 ? "made for an old Natro, it does not work in this one (ask for the new version)" : "not installed") "`n"
				case "ini":
					m := this.Parse(this.Read(f)), kind := this.Kind(m)
					if !kind {
						res .= name ": not a Petal config`n"
						continue
					}
					rel := kind = "main" ? this.Main : kind = "fields" ? this.Fields : this.Planters
					if !FileExist(this.Dir "\" rel) {
						res .= name ": open this Petal once and try again`n"
						continue
					}
					n := this.Merge(rel, kind, m)
					res .= (kind = "main" ? "Settings" : kind = "fields" ? "Field defaults" : "Manual planters") ": " n (n = 1 ? " change" : " changes") "`n"
					if kind = "main" {
						for k, v in m
							if v != "" && StrSplit(k, "|")[2] ~= this.Private {
								res .= "Careful: that file had its owner's bot token or private server. They were not used, but tell them not to share it like that.`n"
								break
							}
					}
				case "zip", "rar", "7z": res .= name ": unzip it first and drag the folder`n"
				default: res .= name ": not a config or a pattern`n"
			}
		}
		if FileExist(this.Dir "\" this.Main) {
			mine := this.Parse(this.Read(this.Dir "\" this.Main))
			Loop 3
				if (p := mine.Get("Gather|FieldPattern" A_Index, "")) && !FileExist(this.Dir "\patterns\" p ".ahk") && !InStr(missing, p)
					missing .= (missing ? ", " : "") p
		}
		this.Say((res || "There was nothing to import.`n")
			. (missing ? "`nMissing pattern: " missing ". Ask for its .ahk and drag it here.`n" : "")
			. (newPat ? "`nNatro will ask if you trust the new pattern when it opens. Only accept it if you trust who sent it.`n" : "")
			. "`nYour token, private server, move speed, hive slot and hotkeys were not changed.")
	}

	static AddScript(f, name, stem) {
		code := this.Read(f), odd := ""
		if code ~= "im)^\s*(patterns|paths)\["
			return -1
		for w in this.Odd
			if InStr(code, w)
				odd .= (odd ? ", " : "") Trim(w, " (")
		isPath := name ~= "i)^(gtb|gtc|gtf|gtp|gtq|wf)-", dest := this.Dir "\" (isPath ? "paths" : "patterns") "\" name
		old := FileExist(dest) ? this.Read(dest) : ""
		if old == code
			return 2
		if odd || !InStr(code, "Walk")
			if !this.Ask(name (odd ? " uses things a normal pattern does not need: " odd "." : " does not look like a Petal pattern.") "`n`nIt could be dangerous. Install it anyway?", "Icon!")
				return 0
		if isPath && !this.Ask(name " replaces a Natro path.`n`nAn .ahk can run anything on your PC, and Petal does not warn you about paths. Do you trust who sent it?", "Icon!")
			return 0
		if old && !isPath && !this.Ask("You already have a different pattern called " stem ". Replace it? Yours is kept in the backup.")
			return 0
		if old
			FileCopy(dest, this.Backup() "\", 1)
		FileCopy(f, dest, 1)
		return isPath ? 3 : 1
	}

	; ---------- share ----------
	static Export(dest := "") {
		if !FileExist(this.Dir "\" this.Main)
			return this.Say("Open Petal once so it creates its settings.")
		dest := dest || this.Dir "\Config to share " FormatTime(, "yyyy-MM-dd HH.mm.ss")
		DirCreate(dest)
		pats := Map(), pats.CaseSense := 0
		for row in [[this.Main, "main", "config.ini"], [this.Fields, "fields", "fields.ini"], [this.Planters, "planters", "planters.ini"]] {
			if !FileExist(this.Dir "\" row[1])
				continue
			sec := "", head := "", out := "; Petal config to share. Use it with CONFIG.bat, do not copy it over nm_config.ini.`r`n"
			Loop Parse this.Read(this.Dir "\" row[1]), "`n", "`r" {
				l := A_LoopField
				if RegExMatch(l, "^\s*\[(.+)\]\s*$", &r)
					sec := r[1], head := "[" sec "]`r`n"
				else if (p := InStr(l, "=")) && this.CanShare(row[2], sec, k := SubStr(l, 1, p - 1)) {
					out .= head l "`r`n", head := ""
					if k ~= "i)^(FieldPattern\d|Pattern)$"
						pats[SubStr(l, p + 1)] := 1
				}
			}
			f := FileOpen(dest "\" row[3], "w", "UTF-8-RAW"), f.Write(out), f.Close()
		}
		list := ""
		for p in pats
			if p && !InStr(this.Std, "|" p "|") && FileExist(this.Dir "\patterns\" p ".ahk")
				FileCopy(this.Dir "\patterns\" p ".ahk", dest "\", 1), list .= (list ? ", " : "") p
		FileCopy(A_ScriptFullPath, dest "\CONFIG.bat", 1)
		f := FileOpen(dest "\README.txt", "w", "UTF-8")
		f.Write("How to use this config in your Petal (normal or modified)`r`n`r`n1. Close Petal.`r`n2. Copy CONFIG.bat to your Petal folder, next to START.bat.`r`n3. Drag this whole folder onto that CONFIG.bat.`r`n4. Open Petal.`r`n`r`nChanges: fields, patterns, collect, boost, quests and planters.`r`nDoes not change: your token, private server, Discord, move speed, hive slot or hotkeys.`r`nYour previous settings are kept in settings\backup.`r`n"), f.Close()
		this.Say("Folder ready to share:`n" dest "`n`n" (list ? "Patterns included: " list ".`n" : "") "It does not include your token, private server or anything from Discord.`n`nZip it and send it. Never send your nm_config.ini: that one has your token.")
		if !this.Quiet
			Run('explorer.exe "' dest '"')
	}

	; ---------- bring everything from my normal Natro (same PC, same account) ----------
	static Mine() => (d := this.Dir "\..\Natro", FileExist(d "\" this.Main) && !FileExist(d "\submacros\nueva_ui.ahk") && FileExist(this.Dir "\submacros\nueva_ui.ahk") ? d : "")
	static Bring() {
		if !(o := this.Mine()) || !this.Closed()
			return
		if !FileExist(this.Dir "\START.bat")
			return this.Say("Not needed yet: open OPEN.bat, it brings everything the first time.")
		if !this.Ask("Bring all the settings of your normal Natro here, Discord included? The ones in this copy are kept in the backup.")
			return
		b := this.Backup()
		for f in [this.Main, this.Fields, this.Planters]
			if FileExist(o "\" f)
				FileCopy(o "\" f, this.Dir "\" f, 1)
		for d in ["settings\imported", "patterns", "paths"]
			if DirExist(o "\" d)
				DirCopy(o "\" d, this.Dir "\" d, 1)
		this.Say("Done. This copy now has the same settings as your normal Natro.`nThe previous ones are in settings\backup.`n`nDo not open both Natros at once.")
	}

	static Window() {
		g := Gui("+AlwaysOnTop", "Petal Config"), g.BackColor := "1B2A3A", g.MarginX := 18, g.MarginY := 16
		g.SetFont("s13 bold cFABF16", "Segoe UI"), g.Add("Text", "w360", "Drop here what you were sent")
		g.SetFont("s10 norm cE8EEF4"), g.Add("Text", "w360 y+4", "A folder, an .ini or an .ahk pattern. Your token, private server and move speed stay the same.")
		g.SetFont("s10")
		g.Add("Button", "w360 h34 y+14", "Choose a file...").OnEvent("Click", (*) => (g.Opt("+OwnDialogs"), (s := FileSelect("M3", , "Config or pattern", "Config or pattern (*.ini; *.ahk)")).Length ? this.Import(s) : 0))
		g.Add("Button", "w360 h34 y+8", "Make a folder to share my config").OnEvent("Click", (*) => this.Export())
		if this.Mine()
			g.Add("Button", "w360 h34 y+8", "Bring everything from my normal Natro").OnEvent("Click", (*) => this.Bring())
		g.OnEvent("DropFiles", (o, c, files, *) => this.Import(files))
		g.OnEvent("Close", (*) => ExitApp())
		g.Show()
		this.Gui := g
	}
}

args := A_Args.Clone()
if args.Length && args[1] = "/test" { ; only for testing without windows: /test log.txt action ...
	CFG.Quiet := 1, logFile := args[2], act := args[3], args.RemoveAt(1, 3)
	act = "export" ? CFG.Export(args[1]) : act = "bring" ? CFG.Bring() : CFG.Import(args)
	f := FileOpen(logFile, "w", "UTF-8-RAW"), f.Write(CFG.Log), f.Close()
	ExitApp
}
if args.Length {
	CFG.Import(args)
	ExitApp
}
CFG.Window()
