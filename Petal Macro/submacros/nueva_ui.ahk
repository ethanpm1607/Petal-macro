/*
Ventana nueva para Petal Macro (version de Ethan).
Copyright (C) Natro Team (https://github.com/NatroTeam) por Natro Macro; este archivo tambien es GPL-3.0.

Solo es otra cara de la ventana de siempre: cada cambio se aplica al control original
y llama a la misma funcion de Petal que ese control. Si algo falla al abrir, queda la ventana clasica.
Usa WebView2.ahk de thqby (licencia MIT, lib\WebView2).
*/
#Include "..\lib\WebView2\WebView2.ahk"

class NUI {
	static ini := "settings\new_ui.ini", page := "nueva-ui\index.html", icon := "nueva-ui\bee.ico"
	static win := 0, ctl := 0, core := 0, live := 0, last := "", queue := [], onTop := 0, ack := 0, tabNow := "Main", noteText := "", noteId := 0, alpha := 0, hi := -1, role := -1, test := Map(), boxes := [], boxN := 0, job := Map("kind", "", "pid", 0, "end", ""), jelly := 0, capture := 0, grab := 0, cbs := Map(), dlgGui := 0, dlgName := "", bar := 0, rest := 0, label := 0
	static MSG := 0x8B21, failed := 0, waiting := [], devs := "", testers := "", thanked := ""

	; Las ventanas aparte de Natro (hotkeys, auto-start...) se ven dentro de la ventana nueva. Natro abre la suya de siempre,
	; pero escondida, y la pagina muestra y cambia esos mismos controles. Aqui se anota que ventana abrio y que hace cada control.
	static __New() {
		show := Gui.Prototype.GetOwnPropDesc("Show").Call, on := Gui.Control.Prototype.GetOwnPropDesc("OnEvent").Call
		Gui.Prototype.DefineProp("Show", {Call: (g, o := "") => NUI.capture ? (NUI.grab := g, show(g, o " Hide")) : show(g, o)})
		Gui.Control.Prototype.DefineProp("OnEvent", {Call: (c, e, f, n := 1) => (NUI.capture && NUI.cbs[c.Hwnd "|" e] := f, on(c, e, f, n))})
	}

	; se llama cuando Natro termino de cargar
	static Start() {
		try {
			OnMessage(NUI.MSG, (w, l, m, h) => NUI.Next(), 20)
			OnMessage(0x5570, (w, l, *) => SetTimer(() => NUI.FromTool(w, l), -10))
			OnMessage(0x0003, (w, l, m, h) => NUI.Moved(h)) ; WM_MOVE
			OnExit((*) => NUI.SavePos(), -1) ; antes que GetOut, para que guarde la posicion correcta
			TabCtrl.UseTab()
			MainGui.Add("Button", "x216 y260 w72 h20 -Wrap vNewWindowButton", "New window").OnEvent("Click", (*) => NUI.Back())
			if (IniRead(NUI.ini, "Window", "Use", 1) = 1)
				NUI.Open()
		} catch as e
			NUI.Fail(e)
	}

