-- Plays the Soviet 10 trigger chain to victory: the landing, Sofia's tour, the objective once ashore, the
-- beach base's counter-attack, the harassment waves (Normal/Hard), the bonuses, capturing the Battle Lab,
-- the (shortened) Weather Storm countdown with its lightning, the device coming online, and real player
-- units destroying it.
Schedule.Harass1 = 70
Schedule.Harass2 = 20
Schedule.Harass3 = 20
Schedule.Harass4 = 20
Schedule.Harass5 = 20
Schedule.StormTimer = 40
Schedule.StormMovie = 35
Schedule.Zofia5 = 10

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
	RVTest.Expect(RA2Data.Strings["mission:sov10a"] ~= nil, "objective text exported from ra2.csf")
	RVTest.Expect(RA2Data.Speech["mis_s10_sofia1"] ~= nil, "Sofia's lines exported from eva.ini")
	RVTest.Expect(BattleLab ~= nil and BattleLab.Type == "gatech", "Battle Lab found")
	if RVTest.Done then return end

	Trigger.OnPlayerLost(USSR, function() RVTest.Fail("player lost") end)
	Trigger.OnPlayerWon(USSR, function()
		if not LabCaptured or not WCDDown then return RVTest.Fail("won too early") end
		if WCDKiller ~= "Player" then return RVTest.Fail("device not destroyed by the player's units (" .. tostring(WCDKiller) .. ")") end
		RVTest.Pass("mission won (AI teams " .. tostring(AITeamsBuilt or 0) .. ", harass teams " .. tostring(HarassTeams or 0) .. ", storms " .. tostring(Storms or 0) .. ")")
	end)

	RVTest.WaitFor("MCV ashore", 90, function()
		local mcv = USSR.GetActorsByType("smcv")[1]
		return mcv ~= nil and mcv.IsInWorld and #USSR.GetActorsByType("htnk") == 2 and #USSR.GetActorsByType("e2") == 4
	end, function()
		RVTest.EnterCellTag("Landed", USSR, "e2")
		RVTest.WaitFor("Objective 1", 10, function() return LabObjective ~= nil end, function()
			Bonuses()
		end)
	end)
end

Bonuses = function()
	Actor.Create("camera.10c0", true, { Owner = USSR, Location = BonusShip.Location })
	Actor.Create("camera.10c0", true, { Owner = USSR, Location = BonusPsiCorps.Location })
	Utils.Do(RA2.Tagged("Beach Hotel Bonus"), function(h) h.Kill() end)
	RVTest.WaitFor("bonus Dreadnought and Psi-Corps join", 10, function() return BonusShipJoined and BonusPsiJoined end, function()
		RVTest.Expect(BonusShip.Owner == USSR and BonusPsiCorps.Owner == USSR, "bonus units are the player's")
		RVTest.WaitFor("hotel crate", 5, function() return HotelCrate ~= nil end, CounterAttack)
	end)
end

CounterAttack = function()
	local target = RA2.Tagged("Allied 1 Counter Attack")[1]
	local tank = Actor.Create("htnk", true, { Owner = USSR, Location = CPos.New(target.Location.X - 3, target.Location.Y + 3) })
	tank.Attack(target, true, true)
	RVTest.WaitFor("beach base counter-attack", 30, function() return BG1CounterAttack end, function()
		RVTest.WaitFor("beach base AI running", 5, function() return BG1Started end, function()
			if Difficulty == "easy" then return CaptureLab() end
			RVTest.WaitFor("harassment waves", 150, function() return (HarassTeams or 0) >= 4 end, CaptureLab)
		end)
	end)
end

CaptureLab = function()
	BattleLab.Owner = USSR
	RVTest.WaitFor("lab captured", 5, function() return LabCaptured end, function()
		RVTest.Expect(USSR.IsObjectiveCompleted(LabObjective), "Objective 1 complete")
		RVTest.Expect(WCDObjective ~= nil, "Objective 2 added")
		RVTest.WaitFor("storm countdown", 30, function() return StormTimerRunning end, function()
			RVTest.WaitFor("storm breaks", 60, function() return StormBroke end, function()
				RVTest.Expect((Storms or 0) >= 1, "lightning storm")
				RVTest.WaitFor("device online for the Weather Control base", 15, function() return WCDOnline end, function()
					RVTest.WaitFor("Weather Control base AI", 20, function() return BG3Started end, function()
						StrikeWCD()
						RVTest.WaitFor("victory", 240, function() return false end, function() end)
					end)
				end)
			end)
		end)
	end)
end
