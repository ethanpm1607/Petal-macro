; Modified version of Natro Macro (Natro Team), GPL-3.0.
; Shows nueva-ui\phone.html with the real data of the macro, and gives the macro the orders of its buttons (see Order).
; Only this PC can open it (127.0.0.1), and the devices of the user's Tailscale after the button Phone Page of the Misc tab, or "Show the code" (see PhoneLink). It never reads the bot token, the webhook or the private server link:
; it opens 4 sections of the settings (Gather, Collect, Quests, Planters) and from them takes only the names in CONFIG.
; An order needs the key of settings\web_key.txt. The page of this PC gets it alone. Do not share that file.
#Requires AutoHotkey v2.0
#SingleInstance Force
SetWorkingDir A_ScriptDir "\.."

PORT := 8787
CONFIG := Map("Gather", "^Field(Name|Pattern|PatternSize|UntilMins|UntilPack)[123]$"
	, "Collect", "^(Last\w+|\w+Check|MonsterRespawnTime)$"
	, "Quests", "^(Polar|Honey|Black|Brown|Bucko|Riley)Quest(Check|Progress)$"
	, "Planters", "^Planter(Name|Field|HarvestTime|Nectar|EstPercent)[123]$")
FILES := Map("/", ["phone.html", "text/html"], "/fill.js", ["fill.js", "text/javascript"], "/live.js", ["live.js", "text/javascript"], "/qr.js", ["qr.js", "text/javascript"])
TAILSCALE := A_ProgramFiles "\Tailscale\tailscale.exe"
HOURS := 12 ; how much of the past the page can ask for
; what the buttons can change, and nothing else. TIMERS are the names of Last... and ...Check in the section Collect
TIMERS := "^(Clock|HoneyDis|TreatDis|AntPass|BlueberryDis|StrawberryDis|Honeystorm|CoconutDis|GlueDis|RoyalJellyDis|RoboPass|StickerPrinter|(Normal|Mega|Night|Extreme|Winter)MemoryMatch"
	. "|Bugrun(Ladybugs|RhinoBeetles|Mantis|Scorpions|Spider|Werewolf)|KingBeetle|TunnelBear|Commando|CocoCrab|StumpSnail|Wreath|Stockings|Feast|Gingerbread|SnowMachine|Candles|Samovar|LidArt|GummyBeacon)$"
FIELD := Map("Name", "^(None|Bamboo|Blue Flower|Cactus|Clover|Coconut|Dandelion|Mountain Top|Mushroom|Pepper|Pine Tree|Pineapple|Pumpkin|Rose|Spider|Strawberry|Stump|Sunflower)$"
	, "Pattern", "", "PatternSize", "^(XS|S|M|L|XL)$", "UntilMins", "^[1-9]\d{0,2}$", "UntilPack", "^([1-9]?5|[1-9]0|100)$")
conns := Map()

DirCreate("stats") ; with this folder, the macro saves the stats
if !((KEY := FileExist("settings\web_key.txt") ? Trim(FileRead("settings\web_key.txt"), " `t`r`n") : "") ~= "^[0-9a-f]{32}$") {
	rnd := Buffer(16), KEY := ""
	if DllCall("bcrypt\BCryptGenRandom", "Ptr", 0, "Ptr", rnd, "UInt", 16, "UInt", 2) {
		MsgBox("The page could not make its key.", "Petal web page", 0x10)
		ExitApp
	}
	Loop 16
		KEY .= Format("{:02x}", NumGet(rnd, A_Index - 1, "UChar"))
	DirCreate("settings"), f := FileOpen("settings\web_key.txt", "w"), f.Write(KEY), f.Close()
}
url := "http://127.0.0.1:" PORT "/"
A_IconTip := "Petal web page - " url
A_TrayMenu.Delete()
A_TrayMenu.Add("Open the page", (*) => Run(url))
A_TrayMenu.Add("Close", (*) => ExitApp())
A_TrayMenu.Default := "Open the page"

