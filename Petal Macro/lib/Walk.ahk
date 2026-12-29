pToken := Gdip_Startup()
; buff characters for stack detection
; 1-9: look of the digits since the Beesmas 2026 update. 1-5 checked with real pictures, 6-9 drawn with the same game font
; only the inside (white) and the outline (black) of each digit count, the rest is transparent
buff_characters := Map()
buff_characters[0] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAAAgAAAAKCAAAAACsrEBcAAAAAnRSTlMAAHaTzTgAAAArSURBVHgBY2Rg+MzAwMALxCAaQoDBZyYYmwlMYmXAAFApWPVnBkYIi5cBAJNvCLCTFAy9AAAAAElFTkSuQmCC")
buff_characters[1] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAAAUAAAAOCAYAAADnqNYmAAAAaUlEQVQYGW3BoQEDQQwDQasA8e2/OnMVoBwweJAZzQG6u5pHQHdX86F5knQe2wKqOUlqW0A1J0ltC6jmJKltAdWcJLUtoJqTpLYFVHOS1LaAak6S2hZQzUlS2wKqOUlqW0A1f2g+gO6ufpBqQNV43FfMAAAAAElFTkSuQmCC")
buff_characters[2] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAAAoAAAAOCAYAAAAWo42rAAAAmElEQVQoFY3BoWEEARACQCgAT//V4SmArDhx4j/JDPGF7SUhHsSxvSTEaTscScQL8Wg7HEnEaTscScQhTtvhSKLt4SRh20mi7dH2khAftJ0k2h7xi7aTRBzixfaSEKftJBEP4mF7Sdh2OJKIF+LYXhK2nSTi2F4S4kE82g5HEvEBbS8J204S8QVx2g5fSKLtEf9E28MfkvAHUttf5GChdrkAAAAASUVORK5CYII=")
buff_characters[3] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAAAkAAAAOCAYAAAD9lDaoAAAAkElEQVQoFY3BsY0DARACQCiAnP6rI6cAfoMLLMtveYb4AXFsLwnbDg9JtL0kJB5thyOJbYcjiTjEG9tLQpy2k0TiA9tLwraTROIfbSeJtkd80HY4kmh7xBdtJ4nEF20nibS9JMQHbSeJxGk7ScSxvSTEaTtJpO0lYdvhSGLb4Uii7REv2g4PScSDeGF7SYg3f4d+X+QtAuxLAAAAAElFTkSuQmCC")
buff_characters[4] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAAAoAAAAOCAYAAAAWo42rAAAApElEQVQoFY3BsW0EARACQCiAnP6rI6cAvMEFlnVv/QzxwvaSEL8QH7SdJOJBvGg7HEm0vSQkXrQdjiTaXhISD9tLwraTxLaTRNtLQuLYXhK2nSTitJ0k2l4SEo+2w5FEnLaTRNtLQuK0HY4k2l4Stp0k2l4SEqftcCQRj7bDkUTbIz5oOxxJxKHt4Y8kbDtJtL0kJD5oO0m0vSQkvkT8w/aSEOcHGJx5ViyeGwcAAAAASUVORK5CYII=")
buff_characters[5] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAAAkAAAANCAYAAAB7AEQGAAAAkElEQVQYGX3BwQ3DQBACQCiAP/235Qb2TwFkI93DspzM0HZnhkmKB0nEou1e14UvScSD7RIrSSXRdvEwMyRWkmJJIl4QK0nxQhKxiCNJJRFHkmJJIrFsd2aIw3ZnhkkqicQfSSqJxAvbnRkmqSQSN7Y7M8RKUixJJI4klcQkxSGJWMSRpDgkETfEst2ZIX74ALl+VVU3sR4oAAAAAElFTkSuQmCC")
buff_characters[6] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAAAgAAAAOCAYAAAASVl2WAAAAk0lEQVQYGYXBoZUFQRACQAgAT/7R4QmAazHivzVXRXzYHk4S4hD/IB7bS8K2k0TbS0Li2F4Stp0k4gfxtJ0k4oO2l4RtJ4l4bC8JidN2+JBEHOK0HR5JxGk7SSRO20mi7eFJwrYjTttJIj7ajjhtJ4k4tpeEOG1H20vCtsORxLbDkUTiR9vhkUQc4oftJSGO7SXhH4BWa5fVuMuXAAAAAElFTkSuQmCC")
buff_characters[7] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAAAkAAAAOCAYAAAD9lDaoAAAAhklEQVQoFXXBsQ3DQAACQBiAnv2no2cA8oWLl+Xc0faSEH/YHnG0Hf6QROKPtsMhibQ9vCRh2+GQROLF9pKw7STR9ogPbYdDEnEQH9pOEm0vCYmL7SVh20kiHsRL20mi7SUhDuKl7SQRF+Kl7SQRF+Jhe0nYdpKIC/GwvSTEB+JieziSEJcfpJdSnRqh++IAAAAASUVORK5CYII=")
buff_characters[8] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAAAkAAAAOCAYAAAD9lDaoAAAAu0lEQVQoFV3BsW0AQRACQCiAnP7b+gbIKQCvpQsszxCP7SUhHttLQhzi2F4Sth0eScRDPG2HI4k4bSeJtkfb+74PvyTR9pKw7XAkkbb3fR9+SSKO7SVh20kibS8J204S8bSdJNoe8bQd/pFE2yNO2+FIIp62w5FE4rSdJNpeEuJpO0kkTttJIv5pO0kkTttJIo7tJSFO20kibS8J2w5HEtsORxJtjzi2l4Rth0cSbS8JiT9sLwltLwnx/ADJfY0rYFzRrwAAAABJRU5ErkJggg==")
buff_characters[9] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAAAkAAAAOCAYAAAD9lDaoAAAAoUlEQVQoFY3BsY0DARACQCiAnP6rI6cAfoMLTtZb8gzxsL0kxMP2khCHeGk7PCQRD9peErYdjiTitB2OJBKn7SQRx/ZwkrDtJJE4bSeJ+NB2kkictpNEHNvDScK2k0TaXhK2HY4kth0ekkgc20vCtsMHSSRebC8JcdpOEm2P+KLtJBGH+EfbSaLtJSHxsL0kbDtJtL0kxCF+QLzYHk4S4uUPsnBxVpEXsiIAAAAASUVORK5CYII=")

