/*
Petal Macro (version de Ethan). GPL-3.0, basado en Natro Macro del Natro Team.
Lo incluyen Auto-Hatcher, Auto-Feeder y Auto Jelly cuando se abren desde la ventana nueva (NUI.Child).
Son los programas originales: aqui solo se cambian sus avisos de Windows por preguntas en nuestra ventana.
Antes de incluirlo, el programa define NUIP (la ventana de Petal) y NUIV (el numero que pide el Auto-Feeder).
*/
global NUIA := ""
OnMessage(0x5571, NUI_Answer)
NUI_Answer(w, *) {
	global NUIA := w
}
; avisa a Natro. Si es una pregunta, espera la respuesta
NUI_Tell(kind, ask) {
	global NUIA := ""
	DllCall("PostMessage", "Ptr", NUIP, "UInt", 0x5570, "Ptr", A_ScriptHwnd, "Ptr", kind)
	while (ask && NUIA = "") {
		if !DllCall("IsWindow", "Ptr", NUIP)
			return "Yes" ; Petal se cerro: quedarse con lo que salio, nunca seguir gastando
		Sleep 50
	}
	if (ask && !NUIA)
		try ActivateRoblox()
	return (ask && NUIA) ? "Yes" : "No"
}
; parte del texto original, numero del aviso, y 0 = seguir, 1 = pregunta, 2 = solo avisar (el programa termina solo), 3 = avisar y terminar
MsgBox(text := "", title := "", options := "") {
	static known := [["PROGRAM!!!!!", 0, 0], ["BITTERBERRY AUTO FEEDER", 0, 0], ["After dismissing this message", 0, 0], ["Honey Limit is 0", 0, 0], ["You have entered", 0, 0]
		, ["Found a match!`nDo you want", 10, 1], ["MYTHIC!!!!", 2, 1], ["GIFTED!!!!", 3, 1], ["SUCCESS!!!!`nKeep", 1, 1], ["SUCCESS!!!!", 4, 2]
		, ["out of Bitterberries", 5, 2], ["out of Royal Jellies", 6, 2], ["out of Basic Eggs", 7, 2], ["in-game GUI offset", 8, 3], ["Found a mythic bee", 11, 2], ["Found a gifted bee", 12, 2]
		, ["OCR is disabled", 13, 3], ["No OCR supporting languages", 14, 3], ["Choose Keep/Replace", 15, 2], ["Safety stop", 16, 2], ["Honey limit reached", 17, 2], ["Unable to confirm the SSA menu", 18, 2]
		, ["You must have Bee Swarm", 20, 3], ["select at least one bee", 21, 3], ["up to 5 stats", 22, 3], ["You must enter a number", 23, 3]]
	for k in known
		if InStr(text, k[1], 1) {
			if (k[3] = 0)
				return "Yes"
			answer := NUI_Tell(k[2], k[3] = 1)
			if (k[3] = 3)
				ExitApp
			return answer
		}
	; cualquier otro aviso sale como siempre
	flags := IsInteger(options) ? Integer(options) : RegExMatch(options, "i)\b0x[\da-f]+", &m) ? Integer(m[0]) : 0
	r := DllCall("MessageBoxW", "Ptr", 0, "WStr", text, "WStr", title, "UInt", flags | 0x40000)
	return (r >= 1 && r <= 7) ? ["OK", "Cancel", "Abort", "Retry", "Ignore", "Yes", "No"][r] : "OK"
}
InputBox(prompt := "", title := "", options := "", default := "") => {Value: NUIV, Result: "OK"}
