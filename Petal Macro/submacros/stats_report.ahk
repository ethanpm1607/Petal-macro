; Puts the last 7 days of the folder "stats" inside nueva-ui\stats.html and opens the result (stats\report.html).
; The data is written by StatMonitor.ahk (SaveStats) and natro_macro.ahk (nm_setStatus). Nothing is sent.
#Requires AutoHotkey v2.0
#SingleInstance Force
#NoTrayIcon
SetWorkingDir A_ScriptDir "\.."

days := []
Loop Files "stats\????-??-??.csv"
	days.Push(SubStr(A_LoopFileName, 1, 10))
if !days.Length {
	MsgBox("There is no data yet.`n`nStart the macro and wait some minutes. The folder `"stats`" has to exist.", "Stats report", 0x40)
	ExitApp
}
data := ""
for i, day in days ; the files come sorted by name
	if (i > days.Length - 7)
		for ext in [".csv", ".events.txt"]
			if FileExist("stats\" day ext)
				data .= '<script type="text/plain" data-day="' day '" data-kind="' ext '">' StrReplace(FileRead("stats\" day ext, "UTF-8"), "<", "‹") "</script>`n"
try {
	page := StrReplace(FileRead("nueva-ui\stats.html", "UTF-8"), "<!--DATA-->", data)
	out := FileOpen("stats\report.html", "w", "UTF-8-RAW"), out.Write(page), out.Close()
	(A_Args.Length) || Run('"' A_WorkingDir '\stats\report.html"')
} catch as e
	MsgBox("The report could not be made: " e.Message, "Stats report", 0x10)
