--[[
   Copyright (c) The OpenRA Developers and Contributors
   This file is part of OpenRA, which is free software. It is made
   available to you under the terms of the GNU General Public License
   as published by the Free Software Foundation, either version 3 of
   the License, or (at your option) any later version. For more
   information, see COPYING.
]]

-- Red Alert 2, Allied mission 9: "Operation: Sun Temple" (Yucatan).
-- A Lua re-implementation of the original map triggers (ALL09T.MAP). Map, briefing, text and speech are
-- converted from the player's own game files at startup; see ra2-campaign.lua and campaign/ra2/missions.yaml.
--
-- Flow (original trigger names in brackets):
--  1. Five elite Navy SEALs parachute into the jungle [SEAL Insertion GO, Move Camera LZ, Reveal Around AN/AO/K];
--     once they are down the objectives are given [Seals have Landed]: capture or destroy the Mayan Prism
--     Pyramids (the "research facility") and destroy the Soviet base.
--  2. The Soviets patrol their base, the beach and the village [Base Life, Village Life].
--  3. Killing the guards of the prison camp frees ten GIs [Rescue POWs, POW GI Freed, POW Movie]; killing the
--     vehicle guards frees two Grizzlies and a Nighthawk brings five Engineers [Rescue Vehicles, POW Vehicles
--     Freed]. Both done, the Soviets come to check [BG1 Check POW]; a Flak Track patrol starts on Normal/Hard
--     [BG1 Flak Patrol Enable/Begin, Flak Patrol Disable (Easy/Med/Hard)].
--  4. Capturing the airport gives the paradrop; BadGuy3 sends Engineers to take it back [Player Captures Airport,
--     Hack of the Airport, BG3 Airport Engineers, BG3 Airport Team KIA, Stop BG3 Airport Engineers].
--  5. The pyramids are Prism cannons [Player sees Pyramid 1/2]. Captured or destroyed, each brings SEALs (and an
--     Engineer) on Easy/Normal [1/2 Captured (Player/Hack), Pyramid 1/2 Destroyed, Change Pyramid 1/2, 1 Seal (2),
--     2 Seals (2)]; owning one reveals the Soviet base [Player Owns Prism Pyramid].
--  6. Attacking the base's defences turns its army loose [BG1 Attk Response 1/2, BG1 Attk Response D, Attacked
--     Radar]. Captured factories are counter-attacked [Captured War Factory/Con Yard, Attack WarFactory/ConYard];
--     with Barracks and War Factory gone everything hunts [Destroyed Barracks/War Factory, All To Hunt]. Easy
--     removes some Soviet vehicles [Destroy Vehicles].
--  7. Victory once the pyramids and the Soviet base are gone [Balabos KIA, BG1 KIA, _Win, _Win Text]. Losing
--     everything after the landing fails the mission [_Loss].
--  The original's "Hack" house (the player-controlled Engineers whose captures are handed to the player) is the
--  player here.
--
-- Not ported, and why:
--  - [AITriggerTypes] Attack Barracks / Attack ConYard / Attack WarFactory: all three are switched off in the map
--    ([AITriggerTypesEnable] = no), so "AI triggers begin" in [BG1 Attk Response 1/2] and [Captured Barracks]
--    starts nothing. "Production Begins" only restarts base rebuilding, which RV's scripted houses don't do.
--  - [Flak Patrol Disable (Hard)] ("Discovered by player") is attached to nothing and never fires: on Hard the
--    Flak Track patrols keep coming until the War Factory is captured or destroyed.
--  - [Flak Patrol Disable (Easy)]: the patrol is never enabled on Easy.
--  - The [Captured .../Change ...] triggers for the Radar, Barracks, War Factory, Service Depot, Construction Yard,
--    Battle Lab, Refineries, Reactors and pyramids only hand the Hack house's captures to the player, which RV's
--    capture does directly (the counter-attacks they start are ported).
--  - Cosmetic engine effects: Lock/Unlock input, Set Tab, Make side cheer [Cheer], Destroy Team (SEAL Insertion).

