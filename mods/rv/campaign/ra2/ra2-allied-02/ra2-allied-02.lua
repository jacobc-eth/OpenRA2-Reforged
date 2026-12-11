--[[
   Copyright (c) The OpenRA Developers and Contributors
   This file is part of OpenRA, which is free software. It is made
   available to you under the terms of the GNU General Public License
   as published by the Free Software Foundation, either version 3 of
   the License, or (at your option) any later version. For more
   information, see COPYING.
]]

-- Red Alert 2, Allied mission 2: "Operation: Eagle Dawn" (Colorado Springs).
-- A Lua re-implementation of the original map triggers (ALL02S.MAP). Map, briefing, text and speech are
-- converted from the player's own game files at startup; see ra2-campaign.lua and campaign/ra2/missions.yaml.
--
-- Flow (original trigger names in brackets):
--  1. Tanya, two GIs and three Engineers start in the south-east [Open Reveal Shroud, Opening AX Crate]. The
--     Soviets hold the Air Force Academy to the north-west (Confederation sentry guns and patrols, Soviet flak
--     cannons) and a base to the north-east, which starts expanding [Start Base Building, Confed road/Base patrol,
--     Confed Road Team 2, Hard Patrol Team, Hard Road Patrol 1/2]. British-flagged Harriers land at the Academy
--     airfield [Airplanes Create, Destroy Airplane Team].
--  2. A radar clip introduces the Rocketeers [Play Rocketeer Movie]; eight arrive and join the player
--     [Rocketeers Have Arrived, Rocketeers Become USA, Rocketeers Move]. Losing four of them brings a second
--     wave [Rocketeer Destroyed Enable, Rocketeers Destroyed, Rocketeers - 2nd Wave].
--  3. Objective 1: recapture the Academy (its Chapel) with Engineers [Attack Here - first time, Attack Here].
--     Hint: Tanya should destroy the flak cannons so the Rocketeers can take out the sentry guns
--     [Txt Flak Cannons, txt Flak Reminder]. Two flak/power buildings down: six Engineers parachute into the
--     Academy [Drop More Engies, Engies Sound, Text - Engineer Hint]; if the player has not taken the Chapel
--     80 s later, two Engineers are lent to the French, who capture the Construction Yard and the Chapel and
--     hand them over [Create French Team, Create Capture Teams, ConYard Captured, Chapel Captured,
--     Give French Back, 1 French Change House].
--  4. Capturing the Chapel completes Objective 1 [American Captures 1st, Chapel Captured, txt objective 1 complete];
--     destroying it fails the mission [Chapel Destroyed]. Objective 2: destroy all Soviet forces (Confederation and
--     Russians) [TXT Objecitve 2 1st, Txt Objective 2, Player Wins, Player Wins - End].
--  5. Capturing the airfield once the flak is down gives the player the Harriers, which scout the Soviet base
--     [Airplanes are US, Airplanes Destroyed, Create Harrier Team, Destroy Airpatrol, Play Tanya Air-Movie,
--     Reveal Second Base]; capturing the refinery gives the Chrono Miner [Enable Chrono Miner, Chrono Miner Changes].
--  6. The Soviet AI attacks once the player starts building an army or hits their harvester [Rocketeer/GI/MTank/
--     Chrono Miner/Pill Box check, Russian Harv Hit, AI teams by difficulty, Soviet 1st Strike, Grizzly Check].
--     With both Soviet flak cannons gone, thirty GIs parachute onto the base [End Paradrop, EndGame Para Sound].
--  Tanya must survive throughout [Tanya Shot, Tanya Dead].

-- Seconds between two Soviet AI teams, by difficulty (the original AI picks teams by weight as it can afford them).
TeamInterval = { easy = 60, normal = 40, hard = 25 }

-- Soviet base expansion [Start Base Building]: the original house's base nodes the AI still has to build
-- (two refineries and a war factory; RA2 coordinates converted to cells), with the delay after the previous one.
BaseNodes = {
	{ "narefn", CPos.New(117, -43), 45 },
	{ "naweap", CPos.New(117, -47), 60 },
	{ "narefn", CPos.New(117, -51), 60 }
}

-- Crates spawned when a marked building or truck is destroyed [Free Crate, Free Crate!, Secret Crate AY/AZ/BA].
-- Original crate type 9 is Armor, 14 Veteran; untyped ones are random.
CrateDrops = {
	{ "Free Crate!", { 39 }, "crate.armor" },
	{ "Free Crate", { 40, 41, 42 }, { "crate", "crate.armor", "crate" } },
	{ "Secret Crate AY", { 50 }, "crate" },
	{ "Secret Crate AZ", { 51 }, "crate.veteran" },
	{ "Secret Crate BA", { 52 }, "crate.armor" }
}

