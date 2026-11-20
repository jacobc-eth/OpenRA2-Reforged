--[[
   Copyright (c) The OpenRA Developers and Contributors
   This file is part of OpenRA, which is free software. It is made
   available to you under the terms of the GNU General Public License
   as published by the Free Software Foundation, either version 3 of
   the License, or (at your option) any later version. For more
   information, see COPYING.
]]

-- Red Alert 2, Soviet mission 2: "Operation: Hostile Shore" (Florida coast).
-- A Lua re-implementation of the original map triggers (SOV02T.MAP). Map, briefing, text and speech are
-- converted from the player's own game files at startup; see ra2-campaign.lua and campaign/ra2/missions.yaml.
--
-- Flow (original trigger names in brackets):
--  1. Amphibious transports land Rhinos and Conscripts on the beach [PC Tank 1/2, wave 2.1-2.5; 2.1, 2.4 and
--     2.5 only on Easy/Normal], then turn back [Transports Off, Transports Get Off Hard]. General Vladimir's
--     Dreadnought shells the beach pillboxes and the hotels behind them [Vlad Shoots, Reveal Vlad Targets].
--     Once the first wave is ashore the controls unlock and the radar on the hill is yours [Unlock, Give PC Radar].
--  2. Objective 1: force a landing and build a base [Objective 1]. Destroying the pillbox on the landing site
--     brings the MCV [Land the MCV, MCV Landed Hint, Destroy MCV Team, Change MCV House, Send MCV Boat Away].
--  3. The Construction Yard completes Objective 1 and gives Objective 2: destroy all enemy forces [Objective 2,
--     Objective 2 Sounds, Remind Player of Object]. The Americans start producing and sending their AI teams
--     [Player has Built, American Troops Build, AITriggerTypes]; moving inland brings two Grizzlies
--     [USA 1st Attack]; a destroyer raids the beach after 10 minutes [American Destroyer Attack].
--  4. Building a submarine, pushing south or 10 minutes passing sends Vladimir on a charge into the harbour
--     [Player has built sub, Player has attacked, Player's Time has Run Out, Vladimir's Attack]; the American
--     fleet ambushes him [Destroyer Attack, Kill Vlad!], he flees and leaves you submarines
--     [Free Subs have Arrived, Free Subs Easy].
--  5. Destroying the Construction Yard makes the Americans sell out and attack with everything [End Mission].
--     Every American and German unit and building destroyed wins [Player Wins, Player Win - Final];
--     losing everything fails [Player Loses].
--  Also: fleet warning [Fleet Detected, Fleet Destroyed], radar movies [Play Build Fleet Movie, Build a Fleet -
--  Catch All], sub hint [Enable Tab Flip, Flip Tab for Sub], paratroopers after heavy losses [Send in More
--  Troops!, Para Reinforcement Audio], panicking civilians, secret crates and ambient sounds.

-- RA2 [General] TeamDelays=1000,750,500 frames between AI team launches (Easy/Normal/Hard).
TeamDelay = { easy = 70, normal = 50, hard = 35 }