; bitmaps for buff identification
(bitmaps := Map()).CaseSense := 0
bitmaps["pBMHaste"] := Gdip_CreateBitmap(10,1)
pGraphics := Gdip_GraphicsFromImage(bitmaps["pBMHaste"]), Gdip_GraphicsClear(pGraphics, 0xfff0f0f0), Gdip_DeleteGraphics(pGraphics)
bitmaps["pBMMelody"] := Gdip_CreateBitmap(3,2)
pGraphics := Gdip_GraphicsFromImage(bitmaps["pBMMelody"]), Gdip_GraphicsClear(pGraphics, 0xff242424), Gdip_DeleteGraphics(pGraphics)
bitmaps["pBMHastePlus"] := Gdip_CreateBitmap(20,1)
pGraphics := Gdip_GraphicsFromImage(bitmaps["pBMHastePlus"]), Gdip_GraphicsClear(pGraphics, 0xffeddb4c), Gdip_DeleteGraphics(pGraphics)
bitmaps["pBMOil"] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAABQAAAABBAMAAAAsvJMWAAAALVBMVEVKRDlNRjlXTTpgVDtwXjhzXzV5ZDaDaziefjutiT3Gm0LWp0XsuEv8xE/+xlCsCySdAAAAFklEQVR4AQELAPT/AO7bl1MQACRorO4cdQTqnFFEXAAAAABJRU5ErkJggg==")
bitmaps["pBMSmoothie"] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAABgAAAABBAMAAAA2gHOYAAAAMFBMVEVKRDlKRTlYTjpjVjtvXjh1YDV2YTV5YzeNcjmkgzywiz3PokTotUr0vk36w0/+xlDRVtQJAAAAGElEQVR4AQENAPL/AP7JcxAAAAACRWir3x4xBISoIvpcAAAAAElFTkSuQmCC")
bitmaps["pBMBearBrown"] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAAAwAAAABBAMAAAAYxVIKAAAAD1BMVEUwLi1STEihfVWzpZbQvKTt7OCuAAAAEklEQVR4AQEHAPj/ACJDEAE0IgLvAM1oKEJeAAAAAElFTkSuQmCC")
bitmaps["pBMBearBlack"] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAAA4AAAABBAMAAAAcMII3AAAAFVBMVEUwLi1TTD9lbHNmbXN5enW5oXHQuYJDhTsuAAAAE0lEQVR4AQEIAPf/ACNGUQAVZDIFbwFmjB55HwAAAABJRU5ErkJggg==")
bitmaps["pBMBearPanda"] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAABAAAAABBAMAAAAlVzNsAAAAGFBMVEUwLi1VU1G9u7m/vLXAvbbPzcXg3dfq6OXkYMPeAAAAFElEQVR4AQEJAPb/AENWchABJ2U0CO4B3TmcTKkAAAAASUVORK5CYII=")
bitmaps["pBMBearPolar"] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAAA4AAAABBAMAAAAcMII3AAAAElBMVEUwLi1JSUqOlZy0vMbY2dnc3NtuftTJAAAAE0lEQVR4AQEIAPf/AFVDIQASNFUFhQFVdZ1AegAAAABJRU5ErkJggg==")
bitmaps["pBMBearGummy"] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAAA4AAAABBAMAAAAcMII3AAAAFVBMVEWYprGDrKWisd+hst+ctNtFyJ4xz5uqDngAAAAAE0lEQVR4AQEIAPf/ACNAFWZRBDIFqwFmOuySwwAAAABJRU5ErkJggg==")
bitmaps["pBMBearScience"] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAAA4AAAABBAMAAAAcMII3AAAAFVBMVEUwLi1TTD+zjUy0jky8l1W5oXHevny+g95vAAAAE0lEQVR4AQEIAPf/ACNGUQAVZDIFbwFmjB55HwAAAABJRU5ErkJggg==")
bitmaps["pBMBearMother"] := Gdip_BitmapFromBase64("iVBORw0KGgoAAAANSUhEUgAAABAAAAABBAMAAAAlVzNsAAAAJFBMVEVBNRlDNxtTRid8b0avoG69r22+sG7Qw4PRw4Te0Jbk153m2Z5VNHxxAAAAFElEQVR4AQEJAPb/AFVouTECSnZVDPsCv+2QpmwAAAAASUVORK5CYII=")