DllCall("LoadLibrary", "Str", "ws2_32", "Ptr")
DllCall("ws2_32\WSAStartup", "UShort", 0x0202, "Ptr", Buffer(408, 0))
server := DllCall("ws2_32\socket", "Int", 2, "Int", 1, "Int", 6, "Ptr")
addr := Buffer(16, 0)
NumPut("UShort", 2, addr, 0), NumPut("UShort", DllCall("ws2_32\htons", "UShort", PORT, "UShort"), addr, 2), NumPut("UInt", 0x0100007F, addr, 4) ; 127.0.0.1
Loop 10 ; the page that was open before can need a moment to close
	if !(noPort := DllCall("ws2_32\bind", "Ptr", server, "Ptr", addr, "Int", 16))
		break
	else
		Sleep(300)
if (noPort || DllCall("ws2_32\listen", "Ptr", server, "Int", 16)) {
	(A_Args.Length) || MsgBox("The page could not start: another program is using the port " PORT ".", "Petal web page", 0x10)
	ExitApp
}
OnMessage(0x8001, OnSocket, 20)
DllCall("ws2_32\WSAAsyncSelect", "Ptr", server, "Ptr", A_ScriptHwnd, "UInt", 0x8001, "Int", 8)
SetTimer(Sweep, 10000)
(A_Args.Length) || Run(url) ; Petal starts it with "quiet": no browser and no message on top of the game

OnSocket(sock, lParam, *) {
	Critical
	if ((lParam >> 16) & 0xFFFF)
		return Drop(sock)
	switch lParam & 0xFFFF {
		case 8: ; new visitor
			if ((s := DllCall("ws2_32\accept", "Ptr", sock, "Ptr", 0, "Ptr", 0, "Ptr")) = -1)
				return 0
			conns[s] := {in: "", out: 0, pos: 0, t: A_TickCount}
			DllCall("ws2_32\WSAAsyncSelect", "Ptr", s, "Ptr", A_ScriptHwnd, "UInt", 0x8001, "Int", 1 | 2 | 32)
		case 1: ; it sent something
			if !conns.Has(sock)
				return 0
			c := conns[sock], buf := Buffer(8192)
			n := DllCall("ws2_32\recv", "Ptr", sock, "Ptr", buf, "Int", 8192, "Int", 0)
			if (n <= 0)
				return (n = -1 && DllCall("ws2_32\WSAGetLastError") = 10035) ? 0 : Drop(sock)
			if c.out ; already answered
				return 0
			c.in .= StrGet(buf, n, "CP28591")
			if InStr(c.in, "`r`n`r`n") {
				try
					c.out := Answer(c.in)
				catch
					c.out := Reply("500 Error", "text/plain", "Error")
				Push(sock)
			} else if (StrLen(c.in) > 16384)
				Drop(sock)
		case 2: ; there is room to send more
			Push(sock)
		case 32:
			Drop(sock)
	}
	return 0
}
Push(sock) {
	if (!conns.Has(sock) || !(c := conns[sock]).out)
		return
	while (c.pos < c.out.Size) {
		n := DllCall("ws2_32\send", "Ptr", sock, "Ptr", c.out.Ptr + c.pos, "Int", Min(65536, c.out.Size - c.pos), "Int", 0)
		if (n = -1) {
			if (DllCall("ws2_32\WSAGetLastError") != 10035)
				Drop(sock)
			return
		}
		c.pos += n, c.t := A_TickCount
	}
	DllCall("ws2_32\shutdown", "Ptr", sock, "Int", 1) ; everything was sent. The visitor closes it
}
Drop(sock) {
	if conns.Has(sock)
		conns.Delete(sock), DllCall("ws2_32\closesocket", "Ptr", sock)
	return 0
}
Sweep() {
	Critical
	old := []
	for s, c in conns
		if (A_TickCount - c.t > 30000)
			old.Push(s)
	for s in old
		Drop(s)
}

