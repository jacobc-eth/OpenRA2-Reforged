-- Plays the Allied 07 trigger chain to victory: the intro, the Dreadnoughts shelling Niihau and its defenders'
-- reaction, the Pearl Harbor raid, the outpost's fall and the Soviet landings, the MCV deploying and the base
-- growing node by node, the AI teams and paratroopers, the Nuclear Missile Silo firing, the Honolulu panic,
-- then fire sale and the destruction of every Soviet building.
-- Player units and buildings are invulnerable here (rules.yaml) so the test checks logic, not combat.

Schedule.IntroAegis = 3
Schedule.IntroCarrier = 3
Schedule.IntroOnline = 3
Schedule.JustDie = 20
Schedule.ObjectiveStatement = 5
Schedule.FiresaleEnabler = 20
Schedule.NukeCharge = 20
BaseBuildRate = { easy = 1, normal = 1, hard = 1 }
TeamInterval = { easy = 15, normal = 15, hard = 15 }

RVTest.Setup = function()
	RVTest.Expect(RA2Data.Strings["mission:all07a1"] ~= nil, "objective text exported from ra2.csf")
	RVTest.Expect(RA2Data.Speech["mis_a7_evaniihaufallen"] ~= nil, "EVA lines exported from eva.ini")
	RVTest.Expect(#RA2.Tagged("Niihau Defenders") == 4, "the outpost's four Patriots tagged")
	RVTest.Expect(#ForwardTeam == 3, "the forward team recruited")
	if RVTest.Done then return end

	Trigger.OnPlayerLost(Allies, function() RVTest.Fail("player lost") end)
	Trigger.OnPlayerWon(Allies, function()
		RVTest.Pass("mission won (base nodes built " .. tostring(BaseBuilt) .. ", AI teams " .. tostring(AITeamsBuilt) .. ": "
			.. table.concat(AITeamLog or { }, ", ") .. "; landings " .. tostring(Landings) .. ", paradrops " .. tostring(Paradrops)
			.. ", nukes " .. tostring(NukesFired) .. ")")
	end)

	RVTest.WaitFor("intro done", 30, function() return IntroDone end, function() end)
	RVTest.WaitFor("Dreadnoughts shell Niihau", 80, function() return NiihauShelled end, function()
		RVTest.Expect(#Softeners == 6, "six Dreadnoughts (got " .. #Softeners .. ")")
		RVTest.WaitFor("Niihau's defenders react", 90, function() return NiihauDefending end, function()
			RVTest.WaitFor("sea scorpions and subs join", 20, function() return SoftenerSubs ~= nil and #SoftenerSubs == 2 end, function() end)
			RVTest.WaitFor("the outpost's last stand", 30, function() return JustDied end, function()
				-- Speed things up: the rest of the outpost falls now.
				Utils.Do(Niihau.GetActors(), function(a) if a.HasProperty("Health") and not a.IsDead then a.Kill() end end)
				RVTest.WaitFor("Niihau falls, troops land", 10, function() return NiihauFell and NiihauTaken end, BaseUp)
			end)
		end)
	end)
	RVTest.WaitFor("Pearl Harbor raid", 100, function() return PearlRaided end, function()
		RVTest.After(30, function()
			RVTest.Log("Pearl raiders: " .. #PearlFleet)
			RVTest.Expect(#PearlFleet == 11, "the raid's 11 ships (got " .. #PearlFleet .. ")")
		end)
	end)
end

BaseUp = function()
	RVTest.WaitFor("objective given", 30, function() return SovietObjective ~= nil end, function() end)
	RVTest.WaitFor("the MCV deploys on Niihau", 150, function() return BaseStarted end, function()
		RVTest.WaitFor("Niihau invaders patrol", 30, function() return NiihauInvaders1 ~= nil and NiihauInvaders2 ~= nil end, function() end)
		RVTest.WaitFor("paratroopers", 120, function() return (Paradrops or 0) >= 1 end, function() end)
		RVTest.WaitFor("Niihau patrol (refinery built)", 120, function() return NiihauPatrol ~= nil end, function() end)
		RVTest.EnterCellTag("Honolulu Area Panic", BadGuy1, "e2")
		RVTest.WaitFor("Honolulu panics", 5, function() return HonoluluPanicked ~= nil end, function()
			RVTest.Log("panicking civilians: " .. #HonoluluPanicked)
		end)
		RVTest.After(200, function() RVTest.Log("base log: " .. table.concat(BaseLog or { }, " ")) end)
		RVTest.WaitFor("the whole base is built", 300, function() return BaseComplete end, function()
			RVTest.Log("base built after " .. BaseBuilt .. " placements, silos " .. #BadGuy1.GetActorsByType("namisl"))
			RVTest.WaitFor("the silo fires", 60, function() return (NukesFired or 0) >= 1 end, function()
				RVTest.WaitFor("AI teams", 200, function() return (AITeamsBuilt or 0) >= 3 end, Finale)
			end)
		end)
	end)
end

Finale = function()
	-- Every base node is inside the playable area, and real player tanks landed on Niihau destroy the
	-- Construction Yard.
	RVTest.Expect(Utils.All(BaseNodes, function(n) return InBounds(NodeCell(n[2], n[3])) end), "all base nodes in bounds")
	local yard = BadGuy1.GetActorsByType("nacnst")[1]
	local tanks = { }
	for i = 1, 4 do
		tanks[i] = Actor.Create("mtnk", true, { Owner = Allies, Location = CPos.New(RA2.WP(49).X + i - 2, RA2.WP(49).Y - 1) })
		tanks[i].Attack(yard, true, true)
	end
	RVTest.WaitFor("Grizzlies destroy the Construction Yard", 150, function() return yard.IsDead end, function()
		Utils.Do(BadGuy1.GetActorsByTypes({ "nahand", "naweap", "nayard" }), function(a) a.Kill() end)
		RVTest.WaitFor("fire sale", 10, function() return FireSold end, function()
			local sweep
			sweep = function()
				if RVTest.Done then return end
				Utils.Do(BadGuy1.GetActors(), function(a)
					if not a.IsDead and a.HasProperty("StartBuildingRepairs") then a.Kill() end
				end)
				Trigger.AfterDelay(DateTime.Seconds(2), sweep)
			end
			sweep()
			RVTest.After(40, function() RVTest.Fail("no victory 40 s after the base fell") end)
		end)
	end)
end
