-- Plays the Soviet 02 trigger chain to victory: the landing waves, radar hand-over, Vladimir's barrage,
-- the MCV landing after the beach pillbox falls, the base completing Objective 1, the American AI teams,
-- the inland attack, Vladimir's charge and ambush with the free submarines, the movies/hints, a captured
-- German refinery's crate, the Construction Yard's fire sale and the win once every enemy is gone.

local Landed = { easy = 26, normal = 26, hard = 16 }
local Subs = { easy = 10, normal = 4, hard = 4 }

local function near(cell, x, y) return CPos.New(cell.X + x, cell.Y + y) end

RVTest.Setup = function()
	RVTest.Expect(Vlad ~= nil, "Vladimir's Dreadnought (vlad) found")
	RVTest.Expect(#RA2.Tagged("Land the MCV") == 1, "the landing pillbox is tagged")
	RVTest.Expect(#RA2.Tagged("End Mission") == 1, "the American Construction Yard is tagged")
	RVTest.Expect(RA2Data.Strings["mission:sov02a"] ~= nil, "objective text exported from ra2.csf")
	RVTest.Expect(RA2Data.Speech["eva_enemyfleetdetected"] ~= nil, "EVA lines exported from eva.ini")
	RVTest.Expect(RA2Data.CellTags["USA 1st Attack"] ~= nil and RA2Data.CellTags["Player's Time has Run Out"] ~= nil, "line cell tags")
	if RVTest.Done then return end

	Trigger.OnPlayerLost(USSR, function() RVTest.Fail("player lost") end)
	-- The German refinery whose capture gives a crate must survive until the test captures it.
	Utils.Do(RA2.Tagged("Secret Crate CV"), function(r)
		Trigger.OnKilled(r, function(self, killer)
			if r.Owner == USSR then return end
			RVTest.Fail("the German refinery (Secret Crate CV) was destroyed by " .. (killer and (killer.Type .. "@" .. killer.Owner.Name) or "?"))
		end)
	end)
	Trigger.OnPlayerWon(USSR, function()
		RVTest.Expect(USSR.IsObjectiveCompleted(LandingObjective), "objective 1 completed")
		RVTest.Expect(USSR.IsObjectiveCompleted(DestroyObjective), "objective 2 completed")
		RVTest.Pass("mission won")
	end)

	RVTest.WaitFor("every landing wave ashore (" .. Landed[Difficulty] .. " units)", 60,
		function() return (LandedUnits or 0) >= Landed[Difficulty] and TransportsUnloaded end, function()
		RVTest.Expect(#USSR.GetActorsByType("naradr") == 1, "the radar on the hill is handed over")
		RVTest.WaitFor("transports turned back", 60, function() return #Africans.GetActorsByType("sapc") == 0 and #USSR.GetActorsByType("sapc") == 0 end, function() end)
		RVTest.WaitFor("Vladimir shells the beach", 30, function() return (VladShots or 0) >= 1 end, TestMCV)
	end)
end

TestMCV = function()
	local pillbox = RA2.Tagged("Land the MCV")[1]
	RVTest.After(30, function()
		if pillbox and not pillbox.IsDead then pillbox.Kill() end
	end)
	RVTest.WaitFor("MCV landed and handed over", 120, function() return MCVLanded and MCV and MCV.Owner == USSR end, function()
		MCV.Deploy()
		RVTest.WaitFor("Construction Yard: objective 1 done, objective 2 given", 30, function()
			return BaseBuilt and DestroyObjective ~= nil and USSR.IsObjectiveCompleted(LandingObjective)
		end, TestAmerica)
	end)
end

TestAmerica = function()
	local cy = USSR.GetActorsByType("nacnst")[1]
	local c = cy.Location
	Actor.Create("napowr", true, { Owner = USSR, Location = near(c, 3, -3) })
	Actor.Create("nahand", true, { Owner = USSR, Location = near(c, -3, -3) })
	RVTest.WaitFor("fleet detected warning", 10, function() return FleetDetected end, function()
		RVTest.WaitFor("the Americans launch AI teams", 150, function() return AmericaStarted and (TeamsLaunched or 0) >= 1 end, function()
			local line = RA2Data.CellTags["USA 1st Attack"][1]
			Actor.Create("e2", true, { Owner = USSR, Location = CPos.New(line.X - 1, line.Y) })
			RVTest.WaitFor("two Grizzlies sent inland", 10, function() return FirstAttack ~= nil and #FirstAttack == 2 end, TestVladimir)
		end)
	end)
end

TestVladimir = function()
	RVTest.Expect(not VladCharging, "Vladimir waits for the player")
	Actor.Create("narefn", true, { Owner = USSR, Location = CPos.New(USSR.GetActorsByType("nacnst")[1].Location.X + 4, USSR.GetActorsByType("nacnst")[1].Location.Y + 2) })
	RVTest.WaitFor("build-a-fleet movie on the first refinery", 10, function() return FleetMovie end, function() end)
	local yard = Actor.Create("nayard", true, { Owner = USSR, Location = RA2.WP(10) })
	RVTest.WaitFor("submarine hint", 15, function() return SubHint end, function() end)
	-- "Player has built sub"
	Actor.Create("sub", true, { Owner = USSR, Location = WaterEdge(55) })
	RVTest.WaitFor("Vladimir charges", 10, function() return VladCharging end, function()
		RVTest.WaitFor("the fleet ambushes Vladimir", 240, function() return VladAmbushedDone end, function()
			RVTest.WaitFor(Subs[Difficulty] .. " free submarines", 60, function()
				return FreeSubs ~= nil and #FreeSubs == Subs[Difficulty] and FreeSubs[1].Owner == USSR
			end, function()
				RVTest.WaitFor("Vladimir flees the battlefield", 300, function() return VladFled and Vlad.IsDead end, TestRefinery)
			end)
		end)
	end)
end

TestRefinery = function()
	local refinery = RA2.Tagged("Secret Crate CV")[1]
	refinery.Owner = USSR
	RVTest.WaitFor("crate for the captured refinery", 10, function() return (CapturedRefineries or 0) >= 1 end, TestTroops)
end

-- [Send in More Troops!] (Easy/Normal): 14 units lost bring ten paratroopers (maybe already, in the fighting).
TestTroops = function()
	-- Losses only count when an enemy kills them: walk 14 Conscripts into the Grizzly park.
	for i = 1, 14 do
		Actor.Create("e2", true, { Owner = USSR, Location = RA2.WP(31) })
	end
	RVTest.WaitFor("14 units lost", 60, function() return USSR.UnitsLost >= 14 end, function()
		if Difficulty == "hard" then
			RVTest.After(10, function()
				RVTest.Expect(not MoreTroops, "no paratroopers on Hard")
				TestEnd()
			end)
			return
		end
		RVTest.WaitFor("ten paratroopers after 14 losses", 60, function() return MoreTroops and (MoreTroopsLanded or 0) >= 10 end, TestEnd)
	end)
end

TestEnd = function()
	local cy = RA2.Tagged("End Mission")[1]
	cy.Kill()
	RVTest.WaitFor("fire sale", 10, function() return FireSale end, function()
		RVTest.After(8, function()
			Utils.Do({ America, Germans }, function(p)
				Utils.Do(p.GetActors(), function(a)
					if not a.IsDead and a.HasProperty("Health") then a.Kill() end
				end)
			end)
			RVTest.WaitFor("victory", 40, function() return Won end, function() end)
		end)
	end)
end