Reply(status, type, body) {
	if !(body is Buffer)
		text := body, body := Buffer(StrPut(text, "UTF-8") - 1), (body.Size) && StrPut(text, body, body.Size, "UTF-8")
	head := "HTTP/1.1 " status "`r`nContent-Type: " type "; charset=utf-8`r`nContent-Length: " body.Size
		. "`r`nCache-Control: no-store`r`nX-Content-Type-Options: nosniff`r`nContent-Security-Policy: frame-ancestors 'none'`r`nReferrer-Policy: no-referrer`r`nConnection: close`r`n`r`n"
	n := StrLen(head), out := Buffer(n + body.Size), StrPut(head, out, n, "CP28591")
	DllCall("RtlMoveMemory", "Ptr", out.Ptr + n, "Ptr", body, "UPtr", body.Size)
	return out
}
Answer(request) {
	; the address has to be this PC or the user's Tailscale, so that no other website can read the page through the browser
	if !RegExMatch(request, "im)^Host:[ \t]*([^\s:]+)(:\d+)?[ \t]*\r?$", &host) || !(host[1] ~= "i)^(127\.0\.0\.1|localhost|[\w-]+(\.[\w-]+)*\.ts\.net)$")
		return Reply("403 Forbidden", "text/plain", "Not allowed")
	if !RegExMatch(request, "^(?:GET|(POST)) (/[^ ?]*)(?:\?([^ ]*))? HTTP/1", &r)
		return Reply("405 Method Not Allowed", "text/plain", "Not allowed")
	m := [r[2], r[3]], head := SubStr(request, 1, InStr(request, "`r`n`r`n") + 1)
	if (m[1] = "/key" || m[1] = "/link") { ; only the page of this PC: not a phone, and not another website (the browser does not let it send X-Natro)
		if ((m[1] = "/key" ? r[1] : !r[1]) || !(host[1] ~= "i)^(127\.0\.0\.1|localhost)$") || !(head ~= "im)^X-Natro: 1\r?$") || (head ~= "im)^(X-Forwarded-|Forwarded|Tailscale-)"))
			return Reply("403 Forbidden", "text/plain", "Not allowed")
		if (m[1] = "/key")
			return Reply("200 OK", "text/plain", KEY)
	}
	if ((m[1] = "/order") || (m[1] = "/shot") || (m[1] = "/link")) {
		if (RegExMatch(head, "im)^Origin:[ \t]*https?://([^\s:/]+)(:\d+)?[ \t]*\r?$", &from) ? (from[1] != host[1]) : (head ~= "im)^Origin:"))
			return Reply("403 Forbidden", "text/plain", "Not allowed")
		if (!RegExMatch(head, "im)^X-Key:[ \t]*([0-9a-f]{32})[ \t]*\r?$", &k) || !(k[1] == KEY))
			return Reply("403 Forbidden", "text/plain", "This device cannot control the macro.")
		if (m[1] = "/shot")
			return Shot()
		if !r[1]
			return Reply("405 Method Not Allowed", "text/plain", "Not allowed")
		try
			return Reply("200 OK", "text/plain", (m[1] = "/link") ? PhoneLink() : Order(m[2]))
		catch Refused as e
			return Reply("409 Conflict", "text/plain", e.Message)
	}
	if r[1]
		return Reply("405 Method Not Allowed", "text/plain", "Not allowed")
	if (m[1] = "/data")
		return Reply("200 OK", "application/json", Data(RegExMatch(m[2], "^since=(\d{4}-\d\d-\d\d)T(\d\d:\d\d:\d\d)$", &s) ? s[1] " " s[2] : ""))
	if FILES.Has(m[1])
		return Reply("200 OK", FILES[m[1]][2], FileRead("nueva-ui\" FILES[m[1]][1], "RAW"))
	return Reply("404 Not Found", "text/plain", "Not found")
}

; ---- the phone. "tailscale serve" shows this page only to the devices of the user's own Tailscale, never to the internet (that is "funnel", not used)
; http is enough: Tailscale encrypts everything between the devices, and this way the name of the PC does not go to the public list of certificates
PhoneLink() {
	static busy := 0
	if busy
		throw Refused("Wait a moment.")
	if !FileExist(TAILSCALE)
		throw Refused("Tailscale is not installed on this PC.")
	busy := 1
	try {
		text := AskTailscale("status --json --peers=false")
		if !RegExMatch(text, '"BackendState":\s*"(\w+)"', &state)
			throw Refused("Tailscale does not answer. Open it on the PC and try again.")
		if (state[1] != "Running")
			throw Refused((state[1] = "Stopped") ? "Tailscale is off on this PC. Turn it on and try again." : "Tailscale is not ready on this PC. Open it, sign in and try again.")
		if !RegExMatch(text, 's)"Self":\s*\{.*?"DNSName":\s*"([\w-]+(?:\.[\w-]+)*\.ts\.net)\.?"', &name)
			throw Refused("This PC has no name in Tailscale. Turn on MagicDNS in the Tailscale website, in DNS.")
		text := AskTailscale("serve --bg --http=80 http://127.0.0.1:" PORT, &code)
		if RegExMatch(text, "https://login\.tailscale\.com/[\w./?=&-]+", &site) { ; the first time, Tailscale can ask the user to allow it
			Run(site[0])
			throw Refused("Tailscale needs your OK to show the page to your devices. Accept it in the page that opened, and try again.")
		}
		if (code != 0)
			throw Refused("Tailscale could not show the page. Update Tailscale and try again.")
		return "http://" name[1] "/#k=" KEY
	} finally
		busy := 0
}
AskTailscale(args, &code := "") { ; runs it hidden and gives what it wrote. 10 seconds at most: it can stay waiting for the user
	path := A_Temp "\natro_web_tailscale.txt", code := "", text := ""
	try FileDelete(path)
	Run(A_ComSpec ' /d /s /c ""' TAILSCALE '" ' args ' > "' path '" 2>&1"', , "Hide", &pid)
	h := DllCall("OpenProcess", "UInt", 0x101000, "Int", 0, "UInt", pid, "Ptr")
	if ProcessWaitClose(pid, 10)
		RunWait(A_WinDir '\System32\taskkill.exe /t /f /pid ' pid, , "Hide")
	else if (h && DllCall("GetExitCodeProcess", "Ptr", h, "UInt*", &n := 0))
		code := n
	(h) && DllCall("CloseHandle", "Ptr", h)
	try text := FileRead(path, "UTF-8")
	try FileDelete(path)
	return text
}

; ---- orders. They do the same as the commands of Discord (Status.ahk). It returns what the page says
class Refused extends Error {
}
Order(query) {
	static lastPause := -10000
	p := Map("do", "", "n", "", "k", "", "v", "")
	Loop Parse query, "&"
		if ((i := InStr(A_LoopField, "=")) && p.Has(k := SubStr(A_LoopField, 1, i - 1)))
			p[k] := Decode(SubStr(A_LoopField, i + 1))
	n := p["n"], v := p["v"]
	if (n p["k"] v ~= "[\x00-\x1F]")
		throw Refused("That value is not allowed.")
	if !(macro := Script("natro_macro"))
		throw Refused("Petal is closed on the PC.")
	on := Script("background"), paused := on && (LastEvent() ~= "^Paused:")
	if ((p["do"] ~= "^(pause|resume|stop|rejoin)$") && !on)
		throw Refused("The macro is not running.")
	switch p["do"], 1 {
		case "start":
			if on
				throw Refused("The macro is already running.")
			PostMessage 0x5550, 1, 0, , macro
			return "Starting the macro"
		case "pause", "resume": ; the macro has one order for both: a second one would undo the first
			if (A_TickCount - lastPause < 3000)
				throw Refused("Wait a moment.")
			if (paused = (p["do"] = "pause"))
				throw Refused(paused ? "The macro is already paused." : "The macro is not paused.")
			lastPause := A_TickCount
			PostMessage 0x5550, 2, 0, , macro
			return paused ? "Resuming the macro" : "Pausing the macro"
		case "stop":
			PostMessage 0x5550, 3, 0, , macro
			return "Stopping the macro"
		case "rejoin":
			if paused
				throw Refused("The macro is paused. Resume it first.")
			PostMessage 0x5557, 0, 0, , macro
			return "Rejoining the game"
		case "harvest", "more":
			if !(n ~= "^[123]$")
				throw Refused("Unknown planter.")
			name := IniRead("settings\nm_config.ini", "Planters", "PlanterName" n, "None"), t := IniRead("settings\nm_config.ini", "Planters", "PlanterHarvestTime" n, 0)
			if (name = "" || name = "None")
				throw Refused("There is no planter in slot " n ".")
			if (p["do"] = "harvest") {
				SetInt("PlanterHarvestNow" n, 1, "Planters"), SetInt("PlanterHarvestTime" n, Unix() - 1, "Planters")
				return "Planter " n " is next"
			}
			if (!IsInteger(t) || t > 2100000000)
				throw Refused("The time of this planter is not known.")
			SetInt("PlanterHarvestTime" n, Max(Unix(), t) + 1800, "Planters")
			return "30 minutes added to planter " n
		case "go", "skip":
			if !(v ~= TIMERS)
				throw Refused("Unknown timer.")
			SetInt("Last" v, (p["do"] = "go") ? 1 : Unix(), "Collect")
			return (p["do"] = "go") ? "It will do it as soon as it can" : "Skipped. It waits the full time again"
		case "timer", "quest":
			if (!(n ~= "^[01]$") || !(v ~= ((p["do"] = "timer") ? TIMERS : "^(Polar|Honey|Black|Brown|Bucko|Riley)$")))
				throw Refused("Unknown switch.")
			(p["do"] = "timer") ? SetInt(v "Check", n, "Collect") : SetInt(v "QuestCheck", n, "Quests")
			return n ? "Turned on" : "Turned off"
		case "field":
			k := p["k"]
			if (!(n ~= "^[123]$") || !FIELD.Has(k))
				throw Refused("Unknown field setting.")
			if (k = "Pattern") {
				for x in Patterns()
					if (x == v)
						k := "Pattern "
				if (k != "Pattern ")
					throw Refused("The macro does not have that pattern.")
				k := "Pattern"
			} else if (!(v ~= FIELD[k]) || (k = "Name" && n = 1 && v = "None"))
				throw Refused("That value is not allowed.")
			if (k ~= "^Until")
				SetInt("Field" k n, v, "Gather")
			else
				SetStr("Field" k n, v, "Gather")
			return "Fields saved"
	}
	throw Refused("Unknown order.")
}
Script(name) { ; only the Petal of this folder, never another one that is open
	DetectHiddenWindows 1
	return WinExist(A_ScriptDir "\" name ".ahk ahk_class AutoHotkey")
}
Unix() => DateDiff(A_NowUTC, "19700101000000", "S")
SetInt(name, value, section) {
	#Include "%A_ScriptDir%\..\lib\enum\EnumInt.ahk"
	Tell(0x5552, arr, name, value, section, value)
}
SetStr(name, value, section) {
	#Include "%A_ScriptDir%\..\lib\enum\EnumStr.ahk"
	Tell(0x5553, arr, name, value, section, 3) ; 3: the macro reads it again from the section Gather
}
Tell(msg, list, name, value, section, lParam) {
	id := 0
	for i, x in list
		if (x = name) {
			id := i
			break
		}
	if !id
		throw Error("No number for " name)
	IniWrite value, "settings\nm_config.ini", section, name
	; it waits for the macro: a new field makes it load the saved settings of that field, and the next order must come after that
	try
		SendMessage(msg, id, lParam, , Script("natro_macro"), , , , 4000)
	catch
		throw Refused("The macro did not answer. Try again.")
	if (b := Script("background"))
		try PostMessage(msg, id, lParam, , b)
}
Decode(s) {
	s := StrReplace(s, "+", " "), buf := Buffer(StrLen(s) + 1, 0), n := 0, i := 1
	while (i <= StrLen(s)) {
		if RegExMatch(SubStr(s, i, 3), "^%([0-9A-Fa-f]{2})$", &h)
			NumPut("UChar", Integer("0x" h[1]), buf, n++), i += 3
		else
			NumPut("UChar", Ord(SubStr(s, i, 1)) & 255, buf, n++), i++
	}
	return StrGet(buf, n, "UTF-8")
}
LastEvent() { ; what the macro wrote last, today or yesterday
	for d in [0, -1]
		if FileExist(path := "stats\" FormatTime(DateAdd(A_Now, d, "Days"), "yyyy-MM-dd") ".events.txt") {
			f := FileOpen(path, "r"), f.Pos := Max(0, f.Length - 2048), buf := Buffer(2048, 0), n := f.RawRead(buf), f.Close()
			if RegExMatch(RTrim(StrGet(buf, n, "UTF-8"), "`r`n"), "\d\d:\d\d:\d\d\t([^\n]*)$", &m)
				return m[1]
		}
	return ""
}
Patterns() { ; only the ones that the user accepted when Petal asked, and that are still in the folder
	list := [], text := ""
	try text := FileRead("settings\imported\patterns.ahk")
	Loop Files "patterns\*.ahk"
		if InStr(text, '("' (name := StrReplace(A_LoopFileName, "." A_LoopFileExt)) '")`r`n')
			list.Push(name)
	return list
}
Shot() { ; a picture of the game. Not if something else is in front: that would show other things of the PC
	if !(game := WinActive("Roblox ahk_exe RobloxPlayerBeta.exe"))
		return Reply("409 Conflict", "text/plain", WinExist("Roblox ahk_exe RobloxPlayerBeta.exe") ? "The game is not in front on the PC." : "The game is closed.")
	WinGetClientPos &x, &y, &w, &h, game
	path := A_Temp "\natro_web_shot.jpg", token := Gdip_Startup(), pic := Gdip_BitmapFromScreen(x "|" y "|" w "|" h), small := Gdip_ResizeBitmap(pic, 1280, Round(1280 * h / w), 7)
	bad := Gdip_SaveBitmapToFile(small, path, 80), Gdip_DisposeImage(pic), Gdip_DisposeImage(small), Gdip_Shutdown(token)
	if bad
		return Reply("500 Error", "text/plain", "The picture failed.")
	data := FileRead(path, "RAW"), FileDelete(path)
	return Reply("200 OK", "image/jpeg", data)
}

Data(since) {
	local now := A_Now, unix := DateDiff(A_NowUTC, "19700101000000", "S")
	oldest := FormatTime(DateAdd(now, -HOURS, "Hours"), "yyyy-MM-dd HH:mm:ss")
	if (StrCompare(since, oldest) < 0)
		since := oldest
	head := csv := events := ""
	for t in [DateAdd(now, -1, "Days"), now] {
		day := FormatTime(t, "yyyy-MM-dd")
		if (StrCompare(day, SubStr(since, 1, 10)) < 0)
			continue
		if FileExist("stats\" day ".csv") {
			f := FileOpen("stats\" day ".csv", "r", "UTF-8-RAW"), head := RTrim(f.ReadLine(), "`r`n"), f.Close()
			csv .= Tail("stats\" day ".csv", since, "")
		}
		if FileExist("stats\" day ".events.txt")
			events .= Tail("stats\" day ".events.txt", since, day " ")
	}
	cfg := ""
	for section, names in CONFIG
		Loop Parse IniRead("settings\nm_config.ini", section, , ""), "`n", "`r"
			if ((p := InStr(A_LoopField, "=")) && (SubStr(A_LoopField, 1, p - 1) ~= names))
				cfg .= (cfg ? "," : "") Str(SubStr(A_LoopField, 1, p - 1)) ":" Str(SubStr(A_LoopField, p + 1))
	isOpen := (name) => Script(name) ? 1 : 0, names := ""
	for x in Patterns()
		names .= (names ? "," : "") Str(x)
	return '{"t":' unix ',"local":' Str(FormatTime(now, "yyyy-MM-dd HH:mm:ss")) ',"since":' Str(since) ',"open":' isOpen("natro_macro") ',"running":' isOpen("background") ',"stats":' isOpen("StatMonitor")
		. ',"patterns":[' names '],"head":' Str(head) ',"csv":' Str(csv) ',"events":' Str(events) ',"cfg":{' cfg '}}'
}
; the lines of the file from this time on. The files are in order of time, so it reads from the end
Tail(path, since, day) {
	f := FileOpen(path, "r"), size := f.Length, back := 65536
	Loop {
		pos := Max(0, size - back), f.Pos := pos, buf := Buffer(size - pos, 0), n := f.RawRead(buf), text := n ? StrGet(buf, n, "UTF-8") : ""
		if pos
			text := SubStr(text, InStr(text, "`n") + 1)
		if (!pos || StrCompare(day SubStr(text, 1, day ? 8 : 19), since) < 0)
			break
		back *= 8
	}
	f.Close(), text := SubStr(text, 1, InStr(text, "`n", , -1)), p := 1 ; without a line that is still being written
	Loop Parse text, "`n" {
		if ((A_LoopField ~= "^\d") && StrCompare(day SubStr(A_LoopField, 1, day ? 8 : 19), since) >= 0)
			break
		p += StrLen(A_LoopField) + 1
	}
	text := SubStr(text, p)
	return day ? RegExReplace(text, "m)^(?=\d\d:\d\d:\d\d\t)", day) : text
}
#Include "%A_ScriptDir%\..\lib\Gdip_All.ahk"
Str(s) {
	s := StrReplace(StrReplace(StrReplace(StrReplace(StrReplace(s, "\", "\\"), '"', '\"'), "`r"), "`n", "\n"), "`t", "\t")
	return '"' RegExReplace(s, "[\x00-\x1F]") '"'
}
