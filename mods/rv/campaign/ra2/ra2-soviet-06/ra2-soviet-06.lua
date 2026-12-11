--[[
   Copyright (c) The OpenRA Developers and Contributors
   This file is part of OpenRA, which is free software. It is made
   available to you under the terms of the GNU General Public License
   as published by the Free Software Foundation, either version 3 of
   the License, or (at your option) any later version. For more
   information, see COPYING.
]]

-- Red Alert 2, Soviet mission 6: "Operation: Sub-Divide" (Hawaii).
-- A Lua re-implementation of the original map triggers (SOV06T.MAP). Map, briefing, text and speech are
-- converted from the player's own game files at startup; see ra2-campaign.lua and campaign/ra2/missions.yaml.
--
-- Flow (original trigger names in brackets):
--  1. The invasion force lands on the eastern island: Conscripts, then an MCV with Tesla Troopers and dogs by
--     amphibious transport, then three Typhoon subs and two Sea Scorpions [PlayerForcesLand1-3, MoveCamera,
--     UnlockInput]. The Allied base on Oahu sets its guards [Start1, Start2]; the coast guard patrols
--     [StartCoastGuard]. Starting money by difficulty ([General] CampaignMoneyDeltaEasy/Hard).
--  2. Objective 1: establish a base [!StateObjective1, RepeatObjective1]. Building the Construction Yard
--     completes it and gives Objective 2: destroy the Allied fleet [StartAsianFleetTimer, Obj1CompleteSpeech,
--     StateObjective2, RepeatObjective2]. A 15-minute countdown starts for the Korean fleet [AsianFleetTimer];
--     when it runs out the fleet arrives and attacks, and 400 s later three Allied carriers [AsianFleetSpawn,
--     CarrierAttack].
--  3. On Normal/Hard the Allies form scouting and harassment parties from the troops on Oahu [AlliedScouts1/2,
--     AlliedHarassment1, AlliedHarrassment2] and a carrier goes for the base late on [CarrierVsConYard].
--  4. Capturing the airport drops crates and sends two tank parties [AirportTaken, AirportTaken2]. Three
--     Dreadnoughts and two Sea Scorpions arrive at 13:20 [DreadReinforcements1-3]. Crates: [CreateCrates],
--     [FreeCrate] (the cows), [BunkerCaptured(Crate)], [WilliamsHouse], [ArizonaMemDestroyed]. Charging a
--     Tesla Coil hint movie [Hint-TeslaCoilCharge].
--  5. Sinking every Allied and Korean ship wins [AllNavyDestroyed, PlayerWin2]; losing everything fails
--     [PlayerLoss].
--
-- Not ported, as in the original:
--  - [BG1 Produce] (Production Begins, AI triggers begin) is disabled and nothing enables it, so the Allies never
--    produce: no [AITriggerTypes] teams (BaseDefGround1, Harriers1 and Harriers2 are also off in
--    [AITriggerTypesEnable]), no base rebuilding, and "Create Team" only recruits units the Allies have.
--    They own no Landing Craft, so the scouting/harassment parties (LCRF + troops) can't sail: the troops that
--    can be recruited gather at their rally point and head for the landing point as far as their island goes,
--    as the original's scripts end up doing without a transport.
--  - [HarriersAttack] (its tag is "HarriersAttack(NotUsed)", attached to nothing) and [Hint] (no actions).
--  - Cosmetic: "Make side cheer" [AllNavyDestroyed, CheerMore] and "Lock/Unlock input" [PlayerForcesLand1,
--    UnlockInput]; the camera jumps instead of scrolling [MoveCamera].

-- Original labels used by this mission (the importer exports exactly the quoted names it finds):
-- "MISSION:Sov6a" "MISSION:Sov06b" "MISSION:Sov06c" "MISSION:Sov06g" "EVA_ReinforcementsReady"
-- "_Amb_BirdsHarbor" "_Amb_OceanHeavy" "_Amb_BirdsBeach" "_Amb_BirdsTemperate1" "_Amb_BirdsTemperate2"
-- "_Amb_BirdsJungle1" "_Amb_BirdsJungle2" "_Amb_OceanLight" "_Amb_River" "_Amb_BirdsPark"

