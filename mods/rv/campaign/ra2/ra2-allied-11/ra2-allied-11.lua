--[[
   Copyright (c) The OpenRA Developers and Contributors
   This file is part of OpenRA, which is free software. It is made
   available to you under the terms of the GNU General Public License
   as published by the Free Software Foundation, either version 3 of
   the License, or (at your option) any later version. For more
   information, see COPYING.
]]

-- Red Alert 2, Allied mission 11: "Operation: Fallout" (the Florida Keys).
-- A Lua re-implementation of the original map triggers (ALL11T.MAP). Map, briefing, text and speech are
-- converted from the player's own game files at startup; see ra2-campaign.lua and campaign/ra2/missions.yaml.
--
-- Flow (original trigger names in brackets):
--  1. Battlefield control is established over the Allied base on the Keys [Battlefield Control Hold, Reveal Known
--     Areas (Mk II)]. A Giant Squid grabs a cruise ship; the radar clip and a hint explain how Dolphins free it
--     [First Squid Attack (t=5), Civ Boat, Civ Call for Help, Squid Explanation, Dolphin Explanation, Dead Squid,
--     Make sure Civ Boat is gone]. Control comes online at 1:02 [Battlefield Control Online].
--  2. Objective 1: build a Chronosphere [Objective 1 Statement (Enable), Chronosphere is Built, Chronosphere Hint].
--     Meanwhile the Soviets land troops from amphibious transports and drop paratroopers, by difficulty
--     [BG2 Initial Patrols, BG2 Invader 1/2/3 Go (+ a/b/c landed teams and escorts), BG2 Para 1-3, BG2 Anti-Oil
--     Team (Enable 1/2, Go, a/b) after the player takes an oil derrick, BG2 Seaborn Attk (warfactory up),
--     Enable Persistent Teams: Recur Invader 1/2a/2b (+ landed teams), Sea Attk, ParaTeam 4/5,
--     Stop CK Attackers]. Engineers come to repair the two bridges whenever they fall [Mainland/Base Isle Brdg
--     Fixers 1-3].
--  3. Once the Chronosphere is built (or after 16/21/31 minutes on Hard/Normal/Easy) the Soviets arm their
--     nuclear missiles in Cuba [Heeeere's Cuuuba, Reveal BG Base, Nuke Silos to BG2, Power transfer to Nuke,
--     Reveal Nukes, Objective 2 Statement, Play 1st Romanov Movie, Return Camera to CU, Create BG Defense Teams,
--     BG2 AITrig & Prod Start, _AAA Disable Recursives, Ack! They see us (Hard)]: Objective 2, neutralize the
--     three silos. The base answers attacks and the island's zone defenders patrol [BG2 Base Response (E/M/H),
--     Zone Defenders Go 1/2], Cuban landings come every five minutes until both naval yards are gone
--     [1st/2nd/3rd Teams Go, 300/600/900 CO/CN Team + SAPC exit, Disable Cuba Invasion Teams], the AI builds its
--     teams ([AITriggerTypes] by difficulty) and the silos fire at the player's base [NUKE Targeting 1-3].
--  4. Destroying the three silos wins [Win (Nukes KIA) (Enabler), Win (Play Movie), Win (Nukes All Finished),
--     Win (Cheer), Win (Game Over)]. Losing everything fails the mission [_Loss (Occurs), _Loss (Game Over)].
--  Also: [Play Crickets/Beach Birds/Harbor Birds/Urban Murmur/Light Surf/Hvy Surf Sounds 1-2].
--  Not ported: [ BG2 ParaTeam 2] (disabled, never enabled), [ BG2 Invader 3a] (owned by a house the map doesn't
--  have; [BG2 Invader 3a Go] does the same), [Got Gap Generator?] (sets a local nothing reads), [NUKE Targeting
--  1-3] (enabled on no difficulty, so the chain never runs: the silos use the AI's own targeting), [Mainland/Base
--  Isle Brdg Fixers3] (attached to nothing). "Resize Player View" in [Reveal BG Base]: the converted map's
--  playable area already includes the Cuban base. Engine effects with no Lua equivalent: Lock/Unlock input,
--  "Make side cheer", "Make ally/enemy" (the stances are fixed from the start).

-- Seconds for the timed triggers. Tests shorten these before WorldLoaded reads them.
Schedule = {
	SquidAttack = 5, ControlOnline = 62, ObjectiveReminders = 90, ObjectiveInterval = 120,
	Invader1 = 90, Para1 = 150, Invader2 = 240, Para23 = 360, AntiOilHard = 600, Invader3Delay = 15,
	RecurInvader1 = 300, RecurInvader2a = 300, RecurInvader2b = 450, SeaAttack = 625, Para4 = 420, Para5 = 500,
	Cuba = { easy = 1860, normal = 1260, hard = 960 }, CubaTeams = 300, ChronoHint = 290,
	FirstNuke = 720, NukeInterval = 720
}