offsetY := 0

Walk(n, hasteCap:=0)
{
	;hasteCap values > 0 will cause all haste values lower than it to be treated as no haste but haste values above it will be treated as the cap value.
	;In otherwords, no haste compensation up to the cap and then 100% compensation after that.
	static freq := 0, init := DllCall("QueryPerformanceFrequency", "Int64*", &freq) ; obtain frequency on first execution
	
	d := freq // 8, l := n * freq * 4 ; 4 studs in a tile
	
	d += (v := DetectMovespeed(&s, &f, hasteCap)) * (f - s)
	while (d < l)
		d += ((v + 0) + (v := DetectMovespeed(&s, &f, hasteCap)))/2 * (f - s)
}

DetectMovespeed(&s, &f, hasteCap:=0)
{
	static chdc := CreateCompatibleDC(), last_width := 0, _deinit := {}.DefineProp("__Delete", {Call: deinit}), hbm := 0, obm := 0
	DllCall("QueryPerformanceCounter", "Int64*", &s := 0)
	
	global hasty_guard, gifted_hasty, base_movespeed, buff_characters, bitmaps, offsetY
	
	; check roblox window exists
	GetRobloxClientPos()
	if (windowWidth = 0)
		return (DllCall("QueryPerformanceCounter", "Int64*", &f := 0), 10000000) ; large number to break walk loop
	
	; get screen bitmap of buff area from client window
	if (!hbm || last_width != windowWidth) {
		if (hbm)
			SelectObject(chdc, obm), DeleteObject(hbm)
		
		hbm := CreateDIBSection(windowWidth, 30, chdc), obm := SelectObject(chdc, hbm)
		last_width := windowWidth
	}
	hhdc := GetDC()
	BitBlt(chdc, 0, 0, windowWidth, 30, hhdc, windowX, windowY+offsetY+48)
	ReleaseDC(hhdc)
	pBMArea := Gdip_CreateBitmapFromHBITMAP(hbm)
	
	; find haste buffs (haste, coconut haste)
	x := 0
	haste := 0 ; initially haste is number of hastes found (since haste = coconut haste icon)
	Loop 3 ; melody, haste, coconut haste
	{
		if (Gdip_ImageSearch(pBMArea, bitmaps["pBMHaste"], &list, x, 14, , , , , 6) != 1)
			break ; no possibility of haste
		
		x := SubStr(list, 1, InStr(list, ",")-1), y := SubStr(list, InStr(list, ",")+1)
		
		if (Gdip_ImageSearch(pBMArea, bitmaps["pBMMelody"], , x+2, , x+Max(16, 2*y-24), y, 12) = 0)
		{
			haste++ ; not melody, so haste
			if (haste = 1)
				x1 := x, y1 := y ; normal haste is always leftmost image
		}
		
		x += 2*y-14 ; skip this buff on next search
	}
	
	; analyse haste stacks (haste: 0=none, 1=haste, 2=haste+coconut)
	coconut_haste := (haste = 2) ? 1 : 0
	if haste
	{
		Loop 9 ; look for each digit
		{
			if (Gdip_ImageSearch(pBMArea, buff_characters[10-A_Index], , x1+2*y1-44, Max(0, y1-18), x1+2*y1-14, y1-1, (A_Index > 4) ? 80 : 120) = 1)
			{
				haste := (A_Index = 9) ? 10 : 10 - A_Index ; haste now becomes stack number
				break
			}
			if (A_Index = 9)
				haste := 1 ; no multiplier, therefore 1x
		}
	}
	
	; find other movespeed affecting buffs (haste+, bear, oil, super smoothie)
	; the last row (27) is where the bear images are since the Beesmas 2026 update
	haste_plus := (Gdip_ImageSearch(pBMArea, bitmaps["pBMHastePlus"], , , 25, , 27, , , 2) = 1) ; SearchDirection 2 is faster for on/off
	oil := (Gdip_ImageSearch(pBMArea, bitmaps["pBMOil"], , , 25, , 28, 4, , 2) = 1)
	smoothie := (Gdip_ImageSearch(pBMArea, bitmaps["pBMSmoothie"], , , 25, , 28, 4, , 2) = 1)
	bear := 0
	for v in ["Brown","Black","Panda","Polar","Gummy","Science","Mother"]
	{
		if (Gdip_ImageSearch(pBMArea, bitmaps["pBMBear" v], , , 25, , 28, 8, , 2) = 1)
		{
			bear := 1
			break
		}
	}
	Gdip_DisposeImage(pBMArea)
	
	; use movespeed formula on obtained values
	v := ((base_movespeed + (coconut_haste ? 10 : 0) + (bear ? 4 : 0)) * (hasty_guard ? 1.1 : 1) * (gifted_hasty ? 1.15 : 1) * (1 + max(0, haste-hasteCap)*0.1) * (haste_plus ? 2 : 1) * (oil ? 1.2 : 1) * (smoothie ? 1.25 : 1))
	
	return (DllCall("QueryPerformanceCounter", "Int64*", &f := 0), v)
	deinit(*) {
		if (hbm && obm)
			SelectObject(chdc, obm)

		if (hbm)
			DeleteObject(hbm)

		if (chdc)
			DeleteDC(chdc)
	}
}
