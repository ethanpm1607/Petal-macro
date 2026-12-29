/*
Petal Macro (version de Ethan). GPL-3.0, basado en Natro Macro del Natro Team.
Mini ventana que lee la Supreme Star Amulet que sale en el juego y dice REPLACE o KEEP.
Solo mira: nunca pulsa teclas, ni hace clic, ni mueve el raton. Los rolls los hace el jugador.
La incluye NUI.Child dentro del Auto Jelly de Petal, y usa sus mismas funciones para leer (SSA_... y ocr).
Antes de incluirla, el programa define NUIP (la ventana de Petal) y SSAN (cuantos de los stats elegidos hacen falta).
*/
SSAW_Run() {
	global stopping := false, ocr_language := ""
	list := ""
	try list := ocr("ShowAvailableLanguages")
	catch
		MsgBox("OCR is disabled.") ; avisa en la ventana de Petal y termina
	Loop Parse list, "`n", "`r"
		if (InStr(A_LoopField, "en-") = 1) {
			ocr_language := A_LoopField
			break
		}
	if (ocr_language = "") && ((ocr_language := StrSplit(list "`n", "`n", "`r")[1]) = "")
		MsgBox("No OCR supporting languages")
	SSAW_Window()
	while !stopping && DllCall("IsWindow", "Ptr", NUIP) {
		SSAW_Step()
		Sleep 200
	}
}
SSAW_Window() {
	global SSAWG := Gui("+AlwaysOnTop +ToolWindow +E0x08000000", "Star Amulet"), SSAWB, SSAWR ; E0x08000000: no le quita el foco al juego
	SSAWG.BackColor := "141C33", SSAWG.MarginX := 10, SSAWG.MarginY := 6
	SSAWG.SetFont("s20 w700 cFFFFFF", "Segoe UI"), SSAWB := SSAWG.Add("Text", "w230 h38 Center", "WAITING")
	SSAWG.SetFont("s10 w400"), SSAWR := SSAWG.Add("Text", "w230 h240 -Wrap", "")
	SSAWG.OnEvent("Close", (*) => ExitApp())
	x := 10, y := A_ScreenHeight // 3
	if GetRobloxClientPos() && windowWidth
		x := windowX + 10, y := windowY + windowHeight // 3
	SSAWG.Show("NA x" x " y" y)
	SSAW_Show("WAITING", "Open an amulet in the game.")
}
SSAW_Show(big, rows, color := "FFFFFF") {
	static last := ""
	if (last = big rows)
		return
	last := big rows, SSAWB.SetFont("c" color), SSAWB.Value := big, SSAWR.Value := rows
}
; una mirada a la pantalla. El resultado sale solo cuando dos lecturas seguidas dicen lo mismo
SSAW_Step() {
	static before := "", since := 0, shown := 0, turn := 0, yOffset := 0, failed := 1, retry := 0
	if !(hwnd := GetRobloxHWND()) || !GetRobloxClientPos(hwnd)
		return SSAW_Show("WAITING", "Open Bee Swarm Simulator.")
	if !WinActive("ahk_id " hwnd) ; otra ventana puede tapar el amulet: se queda lo ultimo que leyo
		return
	if failed && (A_TickCount > retry)
		yOffset := GetYOffset(hwnd, &failed), retry := A_TickCount + 5000
	lines := []
	turn := Mod(turn + 1, 3) ; cada lectura encuadra un poco distinto: si Windows se salta un numero en una, lo ve en otra
	try lines := SSA_ReadOcrText(windowX + windowWidth // 2 + 20 - turn * 2, windowY + yOffset + Round(0.4 * windowHeight + 20) - turn * 3, 188 + turn * 3, 160 + turn * 4)
	for i, line in lines ; a veces lee el % como 0/0
		lines[i] := RegExReplace(line, "(\d)\s*[0oO]/[0oO]", "$1%")
	full := SSA_OcrHasFullRoll(lines, false, &segs)
	r := SSAW_Judge(segs)
	if !full && !r.seen && !SSA_ResultVisible(yOffset) {
		before := "", since := shown := 0
		return SSAW_Show("WAITING", "Open an amulet in the game.")
	}
	since := since || A_TickCount
	if full && (!DoublePassiveCheck || r.passives > 1) {
		if (before != r.rows)
			before := r.rows, shown := 0, SSAW_Show("READING", "Wait...")
		else
			since := 0, shown := r, r.ok ? SSAW_Show("REPLACE", r.rows, "6BE585") : SSAW_Show("KEEP", r.rows, "FF9C8A")
		return
	}
	if shown && (r.seen > 2) { ; le falto algo, pero lo que se ve es el mismo amulet: se queda el resultado
		same := true
		for k, v in r.got
			if v && (!shown.got.Has(k) || shown.got[k] != v)
				same := false
		if same {
			since := 0
			return
		}
	}
	shown := 0
	if (A_TickCount - since < 2500)
		SSAW_Show("READING", "Wait...")
	else
		SSAW_Show("CHECK IT", (full ? "I see only one passive." : "I cannot read all of it.") "`nLook at it yourself.`n`n" r.rows, "FABF16")
}
; compara lo leido con lo que se eligio en la ventana
SSAW_Judge(segs) {
	stats := Map(), pass := Map(), rows := "", wanted := 0, good := 0, must := true, side := false, sides := 0
	names := Map("pop", "Pop Star", "scorch", "Scorch Star", "gummy", "Gummy Star", "guiding", "Guiding Star", "saw", "Star Saw", "shower", "Star Shower")
	for e in segs {
		for j in ssaStats
			if !stats.Has(j.key) && SSA_StatLineMatch(j.key, e.tokens)
				stats[j.key] := SSA_ParseStatValue(e.seg, j.key)
		for k in names
			if !pass.Has(k) && SSA_SidePassiveMatch(k, e.tokens)
				pass[k] := 1
	}
	show := (k, v) => (k = "convert") ? "x" Format("{:.2f}", v / 100) : v "%"
	for k, n in names {
		main := (n = mainPassive), pick := DoublePassiveCheck && !main && %StrReplace(n, " ")%Check
		sides += pick, side := side || (pick && pass.Has(k))
		if pass.Has(k)
			rows .= ((main || pick) ? "✓ " : "  ") n "`n"
		else if main
			rows .= "✗ No " n "`n"
	}
	if sides && !side
		rows .= "✗ Not the second passive you want`n"
	for j in ssaStats {
		low := ssaAdvanced ? SSA_ClampStatMin(j.min, %j.min%) : %j.select% ? 1 : 0, has := stats.Has(j.key), yes := low && has && stats[j.key] >= low
		wanted += !!low, good += yes
		if low && !yes && (j.key ~= "^(white|red|blue|convert)$") ; estos no pueden faltar si se eligieron
			must := false
		if has
			rows .= (yes ? "✓ " : low ? "✗ " : "  ") j.text " " show(j.key, stats[j.key]) (low && !yes ? " (min " show(j.key, low) ")" : "") "`n"
		else if low && (j.key ~= "^(white|red|blue|convert)$")
			rows .= "✗ No " j.text "`n"
	}
	got := stats.Clone()
	for k in pass
		got[k] := 1
	need := Min(SSAN, wanted)
	mainKey := ""
	for k, n in names
		if (n = mainPassive)
			mainKey := k
	return {ok: pass.Has(mainKey) && (!sides || side) && (!DoublePassiveCheck || pass.Count > 1) && must && good >= need
		, rows: rows "`n" good " of " wanted " stats (you want " need ")", passives: pass.Count, seen: stats.Count, got: got}
}