Schedule = { LZCamera = 5, RevealAN = 7, RevealAO = 12, RevealK = 21, LandingFallback = 60, FlakPatrol = 60, FlakDisableNormal = 200 }

-- Starting money on top of the house's credits ([General] CampaignMoneyDeltaEasy/Hard = +50/-50, x100).
MoneyDelta = { easy = 5000, normal = 0, hard = -5000 }

-- How close (cells) a player unit must come to a pyramid to "discover" it [Player sees Pyramid 1/2].
DiscoverRange = 7

-- Original labels used by this mission (the importer exports exactly the quoted names it finds):
-- "MISSION:All09a" "MISSION:All09b" "MISSION:All09c" "MISSION:All09d" "Mis_A9_SealFightersJoining"
-- "Mis_A9_SealNoTemple"

WorldLoaded = function()
	Allies = Player.GetPlayer("Player")
	BadGuy1 = Player.GetPlayer("BadGuy1")
	BadGuy2 = Player.GetPlayer("BadGuy2")
	BadGuy3 = Player.GetPlayer("BadGuy3")
	Balabos = Player.GetPlayer("Balabos")
	Neutral = Player.GetPlayer("Neutral")

	RA2.InitPlayer(Allies)
	Difficulty = Difficulty or "normal"
	Allies.Cash = math.max(0, Allies.Cash + MoneyDelta[Difficulty])

	Pyramid1 = RA2.Tagged("Change Pyramid 1")[1]
	Pyramid2 = RA2.Tagged("Change Pyramid 2")[1]
	Airport = RA2.Tagged("Hack of the Airport")[1]
	Barracks = RA2.Tagged("Change Barracks")[1]
	WarFactory = RA2.Tagged("Change War Factory")[1]
	ConYard = RA2.Tagged("Captured Con Yard")[1]
	SovietRadar = RA2.Tagged("Change Radar")[1]

	RA2.FocusCamera(RA2.WPos(98))
	SetupLanding()
	SetupPatrols()
	SetupPrisoners()
	SetupAirport()
	SetupPyramids()
	SetupBase()
	SetupVictory()
	SetupFailure()
end

-- [SEAL Insertion GO], [Move Camera LZ], [Seals have Landed], [Reveal Around AN/AO/K]
SetupLanding = function()
	RA2.Speech("EVA_EstablishBattlefieldControl")
	RA2.Reveal(98)
	-- Droppod team with UseTransportOrigin: the plane comes in over wp9 and drops at wp10 (K).
	SEALs = RA2.Paradrop(Allies, { "ghost", "ghost", "ghost", "ghost", "ghost" }, RA2.WP(10), function(u)
		-- RA2 VeteranLevel=3 is elite: RV needs three promotions for that.
		pcall(function() u.GiveLevels(3, true) end)
	end)
	Trigger.AfterDelay(DateTime.Seconds(Schedule.LZCamera), function() Camera.Position = RA2.WPos(10) end)
	Trigger.AfterDelay(DateTime.Seconds(Schedule.RevealAN), function() RA2.Reveal(39) end)
	Trigger.AfterDelay(DateTime.Seconds(Schedule.RevealAO), function() RA2.Reveal(40) end)
	Trigger.AfterDelay(DateTime.Seconds(Schedule.RevealK), function() RA2.Reveal(10) end)

	RA2.OnCellTag("Seals have Landed", SealsLanded, function(a) return a.Owner == Allies and a.Type == "ghost" end)
	-- Should a SEAL drift outside the landing zone, the objectives still come.
	Trigger.AfterDelay(DateTime.Seconds(Schedule.LandingFallback), SealsLanded)
end

