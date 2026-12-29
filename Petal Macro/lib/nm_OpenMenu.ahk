nm_OpenMenu(tab:="", refresh:=0){
	global bitmaps
	static x := Map("itemmenu",30, "questlog",85, "beemenu",140, "badgelist",195, "settingsmenu",250, "shopmenu",305), open:=""

	if (hwnd := GetRobloxHWND())
		ActivateRoblox()
	else
		return 0
	offsetY := GetYOffset(hwnd)

	if ((tab = "") || (refresh = 1)) ; close
	{
		if open ; close the open tab
		{
			Loop 10
			{
				GetRobloxClientPos(hwnd)
				pBMScreen := Gdip_BitmapFromScreen(windowX "|" windowY+offsetY+72 "|350|80")
				if (Gdip_ImageSearch(pBMScreen, bitmaps[open], , , , , , 2) != 1) {
					Gdip_DisposeImage(pBMScreen)
					open := ""
					break
				}
				Gdip_DisposeImage(pBMScreen)
				SendEvent "{Click " windowX+x[open] " " windowY+offsetY+120 " 0}"
				Click
				SendEvent "{Click " windowX+350 " " windowY+offsetY+100 " 0}"
				sleep 500
			}
		}
		else ; close any open tab
		{
			for k,v in x
			{
				Loop 10
				{
					GetRobloxClientPos(hwnd)
					pBMScreen := Gdip_BitmapFromScreen(windowX "|" windowY+offsetY+72 "|350|80")
					if (Gdip_ImageSearch(pBMScreen, bitmaps[k], , , , , , 2) != 1) {
						Gdip_DisposeImage(pBMScreen)
						break
					}
					Gdip_DisposeImage(pBMScreen)
					SendEvent "{Click " windowX+v " " windowY+offsetY+120 " 0}"
					Click
					SendEvent "{Click " windowX+350 " " windowY+offsetY+100 " 0}"
					sleep 500
				}
			}
			open := ""
		}
	}
	else
	{
		if ((tab != open) && open) ; close the open tab
		{
			Loop 10
			{
				GetRobloxClientPos(hwnd)
				pBMScreen := Gdip_BitmapFromScreen(windowX "|" windowY+offsetY+72 "|350|80")
				if (Gdip_ImageSearch(pBMScreen, bitmaps[open], , , , , , 2) != 1) {
					Gdip_DisposeImage(pBMScreen)
					open := ""
					break
				}
				Gdip_DisposeImage(pBMScreen)
				SendEvent "{Click " windowX+x[open] " " windowY+offsetY+120 " 0}"
				Click
				SendEvent "{Click " windowX+350 " " windowY+offsetY+100 " 0}"
				sleep 500
			}
		}
		; open the desired tab
		Loop 10
		{
			GetRobloxClientPos(hwnd)
			pBMScreen := Gdip_BitmapFromScreen(windowX "|" windowY+offsetY+72 "|350|80")
			if (Gdip_ImageSearch(pBMScreen, bitmaps[tab], , , , , , 2) = 1) {
				Gdip_DisposeImage(pBMScreen)
				open := tab
				if (tab = "itemmenu")
					nm_GridViewOff(hwnd, offsetY)
				break
			}
			Gdip_DisposeImage(pBMScreen)
			SendEvent "{Click " windowX+x[tab] " " windowY+offsetY+120 " 0}"
			Click
			SendEvent "{Click " windowX+350 " " windowY+offsetY+100 " 0}"
			sleep 500
			if (A_Index = 4 || A_Index = 7) ; still not there: the height of the game bar may be wrong, measure it again
				offsetY := GetYOffset(hwnd, , 1)
			if (A_Index = 10) ; never opened: leave a note and a picture in the settings folder
			{
				try FileAppend(FormatTime(, "[MM/dd][HH:mm:ss] ") tab " did not open. Bar height " offsetY ", window " windowWidth "x" windowHeight "`n", "settings\menu_log.txt")
				try pBMNote := Gdip_BitmapFromScreen(windowX "|" windowY "|" Min(windowWidth, 1300) "|" Min(windowHeight, 500)), Gdip_SaveBitmapToFile(pBMNote, "settings\menu_not_found.png"), Gdip_DisposeImage(pBMNote)
			}
		}
	}
}

; the Beesmas 2026 update can show the items as a grid without names, and the names are needed to find them
; unticks "Grid View" if it is on, does nothing if the items are already a list
; Returns: 1 = the items are a list; 0 = could not tell
nm_GridViewOff(hwnd, offsetY){
	global bitmaps
	if !(bitmaps.Has("item") && bitmaps.Has("gridview"))
		return 0

	Loop 12
	{
		GetRobloxClientPos(hwnd)
		pBMScreen := Gdip_BitmapFromScreen(windowX "|" windowY+offsetY+150 "|306|" windowHeight-offsetY-150)
		list := Gdip_ImageSearch(pBMScreen, bitmaps["item"], , , , 6, , 2)
		grid := (list = 1) ? 0 : Gdip_ImageSearch(pBMScreen, bitmaps["gridview"], &pos, , , , , 30)
		Gdip_DisposeImage(pBMScreen)
		if (list = 1)
			return 1

		if (grid = 1)
		{
			pos := StrSplit(pos, ",")
			SendEvent "{Click " windowX+pos[1]+6 " " windowY+offsetY+150+pos[2]+6 " 0}"
			Sleep 50
			Click
			SendEvent "{Click " windowX+350 " " windowY+offsetY+100 " 0}"
			Sleep 500
		}
		else if (A_Index > 3) ; neither the list nor the box: the grid may be scrolled down
		{
			SendEvent "{Click " windowX+30 " " windowY+offsetY+200 " 0}"
			Loop 20
			{
				SendInput "{WheelUp}"
				Sleep 20
			}
			SendEvent "{Click " windowX+350 " " windowY+offsetY+100 " 0}"
			Sleep 300
		}
		else
			Sleep 100
	}
	return 0
}