	static Open() {
		if !FileExist(NUI.page)
			throw Error("Falta " NUI.page)
		if NUI.win
			NUI.Progress(100)
		else
			NUI.Make(), NUI.win.Show("w490 h305 Hide")
		WebView2.CreateControllerAsync(NUI.win.Hwnd, 0, EnvGet("LOCALAPPDATA") "\PetalNueva"
			, , A_WorkingDir "\lib\WebView2\" (A_PtrSize * 8) "bit\WebView2Loader.dll")
			.then((c) => NUI.Loaded(c), (e) => NUI.Fail(e))
	}

	static Make() {
		NUI.onTop := AlwaysOnTop
		NUI.win := Gui("-Caption -Border" (AlwaysOnTop ? " +AlwaysOnTop" : ""), "Petal Macro")
		NUI.win.BackColor := "14226A", NUI.win.MarginX := NUI.win.MarginY := 0
		; Windows 11: esquinas redondas (33 = 2) y sin linea en el borde (34 = COLOR_NONE). En Windows 10 no hace nada.
		for k, v in Map(33, 2, 34, 0xFFFFFFFE)
			try DllCall("dwmapi\DwmSetWindowAttribute", "Ptr", NUI.win.Hwnd, "UInt", k, "UInt*", v, "UInt", 4)
		NUI.win.OnEvent("Close", (*) => ExitApp())
		NUI.win.OnEvent("Size", (g, state, *) => NUI.Sized(state))
	}

	; Pantalla de carga. Natro la pide antes de mostrar su ventana: si esta sale, la clasica se arma escondida.
	; Devuelve lo que se agrega a MainGui.Show: " Hide", o nada para verla como siempre.
	static Splash(x, y) {
		try {
			if (IniRead(NUI.ini, "Window", "Use", 1) != 1) || !FileExist(NUI.page)
				return ""
			NUI.Make(), g := NUI.win
			g.SetFont("s10 cWhite w400", "Segoe UI")
			g.Add("Text", "x452 y8 w28 h24 Center +0x200", "X").OnEvent("Click", (*) => ExitApp())
			if FileExist(NUI.icon)
				g.Add("Picture", "x217 y44 w56 h56 BackgroundTrans", NUI.icon)
			g.SetFont("s18 w700")
			g.Add("Text", "x0 y104 w490 h36 Center", "Petal Macro").OnEvent("Click", (*) => (DllCall("ReleaseCapture"), DllCall("PostMessage", "Ptr", NUI.win.Hwnd, "UInt", 0xA1, "Ptr", 2, "Ptr", 0)))
			NUI.bar := g.Add("Text", "x145 y156 w1 h6 BackgroundFABF16"), NUI.rest := g.Add("Text", "x146 y156 w199 h6 Background0D1748")
			g.SetFont("s9 w400 cC9D6FF")
			NUI.label := g.Add("Text", "x0 y172 w490 h20 Center", "Loading 0%")
			if GuiTransparency
				NUI.alpha := GuiTransparency, WinSetTransparent(255 - Floor(NUI.alpha * 2.55), g)
			g.Show("x" x " y" y " w490 h305")
			SetTimer(() => NUI.Slow(), -45000)
			return " Hide"
		} catch as e {
			if NUI.win
				NUI.win.Destroy(), NUI.win := 0
			NUI.bar := NUI.rest := NUI.label := 0
			NUI.Log("Loading screen: " e.Message)
			return ""
		}
	}
	static Progress(percent) {
		if NUI.bar
			w := Max(1, Min(200, Round(percent * 2))), NUI.rest.Move(145 + w, , 200 - w), NUI.bar.Move(, , w), NUI.label.Text := (percent >= 100) ? "Opening..." : "Loading " Round(percent) "%"
	}
	; si en 45 segundos no abrio, sale la clasica. Si la nueva termina despues, cambia sola.
	static Slow() {
		if !NUI.live && NUI.bar
			NUI.Fail(Error("it took more than 45 seconds"))
	}

	static Loaded(c) {
		try {
			NUI.ctl := c.Fill(), NUI.core := c.CoreWebView2
			c.IsVisible := 0 ; se ve la pantalla de carga hasta que la pagina este lista
			try c.DefaultBackgroundColor := 0x6A2214FF ; A R G B en memoria: el azul del fondo, sin destello blanco
			try {
				s := NUI.core.Settings
				s.AreDefaultContextMenusEnabled := s.AreDevToolsEnabled := s.IsStatusBarEnabled := s.IsZoomControlEnabled := 0
				try s.AreBrowserAcceleratorKeysEnabled := 0
				try c.AllowExternalDrop := 0
			}
			NUI.core.add_WebMessageReceived((sender, args) => NUI.Received(args.TryGetWebMessageAsString()))
			url := Buffer(4168, 0), size := 2084
			DllCall("shlwapi\UrlCreateFromPathW", "Str", A_WorkingDir "\" NUI.page, "Ptr", url, "UInt*", &size, "UInt", 0, "HRESULT")
			NUI.core.Navigate(StrGet(url))
		} catch as e
			NUI.Fail(e)
	}

	; Los mensajes se atienden fuera del aviso del navegador, y tambien con el macro en pausa (los timers no corren en pausa).
	static Received(text) {
		if (NUI.queue.Length < 50)
			NUI.queue.Push(text), DllCall("PostMessage", "Ptr", A_ScriptHwnd, "UInt", NUI.MSG, "Ptr", 0, "Ptr", 0)
	}
	static Next() {
		if !NUI.queue.Length
			return 0
		text := NUI.queue.RemoveAt(1)
		; sin try: Natro sigue adelante con sus errores menores (ErrorHandling.ahk) y atraparlos aqui cortaria sus funciones a la mitad
		NUI.Do(StrSplit(text, "|")*)
		return 0
	}

	static Do(act, a := "", key := "", value := "", seq := 0, extra := "", more := "") {
		; Windows solo activa los controles de la pestana abierta en la ventana clasica
		if (act ~= "^(set|copy|paste|save)$")
			NUI.Tab("Gather")
		else if (act ~= "^(ck|blend|mmopts|bees)$")
			NUI.Tab("Collect/Kill")
		switch act, 1 {
			case "poll":	NUI.tabNow := a, NUI.Push()
			case "x":		NUI.ack := Integer(seq), NUI.SetX(key, value, extra, more)
			case "tool":	NUI.Tool(a)
			case "dlg":		NUI.OpenDlg(a)
			case "d":		NUI.ack := Integer(seq), NUI.SetD(key, value)
			case "role":	NUI.SetRole(a)
			case "boxseen":	NUI.BoxDo(a, (b) => b.seen := 1)
			case "box":		NUI.Answer(a, key, value)
			case "keys":	NUI.Keys(a = 1)
			case "tad":		NUI.Tad(a)
			case "ready":	NUI.ack := 0, NUI.live := 1, NUI.last := "", NUI.Push(), NUI.Back(), NUI.Flush()
			case "drag":	DllCall("ReleaseCapture"), DllCall("PostMessage", "Ptr", NUI.win.Hwnd, "UInt", 0xA1, "Ptr", 2, "Ptr", 0)
			case "welcome":	NUI.hi := 0, IniWrite(0, NUI.ini, "Window", "Welcome")
			case "min":		NUI.win.Minimize()
			case "exit":	ExitApp()
			case "start":	MainGui["StartButton"].Enabled && SetTimer(start, -50)
			case "pause":	MainGui["PauseButton"].Enabled && nm_Pause()
			case "stop":	MainGui["StopButton"].Enabled && stop()
			case "prev":	MainGui["currentFieldUp"].Enabled && nm_currentFieldUp()
			case "next":	MainGui["currentFieldDown"].Enabled && nm_currentFieldDown()
			case "copy":	(a ~= "^[123]$") && nm_CopyGatherSettings(MainGui["CopyGather" a])
			case "paste":	(a ~= "^[123]$") && MainGui["PasteGather" a].Enabled && nm_PasteGatherSettings(MainGui["PasteGather" a])
			case "save":	(a ~= "^[123]$") && MainGui["SaveFieldDefault" a].Enabled && nm_SaveFieldDefault(MainGui["SaveFieldDefault" a])
			case "set":		NUI.ack := Integer(seq), (a ~= "^[123]$") && NUI.Set(a, key, value)
			case "ck":		NUI.ack := Integer(seq), NUI.SetCK(key, value)
			case "blend":	NUI.ack := Integer(seq), (a ~= "^[123]$") && NUI.Blend(a, key, value, extra)
			case "mmopts":	MainGui["MemoryMatchOptions"].Enabled && nm_MemoryMatchOptions()
			case "bees":	(beesmasActive = 0) && BeesmasActiveFail()
			case "classic":	NUI.Classic(a)
			case "console":	ts_OpenConsole()
			case "discord":	DiscordLink()
			case "github":	GitHubRepoLink()
			case "license":	Run('notepad.exe "' A_WorkingDir '\LICENSE.md"')
		}
		if (act != "poll" && act != "drag" && NUI.live)
			NUI.last := "", NUI.Push() ; la ventana siempre muestra lo que Petal tiene de verdad
	}

	static Tab(name) => (TabCtrl.Text = name) ? 0 : TabCtrl.Choose(name)
	; Natro bloquea los ajustes mientras corre; esta flecha esta fuera de las pestanas y siempre dice la verdad
	static Locked() => !MainGui["currentFieldUp"].Enabled

	; cambia un control de Gather y llama a la funcion de Natro que le toca
	static Set(i, key, value) {
		static checks := Map("drift", "FieldDriftCheck", "shift", "FieldPatternShift", "fb", "FieldPatternInvertFB", "lr", "FieldPatternInvertLR")
			, numbers := Map("reps", ["FieldPatternReps", 1, 9], "turns", ["FieldRotateTimes", 1, 4], "dist", ["FieldSprinklerDist", 1, 10], "mins", ["FieldUntilMins", 1, 9999])
			, cycles := Map("ret", ["FieldReturnType", "FRT", nm_FieldReturnType, 2], "dir", ["FieldRotateDirection", "FRD", nm_FieldRotateDirection, 3], "loc", ["FieldSprinklerLoc", "FSL", nm_FieldSprinklerLoc, 9])
			, sizes := Map("XS", 1, "S", 2, "M", 3, "L", 4, "XL", 5)
			, selects := [nm_FieldSelect1, nm_FieldSelect2, nm_FieldSelect3]
		if (key = "field") {
			if (c := MainGui["FieldName" i]).Enabled && (c.Text != value)
				NUI.Pick(c, value) && selects[i](c)
		} else if (key = "pattern") {
			if (c := MainGui["FieldPattern" i]).Enabled
				NUI.Pick(c, value) && nm_saveConfig(c)
		} else if (key = "size") {
			if (c := MainGui["FieldPatternSize" i "UpDown"]).Enabled && sizes.Has(value)
				c.Value := sizes[value], nm_FieldPatternSize(c)
		} else if (key = "pack") {
			if (c := MainGui["FieldUntilPack" i "UpDown"]).Enabled && IsInteger(value) && (value >= 5) && (value <= 100)
				c.Value := value // 5, nm_FieldUntilPack(c)
		} else if numbers.Has(key) {
			n := numbers[key], c := MainGui[n[1] i]
			if c.Enabled && IsInteger(value) && (value >= n[2]) && (value <= n[3])
				c.Value := Integer(value), nm_saveConfig(c)
		} else if checks.Has(key) {
			if (c := MainGui[checks[key] i]).Enabled && (value ~= "^[01]$")
				c.Value := value, nm_saveConfig(c)
		} else if cycles.Has(key) {
			n := cycles[key], c := MainGui[n[2] i "Right"]
			if c.Enabled
				Loop n[4]
					if (MainGui[n[1] i].Text = value)
						break
					else
						(n[3])(c)
		}
	}

	; ---- Collect/Kill
	; nombre del control -> funcion que Natro llama al marcarlo
	static CK() {
		static m := 0
		if m
			return m
		m := Map()
		for n in StrSplit("ClockCheck,MondoBuffCheck,AntPassCheck,RoboPassCheck,HoneystormCheck,HoneyDisCheck,TreatDisCheck,BlueberryDisCheck,StrawberryDisCheck,CoconutDisCheck,RoyalJellyDisCheck,GlueDisCheck"
			. ",NormalMemoryMatchCheck,MegaMemoryMatchCheck,ExtremeMemoryMatchCheck,BeesmasGatherInterruptCheck,StockingsCheck,WreathCheck,FeastCheck,RBPDelevelCheck,GingerbreadCheck,SnowMachineCheck,CandlesCheck"
			. ",WinterMemoryMatchCheck,SamovarCheck,LidArtCheck,GummyBeaconCheck,BugrunInterruptCheck,BugrunLadybugsCheck,BugrunRhinoBeetlesCheck,BugrunSpiderCheck,BugrunMantisCheck,BugrunScorpionsCheck,BugrunWerewolfCheck"
			. ",BugrunLadybugsLoot,BugrunRhinoBeetlesLoot,BugrunSpiderLoot,BugrunMantisLoot,BugrunScorpionsLoot,BugrunWerewolfLoot,StingerDailyBonusCheck"
			. ",KingBeetleCheck,TunnelBearCheck,StumpSnailCheck,CommandoCheck,KingBeetleBabyCheck,TunnelBearBabyCheck", ",")
			m[n] := nm_saveConfig
		for n, f in Map("AntPassBuyCheck", nm_AntPassBuyCheck, "NightMemoryMatchCheck", nm_NightMemoryMatchCheck, "StingerCheck", nm_saveStingers, "CocoCrabCheck", nm_CocoCrabCheck, "KingBeetleAmuletMode", nm_saveAmulet, "ShellAmuletMode", nm_saveAmulet)
			m[n] := f
		for n in ["Clover", "Spider", "Cactus", "Rose", "Mountain Top", "Pepper"]
			m["Stinger" StrReplace(n, " ") "Check"] := ((field, c, *) => lowBees(field, c, 0)).Bind(n)
		return m
	}
	static SetCK(key, value) {
		static numbers := Map("MondoSecs", ["MondoSecs", 0, 999, nm_saveConfig], "MonsterRespawnTime", ["MonsterRespawnTime", 0, 40, nm_MonsterRespawnTime], "ChickLevel", ["ChickLevel", 3, 25, nm_setChickHealth]
				, "SnailHealth", ["SnailHealthEdit", 0, 30000000, nm_setSnailHealth], "ChickHealth", ["ChickHealthEdit", 0, 10000000, nm_setChickHealth])
			, cycles := Map("MondoAction", ["MARight", nm_MondoAction], "MondoLootDirection", ["MLDRight", nm_MondoLootDirection], "AntPassAction", ["APARight", nm_AntPassAction])
			, times := Map("5m", 1, "10m", 2, "15m", 3, "Kill", 4)
		checks := NUI.CK()
		if checks.Has(key) {
			c := MainGui[key]
			if c.Enabled && (value ~= "^[01]$") && (c.Value != value)
				c.Value := value, checks[key](c)
		} else if numbers.Has(key) {
			n := numbers[key], c := MainGui[n[1]]
			if c.Enabled && IsInteger(value) && (value >= n[2]) && (value <= n[3]) {
				if (key = "ChickHealth")
					value := Min(value, CommandoChickHealth[MainGui["ChickLevel"].Value])
				c.Value := Integer(value), (n[4])(c)
			}
		} else if cycles.Has(key) {
			n := cycles[key], c := MainGui[n[1]]
			if c.Enabled
				Loop 4
					if (MainGui[key].Text = value)
						break
					else
						(n[2])(c)
			NUI.FixSub()
		} else if (key = "SnailTime" || key = "ChickTime") && times.Has(value) {
			if (c := MainGui[key "UpDown"]).Enabled
				c.Value := times[value], (key = "SnailTime") ? nm_SnailTime(c) : nm_ChickTime(c)
		}
	}
	; agrega o quita un item del Blender, por el mismo camino que la ventana clasica
	static Blend(i, item, amount, times) {
		global BlenderaddIndex, AddBlenderItem
		static items := "^(RedExtract|BlueExtract|Enzymes|Oil|Glue|TropicalDrink|Gumdrops|MoonCharms|Glitter|StarJelly|PurplePotion|SoftWax|HardWax|SwirledWax|CausticWax|FieldDice|SmoothDice|LoadedDice|SuperSmoothie|Turpentine)$"
		empty := (BlenderItem%i% = "None" || BlenderItem%i% = "")
		if !MainGui["BlenderAdd" i].Enabled
			return
		if (item = "None") {
			if !empty
				nm_setBlenderData(MainGui["BlenderAdd" i])
		} else if empty && (item ~= items) && IsInteger(amount) && (amount >= 1) && (amount <= 999) && ((times = "Infinite") || (IsInteger(times) && (times >= 1) && (times <= 999))) {
			BlenderaddIndex := i, AddBlenderItem := item
			MainGui["BlenderAmount"].Value := Integer(amount), MainGui["BlenderIndexOption"].Value := (times = "Infinite")
			if (times != "Infinite")
				MainGui["BlenderIndex"].Value := Integer(times)
			ba_AddBlenderItem()
		}
		NUI.FixSub()
	}
	; esas funciones muestran controles de Collect: si la ventana clasica estaba en Kill, los vuelve a ocultar
	static FixSub() => MainGui["KillSubTab"].Enabled ? 0 : nm_CollectKillButton(MainGui["KillSubTab"])

	static CKState(q) {
		s := '{"bees":' (beesmasActive ? 1 : 0) ',"beesFail":' (MainGui["BeesmasFailImage"].Value != "" ? 1 : 0)
		for n in NUI.CK()
			s .= ',"' n '":' MainGui[n].Value
		for n in ["MondoSecs", "MonsterRespawnTime", "ChickLevel"]
			s .= ',"' n '":' Integer(MainGui[n].Value || 0)
		for n in ["MondoAction", "MondoLootDirection", "AntPassAction"]
			s .= ',"' n '":' q(MainGui[n].Text)
		acts := []
		for v in MondoActionList
			if IsSet(v) && (v != "")
				acts.Push(v)
		s .= ',"MondoActs":' NUI.Join(acts, q) ',"SnailHealth":' q(NUI.Val("SnailHealthEdit")) ',"ChickHealth":' q(NUI.Val("ChickHealthEdit")) ',"SnailTime":' q(MainGui["SnailTimeText"].Text) ',"ChickTime":' q(MainGui["ChickTimeText"].Text) ',"bl":['
		Loop 3
			s .= (A_Index > 1 ? "," : "") '{"n":' q(BlenderItem%A_Index%) ',"a":' Integer(BlenderAmount%A_Index% || 0) ',"r":' q(BlenderIndex%A_Index% = "∞" ? "Infinite" : BlenderIndex%A_Index%) '}'
		return s ']}'
	}

	; ---- Las demas pestanas: tabla de ajustes. Cada uno se aplica al control original y llama a la funcion de Natro de ese control
	static X() {
		static m := 0
		if m
			return m
		m := Map()
		check := (tab, f, names) => NUI.Each(names, (n) => m[n] := ["check", tab, n, f])
		number := (tab, name, ctrl, f, lo, hi, scale := 1) => m[name] := ["number", tab, ctrl, f, lo, hi, scale]
		cycle := (tab, name, btn, f, count) => m[name] := ["cycle", tab, btn, f, count]
		text := (tab, name, f, rx) => m[name] := ["text", tab, name, f, rx]
		; Boost
		check("Boost", nm_BoostChaserCheck, "BoostChaserCheck"), check("Boost", nm_StickerStackCheck, "StickerStackCheck"), check("Boost", nm_StickerPrinterCheck, "StickerPrinterCheck")
		check("Boost", nm_StickerStackSkins, "StickerStackHive,StickerStackCub,StickerStackVoucher")
		number("Boost", "FieldBoosterMins", "FieldBoosterMinsUpDown", nm_FieldBoosterMins, 0, 60, 5), number("Boost", "StickerStackTimer", "StickerStackTimer", nm_StickerStackTimer, 900, 86400)
		Loop 6
			i := A_Index + 1, number("Boost", "HotbarTime" i, "HotbarTime" i, nm_HotbarTimeUpDown, 1, 99999), number("Boost", "HotbarMax" i, "HotbarMax" i, nm_hotbarMaxUpDown, 1, 100)
		cycle("Boost", "StickerStackItem", "SSIRight", nm_StickerStackItem, 3), cycle("Boost", "StickerPrinterEgg", "SPERight", nm_StickerPrinterEgg, 5)
		; Quests
		check("Quests", nm_saveConfig, "PolarQuestGatherInterruptCheck,HoneyQuestCheck,BrownQuestCheck,QuestBoostCheck"), check("Quests", nm_PolarQuestCheck, "PolarQuestCheck"), check("Quests", nm_BlackQuestCheck, "BlackQuestCheck")
		check("Quests", nm_BuckoQuestCheck, "BuckoQuestCheck,BuckoQuestGatherInterruptCheck"), check("Quests", nm_RileyQuestCheck, "RileyQuestCheck,RileyQuestGatherInterruptCheck")
		number("Quests", "QuestGatherMins", "QuestGatherMins", nm_saveConfig, 1, 999), cycle("Quests", "QuestGatherReturnBy", "QGRBRight", nm_QuestGatherReturnBy, 2)
		; Planters
		check("Planters", nm_saveConfig, "PlasticPlanterCheck,CandyPlanterCheck,BlueClayPlanterCheck,RedClayPlanterCheck,TackyPlanterCheck,PesticidePlanterCheck,HeatTreatedPlanterCheck,HydroponicPlanterCheck,PetalPlanterCheck,PlanterOfPlentyCheck,PaperPlanterCheck,TicketPlanterCheck"
			. ",DandelionFieldCheck,SunflowerFieldCheck,MushroomFieldCheck,BlueFlowerFieldCheck,CloverFieldCheck,SpiderFieldCheck,StrawberryFieldCheck,BambooFieldCheck,PineappleFieldCheck,StumpFieldCheck,CactusFieldCheck,PumpkinFieldCheck,PineTreeFieldCheck,RoseFieldCheck,MountainTopFieldCheck,CoconutFieldCheck,PepperFieldCheck"
			. ",ConvertFullBagHarvest,GatherPlanterLoot")
		check("Planters", ba_HarvestFullGrownSwitch_, "HarvestFullGrown"), check("Planters", ba_AutoHarvestSwitch_, "AutomaticHarvestInterval"), check("Planters", ba_gotoPlanterFieldSwitch_, "gotoPlanterField"), check("Planters", ba_gatherFieldSippingSwitch_, "gatherFieldSipping")
		check("Planters", mp_SaveConfig, "MConvertFullBagHarvest,MGatherPlanterLoot"), cycle("Planters", "MHarvestInterval", "MHIRight", nm_MHarvestInterval, 7)
		number("Planters", "HarvestInterval", "HarvestInterval", ba_harvestInterval, 1, 99), number("Planters", "MaxAllowedPlanters", "MaxAllowedPlanters", ba_maxAllowedPlantersSwitch, 1, 3)
		Loop 5
			number("Planters", "N" A_Index "minPercent", "N" A_Index "minPercentUpDown", nm_NectarMinPercent, 10, 90, 10)
		; Status
		check("Status", nm_StatusLogReverseCheck, "StatusLogReverse")
		; Settings
		check("Settings", nm_saveConfig, "PublicFallback,NewWalk,DisableToolUse"), check("Settings", nm_AlwaysOnTop, "AlwaysOnTop")
		number("Settings", "HiveSlot", "HiveSlot", nm_saveConfig, 1, 6), number("Settings", "HiveBees", "HiveBees", nm_HiveBees, 1, 50), number("Settings", "ConvertMins", "ConvertMins", nm_saveConfig, 1, 999)
		number("Settings", "GuiTransparency", "GuiTransparencyUpDown", nm_guiTransparencySet, 0, 70, 5), number("Settings", "KeyDelay", "KeyDelay", nm_saveKeyDelay, 0, 9999)
		cycle("Settings", "MoveMethod", "MMRight", nm_MoveMethod, 2), cycle("Settings", "SprinklerType", "STRight", nm_SprinklerType, 6), cycle("Settings", "ConvertBalloon", "CBRight", nm_ConvertBalloon, 4)
		cycle("Settings", "ClaimMethod", "CMRight", nm_ClaimMethod, 2), cycle("Settings", "ReconnectMethod", "RMRight", nm_ReconnectMethod, 2), cycle("Settings", "ReleaseChannel", "RCRight", nm_ReleaseChannel, 2)
		text("Settings", "MoveSpeedNum", nm_moveSpeed, "^\d{1,3}(\.\d{1,2})?$"), text("Settings", "ReconnectInterval", nm_setReconnectInterval, "^(1|2|3|4|6|8|12|24)?$")
		text("Settings", "ReconnectHour", nm_setReconnectHour, "^([01]?\d|2[0-3])?$"), text("Settings", "ReconnectMin", nm_setReconnectMin, "^([0-5]?\d)?$")
		return m
	}
	static Each(names, f) {
		Loop Parse names, ","
			f(A_LoopField)
	}

	static SetX(key, value, amount := "", times := "") {
		if NUI.Locked()
			return
		m := NUI.X()
		if m.Has(key) {
			n := m[key], NUI.Tab(n[2]), c := MainGui[n[3]]
			if !c.Enabled
				return
			switch n[1] {
				case "check":
					if (value ~= "^[01]$") && (c.Value != value)
						c.Value := value, (n[4])(c)
				case "number":
					if IsInteger(value) && (value >= n[5]) && (value <= n[6])
						c.Value := Integer(value) // n[7], (n[4])(c)
				case "text":
					if (value ~= n[5])
						c.Value := value, (n[4])(c)
				case "cycle":
					Loop n[5] {
						if ((was := MainGui[key].Text) = value)
							break
						(n[4])(c)
						if (MainGui[key].Text = was) ; dijo que no en el aviso de Petal
							break
					}
			}
		} else if RegExMatch(key, "^FieldBooster([123])$", &r)
			NUI.Tab("Boost"), NUI.Unique("FieldBooster", r[1], "", value, ["None", "Blue", "Red", "Mountain"], "FB" r[1] "Right", nm_FieldBooster)
		else if RegExMatch(key, "^N([1-5])priority$", &r)
			NUI.Tab("Planters"), NUI.Unique("N", r[1], "priority", value, ["None", "Comforting", "Refreshing", "Satisfying", "Motivating", "Invigorating"], "NP" r[1] "Right", nm_NectarPriority)
		else if (key = "NPreset")
			NUI.Tab("Planters"), NUI.Unique("NPreset", "", "", value, ["Custom", "Blue", "Red", "White"], "NPRight", nm_NectarPreset)
		else if RegExMatch(key, "^HotbarWhile[2-7]$") {
			NUI.Tab("Boost")
			if (c := MainGui[key]).Enabled
				NUI.Pick(c, value) && nm_HotbarWhile(c)
		} else if (key = "StickerStackMode") {
			NUI.Tab("Boost")
			if (c := MainGui["SSMRight"]).Enabled && (value ~= "^[01]$") && (StickerStackMode != value)
				nm_StickerStackMode(c)
		} else if RegExMatch(key, "^(BlueFlower|Bamboo|PineTree|Stump|Coconut|Dandelion|Sunflower|Clover|Spider|Pineapple|Cactus|Pumpkin|Mushroom|Strawberry|Rose|Pepper)BoosterCheck$") {
			if (value ~= "^[01]$") {
				nm_saveConfig({Type: "CheckBox", Name: key, Value: Integer(value), Section: "Boost"})
				if (key = "CoconutBoosterCheck") && (value = 1) && BoostChaserCheck && !CoconutDisCheck ; igual que nm_coconutBoosterCheck
					NUI.Tab("Collect/Kill"), NUI.SetCK("CoconutDisCheck", 1), NUI.Note("Coconut dispenser was turned on in Collect/Kill")
			}
		} else if RegExMatch(key, "^Shrine([12])$", &r)
			NUI.Shrine(r[1], value, amount, times)
		else if (key = "PlanterMode") {
			NUI.Tab("Planters")
			if (c := MainGui["PlanterMode"]).Enabled && (value ~= "^[012]$") && (c.Value != value)
				c.Value := Integer(value), ba_planterSwitch()
		} else if RegExMatch(key, "^MSlot[123]Cycle[1-9](Planter|Field|Glitter|AutoFull)$", &r) {
			NUI.Tab("Planters")
			if (c := MainGui[key]).Enabled {
				if (r[1] = "Glitter")
					c.Value := (value = 1)
				else if !NUI.Pick(c, (value = "None") ? "" : value)
					return
				mp_SaveConfig()
			}
		} else if RegExMatch(key, "^PlanterManualCycle([123])$", &r) {
			NUI.Tab("Planters"), i := r[1]
			static left := [mp_Slot1ChangeLeft, mp_Slot2ChangeLeft, mp_Slot3ChangeLeft], right := [mp_Slot1ChangeRight, mp_Slot2ChangeRight, mp_Slot3ChangeRight]
			if IsInteger(value) && (value >= 1) && (value <= MSlot%i%MaxCycle)
				Loop 9
					if (PlanterManualCycle%i% = value)
						break
					else
						((PlanterManualCycle%i% > value) ? left[i] : right[i])()
		} else if RegExMatch(key, "^(MPuffMode|MPlanterGather)([123])$", &r)
			NUI.Tab("Planters"), NUI.Slots(r[1], r[2], value = 1, (r[1] = "MPuffMode") ? mp_MPuffMode : mp_MPlanterGatherSwitch_)
		else if (key = "PrivServer")
			NUI.Tab("Settings"), NUI.Server(value)
		else if (SubStr(key, 1, 3) = "AI_")
			NUI.SetAI(SubStr(key, 4), value)
	}

	; Listas sin repetidos (boosters y nectares): Natro solo sabe pasar al siguiente, y pasar por los del medio borraria otros.
	; Se le pone el anterior al que se quiere y se pide el siguiente una sola vez.
	static Unique(a, i, z, value, list, btn, f) {
		if !(c := MainGui[btn]).Enabled || (%a i z% = value)
			return
		arr := [], t := 0
		for v in list {
			used := 0
			if (A_Index > 1) && (i != "")
				Loop i - 1
					used |= (%a A_Index z% = v)
			if !used
				arr.Push(v), (v = value) && t := arr.Length
		}
		if t
			NUI.Put(a i z, arr[(t = 1) ? arr.Length : t - 1]), f(c)
	}
	static Put(name, value) {
		global
		%name% := value
	}

	; "Do not auto-harvest" y "Gather in planter fields": Natro pide primero el interruptor general, que trae su aviso
	static Slots(name, i, on, f) {
		all := MainGui[name "A"]
		if !all.Enabled
			return
		if on && !all.Value {
			Loop 3
				MainGui[name A_Index].Value := 0
			all.Value := 1, f(all)
			if !all.Value
				return
		}
		MainGui[name i].Value := on, mp_SaveConfig()
		if !on && !(MainGui[name 1].Value || MainGui[name 2].Value || MainGui[name 3].Value)
			all.Value := 0, f(all)
	}

	static Shrine(i, item, amount, times) {
		global ShrineaddIndex, AddShrineItem
		static items := "^(RedExtract|BlueExtract|BlueBerry|Pineapple|StrawBerry|Sunflower|Enzymes|Oil|Glue|TropicalDrink|Gumdrops|MoonCharms|Glitter|StarJelly|PurplePotion|CloudVial|AntPass|SoftWax|HardWax|SwirledWax|CausticWax|FieldDice|SmoothDice|LoadedDice|Turpentine)$"
		NUI.Tab("Boost")
		empty := (ShrineItem%i% = "None" || ShrineItem%i% = "")
		if !MainGui["ShrineAdd" i].Enabled
			return
		if (item = "None") {
			if !empty
				ba_setShrineData(MainGui["ShrineAdd" i])
		} else if empty && (item ~= items) && IsInteger(amount) && (amount >= 1) && (amount <= 999) && ((times = "Infinite") || (IsInteger(times) && (times >= 1) && (times <= 999))) {
			ShrineaddIndex := i, AddShrineItem := item
			MainGui["ShrineAmount"].Value := Integer(amount), MainGui["ShrineIndexOption"].Value := (times = "Infinite")
			if (times != "Infinite")
				MainGui["ShrineIndex"].Value := Integer(times)
			ba_AddShrineItem()
		}
	}

	; el link nunca se manda a la pagina: solo si hay uno guardado
	static Server(link) {
		c := MainGui["PrivServer"], old := PrivServer
		if !c.Enabled
			return
		c.Value := link, nm_ServerLink(c)
		if (link = "")
			NUI.Note("Private server link removed")
		else
			NUI.Note(((PrivServer != "") && ((PrivServer != old) || (RegExMatch(link, "i)[a-f0-9]{32}", &r) && InStr(PrivServer, r[0])))) ? "Private server link saved" : "That link did not work. Copy it again from Roblox")
	}

	static Note(text) => (NUI.noteText := text, NUI.noteId := NUI.noteId + 1)

	; botones que abren ventanas o hacen algo una vez
	static Tools() {
		static m := 0
		if !m
			m := Map("mm", ["Collect/Kill", "MemoryMatchOptions", nm_MemoryMatchOptions], "afb", ["Boost", "AutoFieldBoostButton", nm_autoFieldBoostGui], "overlay", ["Planters", "TimersButton", ba_showPlanterTimers]
				, "webhook", ["Status", "WebhookGUI", nm_WebhookGUI], "resetstats", ["Status", "ResetTotalStats", nm_ResetTotalStats]
				, "test", ["Settings", "TestReconnectButton", nm_testReconnect], "detect", ["Settings", "RefreshDetectedApplication", nm_UpdateDetectedApplication]
				, "resetfields", ["Settings", "ResetFieldDefaultsButton", nm_ResetFieldDefaultGUI], "resetall", ["Settings", "ResetAllButton", nm_ResetConfig]
				, "hatcher", ["Misc", "BasicEggHatcherButton", nm_BasicEggHatcher], "feeder", ["Misc", "BitterberryFeederButton", nm_BitterberryFeeder], "jelly", ["Misc", "AutoMutatorButton", blc_mutations]
				, "clicker", ["Misc", "AutoClickerGUI", nm_AutoClickerButton], "fps", ["Misc", "RobloxFPSButton", robloxFPSGui], "calc", ["Misc", "BSSCalculatorsButton", nm_BSSCalculators]
				, "hotkeys", ["Misc", "HotkeyGUI", nm_HotkeyGUI], "autostart", ["Misc", "AutoStartManagerGUI", nm_AutoStartManager], "night", ["Misc", "NightAnnouncementGUI", nm_NightAnnouncementGUI]
				, "beelist", ["Misc", "GenerateBeeListButton", nm_GenerateBeeList], "debug", ["Misc", "DebugLogGUI", nm_DebugLogGUI], "bug", ["Misc", "ReportBugButton", nm_ReportBugButton], "idea", ["Misc", "MakeSuggestionButton", nm_MakeSuggestionButton])
		return m
	}
	static Tool(name) {
		if (name = "fulltest") ; su boton clasico esta en Advanced, que no siempre existe
			return NUI.Locked() ? NUI.Note("Press Stop first") : FullTest.Ask()
		m := NUI.Tools()
		if !m.Has(name)
			return
		n := m[name], NUI.Tab(n[1])
		if NUI.Locked() || !(c := MainGui[n[2]]).Enabled
			NUI.Note("Press Stop first")
		else
			(n[3])(c)
	}

	; ---- ventanas de Natro dentro de la pagina
	static OpenDlg(name) {
		NUI.CloseDlg()
		if (name = "")
			return
		if (name ~= "^(timers|webhook|alt|addalt|calc|hatcher|feeder|jelly|priority|contrib|aisetup|phone)$") {
			if (name ~= "^(webhook|addalt|hatcher|feeder|jelly|priority)$") && NUI.Locked()
				NUI.Note("Press Stop first")
			else
				NUI.dlgName := name, (name = "jelly") && NUI.LoadJelly(), (name = "phone") && Phone.Begin()
			return
		}
		m := NUI.Tools()
		if !m.Has(name)
			return
		n := m[name], NUI.Tab(n[1])
		if NUI.Locked() || !(c := MainGui[n[2]]).Enabled {
			NUI.Note("Press Stop first")
			return
		}
		NUI.capture := 1, NUI.grab := 0, NUI.cbs := Map()
		SetTimer(() => NUI.capture := 0, -150000) ; por si algo falla a la mitad: que las ventanas normales vuelvan a verse (un aviso de Petal puede estar abierto hasta 2 minutos)
		(n[3])(c)
		NUI.capture := 0
		if NUI.grab
			NUI.dlgGui := NUI.grab, NUI.dlgName := name
	}
	static CloseDlg() {
		NUI.Keys(0), NUI.capture := 0, Phone.Forget()
		if NUI.dlgGui
			try NUI.dlgGui.Destroy()
		NUI.dlgGui := 0, NUI.dlgName := ""
	}
	; mientras se elige una tecla nueva, las teclas de Natro no deben arrancar el macro
	static Keys(on) {
		static quiet := 0
		if (on = quiet)
			return
		Suspend(quiet := on)
		if on
			SetTimer(() => NUI.Keys(0), -10000)
	}
	static Fire(c, e) => NUI.cbs.Has(c.Hwnd "|" e) && (NUI.cbs[c.Hwnd "|" e])(c, 0)

	static SetD(key, value) {
		if (NUI.dlgName = "timers")
			return NUI.Timers(key, value)
		if (NUI.dlgName ~= "^(alt|addalt)$")
			return NUI.Alt(key, value)
		if (NUI.dlgName = "calc") {
			static sheets := Map("Ticket", nm_TicketShopCalculatorButton, "Bond", nm_BondCalculatorButton, "SSA", nm_SSACalculatorButton, "Beequip", nm_BeequipChancesButton)
			return sheets.Has(key) && sheets[key]()
		}
		if (NUI.dlgName = "contrib")
			return
		if (NUI.dlgName = "phone")
			return Phone.Do(key)
		if (NUI.dlgName = "aisetup")
			return (key = "Install") ? AISetup.Begin() : (key = "Repair") && AISetup.AskRepair()
		if (NUI.dlgName ~= "^(hatcher|feeder|jelly)$")
			return NUI.SetTool(NUI.dlgName, key, value)
		if (key = "") || NUI.Locked()
			return
		if (NUI.dlgName = "webhook")
			return NUI.Discord(key, value)
		if (NUI.dlgName = "priority")
			return (key = "order") && NUI.SetOrder(value)
		if !(g := NUI.dlgGui)
			return
		if (NUI.dlgName = "mm") && RegExMatch(key, "^Ignore_(\w+)$", &r)
			return NUI.MMIgnore(r[1], value)
		c := 0
		try c := (g[key].Name = key) ? g[key] : 0 ; g[] tambien encuentra por parte del texto
		if !c
			for x in g
				if (x.Type = "Button" && InStr(x.Text, key, 1) = 1) || (key = "AllFields" && x.Type = "Pic") {
					c := x
					break
				}
		if !c || !c.Enabled
			return
		switch c.Type {
			case "Button", "Pic":
				if (NUI.dlgName = "clicker") { ; igual que Petal: se quita la ventana y empieza a hacer clic
					NUI.CloseDlg(), NUI.win.Minimize(), SetTimer(autoclicker, -50)
					return
				}
				NUI.Fire(c, "Click")
			case "CheckBox":
				if !(value ~= "^[01]$") || (c.Value = value)
					return
				c.Value := value, NUI.Fire(c, "Click")
				if (key = "ClickMode") ; Petal los deja al reves despues del primer clic
					g["ClickCount"].Enabled := g["ClickCountEdit"].Enabled := !c.Value
			case "DDL":		NUI.Pick(c, value) && NUI.Fire(c, "Change")
			case "UpDown":	IsInteger(value) && (c.Value := Integer(value), NUI.Fire(c, "Change"))
			case "Hotkey":	c.Value := value, NUI.Fire(c, "Change")
			case "Edit":
				if (StrLen(value) <= 200) && ((key ~= "^AFB") ? (value ~= "^\d{1,6}$") : 1) {
					c.Value := value
					if NUI.dlgGui
						NUI.Fire(c, "Change")
					if (key = "NightAnnouncementWebhook") && (value != "")
						NUI.Note(InStr(value, NightAnnouncementWebhook) && (NightAnnouncementWebhook != "") ? "Webhook saved" : "That webhook did not work. Copy it again from Discord")
				}
		}
	}

	; Credits: los nombres de quienes hicieron Natro, los mismos que en su ventana
	static Names(list) {
		s := ""
		for v in list
			s .= (s = "" ? "" : "|") v[1]
		return s
	}
	static Thanks(text) {
		s := ""
		Loop Parse text, "`n", " `t`r"
			if ((n := Trim(RegExReplace(A_LoopField, ",.*"))) != "")
				s .= (s = "" ? "" : "|") StrReplace(n, "|")
		NUI.thanked := (s = "") ? "!" : s
	}

	; Priority list: los 8 trabajos, cada uno una sola vez. Se guarda igual que en la ventana de Natro
	static SetOrder(value) {
		global priorityListNumeric
		if !(value ~= "^[1-8]{8}$") || (value = priorityListNumeric)
			return
		Loop 8
			if !InStr(value, A_Index)
				return
		priorityListNumeric := Integer(value)
		IniWrite priorityListNumeric, "settings\nm_config.ini", "Settings", "priorityListNumeric"
		PostSubmacroMessage("Status", 0x5552, 366, priorityListNumeric)
	}

	; Memory Match: en que juegos no buscar un item. value = suma de los bits de esos juegos
	static MMIgnore(item, value) {
		if !MemoryMatch.Has(item) || !IsInteger(value) || (value & ~MemoryMatch[item].games)
			return
		NUI.Put(item "MatchIgnore", Integer(value))
		NUI.dlgGui[item].Value := (value = 0) ? 0 : (value = MemoryMatch[item].games) ? 1 : -1
		IniWrite Integer(value), "settings\nm_config.ini", "Collect", item "MatchIgnore"
	}

	; Discord. Natro lo abre como otro programa; aqui se guarda lo mismo, en el mismo sitio y con los mismos avisos a Status.ahk.
	; El token y el webhook solo se pegan del portapapeles y nunca se mandan a la pagina.
	static Discord(key, value) {
		global BotToken, Webhook, discordMode
		static ints := Map("discordMode", 1, "discordCheck", 2, "MainChannelCheck", 3, "ReportChannelCheck", 4, "ssCheck", 6, "CriticalSSCheck", 8, "AmuletSSCheck", 9, "MachineSSCheck", 10, "BalloonSSCheck", 11
				, "ViciousSSCheck", 12, "DeathSSCheck", 13, "PlanterSSCheck", 14, "HoneySSCheck", 15, "criticalCheck", 16, "CriticalErrorPingCheck", 17, "DisconnectPingCheck", 18, "GameFrozenPingCheck", 19
				, "PhantomPingCheck", 20, "UnexpectedDeathPingCheck", 21, "EmergencyBalloonPingCheck", 22, "HoneyUpdateSSCheck", 363)
			, strs := Map("MainChannelID", [3, "^(\d{17,20})?$"], "ReportChannelID", [4, "^\d{17,20}$"], "discordUID", [5, "^&?\d{17,20}$"], "discordUIDCommands", [80, "^(&?\d{17,20})?$"])
		if ints.Has(key) {
			if (value ~= "^[01]$") && (NUI.Get(key) != value) {
				NUI.Put(key, Integer(value))
				IniWrite Integer(value), "settings\nm_config.ini", "Status", key
				PostSubmacroMessage("Status", 0x5552, ints[key], Integer(value))
			}
		} else if strs.Has(key) {
			if !(value ~= strs[key][2]) {
				NUI.Note("That ID is not valid. It has 17 to 20 digits")
				return
			}
			NUI.Put(key, value)
			IniWrite value, "settings\nm_config.ini", "Status", key
			PostSubmacroMessage("Status", 0x5553, strs[key][1], 7)
		} else if (key = "paste") {
			if (discordMode = 1) && RegExMatch(Trim(A_Clipboard, " `t`r`n"), "i)^[\w-.]{50,83}$", &r)
				BotToken := r[0], k := "bottoken", id := 2
			else if (discordMode = 0) && RegExMatch(A_Clipboard, "i)https:\/\/(canary\.|ptb\.)?(discord|discordapp)\.com\/api\/webhooks\/([\d]+)\/([a-z0-9_-]+)", &r)
				Webhook := r[0], k := "webhook", id := 1
			else {
				NUI.Note((discordMode = 1) ? "There is no bot token copied" : "There is no webhook copied")
				return
			}
			IniWrite r[0], "settings\nm_config.ini", "Status", k
			PostSubmacroMessage("Status", 0x5553, id, 7)
			NUI.Note((discordMode = 1) ? "Bot token saved" : "Webhook saved")
		}
	}

	; ---- avisos y preguntas de Natro. Todo MsgBox e InputBox de Natro pasa por aqui (ver el final del archivo) y sale dentro de la ventana.
	; Si la ventana nueva no esta lista o no contesta, sale el aviso normal de Windows.
	static Ask(text, title := "", options := "", labels := 0, input := 0, default := "") {
		if (text = "" && title = "")
			text := "Press OK to continue."
		if (title = "")
			title := "Petal Macro"
		options := String(options), flags := 0, wait := 0
		Loop Parse options, " " {
			o := A_LoopField
			if (o ~= "i)^(0x[\da-f]+|\d+)$")
				flags |= Integer(o)
			else if RegExMatch(o, "i)^T([\d.]+)$", &m)
				wait := Number(m[1]) * 1000
			else if RegExMatch(o, "i)^Icon([x?!i])$", &m)
				flags |= Map("x", 0x10, "?", 0x20, "!", 0x30, "i", 0x40)[StrLower(m[1])]
		}
		if !NUI.live || !(DllCall("IsWindowVisible", "Ptr", NUI.win.Hwnd) || DllCall("IsIconic", "Ptr", NUI.win.Hwnd))
			return NUI.Native(text, title, flags, wait, input, default)
		static kinds := [["OK"], ["OK", "Cancel"], ["Abort", "Retry", "Ignore"], ["Yes", "No", "Cancel"], ["Yes", "No"], ["Retry", "Cancel"], ["Cancel", "TryAgain", "Continue"]]
		b := {id: ++NUI.boxN, text: text, title: title, input: input, value: default, buttons: input ? ["OK", "Cancel"] : kinds[Min(flags & 0xF, 6) + 1], labels: labels, warn: (flags & 0x30) ? 1 : 0, seen: 0, answer: ""}
		NUI.boxes.Push(b)
		if DllCall("IsIconic", "Ptr", NUI.win.Hwnd)
			NUI.win.Restore()
		try WinActivate(NUI.win)
		NUI.last := "", NUI.Push(), was := A_IsCritical, Critical("Off"), from := A_TickCount
		while (b.answer = "") {
			if !b.seen && (A_TickCount - from > 4000)
				break
			if wait && (A_TickCount - from > wait)
				b.answer := "Timeout"
			Sleep 30
		}
		for i, x in NUI.boxes
			if (x = b) {
				NUI.boxes.RemoveAt(i)
				break
			}
		NUI.last := "", NUI.Push(), Critical(was)
		if (b.answer = "")
			return NUI.Native(text, title, flags, wait, input, default)
		return input ? {Value: (b.answer = "OK") ? b.value : "", Result: b.answer} : b.answer
	}
	static Has(list, value) {
		for v in list
			if (v = value)
				return 1
		return 0
	}
	; Aviso con casillas y enlaces que no deja nada esperando: al contestar llama a done(boton, casillas).
	; o: {title, text, warn, buttons: [[clave, texto]], checks: [[clave, texto, marcada, activa]], links: [[clave, texto, funcion]], wait: ms, done, classic}
	; classic = la ventana de antes, solo por si la nueva no abrio o no contesta.
	static Form(o) {
		if !NUI.live
			return (o.classic)()
		if !DllCall("IsWindowVisible", "Ptr", NUI.win.Hwnd) ; se esta viendo la clasica: el aviso sale en la nueva
			NUI.Back()
		for x in NUI.boxes
			if x.HasOwnProp("form") && (x.title = o.title) ; ya esta abierto
				return
		b := {id: ++NUI.boxN, form: o, title: o.title, text: o.text, warn: o.warn, input: 0, value: "", labels: 0, buttons: [], seen: 0, answer: ""}
		for x in o.buttons
			b.buttons.Push(x[1])
		NUI.boxes.Push(b)
		if DllCall("IsIconic", "Ptr", NUI.win.Hwnd)
			NUI.win.Restore()
		try WinActivate(NUI.win)
		NUI.last := "", NUI.Push()
		SetTimer(() => NUI.FormSeen(b), -4000)
		if o.wait
			SetTimer(() => NUI.FormEnd(b, "Timeout"), -o.wait)
	}
	static FormSeen(b) {
		if b.seen || !NUI.FormOut(b, 1)
			return
		if (NUI.boxes[NUI.boxes.Length] != b) ; hay otro aviso encima
			SetTimer(() => NUI.FormSeen(b), -4000)
		else
			NUI.FormOut(b), (b.form.classic)()
	}
	; quita el aviso. Devuelve 0 si ya no estaba, para no contestar dos veces
	static FormOut(b, look := 0) {
		for i, x in NUI.boxes
			if (x = b) {
				if !look
					NUI.boxes.RemoveAt(i), NUI.last := "", NUI.Push()
				return 1
			}
		return 0
	}
	static FormEnd(b, key, value := "") {
		if !NUI.FormOut(b)
			return
		on := Map()
		for c in b.form.checks
			on[c[1]] := (c[4] && InStr("," value ",", "," c[1] ",")) ? 1 : 0
		(b.form.done)(key, on)
	}
	static Answer(id, key, value) {
		b := 0
		NUI.BoxDo(id, (x) => b := x)
		if !b
			return
		if b.HasOwnProp("form") {
			for l in b.form.links
				if (l[1] = key)
					return (l[3])()
			if NUI.Has(b.buttons, key)
				NUI.FormEnd(b, key, value)
			return
		}
		b.value := value
		if NUI.Has(b.buttons, key)
			b.answer := key
	}
	; hace algo cuando la ventana ya se ve (la nueva, o la clasica si la nueva no abrio)
	static When(f) {
		if NUI.live || NUI.failed || !NUI.win
			f()
		else
			NUI.waiting.Push(f)
	}
	static Flush() {
		while NUI.waiting.Length
			SetTimer(NUI.waiting.RemoveAt(1), -300)
	}
	static BoxDo(id, f) {
		for b in NUI.boxes
			if (b.id = id)
				f(b)
	}
	static BoxState() {
		if !NUI.boxes.Length
			return "null"
		b := NUI.boxes[NUI.boxes.Length], s := ""
		q := (t) => '"' RegExReplace(StrReplace(StrReplace(StrReplace(StrReplace(StrReplace(t, "\", "\\"), '"', '\"'), "`r"), "`n", "\n"), "`t", " "), "[\x00-\x1F]") '"'
		form := b.HasOwnProp("form") ? b.form : 0, more := ""
		for i, n in b.buttons
			s .= (i > 1 ? "," : "") "[" q(n) "," q(form ? form.buttons[i][2] : b.labels ? b.labels[i] : n) "]"
		if form {
			for i, c in form.checks
				more .= (i > 1 ? "," : "") "[" q(c[1]) "," q(c[2]) "," c[3] "," c[4] "]"
			more := ',"checks":[' more '],"links":['
			for i, l in form.links
				more .= (i > 1 ? "," : "") "[" q(l[1]) "," q(l[2]) "]"
			more .= "]"
		}
		return '{"id":' b.id ',"title":' q(b.title) ',"text":' q(b.text) ',"warn":' b.warn ',"keep":' (b.labels ? 1 : 0) ',"input":' (b.input ? q(b.value) : "null") ',"buttons":[' s ']' more '}'
	}
	static Native(text, title, flags, wait, input, default) {
		static names := Map(1, "OK", 2, "Cancel", 3, "Abort", 4, "Retry", 5, "Ignore", 6, "Yes", 7, "No", 10, "TryAgain", 11, "Continue", 32000, "Timeout")
		if input { ; una ventanita propia, porque el InputBox de AutoHotkey queda tapado por el nuestro
			g := Gui("+AlwaysOnTop", title), done := "", g.Add("Text", "w300", text), e := g.Add("Edit", "w300", default)
			g.Add("Button", "w80 Default", "OK").OnEvent("Click", (*) => done := "OK"), g.Add("Button", "x+8 w80", "Cancel").OnEvent("Click", (*) => done := "Cancel")
			g.OnEvent("Close", (*) => done := "Cancel"), g.Show(), from := A_TickCount
			while (done = "")
				Sleep(30), (wait && A_TickCount - from > wait) && done := "Timeout"
			v := e.Value, g.Destroy()
			return {Value: (done = "OK") ? v : "", Result: done}
		}
		r := DllCall("MessageBoxTimeoutW", "Ptr", 0, "WStr", text, "WStr", title, "UInt", flags, "UShort", 0, "UInt", wait ? Round(wait) : 0xFFFFFFFF)
		return names.Has(r) ? names[r] : "OK"
	}

	; ---- Auto-Hatcher, Auto-Feeder y Auto Jelly. Natro los abre como programas aparte; siguen siendo los mismos,
	; pero lo que preguntaban antes de empezar se elige en la ventana, y lo que preguntan en el juego sale en ella.
	static Berries() => IniRead(NUI.ini, "Tools", "Berries", 1)
	static SetTool(name, key, value) {
		if NUI.Locked()
			return
		if (key = "Start")
			return SetTimer(() => NUI.StartTool(name), -30)
		if (key = "SSA") || (key = "SSAWatch")
			return SetTimer(() => NUI.StartTool((key = "SSA") ? "ssa" : "ssawatch"), -30)
		if (name = "feeder") && (key = "berries") && (value ~= "^\d{1,4}$") && (value > 0)
			IniWrite Integer(value), NUI.ini, "Tools", "Berries"
		else if (name = "jelly")
			NUI.SetJelly(key, value)
	}
	static StartTool(kind) {
		static t := Map("hatcher", ["Auto-Hatcher", "BasicEggHatcherButton", nm_BasicEggHatcher], "feeder", ["Auto-Feeder", "BitterberryFeederButton", nm_BitterberryFeeder], "jelly", ["Auto Jelly", "AutoMutatorButton", blc_mutations], "ssa", ["Star Amulet roller", "AutoMutatorButton", blc_mutations], "ssawatch", ["Star Amulet reader", "AutoMutatorButton", blc_mutations])
		n := t[kind], NUI.Tab("Misc")
		if NUI.Locked() || !MainGui[n[2]].Enabled
			return NUI.Say("Press Stop first")
		if !GetRobloxHWND()
			return NUI.Say("Open Bee Swarm Simulator first")
		if (kind ~= "^(jelly|ssa|ssawatch)$") && (A_ScreenDPI != 96)
			return NUI.Say("Set the Windows display scale to 100% to use this")
		if NUI.job["pid"]
			try ProcessClose(NUI.job["pid"])
		NUI.CloseDlg(), NUI.job := Map("kind", kind, "name", n[1], "pid", 0, "end", ""), NUI.win.Minimize()
		(n[3])()
		if NUI.job["pid"]
			SetTimer(() => NUI.WatchTool(), -400)
		else
			NUI.win.Restore(), NUI.Say(n[1] " could not start")
	}
	static Say(text) => (NUI.Note(text), NUI.last := "", NUI.Push())
	; Natro va a mandar el programa a AutoHotkey: aqui se le agrega lo que necesita para hablar con esta ventana
	static Child(script, exec) {
		kind := NUI.job["kind"]
		if (kind = "") || NUI.job["pid"] ; se abrio desde la ventana clasica: igual que siempre
			return script
		NUI.job["pid"] := exec.ProcessID
		if (kind ~= "^(hatcher|feeder)$") { ; decir en el juego que hay que hacer, porque ya no sale el aviso de antes
			old := "UpdateLayeredWindow(StatusBar.Hwnd, hdc, windowX, windowY, windowWidth, windowHeight)"
			script := StrReplace(script, old, 'Gdip_TextToGraphics(G, "Click your bee slot once", "x0 y0 cffffffff Bold Center vCenter s28", "Tahoma", windowWidth, 120), ' old)
		} else if RegExMatch(script, "m)^\t?startGUI\(\)\R", &m) ; la llamada, no la funcion startGui(). Sin su ventana: los ajustes ya estan en settings\mutations.ini
			script := SubStr(script, 1, m.Pos - 1) "mgui := {show: (*) => ExitApp()}, guiMode := '" (kind = "jelly" ? kind : "ssa") "'`n" (kind = "ssawatch" ? "SSAN := " NUI.jelly["ssaNeed"] "`nSSAW_Run()" : kind = "ssa" ? "blc_ssa_start()" : "blc_start()") "`nExitApp`n" (kind = "ssawatch" ? "#Include `"" A_WorkingDir "\submacros\ssa_watch.ahk`"`n" : "") SubStr(script, m.Pos + m.Len)
		else ; el programa cambio: que salga con su propia ventana
			return script
		return "NUIP := " A_ScriptHwnd ", NUIV := `"" NUI.Berries() "`"`n#Include `"" A_WorkingDir "\submacros\tool_ui.ahk`"`n" script
	}
	static WatchTool() {
		if ProcessExist(NUI.job["pid"]) {
			SetTimer(() => NUI.WatchTool(), -300)
			return
		}
		name := NUI.job["name"], end := NUI.job["end"], NUI.job := Map("kind", "", "pid", 0, "end", "")
		if DllCall("IsIconic", "Ptr", NUI.win.Hwnd)
			NUI.win.Restore()
		if (end != "")
			NUI.Ask(end, name, 0x40)
		else
			NUI.Say(name " stopped")
	}
	static FromTool(hwnd, kind) {
		static says := Map(1, "The bee has a mutation now. Keep it?", 2, "You got a mythic bee! Keep it?", 3, "You got another gifted bee! Keep it?", 4, "Done! You got a Gifted Basic Bee.", 5, "You ran out of Bitterberries.", 6, "You ran out of Royal Jelly.", 7, "You ran out of Basic Eggs."
			, 8, "It could not find the game menus, so it stopped.`n`nCheck that Roblox is in English, that nothing covers the top of the game, and the graphics settings.", 10, "Found a match! Keep it?", 11, "You got a mythic bee!", 12, "You got a gifted bee!"
			, 13, "Windows cannot read text from the screen (OCR is off), so it cannot see the stats.", 14, "Windows has no language to read text from the screen. Add English as a second language in the Windows settings.", 15, "Found a match! Choose Keep or Replace in the game."
			, 16, "It could not read the amulet in time, so it stopped before spending more. Check the amulet menu and try again.", 17, "It reached your honey limit.", 18, "It could not find the amulet menu. Stand at the Supreme Star Amulet generator until you see its E button, or leave a result open.", 20, "Open Bee Swarm Simulator first.", 21, "Pick at least one bee.", 22, "Pick 5 stats or less.", 23, "Write how many bitterberries to use.")
		if !NUI.job["pid"] || !says.Has(kind)
			return
		if (kind <= 3 || kind = 10) {
			keep := NUI.Ask(says[kind], NUI.job["name"], 0x4, ["Keep it", "Keep trying"]) = "Yes"
			if !keep
				NUI.win.Minimize()
			DllCall("PostMessage", "Ptr", hwnd, "UInt", 0x5571, "Ptr", keep, "Ptr", 0)
		} else
			NUI.job["end"] := says[kind]
	}
	; ajustes de Auto Jelly: los mismos nombres y el mismo archivo que usa el programa
	static JellyKeys() {
		static m := 0
		if m
			return m
		m := Map()
		for sec, names in Map("bees", "Bomber,Brave,Bumble,Cool,Hasty,Looker,Rad,Rascal,Stubborn,Bubble,Bucko,Commander,Demo,Exhausted,Fire,Frosty,Honey,Rage,Riley,Shocked,Baby,Carpenter,Demon,Diamond,Lion,Music,Ninja,Shy,Buoyant,Fuzzy,Precise,Spicy,Tadpole,Vector,selectAll"
				, "mutations", "Mutations,Ability,Gather,Convert,Energy,Movespeed,Crit,Instant,Attack", "extrasettings", "mythicStop,giftedStop"
				, "ssa", "PopStarCheck,ScorchStarCheck,GummyStarCheck,GuidingStarCheck,StarSawCheck,StarShowerCheck,DoublePassiveCheck,ssaAdvanced,ssaSafety,PollenCheck,WhitePollenCheck,RedPollenCheck,BluePollenCheck,ConvertRateCheck,CriticalChanceCheck,InstantConversionCheck,BeeAbilityRateCheck,BeeGatherPollenCheck")
			Loop Parse names, ","
				m[A_LoopField] := [sec, "^[01]$", 0]
		for n, r in Map("PollenMin", [5, 20], "WhitePollenMin", [15, 70], "RedPollenMin", [15, 70], "BluePollenMin", [15, 70], "BeeGatherPollenMin", [15, 70], "InstantConversionMin", [3, 12], "ConvertRateMin", [105, 125], "BeeAbilityRateMin", [1, 7], "CriticalChanceMin", [1, 7])
			m[n] := ["ssa", "^\d{1,3}$", 0, r]
		m["mainPassive"] := ["ssa", "^(Pop|Scorch|Gummy|Guiding) Star$|^Star (Saw|Shower)$", "Pop Star"], m["HoneyLimit"] := ["ssa", "^\d{1,7}$", "5"]
		m["ssaNeed"] := ["Tools", "^[1-5]$", "5"] ; solo de la mini ventana. Va en new_ui.ini: el programa de Petal borra de mutations.ini lo que no conoce
		return m
	}
	static LoadJelly() {
		NUI.jelly := Map()
		for n, k in NUI.JellyKeys()
			v := IniRead((n = "ssaNeed") ? NUI.ini : "settings\mutations.ini", k[1], n, k[3]), NUI.jelly[n] := (v ~= k[2]) ? v : k[3]
	}
	; la amulet para blue hive segun la Blue Hive Guide: Pop Star con Guiding Star o Star Shower, y 4 de estos 5 stats
	static BlueAmulet() {
		static set := Map("DoublePassiveCheck", 1, "GuidingStarCheck", 1, "StarShowerCheck", 1, "ssaAdvanced", 1, "ssaNeed", 4
			, "BluePollenCheck", 1, "BluePollenMin", 50, "ConvertRateCheck", 1, "ConvertRateMin", 115, "BeeAbilityRateCheck", 1, "BeeAbilityRateMin", 1, "PollenCheck", 1, "PollenMin", 5, "CriticalChanceCheck", 1, "CriticalChanceMin", 1)
		for n in NUI.JellyKeys()
			if (n ~= "(Star|Saw|Shower|Pollen|Rate|Chance|Conversion)(Check|Min)$") && !set.Has(n)
				NUI.SetJelly(n, 0)
		NUI.SetJelly("mainPassive", "Pop Star") ; primero: el principal no puede estar tambien en los segundos
		for n, v in set
			NUI.SetJelly(n, v)
	}
	static SetJelly(key, value) {
		m := NUI.JellyKeys()
		if (key = "Blue")
			return NUI.BlueAmulet()
		if !m.Has(key) || !(value ~= m[key][2])
			return
		save := (n, v) => (NUI.jelly[n] := v, IniWrite(v, (n = "ssaNeed") ? NUI.ini : "settings\mutations.ini", m[n][1], n))
		if !FileExist("settings\mutations.ini")
			FileAppend("[bees]`r`n", "settings\mutations.ini", "UTF-8-RAW")
		if (m[key].Length > 3) && (value != 0)
			value := Max(m[key][4][1], Min(m[key][4][2], Integer(value)))
		; las mismas reglas del original: hasta 5 stats, y el passive principal no se repite
		if (value != 0) && (NUI.jelly[key] = 0) && ((m[key].Length > 3) || (key ~= "(Pollen|Rate|Chance|Conversion)Check$")) {
			n := 0
			for k, v in NUI.jelly
				if (v != 0) && ((m[key].Length > 3) ? (m[k].Length > 3) : (k ~= "(Pollen|Rate|Chance|Conversion)Check$"))
					n++
			if (n >= 5)
				return NUI.Note("Only 5 stats fit in an amulet")
		}
		if (key ~= "Star(Saw|Shower)?Check$") && (StrReplace(NUI.jelly["mainPassive"], " ") "Check" = key) && value
			return
		save(key, value)
		if (key = "mainPassive")
			save(StrReplace(value, " ") "Check", 0)
	}

	; ---- modo alt. La cuenta main da las ordenes y las alts las leen de un canal de Discord
	static SetRole(v) {
		if !(v ~= "^(main|alt)$") || NUI.Locked()
			return
		NUI.role := v
		IniWrite v, NUI.ini, "Account", "Role"
		if (v = "main") && (NUI.Get("FieldFollowingCheck") = 1) ; la main no sigue a nadie
			NUI.Follow(0)
	}
	static AltN() => IniRead(NUI.ini, "Account", "Alt", 1)
	static AltFile() => EnvGet("PUBLIC") "\Documents\Petal Macro\alt setup.ini"
	static Ext(name, v) => (NUI.Put(name, v), IniWrite(v, "settings\nm_config.ini", "Extensions", name))
	static Follow(on) {
		global FollowingLeader
		if !on
			FollowingLeader := 0
		NUI.Ext("FieldFollowingCheck", on), PostSubmacroMessage("Status", 0x5552, 369, on)
	}
	static Orders(id) {
		global FieldFollowingChannelID, FieldFollowingMaxTime, FieldFollowingCheck, commandPrefix ; nombrarlas aqui las crea: el resto del archivo las usa por nombre
		NUI.Ext("FieldFollowingChannelID", id), PostSubmacroMessage("Status", 0x5553, 82, 10)
	}

	static Alt(key, value) {
		global FollowingLeader, BotToken
		switch key { ; esto tambien vale con el macro corriendo
			case "follow":
				(value ~= "^[01]$") && NUI.Follow(Integer(value))
				return
			case "own":
				FollowingLeader := 0
				return
		}
		if NUI.Locked()
			return
		switch key {
			case "num":
				if (value ~= "^[1-9]$")
					IniWrite(value, NUI.ini, "Account", "Alt"), NUI.test := Map(), NUI.Discord("MainChannelID", ""), NUI.FindChannel()
			case "mins":	(value ~= "^\d{1,3}$") && (value > 0) && NUI.Ext("FieldFollowingMaxTime", Integer(value) * 60)
			case "field", "pattern":	NUI.Tab("Gather"), NUI.Set(1, key, value)
			case "HiveSlot", "MoveSpeedNum":	NUI.SetX(key, value)
			case "token":
				NUI.Discord("discordMode", 1), NUI.Discord("paste", 1), NUI.test := Map()
				SetTimer(() => NUI.FindChannel(), -30)
			case "file":	NUI.LoadAlt()
			case "find":	SetTimer(() => NUI.FindChannel(1), -30)
			case "test":	NUI.test := Map("bot", [1, "Checking..."]), SetTimer(() => NUI.TestAlt(), -30)
			case "finish":
				IniWrite 1, NUI.ini, "Account", "Ready"
				stop() ; se reinicia para que Discord empiece con el token y el canal nuevos
			; --- en la main
			case "orders":
				if (value ~= "^\d{17,20}$")
					NUI.Orders(value)
				else
					NUI.Note("That ID is not valid. It has 17 to 20 digits")
			case "save":	NUI.SaveAlt()
		}
	}

	; el archivo para las alts: canal de ordenes, prefijo y field. Nunca lleva el token ni el servidor privado
	static SaveAlt() {
		if !(NUI.OrdersID() ~= "^\d{17,20}$") {
			NUI.Note("Write the orders channel ID first")
			return
		}
		f := NUI.AltFile()
		SplitPath f, , &dir
		try {
			DirCreate dir
			for k, v in Map("Channel", NUI.OrdersID(), "Prefix", "!", "Minutes", 15, "Field", FieldName1, "Pattern", FieldPattern1)
				IniWrite v, f, "Alt", k
		} catch {
			NUI.Note("Could not save the file")
			return
		}
		NUI.test["saved"] := [2, ""], NUI.Note("Saved. Now open Petal on the alt")
	}
	static LoadAlt() {
		f := NUI.AltFile()
		if !FileExist(f) && !(f := FileSelect(1, , "Alt file", "Alt file (*.ini)"))
			return
		id := IniRead(f, "Alt", "Channel", "")
		if !(id ~= "^\d{17,20}$") {
			NUI.Note("That is not an alt file")
			return
		}
		NUI.Orders(id), NUI.Follow(1)
		if ((p := IniRead(f, "Alt", "Prefix", "!")) ~= "^[!?.,;:+=*$&~^/-]{1,3}$")
			NUI.Put("commandPrefix", p), IniWrite(p, "settings\nm_config.ini", "Status", "commandPrefix"), PostSubmacroMessage("Status", 0x5553, 6, 7)
		if ((m := IniRead(f, "Alt", "Minutes", 15)) ~= "^\d{1,3}$")
			NUI.Ext("FieldFollowingMaxTime", Integer(m) * 60)
		NUI.Tab("Gather"), NUI.Set(1, "field", IniRead(f, "Alt", "Field", "")), NUI.Set(1, "pattern", IniRead(f, "Alt", "Pattern", ""))
		NUI.Note("Alt file loaded"), SetTimer(() => NUI.FindChannel(), -30)
	}
	; el canal de ordenes: el guardado, o el que ya usa la consola
	static OrdersID() {
		if ((id := NUI.Get("FieldFollowingChannelID")) != "")
			return id
		static found := ""
		if (found = "")
			try found := RegExMatch(FileRead("tad-sync-bot\app.py", "UTF-8"), "m)^DESTINATION_CHANNEL_ID = (\d{17,20})", &r) ? r[1] : "none"
		return (found = "none") ? "" : found
	}

	; preguntas a Discord con el bot de la cuenta. Devuelve [codigo, respuesta]; 0 = sin conexion
	static Api(path) {
		global BotToken
		try {
			r := ComObject("WinHttp.WinHttpRequest.5.1"), r.SetTimeouts(4000, 4000, 4000, 6000)
			r.Open("GET", "https://discord.com/api/v10/" path, false)
			r.SetRequestHeader("User-Agent", "DiscordBot (AHK, " A_AhkVersion ")"), r.SetRequestHeader("Authorization", "Bot " BotToken)
			r.Send()
			return [r.Status, r.ResponseText]
		}
		return [0, ""]
	}
	; busca solo el canal alt-N en el mismo servidor del canal de ordenes: no hay que copiar ninguna otra ID
	static FindChannel(say := 0) {
		global BotToken
		if (BotToken = "" || !(NUI.Get("FieldFollowingChannelID") ~= "^\d{17,20}$"))
			return
		r := NUI.Api("channels/" NUI.Get("FieldFollowingChannelID")), n := NUI.AltN()
		if (r[1] != 200) {
			NUI.Note((r[1] = 401) ? "That bot token does not work" : r[1] ? "The bot cannot see the orders channel" : "No connection to Discord")
			return
		}
		g := JSON.parse(r[2]).Get("guild_id", ""), r := NUI.Api("guilds/" g "/channels")
		if (r[1] = 200)
			for c in JSON.parse(r[2])
				if (c["type"] = 0) && RegExMatch(c["name"], "i)^alt\D*0*(\d+)", &m) && (m[1] = n) {
					NUI.Discord("MainChannelID", c["id"])
					for k in ["discordMode", "discordCheck", "MainChannelCheck"]
						NUI.Discord(k, 1)
					NUI.last := "", NUI.Push()
					return
				}
		NUI.Note("Make a channel called alt-" n " in your Discord server"), NUI.Push()
	}
	static TestAlt() {
		set := (k, ok, t) => (NUI.test[k] := [ok, t], NUI.last := "", NUI.Push())
		if (NUI.Get("MainChannelID") = "")
			NUI.FindChannel()
		r := NUI.Api("users/@me")
		set("bot", (r[1] = 200) ? 2 : 3, (r[1] = 200) ? "Connected" : (r[1] = 401) ? "The token does not work" : (NUI.Get("bottoken") = "") ? "Paste the token first" : "No connection to Discord")
		id := NUI.Get("MainChannelID"), r := (id = "") ? [404, ""] : NUI.Api("channels/" id)
		name := (r[1] = 200) ? JSON.parse(r[2]).Get("name", "") : "", ok := RegExMatch(name, "i)^alt\D*0*(\d+)", &m) && (m[1] = NUI.AltN()) ; the same rule as FindChannel
		set("chan", ok ? 2 : 3, ok ? "Found alt-" NUI.AltN() : (r[1] = 200) ? "Wrong channel: it has to be alt-" NUI.AltN() : (r[1] = 0) ? "No connection to Discord" : "Make a channel called alt-" NUI.AltN())
		id := NUI.Get("FieldFollowingChannelID"), r := (id = "") ? [404, ""] : NUI.Api("channels/" id "/messages?limit=1")
		ok := (r[1] = 200) && (NUI.Get("FieldFollowingCheck") = 1)
		set("main", ok ? 2 : 3, ok ? "Can hear its orders" : (r[1] = 200) ? "Following the main is off" : (id = "") ? "Load the alt file first" : (r[1] = 0) ? "No connection to Discord" : "The bot cannot read the orders")
		ok := GetRobloxHWND()
		set("rbx", ok ? 2 : 1, ok ? "Open" : "Not open yet")
	}

	; Planter timers: lo mismo que los botones de la ventana flotante
	static Timers(key, value) {
		if (key = "overlay") {
			NUI.Tab("Planters"), ba_showPlanterTimers()
			return
		}
		if !RegExMatch(key, "^(ready|sub|add|clear)([123])$", &r)
			return
		i := r[2], save := (n, v) => (NUI.Put(n i, v), IniWrite(v, "settings\nm_config.ini", "Planters", n i))
		if (NUI.Get("PlanterName" i) = "None" || NUI.Get("PlanterName" i) = "")
			return
		t := Integer(NUI.Get("PlanterHarvestTime" i) || 0)
		switch r[1] {
			case "ready":	save("PlanterHarvestTime", nowUnix() - 1)
			case "sub", "add":
				save("PlanterHarvestTime", t := (r[1] = "sub") ? Max(nowUnix(), t - 3600) : Max(nowUnix(), t) + 3600)
				save("PlanterEstPercent", Min(Max((t - nowUnix()) // 864, 0), 100))
			case "clear":
				for n in ["PlanterName", "PlanterField", "PlanterNectar"]
					save(n, "None")
				save("PlanterHarvestFull", ""), save("PlanterHarvestTime", 2147483647)
				for n in ["PlanterEstPercent", "PlanterGlitter", "PlanterGlitterC", "MPlanterHold", "PlanterHarvestNow", "MPlanterSmoking"]
					save(n, 0)
		}
	}

	static DlgState(q) {
		s := "", put := (n, v, on := 1) => s .= ',"' n '":[' q(v) ',' (on ? 1 : 0) ']'
		switch NUI.dlgName {
			case "":	return "null"
			case "timers":
				Loop 3
					i := A_Index, put("N" i, NUI.Get("PlanterName" i)), put("F" i, NUI.Get("PlanterField" i)), put("C" i, NUI.Get("PlanterNectar" i)), put("T" i, Integer(NUI.Get("PlanterHarvestTime" i) || 0) - nowUnix())
				for n, d in Map("KingBeetle", 86400, "TunnelBear", 172800, "BugrunWerewolf", 3600)
					put(n, Integer(NUI.Get("Last" n) || 0) + Round(d * (1 - (MonsterRespawnTime || 0) * 0.01)) - nowUnix())
			case "alt":
				for n in ["FieldFollowingCheck", "HiveSlot", "MoveSpeedNum", "MainChannelID", "commandPrefix"]
					put(n, NUI.Get(n))
				put("num", NUI.AltN()), put("ready", IniRead(NUI.ini, "Account", "Ready", 0)), put("saved", NUI.Get("bottoken") != "" ? 1 : 0), put("orders", NUI.Get("FieldFollowingChannelID") != "" ? 1 : 0)
				put("mins", Round((NUI.Get("FieldFollowingMaxTime") || 900) / 60)), put("field", MainGui["FieldName1"].Text), put("pattern", MainGui["FieldPattern1"].Text)
				on := aq_isFollowing(), put("lead", on), put("lead_field", on ? FollowingField : ""), put("left", on ? (NUI.Get("FieldFollowingMaxTime") || 900) - (nowUnix() - FollowingStartTime) : 0), put("run", MacroState)
				for k in ["bot", "chan", "main", "rbx"]
					t := NUI.test.Get(k, [0, ""]), put("t_" k, t[1] "|" t[2])
				log := StrSplit(Trim(MainGui["statuslog"].Text, "`r`n"), "`n", "`r")
				Loop 3
					j := (StatusLogReverse = 1) ? A_Index : log.Length - A_Index + 1, put("log" A_Index, log.Has(j) ? log[j] : "")
			case "calc", "hatcher":	put("ok", 1)
			case "feeder":	put("berries", NUI.Berries())
			case "priority":	put("order", priorityListNumeric)
			case "aisetup":
				for r in AISetup.Rows()
					put(r[1], r[2] "|" r[3])
				put("all", AISetup.Ready()), put("busy", AISetup.Busy()), put("end", AISetup.end), put("lock", NUI.Locked() ? 1 : 0), put("dir", AI.Dir() != "" ? 1 : 0), put("has", DirExist(AI.Dir() "\.venv") ? 1 : 0)
			case "phone":	Phone.Check(), put("st", Phone.st), put("link", Phone.link), put("why", Phone.why)
			case "contrib":	put("devs", NUI.devs), put("testers", NUI.testers), put("thanked", NUI.thanked)
			case "jelly":
				for n, v in NUI.jelly
					put(n, v)
			case "addalt":	put("ordersID", NUI.OrdersID()), put("done", NUI.test.Has("saved") ? 1 : 0)
			case "webhook":
				NUI.Each("discordMode,discordCheck,MainChannelCheck,ReportChannelCheck,ssCheck,CriticalSSCheck,AmuletSSCheck,MachineSSCheck,BalloonSSCheck,ViciousSSCheck,DeathSSCheck,PlanterSSCheck,HoneySSCheck,HoneyUpdateSSCheck"
					. ",criticalCheck,CriticalErrorPingCheck,DisconnectPingCheck,GameFrozenPingCheck,PhantomPingCheck,UnexpectedDeathPingCheck,EmergencyBalloonPingCheck,MainChannelID,ReportChannelID,discordUID,discordUIDCommands"
					, (n) => put(n, NUI.Get(n)))
				put("saved", ((NUI.Get("discordMode") = 1) ? NUI.Get("bottoken") : NUI.Get("webhook")) != "" ? 1 : 0)
			default:
				try hw := NUI.dlgGui.Hwnd ; falla si Petal ya la cerro
				catch {
					NUI.dlgGui := 0, NUI.dlgName := ""
					return "null"
				}
				for c in NUI.dlgGui
					if (c.Name != "")
						put(c.Name, (c.Name = "NightAnnouncementWebhook") ? (c.Value != "" ? 1 : "") : (c.Type ~= "^(DDL|Text|Button)$") ? c.Text : c.Value, c.Enabled)
				if (NUI.dlgName = "mm")
					for item, data in MemoryMatch
						put("Ignore_" item, NUI.Get(item "MatchIgnore") "/" data.games)
		}
		return '{"n":"' NUI.dlgName '","c":{' SubStr(s, 2) '}}'
	}

	; ---- lo que cada pestana necesita ver. Se manda solo la que esta abierta
	static Vars(page) {
		static m := Map("Boost", "FieldBooster1,FieldBooster2,FieldBooster3,FieldBoosterMins,BoostChaserCheck,HotbarWhile2,HotbarWhile3,HotbarWhile4,HotbarWhile5,HotbarWhile6,HotbarWhile7,HotbarTime2,HotbarTime3,HotbarTime4,HotbarTime5,HotbarTime6,HotbarTime7"
				. ",HotbarMax2,HotbarMax3,HotbarMax4,HotbarMax5,HotbarMax6,HotbarMax7,StickerStackCheck,StickerStackMode,StickerStackTimer,StickerStackItem,StickerStackHive,StickerStackCub,StickerStackVoucher,StickerPrinterCheck,StickerPrinterEgg"
				. ",AutoFieldBoostActive,ShrineItem1,ShrineItem2,ShrineAmount1,ShrineAmount2,ShrineIndex1,ShrineIndex2,BlueFlowerBoosterCheck,BambooBoosterCheck,PineTreeBoosterCheck,StumpBoosterCheck,CoconutBoosterCheck,DandelionBoosterCheck,SunflowerBoosterCheck"
				. ",CloverBoosterCheck,SpiderBoosterCheck,PineappleBoosterCheck,CactusBoosterCheck,PumpkinBoosterCheck,MushroomBoosterCheck,StrawberryBoosterCheck,RoseBoosterCheck,PepperBoosterCheck"
			, "Quests", "PolarQuestCheck,PolarQuestGatherInterruptCheck,HoneyQuestCheck,BlackQuestCheck,BrownQuestCheck,BuckoQuestCheck,BuckoQuestGatherInterruptCheck,RileyQuestCheck,RileyQuestGatherInterruptCheck,QuestGatherMins,QuestGatherReturnBy,QuestBoostCheck"
			, "Planters", "PlanterMode,NPreset,N1priority,N2priority,N3priority,N4priority,N5priority,N1minPercent,N2minPercent,N3minPercent,N4minPercent,N5minPercent,HarvestInterval,AutomaticHarvestInterval,HarvestFullGrown,gotoPlanterField,gatherFieldSipping,ConvertFullBagHarvest,GatherPlanterLoot,MaxAllowedPlanters"
				. ",PlasticPlanterCheck,CandyPlanterCheck,BlueClayPlanterCheck,RedClayPlanterCheck,TackyPlanterCheck,PesticidePlanterCheck,HeatTreatedPlanterCheck,HydroponicPlanterCheck,PetalPlanterCheck,PlanterOfPlentyCheck,PaperPlanterCheck,TicketPlanterCheck"
				. ",DandelionFieldCheck,SunflowerFieldCheck,MushroomFieldCheck,BlueFlowerFieldCheck,CloverFieldCheck,SpiderFieldCheck,StrawberryFieldCheck,BambooFieldCheck,PineappleFieldCheck,StumpFieldCheck,CactusFieldCheck,PumpkinFieldCheck,PineTreeFieldCheck,RoseFieldCheck,MountainTopFieldCheck,CoconutFieldCheck,PepperFieldCheck"
				. ",MPuffModeA,MPuffMode1,MPuffMode2,MPuffMode3,MPlanterGatherA,MPlanterGather1,MPlanterGather2,MPlanterGather3,MConvertFullBagHarvest,MGatherPlanterLoot,MHarvestInterval,PlanterManualCycle1,PlanterManualCycle2,PlanterManualCycle3,MSlot1MaxCycle,MSlot2MaxCycle,MSlot3MaxCycle"
			, "Status", "StatusLogReverse,discordCheck,discordMode,MainChannelCheck,ReportChannelCheck,ssCheck"
				. ",SessionViciousKills,SessionBossKills,SessionBugKills,SessionPlantersCollected,SessionQuestsComplete,SessionDisconnects,TotalViciousKills,TotalBossKills,TotalBugKills,TotalPlantersCollected,TotalQuestsComplete,TotalDisconnects"
			, "Settings", "MoveSpeedNum,MoveMethod,SprinklerType,ConvertBalloon,ConvertMins,HiveSlot,HiveBees,ClaimMethod,ReconnectMethod,ReconnectInterval,ReconnectHour,ReconnectMin,PublicFallback,GuiTransparency,AlwaysOnTop,KeyDelay,ReleaseChannel,NewWalk,DisableToolUse")
		return m.Has(page) ? m[page] : ""
	}
	static XState(page, q) {
		global BotToken, Webhook, discordMode
		s := ""
		NUI.Each(NUI.Vars(page), (n) => s .= ',"' n '":' q(NUI.Get(n)))
		switch page {
			case "Boost":
				Loop 6
					i := A_Index + 1, s .= ',"HB' i '":' q(MainGui["HBText" i].Text)
				s .= ',"while":' NUI.Join(hotbarwhilelist, q)
			case "Quests":
				for n in ["Polar", "Black", "Bucko", "Honey", "Brown", "Riley"]
					s .= ',"' n '":' q(StrReplace(StrReplace(MainGui[n "QuestProgress"].Text, "`r"), "`n", "~"))
			case "Planters":
				Loop 3 {
					i := A_Index
					Loop 9 {
						c := A_Index
						for n in ["Planter", "Field", "Glitter", "AutoFull"]
							s .= ',"MSlot' i 'Cycle' c n '":' q(NUI.Get("MSlot" i "Cycle" c n))
					}
				}
			case "Status":
				d := [0, 0, 0]
				if (MacroState = 2)
					d := [nowUnix() - MacroStartTime, (GatherStartTime > 0) ? nowUnix() - GatherStartTime : 0, (ConvertStartTime > 0) ? nowUnix() - ConvertStartTime : 0]
				s .= ',"tRun":' Integer(TotalRuntime + d[1]) ',"tGather":' Integer(TotalGatherTime + d[2]) ',"tConvert":' Integer(TotalConvertTime + d[3])
					. ',"log":' q(StrReplace(StrReplace(MainGui["statuslog"].Text, "`r"), "`n", "~")) ',"bot":' (BotToken != "" ? 1 : 0) ',"hook":' (Webhook != "" ? 1 : 0)
			case "Settings":
				s .= ',"hasLink":' (PrivServer != "" ? 1 : 0) ',"roblox":' q(MainGui["DetectedApplicationText"].Text)
			case "AIGather":
				for n, v in NUI.AI()
					s .= ',"AI_' n '":' q(v)
				s .= ',"inst":' AISetup.Ready() ',"st":' q(st := AI.State()) ',"fps":' (AI.Get(3) / 10) ',"ms":' (AI.Get(4) / 10) ',"cam":' (AI.Get(5) / 10) ',"modes":' q(NUI.Modes()) ',"best":' q(NUI.Best())
			case "Alts":
				s .= ',"raw":' q(NUI.TadState())
		}
		return "{" SubStr(s, 2) "}"
	}
	static Val(name) {
		try
			return MainGui[name].Value
		return ""
	}
	static Get(name) {
		try
			return %name%
		return ""
	}

	; ---- AI Gather: los ajustes (settings\ai_gather.ini). El que camina esta en ai_gather.ahk y ai_walk.ahk
	static AI() {
		static m := 0
		if m
			return m
		m := Map("on", "0", "mode", "Precise", "zoom", "0", "tilt", "40", "hive", "blue", "zone", "4", "sl", "0", "fa", "Skillet", "s0", "Lower Right", "d0", "10", "s1", "Upper Left", "d1", "4", "s2", "Center", "d2", "1")
		for i, v in [10, 9, 9, 9, 9, 8, 7, 7, 5, 2]
			m["b" (i - 1)] := v
		for i, v in [10, 10, 9, 8, 8, 8, 8, 8, 5, 2]
			m["r" (i - 1)] := v
		names := []
		for n in m
			names.Push(n)
		for n in names
			if ((v := IniRead("settings\ai_gather.ini", "AI", n, m[n])) != "Gather") ; "Gather" was the old "Same as Gather tab"
				m[n] := v
		return m
	}
	static SetAI(name, value) {
		m := NUI.AI()
		if !m.Has(name) || !((name = "on") ? (value ~= "^[01]$") : (name = "mode") ? (value ~= "^(Fast|Balanced|Precise|Max)$") : (name = "zoom") ? (value ~= "^[0-6]$") : (name ~= "^s\d$") ? (value ~= "^(Center|(Upper|Lower)( Left| Right)?|Left|Right)$") : (name ~= "^d\d$") ? (value ~= "^([1-9]|10)$") : (name = "tilt") ? (value ~= "^(25|40|55)$") : (name = "hive") ? (value ~= "^(blue|red)$") : (name = "fa") ? NUI.HasPattern(value) : (name = "zone") ? (value ~= "^([2-9]|10)$") : (name = "sl") ? (value ~= "^[01]$") : (value ~= "^(\d|10)$"))
			return
		if (name = "on") && (value = "1") && !AI.Allowed()
			return NUI.Say("AI Gather needs a 16:9 screen, like 1920x1080")
		if (name = "on") && (value = "1") && !AISetup.Ready()
			return NUI.Say("Install AI Gather first")
		m[name] := value
		if !FileExist("settings\ai_gather.ini")
			FileAppend("[AI]`r`n", "settings\ai_gather.ini", "UTF-8-RAW") ; IniWrite lo crearia en UTF-16
		IniWrite value, "settings\ai_gather.ini", "AI", name
		if (name = "on")
			AI.tried := 0, AI.Ensure()
	}
	static Modes() { ; the score of each mode, written by train.py
		static text := "", at := -10000
		if (A_TickCount - at > 5000)
			try at := A_TickCount, text := FileExist(f := AI.Dir() "\models\modes\modes.json") ? RegExReplace(FileRead(f, "UTF-8"), "[\r\n]+") : ""
		return text
	}
	static Best() { ; the mode for this PC, measured by check.py when AI Gather is installed or repaired
		static text := "", at := -10000
		if (A_TickCount - at > 5000)
			try at := A_TickCount, text := FileExist(f := AI.Dir() "\.venv\best.json") ? RegExReplace(FileRead(f, "UTF-8"), "[\r\n]+") : ""
		return text
	}
	static HasPattern(name) {
		for p in patternlist
			if (p = name)
				return 1
		return 0
	}

	; ---- Alts: habla con la consola de Tad Sync por archivos en tad-sync-bot\ui
	static TadState() {
		f := A_WorkingDir "\tad-sync-bot\ui\state.json"
		try
			if FileExist(f) && (DateDiff(A_Now, FileGetTime(f), "Seconds") < 8)
				return FileRead(f, "UTF-8")
		return ""
	}
	static Tad(line) {
		static n := 0
		line := SubStr(RegExReplace(line, "[\x00-\x1F]"), 1, 150)
		if (NUI.TadState() = "")
			return NUI.Note("Open the Tad Sync console first")
		if (line = "") || (line ~= "i)^\s*(exit|reload)\b")
			return
		f := A_WorkingDir "\tad-sync-bot\ui\cmd-" Format("{:012}", A_TickCount) "-" (++n)
		try
			FileAppend(line, f ".tmp", "UTF-8-RAW"), FileMove(f ".tmp", f ".txt", 1)
	}

	; elige en una lista; si el valor no existe no cambia nada
	static Pick(c, value) {
		try c.Text := value
		catch
			return 0
		return 1
	}

	; manda a la pagina el estado actual, solo si cambio
	static Push() {
		if !NUI.live
			return
		if (AlwaysOnTop != NUI.onTop)
			NUI.onTop := AlwaysOnTop, NUI.win.Opt((NUI.onTop ? "+" : "-") "AlwaysOnTop")
		if (GuiTransparency != NUI.alpha)
			NUI.alpha := GuiTransparency, WinSetTransparent(NUI.alpha ? 255 - Floor(NUI.alpha * 2.55) : "Off", NUI.win)
		if (NUI.hi = -1)
			NUI.hi := (IniRead(NUI.ini, "Window", "Welcome", 1) = 1), NUI.role := IniRead(NUI.ini, "Account", "Role", "")
		state := MainGui["state"].Text, now := nowUnix(), run := MacroState, field := MainGui["CurrentField"].Text
		runs := SessionRuntime, gather := SessionGatherTime, convert := SessionConvertTime
		if (run = 2) {
			runs += now - MacroStartTime
			(GatherStartTime > 0) && gather += now - GatherStartTime
			(ConvertStartTime > 0) && convert += now - ConvertStartTime
		}
		pct := 0
		if (run = 0)
			prog := (state ~= "i)^Startup") ? "Ready" : "Stopped"
		else if (run = 1)
			prog := "Paused"
		else if (GatherStartTime > 0) {
			done := (now - GatherStartTime) // 60, total := MainGui["FieldUntilMins" CurrentFieldNum].Value
			if InStr(state, field) && IsInteger(total) && (total > 0) ; un boost o una quest usa otro limite
				prog := done " of " total " min", pct := Min(100, Round((now - GatherStartTime) / total / 0.6))
			else
				prog := done " min"
		} else
			prog := SubStr(StrSplit(state, ":")[1], 1, 13)
		q := (t) => '"' StrReplace(StrReplace(StrReplace(StrReplace(t, "\", "\\"), '"', '\"'), "`r"), "`n", " ") '"'
		list := (arr) => NUI.Join(arr, q)
		slots := ""
		Loop 3 {
			i := A_Index
			slots .= (i > 1 ? "," : "") '{"field":' q(MainGui["FieldName" i].Text) ',"pattern":' q(MainGui["FieldPattern" i].Text) ',"size":' q(MainGui["FieldPatternSize" i].Text)
				. ',"reps":' MainGui["FieldPatternReps" i].Value ',"mins":' Integer(MainGui["FieldUntilMins" i].Value || 0) ',"pack":' Integer(MainGui["FieldUntilPack" i].Text)
				. ',"ret":' q(MainGui["FieldReturnType" i].Text) ',"dir":' q(MainGui["FieldRotateDirection" i].Text) ',"turns":' MainGui["FieldRotateTimes" i].Value
				. ',"loc":' q(MainGui["FieldSprinklerLoc" i].Text) ',"dist":' MainGui["FieldSprinklerDist" i].Value ',"drift":' MainGui["FieldDriftCheck" i].Value
				. ',"shift":' MainGui["FieldPatternShift" i].Value ',"fb":' MainGui["FieldPatternInvertFB" i].Value ',"lr":' MainGui["FieldPatternInvertLR" i].Value '}'
		}
		json_ := '{"ack":' NUI.ack ',"hi":' NUI.hi ',"role":"' NUI.role '","run":' run ',"lock":' (NUI.Locked() ? "true" : "false") ',"field":' q(field) ',"state":' q(state) ',"prog":' q(prog) ',"pct":' pct ',"keys":' list([StartHotkey, PauseHotkey, StopHotkey, AutoClickerHotkey, TimersHotkey])
			. ',"ses":{"run":' Integer(runs) ',"gather":' Integer(gather) ',"convert":' Integer(convert) ',"disc":' Integer(SessionDisconnects) '}'
			. ',"fields":' list(fieldnamelist) ',"patterns":' list(patternlist) ',"g":[' slots '],"k":' NUI.CKState(q) ',"d":' NUI.DlgState(q) ',"note":' q(NUI.noteText) ',"noteId":' NUI.noteId ',"box":' NUI.BoxState() ',"x":{' q(NUI.tabNow) ':' NUI.XState(NUI.tabNow, q) '}}'
		if (json_ != NUI.last)
			NUI.core.PostWebMessageAsJson(NUI.last := json_)
	}
	static Join(arr, q) {
		s := ""
		for v in arr
			s .= (A_Index > 1 ? "," : "") q(v)
		return "[" s "]"
	}

	; ---- cambiar entre las dos ventanas
	static Classic(tab := "") {
		NUI.SavePos()
		if (tab != "")
			try TabCtrl.Choose(tab)
		MainGui.Show()
		NUI.win.Hide()
	}
	static Back() {
		if !NUI.live {
			if NUI.win
				MsgBox "The new window is still loading, or it could not open.`nSee settings\new_ui_log.txt", "Petal Macro", 0x40040 " T20"
			else
				NUI.Open()
			return
		}
		(DllCall("IsWindowVisible", "Ptr", NUI.win.Hwnd) ? NUI.win : MainGui).GetPos(&x, &y)
		NUI.win.Show("x" x " y" y " w490 h305")
		NUI.ctl.IsVisible := 1, NUI.ctl.Fill()
		MainGui.Hide()
		if NUI.bar {
			for c in NUI.win
				c.Visible := 0
			NUI.bar := NUI.rest := NUI.label := 0
		}
	}
	; la ventana que se esta viendo ahora
	static Shown() => (NUI.win && NUI.live && DllCall("IsWindowVisible", "Ptr", NUI.win.Hwnd)) ? NUI.win : MainGui
	static SavePos() {
		if NUI.win && NUI.live && DllCall("IsWindowVisible", "Ptr", NUI.win.Hwnd) && (WinGetMinMax(NUI.win) != -1)
			NUI.win.GetPos(&x, &y), MainGui.Move(x, y)
	}
	static Moved(hwnd) {
		if NUI.ctl && (hwnd = NUI.win.Hwnd)
			try NUI.ctl.NotifyParentWindowPositionChanged()
	}
	static Sized(state) {
		if NUI.ctl && NUI.live
			try NUI.ctl.IsVisible := (state != -1), (state != -1) && NUI.ctl.Fill()
	}

	static Fail(e) {
		NUI.live := 0, NUI.failed := 1
		NUI.Log("Could not open the new window: " e.Message)
		if NUI.win
			NUI.win.Hide()
		MainGui.Show("NA"), NUI.Flush()
	}
	static Log(text) {
		try FileAppend("[" FormatTime(, "yyyy-MM-dd HH:mm:ss") "] " text "`n", "settings\new_ui_log.txt", "UTF-8")
	}
}

; Todos los avisos de Natro salen dentro de la ventana nueva: en AutoHotkey v2 una funcion propia reemplaza a la original del mismo nombre
MsgBox(text := "", title := "", options := "") => NUI.Ask(text, title, options)
InputBox(prompt := "", title := "", options := "", default := "") => NUI.Ask(prompt, title, options, , 1, default)