-- [AsianFleetTimer]: Timer Set 900.
KoreanFleetCountdown = 900
-- [DreadReinforcements1]: Elapsed Scenario Time 800.
GiftFleetDelay = 800
-- [General] CampaignMoneyDeltaEasy=5000, CampaignMoneyDeltaHard=-5000.
MoneyDelta = { easy = 5000, normal = 0, hard = -5000 }

NavalTypes = { "dest", "aegis", "carrier", "lcrf" }

-- Sea cells inside the playable area where ships arriving from beyond the map edge appear (Map.ClosestEdgeCell
-- can return a cell just outside the bounds, where ships can't move, or a land cell).
SeaEntry = {
	Landing = CPos.New(211, -45), -- for waypoint S (18)
	Korea = CPos.New(161, -131), -- waypoint AF (31)
	Gift = CPos.New(126, -101) -- for waypoint Q (16)
}

-- Script tags (actor.AddTag/HasTag need the ScriptTags trait, which RV's actors don't have): a registry keyed
-- by tostring(actor) ("type id", plus " (not in world)" while carried, which is dropped here).
Marks = { }
ActorKey = function(a)
	return (string.gsub(tostring(a), " %(not in world%)", ""))
end
Mark = function(a, tag)
	Marks[tag] = Marks[tag] or { }
	Marks[tag][ActorKey(a)] = true
end
IsMarked = function(a, tag)
	return Marks[tag] ~= nil and Marks[tag][ActorKey(a)] == true
end

WorldLoaded = function()
	USSR = Player.GetPlayer("Player")
	Allies = Player.GetPlayer("BadGuy1")
	Korea = Player.GetPlayer("KoreanFleet")
	CoastGuard = Player.GetPlayer("Other1")
	Neutral = Player.GetPlayer("Neutral")

	RA2.InitPlayer(USSR)
	Difficulty = Difficulty or "normal"
	USSR.Cash = math.max(0, USSR.Cash + (MoneyDelta[Difficulty] or 0))
	RA2.FocusCamera(RA2.WPos(98))

	SetupIntro()
	SetupObjectives()
	SetupAlliedBase()
	SetupCoastGuard()
	SetupHarassment()
	SetupReinforcements()
	SetupCrates()
	SetupAmbience()
	SetupFailure()
end

-- [PlayerForcesLand1-3], [MoveCamera], [UnlockInput]
SetupIntro = function()
	RA2.Reveal(98)
	RA2.Speech("EVA_EstablishBattlefieldControl")

	-- StartForce2: an amphibious transport with ten Conscripts lands at waypoint E. (The teams' origin,
	-- waypoint S, lies just beyond the playable area: they come in at the closest sea cell inside it.)
	StartForces = { }
	local entry = SeaEntry.Landing
	local land = function(cargo, to)
		local result = Reinforcements.ReinforceWithTransport(USSR, "sapc", cargo, { entry }, nil, function(transport)
			Unload(transport, RA2.WP(to))
		end)
		StartForces[#StartForces + 1] = result[1]
		return result
	end
	land({ "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2" }, 4)

	-- StartForce3: the MCV, two Tesla Troopers and two dogs at waypoint Z.
	Trigger.AfterDelay(DateTime.Seconds(3), function()
		local result = land({ "smcv", "shk", "shk", "dog", "dog" }, 25)
		MCV = Utils.Where(result[2], function(a) return a.Type == "smcv" end)[1]
	end)

	-- StartForce1a-e: three Typhoon subs and two Sea Scorpions take position offshore.
	Trigger.AfterDelay(DateTime.Seconds(6), function()
		local k = 0
		Utils.Do({ { "sub", 21 }, { "sub", 22 }, { "sub", 23 }, { "hyd", 24 }, { "hyd", 20 } }, function(s)
			local boat = Reinforcements.Reinforce(USSR, { s[1] }, { entry + CVec.New(-k, -k), RA2.WP(s[2]) })[1]
			k = k + 1
			StartForces[#StartForces + 1] = boat
		end)
		PlayerLanded = true
	end)

	Trigger.AfterDelay(DateTime.Seconds(12), function() Camera.Position = RA2.WPos(73) end)
	Trigger.AfterDelay(DateTime.Seconds(35), function() RA2.Speech("EVA_BattlefieldControlOnline") end)
end

LandTerrain = { Clear = true, Rough = true, Road = true, DirtRoad = true, Beach = true, Ore = true, Gems = true, Rail = true }

-- The closest cell to `cell` where infantry can stand (an "Unload" waypoint can sit in the shallows).
FindLand = function(cell)
	for r = 0, 8 do
		for dx = -r, r do
			for dy = -r, r do
				if math.max(math.abs(dx), math.abs(dy)) == r then
					local c = CPos.New(cell.X + dx, cell.Y + dy)
					if LandTerrain[Map.TerrainType(c)] then return c end
				end
			end
		end
	end
	return cell
end

-- A transport drives to `cell` and puts its passengers ashore there.
Unload = function(transport, cell)
	local land = FindLand(cell)
	transport.Move(land, 2)
	transport.UnloadPassengers(land, 4)
	local waited = 0
	local check
	check = function()
		if transport.IsDead or not transport.HasPassengers then return end
		waited = waited + 1
		-- Stuck (a crowded beach): try again from where it is.
		if waited % 20 == 0 and transport.IsIdle then
			transport.UnloadPassengers(FindLand(transport.Location), 6)
		end
		Trigger.AfterDelay(DateTime.Seconds(1), check)
	end
	Trigger.AfterDelay(DateTime.Seconds(1), check)
end

-- [!StateObjective1], [RepeatObjective1], [StartAsianFleetTimer], [Obj1CompleteSpeech], [StateObjective2],
-- [RepeatObjective2], [AsianFleetTimer], [AllNavyDestroyed], [PlayerWin2]
SetupObjectives = function()
	BaseObjective = USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov6a"))
	Trigger.AfterDelay(DateTime.Seconds(11), function()
		if BaseBuilt then return end
		RA2.Message("MISSION:Sov6a")
		RA2.Speech("EVA_NewObjectiveReceived")
		RA2.Every(200, function() RA2.Message("MISSION:Sov6a") end, function() return BaseBuilt or MissionWon end)
	end)

	RA2.OnOwned({ "nacnst" }, function()
		BaseBuilt = true
		FleetObjective = FleetObjective or USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov06g"))
		RA2.Message("MISSION:Sov06g")
		RA2.Every(200, function() RA2.Message("MISSION:Sov06g") end, function() return MissionWon end)
		Trigger.AfterDelay(DateTime.Seconds(5), function()
			USSR.MarkCompletedObjective(BaseObjective)
			if not MissionWon then RA2.Speech("EVA_PrimaryObjectiveAchieved") end
		end)
		Trigger.AfterDelay(DateTime.Seconds(20), StartFleetTimer)
	end)

	local check
	check = function()
		if MissionWon then return end
		if #NavalUnits(Allies) == 0 and #NavalUnits(Korea) == 0 then
			FleetDestroyed()
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), check)
	end
	Trigger.AfterDelay(DateTime.Seconds(6), check)
end

NavalUnits = function(player)
	return Utils.Where(player.GetActorsByTypes(NavalTypes), function(a) return not a.IsDead end)
end

FleetDestroyed = function()
	MissionWon = true
	StopTimer()
	RA2.Speech("EVA_PrimaryObjectiveAchieved")
	Trigger.AfterDelay(DateTime.Seconds(9), function()
		FleetObjective = FleetObjective or USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov06g"))
		USSR.MarkCompletedObjective(FleetObjective)
		USSR.MarkCompletedObjective(BaseObjective)
	end)
end

-- Timer Set/Text/Start and "Mission Timer Expired".
StartFleetTimer = function()
	if MissionWon or TimerEnd then return end
	TimerEnd = DateTime.GameTime + DateTime.Seconds(KoreanFleetCountdown)
	TimerRunning = true
	local update
	update = function()
		if not TimerRunning then return end
		local left = TimerEnd - DateTime.GameTime
		if left <= 0 then
			StopTimer()
			KoreanFleetArrives()
			return
		end
		UserInterface.SetMissionText(RA2.Text("MISSION:Sov06b") .. " " .. Utils.FormatTime(left))
		Trigger.AfterDelay(5, update)
	end
	update()
end

StopTimer = function()
	if not TimerRunning then return end
	TimerRunning = false
	UserInterface.SetMissionText("")
end

-- [AsianFleetSpawn], [CarrierAttack]: AsianFleet1-4 sail in at waypoint AF and attack the base.
KoreanFleetArrives = function()
	if MissionWon or KoreanFleetArrived then return end
	KoreanFleetArrived = true
	local entry = SeaEntry.Korea
	local fleets = {
		{ { "dest", "dest", "dest", "dest", "carrier" }, 5, { Quarry.Defense, Quarry.Power, Quarry.Infantry, Quarry.Garrisoned, Quarry.Any } },
		{ { "aegis", "carrier" }, 7, { Quarry.Type("narefn"), Quarry.Type("nacnst"), Quarry.Factory, Quarry.Defense, Quarry.Power, Quarry.Vehicle, Quarry.Any } },
		{ { "aegis", "carrier", "carrier", "carrier" }, 7, { Quarry.Type("narefn"), Quarry.Type("nacnst"), Quarry.Factory, Quarry.Defense, Quarry.Power, Quarry.Vehicle, Quarry.Any } },
		{ { "dest", "dest" }, 8, { Quarry.Factory, Quarry.Defense, Quarry.Vehicle, Quarry.Power, Quarry.Any } }
	}
	KoreanShips = { }
	local i = 0
	Utils.Do(fleets, function(f)
		local ships = Reinforcements.Reinforce(Korea, f[1], { entry + CVec.New(i * 4, i * 4) }, 25)
		i = i + 1
		Utils.Do(ships, function(s) KoreanShips[#KoreanShips + 1] = s end)
		Trigger.AfterDelay(DateTime.Seconds(20), function() TeamAttack(ships, f[3], { f[2] }) end)
	end)
	RA2.Ping(32, HSLColor.Red)
	RA2.Reveal(32)
	RA2.RadarMovie("s06_p01e.bik")

	-- [CarrierAttack]: 3Carriers (Create Team: three of the carriers in the harbour).
	Trigger.AfterDelay(DateTime.Seconds(400), function()
		if MissionWon then return end
		local units = Recruit(Allies, { "carrier", "carrier", "carrier" })
		CarrierAttackSent = #units
		TeamAttack(units, { Quarry.Building, Quarry.Any })
	end)
end

-- [Start1], [Start2]: the base guards (BaseDef1-3: Grizzlies at waypoints AL/AN/AM; BaseDef4(Navy): a
-- destroyer) and four Harriers flown in at waypoint CR that join the airfields (BaseDef5(Harriers), a team
-- disbanded right away). The original's Harriers neither acquire targets nor retaliate ([ORCA]); RV's
-- Harriers hold fire.
SetupAlliedBase = function()
	Trigger.AfterDelay(DateTime.Seconds(1), function()
		Utils.Do({ { 2, 37 }, { 3, 39 }, { 3, 38 } }, function(d)
			local types = { }
			for _ = 1, d[1] do types[#types + 1] = "mtnk" end
			TeamGuard(Recruit(Allies, types), RA2.WP(d[2]))
		end)
		local yard = Allies.GetActorsByType("gayard")[1]
		local dest = Recruit(Allies, { "dest" })
		if yard then TeamGuard(dest, yard.Location) end

		local harriers = Reinforcements.Reinforce(Allies, { "orca", "orca", "orca", "orca" }, { Map.ClosestEdgeCell(RA2.WP(95)), RA2.WP(95) })
		Utils.Do(harriers, function(h)
			Mark(h, "team")
			h.Stance = "HoldFire"
			Trigger.AfterDelay(DateTime.Seconds(4), function() if not h.IsDead then h.ReturnToBase() end end)
		end)
	end)
end

-- [StartCoastGuard]: CoastGuard1-4, a coast guard boat each, patrol with 10 s stops.
SetupCoastGuard = function()
	local routes = { { 78, { 79, 80, 78 } }, { 81, { 82, 83, 84, 81 } }, { 85, { 86, 87, 85 } }, { 88, { 89, 88 } } }
	Trigger.AfterDelay(DateTime.Seconds(30), function()
		local boats = CoastGuard.GetActorsByType("cdest")
		Utils.Do(routes, function(r)
			local boat = Nearest(Utils.Where(boats, function(b) return not IsMarked(b, "patrol") end), RA2.WP(r[1]))
			if not boat then return end
			Mark(boat, "patrol")
			local loop
			loop = function()
				if boat.IsDead then return end
				Utils.Do(r[2], function(n)
					boat.Wait(DateTime.Seconds(10))
					boat.AttackMove(RA2.WP(n), 2)
				end)
				boat.CallFunc(loop)
			end
			loop()
		end)
	end)
end

-- Target classes of the original team scripts ("Attack" quarry types) among the player's actors.
Quarry = {
	Any = function(a) return true end,
	Building = function(a) return a.HasProperty("StartBuildingRepairs") end,
	Infantry = function(a) return a.HasProperty("Move") and Utils.Any({ "e2", "shk", "flakt", "engineer", "dog", "ivan" }, function(t) return t == a.Type end) end,
	Vehicle = function(a) return a.HasProperty("Move") and not Quarry.Infantry(a) end,
	Factory = function(a) return Utils.Any({ "nahand", "naweap", "nayard", "nacnst" }, function(t) return t == a.Type end) end,
	Defense = function(a) return Utils.Any({ "nalasr", "tesla", "naflak", "nawall" }, function(t) return t == a.Type end) end,
	Power = function(a) return a.Type == "napowr" end,
	Garrisoned = function(a) return string.sub(a.Type, 1, 2) == "ca" and a.Type ~= "caairp" end,
	Tech = function(a) return a.Type == "caairp" end,
	Type = function(t) return function(a) return a.Type == t end end
}

PlayerTargets = function(filter)
	return Utils.Where(USSR.GetActors(), function(a)
		return not a.IsDead and a.IsInWorld and a.HasProperty("Health") and filter(a)
	end)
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
-- first class that exists, then the next, and finally hunt. `via` are waypoints to pass first.
TeamAttack = function(units, quarries, via)
	local alive = RA2.Alive(units)
	if #alive == 0 then return end
	Utils.Do(alive, function(u)
		Mark(u, "team")
		if u.HasProperty("Stance") then u.Stance = "AttackAnything" end
		Utils.Do(via or { }, function(n) if u.HasProperty("AttackMove") then u.AttackMove(RA2.WP(n), 3) else u.Move(RA2.WP(n), 3) end end)
	end)
	local lastSeen = { }
	local step
	step = function()
		alive = Utils.Where(RA2.Alive(units), function(u) return u.IsInWorld end)
		if #alive == 0 or MissionWon then return end
		local target
		for _, q in ipairs(quarries) do
			target = Nearest(PlayerTargets(q), alive[1].Location)
			if target then break end
		end
		if not target then
			Utils.Do(alive, function(u) if u.HasProperty("Hunt") then IdleHunt(u) end end)
			return
		end
		Utils.Do(alive, function(u)
			if not u.IsIdle then return end
			local key = ActorKey(u)
			local dx, dy = u.Location.X - target.Location.X, u.Location.Y - target.Location.Y
			if math.abs(dx) + math.abs(dy) <= 8 and u.HasProperty("Attack") and u.CanTarget(target) then
				u.Attack(target, true, true)
			elseif lastSeen[key] and lastSeen[key].X == u.Location.X and lastSeen[key].Y == u.Location.Y and u.HasProperty("Hunt") then
				-- No path to that spot (a ship and an inland target, a crowd): let the unit find its own way.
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

TeamGuard = function(units, cell)
	Utils.Do(RA2.Alive(units), function(u)
		Mark(u, "team")
		if u.HasProperty("AttackMove") then u.AttackMove(cell, 3) end
	end)
end

-- "Create Team": idle Allied units of the right types not yet in a team join. Nothing is built: the Allies
-- never begin production (see the header).
Recruit = function(owner, types)
	local got = { }
	Utils.Do(types, function(t)
		local free = Utils.Where(owner.GetActorsByType(t), function(a)
			return not a.IsDead and a.IsInWorld and not IsMarked(a, "team")
		end)[1]
		if free then
			Mark(free, "team")
			got[#got + 1] = free
		end
	end)
	return got
end

-- Landing parties (Scouts1/2, Harrass1-3, AirportHarass): troops and a Landing Craft that meet at waypoint
-- `from`, load, sail to `to` and unload. The Allies own no Landing Craft and never build one, so the troops
-- that can be recruited gather at the rally point and head for the landing point as far as their island goes.
LandingTeam = function(types, from, to)
	local units = Recruit(Allies, types)
	if #units == 0 then return end
	LandingsSent = (LandingsSent or 0) + 1
	Utils.Do(units, function(u)
		u.AttackMove(RA2.WP(from), 3)
		u.AttackMove(RA2.WP(to), 3)
	end)
end

-- The landing teams of the original (TeamTypes): units, rally waypoint, landing waypoint.
Teams = {
	Scouts1 = function() LandingTeam({ "e1", "e1", "e1", "e1", "e1", "lcrf" }, 45, 9) end,
	Scouts2 = function() LandingTeam({ "e1", "e1", "e1", "e1", "e1", "lcrf" }, 46, 48) end,
	Harrass1 = function() LandingTeam({ "mtnk", "mtnk", "lcrf" }, 43, 10) end,
	Harrass2 = function() LandingTeam({ "lcrf", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1" }, 44, 10) end,
	Harrass3 = function() LandingTeam({ "mtnk", "mtnk", "lcrf" }, 49, 48) end,
	AirportHarass = function() LandingTeam({ "mtnk", "mtnk", "lcrf" }, 42, 33) end
}

-- [AlliedScouts1], [AlliedHarassment1], [AlliedHarrassment2], [AlliedScouts2], [CarrierVsConYard] (Normal/Hard)
SetupHarassment = function()
	if Difficulty == "easy" then return end
	local harassment2 = function()
		if Harassment2 then return end
		Harassment2 = true
		Trigger.AfterDelay(DateTime.Seconds(150), function()
			Utils.Do({ "Harrass1", "Harrass1", "Harrass3", "Harrass3", "Harrass2", "Harrass2" }, function(t) Teams[t]() end)
		end)
	end
	Trigger.AfterDelay(DateTime.Seconds(90), function()
		Teams.Scouts1()
		Trigger.AfterDelay(DateTime.Seconds(100), function()
			Utils.Do({ "Harrass1", "Harrass1", "Harrass2" }, function(t) Teams[t]() end)
			harassment2()
		end)
	end)
	Trigger.AfterDelay(DateTime.Seconds(350), function()
		Teams.Scouts2()
		harassment2()
	end)
	-- Naval3: one carrier.
	Trigger.AfterDelay(DateTime.Seconds(1400), function()
		if MissionWon then return end
		local units = Recruit(Allies, { "carrier" })
		CarrierVsConYardSent = #units
		TeamAttack(units, { Quarry.Building, Quarry.Power, Quarry.Any })
	end)
end

-- [DreadReinforcements1-3], [AirportTaken], [AirportTaken2]
SetupReinforcements = function()
	Trigger.AfterDelay(DateTime.Seconds(GiftFleetDelay), function()
		if MissionWon then return end
		GiftFleet = Reinforcements.Reinforce(USSR, { "dred", "dred", "dred", "hyd", "hyd" }, { SeaEntry.Gift }, 15, function(a)
			a.Move(RA2.WP(75), 4)
			a.CallFunc(function()
				if DreadsHome then return end
				DreadsHome = true
				RA2.Ping(11, HSLColor.Green)
				RA2.Speech("EVA_ReinforcementsReady")
			end)
		end)
		Trigger.AfterDelay(DateTime.Seconds(15), function()
			RA2.Reveal(26)
			RA2.Ping(26, HSLColor.Green)
			RA2.Message("MISSION:Sov06c")
			RA2.Speech("EVA_ReinforcementsHaveArrived")
		end)
	end)

	local airport = RA2.Tagged("AirportTaken")[1]
	local watch
	watch = function()
		if not airport or airport.IsDead then return end
		if airport.Owner ~= USSR then
			Trigger.AfterDelay(DateTime.Seconds(2), watch)
			return
		end
		AirportCaptured = true
		Actor.Create("crate", true, { Owner = Neutral, Location = RA2.WP(28) })
		Actor.Create("crate", true, { Owner = Neutral, Location = RA2.WP(29) })
		RA2.RadarMovie("s06_p02e.bik")
		Trigger.AfterDelay(DateTime.Seconds(20), function()
			Teams.AirportHarass()
			Teams.AirportHarass()
		end)
	end
	watch()
end

-- [CreateCrates], [FreeCrate], [BunkerCaptured(Crate)], [WilliamsHouse], [ArizonaMemDestroyed],
-- [Hint-TeslaCoilCharge]
SetupCrates = function()
	Trigger.AfterDelay(DateTime.Seconds(5), function()
		Actor.Create("crate", true, { Owner = Neutral, Location = RA2.WP(30) })
		Actor.Create("crate", true, { Owner = Neutral, Location = RA2.WP(34) })
	end)

	local cows = RA2.Tagged("FreeCrate")
	if #cows > 0 then
		Trigger.OnAllKilled(cows, function() Actor.Create("crate", true, { Owner = Neutral, Location = RA2.WP(19) }) end)
	end

	local onTaken = function(trigger, fn)
		local building = RA2.Tagged(trigger)[1]
		if not building then return end
		local check
		check = function()
			if building.IsDead then return end
			local garrisoned = building.HasProperty("GarrisonerCount") and building.GarrisonerCount > 0
				and building.Garrisoners[1].Owner == USSR
			if building.Owner == USSR or garrisoned then
				fn()
				return
			end
			Trigger.AfterDelay(DateTime.Seconds(2), check)
		end
		check()
	end
	onTaken("BunkerCaptured(Crate)", function() Actor.Create("crate", true, { Owner = Neutral, Location = RA2.WP(50) }) end)
	-- Crate type 14: a veteran promotion.
	onTaken("WilliamsHouse", function() Actor.Create("crate.veteran", true, { Owner = Neutral, Location = RA2.WP(97) }) end)

	local memorial = RA2.Tagged("ArizonaMemDestroyed")[1]
	if memorial then
		Trigger.OnKilled(memorial, function() Actor.Create("crate", true, { Owner = Neutral, Location = RA2.WP(74) }) end)
	end

	Trigger.OnAnyProduction(function(producer, produced)
		if TeslaHintShown or produced.Owner ~= USSR or produced.Type ~= "shk" then return end
		if #USSR.GetActorsByType("tesla") == 0 then return end
		TeslaHintShown = true
		RA2.RadarMovie("s06_p03e.bik")
	end)
end

-- [AmbientSounds1-3]
SetupAmbience = function()
	local sounds = {
		{ "_Amb_BirdsHarbor", 52 }, { "_Amb_BirdsHarbor", 51 }, { "_Amb_OceanHeavy", 54 }, { "_Amb_OceanHeavy", 55 },
		{ "_Amb_OceanHeavy", 56 }, { "_Amb_OceanHeavy", 57 }, { "_Amb_OceanHeavy", 58 }, { "_Amb_OceanHeavy", 59 },
		{ "_Amb_OceanHeavy", 60 }, { "_Amb_OceanHeavy", 61 }, { "_Amb_OceanHeavy", 62 }, { "_Amb_OceanHeavy", 63 },
		{ "_Amb_OceanHeavy", 64 }, { "_Amb_BirdsHarbor", 53 }, { "_Amb_BirdsBeach", 65 },
		{ "_Amb_BirdsTemperate1", 66 }, { "_Amb_BirdsTemperate1", 67 }, { "_Amb_BirdsTemperate1", 68 },
		{ "_Amb_BirdsTemperate2", 69 }, { "_Amb_BirdsTemperate1", 70 }, { "_Amb_BirdsJungle1", 71 },
		{ "_Amb_BirdsTemperate2", 72 }, { "_Amb_OceanLight", 75 }, { "_Amb_River", 76 }, { "_Amb_OceanHeavy", 77 },
		{ "_Amb_BirdsJungle1", 90 }, { "_Amb_BirdsTemperate1", 91 }, { "_Amb_BirdsJungle1", 92 }, { "_Amb_BirdsPark", 93 },
		{ "_Amb_BirdsJungle2", 94 }, { "_Amb_BirdsTemperate1", 95 }, { "_Amb_BirdsJungle1", 96 }
	}
	Utils.Do(sounds, function(s) RA2.Ambient(s[1], s[2]) end)
end

-- [PlayerLoss] (enabled at 6 s, disabled once the fleet is sunk): everything the player has is destroyed.
SetupFailure = function()
	local check
	check = function()
		if MissionWon then return end
		local alive = Utils.Where(USSR.GetActors(), function(a)
			return a.HasProperty("Health") and not a.IsDead and a.Type ~= "pdplane.reinforcements"
		end)
		if #alive == 0 then
			PlayerWiped = true
			USSR.MarkFailedObjective(FleetObjective or BaseObjective)
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), check)
	end
	Trigger.AfterDelay(DateTime.Seconds(8), check)
end