-- Original labels used by this mission (the importer exports exactly the quoted names it finds):
-- "MISSION:ALL02b" "MISSION:ALL02c" "MISSION:ALL02d" "MISSION:ALL02e" "MISSION:ALL02f" "MISSION:ALL02g"
-- "MISSION:ALL02h" "MISSION:ALL02i" "MISSION:Objective1" "EVA_NewMissionObjective" "EVA_CriticalStrucureLost"
-- "Mis_A1_EvaTanyaDeath" "Mis_A5_AllSoldier2" "_Amb_WindPlains" "_Amb_WindCold" "_Amb_BirdsNightOwl"
-- "_Amb_WavesLake"

WorldLoaded = function()
	Allies = Player.GetPlayer("Americans")
	French = Player.GetPlayer("French")
	British = Player.GetPlayer("British")
	Confederation = Player.GetPlayer("Confederation")
	Soviets = Player.GetPlayer("Russians")
	Nod = Player.GetPlayer("Nod")
	Civilians = Player.GetPlayer("NeutralHouse")
	Arabs = Player.GetPlayer("Arabs")
	Africans = Player.GetPlayer("Africans")
	Neutral = Player.GetPlayer("Neutral")

	RA2.InitPlayer(Allies)
	Difficulty = Difficulty or "normal"

	-- Tanya belongs to the player-controlled Germans house in the original: give her to the player.
	Tanya = RA2.Tagged("Tanya Shot")[1]
	Tanya.Owner = Allies
	Chapel = RA2.Tagged("American Captures 1st")[1]
	ConYard = RA2.Tagged("ConYard Captured")[1]
	Airfield = RA2.Tagged("Airplanes are US")[1]
	Refinery = RA2.Tagged("Enable Chrono Miner ")[1]

	TanyaObjective = Allies.AddPrimaryObjective(RA2.Text("MISSION:ALL02g"))
	RA2.FocusCamera(Tanya.CenterPosition)

	SetupIntro()
	SetupRocketeers()
	SetupAcademy()
	SetupChapel()
	SetupAirfield()
	SetupPatrols()
	SetupSovietBase()
	SetupSovietAI()
	SetupHints()
	SetupAmbience()
	SetupTanya()
end

-- [Open Reveal Shroud], [Opening AX Crate], [Corner Crate], [Play Rocketeer Movie], [Attack Here - first time],
-- [Attack Here], [Txt Flak Cannons], [txt Flak Reminder]
SetupIntro = function()
	RA2.Reveal(98)
	Actor.Create("crate.armor", true, { Owner = Neutral, Location = RA2.WP(49) })
	if Difficulty ~= "hard" then
		Actor.Create("crate", true, { Owner = Neutral, Location = RA2.WP(36) })
	end

	Trigger.AfterDelay(DateTime.Seconds(30), function() RA2.RadarMovie("a02_p01e.bik") end)

	Trigger.AfterDelay(DateTime.Seconds(55), function()
		RA2.Reveal(21)
		RA2.Ping(21, HSLColor.Red)
		AddChapelObjective()
		if ChapelTaken then return end
		RA2.Message("MISSION:ALL02b")
		RA2.Speech("EVA_NewMissionObjective")
		RA2.Every(75, function()
			RA2.Message("MISSION:ALL02b")
			RA2.Ping(21, HSLColor.Red)
		end, function() return ChapelTaken or EngineersDropped end)
	end)

	Trigger.AfterDelay(DateTime.Seconds(90), function()
		RA2.Message("MISSION:ALL02e")
		RA2.Message("MISSION:ALL02i")
		Trigger.AfterDelay(DateTime.Seconds(45), function() RA2.Message("MISSION:ALL02e") end)
	end)
end

AddChapelObjective = function()
	if not ChapelObjective then
		ChapelObjective = Allies.AddPrimaryObjective(RA2.Text("MISSION:ALL02b"))
	end
	return ChapelObjective
end

-- [Rocketeers Have Arrived], [Rocketeers Become USA], [Rocketeers Move], [Rocketeer Destroyed Enable],
-- [Rocketeers Destroyed], [Rocketeers - 2nd Wave]
SetupRocketeers = function()
	local lost = 0
	local countLosses = false

	Trigger.AfterDelay(DateTime.Seconds(35), function()
		-- They fly in from the map edge under the (allied) Neutral house and join the player 5 s later.
		local jumpjets = { "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet" }
		Rocketeers = Reinforcements.Reinforce(Civilians, jumpjets, { Map.ClosestEdgeCell(RA2.WP(44)), RA2.WP(44) }, 5)
		Utils.Do(Rocketeers, function(r)
			Trigger.OnKilled(r, function()
				lost = lost + 1
				if lost >= 4 and countLosses then SecondWave() end
			end)
		end)

		Trigger.AfterDelay(DateTime.Seconds(5), function()
			RA2.ChangeOwner(Rocketeers, Allies)
			RA2.Flash(Rocketeers)
			RA2.Ping(58, HSLColor.Green)
			Utils.Do(RA2.Alive(Rocketeers), function(r) r.Move(RA2.WP(59), 2) end)
		end)
	end)

	Trigger.AfterDelay(DateTime.Seconds(45), function()
		countLosses = true
		if lost >= 4 then SecondWave() end
	end)
