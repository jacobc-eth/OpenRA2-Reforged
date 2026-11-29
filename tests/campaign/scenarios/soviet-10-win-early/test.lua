-- [WCD Destroyed] enables [Winner] whether or not the Battle Lab was taken: with the converted map's whole area
-- open from the start, real player units destroying the device first win the mission.

-- map.yaml Bounds 1,30,86,270 (u = (x - y) / 2, v = x + y).
InPlayableArea = function(c)
	local u, v = math.floor((c.X - c.Y) / 2), c.X + c.Y
	return u >= 1 and u < 87 and v >= 30 and v < 300
end

LandTypes = { Clear = true, Road = true, DirtRoad = true, Rough = true, Beach = true, Ore = true, Gems = true }

-- Real player units destroy the Weather Control Device: Apocalypse tanks and V3 launchers (invulnerable in
-- this test, see rules.yaml) on open ground 7-11 cells from it, ordered to attack it.
StrikeWCD = function()
	RVTest.Expect(InPlayableArea(WCD.Location), "Weather Control Device inside the playable area")
	local centre = CPos.New(WCD.Location.X + 1, WCD.Location.Y + 1)
	Actor.Create("camera.10c0", true, { Owner = USSR, Location = centre })
	Trigger.OnKilled(WCD, function(self, killer)
		WCDKiller = killer and killer.Owner.InternalName or "?"
		RVTest.Log("Weather Control Device destroyed by " .. (killer and killer.Type or "?") .. " of " .. WCDKiller)
	end)
	local spots = { }
	for dy = -11, 11 do
		for dx = -11, 11 do
			local d = math.max(math.abs(dx), math.abs(dy))
			local cell = CPos.New(centre.X + dx, centre.Y + dy)
			if #spots < 6 and d >= 7 and d <= 11 and InPlayableArea(cell) and LandTypes[Map.TerrainType(cell)]
				and #RA2.ActorsNear(cell, 3, function(a) return a.HasProperty("StartBuildingRepairs") or RA2.IsBridgeSection(a) end) == 0
				and #RA2.ActorsNear(cell, 1) == 0 then
				spots[#spots + 1] = cell
			end
		end
	end
	RVTest.Expect(#spots > 0, "open ground near the device")
	if RVTest.Done then return end
	Strikers = { }
	for i, cell in ipairs(spots) do
		local u = Actor.Create(i % 2 == 0 and "v3" or "apoc", true, { Owner = USSR, Location = cell })
		u.Attack(WCD, true, true)
		Strikers[#Strikers + 1] = u
		RVTest.Log(u.Type .. " at " .. cell.X .. "," .. cell.Y)
	end
end

RVTest.Setup = function()
	Trigger.OnPlayerLost(USSR, function() RVTest.Fail("player lost") end)
	Trigger.OnPlayerWon(USSR, function()
		if WCDKiller ~= "Player" then return RVTest.Fail("won, but the device was not destroyed by the player (" .. tostring(WCDKiller) .. ")") end
		RVTest.Pass("mission won by destroying the device first (lab captured: " .. tostring(LabCaptured or false) .. ")")
	end)
	RVTest.WaitFor("MCV ashore", 90, function()
		local mcv = USSR.GetActorsByType("smcv")[1]
		return mcv ~= nil and mcv.IsInWorld
	end, function()
		StrikeWCD()
		RVTest.After(240, function() RVTest.Fail("no victory 240s after the strike") end)
	end)
end
