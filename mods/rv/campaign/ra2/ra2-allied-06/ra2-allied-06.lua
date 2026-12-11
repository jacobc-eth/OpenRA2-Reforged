--[[
   Copyright (c) The OpenRA Developers and Contributors
   This file is part of OpenRA, which is free software. It is made
   available to you under the terms of the GNU General Public License
   as published by the Free Software Foundation, either version 3 of
   the License, or (at your option) any later version. For more
   information, see COPYING.
]]

-- Red Alert 2, Allied mission 6: "Operation: Liberty" (Washington D.C.).
-- A Lua re-implementation of the original map triggers (ALL06U.MAP). Map, briefing, text and speech are
-- converted from the player's own game files at startup; see ra2-campaign.lua and campaign/ra2/missions.yaml.
--
-- Flow (original trigger names in brackets):
--  1. Three Landing Craft bring an MCV, Engineers and twenty GIs up the Potomac to the Pentagon
--     [Player Start Forces Go, Player Starting Forces1-3, Reveal Reinforce Path, Reinforcements Ready].
--     Objective 1: reinforce and take command of the Allied forces near the Pentagon [Recenter Camera to AF,
--     Prism Fodder5 Go, Bring Camera Back]. Einstein's Prism Towers show what they can do against Soviet
--     probes [Prism Fodder5, Prism Fodder Demo1/2 (E / M & H), Einstein Movie Play].
--  2. Reaching the Pentagon hands it over [Player Takes Command]; Objective 2: eliminate all Soviet forces in
--     Washington [Objective 2 Statement]. 45 s later the Soviets attack and the southern base (BadGuy2)
--     starts its AI; on Normal/Hard that also happens after 10 minutes anyway [Prism Fodder 2 Go (E / M&H),
--     Prism Fodder 1 Go (M&H)].
--  3. A flank attack hits at 1:30 [Player Has Arrived, Flank Attack Go]. The northern base (BadGuy1) wakes up
--     when the player finds its outskirts, or after 30/15/10 minutes [BG1 Production Start (Sees BG1 /
--     t=30m/15m/10m)]: AI teams by difficulty ([AITriggerTypes]), a big recruited attack (BG1 Easy/Medium/Hard)
--     and street patrols [Street Patrols Start]. Its first terror-drone team brings a radar clip and a drone
--     raid [Terror Drone Movie Play, Loose the Terror Drones, Drones Away, Service Depot Hint].
--  4. With BadGuy1's factories gone the four city buildings at BO/BN/BQ/BP are emptied of whoever holds them
--     [Eviction Notice, Empty Building at BN/BO/BP/BQ]. Bases without factories sell off and hunt
--     [BG1/BG2 Firesale], so do bases without buildings [All BG1/BG2 Bldgs KIA]; while their Construction Yard
--     stands both bases rebuild lost base nodes ([BadGuy1/2 House] PercentBuilt=100). Soviet patrols scare the
--     civilians near the Washington Monument [Civilian Panic-ers, Stop the Panic].
--  5. Repairing the damaged monuments uncovers crates [Lincoln/Washington/Jefferson/White House Fixed Up];
--     a Stalin-headed Lincoln [That's not Lincoln]; ambient sounds [Play Water/Park/Pond Sounds].
--  6. With both Soviet houses destroyed the mission is won [_Win Occurs, _Win Game Over].
--  Losing the Pentagon and all its defences before taking command [_Loss (Pentagon)] or everything after the
--  first 30 s [Player Has Arrived, _Loss (Player Only)] fails the mission [_Loss Game Over].
--
-- Not ported, because they never fire in the original:
--  - [BG1 Garrisoners 1-4], [BP/BO/BN/BQ Still Kickin?]: the garrison chain starts with Garrisoners 1, which
--    needs "BP Still Alive" clear, but [BP Still Kickin?] sets it at once: it checks for a CAMOV02
--    ([BuildingTypes] 294) and there is none on the map (BQ's CACITY02 neither). So no squad ever comes.
--  - [Bridge Destroyed (N/NE1/SE2)], [N/NE1/SE2 Bridge Fixers Go], [NE1/SE2 Fixers Made It?],
--    [Cancel All Bridge Teams]: all disabled and nothing enables them (the bridges can't be destroyed anyway).
--  - [Rubble States]: its tag is attached to nothing.
--  - [Did Abe/George/Jeff Survive], [Smithsonian Castle]: wreck the monuments by the global flags Allied 03
--    set; there are no cross-mission flags, so the monuments stand.
--  - [BG2 Declare War] and the "Make ally/enemy" actions: the converted houses already have these alliances.
--  Skipped cosmetic actions: Lock/Unlock input, camera pans (the camera jumps), Make side cheer.

-- Seconds for the timed triggers.
Schedule = {
	FodderFallback = 15, CameraBack = 5, Einstein = 15, FodderDemo1 = 30, FodderDemo2 = 30,
	PlayerArrived = 30, FlankAttack = 60, Objective2 = 30, Fodder2 = 45, Fodder1Fallback = 600,
	BG1Start = { easy = 1800, normal = 900, hard = 600 },
	TerrorDrones = 16, DronesAway = 24, ServiceDepotHint = 300, PanicEnd = 120, Win = 5, Loss = 5
}

-- The Soviet AI ([General] TeamDelays=1500,1250,1000 frames): seconds between new teams, attack teams in the
-- field at once. RA2 runs 15 frames per second.
TeamInterval = { easy = 100, normal = 83, hard = 67 }
MaxAttackTeams = { easy = 1, normal = 2, hard = 3 }

-- Original labels used by this mission (the importer exports exactly the quoted names it finds):
-- "Mission:All06a1" "MISSION:All06a2" "MISSION:All06b1" "MISSION:All06b2" "MISSION:All06c1" "MISSION:All06c2"
-- "Mission:All06d1" "Mission:All06d2" "Mission:All09d" "MISSION:ALL01q" "MISSION:Sov11g"
-- "EVA_EstablishBattlefieldControl" "EVA_BattlefieldControlOnline" "EVA_ReinforcementsHaveArrived"
-- "EVA_NewObjectiveReceived" "EVA_ReinforcementsReady" "EVA_PrimaryObjectiveAchieved" "Mis_A6_EvaTerrorAttacks"
-- "Mis_A6_EvaNotLincoln" "_Amb_OceanLight" "_Amb_OceanHeavy" "_Amb_BirdsPark" "CivAllFear"

-- Not counted by "Destroyed All" (RA2 Insignificant=yes).
InsignificantTypes = { carufgl = true, cagard01 = true, gagate_a = true }
InfantryTypes = { e1 = true, engineer = true, jumpjet = true, spy = true, dog = true, ghost = true, tany = true,
	snipe = true, cleg = true, ggi = true, gren = true }
AircraftTypes = { orca = true, shad = true, beag = true }

WorldLoaded = function()
	Allies = Player.GetPlayer("Player")
	BadGuy1 = Player.GetPlayer("BadGuy1")
	BadGuy2 = Player.GetPlayer("BadGuy2")
	Civilians = Player.GetPlayer("Civilian1")
	Neutral = Player.GetPlayer("Neutral")
	Soviets = { BadGuy1, BadGuy2 }

	RA2.InitPlayer(Allies)
	Difficulty = Difficulty or "normal"
	Busy = { }

	RA2.FocusCamera(RA2.WPos(31))
	SetupLanding()
	SetupCommand()
	SetupGarrisonSync()
	SetupBadGuy1()
	SetupEviction()
	SetupBases()
	SetupMonuments()
	SetupHints()
	SetupAmbience()
	SetupEndgame()
end

-- Helpers ----------------------------------------------------------------------------------------------------

-- Lua hands out a new wrapper per call for the same actor: key tables by tostring (includes the actor id).
Key = function(a) return tostring(a) end

Distance = function(a, cell)
	return math.abs(a.Location.X - cell.X) + math.abs(a.Location.Y - cell.Y)
end

Nearest = function(actors, cell)
	local best, bestDistance
	Utils.Do(actors, function(a)
		if a.IsDead or not a.IsInWorld then return end
		local d = Distance(a, cell)
		if not best or d < bestDistance then best, bestDistance = a, d end
	end)
	return best
end

ObjectiveText = function(a, b)
	return RA2.Text(a) .. " " .. RA2.Text(b)
end

-- Target classes of the original team scripts ("Attack ..." quarry types) among the player's actors.
Quarry = {
	Any = function(a) return true end,
	Building = function(a) return a.HasProperty("StartBuildingRepairs") end,
	Infantry = function(a) return InfantryTypes[a.Type] == true end,
	Vehicle = function(a) return a.HasProperty("Move") and not InfantryTypes[a.Type] and not AircraftTypes[a.Type] end,
	Harvester = function(a) return a.Type == "cmin" or a.Type == "harv" end,
	Factory = function(a) return Utils.Any({ "gapile", "gaweap", "gaairc", "gayard", "gacnst", "nahand", "naweap", "nacnst" }, function(t) return t == a.Type end) end,
	Defense = function(a) return Utils.Any({ "gapill", "nasam", "atesla", "gagap", "gawall", "nalasr", "tesla", "naflak" }, function(t) return t == a.Type end) end,
	Power = function(a) return a.Type == "gapowr" or a.Type == "napowr" end,
	-- Civilian buildings the player garrisons become the player's.
	Garrisoned = function(a) return string.sub(a.Type, 1, 2) == "ca" and a.HasProperty("GarrisonerCount") end,
	Type = function(t) return function(a) return a.Type == t end end,
	-- A Pentagon wing ("Attack enemy structure" CAWA2A/B): the city's while nobody garrisons it.
	Wing = function(t) return { Wing = t } end
}

PlayerTargets = function(filter)
	return Utils.Where(Allies.GetActors(), function(a)
		return not a.IsDead and a.IsInWorld and a.HasProperty("Health") and filter(a)
	end)
end

PlayerOwns = function(type, count)
	return #PlayerTargets(Quarry.Type(type)) >= (count or 1)
end

QuarryTargets = function(q)
	if type(q) == "table" then
		local isWing = function(a) return a.Type == q.Wing end
		local targets = PlayerTargets(isWing)
		if #targets > 0 then return targets end
		return Utils.Where(Civilians.GetActors(), function(a) return not a.IsDead and isWing(a) end)
	end
	return PlayerTargets(q)
end

-- A team works through its quarry list like the original scripts: attack-move on the closest target of the
-- first class that exists, then the next, and finally hunt. `via` are waypoints to pass first.
TeamAttack = function(units, quarries, via)
	local alive = RA2.Alive(units)
	if #alive == 0 then return end
	Utils.Do(alive, function(u)
		Busy[Key(u)] = true
		Utils.Do(via or { }, function(n) u.AttackMove(RA2.WP(n), 3) end)
	end)
	local lastSeen = { }
	local step
	step = function()
		if MissionWon then return end
		local living = RA2.Alive(units)
		alive = Utils.Where(living, function(u) return u.IsInWorld end)
		if #alive == 0 then
			-- Reinforcements join the world one after another: wait for them.
			if #living > 0 then Trigger.AfterDelay(DateTime.Seconds(1), step) end
			return
		end
		local target
		for _, q in ipairs(quarries) do
			target = Nearest(QuarryTargets(q), alive[1].Location)
			if target then break end
		end
		if not target then
			Utils.Do(alive, IdleHunt)
			return
		end
		if Utils.Any(alive, function(u) return Distance(u, target.Location) <= 8 end) then Spot(alive[1].Owner, target.Location) end
		Utils.Do(alive, function(u)
			if not u.IsIdle then return end
			local dx, dy = u.Location.X - target.Location.X, u.Location.Y - target.Location.Y
			local k = Key(u)
			if math.abs(dx) + math.abs(dy) <= 6 and u.HasProperty("Attack") then
				u.Attack(target, true, true)
			elseif lastSeen[k] and lastSeen[k].X == u.Location.X and lastSeen[k].Y == u.Location.Y and u.HasProperty("Hunt") then
				-- No path to that spot (crowded or walled in): let the unit find its own way.
				u.Hunt()
			else
				-- Head for a cell short of the target: a cell inside a building can't be pathed to.
				local clamp = function(v) return math.max(-3, math.min(3, v)) end
				u.AttackMove(CPos.New(target.Location.X + clamp(dx), target.Location.Y + clamp(dy)), 2)
			end
			lastSeen[k] = u.Location
		end)
		Trigger.AfterDelay(DateTime.Seconds(4), step)
	end
	step()
end

-- A short look at a cell for a computer player (they can't attack what they can't see).
Spot = function(owner, cell)
	if owner == Allies then return end
	local camera = Actor.Create("camera.6c0", true, { Owner = owner, Location = cell })
	Trigger.AfterDelay(DateTime.Seconds(5), function() camera.Destroy() end)
end

-- Engineer teams capture their target building (Lua can't issue the capture order, so it changes hands when
-- an Engineer reaches it).
TeamCapture = function(units, quarries)
	local engineers = Utils.Where(units, function(u) return u.Type == "engineer" end)
	local escort = Utils.Where(units, function(u) return u.Type ~= "engineer" end)
	if #escort > 0 then TeamAttack(escort, quarries) end
	Utils.Do(engineers, function(e)
		Busy[Key(e)] = true
		local target
		local step
		step = function()
			if e.IsDead or MissionWon then return end
			if not target or target.IsDead or target.Owner ~= Allies then
				target = nil
				for _, q in ipairs(quarries) do
					target = Nearest(PlayerTargets(function(a) return Quarry.Building(a) and q(a) end), e.Location)
					if target then break end
				end
				if not target then
					IdleHunt(e)
					return
				end
				e.Stop()
				e.Move(target.Location, 1)
			end
			if Distance(e, target.Location) <= 3 then
				target.Owner = e.Owner
				EngineerCaptures = (EngineerCaptures or 0) + 1
				e.Destroy()
				return
			end
			if e.IsIdle then e.Move(target.Location, 1) end
			Trigger.AfterDelay(DateTime.Seconds(1), step)
		end
		step()
	end)
end

TeamGuard = function(units, cell)
	Utils.Do(RA2.Alive(units), function(u)
		Busy[Key(u)] = true
		u.AttackMove(cell, 3)
	end)
end

-- "Discovered by player": fn() once any of the player's units or buildings comes within sight (`range`
-- cells, default 7) of one of the actors, even if it dies right away. (Trigger.OnDiscovered needs
-- AnnounceOnSeen, which these lack.)
OnSeen = function(actors, fn, range)
	range = range or 7
	local done = false
	local ids = { }
	local fire = function(a)
		if done or a.Owner ~= Allies or not a.HasProperty("Health") then return end
		done = true
		Utils.Do(ids, function(id) Trigger.RemoveProximityTrigger(id) end)
		fn()
	end
	Utils.Do(actors, function(target)
		if target.IsDead then return end
		ids[#ids + 1] = Trigger.OnEnteredProximityTrigger(target.CenterPosition, WDist.FromCells(range), fire)
	end)
end

-- "Reinforcement (team)": a new team appears at its origin waypoint.
SpawnTeam = function(owner, types, wp)
	local units = Reinforcements.Reinforce(owner, types, { RA2.WP(wp) }, 5)
	Utils.Do(units, function(u) Busy[Key(u)] = true end)
	return units
end

-- "Create Team": the house's idle units of the team's types join it (closest to `cell` first). Returns the
-- team and the types nobody was available for.
Recruit = function(owner, types, cell)
	local team, missing = { }, { }
	Utils.Do(types, function(t)
		local candidates = Utils.Where(owner.GetActorsByType(t), function(a)
			return not a.IsDead and a.IsInWorld and not Busy[Key(a)]
		end)
		local pick = Nearest(candidates, cell)
		if pick then
			Busy[Key(pick)] = true
			team[#team + 1] = pick
		else
			missing[#missing + 1] = t
		end
	end)
	return team, missing
end

-- Scripted production at the house's own Barracks / War Factory (ignores the tech tree, like RA2's AI teams).
VehicleTypes = { htnk = true, htk = true, v3 = true, dron = true, harv = true }
FactoryFor = function(t) return VehicleTypes[t] and "naweap" or "nahand" end

BuildUnits = function(owner, types, done)
	if #types == 0 then
		done({ })
		return
	end
	RA2.BuildTeam(owner, types, FactoryFor, function(units)
		Utils.Do(units, function(u) Busy[Key(u)] = true end)
		done(units)
	end)
end

-- 1. The landing -----------------------------------------------------------------------------------------

-- [Player Start Forces Go], [Reveal Reinforce Path], [Reinforcements Ready]
SetupLanding = function()
	Utils.Do({ 7, 8, 9, 10, 11, 1, 12, 13, 33, 42, 39, 36, 63 }, function(n) RA2.Reveal(n) end)
	RA2.Ping(42, HSLColor.Green)
	RA2.Speech("EVA_EstablishBattlefieldControl")

	-- Player Starting Forces1-3: origin F/E/G, routes and orders from their scripts.
	Craft = {
		{ From = 5, Path = { 42, 45, 48, 16, 76 }, Cargo = { "amcv", "engineer", "engineer", "engineer" } },
		{ From = 4, Path = { 44, 47, 98, 75 }, Cargo = { "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1" } },
		{ From = 6, Path = { 46, 49, 17, 77 }, Cargo = { "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1" } }
	}
	Utils.Do(Craft, function(f)
		local path = { RA2.WP(f.From) }
		Utils.Do(f.Path, function(n) path[#path + 1] = RA2.WP(n) end)
		-- Without an action the craft unloads at the end of its path and stays.
		local result = Reinforcements.ReinforceWithTransport(Allies, "lcrf", f.Cargo, path)
		f.Transport = result[1]
		f.Passengers = result[2]
	end)

	-- Forces1 sets "Fodder5 Go" passing wp42 ([Recenter Camera to AF] sets it at 0:15 anyway).
	local watch42
	watch42 = function()
		if FodderFiveGone then return end
		local t = Craft[1].Transport
		if t.IsDead or Distance(t, RA2.WP(42)) <= 2 then
			PrismFodderFiveGo()
			return
		end
		Trigger.AfterDelay(5, watch42)
	end
	watch42()
	Trigger.AfterDelay(DateTime.Seconds(Schedule.FodderFallback), PrismFodderFiveGo)

	Utils.Do(Craft, function(f)
		local check
		check = function()
			if f.Transport.IsDead then return end
			if f.Transport.PassengerCount == 0 then
				f.Unloaded = true
				LandingsDone = (LandingsDone or 0) + 1
				Trigger.AfterDelay(DateTime.Seconds(2), function() Disembark(f) end)
				return
			end
			Trigger.AfterDelay(DateTime.Seconds(1), check)
		end
		Trigger.AfterDelay(DateTime.Seconds(5), check)
	end)
end

-- After unloading: Forces1 scatter and report ready, Forces2 guard wp9, Forces3 the nearest power plant.
Disembark = function(f)
	local units = RA2.Alive(f.Passengers)
	if f.From == 5 then
		ReinforcementsReady = true
		RA2.Speech("EVA_ReinforcementsReady")
		Utils.Do(units, function(u) if u.HasProperty("Scatter") then u.Scatter() end end)
	elseif f.From == 4 then
		Utils.Do(units, function(u) u.AttackMove(RA2.WP(9), 2) end)
	else
		local power = Nearest(Allies.GetActorsByType("gapowr"), RA2.WP(77))
		local cell = power and power.Location or RA2.WP(31)
		Utils.Do(units, function(u) u.AttackMove(cell, 3) end)
	end
end

-- Prism Fodder1-5 scripts: they head for the Prism Towers (Fodder2/4 for the Pentagon's wings).
FodderTargets = {
	{ Quarry.Type("atesla"), Quarry.Defense, Quarry.Vehicle, Quarry.Any },
	{ Quarry.Wing("cawa2a"), Quarry.Garrisoned, Quarry.Any },
	{ Quarry.Type("atesla"), Quarry.Defense, Quarry.Any },
	{ Quarry.Wing("cawa2b"), Quarry.Garrisoned, Quarry.Infantry, Quarry.Any },
	{ Quarry.Type("atesla"), Quarry.Defense, Quarry.Vehicle, Quarry.Infantry, Quarry.Power, Quarry.Any }
}
FodderTeams = {
	{ Owner = "BadGuy1", Units = { "htnk", "htnk", "htnk" }, From = 0, Via = { 1 } },
	{ Owner = "BadGuy1", Units = { "e2", "e2", "e2", "e2", "e2" }, From = 0 },
	{ Owner = "BadGuy1", Units = { "htnk", "htnk", "htnk" }, From = 3, Via = { 0, 2 } },
	{ Owner = "BadGuy1", Units = { "e2", "e2", "e2", "e2", "e2" }, From = 3 },
	{ Owner = "BadGuy2", Units = { "htnk", "htnk", "htnk", "e2", "e2", "e2", "e2", "e2", "dog", "dog" }, From = 50 }
}

SpawnFodder = function(i)
	local t = FodderTeams[i]
	local units = SpawnTeam(Player.GetPlayer(t.Owner), t.Units, t.From)
	FodderSent = (FodderSent or 0) + 1
	FodderUnits = FodderUnits or { }
	Utils.Do(units, function(u) FodderUnits[#FodderUnits + 1] = u end)
	TeamAttack(units, FodderTargets[i], t.Via)
	return units
end

-- [Prism Fodder5 Go] -> [Einstein Movie Play], [Bring Camera Back], [Prism Fodder Demo1/2 (E / M & H)]
PrismFodderFiveGo = function()
	if FodderFiveGone then return end
	FodderFiveGone = true
	SpawnFodder(5)
	Camera.Position = RA2.WPos(42)
	AnnounceObjective1()
	RA2.Speech("EVA_ReinforcementsHaveArrived")

	Trigger.AfterDelay(DateTime.Seconds(Schedule.CameraBack), function()
		Camera.Position = RA2.WPos(31)
		RA2.Message("MISSION:ALL01q")
		RA2.Speech("EVA_BattlefieldControlOnline")
	end)
	Trigger.AfterDelay(DateTime.Seconds(Schedule.Einstein), function() RA2.RadarMovie("a06_p02e.bik") end)

	Trigger.AfterDelay(DateTime.Seconds(Schedule.FodderDemo1), function()
		SpawnFodder(1)
		if Difficulty ~= "easy" then SpawnFodder(3) end
		SpawnFodder(4)
		Trigger.AfterDelay(DateTime.Seconds(Schedule.FodderDemo2), function()
			SpawnFodder(5)
			if Difficulty ~= "easy" then SpawnFodder(1) end
		end)
	end)
end

AnnounceObjective1 = function()
	if CommandObjective then return end
	CommandObjective = Allies.AddPrimaryObjective(ObjectiveText("Mission:All06a1", "MISSION:All06a2"))
	RA2.Message("Mission:All06a1")
	RA2.Message("MISSION:All06a2")
end

-- [Player Takes Command], [Prism Fodder 1 Go (M&H)], [_Loss (Pentagon)]
SetupCommand = function()
	RA2.OnCellTag("Player Takes Command", TakeCommand)

	-- The southern base moves out after 10 minutes on Normal/Hard regardless.
	if Difficulty ~= "easy" then
		Trigger.AfterDelay(DateTime.Seconds(Schedule.Fodder1Fallback), function() PrismFodderGo(false) end)
	end

	-- The Pentagon's wings and all its defences destroyed before the player takes command.
	Pentagon = RA2.Tagged("_Loss (Pentagon)")
	Trigger.OnAllKilled(Pentagon, function()
		if CommandTaken then return end
		Camera.Position = RA2.WPos(31)
		PentagonLost = true
		Lose()
	end)
end

TakeCommand = function()
	if CommandTaken or MissionLost then return end
	CommandTaken = true
	AnnounceObjective1()
	RA2.Message("Mission:All06d1")
	RA2.Message("Mission:All06d2")
	RA2.Ping(31, HSLColor.Green)
	-- Objective 2 is added before Objective 1 is marked, or the mission would be won right here.
	SovietObjective = Allies.AddPrimaryObjective(ObjectiveText("MISSION:All06b1", "MISSION:All06b2"))
	Allies.MarkCompletedObjective(CommandObjective)

	-- [Objective 2 Statement]
	Trigger.AfterDelay(DateTime.Seconds(Schedule.Objective2), function()
		if MissionWon then return end
		RA2.Message("MISSION:All06b1")
		RA2.Message("MISSION:All06b2")
		RA2.Speech("EVA_NewObjectiveReceived")
	end)

	-- [Prism Fodder 2 Go (E)] / [Prism Fodder 2 Go (M&H)]
	Trigger.AfterDelay(DateTime.Seconds(Schedule.Fodder2), function() PrismFodderGo(true) end)
end

-- Fodder1-3 (Easy, after taking command: only Fodder3), then "Production Begins" / "AI triggers begin" for
-- the southern base.
PrismFodderGo = function(command)
	if MissionWon then return end
	if command and Difficulty == "easy" then
		SpawnFodder(3)
	else
		SpawnFodder(1)
		SpawnFodder(2)
		SpawnFodder(3)
	end
	StartAI(BadGuy2)
end

-- 2. The Soviet houses ---------------------------------------------------------------------------------------

-- [Player Has Arrived] -> [Flank Attack Go]; [BG1 Production Start (...)] -> [Street Patrols Start]
SetupBadGuy1 = function()
	Trigger.AfterDelay(DateTime.Seconds(Schedule.PlayerArrived), function()
		Trigger.AfterDelay(DateTime.Seconds(Schedule.FlankAttack), function()
			-- Create Team "Flank Attack": the Rhinos and Conscripts at wp O.
			FlankAttack = Recruit(BadGuy1, { "htnk", "htnk", "htnk", "e2", "e2", "e2", "e2", "e2" }, RA2.WP(14))
			TeamAttack(FlankAttack, { Quarry.Type("gapowr"), Quarry.Power, Quarry.Any }, { 15, 9 })
		end)
	end)

	-- Seeing the outskirts of the northern base (any of the tagged buildings) wakes it up.
	local outskirts = Utils.Where(RA2.Tagged("BG1 Production Start (Sees BG1)"), function(a) return a.Owner ~= Allies end)
	OnSeen(outskirts, function() StartBadGuy1("discovered") end)
	Trigger.AfterDelay(DateTime.Seconds(Schedule.BG1Start[Difficulty]), function() StartBadGuy1("timer") end)
end

StartBadGuy1 = function(reason)
	if BadGuy1Started or MissionWon then return end
	BadGuy1Started = reason
	StartAI(BadGuy1)

	-- BG1 Easy / Medium / Hard: a large recruited attack on the player's base.
	local teams = {
		easy = { Units = { "htnk", "htnk", "htnk", "htnk", "e2", "e2", "e2", "e2", "flakt", "flakt" }, Targets = { Quarry.Any } },
		normal = { Units = { "htnk", "htnk", "htnk", "htnk", "htk", "htk", "e2", "e2", "e2", "e2", "e2", "e2", "shk", "shk" },
			Targets = { Quarry.Type("gapile"), Quarry.Factory, Quarry.Power, Quarry.Any } },
		hard = { Units = { "htnk", "htnk", "htnk", "htnk", "v3", "v3", "htk", "htk", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "flakt", "flakt", "shk", "shk" },
			Targets = { Quarry.Type("gaweap"), Quarry.Factory, Quarry.Power, Quarry.Any } }
	}
	-- ([BG1 Production Start (Sees BG1)] creates the Medium team on every difficulty.)
	local spec = reason == "discovered" and teams.normal or teams[Difficulty]
	BG1MainAttack = Recruit(BadGuy1, spec.Units, RA2.WP(19))
	TeamAttack(BG1MainAttack, spec.Targets)

	-- [Street Patrols Start]: Street Patrol 1 (wp V) and 3 (wp CA).
	Trigger.AfterDelay(DateTime.Seconds(1), function()
		local patrols = { { From = 21, Route = { 25, 26, 23, 24, 21 } }, { From = 78, Route = { 27, 28, 79, 78 } } }
		StreetPatrols = { }
		Utils.Do(patrols, function(p)
			local units = SpawnTeam(BadGuy1, { "e2", "e2", "e2", "e2", "dog", "shk" }, p.From)
			local route = { }
			Utils.Do(p.Route, function(n) route[#route + 1] = RA2.WP(n) end)
			Utils.Do(units, function(u)
				u.Patrol(route, true, DateTime.Seconds(8))
				StreetPatrols[#StreetPatrols + 1] = u
			end)
		end)
	end)
end

-- The AI teams [AITriggerTypes]. House "all" = both bases. Diff = enabled on Easy/Normal/Hard; Weight = the
-- starting weight; Cond = the original condition on what the player owns. Def = a base-defence team (area
-- guard at home, one of each kind at a time); Capture = Engineers that capture their target; Terror = the
-- team's script sets "Terror Drones Creat".
SetupTeams = function()
	local Q = Quarry
	local owns = function(t, n) return function() return PlayerOwns(t, n) end end
	local all = { easy = true, normal = true, hard = true }
	local nh = { normal = true, hard = true }
	local h = { hard = true }
	local credits = function() return Allies.Cash + Allies.Resources >= 20000 end

	Teams = {
		-- Base defence
		{ Name = "Def_GI", House = "all", Def = true, Units = { "dog", "dog", "flakt", "flakt", "e2", "e2", "e2", "e2" }, Weight = 50, Diff = all, Cond = owns("e1", 5) },
		{ Name = "Def_IFV", House = "BadGuy1", Def = true, Units = { "dron", "e2", "e2", "e2", "e2", "shk", "shk" }, Weight = 50, Diff = all, Cond = owns("fv", 3) },
		{ Name = "Def_Grizzly", House = "BadGuy1", Def = true, Units = { "dron", "dron", "htnk", "shk", "shk" }, Weight = 50, Diff = all, Cond = owns("mtnk", 5) },
		{ Name = "Def_Engineer", House = "all", Def = true, Units = { "dog", "dog", "dog", "e2", "e2", "e2", "e2", "e2" }, Weight = 50, Diff = all, Cond = owns("engineer", 3) },
		{ Name = "Def_Spy", House = "all", Def = true, Units = { "dog", "dog", "dog", "dog", "e2", "e2", "e2", "e2" }, Weight = 50, Diff = all, Cond = owns("spy", 1) },
		{ Name = "Def_Blackhawk", House = "all", Def = true, Units = { "htk", "flakt", "flakt", "flakt" }, Weight = 40, Diff = all, Cond = owns("shad", 1) },
		{ Name = "Def_Rocketeer", House = "all", Def = true, Units = { "htk", "flakt", "flakt", "flakt" }, Weight = 50, Diff = all, Cond = owns("jumpjet", 3) },
		{ Name = "Def_Intruder", House = "all", Def = true, Units = { "htk", "htk", "htk" }, Weight = 60, Diff = all, Cond = owns("orca", 1) },
		{ Name = "Def_Barracks", House = "all", Def = true, Units = { "dog", "dog", "flakt", "flakt", "e2", "e2", "e2", "e2" }, Weight = 50, Diff = all, Cond = owns("gapile", 1) },
		{ Name = "Def_War Factory", House = "BadGuy1", Def = true, Units = { "dron", "dron", "dron", "htnk", "v3" }, Weight = 50, Diff = all, Cond = owns("gaweap", 1) },
		{ Name = "Def_AF Command", House = "all", Def = true, Units = { "htk", "htk" }, Weight = 50, Diff = all, Cond = owns("gaairc", 1) },
		{ Name = "Def_Hard1", House = "all", Def = true, Units = { "htk", "htk", "htnk", "htnk", "htnk" }, Weight = 50, Diff = nh, Cond = owns("gaweap", 1) },
		{ Name = "Def_Hard2", House = "BadGuy1", Def = true, Units = { "v3", "v3", "dron", "dron", "flakt", "flakt", "shk", "shk" }, Weight = 50, Diff = nh, Cond = owns("gaweap", 1) },
		{ Name = "Def_Hard3", House = "BadGuy1", Def = true, Units = { "dron", "dron", "dron", "dron", "dron", "dron" }, Weight = 50, Diff = h, Cond = owns("garefn", 2) },

		-- Attacks (Rhino1 A-D, Rhino2 A-C, ... are merged: any of their conditions on their difficulties)
		{ Name = "Attk_Rhino1", House = "all", Units = { "htnk", "htnk", "htnk" }, Weight = 50, Diff = all,
			Cond = function() return PlayerOwns("gaweap") or PlayerOwns("mtnk") or PlayerOwns("lcrf") or (Difficulty ~= "easy" and PlayerOwns("cmin", 2)) end,
			Targets = { Q.Vehicle, Q.Type("gapowr"), Q.Power, Q.Defense, Q.Any } },
		{ Name = "Attk_Rhino2", House = "BadGuy1", Units = { "htnk", "htnk", "htnk" }, Weight = 50, Diff = all, Via = { 14, 15 },
			Cond = function() return PlayerOwns("cmin", 2) or PlayerOwns("mtnk") or (Difficulty ~= "easy" and PlayerOwns("gaweap")) end,
			Targets = { Q.Type("atesla"), Q.Defense, Q.Any } },
		{ Name = "Attk_Engineer1", House = "all", Units = { "engineer", "engineer" }, Weight = 50, Diff = all, Capture = true, Cond = owns("garefn", 2),
			Targets = { Q.Type("garefn"), Q.Type("gapile"), Q.Building } },
		{ Name = "Attk_Engineer2", House = "BadGuy1", Units = { "engineer", "engineer" }, Weight = 50, Diff = all, Capture = true, Cond = owns("gaweap", 1), Via = { 14 },
			Targets = { Q.Type("gaweap"), Q.Type("gacnst"), Q.Type("gapile"), Q.Building } },
		{ Name = "Attk_Engineer3", House = "all", Units = { "engineer", "engineer" }, Weight = 50, Diff = nh, Capture = true, Cond = owns("gacnst", 1),
			Targets = { Q.Type("gacnst"), Q.Type("gaweap"), Q.Building } },
		{ Name = "Attk_Infantry1a", House = "all", Units = { "e2", "e2", "e2", "e2", "e2", "dog", "dog" }, Weight = 30, Diff = all, Cond = owns("gapile", 1),
			Targets = { Q.Infantry, Q.Vehicle, Q.Type("gapowr"), Q.Power, Q.Any } },
		{ Name = "Attk_Infantry2", House = "all", Units = { "dog", "e2", "e2", "e2", "e2", "e2", "shk" }, Weight = 40, Diff = all, Cond = owns("gapile", 1),
			Targets = { Q.Infantry, Q.Type("atesla"), Q.Power, Q.Defense, Q.Any } },
		{ Name = "Attk_Infantry3", House = "all", Units = { "e2", "e2", "e2", "dog", "flakt", "flakt" }, Weight = 40, Diff = all, Cond = owns("gapile", 1),
			Targets = { Q.Infantry, Q.Type("gaairc"), Q.Defense, Q.Any } },
		{ Name = "Attk_Infantry1b", House = "all", Units = { "e2", "e2", "e2", "e2", "e2", "dog", "dog" }, Weight = 30, Diff = all, Cond = owns("gapile", 1), Via = { 14 },
			Targets = { Q.Infantry, Q.Vehicle, Q.Type("gapowr"), Q.Power, Q.Any } },
		{ Name = "Attk_Terror1", House = "BadGuy1", Units = { "dron", "dron", "dron" }, Weight = 50, Diff = all, Terror = true,
			Cond = function() return PlayerOwns("mtnk", 4) or PlayerOwns("gaweap", 2) end, Targets = { Q.Vehicle, Q.Harvester, Q.Infantry, Q.Any } },
		{ Name = "Attk_Terror2", House = "BadGuy1", Units = { "dron", "dron", "dron" }, Weight = 50, Diff = all, Terror = true,
			Cond = function() return PlayerOwns("garefn", 2) or PlayerOwns("cmin", 3) end, Targets = { Q.Harvester, Q.Vehicle, Q.Infantry, Q.Any } },
		{ Name = "Attk_Terror3", House = "BadGuy1", Units = { "dron", "dron", "dron" }, Weight = 50, Diff = all, Terror = true,
			Cond = function() return PlayerOwns("mtnk", 4) or PlayerOwns("cmin", 3) end, Targets = { Q.Any } },
		{ Name = "Attk_V3_1", House = "BadGuy1", Units = { "v3", "v3", "dron", "htk", "htk" }, Weight = 50, Diff = nh, Terror = true, Cond = owns("gapowr", 9),
			Targets = { Q.Type("gapowr"), Q.Power, Q.Defense, Q.Type("gaweap"), Q.Type("gacnst"), Q.Building, Q.Any } },
		{ Name = "Attk_V3_2", House = "all", Units = { "e2", "e2", "e2", "e2", "e2", "v3", "v3" }, Weight = 50, Diff = nh, Cond = owns("gaairc", 1),
			Targets = { Q.Type("gaairc"), Q.Type("atesla"), Q.Defense, Q.Power, Q.Building, Q.Any } },
		{ Name = "Attk_V3_3", House = "BadGuy1", Units = { "v3", "v3", "e2", "e2", "e2", "e2", "e2", "flakt", "flakt" }, Weight = 50, Diff = all, Via = { 14 },
			Cond = function() return PlayerOwns("atesla", 9) or PlayerOwns("gacnst", 2) end, Targets = { Q.Type("atesla"), Q.Defense, Q.Type("gacnst"), Q.Building, Q.Any } },
		{ Name = "Attk_Hunter1", House = "BadGuy1", Units = { "shk", "shk", "flakt", "flakt", "dron", "dron" }, Weight = 50, Diff = all, Terror = true, Cond = owns("mtnk", 5),
			Targets = { Q.Any } },
		{ Name = "Attk_Hunter2", House = "BadGuy1", Units = { "shk", "shk", "flakt", "flakt", "dron", "dron" }, Weight = 50, Diff = all, Terror = true, Cond = owns("mtnk", 5), Via = { 14 },
			Targets = { Q.Any } },
		{ Name = "Attk_Infantry Sweepers", House = "BadGuy1", Units = { "e2", "e2", "e2", "e2", "flakt", "flakt", "flakt", "shk", "shk", "shk" }, Weight = 20, Diff = all,
			Cond = function() return PlayerOwns("gapowr") or PlayerOwns("atesla") end, Targets = { Q.Power, Q.Defense, Q.Building, Q.Any } },
		{ Name = "Attk_Armor Sweepers", House = "BadGuy1", Units = { "htk", "htnk", "htnk", "htnk", "v3", "v3" }, Weight = 20, Diff = all,
			Cond = function() return PlayerOwns("gapowr") or PlayerOwns("gapill") or PlayerOwns("nasam") end,
			Targets = { Q.Type("gapowr"), Q.Power, Q.Type("atesla"), Q.Defense, Q.Building, Q.Any } },
		{ Name = "Attk_V3_4", House = "BadGuy1", Units = { "v3", "v3", "flakt", "flakt", "shk", "shk" }, Weight = 50, Diff = nh, Via = { 14, 15, 64 },
			Cond = owns("cawash07", 1), Targets = { Q.Type("cawash07"), Q.Type("cawash03"), Q.Factory, Q.Any } },
		{ Name = "Attk_Engineer4", House = "all", Units = { "engineer", "engineer", "engineer" }, Weight = 50, Diff = all, Capture = true,
			Cond = function() return PlayerOwns("nacnst") or PlayerOwns("nahand") or PlayerOwns("naweap") end,
			Targets = { Q.Type("nacnst"), Q.Type("nahand"), Q.Type("naweap"), Q.Type("narefn"), Q.Factory, Q.Building } },
		{ Name = "Attk_Moneybags 1", House = "all", Units = { "htnk", "htnk", "htnk", "htnk", "htnk", "dron", "dron", "dron", "v3", "v3", "htk", "htk" }, Weight = 60,
			Diff = all, Terror = true, Cond = credits, Targets = { Q.Type("atesla"), Q.Defense, Q.Type("narefn"), Q.Factory, Q.Any } },
		{ Name = "Attk_Moneybags 2", House = "all", Units = { "e2", "e2", "e2", "e2", "e2", "e2", "flakt", "flakt", "flakt", "flakt", "flakt", "flakt", "shk", "shk", "shk", "shk", "dog", "dog", "dron", "dron" },
			Weight = 60, Diff = nh, Terror = true, Cond = credits, Targets = { Q.Infantry, Q.Vehicle, Q.Factory, Q.Any } },
		{ Name = "Attk_V3_5", House = "all", Units = { "v3", "v3", "v3", "v3", "flakt", "flakt", "flakt", "flakt", "shk", "shk", "shk", "shk" }, Weight = 50, Diff = h,
			Cond = owns("atesla", 10), Targets = { Q.Type("atesla"), Q.Defense, Q.Factory, Q.Any } },
		{ Name = "Attk_Garrison", House = "all", Units = { "e2", "e2", "e2", "e2", "e2", "e2" }, Weight = 50, Diff = nh, Cond = owns("e1", 8),
			Targets = { Q.Garrisoned, Q.Infantry, Q.Any } },
		{ Name = "Attk_BG2 Armor 1", House = "BadGuy2", Units = { "htnk", "htnk", "htnk", "e2", "e2", "e2", "e2", "e2", "shk", "shk", "flakt", "flakt" }, Weight = 50, Diff = all,
			Cond = function() return #PlayerTargets(Quarry.Type("gapowr")) <= 6 end, Targets = { Q.Type("atesla"), Q.Defense, Q.Building, Q.Any } },
		{ Name = "Attk_BG2 Armor 2", House = "BadGuy2", Units = { "htk", "htk", "htnk", "htnk", "v3", "v3", "e2", "e2", "e2", "e2", "e2", "shk", "shk" }, Weight = 60, Diff = all,
			Cond = function() return PlayerOwns("jumpjet") or (Difficulty ~= "easy" and (PlayerOwns("gaweap") or PlayerOwns("nasam", 3))) end,
			Targets = { Q.Defense, Q.Power, Q.Factory, Q.Any } }
	}
end

-- One AI per Soviet house ("Production Begins" + "AI triggers begin"): it builds one team at a time at its own
-- Barracks / War Factory and sends it out (attack teams) or keeps it home (defence teams).
StartAI = function(owner)
	AIStarted = AIStarted or { }
	if AIStarted[owner.InternalName] then return end
	AIStarted[owner.InternalName] = true
	if not Teams then SetupTeams() end

	local yard = Nearest(owner.GetActorsByType("nacnst"), RA2.WP(19))
	local home = yard and yard.Location or RA2.WP(owner == BadGuy1 and 19 or 3)
	local guards = { }
	local attacks = { }
	local busy = false
	local lastTeam = -DateTime.Seconds(1000)
	local mine = Utils.Where(Teams, function(t) return t.House == "all" or t.House == owner.InternalName end)

	local tick
	tick = function()
		if MissionWon or MissionLost then return end
		Trigger.AfterDelay(DateTime.Seconds(3), tick)
		if busy then return end
		if #owner.GetActorsByTypes({ "nahand", "naweap" }) == 0 then return end
		if DateTime.GameTime - lastTeam < DateTime.Seconds(TeamInterval[Difficulty]) then return end

		attacks = Utils.Where(attacks, function(t) return #RA2.Alive(t) > 0 end)
		local eligible = Utils.Where(mine, function(t)
			if not t.Diff[Difficulty] then return false end
			if t.Def then
				if #RA2.Alive(guards[t.Name] or { }) > 0 then return false end
			elseif #attacks >= MaxAttackTeams[Difficulty] then
				return false
			end
			return t.Cond()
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
		lastTeam = DateTime.GameTime
		ClearExits(owner)
		BuildUnits(owner, team.Units, function(units)
			busy = false
			if #units == 0 then return end
			AITeamsBuilt = (AITeamsBuilt or 0) + 1
			AITeamLog = AITeamLog or { }
			AITeamLog[#AITeamLog + 1] = owner.InternalName .. ":" .. team.Name
			if team.Terror then TerrorDronesCreated() end
			if team.Def then
				guards[team.Name] = units
				TeamGuard(units, home)
				return
			end
			attacks[#attacks + 1] = units
			if team.Capture then
				TeamCapture(units, team.Targets)
			else
				TeamAttack(units, team.Targets, team.Via)
			end
		end)
	end
	tick()
end

-- The bases' pre-placed guards stand next to their factories: units in front of a factory block its exit
-- (RA2 would shove them aside), so idle ones step back a few cells before a team is built.
ClearExits = function(owner)
	Utils.Do(owner.GetActorsByTypes({ "nahand", "naweap" }), function(f)
		local c = f.Location
		Utils.Do(RA2.ActorsNear(c, 4, function(a) return a.Owner == owner and a.HasProperty("Move") and a.IsIdle end), function(u)
			local dx, dy = u.Location.X - c.X, u.Location.Y - c.Y
			local sx = dx >= 0 and 1 or -1
			local sy = dy >= 0 and 1 or -1
			u.Move(CPos.New(c.X + dx + 4 * sx, c.Y + dy + 4 * sy), 2)
		end)
	end)
end

-- [Terror Drone Movie Play] -> [Loose the Terror Drones] -> [Drones Away], [Service Depot Hint]
TerrorDronesCreated = function()
	if TerrorMovie then return end
	TerrorMovie = true
	RA2.RadarMovie("a06_p01e.bik")
	Trigger.AfterDelay(DateTime.Seconds(Schedule.TerrorDrones), function()
		if MissionWon then return end
		-- Terror Inbound: five drones at wp AE, flashing for the player, then they go for his vehicles.
		TerrorInbound = SpawnTeam(BadGuy1, { "dron", "dron", "dron", "dron", "dron" }, 30)
		RA2.Ping(30, HSLColor.Red)
		local camera = RA2.Reveal(30)
		RA2.Flash(TerrorInbound)
		Trigger.AfterDelay(DateTime.Seconds(Schedule.DronesAway), function()
			-- "Reshroud Map At" wp30/23/22: take the view away again.
			if camera and not camera.IsDead then camera.Destroy() end
			TeamAttack(TerrorInbound, { Quarry.Vehicle, Quarry.Any })
		end)
		Trigger.AfterDelay(DateTime.Seconds(Schedule.ServiceDepotHint), function()
			if MissionWon then return end
			ServiceDepotHinted = true
			RA2.Speech("Mis_A6_EvaTerrorAttacks")
			RA2.Message("MISSION:All06c1")
			RA2.Message("MISSION:All06c2")
		end)
	end)
end

-- 3. Garrisons ---------------------------------------------------------------------------------------------

-- A garrisoned building fights for whoever is inside, like in RA2 (and is handed back to the city once empty).
SetupGarrisonSync = function()
	CivilianBuildings = Utils.Where(Civilians.GetActors(), function(a) return a.HasProperty("GarrisonerCount") end)
	local sync
	sync = function()
		Utils.Do(CivilianBuildings, function(b)
			if b.IsDead then return end
			if b.GarrisonerCount > 0 then
				local owner = b.Garrisoners[1].Owner
				if b.Owner ~= owner then b.Owner = owner end
			elseif b.Owner ~= Civilians then
				b.Owner = Civilians
			end
		end)
		Trigger.AfterDelay(DateTime.Seconds(1), sync)
	end
	sync()
end

-- [Eviction Notice] -> [Empty Building at BN/BO/BP/BQ]: once BadGuy1 has no factories left, the four city
-- buildings are emptied of whoever occupies them.
SetupEviction = function()
	EvictionSites = { }
	Utils.Do({ "BN", "BO", "BP", "BQ" }, function(site)
		local b = RA2.Tagged("Empty Building at " .. site)[1]
		if b then EvictionSites[#EvictionSites + 1] = b end
	end)
end

Evict = function()
	Evicted = true
	-- (UnloadGarrisoners only queues the unload: while the occupants fire, the building's auto-targeted attack
	-- activity runs first and the unload waited until no enemy was in range (on Hard, for good). Cancel the attack
	-- first, and repeat until they're out.)
	local tries = 0
	local evict
	evict = function()
		tries = tries + 1
		local left = 0
		Utils.Do(EvictionSites, function(b)
			if not b.IsDead and b.GarrisonerCount > 0 then
				left = left + 1
				b.Stop()
				b.UnloadGarrisoners()
			end
		end)
		if left > 0 and tries < 15 then Trigger.AfterDelay(DateTime.Seconds(2), evict) end
	end
	evict()
end

-- The bases' build lists ([BadGuy1/2 House] nodes, RA2 cells; the converted map is offset by (8, -88)): while
-- its Construction Yard stands, a house rebuilds lost nodes one after another (PercentBuilt=100: all start built).
BaseNodes = {
	BadGuy1 = {
		{ "nacnst", 97, 26 }, { "napowr", 92, 28 }, { "napowr", 92, 26 }, { "napowr", 103, 28 }, { "napowr", 103, 26 },
		{ "napowr", 103, 21 }, { "napowr", 101, 23 }, { "napowr", 94, 23 }, { "napowr", 92, 21 }, { "nalasr", 100, 34 },
		{ "nalasr", 97, 34 }, { "tesla", 102, 33 }, { "tesla", 95, 33 }, { "tesla", 99, 24 }, { "naflak", 99, 20 },
		{ "naflak", 102, 26 }, { "naflak", 95, 26 }
	},
	BadGuy2 = {
		{ "nacnst", 113, 123 }, { "napowr", 114, 119 }, { "napowr", 111, 119 }, { "napowr", 110, 117 }, { "napowr", 113, 117 },
		{ "napowr", 113, 115 }, { "napowr", 110, 115 }, { "tesla", 117, 125 }, { "naflak", 118, 125 }, { "nahand", 119, 124 },
		{ "naweap", 113, 129 }, { "nalasr", 120, 132 }, { "nalasr", 114, 122 }, { "nalasr", 110, 122 }, { "narefn", 116, 113 },
		{ "nalasr", 112, 123 }, { "nalasr", 120, 113 }, { "naradr", 112, 111 }
	}
}
BuildingCost = { napowr = 600, nahand = 500, narefn = 2000, naflak = 1000, nalasr = 500, naradr = 1000, naweap = 2000,
	tesla = 1500 }
BaseBuildRate = { easy = 40, normal = 30, hard = 24 }

SetupBases = function()
	BasesRebuilt = 0
	Utils.Do(Soviets, function(owner)
		local nodes = BaseNodes[owner.InternalName]
		local step
		step = function()
			if MissionWon or MissionLost then return end
			if #owner.GetActorsByType("nacnst") == 0 then
				Trigger.AfterDelay(DateTime.Seconds(10), step)
				return
			end
			local missing
			for _, n in ipairs(nodes) do
				local cell = CPos.New(n[2] + 8, n[3] - 88)
				if n[1] ~= "nacnst" and #RA2.ActorsNear(cell, 0, function(a) return a.Type == n[1] and not a.IsDead end) == 0 then
					missing = { Type = n[1], Cell = cell }
					break
				end
			end
			if not missing then
				Trigger.AfterDelay(DateTime.Seconds(10), step)
				return
			end
			local seconds = math.max(5, math.floor(BuildingCost[missing.Type] * BaseBuildRate[Difficulty] / 1000))
			Trigger.AfterDelay(DateTime.Seconds(seconds), function()
				if MissionWon or MissionLost or #owner.GetActorsByType("nacnst") == 0 then
					step()
					return
				end
				-- Not on top of units standing on the site.
				local blocked = #RA2.ActorsNear(missing.Cell, 1, function(a) return not a.IsDead and a.HasProperty("Move") end) > 0
				if not blocked then
					Actor.Create(missing.Type, true, { Owner = owner, Location = missing.Cell })
					BasesRebuilt = BasesRebuilt + 1
				end
				Trigger.AfterDelay(DateTime.Seconds(blocked and 10 or 1), step)
			end)
		end
		Trigger.AfterDelay(DateTime.Seconds(10), step)
	end)
end

-- 4. Monuments, hints, ambience ------------------------------------------------------------------------------

-- [Lincoln/Washington/Jefferson/White House Fixed Up]: repairing the damaged monument (an Engineer, or the
-- player moving in) uncovers a crate. ([Did Abe/George/Jeff Survive], [Smithsonian Castle] wreck the
-- monuments the player lost in Allied 03; there are no cross-mission flags here, so they stand.)
SetupMonuments = function()
	CratesFound = 0
	Monuments = {
		{ Actor = RA2.Tagged("Did Abe Survive")[1], Crate = 71 },
		{ Actor = RA2.Tagged("Did George Survive")[1], Crate = 70 },
		{ Actor = RA2.Tagged("Did Jeff Survive")[1], Crate = 69 },
		{ Actor = RA2.Tagged("White House Fixed Up")[1], Crate = 72 }
	}
	Utils.Do(Monuments, function(m)
		local building = m.Actor
		if not building then return end
		local last = building.Health
		local check
		check = function()
			if building.IsDead then return end
			local repaired = building.Health >= building.MaxHealth and last < building.MaxHealth
			if repaired or building.Owner == Allies then
				CratesFound = CratesFound + 1
				Actor.Create("crate", true, { Owner = Neutral, Location = RA2.WP(m.Crate) })
				RA2.Sound("Bonus")
				RA2.Message("MISSION:Sov11g")
				RA2.Ping(m.Crate, HSLColor.Green)
				return
			end
			last = building.Health
			Trigger.AfterDelay(DateTime.Seconds(1), check)
		end
		check()
	end)
end

-- [That's not Lincoln], [Civilian Panic-ers], [Stop the Panic]
SetupHints = function()
	OnSeen(RA2.Tagged("That's not Lincoln"), function()
		NotLincoln = true
		RA2.Speech("Mis_A6_EvaNotLincoln")
	end)

	RA2.OnCellTag("Civilian Panic-ers", function()
		CiviliansPanicked = true
		-- "Create Team" Civilian Panic: the city's nearest CIV1, CIV2 and CIV3 run around.
		local civilians = Recruit(Civilians, { "civ1", "civ2", "civ3" }, RA2.WP(80))
		RA2.Sound("CivAllFear")
		Utils.Do(civilians, function(c)
			if c.HasProperty("Panic") then c.Panic() elseif c.HasProperty("Scatter") then c.Scatter() end
		end)
		PanickedCivilians = civilians
		-- "Destroy Team" disbands the team: the civilians calm down and stay.
		Trigger.AfterDelay(DateTime.Seconds(Schedule.PanicEnd), function()
			Utils.Do(civilians, function(c) if not c.IsDead then c.Stop() end end)
		end)
	end, function(a) return a.Owner == BadGuy1 end)
end

-- [Play Water Sounds], [Play Pond Sounds], [Play Park Sounds] (the park cells at wp60/61 discovered)
SetupAmbience = function()
	Utils.Do({ 37, 42, 53, 54, 55, 56, 57, 58 }, function(n) RA2.Ambient("_Amb_OceanLight", n) end)
	RA2.Ambient("_Amb_OceanHeavy", 52)
	RA2.Ambient("_Amb_BirdsPark", 62)

	local check
	check = function()
		local seen = Utils.Any({ 60, 61 }, function(n)
			return #RA2.ActorsNear(RA2.WP(n), 7, function(a) return a.Owner == Allies and a.HasProperty("Move") end) > 0
		end)
		if seen then
			ParkSounds = true
			RA2.Ambient("_Amb_BirdsPark", 60)
			RA2.Ambient("_Amb_BirdsPark", 61)
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), check)
	end
	check()
end

-- 5. Endgame ----------------------------------------------------------------------------------------------

-- What still counts for "Destroyed All": living units and buildings (not flags, gates and guard posts), plus
-- Conscripts inside civilian buildings.
Significant = function(owner)
	local count = 0
	Utils.Do(owner.GetActors(), function(a)
		if a.IsDead or not a.HasProperty("Health") or InsignificantTypes[a.Type] then return end
		if string.sub(a.Type, 1, 2) == "ca" then
			if a.HasProperty("GarrisonerCount") then count = count + a.GarrisonerCount end
			return
		end
		count = count + 1
	end)
	return count
end

SetupEndgame = function()
	-- [Player Has Arrived] -> [_Loss (Player Only)] from 0:30.
	Trigger.AfterDelay(DateTime.Seconds(Schedule.PlayerArrived), function()
		local check
		check = function()
			if MissionWon or MissionLost then return end
			local alive = Utils.Where(Allies.GetActors(), function(a) return a.HasProperty("Health") and not a.IsDead end)
			if #alive == 0 then
				PlayerWiped = true
				Lose()
				return
			end
			Trigger.AfterDelay(DateTime.Seconds(2), check)
		end
		check()
	end)

	local factoryTypes = { "nacnst", "nahand", "naweap" }
	local buildingTypes = { "nacnst", "napowr", "nahand", "narefn", "naradr", "naweap", "naflak", "nalasr", "tesla" }
	local state = { }
	Utils.Do(Soviets, function(p) state[p.InternalName] = { } end)

	local check
	check = function()
		if MissionWon or MissionLost or SovietsDestroyed then return end
		Utils.Do(Soviets, function(p)
			local s = state[p.InternalName]
			-- [BG1/BG2 Firesale] (+ [Eviction Notice] for BadGuy1)
			if not s.Firesale and #p.GetActorsByTypes(factoryTypes) == 0 then
				s.Firesale = true
				FireSale(p)
				if p == BadGuy1 then Evict() end
			end
			-- [All BG1/BG2 Bldgs KIA]
			if not s.Hunt and #p.GetActorsByTypes(buildingTypes) == 0 then
				s.Hunt = true
				AllToHunt(p)
			end
		end)

		-- [_Win Occurs] -> [_Win Game Over]
		if Significant(BadGuy1) == 0 and Significant(BadGuy2) == 0 then
			SovietsDestroyed = true
			RA2.Message("Mission:All09d")
			RA2.Speech("EVA_PrimaryObjectiveAchieved")
			Trigger.AfterDelay(DateTime.Seconds(Schedule.Win), Win)
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), check)
	end
	Trigger.AfterDelay(DateTime.Seconds(5), check)
end

Win = function()
	if MissionLost or MissionWon then return end
	MissionWon = true
	AnnounceObjective1()
	if not SovietObjective then
		SovietObjective = Allies.AddPrimaryObjective(ObjectiveText("MISSION:All06b1", "MISSION:All06b2"))
	end
	if not CommandTaken then Allies.MarkCompletedObjective(CommandObjective) end
	Allies.MarkCompletedObjective(SovietObjective)
end

FireSale = function(p)
	FireSales = (FireSales or 0) + 1
	Utils.Do(p.GetActors(), function(a)
		if not a.IsDead and a.HasProperty("Sell") and string.sub(a.Type, 1, 2) ~= "ca" and not InsignificantTypes[a.Type] then
			pcall(function() a.Sell() end)
		end
	end)
	AllToHunt(p)
end

AllToHunt = function(p)
	Utils.Do(p.GetActors(), function(a)
		if not a.IsDead and a.HasProperty("Hunt") and a.HasProperty("Move") then
			a.Stop()
			a.Hunt()
			IdleHunt(a)
		end
	end)
end

-- [_Loss Game Over]
Lose = function()
	if MissionLost or MissionWon then return end
	MissionLost = true
	Trigger.AfterDelay(DateTime.Seconds(Schedule.Loss), function()
		AnnounceObjective1()
		if CommandTaken and SovietObjective then
			Allies.MarkFailedObjective(SovietObjective)
		else
			Allies.MarkFailedObjective(CommandObjective)
		end
	end)
end