SealsLanded = function()
	if Landed then return end
	Landed = true
	RA2.Message("MISSION:All09a")
	RA2.Message("MISSION:All09b")
	AddObjectives()
	RA2.Speech("EVA_BattlefieldControlOnline")
	RA2.Reveal(13)
end

AddObjectives = function()
	if PyramidObjective then return end
	PyramidObjective = Allies.AddPrimaryObjective(RA2.Text("MISSION:All09a"))
	BaseObjective = Allies.AddPrimaryObjective(RA2.Text("MISSION:All09b"))
end

-- Units already on the map join a team ("Create Team"): the nearest ones of each type to the team's waypoint.
Recruited = { }
Recruit = function(owner, types, wp)
	local cell = RA2.WP(wp)
	local team = { }
	Utils.Do(types, function(t)
		local best, bestDistance
		Utils.Do(owner.GetActorsByType(t), function(a)
			if a.IsDead or not a.IsInWorld or Recruited[tostring(a)] then return end
			local d = math.abs(a.Location.X - cell.X) + math.abs(a.Location.Y - cell.Y)
			if not best or d < bestDistance then best, bestDistance = a, d end
		end)
		if best then
			Recruited[tostring(best)] = true
			team[#team + 1] = best
		end
	end)
	return team
end

PatrolRoute = function(units, waypoints, wait)
	local cells = { }
	Utils.Do(waypoints, function(n) cells[#cells + 1] = RA2.WP(n) end)
	Utils.Do(units, function(u)
		if not u.IsDead and u.HasProperty("Patrol") then
			u.Stop()
			u.Patrol(cells, true, DateTime.Seconds(wait or 5))
		end
	end)
	return units
end

-- A patrol that ends by hunting ("11,15" at the end of the script): one round, then hunt.
PatrolThenHunt = function(units, waypoints)
	Utils.Do(units, function(u)
		if u.IsDead then return end
		u.Stop()
		Utils.Do(waypoints, function(n) u.AttackMove(RA2.WP(n), 2) end)
		IdleHunt(u)
	end)
	return units
end

-- [Base Life], [Village Life]
SetupPatrols = function()
	PatrolRoute(Recruit(BadGuy1, { "dog", "dog" }, 0), { 1, 2, 3, 4, 5, 6, 7, 8, 0 }, 1)
	PatrolRoute(Recruit(BadGuy1, { "dog", "dog" }, 4), { 4, 5, 6, 7, 8, 0, 1, 2, 3 }, 1)
	PatrolRoute(Recruit(BadGuy1, { "e2", "e2", "e2", "e2", "e2" }, 1), { 21, 22, 0, 1 }, 5)
	PatrolRoute(Recruit(BadGuy1, { "e2", "e2", "e2", "e2", "e2" }, 3), { 23, 21, 1, 3 }, 8)
	Utils.Do(Recruit(BadGuy1, { "shk" }, 24), function(u) u.AttackMove(RA2.WP(24), 2) end)
	Utils.Do(Recruit(BadGuy1, { "shk" }, 25), function(u) u.AttackMove(RA2.WP(25), 2) end)
	PatrolRoute(Recruit(BadGuy1, { "e2", "e2", "e2", "e2", "shk", "dog", "dog" }, 26), { 27, 28, 20, 15, 17, 21, 22, 26 }, 8)

	PatrolRoute(Recruit(BadGuy2, { "e2", "e2", "dog" }, 13), { 12, 13 }, 4)
	PatrolRoute(Recruit(BadGuy2, { "e2", "e2", "dog" }, 14), { 15, 14 }, 6)
	PatrolRoute(Recruit(BadGuy2, { "e2", "e2", "dog" }, 16), { 17, 13, 16 }, 7)

	Utils.Do(BadGuy1.GetActorsByType("harv"), function(h) pcall(function() h.FindResources() end) end)

	-- [Destroy Vehicles] (Easy): some of the base's vehicles are removed at the start.
	if Difficulty == "easy" then
		Utils.Do(RA2.Tagged("Destroy Vehicles"), function(a) a.Destroy() end)
	end
end

-- [Rescue POWs], [POW GI Freed], [POW Movie], [Rescue Vehicles], [POW Vehicles Freed], [BG1 Check POW],
-- [BG1 Flak Patrol Enable/Begin], [Flak Patrol Disable (Easy/Med/Hard)]
SetupPrisoners = function()
	local guards = RA2.Tagged("Rescue POWs")
	Trigger.OnAllKilledOrCaptured(guards, function()
		POWsRescued = true
		RA2.Ping(18, HSLColor.Green)
		RA2.Reveal(18)
		local pows = RA2.Tagged("POW GI Freed")
		RA2.ChangeOwner(pows, Allies)
		RA2.Flash(pows)
		RA2.Speech("Mis_A9_SealFightersJoining")
		Trigger.AfterDelay(DateTime.Seconds(3), function() RA2.RadarMovie("a09_p01e.bik") end)
		CheckPOWs()
	end)

	local vehicleGuards = RA2.Tagged("Rescue Vehicles")
	Trigger.OnAllKilledOrCaptured(vehicleGuards, function()
		VehiclesFreed = true
		RA2.Ping(13, HSLColor.Green)
		RA2.Reveal(19)
		local tanks = RA2.Tagged("POW Vehicles Freed")
		RA2.ChangeOwner(tanks, Allies)
		RA2.Flash(tanks)
		HeliEngineers()
		RA2.Speech("EVA_ReinforcementsHaveArrived")
		CheckPOWs()
		if Difficulty ~= "easy" then
			FlakPatrol()
			RA2.Every(Schedule.FlakPatrol, FlakPatrol, FlakPatrolStopped)
		end
	end)
end

-- Heli_Engineer Reinforce: a Nighthawk with five Engineers lands at the camp (wp13).
HeliEngineers = function()
	local entry = Map.ClosestEdgeCell(RA2.WP(47))
	local result = Reinforcements.ReinforceWithTransport(Allies, "shad", { "engineer", "engineer", "engineer", "engineer", "engineer" },
		{ entry, RA2.WP(13) }, { entry })
	HeliEngineerTeam = result[2]
end

CheckPOWs = function()
	if not POWsRescued or not VehiclesFreed or POWCheckSent then return end
	POWCheckSent = true
	local route = { 1, 17, 13, 17, 14, 17, 16, 17 }
	local htk = Reinforcements.Reinforce(BadGuy1, { "htk" }, { RA2.WP(29) }, 0)
	local inf = Reinforcements.Reinforce(BadGuy1, { "e2", "e2", "e2", "e2", "shk", "dog", "dog" }, { RA2.WP(29) }, 0)
	PatrolRoute(htk, route, 5)
	PatrolRoute(inf, route, 5)
	Utils.Do({ 1, 3, 38, 46 }, function(n) RA2.Reveal(n) end)
end

FlakPatrolStopped = function()
	if WarFactoryLost then return true end
	return Difficulty == "normal" and DateTime.GameTime >= DateTime.Seconds(Schedule.FlakDisableNormal)
end

FlakPatrol = function()
	if FlakPatrolStopped() and FlakPatrols then return end
	FlakPatrols = (FlakPatrols or 0) + 1
	local htk = Reinforcements.Reinforce(BadGuy1, { "htk" }, { RA2.WP(36) }, 0)
	PatrolRoute(htk, { 0, 22, 26, 27, 28, 15, 17, 21, 31, 23, 34, 37, 38, 6 }, 1)
end

-- [Player Captures Airport], [Hack of the Airport], [BG3 Airport Engineers], [BG3 Airport Team KIA],
-- [Stop BG3 Airport Engineers]
SetupAirport = function()
	if not Airport then return end
	BG3Losses = 0
	local watch
	watch = function()
		if Airport.IsDead then return end
		if Airport.Owner == Allies then
			if not AirportTaken then
				AirportTaken = true
				AirportEngineers()
			end
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), watch)
	end
	watch()
end

AirportEngineers = function()
	if BG3Losses >= 6 or Airport.IsDead then return end
	AirportTeams = (AirportTeams or 0) + 1
	local team = Reinforcements.Reinforce(BadGuy3, { "engineer", "engineer" }, { RA2.WP(30) }, 0)
	local sent = false
	Utils.Do(team, function(e)
		Trigger.OnKilled(e, function()
			BG3Losses = BG3Losses + 1
			if not sent then
				sent = true
				AirportEngineers()
			end
		end)
		local go
		go = function()
			if e.IsDead or Airport.IsDead then return end
			if Airport.Owner ~= Allies then
				e.Stop()
				return
			end
			if e.IsIdle then
				local ok = pcall(function() e.Capture(Airport) end)
				if not ok then e.Move(Airport.Location, 2) end
			end
			Trigger.AfterDelay(DateTime.Seconds(2), go)
		end
		go()
	end)
end

-- [Player sees Pyramid 1/2], [1/2 Captured (Player/Hack)], [Pyramid 1/2 Destroyed], [Change Pyramid 1/2],
-- [1 Seal], [2 Seals], [1 Seal 2], [2 Seals 2], [Player Owns Prism Pyramid]
SetupPyramids = function()
	Pyramids = RA2.Alive({ Pyramid1, Pyramid2 })
	-- "Discovered by player" needs RV's AnnounceOnSeen, which buildings lack: watch for player units nearby.
	RA2.Every(1, function()
		Utils.Do(Pyramids, function(p)
			if PyramidSeen or p.IsDead then return end
			local near = RA2.ActorsNear(p.Location, DiscoverRange, function(a) return a.Owner == Allies and a.HasProperty("Move") end)
			if #near > 0 then
				PyramidSeen = true
				RA2.Speech("Mis_A9_SealNoTemple")
			end
		end)
	end, function() return PyramidSeen end)

	-- SEALs (and an Engineer) dropped for each pyramid taken out, by difficulty.
	local drops = {
		{ Pyramid = Pyramid1, Waypoint = 42, Units = { easy = { "ghost", "ghost", "engineer" }, normal = { "ghost" } } },
		{ Pyramid = Pyramid2, Waypoint = 6, Units = { easy = { "ghost", "ghost", "engineer" }, normal = { "ghost", "engineer" } } }
	}
	PyramidsDone = 0
	Utils.Do(drops, function(d)
		if not d.Pyramid then return end
		local done = false
		local finish = function()
			if done then return end
			done = true
			PyramidsDone = PyramidsDone + 1
			local units = d.Units[Difficulty]
			if units then
				Trigger.AfterDelay(DateTime.Seconds(2), function()
					RA2.Speech("EVA_ReinforcementsHaveArrived")
					SEALDrops = (SEALDrops or 0) + 1
					-- "Reinforcement (team) [at waypoint]": the team appears at the waypoint.
					Reinforcements.Reinforce(Allies, units, { RA2.WP(d.Waypoint) }, 0)
				end)
			end
		end
		Trigger.OnKilled(d.Pyramid, finish)
		local watch
		watch = function()
			if done or d.Pyramid.IsDead then return end
			if d.Pyramid.Owner == Allies then
				finish()
				return
			end
			Trigger.AfterDelay(DateTime.Seconds(1), watch)
		end
		watch()
	end)

	RA2.OnOwned({ "mayan" }, function()
		Utils.Do({ 30, 2, 41, 4, 5, 33, 42, 43, 44, 45 }, function(n) RA2.Reveal(n) end)
	end)
end

-- Target classes for the counter-attack teams.
PlayerTargets = function(type)
	return Utils.Where(Allies.GetActorsByType(type), function(a) return not a.IsDead and a.IsInWorld end)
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

-- Attack the player's nearest building of `type` ("46: attack enemy structure"), then hunt.
AttackStructure = function(units, type)
	Utils.Do(RA2.Alive(units), function(u)
		local target = Nearest(PlayerTargets(type), u.Location)
		u.Stop()
		if target then u.Attack(target, true, true) end
		IdleHunt(u)
	end)
	return units
end

-- [BG1 Attk Response 1/2], [Attacked Radar], [Captured Barracks/War Factory/Con Yard/...], [Destroyed Barracks],
-- [Destroyed War Factory], [All To Hunt], [AITriggerTypes]
SetupBase = function()
	Response2Armed = true
	local onAttacked = function(actors, fn)
		Utils.Do(actors, function(a)
			if not a.HasProperty("Health") then return end
			Trigger.OnDamaged(a, function(self, attacker)
				if attacker and not attacker.IsDead and (attacker.Owner == Allies) then fn() end
			end)
		end)
	end

	onAttacked(RA2.Tagged("BG1 Attk Response 1"), function()
		if Response1Done or ResponseDone then return end
		Response1Done = true
		ResponseDone = true
		Response2Armed = false
		ResponseTeams(29, {
			{ { "htnk", "htnk", "htnk", "htnk" }, { 1, 21, 31, 32 } },
			{ { "htk", "htk", "htk" }, { 1, 32, 21, 31 } },
			{ { "shk", "shk", "e2", "e2", "e2", "e2" }, { 1, 32, 22, 21, 31, 1 } },
			{ { "shk", "shk", "e2", "e2", "e2", "e2" }, { 21, 31, 21, 32, 21, 1 }, true },
			{ { "shk", "shk", "e2", "e2", "e2", "e2" }, { 21, 22, 32, 1, 31 } },
			{ { "shk", "shk", "e2", "e2", "e2", "e2" }, { 31, 32, 1 } },
			{ { "shk", "shk", "e2", "e2", "e2", "e2" }, { 21 } }
		})
		DogResponse()
	end)

	local response2 = function()
		if not Response2Armed or Response2Done then return end
		Response2Done = true
		ResponseDone = true
		DogResponse()
		ResponseTeams(35, {
			{ { "htnk", "htnk", "htnk", "htnk" }, { 3, 23, 31, 23, 34, 23 } },
			{ { "htk", "htk", "htk" }, { 23, 34, 3, 31, 23 } },
			{ { "shk", "shk", "e2", "e2", "e2", "e2" }, { 31, 23, 3, 34, 23 }, true },
			{ { "shk", "shk", "e2", "e2", "e2", "e2" }, { 23, 3, 33, 23, 34, 23, 31 } },
			{ { "shk", "shk", "e2", "e2", "e2", "e2" }, { 3, 23, 31, 21, 1, 2, 3 } },
			{ { "shk", "shk", "e2", "e2", "e2", "e2" }, { 34, 23, 3 } },
			{ { "shk", "shk", "e2", "e2", "e2", "e2" }, { 2, 33, 6, 3 } }
		})
	end
	onAttacked(RA2.Tagged("BG1 Attk Response 2"), response2)
	-- [Attacked Radar] re-arms Response 2.
	if SovietRadar then
		onAttacked({ SovietRadar }, function()
			if not Response2Done then Response2Armed = true end
		end)
	end

	-- Captures (the Engineers' captures in the original are handed to the player by the "Change ..." triggers).
	local onCaptured = function(building, fn)
		if not building then return end
		local check
		check = function()
			if building.IsDead then return end
			if building.Owner == Allies then
				fn()
				return
			end
			Trigger.AfterDelay(DateTime.Seconds(1), check)
		end
		check()
	end
	onCaptured(Barracks, function()
		BarracksCaptured = true
	end)
	onCaptured(WarFactory, function()
		WarFactoryLost = true
		AttackStructure(Recruit(BadGuy1, { "htnk", "e2", "e2", "e2", "shk", "shk" }, 29), "naweap")
	end)
	onCaptured(ConYard, function()
		AttackStructure(Recruit(BadGuy1, { "htnk", "htnk", "e2", "e2", "e2", "e2" }, 29), "nacnst")
	end)

	if Barracks then Trigger.OnKilled(Barracks, function() BarracksDestroyed = true AllToHunt() end) end
	if WarFactory then Trigger.OnKilled(WarFactory, function() WarFactoryLost = true WarFactoryDestroyed = true AllToHunt() end) end
end

-- [BG1 Attk Response D]: five dogs patrol from AH.
DogResponse = function()
	if DogsSent then return end
	DogsSent = true
	PatrolRoute(Recruit(BadGuy1, { "dog", "dog", "dog", "dog", "dog" }, 33), { 1, 33, 3, 33, 0, 33, 6, 33 }, 1)
end

ResponseTeams = function(wp, teams)
	ResponseUnits = ResponseUnits or { }
	Utils.Do(teams, function(t)
		local units = Recruit(BadGuy1, t[1], wp)
		Utils.Do(units, function(u) ResponseUnits[#ResponseUnits + 1] = u end)
		if t[3] then PatrolRoute(units, t[2], 3) else PatrolThenHunt(units, t[2]) end
	end)
end

AllToHunt = function()
	if not BarracksDestroyed or not WarFactoryDestroyed or Hunting then return end
	Hunting = true
	Utils.Do({ BadGuy1, BadGuy2, BadGuy3 }, HuntAll)
end

HuntAll = function(p)
	Utils.Do(p.GetActors(), function(a)
		if not a.IsDead and a.IsInWorld and a.HasProperty("Hunt") and a.Type ~= "harv" then
			a.Stop()
			a.Hunt()
			IdleHunt(a)
		end
	end)
end

-- [Balabos KIA], [BG1 KIA], [_Win], [_Win Text]
IsBaseBuilding = function(a)
	if a.IsDead or not a.HasProperty("Health") or a.HasProperty("Move") then return false end
	return string.sub(a.Type, 1, 2) == "na" or a.Type == "tesla"
end

SetupVictory = function()
	local check
	check = function()
		-- The camex ruins are Insignificant in RA2: only the two pyramids count.
		if not PyramidsGone and #Utils.Where(Balabos.GetActorsByType("mayan"), function(a) return not a.IsDead end) == 0 then
			PyramidsGone = true
			RA2.Message("MISSION:All09c")
			-- The base objective is still open, so this doesn't end the mission.
			if not BaseGone then
				AddObjectives()
				Allies.MarkCompletedObjective(PyramidObjective)
			end
		end
		if not BaseGone and #Utils.Where(BadGuy1.GetActors(), IsBaseBuilding) == 0 then
			BaseGone = true
			RA2.Message("MISSION:All09d")
			HuntAll(BadGuy1)
		end
		if PyramidsGone and BaseGone and not MissionFailed then
			MissionWon = true
			Trigger.AfterDelay(DateTime.Seconds(5), function()
				AddObjectives()
				Allies.MarkCompletedObjective(PyramidObjective)
				Allies.MarkCompletedObjective(BaseObjective)
			end)
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), check)
	end
	Trigger.AfterDelay(DateTime.Seconds(2), check)
end

-- [_Loss] (enabled once the SEALs are down)
SetupFailure = function()
	local check
	check = function()
		if MissionWon then return end
		if Landed then
			local alive = Utils.Where(Allies.GetActors(), function(a)
				return a.HasProperty("Health") and not a.IsDead and a.Type ~= "pdplane.reinforcements"
			end)
			if #alive == 0 then
				MissionFailed = true
				AddObjectives()
				-- Objective 1 may already be done; objective 2 is open until the mission is won.
				Allies.MarkFailedObjective(BaseObjective)
				return
			end
		end
		Trigger.AfterDelay(DateTime.Seconds(2), check)
	end
	check()
end