end

SecondWave = function()
	if SecondWaveSent then return end
	SecondWaveSent = true
	Trigger.AfterDelay(DateTime.Seconds(3), function()
		local jumpjets = { "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet" }
		SecondRocketeers = Reinforcements.Reinforce(Allies, jumpjets, { Map.ClosestEdgeCell(RA2.WP(62)), RA2.WP(98) }, 5)
		RA2.Ping(98, HSLColor.Green)
		RA2.Speech("EVA_ReinforcementsHaveArrived")
		RA2.Message("MISSION:ALL02e")
	end)
end

-- Nod (the Academy's Soviet flak crews) losing two of its flak cannons/power plant [Drop More Engies], then
-- [Engies Sound], [Text - Engineer Hint], [Create French Team], [Create Capture Teams], [ConYard Captured],
-- [Enable Chrono Miner], [Chrono Miner Changes], [Confed Base Pentrated]
SetupAcademy = function()
	FlakLosses = 0
	Utils.Do(Nod.GetActorsByTypes({ "naflak", "gapowr" }), function(b)
		Trigger.OnKilled(b, function()
			FlakLosses = FlakLosses + 1
			if FlakLosses == 2 then
				DropEngineers()
				CheckAirfield()
			end
		end)
	end)

	-- Any sentry gun lost: the Confederation hunts the player.
	local hunting = false
	Utils.Do(RA2.Tagged("Confed Base Pentrated"), function(gun)
		Trigger.OnKilled(gun, function()
			if hunting then return end
			hunting = true
			Utils.Do(Confederation.GetActors(), function(a)
				if not a.IsDead and a.HasProperty("Hunt") then
					a.Stop()
					a.Hunt()
					IdleHunt(a)
				end
			end)
		end)
	end)

	-- Capturing the refinery hands over the Chrono Miner working there.
	local miner = RA2.Tagged("Chrono Miner Changes")[1]
	if Refinery and miner then
		RA2.OnOwnedWhere(function(a) return a == Refinery end, function()
			if not miner.IsDead and miner.Owner == Nod then
				miner.Owner = Allies
				RA2.Flash({ miner })
			end
		end)
	end

	-- [ConYard Captured]: anything the French take is handed over to the player.
	local handOver
	handOver = function()
		Utils.Do({ ConYard, Chapel }, function(b)
			if b and not b.IsDead and b.Owner == French then
				b.Owner = Allies
			end
		end)
		Trigger.AfterDelay(DateTime.Seconds(1), handOver)
	end
	handOver()
end

DropEngineers = function()
	if EngineersDropped then return end
	EngineersDropped = true
	RA2.Paradrop(Allies, { "engineer", "engineer", "engineer", "engineer", "engineer", "engineer" }, RA2.WP(5))
	Trigger.AfterDelay(DateTime.Seconds(15), function()
		RA2.Speech("EVA_ReinforcementsHaveArrived")
		RA2.Ping(5, HSLColor.Green)
	end)

	if Difficulty ~= "hard" then
		Trigger.AfterDelay(DateTime.Seconds(45), function()
			if ChapelTaken then return end
			RA2.Message("MISSION:ALL02d")
		end)
	end

	Trigger.AfterDelay(DateTime.Seconds(80), LendEngineers)
end

-- [Create French Team] x2, [Create Capture Teams]: the two player Engineers closest to the Academy go French
-- and capture the Construction Yard and the Chapel; selecting one gives the French units back [Give French Back].
LendEngineers = function()
	if ChapelTaken then return end
	local centre = RA2.WP(5)
	local engineers = Utils.Where(Allies.GetActorsByType("engineer"), function(e) return not e.IsDead and e.IsInWorld end)
	table.sort(engineers, function(a, b)
		local da = math.abs(a.Location.X - centre.X) + math.abs(a.Location.Y - centre.Y)
		local db = math.abs(b.Location.X - centre.X) + math.abs(b.Location.Y - centre.Y)
		return da < db
	end)

	FrenchEngineers = { }
	local targets = { ConYard, Chapel }
	for i = 1, math.min(2, #engineers) do
		local e = engineers[i]
		local target = targets[i]
		e.Owner = French
		FrenchEngineers[#FrenchEngineers + 1] = e
		if target and not target.IsDead and target.Owner ~= Allies then
			e.Stop()
			e.Capture(target)
		end
	end

	local giveBack
	giveBack = function()
		local selected = Utils.Where(Selection.Actors, function(a)
			return not a.IsDead and a.Owner == French and a.Type == "engineer"
		end)
		if #selected > 0 then
			Utils.Do(French.GetActors(), function(a)
				if not a.IsDead and a.HasProperty("Health") then a.Owner = Allies end
			end)
			return
		end
		if #RA2.Alive(FrenchEngineers) == 0 then return end
		Trigger.AfterDelay(5, giveBack)
	end
	giveBack()
end

-- [American Captures 1st], [Chapel Captured], [Chapel Destroyed], [txt objective 1 complete],
-- [TXT Objecitve 2 1st], [Txt Objective 2], [1 French Change House], [Player Wins]
SetupChapel = function()
	Trigger.OnKilled(Chapel, function()
		if ChapelTaken then return end
		RA2.Speech("EVA_CriticalStrucureLost")
		Trigger.AfterDelay(DateTime.Seconds(2), function()
			Allies.MarkFailedObjective(AddChapelObjective())
		end)
	end)

	local watch
	watch = function()
		if Chapel.IsDead then return end
		if Chapel.Owner ~= Allies and Chapel.Owner ~= French then
			Trigger.AfterDelay(DateTime.Seconds(1), watch)
			return
		end
		ChapelTaken = true
		Chapel.Owner = Allies
		Utils.Do(French.GetActors(), function(a)
			if not a.IsDead and a.HasProperty("Health") then a.Owner = Allies end
		end)

		RA2.Message("MISSION:Objective1")
		RA2.Speech("EVA_PrimaryObjectiveAchieved")
		Allies.MarkCompletedObjective(AddChapelObjective())

		Trigger.AfterDelay(DateTime.Seconds(5), function()
			ForcesObjective = Allies.AddPrimaryObjective(RA2.Text("MISSION:ALL02c"))
			RA2.Message("MISSION:ALL02c")
			RA2.Speech("EVA_NewMissionObjective")
			RA2.Every(90, function() RA2.Message("MISSION:ALL02c") end, function() return Won end)
			CheckVictory()
		end)
	end
	watch()
end

-- "Destroyed, All" for the Confederation and the Russians: their units and military buildings
-- (civilian props, walls and gates they own don't count).
RemainingForces = function()
	local forces = { }
	Utils.Do({ Confederation, Soviets }, function(p)
		Utils.Do(p.GetActors(), function(a)
			if a.IsDead or not a.HasProperty("Health") then return end
			local t = a.Type
			if string.sub(t, 1, 2) == "ca" or string.find(t, "wall") or string.find(t, "gate") or t == "pdplane"
				or string.sub(t, 1, 6) == "camera" then
				return
			end
			forces[#forces + 1] = a
		end)
	end)
	return forces
end

CheckVictory = function()
	if Won then return end
	if #RemainingForces() == 0 then
		Won = true
		RA2.Speech("EVA_PrimaryObjectiveAchieved")
		-- [Player Wins - End]: ten seconds later ([All Cheer] meanwhile).
		Trigger.AfterDelay(DateTime.Seconds(10), function()
			Allies.MarkCompletedObjective(ForcesObjective)
			Allies.MarkCompletedObjective(TanyaObjective)
		end)
		return
	end
	Trigger.AfterDelay(DateTime.Seconds(2), CheckVictory)
end

-- [Airplanes Create], [Destroy Airplane Team], [Airplanes Destroyed], [Airplanes are US], [Create Harrier Team],
-- [Destroy Airpatrol], [Play Tanya Air-Movie], [Reveal Second Base]
SetupAirfield = function()
	-- Four Harriers fly in to the occupied Academy airfield.
	local entry = Map.ClosestEdgeCell(RA2.WP(5))
	BritishHarriers = Reinforcements.Reinforce(British, { "orca", "orca", "orca", "orca" }, { entry, RA2.WP(5) }, 5)
	Utils.Do(BritishHarriers, function(h)
		h.Move(RA2.WP(53))
		if Airfield and not Airfield.IsDead then h.ReturnToBase(Airfield) end
		Trigger.OnKilled(h, function()
			if h.Owner == British then HarriersLost = true end
		end)
	end)

	if not Airfield then return end
	local watch
	watch = function()
		if Airfield.IsDead then return end
		if Airfield.Owner ~= Allies then
			Trigger.AfterDelay(DateTime.Seconds(1), watch)
			return
		end
		AirfieldCaptured = true
		CheckAirfield()
	end
	watch()
end

CheckAirfield = function()
	if HarrierTeam or not AirfieldCaptured or FlakLosses < 2 then return end
	-- The original only hands the planes over if none was shot down while still British.
	local harriers = Utils.Where(BritishHarriers, function(h) return not h.IsDead and h.Owner == British end)
	if HarriersLost or #harriers == 0 then return end

	HarrierTeam = harriers
	RA2.RadarMovie("a02_p02e.bik")
	RA2.ChangeOwner(harriers, Allies)
	Trigger.AfterDelay(DateTime.Seconds(12), function()
		-- The Harriers scout the Soviet base (to wp26) and reveal it, then return.
		Utils.Do(RA2.Alive(harriers), function(h)
			h.Stop()
			h.Move(RA2.WP(26))
			if not Airfield.IsDead then h.ReturnToBase(Airfield) end
		end)
		Utils.Do({ 54, 56, 57, 55, 29, 30 }, function(n) RA2.Reveal(n) end)
		RA2.Ping(30, HSLColor.Red)
		BaseRevealed = true
	end)
end

-- [Confed road], [Confed Base patrol], [Confed Road Team 2], [Hard Patrol Team], [Hard Road Patrol 1/2],
-- [1st Patrol has been shot], [2nd Patrol is Shot]
SetupPatrols = function()
	local route = function(list)
		local cells = { }
		Utils.Do(list, function(n) cells[#cells + 1] = RA2.WP(n) end)
		return cells
	end
	local roadRoute = route({ 35, 22, 34, 33, 1, 11, 9, 11, 1, 33, 34, 22, 35, 0 })
	local road2Route = route({ 23, 32, 31, 24, 7, 24, 31, 32 })
	local baseRoute = route({ 3, 4, 5, 19, 5, 4 })
	local hardRoute = route({ 45, 46 })

	local patrol = function(units, start, cells, wait, shotHouse)
		local team = Reinforcements.Reinforce(Confederation, units, { RA2.WP(start) }, 2)
		Utils.Do(team, function(a) a.Patrol(cells, true, wait) end)
		if shotHouse then
			-- Shot at: the patrol defects to another hostile house and hunts the player.
			local shot = false
			Utils.Do(team, function(a)
				Trigger.OnDamaged(a, function()
					if shot then return end
					shot = true
					Utils.Do(RA2.Alive(team), function(m)
						m.Owner = shotHouse
						m.Stop()
						m.Hunt()
						IdleHunt(m)
					end)
				end)
			end)
		end
		return team
	end

	local four = { "e2", "e2", "e2", "e2" }
	local hardTeam = { "htnk", "e2", "e2", "e2", "e2", "e2", "e2" }
	if Difficulty ~= "hard" then
		patrol(four, 1, roadRoute, DateTime.Seconds(1), Arabs)
	else
		patrol(hardTeam, 1, roadRoute, DateTime.Seconds(1))
		patrol(hardTeam, 23, road2Route, DateTime.Seconds(1))
		patrol({ "e2", "e2", "e2", "e2", "e2" }, 26, hardRoute, DateTime.Seconds(5))
	end
	if Difficulty == "normal" then
		patrol(four, 23, road2Route, DateTime.Seconds(1), Africans)
	end
	if Difficulty ~= "easy" then
		patrol(four, 5, baseRoute, DateTime.Seconds(1))
	end
end

-- [Start Base Building], [All to Hunt], [Barrels Destroyed], [End Paradrop], [EndGame Para Sound]
SetupSovietBase = function()
	SovietConYard = RA2.Tagged("All to Hunt")[1]

	local build
	build = function(i)
		local node = BaseNodes[i]
		if not node then return end
		Trigger.AfterDelay(DateTime.Seconds(node[3]), function()
			if not SovietConYard or SovietConYard.IsDead or SovietConYard.Owner ~= Soviets then return end
			Actor.Create(node[1], true, { Owner = Soviets, Location = node[2] })
			SovietNodesBuilt = i
			build(i + 1)
		end)
	end
	build(1)

	if SovietConYard then
		Trigger.OnKilled(SovietConYard, function()
			Utils.Do(Soviets.GetActors(), function(a)
				if not a.IsDead and a.HasProperty("Hunt") then
					a.Stop()
					a.Hunt()
					IdleHunt(a)
				end
			end)
		end)
	end

	if Difficulty ~= "easy" then
		local blown = false
		Utils.Do(RA2.Tagged("Barrels Destroyed"), function(barrel)
			Trigger.OnKilled(barrel, function()
				if blown then return end
				blown = true
				BarrelTeam = Recruit("e2", 5, RA2.WP(29))
				Utils.Do(BarrelTeam, function(a)
					a.Stop()
					a.Hunt()
					IdleHunt(a)
				end)
			end)
		end)
	end

	local flak = Soviets.GetActorsByType("naflak")
	Trigger.OnAllKilled(flak, function()
		local gis = { "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1" }
		Utils.Do({ 56, 60, 61 }, function(n)
			RA2.Paradrop(Allies, gis, RA2.WP(n), function(a)
				EndParatroopers = (EndParatroopers or 0) + 1
				IdleHunt(a)
			end)
		end)
		Trigger.AfterDelay(DateTime.Seconds(10), function()
			RA2.Speech("EVA_ReinforcementsHaveArrived")
			RA2.Ping(56, HSLColor.Green)
		end)
	end)
end

-- "Create Team": the closest idle Soviet units of a type form a new team.
Recruit = function(type, count, cell)
	local units = Utils.Where(Soviets.GetActorsByType(type), function(a)
		return not a.IsDead and a.IsInWorld and a.IsIdle
	end)
	table.sort(units, function(a, b)
		local da = math.abs(a.Location.X - cell.X) + math.abs(a.Location.Y - cell.Y)
		local db = math.abs(b.Location.X - cell.X) + math.abs(b.Location.Y - cell.Y)
		return da < db
	end)
	local team = { }
	for i = 1, math.min(count, #units) do team[i] = units[i] end
	return team
end

-- Team scripts [ScriptTypes]: attack along a route, raid harvesters, capture, guard, patrol.
local function AttackRoute(route)
	return function(units) RA2.AttackVia(units, route) end
end

local function RaidHarvesters(route)
	return function(units)
		Utils.Do(units, function(a)
			if a.IsDead then return end
			Utils.Do(route, function(n) a.AttackMove(RA2.WP(n), 3) end)
			a.CallFunc(function()
				local harvesters = Allies.GetActorsByTypes({ "cmin", "harv" })
				if #harvesters > 0 then a.Attack(Utils.Random(harvesters)) end
			end)
			IdleHunt(a)
		end)
	end
end

local function CaptureRoute(route)
	return function(units)
		local engineers = Utils.Where(units, function(a) return a.Type == "engineer" end)
		local others = Utils.Where(units, function(a) return a.Type ~= "engineer" end)
		RA2.AttackVia(others, route)
		Utils.Do(engineers, function(e)
			Utils.Do(route, function(n) e.Move(RA2.WP(n), 3) end)
			e.CallFunc(function()
				local targets = Utils.Where(Allies.GetActors(), function(b)
					return not b.IsDead and b.HasProperty("StartBuildingRepairs") and e.CanCapture(b)
				end)
				if #targets > 0 then e.Capture(Utils.Random(targets)) end
			end)
		end)
	end
end

local function GuardAt(wp)
	return function(units) Utils.Do(units, function(a) a.AttackMove(RA2.WP(wp), 3) end) end
end

local function PatrolRoute(route, wait)
	return function(units)
		local cells = { }
		Utils.Do(route, function(n) cells[#cells + 1] = RA2.WP(n) end)
		Utils.Do(units, function(a) a.Patrol(cells, true, DateTime.Seconds(wait)) end)
	end
end

local function Split(units, first)
	local a, b = { }, { }
	for i, u in ipairs(units) do
		if i <= first then a[#a + 1] = u else b[#b + 1] = u end
	end
	return a, b
end

local NorthAttack = AttackRoute({ 37, 18 })
local SouthAttack = AttackRoute({ 1, 20, 4 })
local NorthCapture = CaptureRoute({ 37, 18, 19 })
local SouthCapture = CaptureRoute({ 1, 20, 4 })

local function Owns(type, count)
	return function() return #Soviets.GetActorsByType(type) >= count end
end

local function PlayerOwns(type, count)
	return function() return #Allies.GetActorsByType(type) >= count end
end

local E2x6 = { "e2", "e2", "e2", "e2", "e2", "e2" }
local E2x10 = { "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2" }
local Mixed = { "htnk", "htnk", "htk", "htk" }
local CaptureTeam = { "htk", "engineer", "engineer", "e2", "e2", "e2" }

-- The map's [AITriggerTypes] for the Russians:
-- { name, enabled on easy/normal/hard, members, condition, starting weight, team script }.
SovietTeams = {
	{ "2 Tank North", { false, true, true }, { "htnk", "htnk" }, PlayerOwns("mtnk", 2), 30, NorthAttack },
	{ "2 Tank South", { false, true, true }, { "htnk", "htnk" }, PlayerOwns("mtnk", 8), 40, SouthAttack },
	{ "Field - West Guard", { false, false, true }, Mixed, nil, 60, GuardAt(12) },
	{ "Field - Base Guard", { true, true, true }, { "htnk", "e2", "e2", "e2", "e2" }, nil, 50, RaidHarvesters({ 0, 16, 17 }) },
	{ "Mixed Base Defense", { false, false, true }, Mixed, Owns("naweap", 1), 40, PatrolRoute({ 26, 27, 26, 28 }, 10) },
	{ "6 Conscript Defense", { true, true, true }, E2x6, Owns("nahand", 1), 40, GuardAt(30) },
	{ "10 Conscripts North", { true, true, true }, E2x10, Owns("nahand", 1), 50, NorthAttack },
	{ "10 Conscripts South", { false, true, true }, E2x10, PlayerOwns("gapill", 2), 50, SouthAttack },
	{ "Harv Hunt North", { false, false, true }, { "htnk", "htnk" }, Owns("naweap", 1), 50, RaidHarvesters({ 14, 10, 15 }) },
	{ "Harv Hunt South", { false, false, true }, { "htnk", "htnk" }, Owns("naweap", 1), 40, RaidHarvesters({ 0, 16, 17 }) },
	{ "2 Dog Raiders", { false, false, true }, { "dog", "dog" }, Owns("nahand", 1), 40, function(units) Utils.Do(units, IdleHunt) end },
	{ "Mixed North", { false, false, true }, Mixed, Owns("naweap", 1), 40, NorthAttack },
	{ "Mixed South", { false, false, true }, Mixed, Owns("naweap", 1), 50, SouthAttack },
	{ "North Capture Team", { false, false, true }, CaptureTeam, Owns("naweap", 1), 50, NorthCapture },
	{ "South Capture Team", { false, false, true }, CaptureTeam, Owns("naweap", 1), 50, SouthCapture },
	{ "North and South Capture", { false, false, true }, { "htk", "engineer", "engineer", "e2", "e2", "e2", "htk", "engineer", "engineer", "e2", "e2", "e2" },
		function() return Allies.Cash + Allies.Resources >= 2000 end, 50, function(units)
			local north, south = Split(units, 6)
			NorthCapture(north)
			SouthCapture(south)
		end },
	{ "HARD-BIG Attack", { false, false, true }, { "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "htnk" }, nil, 50, function(units)
		local north, south = Split(units, 4)
		NorthAttack(north)
		SouthAttack(south)
	end },
	{ "Inner Base Defense", { false, false, true }, { "htk", "htk" }, PlayerOwns("jumpjet", 9), 70, PatrolRoute({ 3, 4, 5, 19, 5, 4 }, 1) },
	{ "1 H-Tank (easy)", { true, false, false }, { "htnk" }, nil, 40, NorthAttack },
	{ "Hard 4 Tank North", { false, false, true }, { "htnk", "htnk", "htnk", "htnk" }, Owns("gaweap", 1), 50, NorthAttack },
	{ "Hard 4 Tank South", { false, false, true }, { "htnk", "htnk", "htnk", "htnk" }, nil, 50, SouthAttack },
	{ "Engineer Rush North", { false, true, true }, { "engineer", "engineer", "e2", "e2", "e2", "e2", "e2", "e2" }, nil, 40, CaptureRoute({ 37, 19 }) }
}

local DifficultyIndex = { easy = 1, normal = 2, hard = 3 }

-- [Rocketeer Check] linked to [GI Check], [MTank check], [Chrono Miner Check], [Pill Box check]; [Russian Harv Hit]:
-- "AI triggers begin" once the player builds an army or hits the Soviet harvester.
-- [Grizzly Check] linked to [Soviet 1st Strike] (Normal/Hard): the first Grizzly or Chrono Miner brings a
-- Conscript strike and the "In Deep" theme.
SetupSovietAI = function()
	Trigger.OnAnyProduction(function(producer, produced)
		if produced.Owner ~= Allies then return end
		local t = produced.Type
		if t == "e1" or t == "jumpjet" or t == "mtnk" or t == "cmin" then StartSovietAI() end
		if (t == "mtnk" or t == "cmin") and Difficulty ~= "easy" then SovietFirstStrike() end
	end)
	RA2.OnOwned({ "gapill" }, StartSovietAI)

	local harvester = RA2.Tagged("Russian Harv Hit")[1]
	if harvester then
		Trigger.OnDamaged(harvester, function() StartSovietAI() end)
	end
end

SovietFirstStrike = function()
	if FirstStrike then return end
	FirstStrike = true
	Media.PlayMusic("indeep")
	NorthAttack(Recruit("e2", 6, RA2.WP(25)))
end

-- RV's per-factory queues: Player.Build's shared queue never progresses here, so each factory builds its
-- share of a team with its own queue, and done(units) runs once every part is ready.
BuildTeam = function(types, factoryFor, done)
	RA2.BuildTeam(Soviets, types, factoryFor, done)
end

StartSovietAI = function()
	if SovietAI then return end
	SovietAI = true
	Soviets.Cash = math.max(Soviets.Cash, 30000)

	local active = { }
	local buildToken = 0
	local diff = DifficultyIndex[Difficulty] or 2
	local factoryFor = function(type)
		if type == "htnk" or type == "htk" then return "naweap" end
		return "nahand"
	end

	local nextTeam
	nextTeam = function()
		if #RemainingForces() == 0 then return end
		local eligible, total = { }, 0
		Utils.Do(SovietTeams, function(team)
			if not team[2][diff] then return end
			if active[team[1]] and #RA2.Alive(active[team[1]]) > 0 then return end
			if team[4] and not team[4]() then return end
			for _, u in ipairs(team[3]) do
				if #Soviets.GetActorsByType(factoryFor(u)) == 0 then return end
			end
			eligible[#eligible + 1] = team
			total = total + team[5]
		end)

		if #eligible == 0 then
			Trigger.AfterDelay(DateTime.Seconds(10), nextTeam)
			return
		end

		local pick = Utils.RandomInteger(0, total)
		local team = eligible[#eligible]
		for _, t in ipairs(eligible) do
			pick = pick - t[5]
			if pick < 0 then
				team = t
				break
			end
		end

		-- One team at a time; if a factory dies mid-build its callback never comes, so give up after 3 minutes.
		buildToken = buildToken + 1
		local token = buildToken
		active[team[1]] = { }
		BuildTeam(team[3], factoryFor, function(units)
			if token ~= buildToken then return end
			buildToken = buildToken + 1
			active[team[1]] = units
			if #units > 0 then
				SovietTeamsBuilt = (SovietTeamsBuilt or 0) + 1
				team[6](units)
			end
			Trigger.AfterDelay(DateTime.Seconds(TeamInterval[Difficulty]), nextTeam)
		end)
		Trigger.AfterDelay(DateTime.Seconds(180), function()
			if token == buildToken then
				buildToken = buildToken + 1
				nextTeam()
			end
		end)
	end
	nextTeam()
end

-- [Tanya Can Swim], [Tanya Can Swim Text], [Diable Tanya 2], [2 extra Rocketeers], crates
SetupHints = function()
	if Difficulty ~= "hard" then
		RA2.OnCellTag("Tanya Can Swim", function() RA2.Message("MISSION:ALL02f") end, function(a) return a == Tanya end)
	end

	local swimHintOff = false
	Utils.Do(RA2.Tagged("Diable Tanya 2"), function(a)
		Trigger.OnKilled(a, function() swimHintOff = true end)
	end)
	RA2.OnCellTag("Tanya Can Swim Text", function()
		if not swimHintOff then RA2.Message("MISSION:ALL02f") end
	end, function(a) return a == Tanya end)

	local extra = RA2.Tagged("2 extra Rocketeers")
	local found = false
	Utils.Do(extra, function(r)
		Trigger.OnDiscovered(r, function(self, discoverer)
			if found or discoverer ~= Allies then return end
			found = true
			ExtraRocketeersFound = true
			RA2.ChangeOwner(extra, Allies)
			RA2.Flash(extra)
			RA2.Speech("Mis_A5_AllSoldier2")
			RA2.Sound("Bonus")
			RA2.Ping(64, HSLColor.Green)
		end)
	end)

	Utils.Do(CrateDrops, function(drop)
		local names = RA2Data.TaggedActors[drop[1]] or { }
		for i, name in ipairs(names) do
			local a = Map.NamedActor(name)
			if a and not a.IsDead then
				local wp = drop[2][i] or drop[2][1]
				local crate = type(drop[3]) == "table" and drop[3][i] or drop[3]
				Trigger.OnKilled(a, function()
					Actor.Create(crate, true, { Owner = Neutral, Location = RA2.WP(wp) })
					CratesDropped = (CratesDropped or 0) + 1
				end)
			end
		end
	end)
end

-- [Tanya Shot], [Tanya Dead]
SetupTanya = function()
	local shot = false
	Trigger.OnDamaged(Tanya, function()
		if shot then return end
		shot = true
		RA2.Message("MISSION:ALL02g", HSLColor.Red)
	end)

	Trigger.OnKilled(Tanya, function()
		RA2.Message("MISSION:ALL02h", HSLColor.Red)
		RA2.Speech("Mis_A1_EvaTanyaDeath")
		Trigger.AfterDelay(DateTime.Seconds(3), function() Allies.MarkFailedObjective(TanyaObjective) end)
	end)
end

-- [Ambient Effects], [Ambients 2]
SetupAmbience = function()
	local sounds = {
		{ "_Amb_WindPlains", 98 }, { "_Amb_WindCold", 1 }, { "_Amb_WindPlains", 7 }, { "_Amb_WindPlains", 15 },
		{ "_Amb_WindPlains", 17 }, { "_Amb_BirdsNightOwl", 38 }, { "_Amb_WindCold", 64 }, { "_Amb_BirdsNightOwl", 66 },
		{ "_Amb_WindPlains", 0 }, { "_Amb_WindPlains", 67 }, { "_Amb_WindPlains", 68 }, { "_Amb_WindPlains", 69 },
		{ "_Amb_WindPlains", 70 },
		{ "_Amb_BirdsNightOwl", 26 }, { "_Amb_WindPlains", 71 }, { "_Amb_WindCold", 72 }, { "_Amb_WindCold", 73 },
		{ "_Amb_WavesLake", 74 }, { "_Amb_BirdsNightOwl", 75 }, { "_Amb_WindPlains", 75 }, { "_Amb_WindCold", 77 },
		{ "_Amb_WindPlains", 78 }, { "_Amb_BirdsNightOwl", 79 }
	}
	Utils.Do(sounds, function(s) RA2.Ambient(s[1], s[2]) end)
end
