; "Phone page" of the Misc tab: opens web_page.ahk if it is not open, asks it for the link of the phone (it uses Tailscale) and copies it.
; The link has the key of settings\web_key.txt: it is only shown while this window is open, and it is never written in a log
class Phone {
	static st := "", link := "", why := "", r := 0, t := 0, asked := 0, URL := "http://127.0.0.1:8787/"
	static Begin() {
		Phone.Forget(), Phone.st := "busy", Phone.t := A_TickCount
		try Phone.Open()
		catch
			Phone.End("bad", "The page could not start. Look for submacros\AutoHotkey64.exe: an antivirus can delete it.")
	}
	; opens the page if it is not open. Natro does it each time it starts, and CloseScripts does not close the page: the link keeps working after Stop
	static Open() {
		old := A_DetectHiddenWindows
		DetectHiddenWindows 1
		try {
			if !WinExist(A_WorkingDir "\submacros\web_page.ahk ahk_class AutoHotkey")
				Run('"' A_WorkingDir '\submacros\AutoHotkey64.exe" "' A_WorkingDir '\submacros\web_page.ahk" quiet')
		} finally
			DetectHiddenWindows old
	}
	static IsPage(hwnd) {
		try return InStr(WinGetTitle(hwnd), A_WorkingDir "\submacros\web_page.ahk") = 1
		return 0
	}
	; the window asks for it all the time, also with the macro paused. It never waits for the answer
	static Check() {
		if (Phone.st != "busy")
			return
		if !Phone.r {
			if (A_TickCount - Phone.t > 15000)
				return Phone.End("bad", "The page did not start. Close other copies of Petal and try again.")
			if (A_TickCount - Phone.asked < 500)
				return
			Phone.asked := A_TickCount, key := ""
			try key := Trim(FileRead("settings\web_key.txt"), " `t`r`n") ; the page makes it the first time
			if !(key ~= "^[0-9a-f]{32}$")
				return
			try {
				r := ComObject("WinHttp.WinHttpRequest.5.1"), r.SetTimeouts(2000, 2000, 5000, 45000), r.Open("POST", Phone.URL "link", true)
				r.SetRequestHeader("X-Natro", "1"), r.SetRequestHeader("X-Key", key), r.Send(), Phone.r := r
			}
			return
		}
		try {
			if !Phone.r.WaitForResponse(0) {
				if (A_TickCount - Phone.t > 60000)
					Phone.End("bad", "Tailscale did not answer. Try again.")
				return
			}
			code := Phone.r.Status, text := Phone.r.ResponseText
		} catch { ; the page is still opening
			Phone.r := 0
			return
		}
		if (code = 200) && (text ~= "^http://[\w.-]+\.ts\.net/#k=[0-9a-f]{32}$") {
			Phone.link := text, Phone.End("ok"), Phone.Copy()
		} else
			Phone.End("bad", (code = 409) ? text : (code = 403) ? "Another copy of Petal has the page open. Close it and try again." : "It did not work. Try again.")
	}
	static End(st, why := "") => (Phone.st := st, Phone.why := why, Phone.r := 0)
	static Copy() {
		if (Phone.link = "")
			return
		try A_Clipboard := Phone.link, NUI.Note("Link copied. Send it only to yourself")
		catch
			NUI.Note("It was not copied. Press Copy link")
	}
	static Forget() {
		if Phone.r
			try Phone.r.Abort()
		Phone.r := Phone.asked := 0, Phone.st := Phone.link := Phone.why := ""
	}
	static Do(key) {
		switch key {
			case "PhoneCopy":	Phone.Copy()
			case "PhoneTry":	(Phone.st = "bad") && Phone.Begin()
			case "PhoneOpen":	Run(Phone.URL)
		}
	}
}
