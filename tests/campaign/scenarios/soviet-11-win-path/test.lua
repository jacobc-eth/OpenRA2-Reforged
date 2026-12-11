-- Plays the Soviet 11 trigger chain to victory: the Kirovs take position and the MCV deploys, control comes
-- online, crates and the easter egg, the reinforcements arrive (moved up from 7:30), a Nuclear Missile Silo
-- brings Yuri's Kirov armada (size by difficulty) and again after the Kirov timer, losing the silo stops them,
-- and real Apocalypse tanks ordered to attack the Kremlin damage it; destroying it wins.
Schedule.Reinforcements = 40
Schedule.KirovTimer = 30

RVTest.Setup = function()
	RVTest.Expect(Kremlin ~= nil and Kremlin.Type == "carus03", "Kremlin found")
	RVTest.Expect(Kremlin.MaxHealth == 120000, "Kremlin strength from the map (" .. tostring(Kremlin.MaxHealth) .. ")")
	RVTest.Expect(RA2Data.Strings["mission:sov11a"] ~= nil, "objective text exported from ra2.csf")
	RVTest.Expect(RA2Data.Speech["mis_s11_sofiastopyuri"] ~= nil, "Sofia's lines exported from eva.ini")
	RVTest.Expect(#USSR.GetActorsByType("zep") == 2, "two Kirovs at the start")
	if RVTest.Done then return end

	Trigger.OnPlayerLost(USSR, function() RVTest.Fail("player lost") end)
	Trigger.OnPlayerWon(USSR, function()
		if not KremlinDestroyed then return RVTest.Fail("won before the Kremlin fell") end
		RVTest.Pass("mission won (Kirov waves " .. KirovWavesSent .. ", AI teams " .. tostring(AITeamsBuilt or 0) .. ")")
	end)

	RVTest.After(2, function()
		local crates = Utils.Where(Map.ActorsInWorld, function(a) return string.sub(a.Type, 1, 5) == "crate" end)
		RVTest.Expect(#crates == 5, "five crates (" .. #crates .. ")")
		RVTest.EnterCellTag("Secret", USSR)
	end)

	RVTest.WaitFor("MCV deployed", 40, function() return #USSR.GetActorsByType("nacnst") > 0 end, function()
		RVTest.WaitFor("battlefield control online", 10, function() return ControlOnline end, function()
			local kirovs = USSR.GetActorsByType("zep")
			local near = Utils.Where(kirovs, function(k)
				return Utils.Any({ 44, 45 }, function(n) return math.abs(k.Location.X - RA2.WP(n).X) + math.abs(k.Location.Y - RA2.WP(n).Y) <= 3 end)
			end)
			RVTest.Expect(#near == 2, "Kirovs at their posts (" .. #near .. ")")
			Reinforce()
		end)
	end)
end

Reinforce = function()
	RVTest.WaitFor("reinforcements", 40, function() return ReinforcementTeam ~= nil end, function()
		RVTest.Expect(#ReinforcementTeam == 7, "2 V3s, an Apocalypse and 4 Terror Drones (" .. #ReinforcementTeam .. ")")
		Silo = Actor.Create("namisl", true, { Owner = USSR, Location = RA2.WP(99) + CVec.New(6, 4) })
		local expected = #KirovWaves[Difficulty]
		RVTest.WaitFor("Kirov armada", 30, function() return KirovWavesSent >= 1 end, function()
			RVTest.Expect(#YuriHouse.GetActorsByType("zep") == expected, expected .. " enemy Kirovs (" .. #YuriHouse.GetActorsByType("zep") .. ")")
			RVTest.WaitFor("second armada after the Kirov timer", 50, function() return KirovWavesSent >= 2 end, function()
				Silo.Kill()
				local sent = KirovWavesSent
				RVTest.After(50, function()
					RVTest.Expect(KirovWavesSent == sent, "no armadas without the silo")
					AttackKremlin()
				end)
			end)
		end)
	end)
end

-- The Kremlin is inside the map, and a player's tanks can target and damage it with an ordinary attack order.
-- (Shortcut: Yuri's barracks, Cloning Vats, every Yuri and the enemies round the Kremlin are removed so mind
-- control doesn't take the tanks. They start in the Kremlin's east gateway.)
AttackKremlin = function()
	local k = Kremlin.Location
	Utils.Do(YuriHouse.GetActorsByTypes({ "nahand", "naclon" }), function(a) a.Kill() end)
	Utils.Do(Map.ActorsInWorld, function(a)
		if a.IsDead or not a.HasProperty("Move") then return end
		if a.Type == "yuri" then return a.Kill() end
		if a.Owner ~= YuriHouse and a.Owner ~= Occupied1 and a.Owner ~= Occupied2 then return end
		if math.abs(a.Location.X - k.X) <= 20 and math.abs(a.Location.Y - k.Y) <= 20 then a.Kill() end
	end)
	Actor.Create("camera.10c0", true, { Owner = USSR, Location = k })
	local tanks = { }
	for i = 1, 4 do
		tanks[i] = Actor.Create("apoc", true, { Owner = USSR, Location = ({ CPos.New(63, -9), CPos.New(63, -7), CPos.New(65, -9), CPos.New(65, -7) })[i] })
	end
	RVTest.After(1, function()
		RVTest.Expect(tanks[1].CanTarget(Kremlin), "an Apocalypse can target the Kremlin")
		if RVTest.Done then return end
		Utils.Do(tanks, function(t) t.Attack(Kremlin) end)
		local start = Kremlin.Health
		RVTest.After(120, function()
			Utils.Do(tanks, function(t)
				RVTest.Log("tank " .. tostring(t.Location) .. " owner " .. t.Owner.InternalName .. (t.IsIdle and " idle" or " busy"))
			end)
		end)
		RVTest.WaitFor("the tanks damage the Kremlin", 240, function() return Kremlin.IsDead or Kremlin.Health < start * 0.9 end, function()
			RVTest.Log("Kremlin at " .. (Kremlin.IsDead and 0 or math.floor(Kremlin.Health * 100 / Kremlin.MaxHealth)) .. "%")
			if not Kremlin.IsDead then Kremlin.Kill() end
			RVTest.WaitFor("victory", 30, function() return false end, function() end)
		end)
	end)
end