-- The original's AI teams ([AITriggerTypes] + [TeamTypes] + [TaskForces]), per difficulty.
-- Ready(): the AI trigger condition. Script: what the team does (from its ScriptType).
AITeams =
{
	{ Name = "America Defense", Units = { "e1", "e1", "e1", "e1" }, Max = 2, Weight = 70,
		Difficulties = { easy = true, normal = true, hard = true }, Ready = function() return Owns(America, "gapile") end, Script = "Defend" },
	{ Name = "America GI Attack", Units = { "e1", "e1", "e1", "e1", "e1", "e1" }, Max = 3, Weight = 70,
		Difficulties = { easy = true, normal = true, hard = true }, Ready = function() return Owns(USSR, "nahand") end, Script = "Attack" },
	{ Name = "America Armor Attack", Units = { "mtnk", "mtnk" }, Max = 2, Weight = 50,
		Difficulties = { normal = true, hard = true }, Ready = function() return Owns(USSR, "naweap") end, Script = "Attack" },
	{ Name = "American Navy", Units = { "dest" }, Max = 1, Weight = 30, Naval = true,
		Difficulties = { normal = true, hard = true }, Ready = function() return Owns(USSR, "nayard") end, Script = "Navy" },
	{ Name = "America Hard Attack", Units = { "mtnk", "mtnk", "mtnk", "mtnk", "e1", "e1", "e1", "e1", "e1", "e1" }, Max = 1, Weight = 60,
		Difficulties = { hard = true }, Ready = function() return Owns(America, "gaweap") end, Script = "Hunt" },
	{ Name = "American Engineer", Units = { "engineer" }, Max = 1, Weight = 30,
		Difficulties = { easy = true, normal = true, hard = true }, Ready = function() return Owns(USSR, "napowr") end, Script = "Engineer" },
	{ Name = "America Mixed Team", Units = { "mtnk", "e1", "e1", "e1", "e1" }, Max = 1, Weight = 50,
		Difficulties = { easy = true, normal = true, hard = true }, Ready = function() return Owns(America, "gaweap") end, Script = "Mixed" },
	{ Name = "America Big Attack", Units = { "mtnk", "mtnk", "mtnk", "mtnk", "mtnk", "mtnk" }, Max = 1, Weight = 500,
		Difficulties = { normal = true, hard = true }, Ready = function() return #USSR.GetActorsByType("htnk") >= 10 end, Script = "Attack" }
}

-- The landing waves: { team, transport start waypoint, landing waypoint, cargo, Easy/Normal only }.
LandingWaves =
{
	{ "PC Landers 2", 3, 0, { "htnk", "htnk" } },
	{ "PC Landers 3", 4, 22, { "htnk", "htnk" } },
	{ "Wave 2.2", 3, 23, { "e2", "e2", "e2", "e2", "e2", "e2" } },
	{ "wave 2.3", 4, 45, { "e2", "e2", "e2", "e2", "e2", "e2" } },
	{ "Wave 2.1", 19, 42, { "htnk", "htnk" }, true },
	{ "wave 2.4", 25, 43, { "e2", "e2", "e2", "e2", "e2", "e2" }, true },
	{ "Wave 2.5", 26, 30, { "htnk", "htnk" }, true }
}

-- Secret crates: a crate appears where the tagged object is destroyed or entered (captured).
CrateDrops = { ["create crate ba"] = 52, ["AZ Crate"] = 51, ["BB Crate"] = 53, ["Secret Crate Truck BH"] = 59,
	["Secret Crate BI"] = 60, ["Secret Crate BJ"] = 61, ["Secret Crate BK"] = 62, ["Secret Crate BL"] = 63 }
CaptureCrates = { ["Secret Crate CV"] = 99, ["Secret Crate CR"] = 95 }

-- Original labels used by this mission (the importer exports exactly the quoted names it finds):
-- "MISSION:Sov02a" "MISSION:Sov02b" "MISSION:Sov02e" "MISSION:Sov02f" "MISSION:Sov02g" "MISSION:Sov02h"
-- "MISSION:Objective1" "MISSION:ALL01q" "EVA_NewMissionObjective" "EVA_ReinforcementsReady" "EVA_EnemyFleetDetected"
-- "Unit_Sofia_Sub" "CivAllFear" "_Amb_CricketChirps" "_Amb_CricketBed" "_Amb_BirdsBeach" "_Amb_BirdsJungle1"
-- "_Amb_BirdsJungle2" "_Amb_BirdsTemperate1" "_Amb_BirdsTemperate2" "_Amb_BirdsHarbor" "_Amb_OceanHeavy"
-- "_Amb_OceanLight" "_Amb_UrbanMurmur1" "_Amb_UrbanMurmur2"

WorldLoaded = function()
	USSR = Player.GetPlayer("Confederation")
	America = Player.GetPlayer("Americans")
	Germans = Player.GetPlayer("Germans")
	Russians = Player.GetPlayer("Russians")
	Africans = Player.GetPlayer("Africans")
	Civilians = Player.GetPlayer("NeutralHouse")
	Neutral = Player.GetPlayer("Neutral")

	RA2.InitPlayer(USSR)
	Difficulty = Difficulty or "normal"

	Vlad = Russians.GetActorsByType("vlad")[1]
	LandingObjective = USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov02a"))
	RA2.FocusCamera(RA2.WPos(98))

	SetupIntro()
	SetupLanding()
	SetupVladimir()
	SetupBase()
	SetupAmerica()
	SetupHints()
	SetupCivilians()
	SetupAmbience()
	SetupEnd()
end

Owns = function(player, type)
	return #player.GetActorsByType(type) > 0
end

-- A cell on the map edge closest to waypoint `n` that ships can use (transports, Vladimir, submarines).
WaterEdge = function(n)
	return Map.ClosestMatchingEdgeCell(RA2.WP(n), function(c) return Map.TerrainType(c) == "Water" end) or Map.ClosestEdgeCell(RA2.WP(n))
end

Distance = function(a, b)
	return math.abs(a.X - b.X) + math.abs(a.Y - b.Y)
end

ClosestTo = function(actors, cell)
	local best, bestD
	Utils.Do(actors, function(a)
		if a.IsDead then return end
		local d = Distance(a.Location, cell)
		if not bestD or d < bestD then best, bestD = a, d end
	end)
	return best
end

-- RA2 "Create Team" recruits existing units: the closest ones of a type to the team's origin waypoint.
Recruit = function(owner, type, n, count, exclude)
	local origin = RA2.WP(n)
	local units = Utils.Where(owner.GetActorsByType(type), function(a)
		return not a.IsDead and not (exclude and exclude(a))
	end)
	table.sort(units, function(a, b) return Distance(a.Location, origin) < Distance(b.Location, origin) end)
	local team = { }
	for i = 1, math.min(count, #units) do
		team[i] = units[i]
	end
	return team
end

-- [Lock Input], [Open Start], [Reveal at Start], [Reveal Beach], [Objective 1]
SetupIntro = function()
	RA2.Speech("EVA_EstablishBattlefieldControl")
	Utils.Do({ 98, 24, 23, 29, 30, 1, 21, 20 }, function(n) RA2.Reveal(n) end)

	Trigger.AfterDelay(DateTime.Seconds(20), function()
		RA2.Message("MISSION:Sov02a")
		RA2.Speech("EVA_NewMissionObjective")
	end)
end

-- [PC Tank 1/2], [wave 2.1-2.5], [Unlock], [Give PC Radar], [Transports Off], [Transports Get Off Hard]
SetupLanding = function()
	Trigger.AfterDelay(DateTime.Seconds(1), function()
		Utils.Do(LandingWaves, function(w)
			if w[5] and Difficulty == "hard" then return end
			Land(w[1], w[2], w[3], w[4])
		end)
	end)
end

-- One wave: the transport sails in, unloads on the beach, is handed to the Africans (the original's
-- "Change House") and turns back once the first wave is ashore.
Land = function(name, from, to, cargo)
	local result = Reinforcements.ReinforceWithTransport(USSR, "sapc", cargo, { RA2.WP(from), RA2.WP(to) }, nil,
		function(transport, passengers)
			transport.UnloadPassengers()
			transport.CallFunc(function()
				transport.Owner = Africans
				LandedWaves = (LandedWaves or 0) + 1
				if name == "Wave 2.2" then
					TransportsUnloadedSet()
				end

				-- [Transports Off] / [Transports Get Off Hard]: back out to sea.
				local leave
				leave = function()
					if transport.IsDead then return end
					if not TransportsUnloaded then
						Trigger.AfterDelay(DateTime.Seconds(1), leave)
						return
					end
					transport.Move(WaterEdge(55))
					transport.Destroy()
				end
				Trigger.AfterDelay(DateTime.Seconds(1), leave)
			end)
		end)
	Utils.Do(result[2] or { }, function(c)
		Trigger.OnAddedToWorld(c, function() LandedUnits = (LandedUnits or 0) + 1 end)
	end)
	return result[1]
end

-- Local "Transports Unloaded": [Unlock], [Give PC Radar]
TransportsUnloadedSet = function()
	if TransportsUnloaded then return end
	TransportsUnloaded = true
	RA2.Speech("EVA_BattlefieldControlOnline")
	RA2.Message("MISSION:ALL01q")
	local radar = RA2.Tagged("Give PC Radar")
	RA2.ChangeOwner(radar, USSR)
	RA2.Flash(radar)
end

-- [Vlad Shoots], [Reveal Vlad Targets], [Player has built sub], [Player has attacked],
-- [Player's Time has Run Out], [Vladimir's Attack], [Destroyer Attack]
SetupVladimir = function()
	if not Vlad then return end

	-- "Fire Missile Barrage": the two pillboxes covering the beach, then (after 30 s pauses) the hotels.
	local targets = { { 28, 0 }, { 58, 0 }, { 46, 30 }, { 48, 30 }, { 47, 30 }, { 49, 30 } }
	local step
	step = function(i)
		if VladCharging or Vlad.IsDead or not targets[i] then return end
		Trigger.AfterDelay(DateTime.Seconds(targets[i][2]) + 1, function()
			if VladCharging or Vlad.IsDead then return end
			local target = TargetNear(targets[i][1])
			if not target then return step(i + 1) end
			-- Computer players need to see their target.
			Actor.Create("camera.6c0", true, { Owner = Russians, Location = RA2.WP(targets[i][1]) })
			Vlad.Attack(target, false, true)
			VladShots = (VladShots or 0) + 1
			local waited = 0
			local check
			check = function()
				if VladCharging or Vlad.IsDead then return end
				waited = waited + 1
				if target.IsDead or waited >= 45 then
					Vlad.Stop()
					return step(i + 1)
				end
				Trigger.AfterDelay(DateTime.Seconds(1), check)
			end
			check()
		end)
	end
	Trigger.AfterDelay(DateTime.Seconds(1), function() step(1) end)

	Trigger.AfterDelay(DateTime.Seconds(60), function()
		Utils.Do({ 46, 47, 49, 48 }, function(n) RA2.Reveal(n) end)
	end)

	-- Any of: a submarine built, a unit crossing the line south towards the harbour, or ten minutes.
	local cells = RA2Data.CellTags["Player's Time has Run Out"]
	local line = cells and cells[1]
	local watch
	watch = function()
		if VladCharging then return end
		if Owns(USSR, "sub") then return VladimirsAttack() end
		if line and #Utils.Where(USSR.GetActors(), function(a)
			return not a.IsDead and a.HasProperty("Move") and a.Location.Y >= line.Y
		end) > 0 then
			return VladimirsAttack()
		end
		Trigger.AfterDelay(DateTime.Seconds(1), watch)
	end
	watch()
	Trigger.AfterDelay(DateTime.Seconds(600), VladimirsAttack)

	RA2.OnCellTag("Destroyer Attack", VladAmbushed, function(a) return a.Owner == Russians end)
end

-- What Vladimir's "Attack Waypoint" hits: the closest building (not sandbags) at the waypoint.
TargetNear = function(n)
	local cell = RA2.WP(n)
	local found = RA2.ActorsNear(cell, 2, function(a)
		return a.HasProperty("Health") and not a.HasProperty("Move") and a.Owner ~= Russians and a.Owner ~= USSR
			and a.Type ~= "gasand"
	end)
	return ClosestTo(found, cell)
end

-- [Vladimir's Attack]: "Vladmir's Crazy Attack" into the harbour and out to sea.
VladimirsAttack = function()
	if VladCharging or not Vlad or Vlad.IsDead then return end
	VladCharging = true
	-- Movie 77: Vladimir charges.
	RA2.RadarMovie("s02_p02e.bik")
	Vlad.Stop()
	Utils.Do({ 7, 8, 9, 8, 7, 10 }, function(n) Vlad.Move(RA2.WP(n), 1) end)
	Vlad.Move(WaterEdge(55))
	Vlad.CallFunc(function()
		VladFled = true
		RA2.Message("MISSION:Sov02f")
	end)
	Vlad.Destroy()

	-- The tagged cell may be occupied by another ship: close enough counts too.
	local near
	near = function()
		if Vlad.IsDead or VladAmbushedDone then return end
		if Distance(Vlad.Location, RA2.WP(9)) <= 3 then return VladAmbushed() end
		Trigger.AfterDelay(5, near)
	end
	near()
end

-- [Destroyer Attack], [Kill Vlad!], [Free Subs have Arrived], [Free Subs Easy]
VladAmbushed = function()
	if VladAmbushedDone then return end
	VladAmbushedDone = true
	-- Movie 78: the ambush.
	RA2.RadarMovie("s02_p03e.bik")
	Utils.Do({ 69, 60, 94, 96 }, function(n) RA2.Reveal(n) end)

	-- [Kill Vlad!]: "3 Destroyers" (one destroyer) closes in on Vladimir, then raids the beach.
	Actor.Create("camera.10c0", true, { Owner = America, Location = RA2.WP(9) })
	Utils.Do(Recruit(America, "dest", 11, 1, function(a) return a == PatrolBoat end), function(d)
		d.Stop()
		if Vlad and not Vlad.IsDead then d.Attack(Vlad) end
		Trigger.AfterDelay(DateTime.Seconds(20), function()
			if d.IsDead then return end
			d.Stop()
			d.AttackMove(RA2.WP(5), 3)
			IdleHunt(d)
		end)
	end)

	Trigger.AfterDelay(DateTime.Seconds(30), function()
		local types = { }
		for i = 1, (Difficulty == "easy" and 10 or 4) do types[i] = "sub" end
		FreeSubs = Reinforcements.Reinforce(USSR, types, { WaterEdge(55), RA2.WP(10) }, 15, function(s)
			-- The Easy team are veterans.
			if Difficulty == "easy" and s.HasProperty("GiveLevels") then s.GiveLevels(1, true) end
		end)
		RA2.Speech("EVA_ReinforcementsHaveArrived")
		RA2.Ping(36, HSLColor.Green)
	end)
end

-- [Land the MCV], [1 MCV Reinforce Voice], [MCV Landed Hint], [Destroy MCV Team], [Change MCV House],
-- [Send MCV Boat Away], [Objective 2], [Objective 2 Sounds], [Remind Player of Object], [Player has Built]
SetupBase = function()
	local pillbox = RA2.Tagged("Land the MCV")[1]
	if pillbox then
		Trigger.OnKilled(pillbox, LandMCV)
	else
		Trigger.AfterDelay(DateTime.Seconds(5), LandMCV)
	end

	RA2.OnOwned({ "nacnst" }, function()
		BaseBuilt = true
		RA2.Message("MISSION:Objective1")
		-- Give Objective 2 before completing Objective 1, or completing it would end the mission.
		DestroyObjective = DestroyObjective or USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov02b"))
		USSR.MarkCompletedObjective(LandingObjective)
		Trigger.AfterDelay(DateTime.Seconds(10), function()
			RA2.Message("MISSION:Sov02b")
			RA2.Speech("EVA_NewMissionObjective")
		end)
		RA2.Reminder("MISSION:Sov02b", 31, 75, function() return Won end)

		StartAmerica()
		WatchInland()
	end)
end

LandMCV = function()
	if MCVComing then return end
	MCVComing = true
	Trigger.AfterDelay(DateTime.Seconds(10), function() RA2.Speech("EVA_ReinforcementsHaveArrived") end)

	local result = Reinforcements.ReinforceWithTransport(Africans, "sapc", { "smcv" }, { RA2.WP(16), RA2.WP(57) }, nil,
		function(transport, cargo)
			transport.UnloadPassengers()
			transport.CallFunc(function()
				Trigger.AfterDelay(DateTime.Seconds(1), function()
					-- Local "MCV Landed"
					MCVLanded = true
					RA2.ChangeOwner({ MCV }, USSR)
					RA2.Flash({ MCV })
					RA2.Ping(42, HSLColor.Green)
					RA2.Message("MISSION:Sov02g")
					RA2.Speech("EVA_ReinforcementsReady")
					if not transport.IsDead then
						transport.Move(WaterEdge(55))
						transport.Destroy()
					end
				end)
			end)
		end)
	MCVBoat = result[1]
	MCV = (result[2] or { })[1]
end

-- [USA 1st Attack]: a unit crossing inland (west of the beach) once the base stands.
WatchInland = function()
	local cells = RA2Data.CellTags["USA 1st Attack"]
	local line = cells and cells[1]
	if not line then return end
	local check
	check = function()
		local crossed = Utils.Where(USSR.GetActors(), function(a)
			return not a.IsDead and a.HasProperty("Move") and a.Location.X <= line.X
		end)
		if #crossed > 0 then return USAFirstAttack() end
		Trigger.AfterDelay(DateTime.Seconds(1), check)
	end
	check()
end

USAFirstAttack = function()
	if FirstAttack then return end
	FirstAttack = Recruit(America, "mtnk", 31, 2)
	RA2.Reveal(54)
	Utils.Do(FirstAttack, function(t)
		t.Stop()
		t.AttackMove(RA2.WP(64), 2)
		IdleHunt(t)
	end)
end

-- [Boat Patrol], [American Destroyer Attack]
SetupAmerica = function()
	Utils.Do({ America, Germans }, function(p)
		Utils.Do(p.GetActorsByType("cmin"), function(a)
			if a.HasProperty("FindResources") then a.FindResources() end
		end)
	end)

	PatrolBoat = Recruit(America, "dest", 6, 1)[1]
	if PatrolBoat then
		PatrolBoat.Patrol({ RA2.WP(15), RA2.WP(6) }, true, 25)
	end

	Trigger.AfterDelay(DateTime.Seconds(600), function()
		local raider = Recruit(America, "dest", 6, 1)[1]
		if not raider then return end
		Actor.Create("camera.10c0", true, { Owner = America, Location = RA2.WP(10) })
		raider.Stop()
		raider.AttackMove(RA2.WP(10), 3)
		IdleHunt(raider)
	end)
end

-- [American Troops Build]: "Production Begins" + "AI triggers begin". A weighted pick among the AI teams
-- whose conditions hold, one team at a time, every TeamDelay seconds.
StartAmerica = function()
	if AmericaStarted then return end
	AmericaStarted = true
	AmericanTeams = { }
	local launch
	launch = function()
		if Won then return end
		local eligible = Utils.Where(AITeams, function(t)
			if not t.Difficulties[Difficulty] or not t.Ready() then return false end
			AmericanTeams[t.Name] = Utils.Where(AmericanTeams[t.Name] or { }, function(team) return #RA2.Alive(team) > 0 end)
			if #AmericanTeams[t.Name] >= t.Max then return false end
			if t.Naval then return Owns(America, "gayard") end
			for _, u in ipairs(t.Units) do
				if u == "mtnk" and not Owns(America, "gaweap") then return false end
				if (u == "e1" or u == "engineer") and not Owns(America, "gapile") then return false end
			end
			return true
		end)
		if #eligible == 0 then
			Trigger.AfterDelay(DateTime.Seconds(5), launch)
			return
		end

		local total = 0
		Utils.Do(eligible, function(t) total = total + t.Weight end)
		local pick = Utils.RandomInteger(0, total)
		local team = eligible[#eligible]
		for _, t in ipairs(eligible) do
			pick = pick - t.Weight
			if pick < 0 then
				team = t
				break
			end
		end

		BuildTeam(team, function(units)
			AmericanTeams[team.Name] = AmericanTeams[team.Name] or { }
			table.insert(AmericanTeams[team.Name], units)
			TeamsLaunched = (TeamsLaunched or 0) + 1
			RunTeam(team, units)
			Trigger.AfterDelay(DateTime.Seconds(TeamDelay[Difficulty]), launch)
		end)
	end
	Trigger.AfterDelay(DateTime.Seconds(10), launch)
end

BuildTeam = function(team, done)
	if team.Naval then
		-- RV's Destroyer isn't buildable by the Americans' faction: pay for it and launch it at the Naval Yard.
		Trigger.AfterDelay(DateTime.Seconds(20), function()
			if not Owns(America, "gayard") then return done({ }) end
			America.Cash = math.max(0, America.Cash - 1000)
			done(Reinforcements.Reinforce(America, team.Units, { RA2.WP(6) }))
		end)
		return
	end

	-- Each factory builds its share of the team; the team leaves when all of it is ready.
	RA2.BuildTeam(America, team.Units, function(u) return u == "mtnk" and "gaweap" or "gapile" end, function(units)
		if Won then return end
		done(units)
	end)
end

-- The team scripts: "General Base Defense", "American Attack", "Destrpoyer Behavior", "Attack Anything",
-- "Engineer Attack" and "Clever American Attack".
RunTeam = function(team, units)
	if #units == 0 then return end
	if team.Script == "Defend" then
		Utils.Do(units, function(u) u.AttackMove(RA2.WP(31), 3) end)
		return
	end

	if team.Script == "Engineer" then
		local plant = ClosestTo(USSR.GetActorsByType("napowr"), units[1].Location)
		Utils.Do(units, function(u)
			if plant and u.HasProperty("Capture") then u.Capture(plant) end
		end)
		return
	end

	local target
	if team.Script == "Attack" then
		local building = ClosestTo(USSR.GetActorsByTypes({ "naweap", "nahand", "nayard", "nacnst", "napowr" }), units[1].Location)
		target = building and building.Location
	elseif team.Script == "Navy" then
		target = RA2.WP(10)
	elseif team.Script == "Mixed" then
		target = RA2.WP(37)
	end

	Utils.Do(units, function(u)
		if target then u.AttackMove(target, 3) end
		IdleHunt(u)
	end)
end

-- [Fleet Detected], [Fleet Destroyed], [Play Build Fleet Movie], [Play Fleet if A Refine], [Build a Fleet -
-- Catch All], [Enable Tab Flip], [Flip Tab for Sub], [Send in More Troops!], [Para Reinforcement Audio], crates
SetupHints = function()
	Utils.Do(RA2.Tagged("Fleet Destroyed"), function(d)
		Trigger.OnKilled(d, function() FleetDestroyed = true end)
	end)
	RA2.OnOwned({ "nahand" }, function()
		if FleetDestroyed then return end
		FleetDetected = true
		RA2.Reveal(9)
		RA2.Ping(9, HSLColor.Red)
		RA2.Speech("EVA_EnemyFleetDetected")
		RA2.Message("MISSION:Sov02e", HSLColor.Red)
	end)

	-- Movie 76 (build a fleet): on the first refinery the player owns (built or captured), or after 5 minutes.
	local fleetMovie = function()
		if FleetMovie then return end
		FleetMovie = true
		RA2.RadarMovie("s02_p01e.bik")
		if not Owns(USSR, "nayard") then
			Trigger.AfterDelay(DateTime.Seconds(2), function() RA2.Message("MISSION:Sov02h") end)
		end
	end
	RA2.OnOwned({ "narefn", "garefn" }, fleetMovie)
	Trigger.AfterDelay(DateTime.Seconds(300), fleetMovie)

	RA2.OnOwned({ "nayard" }, function()
		Trigger.AfterDelay(DateTime.Seconds(5), function()
			SubHint = true
			RA2.Speech("Unit_Sofia_Sub")
		end)
	end)

	-- Easy/Normal: ten veteran Conscripts drop in once 14 units are lost.
	if Difficulty ~= "hard" then
		local losses
		losses = function()
			if USSR.UnitsLost < 14 then
				Trigger.AfterDelay(DateTime.Seconds(2), losses)
				return
			end
			MoreTroops = true
			Utils.Do({ 0, 1 }, function(i)
				Trigger.AfterDelay(DateTime.Seconds(i), function()
					RA2.Paradrop(USSR, { "e2", "e2", "e2", "e2", "e2" }, RA2.WP(40), function(c)
						MoreTroopsLanded = (MoreTroopsLanded or 0) + 1
						if c.HasProperty("GiveLevels") then c.GiveLevels(1, true) end
					end)
				end)
			end)
			Trigger.AfterDelay(DateTime.Seconds(20), function()
				RA2.Speech("EVA_ReinforcementsHaveArrived")
				RA2.Ping(40, HSLColor.Green)
			end)
		end
		losses()
	end

	for trigger, wp in pairs(CrateDrops) do
		Utils.Do(RA2.Tagged(trigger), function(a)
			Trigger.OnKilled(a, function()
				Actor.Create("crate", true, { Owner = Neutral, Location = RA2.WP(wp) })
			end)
		end)
	end

	-- [Secret Crate CV/CR]: "Entered by" the player = an Engineer capturing a German refinery.
	for trigger, wp in pairs(CaptureCrates) do
		local refinery = RA2.Tagged(trigger)[1]
		if refinery then
			local check
			check = function()
				if refinery.IsDead then return end
				if refinery.Owner == USSR then
					CapturedRefineries = (CapturedRefineries or 0) + 1
					Actor.Create("crate", true, { Owner = Neutral, Location = RA2.WP(wp) })
					return
				end
				Trigger.AfterDelay(DateTime.Seconds(1), check)
			end
			check()
		end
	end
end

-- [Make Civlians Freak], [North Civis], [Freak 3]: discovered civilians panic ("9 Civilians", "9 Civies North",
-- "6 Civies South" teams; the north ones not before 30 s).
SetupCivilians = function()
	local panic = function(tagged, wp)
		local civilians = RA2.Tagged(tagged)
		Utils.Do(RA2.ActorsNear(RA2.WP(wp), 6, function(a)
			return a.Owner == Civilians and a.HasProperty("Move") and string.sub(a.Type, 1, 3) == "civ"
		end), function(c) civilians[#civilians + 1] = c end)
		RA2.Sound("CivAllFear")
		PanickedGroups = (PanickedGroups or 0) + 1
		Utils.Do(civilians, function(c)
			if c.IsDead then return end
			if c.HasProperty("Panic") then c.Panic() else c.Scatter() end
		end)
	end

	local onDiscovered = function(tagged, wp, notBefore)
		local fired = false
		Utils.Do(RA2.Tagged(tagged), function(c)
			Trigger.OnDiscovered(c, function(self, discoverer)
				if fired or discoverer ~= USSR then return end
				fired = true
				local wait = math.max(1, DateTime.Seconds(notBefore) - DateTime.GameTime)
				Trigger.AfterDelay(wait, function() panic(tagged, wp) end)
			end)
		end)
	end
	onDiscovered("Make Civlians Freak", 38, 0)
	onDiscovered("North Civis", 41, 30)
	onDiscovered("Freak 3", 44, 0)
end

-- [Ambient Crickets], [Ambient Birds], [Ambient Ocean], [Ambient Urban]
SetupAmbience = function()
	local sounds = {
		{ "_Amb_CricketChirps", 76 }, { "_Amb_CricketChirps", 77 }, { "_Amb_CricketBed", 78 }, { "_Amb_CricketBed", 79 },
		{ "_Amb_CricketBed", 80 }, { "_Amb_CricketBed", 81 }, { "_Amb_CricketChirps", 82 }, { "_Amb_CricketBed", 90 },
		{ "_Amb_CricketChirps", 91 }, { "_Amb_CricketChirps", 92 },
		{ "_Amb_BirdsBeach", 65 }, { "_Amb_BirdsJungle1", 66 }, { "_Amb_BirdsBeach", 67 }, { "_Amb_BirdsJungle2", 68 },
		{ "_Amb_BirdsTemperate1", 69 }, { "_Amb_BirdsTemperate2", 70 }, { "_Amb_BirdsJungle1", 71 }, { "_Amb_BirdsBeach", 72 },
		{ "_Amb_BirdsJungle1", 73 }, { "_Amb_BirdsHarbor", 6 }, { "_Amb_BirdsHarbor", 12 },
		{ "_Amb_OceanHeavy", 97 }, { "_Amb_OceanHeavy", 43 }, { "_Amb_OceanHeavy", 42 }, { "_Amb_OceanHeavy", 23 },
		{ "_Amb_OceanHeavy", 83 }, { "_Amb_OceanHeavy", 84 }, { "_Amb_OceanHeavy", 38 }, { "_Amb_OceanHeavy", 11 },
		{ "_Amb_OceanLight", 85 }, { "_Amb_OceanLight", 86 }, { "_Amb_OceanLight", 13 }, { "_Amb_OceanLight", 14 },
		{ "_Amb_OceanLight", 87 }, { "_Amb_OceanHeavy", 88 }, { "_Amb_OceanHeavy", 89 },
		{ "_Amb_UrbanMurmur1", 74 }, { "_Amb_UrbanMurmur2", 75 }
	}
	Utils.Do(sounds, function(s) RA2.Ambient(s[1], s[2]) end)
end

-- [End Mission], [Player Wins], [All to Cheer], [Player Win - Final], [Player Loses]
SetupEnd = function()
	local conyard = RA2.Tagged("End Mission")[1]
	if conyard then
		Trigger.OnKilled(conyard, function()
			-- "Fire Sale" + "All to Hunt"
			FireSale = true
			local hunt = function(a)
				if a.IsDead or not a.HasProperty("Hunt") then return end
				a.Stop()
				a.Hunt()
				IdleHunt(a)
			end
			Utils.Do(America.GetActors(), function(a)
				if a.IsDead then return end
				if a.HasProperty("Sell") and not a.HasProperty("Move") then
					a.Sell()
				else
					hunt(a)
				end
			end)
			-- The crews leaving the sold buildings join in.
			Trigger.AfterDelay(DateTime.Seconds(5), function()
				Utils.Do(America.GetActors(), function(a)
					if not a.IsDead and a.HasProperty("Hunt") and a.IsIdle then hunt(a) end
				end)
			end)
		end)
	end

	local check
	check = function()
		if America.HasNoRequiredUnits() and Germans.HasNoRequiredUnits() then
			Won = true
			Trigger.AfterDelay(DateTime.Seconds(5), function()
				DestroyObjective = DestroyObjective or USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov02b"))
				USSR.MarkCompletedObjective(DestroyObjective)
				USSR.MarkCompletedObjective(LandingObjective)
			end)
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), check)
	end
	check()

	-- Checked from 20 s on, once the landing craft are in.
	local lost
	lost = function()
		if Won then return end
		if USSR.HasNoRequiredUnits() then
			Lost = true
			USSR.MarkFailedObjective(DestroyObjective or LandingObjective)
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), lost)
	end
	Trigger.AfterDelay(DateTime.Seconds(20), lost)
end