-- [AITriggerTypes]: seconds between AI teams and teams in the field at once. The map doesn't set TeamDelays, so
-- rules.ini's 2000,2500,3500 frames apply. RA2 indexes these by AI difficulty with Hard first (the rules.ini
-- comment says easy-first, but then Hard would be the slowest): Hard 133 s, Normal 167 s, Easy 233 s.
TeamDelay = { easy = 233, normal = 167, hard = 133 }
MaxAttackTeams = { easy = 1, normal = 2, hard = 3 }
MaxDefenseTeams = 2
-- The AI builds its teams at RA2's pace ([General] BuildSpeed=.7: 0.7 minutes per 1000 credits at one factory):
-- Conscripts to Desolators average about 8 s, Rhinos, V3s and Terror Drones about 30 s, ships about 40 s.
RA2.BuildSeconds = { Infantry = 8, Vehicle = 30, Ship = 40, Aircraft = 30 }
-- [General] CampaignMoneyDeltaEasy/Hard (rules.ini: 50/-50, i.e. +-5000 on the player's 10000).
MoneyDelta = { easy = 5000, normal = 0, hard = -5000 }
-- Seconds between two rebuilt base nodes of the Cuban base ("Production Begins").
BaseBuildDelay = { easy = 40, normal = 30, hard = 20 }

-- Original labels used by this mission (the importer exports exactly the quoted names it finds):
-- "MISSION:All01q" "MISSION:All11a1" "MISSION:All11a2" "MISSION:All11a3" "MISSION:All11b1" "MISSION:All11b2"
-- "MISSION:All11c1" "MISSION:All11c2" "MISSION:All11d" "MISSION:All11e1" "MISSION:All11e2" "MISSION:All11zz"
-- "CameraSwitch" "_Amb_CricketBed" "_Amb_BirdsBeach" "_Amb_BirdsHarbor" "_Amb_UrbanMurmur2" "_Amb_OceanLight"
-- "_Amb_OceanHeavy"

SovietVehicles = { htnk = true, v3 = true, htk = true, dron = true, apoc = true, harv = true }
SovietShips = { sapc = true, sqd = true, sub = true, hyd = true, dred = true }

-- The converted map's playable area (map.yaml Bounds 10,26,77,318 in map cells: u = (x - y) / 2, v = x + y),
-- which includes the view the original widens to once Cuba is revealed. Team origins beyond it (the map edges)
-- are replaced by the closest point inside.
PlayableU = { 10, 86 }
PlayableV = { 26, 343 }

InBounds = function(cell, margin)
	margin = margin or 0
	local u = (cell.X - cell.Y) / 2
	local v = cell.X + cell.Y
	return u >= PlayableU[1] + margin and u <= PlayableU[2] - margin and v >= PlayableV[1] + margin and v <= PlayableV[2] - margin
end

-- The first cell on the way from `from` to `to` that lies well inside the playable area.
EntryToward = function(from, to)
	for i = 0, 40 do
		local c = CPos.New(from.X + math.floor((to.X - from.X) * i / 40), from.Y + math.floor((to.Y - from.Y) * i / 40))
		if InBounds(c, 2) then return c end
	end
	return to
end

-- Waypoint cells of a route that units can be sent to.
RouteCells = function(waypoints)
	local cells = { }
	Utils.Do(waypoints, function(n)
		local c = RA2.WP(n)
		if c and InBounds(c, 1) then cells[#cells + 1] = c end
	end)
	return cells
end

WorldLoaded = function()
	Allies = Player.GetPlayer("Player")
	Silos = Player.GetPlayer("BadGuy1")
	Soviets = Player.GetPlayer("BadGuy2")
	Reactors = Player.GetPlayer("BadGuy3")
	Civilians = Player.GetPlayer("Civilian1")
	CruiseLine = Player.GetPlayer("Other1")
	Derricks = Player.GetPlayer("Other2")
	Neutral = Player.GetPlayer("Neutral")

	RA2.InitPlayer(Allies)
	Difficulty = Difficulty or "normal"
	Allies.Cash = Allies.Cash + MoneyDelta[Difficulty]
	Assigned = { }
	AITeamsSent = 0
	Landings = 0
	Paradrops = 0

	NukeSilos = RA2.Tagged("Win (Nukes KIA)")
	RA2.FocusCamera(RA2.WPos(98))

	SetupObjectives()
	SetupIntro()
	SetupSquid()
	SetupInvasions()
	SetupBridges()
	SetupCuba()
	SetupBaseResponse()
	SetupZoneDefenders()
	SetupAITeams()
	SetupAmbience()
	SetupFailure()
end

-- Both objectives are in the briefing. [Objective 1 Statement Enable], [Objective 1 Statement],
-- [Chronosphere is Built], [Chronosphere Hint]
SetupObjectives = function()
	ChronoObjective = Allies.AddPrimaryObjective(RA2.Text("MISSION:All11d"))
	NukeObjective = Allies.AddPrimaryObjective(RA2.Text("MISSION:All11e1") .. " " .. RA2.Text("MISSION:All11e2"))

	Trigger.AfterDelay(DateTime.Seconds(Schedule.ObjectiveReminders), function()
		RA2.Every(Schedule.ObjectiveInterval, function() RA2.Message("MISSION:All11d") end, function() return ChronosphereUp end)
	end)

	RA2.OnOwned({ "gacsph" }, function()
		ChronosphereUp = true
		Allies.MarkCompletedObjective(ChronoObjective)
		Trigger.AfterDelay(DateTime.Seconds(Schedule.ChronoHint), function()
			RA2.Message("MISSION:All11b1")
			RA2.Message("MISSION:All11b2")
		end)
		-- [Heeeere's Cuuuba (CSphere Up)]
		CubaRevealed()
	end)
end

-- [Battlefield Control Hold], [Reveal Known Areas], [Reveal Known Areas Mk II], [Battlefield Control Online],
-- [Enable Persistent Teams], [BG2 Initial Patrols]
SetupIntro = function()
	RA2.Speech("EVA_EstablishBattlefieldControl")
	Utils.Do({ 32, 67, 66, 52, 53, 42, 60, 68, 69, 70, 71, 72, 73, 74, 75, 76, 38, 34 }, function(n) RA2.Reveal(n) end)

	Trigger.AfterDelay(DateTime.Seconds(Schedule.ControlOnline), function()
		RA2.Speech("EVA_BattlefieldControlOnline")
		RA2.Message("MISSION:All01q")
		ControlOnline = true

		-- BG2 Squid Patrol / BG2 Sub Patrol: the Soviet ships already at sea.
		local free = function(t) return Utils.Where(Soviets.GetActorsByType(t), function(a) return not Assigned[tostring(a)] end) end
		InitialPatrols = { TakeTypes(free("sqd"), { "sqd", "sqd", "sqd" }), TakeTypes(free("sub"), { "sub", "sub", "sub", "sub" }) }
		RunScript(InitialPatrols[1], { { "Loop", { 21, 22, 23, 28, 27, 44, 49, 26, 25, 29, 24, 20 } } })
		RunScript(InitialPatrols[2], { { "Loop", { 26, 99, 27, 28, 23, 24, 29, 25 } } })

		StartPersistentTeams()
	end)
end

-- [First Squid Attack (t=5)], [Civ Call for Help], [Squid Explanation], [Dolphin Explanation], [Dead Squid],
-- [Make sure Civ Boat is gone]
SetupSquid = function()
	CruiseShip = RA2.Tagged("Civ Call for Help")[1]
	Squid = RA2.Tagged("Dead Squid")[1]
	local cruiseRoute = function()
		if not CruiseShip or CruiseShip.IsDead then return end
		CruiseShip.Stop()
		Utils.Do({ 99, 27, 28, 61, 62 }, function(n) CruiseShip.Move(RA2.WP(n), 2) end)
		CruiseShip.CallFunc(function() CruiseShipGone = true end)
		CruiseShip.Move(Map.ClosestEdgeCell(RA2.WP(62)))
		CruiseShip.Destroy()
	end

	-- The Soviets need to see the ship to go for it.
	Utils.Do({ 49, 50 }, function(n)
		local camera = Actor.Create("camera.10c0", true, { Owner = Soviets, Location = RA2.WP(n) })
		Trigger.AfterDelay(DateTime.Seconds(Schedule.SquidAttack + 60), function() camera.Destroy() end)
	end)
	Trigger.AfterDelay(DateTime.Seconds(Schedule.SquidAttack), function()
		-- Civ Boat
		if CruiseShip and not CruiseShip.IsDead then
			CruiseShip.Move(RA2.WP(49), 2)
			CruiseShip.Wait(DateTime.Seconds(5))
			CruiseShip.Move(RA2.WP(50), 2)
			CruiseShip.Wait(DateTime.Seconds(5))
			CruiseShip.CallFunc(cruiseRoute)
		end
		-- First Squid Attk
		if Squid and not Squid.IsDead then
			Assigned[tostring(Squid)] = true
			Squid.AttackMove(RA2.WP(49), 2)
			if CruiseShip and not CruiseShip.IsDead then Squid.Attack(CruiseShip, true, true) end
		end
		Camera.Position = RA2.WPos(94)
	end)

	if CruiseShip then
		local called = false
		Trigger.OnDamaged(CruiseShip, function(self, attacker)
			if called or not Squid or Squid.IsDead then return end
			called = true
			RA2.Ping(50, HSLColor.Red)
			Trigger.AfterDelay(DateTime.Seconds(3), function()
				RA2.RadarMovie("a11_p03e.bik")
				SquidExplained = true
				Trigger.AfterDelay(DateTime.Seconds(21), function()
					RA2.Message("MISSION:All11a1")
					RA2.Message("MISSION:All11a2")
					RA2.Message("MISSION:All11a3")
					-- Dolphin Flashers!: the player's Dolphins flash and move up to the ship.
					local dolphins = Allies.GetActorsByType("dlph")
					RA2.Flash(dolphins)
					Utils.Do(dolphins, function(d)
						d.Move(RA2.WP(94), 3)
						d.CallFunc(function() if not d.IsDead then d.Flash(HSLColor.White, 6, 4) end end)
					end)
					DolphinsExplained = true
				end)
			end)
		end)
	end

	Trigger.AfterDelay(DateTime.Seconds(60), function()
		if not CruiseShipGone and CruiseShip and not CruiseShip.IsDead and CruiseShip.IsIdle then cruiseRoute() end
	end)
end

-- Paratroopers ("Droppod" teams) over waypoint `wp`; they run `steps` once they're all down.
Paradrop = function(types, wp, steps)
	if CubaDisarmed then return { } end
	Paradrops = Paradrops + 1
	local landed = 0
	local units
	units = RA2.Paradrop(Soviets, types, RA2.WP(wp), function()
		landed = landed + 1
		if landed == #types then
			Trigger.AfterDelay(DateTime.Seconds(2), function() RunScript(units, steps) end)
		end
	end)
	return units
end

-- An amphibious transport from waypoint `origin` (from the closest map edge) sails `route`, unloads `cargo` at
-- the end and leaves along `exit` ("SAPC exit"); the landed units run `steps`, and onLanded(units) is called.
Landing = function(cargo, origin, route, steps, exit, onLanded)
	if CubaDisarmed then return end
	Landings = Landings + 1
	local cells = RouteCells(route)
	if #cells == 0 then return end
	local path = { EntryToward(RA2.WP(origin), cells[1]) }
	Utils.Do(cells, function(c) path[#path + 1] = c end)
	local exitPath = RouteCells(exit or { })
	exitPath[#exitPath + 1] = EntryToward(RA2.WP((exit or { origin })[#(exit or { origin })] or origin), cells[#cells])
	local result = Reinforcements.ReinforceWithTransport(Soviets, "sapc", cargo, path, exitPath)
	local transport, units = result[1], result[2]
	Utils.Do(units, function(u) Assigned[tostring(u)] = true end)
	-- The cargo has landed once it is all out (or dead).
	local waited = 0
	local check
	check = function()
		waited = waited + 1
		local out = Utils.All(units, function(u) return u.IsDead or u.IsInWorld end)
		if out or waited > 240 or transport.IsDead then
			local alive = Utils.Where(units, function(u) return not u.IsDead and u.IsInWorld end)
			LandingsLanded = (LandingsLanded or 0) + 1
			if onLanded then onLanded(alive) end
			if steps then RunScript(alive, steps) end
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(1), check)
	end
	Trigger.AfterDelay(DateTime.Seconds(2), check)
	return transport, units
end

-- Ships that sail in from the closest map edge to waypoint `origin` and run `steps`.
Sail = function(types, origin, steps)
	if CubaDisarmed then return { } end
	local first = steps[1] and (steps[1][1] == "Loop" and steps[1][2][1] or steps[1][2]) or origin
	local start = InBounds(RA2.WP(origin), 2) and RA2.WP(origin) or EntryToward(RA2.WP(origin), RA2.WP(type(first) == "number" and first or origin))
	local ships = Reinforcements.Reinforce(Soviets, types, { start }, 15)
	RunScript(ships, steps)
	return ships
end

-- [BG2 Invader 1/2/3 Go] (+ landed teams and escorts), [BG2 Para 1-3], [BG2 Anti-Oil Team], [BG2 Seaborn Attk]
SetupInvasions = function()
	local easyHard = Difficulty == "easy" or Difficulty == "hard"
	local normalHard = Difficulty ~= "easy"

	if easyHard then
		Trigger.AfterDelay(DateTime.Seconds(Schedule.Invader1), function()
			-- BG2 Invader 1 -> BG2 Invader 1a; BG2 Invader 1 Escort.
			Landing({ "e2", "e2", "e2", "e2", "e2", "dog", "htnk" }, 30, { 99, 44, 31 },
				{ { "Attack", { "garefn", "Vehicle", "Infantry", "Any" } } }, { 30 })
			Sail({ "hyd", "hyd", "hyd" }, 30, { { "Patrol", 25 }, { "Patrol", 26 }, { "Patrol", 44 }, { "Attack", { "Vehicle", "Any" } } })
		end)
	end

	Trigger.AfterDelay(DateTime.Seconds(Schedule.Para1), ParaTeam1)

	if normalHard then
		Trigger.AfterDelay(DateTime.Seconds(Schedule.Invader2), function()
			-- BG2 Invader 2-1 -> 2a, 2-2 -> 2b, BG2 Invader 2 Escort.
			Landing({ "e2", "e2", "e2", "e2", "e2", "e2", "htnk" }, 33, { 34 }, { { "Attack", { "Defense", "Vehicle", "Any" } } }, { 33 })
			Landing({ "e2", "e2", "e2", "e2", "e2", "e2", "htnk" }, 33, { 38 }, { { "Attack", { "garefn", "Vehicle", "Infantry", "Any" } } }, { 33 })
			Sail({ "hyd", "hyd", "hyd", "hyd" }, 33, { { "Patrol", 25 }, { "Patrol", 45 }, { "Wait", 45 },
				{ "Loop", { 25, 26, 44, 26, 28, 23 } } })
		end)
	end

	-- [BG2 Para 2&3 Go (t=360) Hard], [BG2 Para 2 Go (t=360) Easy], [BG2 Para 3 Go (t=360) Med]
	Trigger.AfterDelay(DateTime.Seconds(Schedule.Para23), function()
		if Difficulty ~= "normal" then ParaTeam2() end
		if Difficulty ~= "easy" then ParaTeam3() end
	end)

	-- [BG2 Anti-Oil Team Enable 1] (Normal/Hard): the player takes an oil derrick; [Enable 2 (time)] (Hard).
	if normalHard then
		RA2.OnOwned({ "caoild" }, AntiOilTeams)
	end
	if Difficulty == "hard" then
		Trigger.AfterDelay(DateTime.Seconds(Schedule.AntiOilHard), AntiOilTeams)
	end

	if normalHard then
		-- [ BG2 Invader 3 Go (battlelab up)]: BG2 Invader 3-1 -> 3a, 3-2 -> 3b, their V3s -> 3c; the escorts.
		RA2.OnOwned({ "gatech" }, function()
			Trigger.AfterDelay(DateTime.Seconds(Schedule.Invader3Delay), function()
				Invader3Sent = true
				local v3s = { }
				local split = function(units)
					Utils.Do(units, function(u) if u.Type == "v3" then v3s[#v3s + 1] = u end end)
					return Utils.Where(units, function(u) return u.Type ~= "v3" end)
				end
				Landing({ "dron", "shk", "e2", "e2", "e2", "v3" }, 37, { 24, 36 }, nil, { 37 }, function(units)
					RunScript(split(units), { { "Attack", { "Vehicle", "Infantry", "Any" } } })
				end)
				Landing({ "dron", "shk", "e2", "e2", "e2", "v3" }, 37, { 24, 39 }, nil, { 37 }, function(units)
					RunScript(split(units), { { "Attack", { "Infantry", "Vehicle", "Any" } } })
					Trigger.AfterDelay(DateTime.Seconds(2), function()
						RunScript(v3s, { { "Attack", { "gatech", "Defense", "Power", "Building", "Any" } } })
					end)
				end)
				Sail({ "hyd", "hyd", "hyd", "sub", "sub" }, 37, { { "Patrol", 24 }, { "Patrol", 23 }, { "Patrol", 46 }, { "Wait", 45 }, { "Attack", { "Any" } } })
			end)
		end)

		-- [BG2 Seaborn Attk Go (warfactory up)]
		RA2.OnOwned({ "gaweap" }, function()
			SeabornAttack = Sail({ "dred", "dred", "hyd", "hyd" }, 19, { { "Patrol", 100 },
				{ "Attack", { "gaweap", "gapowr", "gaairc", "Factory", "Power", "Any" } } })
		end)
	end
end

ParaTeam1 = function()
	Paradrop({ "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "engineer" }, 32,
		{ { "Patrol", 88 }, { "Capture", { "garefn", "Infantry", "Any" } } })
end

ParaTeam2 = function()
	Paradrop({ "shk", "shk", "shk", "shk", "shk", "shk" }, 42, { { "Move", 60 }, { "Attack", { "garefn", "Harvester", "gapowr", "Power", "Any" } } })
end

ParaTeam3 = function()
	Paradrop({ "dron", "dron", "dron", "dron", "dron" }, 43, { { "Move", 67 }, { "Attack", { "Harvester", "Vehicle", "Infantry", "Any" } } })
end

ParaTeam4 = function()
	Paradrop({ "e2", "e2", "e2", "e2", "shk", "shk", "flakt", "flakt", "engineer", "engineer" }, 56,
		{ { "Move", 85 }, { "Capture", { "garefn", "gapowr", "Building", "Any" } } })
end

ParaTeam5 = function()
	Paradrop({ "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2" }, 74, { { "Move", 67 }, { "Attack", { "Infantry", "Any" } } })
end

ParaTeam6 = function()
	Paradrop({ "deso", "deso", "deso", "deso" }, 66, { { "MoveTo", "gapile" }, { "Deploy" }, { "Wait", 20 }, { "Deploy" },
		{ "MoveTo", "gaweap" }, { "Deploy" }, { "Wait", 20 }, { "Deploy" } })
end

-- [BG2 Anti-Oil Team Go] (random delay up to a minute), [BG2 Anti-Oil Team a Go], [BG2 Anti-Oil Team b GO]
AntiOilTeams = function()
	if AntiOilSent then return end
	AntiOilSent = true
	Trigger.AfterDelay(DateTime.Seconds(Utils.RandomInteger(1, 60)), function()
		local teamB = { }
		Landing({ "shk", "shk", "e2", "e2", "e2", "e2", "e2", "e2", "engineer", "engineer", "engineer", "engineer" }, 33, { 25, 26, 99, 35 }, nil, { 30 },
			function(units)
				-- Anti-Oil Team a: the Engineers take back the derricks, then the player's refineries and yard.
				RunScript(Utils.Where(units, function(u) return u.Type == "engineer" end), { { "Capture", { "caoild", "garefn", "gacnst", "Factory", "Building" } } })
				Utils.Do(units, function(u) if u.Type ~= "engineer" then teamB[#teamB + 1] = u end end)
			end)
		Landing({ "apoc" }, 33, { 25, 41 }, nil, { 30 }, function(units)
			Utils.Do(units, function(u) teamB[#teamB + 1] = u end)
			-- Anti-Oil Team b
			Trigger.AfterDelay(DateTime.Seconds(5), function()
				RunScript(teamB, { { "Patrol", 47 }, { "Attack", { "gapowr", "Power", "garefn", "Factory", "Any" } } })
			end)
		end)
	end)
end

-- [Enable Persistent Teams] at 1:02, until [_AAA Disable Recursives]: [Recur Invader 1 (t=t+300)] (stopped by
-- [Stop CK Attackers]), [Recur Invader 2a (t=300)], [ Invader 2b (t=t+450)], [Sea Attk (t=t+625)],
-- [ParaTeam 4 (t=t+420)], [ParaTeam 5 (t=t+500)] and their landed teams.
StartPersistentTeams = function()
	local stop = function() return CubaUp end
	local ckDestroyed = false
	local ck = RA2.Tagged("Stop CK Attackers")[1]
	if ck then Trigger.OnKilled(ck, function() ckDestroyed = true end) end

	RA2.Every(Schedule.RecurInvader1, function()
		if ckDestroyed then return end
		Landing({ "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "shk", "shk", "engineer" }, 57, { 22, 52 },
			{ { "Move", 32 }, { "Attack", { "gapowr", "Infantry" } }, { "Guard" } }, { 57 })
		Sail({ "sub", "sub", "sqd" }, 57, { { "Patrol", 22 }, { "Wait", 120 }, { "Guard" } })
	end, stop)
	RA2.Every(Schedule.RecurInvader2a, function()
		Landing({ "htnk", "htnk" }, 33, { 25, 26, 99, 44, 27, 28, 61, 64 }, { { "Attack", { "Vehicle", "Factory", "Any" } } }, { 33 })
	end, stop)
	RA2.Every(Schedule.RecurInvader2b, function()
		Landing({ "apoc", "apoc" }, 33, { 25, 26, 99, 44, 27, 28, 61, 65 },
			{ { "Attack", { "gapile", "gapowr", "Vehicle", "Defense", "Building", "Any" } } }, { 33 })
	end, stop)
	RA2.Every(Schedule.SeaAttack, function()
		Sail({ "dred", "hyd", "hyd" }, 37, { { "Patrol", 21 }, { "Attack", { "gapowr", "Power", "gacnst", "Factory", "Any" } } })
		Sail({ "sqd", "sqd", "sqd" }, 20, { { "Loop", { 21, 22, 23, 28, 27, 44, 49, 26, 25, 29, 24, 20 } } })
	end, stop)
	-- [_AAA Disable Recursives] leaves [ParaTeam 4 (t=t+420)] running.
	RA2.Every(Schedule.Para4, ParaTeam4)
	RA2.Every(Schedule.Para5, ParaTeam5, stop)
end

-- [Mainland Brdg Fixers 1-3], [Base Isle Brdg Fixers1-3]: when a bridge goes down, the Soviets drop two
-- Engineers who walk to its hut and repair it ("Attack Waypoint" on the hut), again each time.
SetupBridges = function()
	Bridges = { }
	Utils.Do({ { "Mainland Brdg Fixers 1", 90 }, { "Base Isle Brdg Fixers1", 89 } }, function(b)
		local cells = RA2Data.CellTags[b[1]]
		if not cells then return end
		local bridge = { Cell = cells[1], Hut = NearestOfType(Civilians, "cabhut", RA2.WP(b[2])), Name = b[1] }
		-- The pieces of a bridge lie in the tag cell's row (bridge1) or column (bridge2).
		local onBridge = function(a) return a.Location.X == bridge.Cell.X or a.Location.Y == bridge.Cell.Y end
		bridge.Dead = function()
			return RA2.ActorsNear(bridge.Cell, 12, function(a) return string.sub(a.Type, -5) == ".dead" and onBridge(a) end)
		end
		bridge.Sections = function() return RA2.ActorsNear(bridge.Cell, 12, function(a) return RA2.IsBridgeSection(a) and onBridge(a) end) end
		bridge.AtStart = #bridge.Sections()
		bridge.Open = true
		Bridges[#Bridges + 1] = bridge
		RA2.Every(2, function()
			if not bridge.Open or not bridge.Hut or bridge.Hut.IsDead then return end
			if #bridge.Dead() > 0 then
				bridge.Open = false
				SendBridgeEngineers(bridge)
			end
		end)
	end)
end

NearestOfType = function(owner, type, cell)
	local best, bestD
	Utils.Do(owner.GetActorsByType(type), function(a)
		local d = math.abs(a.Location.X - cell.X) + math.abs(a.Location.Y - cell.Y)
		if not best or d < bestD then best, bestD = a, d end
	end)
	return best
end

-- Bridge to Mainland/Base Isle Up: two Engineers drop at waypoint AO, walk to the hut and repair the bridge.
SendBridgeEngineers = function(bridge)
	if bridge.Open or bridge.Hut.IsDead then return end
	BridgeEngineersSent = (BridgeEngineersSent or 0) + 1
	local landed = 0
	local arrived = false
	local engineers
	engineers = RA2.Paradrop(Soviets, { "engineer", "engineer" }, RA2.WP(40), function()
		landed = landed + 1
		if landed < 2 then return end
		Utils.Do(engineers, function(e)
			if e.IsDead then return end
			e.Move(RA2.WP(87), 2)
			e.Move(bridge.Hut.Location, 1)
			local arrive
			arrive = function()
				if e.IsDead or arrived or bridge.Open then return end
				local d = math.abs(e.Location.X - bridge.Hut.Location.X) + math.abs(e.Location.Y - bridge.Hut.Location.Y)
				if d <= 2 then
					arrived = true
					Trigger.ClearAll(e)
					e.Destroy()
					RepairBridge(bridge)
					return
				end
				if e.IsIdle then e.Move(bridge.Hut.Location, 1) end
				Trigger.AfterDelay(DateTime.Seconds(1), arrive)
			end
			arrive()
		end)
	end)
	-- Both Engineers lost: send the next pair.
	Trigger.OnAllKilled(engineers, function()
		if not arrived and not bridge.Open then
			Trigger.AfterDelay(DateTime.Seconds(10), function() SendBridgeEngineers(bridge) end)
		end
	end)
end

-- What the hut does for an Engineer: every destroyed section of its bridge is rebuilt.
RepairBridge = function(bridge)
	Utils.Do(bridge.Dead(), function(d)
		Actor.Create(string.sub(d.Type, 1, -6), true, { Owner = d.Owner, Location = d.Location })
		d.Destroy()
	end)
	bridge.Open = true
	BridgeRepairs = (BridgeRepairs or 0) + 1
end

-- [Heeeere's Cuuuba (Easy/Med/Hard)] and [Heeeere's Cuuuba (CSphere Up)] set "Chronosphere Built": the Soviet
-- base in Cuba wakes up. [Win (Nukes KIA)] (enabled 5 s after that), [Win (Play Movie)],
-- [Win (Nukes All Finished)], [Win (Cheer)], [Win (Game Over)].
SetupCuba = function()
	-- The silos' strength by difficulty (rules.yaml namisl, measured in allied-11-balance).
	Utils.Do(NukeSilos, function(s) s.GrantCondition("a11-silo-" .. Difficulty) end)
	Trigger.AfterDelay(DateTime.Seconds(Schedule.Cuba[Difficulty]), CubaRevealed)
	-- [Disable Cuba Invasion Teams]: both original naval yards destroyed (rebuilt ones don't bring them back).
	Trigger.OnAllKilled(RA2.Tagged("Disable Cuba Invasion Teams"), function() CubaInvasionsDisabled = true end)

	Trigger.OnAllKilled(NukeSilos, function()
		SilosDestroyed = true
		CubaDisarmed = true
		local win = function()
			if Lost then return end
			Trigger.AfterDelay(DateTime.Seconds(2), function()
				RA2.RadarMovie("a11_p02e.bik")
				Trigger.AfterDelay(DateTime.Seconds(13), function()
					if Lost then return end
					if not ChronosphereUp then
						-- Cuba is disarmed: the briefing's first objective doesn't hold up the win.
						Allies.MarkCompletedObjective(ChronoObjective)
					end
					Allies.MarkCompletedObjective(NukeObjective)
				end)
			end)
		end
		if WinEnabled then win() else WinPending = win end
	end)
end

CubaRevealed = function()
	if CubaUp then return end
	CubaUp = true

	-- [Nuke Silos to BG2], [Power transfer to Nuke]: the silos and the reactor island join the main base.
	Utils.Do({ Silos, Reactors }, function(p)
		Utils.Do(p.GetActors(), function(a)
			if not a.IsDead and a.HasProperty("Health") then a.Owner = Soviets end
		end)
	end)
	RA2.Message("MISSION:All11c1", HSLColor.Red)
	RA2.Message("MISSION:All11c2", HSLColor.Red)
	RA2.Speech("EVA_NewObjectiveReceived")
	Trigger.AfterDelay(DateTime.Seconds(10), function()
		RA2.Message("MISSION:All11e1")
		RA2.Message("MISSION:All11e2")
	end)

	-- [Reveal Nukes], [NUKE Targeting 1-3]
	Utils.Do({ 48, 15, 14, 16, 63 }, function(n) RA2.Reveal(n) end)
	RA2.Ping(63, HSLColor.Red)
	StartNukes()

	-- [Reveal BG Base]: the flank patrols and the harvesters.
	RunScript(SovietArrive({ "e2", "e2", "e2", "e2", "dog", "dog", "shk" }, 4), { { "Loop", { 1, 5, 6, 7 } } })
	RunScript(SovietArrive({ "e2", "e2", "e2", "e2", "dog", "dog", "shk" }, 8), { { "Loop", { 9, 10, 11, 12, 13, 8 } } })
	Utils.Do({ 77, 78 }, function(n)
		Utils.Do(SovietArrive({ "harv", "harv" }, n), function(h)
			h.CallFunc(function() if not h.IsDead then h.FindResources() end end)
		end)
	end)
	Trigger.AfterDelay(DateTime.Seconds(5), function()
		WinEnabled = true
		if WinPending then WinPending() end
	end)
	Trigger.AfterDelay(DateTime.Seconds(6), function()
		-- [BG2 AITrig & Prod Start]
		SovietProduction = true
		StartAI()
	end)
	Trigger.AfterDelay(DateTime.Seconds(8), function()
		-- [Play 1st Romanov Movie], [Return Camera to CU]
		Camera.Position = RA2.WPos(63)
		RA2.Sound("CameraSwitch")
		RA2.RadarMovie("a11_p01e.bik")
		RomanovMovie = true
		Trigger.AfterDelay(DateTime.Seconds(8), function()
			Camera.Position = RA2.WPos(98)
			RA2.Sound("CameraSwitch")
		end)
	end)
	ParaTeam6()
	Trigger.AfterDelay(DateTime.Seconds(Schedule.CubaTeams), function() CubaTeams(1) end)
	StartBaseRebuild()

	-- [Create BG Defense Teams]
	RunScript(SovietArrive({ "sqd", "sqd", "sqd", "sub", "sub" }, 17), { { "Loop", { 17, 19, 18, 81, 80, 81, 18, 19, 17, 79 } } })
	RunScript(SovietArrive({ "sqd", "sqd", "hyd", "hyd", "sub", "sub" }, 18), { { "Loop", { 19, 18, 81, 80, 81, 18, 19, 17, 79, 17 } } })
	Utils.Do({ { { "dog", "dog", "dog", "dog", "e2", "e2", "flakt", "flakt" }, 14 }, { { "deso", "deso", "e2", "e2", "e2", "e2", "e2", "e2", "shk", "shk" }, 15 },
		{ { "htnk", "dron", "dron", "shk", "shk", "shk" }, 16 } }, function(t)
		CreateTeam(t[1], function(units) RunScript(units, { { "Move", t[2] }, { "Guard" } }) end)
	end)

	-- [Ack! They see us...Get'em!] (Hard)
	if Difficulty == "hard" then
		ParaTeam1()
		ParaTeam2()
		ParaTeam3()
		ParaTeam4()
	end
end

-- Soviet units that appear at a waypoint of the Cuban base.
SovietArrive = function(types, wp)
	return Reinforcements.Reinforce(Soviets, types, { RA2.WP(wp) }, 10)
end

-- [1st Teams Go], [2nd Teams Go], [3rd Teams Go] every five minutes, until both Cuban naval yards are gone
-- [Disable Cuba Invasion Teams]; the transports leave once empty [300/600/900 CO/CN SAPC exit].
CubaTeams = function(wave)
	if CubaDisarmed or CubaInvasionsDisabled then return end
	CubaWaves = (CubaWaves or 0) + 1
	if wave == 1 then
		Landing({ "apoc", "dron", "dron", "dron" }, 91, { 25, 26, 99, 44, 27, 51 }, { { "Attack", { "Vehicle", "Infantry", "Any" } } }, { 27, 99, 30 })
		Landing({ "apoc", "shk", "shk", "e2", "e2", "e2", "e2" }, 92, { 25, 26, 99, 55 }, { { "Attack", { "Defense", "Building", "Any" } } }, { 99, 30 })
	elseif wave == 2 then
		Landing({ "v3", "v3" }, 92, { 45, 38 }, { { "Attack", { "Defense", "Factory", "Building", "Any" } } }, { 33 })
		Landing({ "flakt", "flakt", "flakt", "flakt", "shk", "shk", "htnk" }, 91, { 45, 34 }, { { "Attack", { "Any" } } }, { 33 })
		ParaTeam5()
	else
		Landing({ "htnk", "htnk" }, 91, { 25, 26, 99, 54 }, { { "Attack", { "Factory", "Defense", "Any" } } }, { 99, 30 })
		Landing({ "htnk", "htnk" }, 92, { 20, 22, 52 }, { { "Attack", { "Defense", "Power", "Any" } } }, { 23, 46, 27, 99, 30 })
		ParaTeam6()
	end
	Trigger.AfterDelay(DateTime.Seconds(Schedule.CubaTeams), function() CubaTeams(wave % 3 + 1) end)
end

-- [BG2 Base Response (E/M/H)]: attacking the base calls its response teams to the silos (Easy: 2 teams,
-- Normal: 3, Hard: 4 and only once; the others repeat, one response at a time here).
SetupBaseResponse = function()
	local teams = {
		{ Units = { "flakt", "flakt", "flakt", "flakt", "shk", "shk", "shk", "shk" }, Diff = { easy = true, normal = true, hard = true } },
		{ Units = { "e2", "e2", "e2", "e2", "e2", "e2", "dog", "dog", "shk", "shk" }, Diff = { easy = true, normal = true, hard = true } },
		{ Units = { "dron", "dron", "dron", "dron", "htnk", "htnk" }, Diff = { normal = true, hard = true } },
		{ Units = { "apoc", "v3", "v3" }, Diff = { hard = true } }
	}
	local busyUntil = 0
	Utils.Do(RA2.Tagged("BG2 Base Response (H)"), function(b)
		Trigger.OnDamaged(b, function(self, attacker)
			if not attacker or attacker.IsDead or attacker.Owner ~= Allies or DateTime.GameTime < busyUntil then return end
			if Difficulty == "hard" and BaseResponses then return end
			busyUntil = DateTime.GameTime + DateTime.Seconds(90)
			BaseResponses = (BaseResponses or 0) + 1
			Utils.Do(teams, function(t)
				if t.Diff[Difficulty] then
					CreateTeam(t.Units, function(units) RunScript(units, { { "MoveTo", "namisl" }, { "Guard" } }) end)
				end
			end)
		end)
	end)
end

-- [Zone Defenders Go 1] (the player enters the zone around the Cuban base, from the start), [Zone Defenders Go 2]
-- (the player builds an MCV after the reveal).
SetupZoneDefenders = function()
	local send = function()
		if ZoneDefendersSent then return end
		ZoneDefendersSent = true
		CreateTeam({ "htnk", "htnk", "apoc", "htk", "dron" }, function(units)
			RunScript(units, { { "Loop", { 95, 96, 2, 97, 6, 5, 1, 96, 95, 13, 10, 3, 10, 13 } } })
		end)
		CreateTeam({ "e2", "e2", "e2", "shk", "shk", "dog" }, function(units)
			RunScript(units, { { "Loop", { 95, 13, 10, 3, 10, 13, 95, 96, 2, 97, 6, 5, 1, 96 } } })
		end)
	end
	RA2.OnCellTag("Zone Defenders Go 2", send)
	local mcvs = #Allies.GetActorsByType("amcv")
	RA2.Every(2, function()
		local now = #Allies.GetActorsByType("amcv")
		if now > mcvs and CubaUp then send() end
		mcvs = now
	end, function() return ZoneDefendersSent end)
end

-- The silos fire like the original AI's nuke: the map charges it in 20 minutes ([MultiSpecial]); RV's nuke
-- charges in 60% of RA2's time, so every 12 minutes. [NUKE Targeting 1-3] never run in the original, so the AI
-- picks its own target: the heart of the player's base (the building with the most buildings around it).
-- A Spy inside a silo resets the countdown.
-- RA2's missile ([NukePayload] Damage=600, [NUKE] 2% at 10 cells, 60% vs wood, 8% vs concrete) destroys none
-- of the player's buildings outright; RV's flattens everything made of wood within 7 cells. While a missile is
-- on its way the player's structures take less damage (rules.yaml ^A11NukeShelter: Easy 30%, Normal 45%,
-- Hard 60%), measured in allied-11-balance.
NukeShelter = { easy = "a11-nuke-easy", normal = "a11-nuke-normal", hard = "a11-nuke-hard" }
NukeShelterSeconds = 40

ShelterFromNuke = function()
	local condition = NukeShelter[Difficulty]
	Utils.Do(Allies.GetActors(), function(a)
		if a.IsDead or not a.IsInWorld or a.HasProperty("Move") or not a.HasProperty("AcceptsCondition") then return end
		if a.AcceptsCondition(condition) then a.GrantCondition(condition, DateTime.Seconds(NukeShelterSeconds)) end
	end)
end

StartNukes = function()
	NukeLaunches = 0
	local nextLaunch = DateTime.GameTime + DateTime.Seconds(Schedule.FirstNuke)
	Utils.Do(NukeSilos, function(s)
		Trigger.OnInfiltrated(s, function(self, infiltrator)
			if infiltrator.Owner == Allies then
				nextLaunch = DateTime.GameTime + DateTime.Seconds(Schedule.NukeInterval)
				NukeResets = (NukeResets or 0) + 1
				RA2.Message("MISSION:All11zz")
			end
		end)
	end)
	RA2.Every(1, function()
		if DateTime.GameTime < nextLaunch then return end
		nextLaunch = DateTime.GameTime + DateTime.Seconds(Schedule.NukeInterval)
		local silo = Utils.Where(NukeSilos, function(s) return not s.IsDead and s.Owner == Soviets end)[1]
		if not silo then return end
		local target = BaseHeart()
		if not target then return end
		NukeLaunches = NukeLaunches + 1
		NukeTarget = target
		RA2.Sound("NukeSiren")
		ShelterFromNuke()
		silo.ActivateNukePower(target)
	end, function() return CubaDisarmed end)
end

BaseHeart = function()
	local buildings = Targets({ Allies }, Quarry.Building)
	local best, bestCount
	Utils.Do(buildings, function(b)
		local n = 0
		Utils.Do(buildings, function(o)
			if math.abs(o.Location.X - b.Location.X) + math.abs(o.Location.Y - b.Location.Y) <= 8 then n = n + 1 end
		end)
		if not best or n > bestCount then best, bestCount = b, n end
	end)
	if best then return best.Location end
	local any = Targets({ Allies }, Quarry.Any)[1]
	return any and any.Location
end

-- "Production Begins": the Cuban base rebuilds its lost base nodes ([BadGuy2 House] node list) while its
-- Construction Yard stands. The silos aren't nodes.
CubaNodes = {
	{ "nacnst", 200, 119 }, { "napowr", 183, 106 }, { "napowr", 183, 104 }, { "napowr", 183, 122 }, { "napowr", 186, 103 },
	{ "nahand", 203, 100 }, { "narefn", 208, 95 }, { "nalasr", 209, 103 }, { "nalasr", 209, 99 }, { "nalasr", 184, 112 },
	{ "nalasr", 181, 111 }, { "naweap", 197, 102 }, { "naradr", 183, 100 }, { "tesla", 187, 101 }, { "tesla", 183, 110 },
	{ "tesla", 203, 97 }, { "tesla", 206, 101 }, { "naflak", 199, 116 }, { "naflak", 197, 118 }, { "naflak", 191, 115 },
	{ "naflak", 196, 110 }, { "naflak", 193, 124 }, { "naflak", 205, 113 }, { "naflak", 185, 100 }, { "naflak", 183, 109 },
	{ "naflak", 196, 102 }, { "naflak", 199, 97 }, { "naflak", 206, 97 }, { "naflak", 180, 115 }, { "natech", 180, 116 },
	{ "narefn", 174, 118 }, { "nadept", 191, 103 }, { "nayard", 188, 90 }, { "nayard", 174, 99 }, { "tesla", 199, 118 },
	{ "napowr", 184, 124 }, { "napowr", 197, 120 }, { "napowr", 197, 122 }, { "nanrct", 180, 120 }
}

StartBaseRebuild = function()
	local nodes = { }
	Utils.Do(CubaNodes, function(n)
		local cell = CPos.New(n[2], n[3])
		local existing = RA2.ActorsNear(cell, 0, function(a) return a.Type == n[1] end)[1]
		nodes[#nodes + 1] = { Type = n[1], Cell = cell, Actor = existing }
	end)
	NodesRebuilt = 0
	RA2.Every(BaseBuildDelay[Difficulty], function()
		if #Soviets.GetActorsByType("nacnst") == 0 then return end
		for _, n in ipairs(nodes) do
			if (not n.Actor or n.Actor.IsDead) and #RA2.ActorsNear(n.Cell, 0, function(a) return not a.HasProperty("Move") and a.HasProperty("Health") end) == 0 then
				n.Actor = Actor.Create(n.Type, true, { Owner = Soviets, Location = n.Cell })
				NodesRebuilt = NodesRebuilt + 1
				return
			end
		end
	end, function() return CubaDisarmed end)
end

-- Target classes of the original team scripts ("Attack" quarry types); other names are actor types.
Quarry = {
	Any = function(a) return true end,
	Building = function(a) return not a.HasProperty("Move") end,
	Harvester = function(a) return a.Type == "cmin" end,
	Infantry = function(a) return a.HasProperty("Move") and Utils.Any({ "e1", "engineer", "jumpjet", "ghost", "spy", "tany", "dog", "snipe", "ccomand", "ptroop" }, function(t) return t == a.Type end) end,
	Vehicle = function(a) return a.HasProperty("Move") and not Quarry.Infantry(a) end,
	Factory = function(a) return Utils.Any({ "gapile", "gaweap", "gaairc", "gacnst", "gayard" }, function(t) return t == a.Type end) end,
	Defense = function(a) return Utils.Any({ "gapill", "nasam", "atesla", "gagap", "gawall" }, function(t) return t == a.Type end) end,
	Power = function(a) return a.Type == "gapowr" end
}

QuarryFilter = function(q)
	return Quarry[q] or function(a) return a.Type == q end
end

Targets = function(players, filter)
	local result = { }
	Utils.Do(players, function(p)
		Utils.Do(p.GetActors(), function(a)
			if not a.IsDead and a.IsInWorld and a.HasProperty("Health") and filter(a) then
				result[#result + 1] = a
			end
		end)
	end)
	return result
end

Nearest = function(actors, cell)
	local best, bestDistance
	Utils.Do(actors, function(a)
		if a.IsDead or not a.IsInWorld then return end
		local d = math.abs(a.Location.X - cell.X) + math.abs(a.Location.Y - cell.Y)
		if not best or d < bestDistance then best, bestDistance = a, d end
	end)
	return best
end

-- A team works through its quarry list like the original scripts: attack-move on the closest target of the
-- first class that exists, then the next, and finally hunt.
TeamAttack = function(units, quarries)
	local lastSeen = { }
	local step
	step = function()
		local alive = Utils.Where(RA2.Alive(units), function(u) return u.IsInWorld end)
		if #alive == 0 then return end
		local target
		for _, q in ipairs(quarries) do
			target = Nearest(Targets({ Allies, CruiseLine }, QuarryFilter(q)), alive[1].Location)
			if target then break end
		end
		if not target then
			Utils.Do(alive, IdleHunt)
			return
		end
		Utils.Do(alive, function(u)
			if not u.IsIdle then return end
			local key = tostring(u)
			local dx, dy = u.Location.X - target.Location.X, u.Location.Y - target.Location.Y
			if math.abs(dx) + math.abs(dy) <= 6 and u.HasProperty("Attack") then
				u.Attack(target, true, true)
			elseif lastSeen[key] and lastSeen[key].X == u.Location.X and lastSeen[key].Y == u.Location.Y and u.HasProperty("Hunt") then
				u.Hunt()
			elseif u.HasProperty("AttackMove") then
				local clamp = function(v) return math.max(-3, math.min(3, v)) end
				u.AttackMove(CPos.New(target.Location.X + clamp(dx), target.Location.Y + clamp(dy)), 2)
			end
			lastSeen[key] = u.Location
		end)
		Trigger.AfterDelay(DateTime.Seconds(4), step)
	end
	step()
end

-- Cells around a building's footprint (Location is its top corner; up to 4x4 cells), nearest to `from` first.
-- A move order onto the building's own cells finds no path, so units are sent to one of these.
ApproachCells = function(building, from)
	local l = building.Location
	local cells = { }
	for x = l.X - 1, l.X + 4 do
		for y = l.Y - 1, l.Y + 4 do
			if (x == l.X - 1 or x == l.X + 4 or y == l.Y - 1 or y == l.Y + 4) and Map.TerrainType(CPos.New(x, y)) ~= "Water" then
				cells[#cells + 1] = CPos.New(x, y)
			end
		end
	end
	table.sort(cells, function(a, b)
		return math.abs(a.X - from.X) + math.abs(a.Y - from.Y) < math.abs(b.X - from.X) + math.abs(b.Y - from.Y)
	end)
	return cells
end

-- Moves a unit next to a building, trying the next approach cell whenever it stops short.
MoveNextTo = function(u, building, attempt)
	local cells = ApproachCells(building, u.Location)
	if #cells == 0 then return end
	u.Move(cells[(attempt or 0) % #cells + 1], 1)
end

-- Engineers take over the first target building they reach (Lua can't issue the capture order: the building
-- changes hands when an Engineer reaches it); the rest of the team attacks.
TeamCapture = function(units, quarries)
	local engineers = Utils.Where(units, function(u) return u.Type == "engineer" end)
	local escort = Utils.Where(units, function(u) return u.Type ~= "engineer" end)
	if #escort > 0 then TeamAttack(escort, quarries) end
	Utils.Do(engineers, function(e)
		local target
		local attempt = 0
		local step
		step = function()
			if e.IsDead then return end
			if not target or target.IsDead or target.Owner == e.Owner then
				target = nil
				for _, q in ipairs(quarries) do
					local f = QuarryFilter(q)
					target = Nearest(Targets({ Allies, Derricks }, function(a) return Quarry.Building(a) and f(a) end), e.Location)
					if target then break end
				end
				if not target then
					e.Stop()
					IdleHunt(e)
					return
				end
				e.Stop()
				attempt = 0
				MoveNextTo(e, target, attempt)
			end
			-- Next to the building: at most 2 cells from its footprint (Location is the top corner; up to 4x4).
			local l, c = target.Location, e.Location
			local dx = math.max(l.X - c.X, c.X - (l.X + 3), 0)
			local dy = math.max(l.Y - c.Y, c.Y - (l.Y + 3), 0)
			if math.max(dx, dy) <= 2 then
				target.Owner = e.Owner
				Captures = (Captures or 0) + 1
				e.Destroy()
				return
			end
			if e.IsIdle then
				attempt = attempt + 1
				MoveNextTo(e, target, attempt)
			end
			Trigger.AfterDelay(DateTime.Seconds(1), step)
		end
		step()
	end)
end

TakeTypes = function(pool, types)
	local taken = { }
	pool = Utils.Where(pool, function(a) return not a.IsDead end)
	Utils.Do(types, function(t)
		for i, u in ipairs(pool) do
			if u.Type == t then
				taken[#taken + 1] = u
				table.remove(pool, i)
				return
			end
		end
	end)
	return taken
end

-- Runs an original team script: { "Patrol", wp } (attack-move), { "Move", wp }, { "Wait", s }, { "Loop", wps }
-- (patrol the waypoints for good), { "Attack", quarries }, { "Capture", quarries }, { "MoveTo", type } (to the
-- closest such building of the player, or the Soviets' own silos for "namisl"), { "Deploy" }, { "Guard" }.
RunScript = function(units, steps)
	units = RA2.Alive(units)
	Utils.Do(units, function(u) Assigned[tostring(u)] = true end)
	local i = 0
	local nextStep
	nextStep = function()
		i = i + 1
		local alive = Utils.Where(RA2.Alive(units), function(u) return u.IsInWorld end)
		if #alive == 0 then return end
		local s = steps[i]
		if not s then return end
		local kind = s[1]
		if (kind == "Patrol" or kind == "Move") and not InBounds(RA2.WP(s[2]), 1) then
			nextStep()
		elseif kind == "Patrol" or kind == "Move" then
			Utils.Do(alive, function(u)
				if kind == "Patrol" and u.HasProperty("AttackMove") then u.AttackMove(RA2.WP(s[2]), 3) else u.Move(RA2.WP(s[2]), 3) end
			end)
			WaitIdle(alive, 150, nextStep)
		elseif kind == "MoveTo" then
			local owners = s[2] == "namisl" and { Soviets } or { Allies }
			local target = Nearest(Targets(owners, function(a) return a.Type == s[2] end), alive[1].Location)
			if target then
				Utils.Do(alive, function(u) MoveNextTo(u, target) end)
				WaitIdle(alive, 150, nextStep)
			else
				nextStep()
			end
		elseif kind == "Deploy" then
			Utils.Do(alive, function(u) if u.HasProperty("Deploy") then u.Deploy() end end)
			Trigger.AfterDelay(DateTime.Seconds(2), nextStep)
		elseif kind == "Wait" then
			Trigger.AfterDelay(DateTime.Seconds(s[2]), nextStep)
		elseif kind == "Loop" then
			local cells = RouteCells(s[2])
			if #cells > 0 then
				Utils.Do(alive, function(u) if u.HasProperty("Patrol") then u.Patrol(cells, true, 25) end end)
			end
		elseif kind == "Attack" then
			TeamAttack(alive, s[2])
		elseif kind == "Capture" then
			TeamCapture(alive, s[2])
		elseif kind == "Guard" then
			Utils.Do(alive, function(u) if u.HasProperty("AttackMove") then u.AttackMove(u.Location, 2) end end)
		end
	end
	nextStep()
end

WaitIdle = function(units, timeout, fn)
	local waited = 0
	local check
	check = function()
		waited = waited + 2
		local busy = Utils.Any(RA2.Alive(units), function(u) return u.IsInWorld and not u.IsIdle end)
		if busy and waited < timeout then
			Trigger.AfterDelay(DateTime.Seconds(2), check)
			return
		end
		fn()
	end
	Trigger.AfterDelay(DateTime.Seconds(2), check)
end

FactoryFor = function(type)
	if SovietShips[type] then return "nayard" end
	return SovietVehicles[type] and "naweap" or "nahand"
end

-- "Create Team": recruits the base's idle, unassigned units of the team's types; the AI builds the rest if it
-- has the factory for them.
CreateTeam = function(types, onReady)
	local free = Utils.Where(Soviets.GetActors(), function(a)
		return not a.IsDead and a.IsInWorld and a.HasProperty("Move") and a.IsIdle and not Assigned[tostring(a)]
	end)
	local units = TakeTypes(free, types)
	local have = { }
	Utils.Do(units, function(u)
		have[u.Type] = (have[u.Type] or 0) + 1
		Assigned[tostring(u)] = true
	end)
	local missing = { }
	Utils.Do(types, function(t)
		if (have[t] or 0) > 0 then have[t] = have[t] - 1 else missing[#missing + 1] = t end
	end)
	-- The base only builds once [BG2 AITrig & Prod Start] has run ("Production Begins").
	local buildable = Utils.Where(missing, function(t) return SovietProduction and #Soviets.GetActorsByType(FactoryFor(t)) > 0 end)
	if #buildable == 0 then
		onReady(units)
		return
	end
	RA2.BuildTeam(Soviets, buildable, FactoryFor, function(built)
		Utils.Do(built, function(u) units[#units + 1] = u end)
		onReady(RA2.Alive(units))
	end, 240)
end

-- [AITriggerTypes] (BadGuy2, from [BG2 AITrig & Prod Start]). Cond is the original condition (all "the player
-- owns" but one: the player's money), Diff = enabled on Easy/Normal/Hard, Max = the TeamType's Max, Also = the
-- trigger's second team.
-- Invasion teams ("Route") board an amphibious transport built at the naval yard, sail the route and land.
SetupAITeams = function()
	local owns = function(t, n) return function() return #Allies.GetActorsByType(t) >= n end end
	local ownsMore = function(t, n) return function() return #Allies.GetActorsByType(t) > n end end
	-- RA2's DEST: the two pre-placed ones convert to RV's "dest", built ones are "adest".
	local destroyers = function(n) return function() return #Allies.GetActorsByTypes({ "dest", "adest" }) >= n end end
	local all = { easy = true, normal = true, hard = true }
	local normalHard = { normal = true, hard = true }
	local easyHard = { easy = true, hard = true }
	local hardOnly = { hard = true }
	local guard = function(wp) return { { "Move", wp }, { "Guard" } } end
	local seaLoop = { 17, 19, 18, 81, 80, 81, 18, 19, 17, 79 }
	local landed = { { "Guard" } }

	AITeams = {
		{ Name = "_Defense Spy", Max = 1, Units = { "dog", "dog", "dog", "dog", "e2", "e2", "flakt", "flakt" }, Weight = 60, Diff = all, Cond = owns("spy", 2), Steps = guard(14), Defense = true },
		{ Name = "_Defense Lt Armor", Max = 1, Units = { "htnk", "dron", "dron", "shk", "shk", "shk" }, Weight = 60, Diff = all, Cond = owns("gaweap", 1), Steps = guard(16), Defense = true },
		{ Name = "_Defense Infantry", Max = 1, Units = { "deso", "deso", "e2", "e2", "e2", "e2", "e2", "e2", "shk", "shk" }, Weight = 60, Diff = all, Cond = owns("gapile", 1), Steps = guard(15), Defense = true },
		{ Name = "_Defense Rocketeers", Max = 2, Units = { "htk", "flakt", "flakt", "flakt", "flakt", "flakt" }, Weight = 60, Diff = all, Cond = owns("jumpjet", 3), Steps = guard(14), Defense = true },
		{ Name = "_Defense Harriers", Max = 2, Units = { "htk", "htk", "flakt", "flakt", "flakt" }, Weight = 60, Diff = all, Cond = ownsMore("orca", 2), Steps = guard(15), Defense = true },
		{ Name = "_Defense Solar Refractor", Max = 2, Units = { "v3", "v3", "dron", "dron", "dron" }, Weight = 60, Diff = all, Cond = owns("sref", 2), Steps = guard(16), Defense = true },
		{ Name = "_WDefense Dolphin", Max = 1, Units = { "sqd", "sqd", "sqd", "sub", "sub" }, Weight = 50, Diff = all, Cond = owns("dlph", 1), Steps = { { "Loop", seaLoop } }, Defense = true },
		{ Name = "_WDefense Carrier", Max = 1, Units = { "hyd", "hyd", "hyd", "dred" }, Weight = 60, Diff = normalHard, Cond = owns("carrier", 1), Steps = { { "Loop", seaLoop } }, Defense = true },
		{ Name = "_WDefense Destroyer", Max = 1, Units = { "sqd", "sqd", "hyd", "hyd", "sub", "sub" }, Weight = 60, Diff = all, Cond = destroyers(2), Steps = { { "Loop", seaLoop } }, Defense = true },
		-- AITrig_1 (GAAIRC > 1) and AITrig_2 (AMRADR > 1, the American Air Force Command): RV has one airfield type.
		{ Name = "_WDefense Aircraft", Max = 3, Units = { "hyd", "hyd", "hyd", "hyd", "hyd" }, Weight = 60, Diff = normalHard, Cond = ownsMore("gaairc", 1), Steps = guard(18), Defense = true },
		{ Name = "BG2 Base Patrol", Max = 2, Units = { "htk", "htk", "e2", "e2", "e2", "e2" }, Weight = 60, Diff = all, Cond = owns("gacsph", 1), Steps = { { "Loop", { 15, 48, 16, 14 } } }, Defense = true },
		{ Name = "_Attk Dreadnoughts 1", Max = 2, Units = { "dred", "dred", "hyd", "hyd", "hyd", "hyd" }, Weight = 50, Diff = normalHard,
			Cond = function() return Allies.Cash + Allies.Resources > 15000 end, Steps = { { "Attack", { "atesla", "Power", "Defense", "Any" } } } },
		{ Name = "_Attk Dreadnoughts 2", Max = 2, Units = { "dred", "dred", "hyd", "hyd", "hyd", "hyd" }, Weight = 70, Diff = hardOnly,
			Cond = owns("gacsph", 1), Steps = { { "Attack", { "gacsph", "gapowr", "Power", "Defense", "Factory", "Any" } } } },
		{ Name = "_Invade Harvesters 1", Max = 2, Units = { "dron", "dron", "shk", "shk", "shk", "shk", "flakt", "flakt" }, Weight = 50, Diff = normalHard,
			Cond = owns("garefn", 3), Route = { 25, 26, 99, 44, 27, 51 }, Steps = { { "Attack", { "Harvester", "Any" } } }, Also = "_Invade ConYard 1" },
		{ Name = "_Invade Harvesters 2", Max = 2, Units = { "dron", "dron", "shk", "shk", "shk", "shk", "flakt", "flakt" }, Weight = 50, Diff = normalHard,
			Cond = owns("garefn", 3), Route = { 20, 22, 52 }, Steps = { { "Attack", { "Harvester", "Any" } } }, Also = "_Invade w/ Rhino 1" },
		{ Name = "_Invade Harvesters 3", Max = 2, Units = { "dron", "dron", "shk", "shk", "shk", "shk", "flakt", "flakt" }, Weight = 50, Diff = easyHard,
			Cond = owns("cmin", 3), Route = { 45, 38 }, Steps = { { "Attack", { "Harvester", "Any" } } }, Also = "_Invade Desolaters 1" },
		{ Name = "_Invade ConYard 1", Max = 2, Units = { "apoc", "apoc" }, Weight = 50, Diff = hardOnly, Cond = ownsMore("gacnst", 1),
			Route = { 25, 26, 99, 44 }, Steps = { { "Attack", { "gacnst", "gatech", "Power", "Any" } } } },
		{ Name = "_Invade ConYard 2", Max = 2, Units = { "apoc", "apoc" }, Weight = 50, Diff = normalHard, Cond = ownsMore("gacnst", 1),
			Route = { 45, 34 }, Steps = { { "Attack", { "gacnst", "Defense", "Any" } } } },
		{ Name = "_Invade ConYard 3", Max = 2, Units = { "apoc", "apoc" }, Weight = 50, Diff = easyHard, Cond = ownsMore("gacnst", 1),
			Route = { 20, 22, 52 }, Steps = { { "Attack", { "gacnst", "Building", "Any" } } } },
		{ Name = "_Attk Sea 1", Max = 3, Units = { "sub", "sub", "hyd", "hyd" }, Weight = 40, Diff = all, Cond = destroyers(2), Steps = { { "Attack", { "Vehicle", "gayard", "Any" } } } },
		{ Name = "_Attk Sea 2", Max = 3, Units = { "sqd", "sqd", "sqd" }, Weight = 50, Diff = all, Cond = owns("gayard", 1), Steps = { { "Attack", { "Vehicle", "Any" } } } },
		{ Name = "_Attk Sea 3", Max = 2, Units = { "dred", "dred", "sub", "sub", "hyd", "hyd", "hyd" }, Weight = 50, Diff = hardOnly, Cond = owns("aegis", 1), Steps = { { "Attack", { "Vehicle", "gayard", "Any" } } } },
		{ Name = "_Invade Desolaters 1", Max = 3, Units = { "deso", "deso", "e2", "e2", "e2", "e2", "flakt", "flakt" }, Weight = 50, Diff = normalHard, Cond = ownsMore("gapile", 1),
			Route = { 45, 34 }, Steps = { { "MoveTo", "gapile" }, { "Deploy" } }, Also = "_Invade Harvesters 3" },
		{ Name = "_Invade Desolaters 2", Max = 2, Units = { "deso", "deso", "e2", "e2", "e2", "e2", "flakt", "flakt" }, Weight = 50, Diff = easyHard, Cond = owns("e1", 15),
			Route = { 20, 22, 23, 39 }, Steps = { { "MoveTo", "gapile" }, { "Deploy" } }, Also = "_Invade w/ Infantry 2" },
		{ Name = "_Invade Desolaters 3", Max = 2, Units = { "deso", "deso", "e2", "e2", "e2", "e2", "flakt", "flakt" }, Weight = 60, Diff = normalHard, Cond = owns("engineer", 3),
			Route = { 20, 22, 52 }, Steps = { { "MoveTo", "gapile" }, { "Deploy" } } },
		{ Name = "_Invade w/ Rhino 1", Max = 5, Units = { "htnk", "htnk" }, Weight = 50, Diff = all, Cond = owns("mtnk", 4),
			Route = { 20, 22, 23, 36 }, Steps = { { "Attack", { "gapowr", "Vehicle", "Any" } } }, Also = "_Invade Harvesters 1" },
		{ Name = "_Invade w/ Rhino 2", Max = 3, Units = { "htnk", "htnk" }, Weight = 50, Diff = all, Cond = owns("mgtk", 2),
			Route = { 25, 26, 99, 44, 27, 51 }, Steps = { { "Attack", { "gapowr", "Power", "Any" } } }, Also = "_Invade w/ Infantry 3" },
		{ Name = "_Invade w/ Rhino 3", Max = 3, Units = { "htnk", "htnk" }, Weight = 60, Diff = normalHard, Cond = owns("sref", 3),
			Route = { 20, 53 }, Steps = { { "Attack", { "atesla", "Defense", "Building", "Any" } } }, Also = "_Invade ConYard 2" },
		{ Name = "_Invade w/ Rhino 4", Max = 3, Units = { "htnk", "htnk" }, Weight = 50, Diff = all, Cond = function() return #Allies.GetActorsByType("mtnk") <= 3 end,
			Route = { 25, 26, 99, 55 }, Steps = { { "Attack", { "gatech", "Factory", "Any" } } }, Also = "_Invade w/ Infantry 4" },
		{ Name = "_Invade w/ Infantry 1", Max = 2, Units = { "e2", "e2", "e2", "e2", "e2", "dog", "dog", "shk", "flakt", "flakt" }, Weight = 50, Diff = all, Cond = owns("gapile", 1),
			Route = { 25, 26, 99, 44, 31 }, Steps = landed, Also = "_Invade ConYard 3" },
		{ Name = "_Invade w/ Infantry 2", Max = 2, Units = { "e2", "e2", "e2", "e2", "e2", "dog", "dog", "shk", "flakt", "flakt" }, Weight = 50, Diff = normalHard, Cond = owns("garefn", 2),
			Route = { 45, 38 }, Steps = landed, Also = "_Invade Desolaters 2" },
		{ Name = "_Invade w/ Infantry 3", Max = 3, Units = { "e2", "e2", "e2", "e2", "e2", "dog", "dog", "shk", "flakt", "flakt" }, Weight = 50, Diff = all, Cond = owns("jumpjet", 2),
			Route = { 20, 22, 23, 39 }, Steps = landed, Also = "_Invade w/ Rhino 2" },
		{ Name = "_Invade w/ Infantry 4", Max = 2, Units = { "e2", "e2", "e2", "e2", "e2", "dog", "dog", "shk", "flakt", "flakt" }, Weight = 50, Diff = all, Cond = owns("lcrf", 1),
			Route = { 25, 26, 99, 44, 27, 51 }, Steps = landed, Also = "_Invade w/ Rhino 4" }
	}
	TeamsByName = { }
	Utils.Do(AITeams, function(t) TeamsByName[t.Name] = t end)
end

-- The AI: every TeamDelay seconds it picks one of the eligible teams (weighted like the original) and builds
-- it at the Cuban base.
StartAI = function()
	SovietTeams = { }
	local busy = false
	local live = function(filter)
		SovietTeams = Utils.Where(SovietTeams, function(t) return #RA2.Alive(t.Units) > 0 end)
		return #Utils.Where(SovietTeams, filter)
	end
	local launch = function(team, done)
		local types = team.Units
		if team.Route then types = Utils.Concat({ "sapc" }, team.Units) end
		CreateTeam(types, function(units)
			if done then done() end
			if #units == 0 then return end
			SovietTeams[#SovietTeams + 1] = { Name = team.Name, Units = units, Defense = team.Defense }
			AITeamsSent = AITeamsSent + 1
			if team.Route then Embark(units, team.Route, team.Steps) else RunScript(units, team.Steps) end
		end)
	end
	local tick
	tick = function()
		if CubaDisarmed then return end
		Trigger.AfterDelay(DateTime.Seconds(TeamDelay[Difficulty]), tick)
		if busy or #Soviets.GetActorsByTypes({ "nahand", "naweap", "nayard" }) == 0 then return end
		local defenses = live(function(t) return t.Defense end)
		local attacks = live(function(t) return not t.Defense end)
		local eligible = Utils.Where(AITeams, function(t)
			if not t.Diff[Difficulty] or not t.Cond() then return false end
			if live(function(l) return l.Name == t.Name end) >= t.Max then return false end
			if t.Defense then return defenses < MaxDefenseTeams end
			return attacks < MaxAttackTeams[Difficulty]
		end)
		local total = 0
		Utils.Do(eligible, function(t) total = total + t.Weight end)
		if total == 0 then return end
		local roll = Utils.RandomInteger(0, total)
		local team
		for _, t in ipairs(eligible) do
			roll = roll - t.Weight
			if roll < 0 then
				team = t
				break
			end
		end
		team = team or eligible[#eligible]
		busy = true
		launch(team, function() busy = false end)
		if team.Also then launch(TeamsByName[team.Also]) end
	end
	Trigger.AfterDelay(DateTime.Seconds(5), tick)
end

-- Script 14 (load onto transport), the route, 8 (unload), then the team's script; the transport returns.
Embark = function(units, route, steps)
	local transport = Utils.Where(units, function(u) return u.Type == "sapc" end)[1]
	local troops = Utils.Where(units, function(u) return u.Type ~= "sapc" end)
	if not transport then
		RunScript(troops, steps)
		return
	end
	Utils.Do(troops, function(u) u.EnterTransport(transport) end)
	WaitIdle(troops, 60, function()
		if transport.IsDead then return end
		Utils.Do(RouteCells(route), function(c) transport.Move(c, 2) end)
		transport.UnloadPassengers()
		transport.CallFunc(function()
			Trigger.AfterDelay(DateTime.Seconds(3), function()
				RunScript(Utils.Where(troops, function(u) return not u.IsDead and u.IsInWorld end), steps)
				local back = RouteCells({ route[1] })[1]
				if back and not transport.IsDead then transport.Move(back, 2) end
			end)
		end)
	end)
end

-- [Play Crickets Sounds], [Play Beach Birds Sounds], [Play Harbor Birds Sounds], [Play Urban Murmur Sounds],
-- [Play Light Surf Sounds], [Play Hvy Surf Sounds 1/2]
SetupAmbience = function()
	local sounds = {
		{ "_Amb_CricketBed", { 85, 86, 56, 47, 55 } }, { "_Amb_BirdsBeach", { 51, 71, 52 } }, { "_Amb_BirdsHarbor", { 82, 83, 84 } },
		{ "_Amb_UrbanMurmur2", { 76, 59 } }, { "_Amb_OceanLight", { 61, 64 } },
		{ "_Amb_OceanHeavy", { 79, 17, 19, 18, 80, 81, 22, 53, 21, 44, 27, 28, 46, 23, 41 } }
	}
	Utils.Do(sounds, function(s)
		Utils.Do(s[2], function(n) RA2.Ambient(s[1], n) end)
	end)
end

-- [_Loss (Occurs)], [_Loss (Game Over)]
SetupFailure = function()
	local check
	check = function()
		if SilosDestroyed then return end
		local alive = Utils.Where(Allies.GetActors(), function(a)
			return a.HasProperty("Health") and not a.IsDead and a.Type ~= "pdplane"
		end)
		if #alive == 0 then
			Lost = true
			Trigger.AfterDelay(DateTime.Seconds(5), function() Allies.MarkFailedObjective(NukeObjective) end)
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), check)
	end
	check()
end
