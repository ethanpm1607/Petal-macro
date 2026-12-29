; AI Gather: the part that walks. It runs inside Petal's walk script (nm_createWalk), so it uses its keys and its speed.
; It asks gather.py where the next token is, walks a little, looks again and corrects. Always inside the field and near the sprinkler.
AiMem() {
	static p := 0
	if !p && (h := DllCall("OpenFileMapping", "UInt", 6, "Int", 0, "Str", "Local\PetalAIGather", "Ptr"))
		p := DllCall("MapViewOfFile", "Ptr", h, "UInt", 6, "UInt", 0, "UInt", 0, "UPtr", 0, "Ptr")
	return p
}
AiGet(i) => (p := AiMem()) ? NumGet(p, i * 4, "Int") : 0
AiSet(i, v) => (p := AiMem()) ? NumPut("Int", Round(v), p, i * 4) : 0
AiAlive() => (AiGet(0) = 0x4149) && (AiGet(2) = 1) && (((A_TickCount & 0x7FFFFFFF) - AiGet(1)) & 0x7FFFFFFF) < 1500
AiNow() {
	static f := (DllCall("QueryPerformanceFrequency", "Int64*", &q := 0), q)
	DllCall("QueryPerformanceCounter", "Int64*", &c := 0)
	return c / f
}
AiSpeed() { ; studs per second, with the buffs you have now
	if !aiNewWalk
		return aiBase
	v := %"DetectMovespeed"%(&s, &f)
	return (v > 200) ? aiBase : v
}
AiKeys(x := 0, y := 0) { ; holds only the keys it needs, so it does not stop between tokens
	static now := Map()
	want := Map()
	if x
		want[(x > 0) ? RightKey : LeftKey] := 1
	if y
		want[(y > 0) ? FwdKey : BackKey] := 1
	s := ""
	for k in now
		if !want.Has(k)
			s .= "{" k " up}"
	for k in want
		if !now.Has(k)
			s .= "{" k " down}"
	if (s != "")
		Send s
	now := want
}
AiInside(x, y) { ; is this place inside the field? x, y in tiles from the sprinkler, as the camera sees them
	a := AiGet(24) * 0.01745329, u := x * Cos(a) - y * Sin(a), w := x * Sin(a) + y * Cos(a)
	return (u >= AiGet(19) / 1000) && (u <= AiGet(20) / 1000) && (w >= AiGet(21) / 1000) && (w <= AiGet(22) / 1000)
}
; returns 1 = it is back at the sprinkler. With no tokens around it waits under the balloons, and keeps looking. 0 = the AI does not answer: use the normal pattern
AiCycle(top := 14000) {
	if !AiAlive()
		return 0
	x := y := gx := gy := ax := ay := ox := oy := nx2 := ny2 := 0.0, goal := asked := stay := got := kx := ky := after := pickAt := 0, fails := 0
	AiSet(25, 0), AiSet(23, 0), AiSet(52, 0), AiSet(53, 0)
	start := seenAt := A_TickCount, askAt := start - 100, last := AiNow(), v := AiSpeed(), n := AiGet(32), home := 0, scan := 0, look := [[0, 0], [0, -2], [2, 0], [0, 2], [-2, 0]]
	Loop {
		; where it is now
		t := AiNow(), d := Min(t - last, 0.15) * v / 4 * ((kx && ky) ? 0.70710678 : 1), last := t
		x += d * kx, y += d * ky, v := AiSpeed(), tick := A_TickCount
		; the round ends when it is close to its place and has nothing in its hands, so it does not leave a token half way
		if (AiGet(23) = 1) || (tick - start > top + 5000) || ((tick - start > top) && (goal != 1) && (Abs(x) < 1.5) && (Abs(y) < 1.5))
			home := 1
		if asked && (AiGet(32) = n) { ; the answer: from where it was when it asked
			asked := 0, c := AiGet(38) / 1000, e := AiGet(39) / 1000 ; it was not where it thought: it saw the edges of the field
			if c || e {
				x += c, y += e, ax += c, ay += e, ox += c, oy += e
				if (goal = 1) && !home
					gx += c, gy += e
				nx2 += c, ny2 += e
			}
			if !home {
				tx := ax + AiGet(34) / 1000, ty := ay + AiGet(35) / 1000
				if AiGet(33) && ((askAt > pickAt) || (Abs(tx - ox) > 0.9) || (Abs(ty - oy) > 0.9)) { ; a photo from before the last pick can still show that token
					gx := tx, gy := ty, wait := AiGet(36), goal := 1, scan := 0, seenAt := tick
					if (after := AiGet(46))
						nx2 := ax + AiGet(47) / 1000, ny2 := ay + AiGet(48) / 1000
				}
				else if (goal != 3) && (askAt > pickAt)
					goal := after := 0
			}
		}
		if !asked && !fails && (tick - askAt >= 50) ; looks up to 20 times a second, also while it walks
			ax := x, ay := y, AiSet(17, x * 1000), AiSet(18, y * 1000), AiSet(26, v * 100), n := Mod(n, 1000000) + 1, AiSet(16, n), asked := 1, askAt := tick
		if asked && (tick - askAt > 900) { ; the AI does not answer: it goes back to the sprinkler and does not ask again in this round
			AiKeys(), kx := ky := 0 ; the keys are up now, so the way home has to press them again
			home := fails := 1, asked := 0, askAt := tick
		}
		if !home && !goal && (tick >= stay) && (tick - seenAt > (scan = 0 ? 120 : scan = 1 ? 1500 : 250)) { ; nothing to pick: waits under the balloons. After a moment it takes a small walk, and keeps looking
			bx := AiGet(52) / 1000, by := AiGet(53) / 1000
			while (++scan <= look.Length) && !AiInside(bx + look[scan][1], by + look[scan][2])
				continue
			if (scan <= look.Length)
				gx := bx + look[scan][1], gy := by + look[scan][2], wait := 0, goal := 3
			else
				scan := 0, seenAt := tick
		}
		if home
			gx := gy := 0.0, goal := 1, wait := 0
		rx := goal ? gx - x : 0, ry := goal ? gy - y : 0
		near := Max((goal = 1) && !home && !wait ? 0.35 : 0.22, v / 4 * 0.03) ; it picks a token by touching it: no need to stand right on it
		nx := (Abs(rx) > near) ? (rx > 0 ? 1 : -1) : 0, ny := (Abs(ry) > near) ? (ry > 0 ? 1 : -1) : 0
		if (tick < stay) && !home
			nx := ny := 0
		if goal && !nx && !ny && ((tick >= stay) || home) { ; it is there
			if home
				break
			if (goal = 3)
				goal := 0, seenAt := tick
			else {
				scan := 0, got++, AiSet(50, gx * 1000), AiSet(51, gy * 1000), AiSet(25, got)
				ox := gx, oy := gy, pickAt := tick, stay := tick + wait, goal := 0, seenAt := stay
				if after ; it goes on to the next one without stopping. The next photo corrects it
					gx := nx2, gy := ny2, wait := 0, goal := 1, after := 0
				if !wait
					continue
			}
		}
		if (nx != kx || ny != ky)
			AiKeys(nx, ny), kx := nx, ky := ny
		if home && (tick - start > top + 10000)
			break
		Sleep 1
	}
	AiKeys()
	return !fails
}
