--[[
   Copyright (c) The OpenRA Developers and Contributors
   This file is part of OpenRA, which is free software. It is made
   available to you under the terms of the GNU General Public License
   as published by the Free Software Foundation, either version 3 of
   the License, or (at your option) any later version. For more
   information, see COPYING.
]]

-- Red Alert 2, Soviet mission 1: "Operation: Red Dawn" (Washington D.C.).
-- A Lua re-implementation of the original map triggers (SOV01T.MAP). Map, briefing, text and speech are
-- converted from the player's own game files at startup; see ra2-campaign.lua and campaign/ra2/missions.yaml.
--
-- Flow (original trigger names in brackets):
--  1. Three planes drop 21 Conscripts [Reinforcements]; the MCV rolls to its site and deploys [Soviet MCV].
--  2. Objective: destroy the Pentagon, all four of its wings [Enable Objective 1, Pentagon 1-4, Win Condition 1].
--  3. Walking into key areas brings paratrooper reinforcements [Reinforcements 1-7]; capturing the airport
--     with an Engineer brings more [Tech Building 1, Airport Captured]; a hidden transport with Rhino tanks
--     defects to you [Secret Transport]; attacking the Pentagon brings the final wave and two Rhino squads
--     [Force Reinforcements 7, Reinforcements 7].
--  4. The Americans patrol and, on Normal/Hard, build GIs and counter-attack [Start Patrols, Begin Production];
--     angry GIs rush out of each destroyed Pentagon wing [Angry GI's 1-4].
--  5. Both bridges are down; Engineers repair them at the bridge huts [Break Bridge, Bridge Audio].
--  Losing every unit and building fails the mission [Enable Mission Fail].

AttackGroupSize = { easy = 0, normal = 3, hard = 5 }
AttackDelay = { easy = 0, normal = 8, hard = 4 }

PentagonTypes = { "cawa2a", "cawa2b", "cawa2c", "cawa2d" }

-- Crate spawned where a marked car is destroyed [Create Crate 1-8 / 1b-8b], and its hint cell [CrateHint1-10].
CrateDrops = { ["Create Crate 1"] = 43, ["Create Crate 2"] = 44, ["Create Crate 3"] = 69, ["Create Crate 4"] = 23,
	["Create Crate 5"] = 68, ["Create Crate 6"] = 26, ["Create Crate 7"] = 76, ["Create Crate 8"] = 71 }

-- Original labels used by this mission (the importer exports exactly the quoted names it finds):
-- "MISSION:Sov01a" "MISSION:Sov1b" "MISSION:Sov1c" "MISSION:Sov1e" "MISSION:Sov1g" "MISSION:Sov1h"
-- "MISSION:All01q" "MISSION:All01o" "MISSION:All01p" "MISSION:All01s" "MISSION:Sov11k" "MISSION:Sov11f"
-- "Mis_S1_SofiaCrushPentagon" "Mis_S1_SofiaRepairBridge" "Mis_S1_SofiaReinforcements" "Mis_S1_SofiaUrbanHint"
-- "Mis_S1_SofiaDestroyPentagon" "Mis_S1_SofiaVictorySpeech" "Mis_S1_SofiaBuildPower" "Mis_S1_SofiaAirportHint1"
-- "Mis_S1_SofiaAirportHint2" "Unit_Sofia_Engineer" "Unit_Sofia_GI" "EVA_EnemyInfantryBattalionDetected"
-- "CivAllFear" "CivSovFear" "HealCrate"

WorldLoaded = function()
	USSR = Player.GetPlayer("Player")
	America = Player.GetPlayer("BadGuy1")
	GIs = Player.GetPlayer("BadGuy2")
	Civilians = Player.GetPlayer("Civilian1")
	Comrades = Player.GetPlayer("Other3")
	Neutral = Player.GetPlayer("Neutral")

	RA2.InitPlayer(USSR)
	Difficulty = Difficulty or "normal"

	MCV = USSR.GetActorsByType("smcv")[1]
	Pentagon = Civilians.GetActorsByTypes(PentagonTypes)
	RA2.FocusCamera(MCV.CenterPosition)

	SetupIntro()
	SetupPentagon()
	SetupReinforcements()
	SetupAmerica()
	SetupHints()
	SetupFailure()
end

-- [Lock Input], [Play Nuke Siren], [Reveal Iwo Jima], [Reinforcements], [Enable Panics], [Start Scroll],
-- [Unlock Input 1/2], [Enable Objective 1], [Soviet MCV]
SetupIntro = function()
	RA2.Speech("EVA_EstablishBattlefieldControl")
	RA2.Reveal(32)
	RA2.Message("MISSION:Sov1h")
	Trigger.AfterDelay(DateTime.Seconds(5), function() RA2.Sound("NukeSiren") end)

	Trigger.AfterDelay(DateTime.Seconds(10), function()
		Utils.Do({ 19, 20, 21 }, function(n)
			RA2.Paradrop(USSR, { "e2", "e2", "e2", "e2", "e2", "e2", "e2" }, RA2.WP(n))
		end)
	end)

	Trigger.AfterDelay(DateTime.Seconds(17), function()
		RA2.Sound("NukeSiren")
		RA2.Sound("CivAllFear")
		Utils.Do(Civilians.GetActorsByTypes({ "civ1", "civ2", "civ3" }), function(c)
			if not c.IsDead then c.Scatter() end
		end)
		Trigger.AfterDelay(DateTime.Seconds(7), function() RA2.Sound("CivSovFear") end)
	end)

	Trigger.AfterDelay(DateTime.Seconds(22), function() Camera.Position = RA2.WPos(7) end)

	local unlocked = false
	local unlock = function()
		if unlocked then return end
		unlocked = true
		Trigger.AfterDelay(DateTime.Seconds(4), function()
			RA2.Message("MISSION:All01q")
			RA2.Speech("EVA_BattlefieldControlOnline")
		end)
		Trigger.AfterDelay(DateTime.Seconds(12), function()
			PentagonObjective = PentagonObjective or USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov01a"))
			RA2.Message("MISSION:Sov01a")
			RA2.Ping(47, HSLColor.Red)
			RA2.Speech("EVA_NewObjectiveReceived")
			RA2.Reveal(47, "camera.8c0")
			RA2.Reminder("MISSION:Sov01a", 47, 90, function() return PentagonDestroyed end)
		end)
	end
	RA2.OnCellTag("Unlock Input 1", unlock)
	Trigger.AfterDelay(DateTime.Seconds(30), unlock)

	Trigger.AfterDelay(DateTime.Seconds(38), function()
		RA2.Speech("Mis_S1_SofiaCrushPentagon")
		if MCV.IsDead or MCV.Owner ~= USSR then return end
		MCV.Move(RA2.WP(33))
		MCV.Deploy()
	end)
end

-- [Clear Pentagon], [Pentagon 1-4], [Angry GI's 1-4], [Win Condition 1], [VICTORY!]
SetupPentagon = function()
	PentagonObjective = USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov01a"))

	local angry = { cawa2a = 93, cawa2b = 92, cawa2c = 91, cawa2d = 94 }
	Utils.Do(Pentagon, function(wing)
		Trigger.OnKilled(wing, function()
			if Difficulty ~= "easy" and angry[wing.Type] then
				local guards = Reinforcements.Reinforce(America, { "e1", "e1", "e1" }, { RA2.WP(angry[wing.Type]) }, 5)
				Utils.Do(guards, IdleHunt)
			end
		end)
	end)

	Trigger.OnAllKilled(Pentagon, function()
		PentagonDestroyed = true
		RA2.Speech("Mis_S1_SofiaVictorySpeech")
		Trigger.AfterDelay(DateTime.Seconds(10), function()
			USSR.MarkCompletedObjective(PentagonObjective)
		end)
	end)
end

-- [Reinforcements 1-7 + b], [Force Reinforcements 7], [Tech Building 1], [Airport Captured], [Secret Transport],
-- [Con Yard Exists/Destroyed]
SetupReinforcements = function()
	local conscripts = { "e2", "e2", "e2", "e2", "e2", "e2", "e2" }
	local paras = function(n, units, delay)
		RA2.Paradrop(USSR, units or conscripts, RA2.WP(n))
		Trigger.AfterDelay(DateTime.Seconds(delay or 4), function()
			RA2.Ping(n, HSLColor.Green)
			RA2.Speech("EVA_ReinforcementsHaveArrived")
		end)
	end

	RA2.OnCellTag("Reinforcements 1", function() paras(53) end)
	RA2.OnCellTag("Reinforcements 3", function() paras(11) end)
	RA2.OnCellTag("Reinforcements 6", function() paras(14) end)

	local finalWave = function()
		if FinalWave then return end
		FinalWave = true
		Utils.Do({ 15, 16, 17, 18 }, function(n) RA2.Paradrop(USSR, conscripts, RA2.WP(n)) end)
		Trigger.AfterDelay(DateTime.Seconds(20), function()
			Utils.Do({ 15, 16, 17, 18 }, function(n) RA2.Ping(n, HSLColor.Green) end)
			RA2.Speech("EVA_ReinforcementsHaveArrived")
		end)
		RA2.Speech("Mis_S1_SofiaDestroyPentagon")
		Utils.Do({ { 27, 95 }, { 10, 90 } }, function(path)
			local tanks = Reinforcements.Reinforce(USSR, { "htnk", "htnk", "htnk", "htnk" },
				{ Map.ClosestEdgeCell(RA2.WP(path[1])), RA2.WP(path[1]) }, 10)
			Utils.Do(tanks, function(t) t.AttackMove(RA2.WP(path[2]), 2) end)
		end)
	end
	RA2.OnCellTag("Reinforcements 7", finalWave)
	Utils.Do(RA2.Tagged("Force Reinforcements 7"), function(a)
		Trigger.OnDamaged(a, function(self, attacker)
			if attacker and attacker.Owner == USSR then finalWave() end
		end)
	end)

	local supportTeam = { "e2", "e2", "e2", "e2", "e2", "e2", "engineer", "engineer", "engineer" }
	RA2.OnCellTag("Tech Building 1", function()
		RA2.Reveal(2)
		RA2.Ping(2)
		RA2.Message("MISSION:Sov1g")
		RA2.Speech("Mis_S1_SofiaAirportHint1")
		RA2.Sound("Bonus")
		Trigger.AfterDelay(DateTime.Seconds(1), function() paras(12, supportTeam, 9) end)
	end)

	Airport = Civilians.GetActorsByType("caairp")[1]
	-- [Airport Captured] is "Building exists" for the player: poll ownership, however it changed hands.
	local watchAirport
	watchAirport = function()
		if not Airport or Airport.IsDead then return end
		if Airport.Owner ~= USSR then
			Trigger.AfterDelay(DateTime.Seconds(2), watchAirport)
			return
		end
		RA2.Ping(2, HSLColor.Green)
		RA2.Speech("Mis_S1_SofiaAirportHint2")
		Trigger.AfterDelay(DateTime.Seconds(3), function() paras(9, supportTeam, 15) end)
	end
	watchAirport()

	RA2.OnCellTag("Secret Transport", function()
		RA2.Reveal(79)
		RA2.Sound("Bonus")
		RA2.Speech("EVA_ReinforcementsHaveArrived")
		RA2.Ping(79, HSLColor.Green)
		local units = Reinforcements.Reinforce(Comrades, { "sapc", "htnk", "htnk", "htnk", "htnk" },
			{ Map.ClosestEdgeCell(RA2.WP(78)), RA2.WP(79) }, 15, function(a)
				a.Owner = USSR
				a.Flash(HSLColor.White, 6, 4)
			end)
	end)

	-- [Con Yard Exists], [Con Yard Destroyed]
	local watchConyard
	watchConyard = function()
		local cy = USSR.GetActorsByType("nacnst")[1]
		if not cy then
			Trigger.AfterDelay(DateTime.Seconds(2), watchConyard)
			return
		end
		Trigger.OnKilled(cy, function()
			local units = { "engineer", "engineer", "engineer", "e2", "e2", "e2" }
			Reinforcements.Reinforce(USSR, units, { Map.ClosestEdgeCell(RA2.WP(33)), RA2.WP(33) }, 10)
			RA2.Ping(33, HSLColor.Green)
			RA2.Speech("EVA_ReinforcementsHaveArrived")
		end)
	end
	watchConyard()
end

-- [Start Patrols], [Begin Production], [Break Bridge]
SetupAmerica = function()
	Trigger.AfterDelay(1, function()
		RA2.BreakBridge(72)
		RA2.BreakBridge(75)
	end)

	local patrol = function(start, route)
		local team = Reinforcements.Reinforce(America, { "e1", "e1", "e1" }, { RA2.WP(start) }, 5)
		local cells = { }
		Utils.Do(route, function(n) cells[#cells + 1] = RA2.WP(n) end)
		Utils.Do(team, function(a) a.Patrol(cells, true, 25) end)
	end
	patrol(97, { 100, 30, 29, 97 })
	patrol(30, { 29, 97, 100, 30 })

	if AttackGroupSize[Difficulty] > 0 then
		America.Cash = math.max(America.Cash, 10000)
		Trigger.AfterDelay(DateTime.Seconds(90), function()
			local types = { { Factory = "gapile", Unit = "e1" } }
			RA2.AttackWaves(America, types, AttackGroupSize[Difficulty], DateTime.Seconds(AttackDelay[Difficulty]),
				function() return not PentagonDestroyed end)
		end)
	end
end

-- [Bridge Audio a/b/1/2], [Repair Bridge Hint], [Disable Bridge Audio], [Urban Combat 1], [Reveal First Base],
-- [Introduce GI's], [Reveal Pillboxes 2], [Hint: Barracks], [Hint: Engineer], [Low Power], crates, easter egg
SetupHints = function()
	local bridgeFixed = function()
		return #Map.ActorsInCircle(RA2.WPos(75), WDist.FromCells(2), function(a)
			return string.sub(a.Type, 1, 5) == "lobrd" and not a.IsDead
		end) > 0
	end

	RA2.OnCellTag("Bridge Audio a", function()
		RA2.Speech("Mis_S1_SofiaRepairBridge")
		RA2.Reveal(1)
		RA2.Ping(1)
		RA2.Sound("Bonus")
		BridgeDiscovered = true
		Trigger.AfterDelay(DateTime.Seconds(1), function() RA2.Message("MISSION:Sov1b") end)
		RA2.Reminder("MISSION:Sov1b", 1, 60, bridgeFixed)
	end)

	RA2.OnCellTag("Urban Combat 1", function()
		RA2.Reveal(4)
		RA2.Ping(4)
		RA2.Message("MISSION:Sov1c")
		RA2.Speech("Mis_S1_SofiaUrbanHint")
	end)

	RA2.OnCellTag("Reveal First Base", function()
		RA2.Reveal(53)
		RA2.Sound("Bonus")
	end)

	local gis = RA2.Tagged("Introduce GI's")
	local introduced = false
	Utils.Do(gis, function(gi)
		Trigger.OnDiscovered(gi, function(self, discoverer)
			if introduced or discoverer ~= USSR then return end
			introduced = true
			RA2.Reveal(3)
			RA2.Ping(3, HSLColor.Red)
			RA2.Speech("EVA_EnemyInfantryBattalionDetected")
			Trigger.AfterDelay(DateTime.Seconds(6), function()
				RA2.Speech("Unit_Sofia_GI")
				RA2.Flash(gis)
			end)
		end)
	end)

	local pillboxes = RA2.Tagged("Reveal Pillboxes 2")
	local pillboxesSeen = false
	Utils.Do(pillboxes, function(p)
		Trigger.OnDiscovered(p, function(self, discoverer)
			if pillboxesSeen or discoverer ~= USSR then return end
			pillboxesSeen = true
			RA2.Reveal(96)
			RA2.Ping(96, HSLColor.Red)
			RA2.Sound("Bonus")
		end)
	end)

	-- Production hints, checked every few seconds.
	local hinted = { }
	local hints
	hints = function()
		if not hinted.barracks and #USSR.GetActorsByType("nahand") > 0 then
			hinted.barracks = true
			Trigger.AfterDelay(DateTime.Seconds(5), function()
				RA2.Speech("Unit_Sofia_Engineer")
				RA2.Message("MISSION:All01o")
			end)
		end
		if not hinted.engineer and BridgeDiscovered and #USSR.GetActorsByType("engineer") > 0 and not bridgeFixed() then
			hinted.engineer = true
			RA2.Message("MISSION:All01p")
			RA2.Reveal(1)
			RA2.Ping(1)
		end
		if not hinted.power and USSR.PowerState ~= "Normal" then
			hinted.power = true
			RA2.Message("MISSION:Sov1e")
			RA2.Speech("Mis_S1_SofiaBuildPower")
		end
		Trigger.AfterDelay(DateTime.Seconds(3), hints)
	end
	hints()

	Utils.Do({ 42, 48 }, function(n) Actor.Create("crate", true, { Owner = Neutral, Location = RA2.WP(n) }) end)
	for trigger, wp in pairs(CrateDrops) do
		Utils.Do(RA2.Tagged(trigger), function(car)
			Trigger.OnKilled(car, function()
				Actor.Create("crate", true, { Owner = Neutral, Location = RA2.WP(wp) })
			end)
		end)
	end
	for i = 1, 10 do
		RA2.OnCellTag("CrateHint" .. i, function() RA2.Message("MISSION:Sov11g") end)
	end

	RA2.OnCellTag("a", function()
		RA2.Sound("HealCrate")
		RA2.Message("MISSION:Sov11k")
		Trigger.AfterDelay(DateTime.Seconds(2), function() RA2.Message("MISSION:Sov11f") end)
	end)
end

-- [Enable Mission Fail], [Mission Fail]
SetupFailure = function()
	local check
	check = function()
		local alive = Utils.Where(USSR.GetActors(), function(a)
			return a.HasProperty("Health") and not a.IsDead and a.Type ~= "pdplane"
		end)
		if #alive == 0 and not PentagonDestroyed then
			Trigger.AfterDelay(DateTime.Seconds(4), function() USSR.MarkFailedObjective(PentagonObjective) end)
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), check)
	end
	-- Start checking once the first paratroopers are on the ground.
	Trigger.AfterDelay(DateTime.Seconds(30), check)
end
