; AI Gather installation: says what is installed, and opens "AI Gather\1 SETUP.bat" to install or repair it.
; Nothing is installed until the user presses Install or Repair in the window (OpenDlg "aisetup" in nueva_ui.ahk)
class AISetup {
	static pid := 0, end := "", list := 0, at := 0, exe := "" ; end = "bad" if the last one did not finish, exe = the Python that was found

	; [[name, 1 = installed, text]...]. Looked up again after a second
	static Rows() {
		if AISetup.list && (A_TickCount - AISetup.at < 1000)
			return AISetup.list
		d := AI.Dir(), v := d "\.venv", site := v "\Lib\site-packages\", r := []
		alive := (d != "") && AISetup.Alive(v)
		py := (d != "") ? AISetup.Python(v) : ""
		r.Push(["python", py != "", (py != "") ? "Installed (" py ")" : "Missing"])
		try want := FileRead(d "\requirements.txt", "UTF-8")
		catch
			want := ""
		for p in [["onnxruntime-directml", "onnxruntime\capi\onnxruntime_pybind11_state.pyd"], ["opencv-python", "cv2\cv2.pyd"], ["mss", "mss\__init__.py"], ["numpy", "numpy\__init__.py"]] {
			ver := ""
			if (d != "")
				Loop Files site StrReplace(p[1], "-", "_") "-*.dist-info", "D"
					ver := RegExReplace(A_LoopFileName, "i)^.*?-([^-]+)\.dist-info$", "$1")
			must := RegExMatch(want, "im)^" p[1] "==(\S+)", &n) ? n[1] : ver
			ok := (ver != "") && (ver = must) && alive && FileExist(site p[2])
			r.Push([p[1], ok ? 1 : 0, ok ? "Installed (" ver ")" : (ver != "") ? "Needs repair" : "Missing"])
		}
		ok := (d != "")
		for m in ["Fast", "Precise"]
			ok := ok && AISetup.Big(d "\models\modes\" m ".onnx")
		r.Push(["models", ok ? 1 : 0, ok ? "Included" : "Missing"])
		ok := (d != "") && FileExist(v "\ready.txt") ? 1 : 0 ; written by "1 SETUP.bat" after it tries the AI
		r.Push(["check", ok, ok ? "Passed" : "Not done"])
		return (AISetup.at := A_TickCount, AISetup.list := r)
	}
	static Big(f) {
		try return FileGetSize(f) > 1000000
		return 0
	}
	; the Python the installation was made with is still there
	static Alive(v) => FileExist(v "\Scripts\pythonw.exe") && (AISetup.Home(v, &n) != "") ? 1 : 0
	static Home(v, &ver) {
		ver := ""
		try t := FileRead(v "\pyvenv.cfg", "UTF-8")
		catch
			return ""
		if !RegExMatch(t, "im)^home\s*=\s*(.+?)\s*$", &h) || !FileExist(h[1] "\python.exe")
			return ""
		ver := RegExMatch(t, "im)^version\s*=\s*([\d.]+)", &n) ? n[1] : "3"
		return h[1]
	}
	; the version of Python that can be used, or "". The same ones that "1 SETUP.bat" accepts
	static Python(v) {
		if ((h := AISetup.Home(v, &ver)) != "")
			return (AISetup.exe := h "\python.exe", ver)
		AISetup.exe := found := "", app := EnvGet("LOCALAPPDATA"), old := A_RegView
		SetRegView 64
		for n in ["3.12", "3.13", "3.11"] {
			for root in ["HKCU", "HKLM"]
				if (found = "") && (exe := RegRead(root "\Software\Python\PythonCore\" n "\InstallPath", "ExecutablePath", "")) && FileExist(exe)
					found := RegRead(root "\Software\Python\PythonCore\" n, "Version", n), AISetup.exe := exe
			for d in [app "\Programs\Python\Python" StrReplace(n, "."), app "\Microsoft\WindowsApps\PythonSoftwareFoundation.Python." n "_qbz5n2kfra8p0"]
				if (found = "") && FileExist(d "\python.exe")
					found := n, AISetup.exe := d "\python.exe"
		}
		SetRegView old
		return found
	}
	static Ready() {
		for r in AISetup.Rows()
			if !r[2]
				return 0
		return 1
	}
	; the title is for an installation that was open before the macro was reloaded
	static Busy() => (AISetup.pid && ProcessExist(AISetup.pid)) || WinExist("AI Gather - setup ahk_class ConsoleWindowClass") || WinExist("AI Gather - setup ahk_exe WindowsTerminal.exe") ? 1 : 0

	static AskRepair() {
		text := "This closes the AI, deletes only the folder AI Gather\.venv and installs everything again. It downloads about 100 MB.`n`nYour settings and the AI models are not touched."
		NUI.Form({title: "Repair AI Gather", text: text, warn: 0, buttons: [["Repair", "Repair"], ["Cancel", "Cancel"]], checks: [], links: [], wait: 0
			, done: (key, on) => (key = "Repair") && AISetup.Begin(1), classic: () => (MsgBox(text, "Repair AI Gather", 0x40021) = "OK") && AISetup.Begin(1)})
	}
	static Begin(repair := 0) {
		if NUI.Locked()
			return NUI.Say("Press Stop first")
		if AISetup.Busy()
			return
		if ((d := AI.Dir()) = "") || !FileExist(d "\1 SETUP.bat")
			return NUI.Say("The AI Gather folder is not complete. Extract the whole .zip again")
		AISetup.CloseAI(), AISetup.end := "", AISetup.list := 0
		if !FileExist("settings\ai_gather.ini") ; check.py writes here the mode that fits this computer
			FileAppend("[AI]`r`n", "settings\ai_gather.ini", "UTF-8-RAW")
		AISetup.Rows(), EnvSet("AIG_PYTHON", AISetup.exe)
		try {
			Run(A_ComSpec ' /c ""' d '\1 SETUP.bat" macro' (repair ? " repair" : "") '"', d, , &pid)
			AISetup.pid := pid, SetTimer(AISetup.watch, 500)
		} catch
			AISetup.end := "bad"
		NUI.Push()
	}
	static watch := () => AISetup.Watching()
	static Watching() {
		if AISetup.pid && ProcessExist(AISetup.pid)
			return
		SetTimer(AISetup.watch, 0), AISetup.pid := 0, AISetup.list := 0
		if !AISetup.Ready() {
			AISetup.end := "bad"
			return NUI.Say("AI Gather was not installed")
		}
		AISetup.end := "", m := NUI.AI(), m["mode"] := IniRead("settings\ai_gather.ini", "AI", "mode", m["mode"])
		if !AI.Allowed()
			return NUI.Say("Installed. AI Gather needs a 16:9 screen, like 1920x1080")
		NUI.SetAI("on", "1"), NUI.Say("AI Gather is installed and on")
	}
	; its files cannot be deleted while it is open. Looks for our gather.py in the command line, so it is also found while it loads
	static CloseAI() {
		try for p in ComObjGet("winmgmts:").ExecQuery("SELECT ProcessId, CommandLine FROM Win32_Process WHERE Name = 'pythonw.exe'")
			if InStr(p.CommandLine, AI.Dir() "\gather.py")
				ProcessClose(p.ProcessId), ProcessWaitClose(p.ProcessId, 3)
	}
}
