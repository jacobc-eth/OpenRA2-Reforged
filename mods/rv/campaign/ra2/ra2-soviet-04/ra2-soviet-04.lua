--[[
   Copyright (c) The OpenRA Developers and Contributors
   This file is part of OpenRA, which is free software. It is made
   available to you under the terms of the GNU General Public License
   as published by the Free Software Foundation, either version 3 of
   the License, or (at your option) any later version. For more
   information, see COPYING.
]]

-- Red Alert 2, Soviet mission 4: "Operation: Home Front" (Murmansk / the Kola coast).
-- A Lua re-implementation of the original map triggers (SOV04S.MAP). Map, briefing, text and speech are
-- converted from the player's own game files at startup; see ra2-campaign.lua and campaign/ra2/missions.yaml.
--
-- Flow (original trigger names in brackets):
--  1. The player starts with an MCV, a Tesla Reactor, a Naval Yard and a Typhoon sub [_Reveal Start Point].
--     After 20 s Zofia starts a 10 minute countdown to the Allied invasion; objective 1: build a base
--     [Begin Allied Timer]. Allied Harriers harass the base from the start (every 250 s; Hard also every 200 s,
--     Normal every 400 s) until the Allies build their own [Intruder Harrass Attk 1/2a/2b, End Intruder
--     Harrassing]. Hints: Flak Cannons [Zofia Suggest Flak Cannons, Flak Cannons Built?], the Terror Drone clip
--     with the first War Factory [Zofia RE Terror Drones], the Sea Scorpion [Zofia RE Scorpion].
--  2. At 10:00 paratroopers land at the Allied beachhead [Invasion ParaTeams a (Hard) / b]. When the timer
--     runs out, objective 2: drive the invaders back into the sea [_Allied Feint Attack]. Four landing craft
--     put GIs and Grizzlies ashore by the fishing village [Feint GI Landing 1/2, Feint Tank 1/2, Attacking Huts].
--  3. 200 s later the real fleet arrives: destroyers, and landing craft with GIs and Grizzlies at the northern
--     beach [Allied Fleet Arrival, GIs Landed, Grizz@K Landed, Grizz Landed @M]; 30 s later the Allied MCV lands
--     and builds a base [_Allied MCV Arrival, MCV Landed, Korean Taunt]. Once its Construction Yard stands the
--     Allied AI builds its base and attack teams [BG1 Production Begin, base nodes, AITriggerTypes by
--     difficulty, Stupid Harvester Spawn, Attacking Lighthouse]; when its buildings are gone everything it
--     has left hunts the player [BG1 All to Hunt].
--  Destroying everything the Allies (BadGuy1) have after the fleet arrived wins [Win Timer, Win]; losing
--  everything fails [Loss]. Ambient sounds: [_Ambient Wind 1/2], [_Ambient Ocean].
--  Not ported: [Zofia RE Intruders] (disabled, nothing enables it), [GI2 Ashore] (its local is set only by team
--  Allied Landing Fleet LZ@A b, which no trigger sends), the AI triggers needing TechLevel 12 (Def_Engineer x2c,
--  Attk_Engineer x2a/b, Engineer_IFV Attack: the Allied house is TechLevel 5), and cosmetic actions with no Lua
--  equivalent: [Cheer] ("Make side cheer"), "Set Tab to" / "Flash Cameo" in the hints. "Destroy Team" in
--  [BG1 Production Begin] only disbands teams in RA2, so the landed units simply keep their orders.

-- Seconds for the timed triggers (tests shorten them before WorldLoaded runs).
Schedule = {
	TimerStart = 20, Invasion = 600, FlakHint = 160, InvasionParas = 600, FleetArrival = 200, MCVArrival = 30,
	Harassment1 = 250, Harassment2 = { easy = 0, normal = 400, hard = 200 }
}

-- The Allied AI [AITriggerTypes]: seconds to build one infantry unit (vehicles, aircraft and ships take twice
-- as long), seconds between attack teams, attack teams kept in the field, and base node build times.
-- TeamInterval: rules.ini [General] TeamDelays=2000,2500,3500 frames (the map has no override; its [AI]
-- AttackInterval/AttackDelay are obsolete in RA2). rules.ini labels the list "easy, medium, hard", which would
-- make Hard the slowest; the values are applied so that harder means more frequent teams (133/167/233 s).
-- Build times as in RA2: rules.ini BuildSpeed=.7 minutes per 1000 credits of Cost, MultipleFactory=0.8 per extra
-- factory of the type; on Hard the computer plays with the [Easy] handicap BuildTime=.8, otherwise 1.0.
UnitCost = { e1 = 200, jumpjet = 600, engineer = 500, mtnk = 700, fv = 600, cmin = 1400, orca = 1200, dest = 1000 }
NodeCost = { gapowr = 800, gapile = 500, gapill = 500, garefn = 2000, gaairc = 1000, gaweap = 2000, gayard = 1000, gadept = 800 }
AIBuildTime = { easy = 1.0, normal = 1.0, hard = 0.8 }
TeamInterval = { easy = 233, normal = 167, hard = 133 }
MaxAttackTeams = { easy = 1, normal = 2, hard = 3 }

-- rules.ini [General] CampaignMoneyDeltaEasy=50 / CampaignMoneyDeltaHard=-50 (PlayerControl houses only).
MoneyDelta = { easy = 50, normal = 0, hard = -50 }

-- Original labels used by this mission (the importer exports exactly the quoted names it finds):
-- "MISSION:sov04a" "MISSION:sov04b" "MISSION:sov04c" "MISSION:Sov04d" "MISSION:Sov04e" "Mis_S4_SofiaTimerStarted"
-- "Mis_S4_SofiaBuildFlak" "Mis_S4_SofiaFleetHere" "Unit_Sofia_SeaScorpion" "CivSovFear" "CivSovFemFear"
-- "AirRaidSiren" "_Amb_WindCold" "_Amb_OceanHeavy"

-- BadGuy1's base nodes ([BadGuy1 House] NodeCount=19), map cells.
BaseNodes = {
	{ "gapowr", 123, -57 }, { "gapile", 112, -64 }, { "gapill", 117, -52 }, { "gapill", 111, -58 }, { "gapill", 124, -51 },
	{ "gapill", 117, -65 }, { "garefn", 112, -69 }, { "gaairc", 118, -71 }, { "gaweap", 110, -54 }, { "garefn", 120, -49 },
	{ "gapowr", 123, -59 }, { "gayard", 126, -67 }, { "gapowr", 125, -59 }, { "gapowr", 125, -57 }, { "gadept", 115, -49 },
	{ "gapill", 119, -44 }, { "gapill", 111, -49 }, { "gapill", 108, -68 }, { "gapill", 128, -57 }
}

WorldLoaded = function()
	USSR = Player.GetPlayer("Player")
	Allies = Player.GetPlayer("BadGuy1")
	Harassers = Player.GetPlayer("BadGuy2")
	Civilians = Player.GetPlayer("NeutralHouse")
	Neutral = Player.GetPlayer("Neutral")

	RA2.InitPlayer(USSR)
	Difficulty = Difficulty or "normal"
	USSR.Cash = math.max(0, USSR.Cash + (MoneyDelta[Difficulty] or 0))

	MCV = USSR.GetActorsByType("smcv")[1]
	RA2.FocusCamera(MCV and MCV.CenterPosition or RA2.WPos(98))

	SetupIntro()
	SetupHarassment()
	SetupInvasion()
	SetupAllies()
	SetupHints()
	SetupAmbience()
	SetupEnd()
end

-- [_Reveal Start Point], [Begin Allied Timer], [_Allied Feint Attack]
SetupIntro = function()
	Utils.Do({ 27, 28, 29, 30 }, function(n) RA2.Reveal(n) end)
	RA2.Speech("EVA_EstablishBattlefieldControl")

	Trigger.AfterDelay(DateTime.Seconds(Schedule.TimerStart), function()
		RA2.Speech("Mis_S4_SofiaTimerStarted")
		BaseObjective = USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov04d"))
		RA2.Message("MISSION:Sov04d")
		InvasionAt = DateTime.GameTime + DateTime.Seconds(Schedule.Invasion)
		local update
		update = function()
			local left = InvasionAt - DateTime.GameTime
			if left <= 0 or InvasionStarted then
				UserInterface.SetMissionText("")
				InvasionBegins()
				return
			end
			UserInterface.SetMissionText(RA2.Text("MISSION:sov04a") .. " " .. Utils.FormatTime(left))
			Trigger.AfterDelay(5, update)
		end
		update()
	end)
end

-- [_Allied Feint Attack]: the timer ran out.
InvasionBegins = function()
	if InvasionStarted then return end
	InvasionStarted = true
	RA2.Speech("Mis_S4_SofiaFleetHere")
	InvaderObjective = USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov04e"))
	RA2.Message("MISSION:Sov04e")
	BaseObjective = BaseObjective or USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov04d"))
	USSR.MarkCompletedObjective(BaseObjective)

	FeintLandings()
	Trigger.AfterDelay(DateTime.Seconds(Schedule.FleetArrival), FleetArrives)
end

-- An Amphibious Transport sails from `from` along `route` and puts `types` ashore at its last waypoint, then
-- returns to `back` and leaves ("Unload", "Delete Team Members"). onLanded(units) gets the landed units.
Landing = function(owner, types, from, route, back, onLanded)
	local entry = Map.ClosestEdgeCell(RA2.WP(from))
	local craft = Reinforcements.Reinforce(owner, { "lcrf" }, { entry })[1]
	Utils.Do(route, function(n) craft.Move(RA2.WP(n), 1) end)
	craft.CallFunc(function()
		local beach = RA2.WP(route[#route])
		local units = Reinforcements.Reinforce(owner, types, { beach }, 5)
		LandingsMade = (LandingsMade or 0) + 1
		if onLanded then onLanded(units) end
	end)
	craft.Wait(DateTime.Seconds(3))
	craft.Move(RA2.WP(back), 2)
	craft.Move(entry)
	craft.Destroy()
	return craft
end

-- [Feint GI Landing 1/2], [Feint Tank 1/2], [Attacking Huts]: Allied Landing Feint Attack_AF/AG/AH/AI from
-- waypoint AJ.
FeintLandings = function()
	Landing(Allies, { "e1", "e1" }, 35, { 31 }, 35, function(units)
		RA2.Reveal(31)
		RA2.Ping(31, HSLColor.Red)
		-- GI Feint Attack 1: base defences, infantry, anything.
		TeamAttack(units, { Quarry.Defense, Quarry.Infantry, Quarry.Any })
		Trigger.AfterDelay(DateTime.Seconds(3), AttackingHuts)
	end)
	Landing(Allies, { "e1", "e1" }, 35, { 32 }, 35, function(units)
		RA2.Reveal(32)
		RA2.Ping(32, HSLColor.Red)
		TeamAttack(units, { Quarry.Defense, Quarry.Infantry, Quarry.Any })
	end)
	Landing(Allies, { "mtnk" }, 35, { 33 }, 35, function(units)
		RA2.Reveal(33)
		RA2.Ping(33, HSLColor.Red)
		-- Tank Feint Attack: via the village (AK), power plants, anything.
		TeamAttack(units, { Quarry.Power, Quarry.Any }, { 36 })
	end)
	Landing(Allies, { "mtnk" }, 35, { 34 }, 35, function(units)
		RA2.Reveal(34)
		RA2.Ping(34, HSLColor.Red)
		TeamAttack(units, { Quarry.Any }, { 36 })
	end)
end

-- Civilian Panic: the tagged villagers run.
Panic = function(actors)
	Utils.Do(actors, function(c)
		if c.IsDead or not c.HasProperty("Move") then return end
		if c.HasProperty("Panic") then c.Panic() else c.Scatter() end
	end)
end

AttackingHuts = function()
	if HutsAttacked then return end
	HutsAttacked = true
	RA2.Reveal(36)
	RA2.Ping(36, HSLColor.Red)
	RA2.Sound("CivSovFear")
	RA2.Sound("CivSovFemFear")
	RA2.Sound("AirRaidSiren")
	-- Fishing Village People
	Panic(RA2.Tagged("Attacking Huts"))
end

-- Ships enter from the closest map-edge water cell (a land edge cell would strand them).
SeaEdge = function(n)
	return Map.ClosestMatchingEdgeCell(RA2.WP(n), function(c) return Map.TerrainType(c) == "Water" end) or Map.ClosestEdgeCell(RA2.WP(n))
end

-- [Allied Fleet Arrival], [_Allied MCV Arrival], [GIs Landed], [Grizz@K Landed], [Grizz Landed @M], [MCV Landed],
-- [Korean Taunt]
FleetArrives = function()
	FleetArrived = true

	-- Allied Assault Fleet a: patrols to wp5, then the Naval Yard, Construction Yard, Flak Cannons, anything.
	local fleetA = Reinforcements.Reinforce(Allies, { "dest", "dest" }, { SeaEdge(3) }, 10)
	TeamAttack(fleetA, { Quarry.Type("nayard"), Quarry.Type("nacnst"), Quarry.Type("naflak"), Quarry.Any }, { 5 })
	-- Allied Assault Fleet b: patrols wp6-9 for good.
	local fleetB = Reinforcements.Reinforce(Allies, { "dest", "dest" }, { SeaEdge(4) }, 10)
	local route = { RA2.WP(6), RA2.WP(7), RA2.WP(8), RA2.WP(9) }
	Utils.Do(fleetB, function(d) d.Patrol(route, true, 25) end)
	Fleet = Utils.Concat(fleetA, fleetB)

	-- Allied Landing Fleet LZ@A a: two GIs at waypoint A ([GIs Landed]: patrol to Q, deploy, guard).
	Landing(Allies, { "e1", "e1" }, 1, { 6, 0 }, 1, function(units)
		RA2.Message("MISSION:sov04c")
		GIsLanded = units
		Utils.Do(units, function(u)
			u.AttackMove(RA2.WP(16), 2)
			u.CallFunc(function() pcall(function() u.Deploy() end) end)
		end)
	end)
	-- LZ@K a / LZ@M a: Grizzlies at K and M ([Grizz@K Landed] patrol P, [Grizz Landed @M] patrol O).
	Landing(Allies, { "mtnk" }, 1, { 11, 10 }, 1, function(units)
		Utils.Do(units, function(u) u.AttackMove(RA2.WP(15), 2) end)
	end)
	Landing(Allies, { "mtnk" }, 1, { 6, 12 }, 1, function(units)
		Utils.Do(units, function(u) u.AttackMove(RA2.WP(14), 2) end)
	end)

	Trigger.AfterDelay(DateTime.Seconds(Schedule.MCVArrival), function()
		Landing(Allies, { "amcv" }, 1, { 11, 10 }, 1, function(units)
			AlliedMCV = units[1]
			Trigger.AfterDelay(DateTime.Seconds(2), function()
				KoreanTaunt = true
				RA2.RadarMovie("s04_p01e.bik")
			end)
			DeployAlliedMCV()
		end)
		-- The original sends Allied Landing Fleet LZ@A a a second time.
		Landing(Allies, { "e1", "e1" }, 1, { 6, 0 }, 1)
	end)
end

-- MCV Landed: drive to waypoint C and deploy. If the spot is blocked the Construction Yard goes up anyway.
DeployAlliedMCV = function()
	if not AlliedMCV or AlliedMCV.IsDead then return end
	AlliedMCV.Move(RA2.WP(2))
	AlliedMCV.Deploy()
	local check
	check = function()
		if AlliedMCV.IsDead or not AlliedMCV.IsInWorld or #Allies.GetActorsByType("gacnst") > 0 then return end
		local cell = AlliedMCV.Location
		local there = math.abs(cell.X - RA2.WP(2).X) + math.abs(cell.Y - RA2.WP(2).Y) <= 3
		if not there and not AlliedMCV.IsIdle then
			Trigger.AfterDelay(DateTime.Seconds(10), check)
			return
		end
		AlliedMCV.Destroy()
		Actor.Create("gacnst", true, { Owner = Allies, Location = CPos.New(cell.X - 1, cell.Y - 1) })
	end
	Trigger.AfterDelay(DateTime.Seconds(40), check)
end

-- [Invasion ParaTeams a] (Hard) / [Invasion ParaTeams b] (Easy, Normal) at 10:00.
SetupInvasion = function()
	Trigger.AfterDelay(DateTime.Seconds(Schedule.InvasionParas), function()
		local paras = { }
		if Difficulty == "hard" then
			-- Invasion Para 1: four GIs at R, then the refineries, anything.
			paras[#paras + 1] = { { "e1", "e1", "e1", "e1" }, 17, { Quarry.Type("narefn"), Quarry.Any } }
			-- Invasion Para 2: a Grizzly at S, then Flak Cannons, Sentry Guns, defences, anything.
			paras[#paras + 1] = { { "mtnk" }, 18, { Quarry.Type("naflak"), Quarry.Type("nalasr"), Quarry.Defense, Quarry.Any } }
		end
		-- Invasion Para 3: two GIs and a Grizzly at U; Flak Cannons, vehicles, infantry, anything.
		paras[#paras + 1] = { { "e1", "e1", "mtnk" }, 20, { Quarry.Type("naflak"), Quarry.Vehicle, Quarry.Infantry, Quarry.Any } }
		-- Invasion Para 4: two Grizzlies at W; War Factory, harvesters, vehicles, factories, anything.
		paras[#paras + 1] = { { "mtnk", "mtnk" }, 22, { Quarry.Type("naweap"), Quarry.Harvester, Quarry.Vehicle, Quarry.Factory, Quarry.Any } }

		InvasionParas = { }
		Utils.Do(paras, function(p)
			RA2.Paradrop(Allies, p[1], RA2.WP(p[2]), function(u)
				InvasionParas[#InvasionParas + 1] = u
				-- Each team gathers at waypoint V first (paratroopers whose plane is shot down never land).
				TeamAttack({ u }, p[3], { 21 })
			end)
		end)
	end)
end

-- [Intruder Harrass Attk 1], [Intruder Harrass Attk 2a/2b], [End Intruder Harrassing]: Harriers strike and fly
-- off the map again.
SetupHarassment = function()
	HarassmentRaids = 0
	local raid = function(from, targets)
		if HarassmentOver then return end
		HarassmentRaids = HarassmentRaids + 1
		local entry = Map.ClosestEdgeCell(RA2.WP(from))
		local jets = Reinforcements.Reinforce(Harassers, { "orca", "orca" }, { entry }, 5)
		-- The script attacks one structure of each of its three types in turn.
		Utils.Do(targets, function(t)
			local target = Nearest(PlayerTargets(Quarry.Type(t)), RA2.WP(from))
			if not target then return end
			-- Computer players can only strike what they can see.
			local eye = Actor.Create("camera.6c0", true, { Owner = Harassers, Location = target.Location })
			Trigger.AfterDelay(DateTime.Seconds(45), function() eye.Destroy() end)
			Utils.Do(jets, function(j) j.Attack(target) end)
		end)
		-- "Move to waypoint", "Delete Team Members" once the strike is over.
		Trigger.AfterDelay(DateTime.Seconds(40), function()
			Utils.Do(RA2.Alive(jets), function(j)
				j.Stop()
				j.Move(entry)
				j.Destroy()
			end)
		end)
	end
	local stop = function() return HarassmentOver end
	RA2.Every(Schedule.Harassment1, function() raid(3, { "napowr", "nahand", "narefn" }) end, stop)
	local every = Schedule.Harassment2[Difficulty]
	if every and every > 0 then
		RA2.Every(every, function() raid(4, { "narefn", "nacnst", "napowr" }) end, stop)
	end
end

-- Target classes of the original team scripts ("Attack" quarry types) among the player's actors.
Quarry = {
	Any = function(a) return true end,
	Building = function(a) return a.HasProperty("StartBuildingRepairs") end,
	Infantry = function(a) return a.HasProperty("Move") and Utils.Any({ "e2", "shk", "flakt", "engineer", "dog" }, function(t) return t == a.Type end) end,
	Vehicle = function(a) return a.HasProperty("Move") and not Quarry.Infantry(a) end,
	Harvester = function(a) return a.Type == "harv" end,
	Factory = function(a) return Utils.Any({ "nahand", "naweap", "nayard", "nacnst" }, function(t) return t == a.Type end) end,
	Defense = function(a) return Utils.Any({ "naflak", "nalasr", "tesla", "nawall" }, function(t) return t == a.Type end) end,
	Power = function(a) return a.Type == "napowr" end,
	Type = function(t) return function(a) return a.Type == t end end
}

PlayerTargets = function(filter)
	return Utils.Where(USSR.GetActors(), function(a)
		return not a.IsDead and a.IsInWorld and a.HasProperty("Health") and filter(a)
	end)
end

PlayerOwns = function(type, count)
	return #PlayerTargets(Quarry.Type(type)) >= (count or 1)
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
		Utils.Do(via or { }, function(n) u.AttackMove(RA2.WP(n), 3) end)
	end)
	local lastSeen = { }
	local step
	step = function()
		alive = Utils.Where(RA2.Alive(units), function(u) return u.IsInWorld end)
		if #alive == 0 or MissionOver then return end
		local target
		for _, q in ipairs(quarries) do
			target = Nearest(PlayerTargets(q), alive[1].Location)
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
				-- No path to that spot (crowded, walled in, or across the water): let the unit find its own way.
				u.Hunt()
			else
				-- Head for a cell short of the target: a cell inside a crowd or a building can't be pathed to.
				local clamp = function(v) return math.max(-3, math.min(3, v)) end
				u.AttackMove(CPos.New(target.Location.X + clamp(dx), target.Location.Y + clamp(dy)), 2)
			end
			lastSeen[key] = u.Location
		end)
		Trigger.AfterDelay(DateTime.Seconds(4), step)
	end
	step()
end

-- Attk_GI Bldg Occupy x8: GIs occupy the farmhouse (CAFRMA) closest to the player, then attack.
TeamOccupy = function(units)
	local base = PlayerTargets(Quarry.Building)[1]
	local from = base and base.Location or RA2.WP(98)
	local farms = Utils.Where(Civilians.GetActorsByType("cafrma"), function(a)
		return not a.IsDead and a.HasProperty("GarrisonerCount") and a.GarrisonerCount == 0
	end)
	local farm = Nearest(farms, from)
	if not farm then
		TeamAttack(units, { Quarry.Any })
		return
	end
	Utils.Do(RA2.Alive(units), function(c) c.EnterGarrisonable(farm) end)
end

-- The Allied AI ([BG1 Production Begin] = "Production Begins" + "AI triggers begin" once BadGuy1 owns a
-- Construction Yard).
FactoryFor = { e1 = "gapile", jumpjet = "gapile", engineer = "gapile", mtnk = "gaweap", fv = "gaweap", cmin = "gaweap",
	orca = "gaairc", dest = "gayard" }
AlliedProduced = 0

ProduceTeam = function(owner, types, onDone)
	local built = { }
	local i = 0
	local nextUnit
	nextUnit = function()
		i = i + 1
		if MissionOver then return end
		if i > #types then
			onDone(RA2.Alive(built))
			return
		end
		local type = types[i]
		local factoryType = FactoryFor[type] or "gapile"
		local factories = Utils.Where(owner.GetActorsByType(factoryType), function(f) return not f.IsDead and f.Owner == owner end)
		if #factories == 0 then
			nextUnit()
			return
		end
		local factory = Utils.Random(factories)
		local delay = (UnitCost[type] or 1000) / 1000 * 42 * math.pow(0.8, #factories - 1) * AIBuildTime[Difficulty]
		Trigger.AfterDelay(DateTime.Seconds(delay), function()
			if factory.IsDead or factory.Owner ~= owner or MissionOver then
				nextUnit()
				return
			end
			local done = false
			RA2.Produce(factory, type, function(unit)
				if done then return end
				done = true
				AlliedProduced = AlliedProduced + 1
				built[#built + 1] = unit
				nextUnit()
			end)
			-- Blocked exit or lost factory: move on without this unit.
			Trigger.AfterDelay(DateTime.Seconds(20), function()
				if not done then
					done = true
					nextUnit()
				end
			end)
		end)
	end
	nextUnit()
end

SetupAllies = function()
	local all = { easy = true, normal = true, hard = true }
	local normalHard = { normal = true, hard = true }
	local playerOwns = function(t, n) return function() return PlayerOwns(t, n) end end
	local Q = Quarry

	-- Diff = enabled on Easy/Normal/Hard (the AI triggers needing TechLevel 12 never run for this TechLevel 5
	-- house: Def_Engineer x2c, Attk_Engineer x2a/b, Engineer_IFV Attack). Two-team triggers build both teams.
	AlliedTeams = {
		{ Name = "Attk_IFV/Rocketeer x4", Units = { "fv", "fv", "fv", "fv", "jumpjet", "jumpjet", "jumpjet", "jumpjet" }, Weight = 60,
			Diff = all, Cond = playerOwns("v3"), Targets = { Q.Vehicle, Q.Defense, Q.Any } },
		{ Name = "Attk_Grizzly x3", Units = { "mtnk", "mtnk", "mtnk" }, Weight = 50,
			Diff = all, Cond = playerOwns("htnk", 2), Targets = { Q.Vehicle, Q.Infantry, Q.Any } },
		{ Name = "Attk_Hard Grp Combo", Units = { "mtnk", "mtnk", "mtnk", "mtnk", "mtnk", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1",
			"jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet" }, Weight = 60,
			Diff = normalHard, Cond = playerOwns("htnk", 4), Targets = { Q.Type("nalasr"), Q.Defense, Q.Power, Q.Any },
			Second = { Units = { "fv", "fv", "fv", "fv", "fv", "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet" },
				Targets = { Q.Type("nacnst"), Q.Building, Q.Any } } },
		{ Name = "Attk_Combined", Units = { "mtnk", "mtnk", "mtnk", "fv", "fv" }, Weight = 50,
			Diff = all, Cond = playerOwns("naweap"), Targets = { Q.Infantry, Q.Any },
			Second = { Units = { "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1" }, Targets = { Q.Infantry, Q.Any } } },
		{ Name = "Attk_Hard Grp a", Units = { "fv", "fv", "fv", "fv", "fv", "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet" }, Weight = 60,
			Diff = normalHard, Cond = playerOwns("nacnst", 2), Targets = { Q.Type("nacnst"), Q.Building, Q.Any } },
		{ Name = "Attk_GI x5", Units = { "e1", "e1", "e1", "e1", "e1" }, Weight = 50,
			Diff = all, Cond = playerOwns("e2", 3), Targets = { Q.Infantry, Q.Any } },
		{ Name = "Attk_Rocketeer x4", Units = { "jumpjet", "jumpjet", "jumpjet", "jumpjet" }, Weight = 60,
			Diff = all, Cond = playerOwns("v3"), Targets = { Q.Vehicle, Q.Power, Q.Any } },
		{ Name = "Attk_Intruder x4a", Units = { "orca", "orca" }, Weight = 50,
			Diff = all, Cond = playerOwns("napowr"), Targets = { Q.Power, Q.Type("narefn"), Q.Any } },
		{ Name = "Attk_Intruder x4b", Units = { "orca", "orca" }, Weight = 50,
			Diff = all, Cond = playerOwns("nayard"), Targets = { Q.Power, Q.Type("narefn"), Q.Any } },
		{ Name = "Attk_Destroyer x3", Units = { "dest", "dest", "dest" }, Weight = 60,
			Diff = all, Cond = playerOwns("sub"), Targets = { Q.Type("nayard") } },
		{ Name = "Attk_GI Bldg Occupy x8", Units = { "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1" }, Weight = 40, Occupy = true,
			Diff = all, Cond = function() return #Allies.GetActorsByType("gapile") > 0 end }
	}
	AlliedDefense = {
		{ Name = "Def_Infantry", Units = { "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1" }, Weight = 50, Cond = playerOwns("nahand") },
		{ Name = "Def_V3", Units = { "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet" }, Weight = 50, Cond = playerOwns("v3") },
		{ Name = "Def_Armor", Units = { "mtnk", "mtnk", "mtnk", "mtnk", "mtnk" }, Weight = 50, Cond = playerOwns("naweap") },
		{ Name = "Def_Terror", Units = { "fv", "fv", "fv", "fv", "e1", "e1", "e1", "e1" }, Weight = 50, Cond = playerOwns("dron") },
		{ Name = "Def_Combos", Units = { "fv", "fv", "fv", "fv", "jumpjet", "jumpjet", "jumpjet", "jumpjet" }, Weight = 50, Cond = playerOwns("htk"),
			Second = { Units = { "fv", "fv", "mtnk", "mtnk", "e1", "e1", "e1", "e1" } } },
		{ Name = "Def_Navy", Units = { "dest", "dest", "dest" }, Weight = 50, Cond = playerOwns("nayard") }
	}

	-- [BG1 Production Begin]
	RA2.OnOwned({ "gacnst" }, BeginAlliedProduction, Allies)
end

BeginAlliedProduction = function()
	if AlliedAIStarted then return end
	AlliedAIStarted = true
	Allies.Cash = math.max(Allies.Cash, 40000)
	BuildBase()

	-- [Attacking Lighthouse]: five seconds later the lighthouse keeper flees.
	Trigger.AfterDelay(DateTime.Seconds(5), function()
		LighthouseAttacked = true
		RA2.Reveal(37)
		RA2.Ping(37, HSLColor.Red)
		RA2.Sound("CivSovFemFear")
		RA2.Sound("AirRaidSiren")
		-- Lighthouse Lady
		Panic(RA2.Tagged("Attacking Lighthouse"))
	end)

	-- [BG1 All to Hunt]: once its base is gone (and it had one), everything left hunts and the map is revealed.
	local watchBase
	watchBase = function()
		if MissionOver then return end
		local buildings = Utils.Where(Allies.GetActors(), function(a) return not a.IsDead and a.HasProperty("StartBuildingRepairs") end)
		if #buildings == 0 then
			AlliesHunting = true
			Utils.Do(Allies.GetActors(), function(a)
				if not a.IsDead and a.HasProperty("Hunt") then
					a.Stop()
					IdleHunt(a)
				end
			end)
			RevealMap()
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(3), watchBase)
	end
	Trigger.AfterDelay(DateTime.Seconds(3), watchBase)

	-- RA2 picks every new team among all AI triggers whose condition holds, by weight, one team per TeamDelays
	-- interval. The base defence teams (_Base Defense: "Area Guard") are part of the same pool, one at a time each.
	local attackTeams = { }
	local guards = { }
	local busy = false
	local lastTeam = -100000
	local tick
	tick = function()
		if MissionOver or AlliesHunting then return end
		Trigger.AfterDelay(DateTime.Seconds(3), tick)
		if busy then return end
		if DateTime.GameTime - lastTeam < DateTime.Seconds(TeamInterval[Difficulty]) then return end

		attackTeams = Utils.Where(attackTeams, function(t) return #RA2.Alive(t) > 0 end)
		local eligible = { }
		for i, d in ipairs(AlliedDefense) do
			if #RA2.Alive(guards[i] or { }) == 0 and d.Cond() then eligible[#eligible + 1] = { Team = d, Guard = i } end
		end
		if #attackTeams < MaxAttackTeams[Difficulty] then
			Utils.Do(AlliedTeams, function(t)
				if t.Diff[Difficulty] and t.Cond() then eligible[#eligible + 1] = { Team = t } end
			end)
		end
		local total = 0
		Utils.Do(eligible, function(e) total = total + e.Team.Weight end)
		if total == 0 then return end
		local roll = Utils.RandomInteger(0, total)
		local pick
		for _, e in ipairs(eligible) do
			roll = roll - e.Team.Weight
			if roll < 0 then
				pick = e
				break
			end
		end
		pick = pick or eligible[#eligible]
		local team = pick.Team

		busy = true
		lastTeam = DateTime.GameTime
		local launch = function(units, targets)
			if #units == 0 then return end
			if pick.Guard then
				guards[pick.Guard] = Utils.Concat(guards[pick.Guard] or { }, units)
				DefenseTeamsBuilt = (DefenseTeamsBuilt or 0) + 1
				Utils.Do(units, function(u) u.AttackMove(u.Location, 3) end)
				return
			end
			attackTeams[#attackTeams + 1] = units
			AITeamsSent = (AITeamsSent or 0) + 1
			AITeamNames = AITeamNames or { }
			AITeamNames[#AITeamNames + 1] = team.Name
			if team.Occupy then TeamOccupy(units) else TeamAttack(units, targets) end
		end
		if pick.Guard then guards[pick.Guard] = { } end
		ProduceTeam(Allies, team.Units, function(units)
			launch(units, team.Targets)
			if team.Second then
				ProduceTeam(Allies, team.Second.Units, function(second)
					busy = false
					launch(second, team.Second.Targets)
				end)
			else
				busy = false
			end
		end)
	end
	tick()
end

-- The AI builds its base nodes in order, one at a time while its Construction Yard stands, and rebuilds the
-- ones it loses. Each takes as long as in RA2 (see UnitCost); tests may override NodeSeconds.
NodeSeconds = NodeSeconds or function(type) return (NodeCost[type] or 1000) / 1000 * 42 * AIBuildTime[Difficulty] end
BuildBase = function()
	NodesBuilt = 0
	local build
	build = function()
		if MissionOver or AlliesHunting then return end
		local yard = Utils.Where(Allies.GetActorsByType("gacnst"), function(a) return not a.IsDead end)[1]
		if not yard then
			Trigger.AfterDelay(DateTime.Seconds(5), build)
			return
		end
		local next
		for _, node in ipairs(BaseNodes) do
			if not node.Actor or node.Actor.IsDead or node.Actor.Owner ~= Allies then
				local cell = CPos.New(node[2], node[3])
				local blocked = #RA2.ActorsNear(cell, 1, function(a)
					return a.HasProperty("StartBuildingRepairs") and a.Owner ~= Allies
				end) > 0
				if not blocked then
					next = node
					break
				end
			end
		end
		if not next then
			Trigger.AfterDelay(DateTime.Seconds(10), build)
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(NodeSeconds(next[1])), function()
			if MissionOver or AlliesHunting then return end
			if #Utils.Where(Allies.GetActorsByType("gacnst"), function(a) return not a.IsDead end) > 0 then
				next.Actor = Actor.Create(next[1], true, { Owner = Allies, Location = CPos.New(next[2], next[3]) })
				NodesBuilt = NodesBuilt + 1
				if next[1] == "garefn" then StupidHarvester() end
			end
			build()
		end)
	end
	build()
end

-- [Stupid Harvester Spawn]: a Chrono Miner drives in from T to X with the first refinery.
StupidHarvester = function()
	if HarvesterSent then return end
	HarvesterSent = true
	local miner = Reinforcements.Reinforce(Allies, { "cmin" }, { RA2.WP(19), RA2.WP(23) })[1]
	Trigger.AfterDelay(DateTime.Seconds(20), function()
		if not miner.IsDead and miner.HasProperty("FindResources") then miner.FindResources() end
	end)
end

-- "Reveal all map": cameras over the whole map. (Map.TopLeft/BottomRight are world positions, not cells:
-- looping over them froze the game. The cell range is taken from the waypoints, which span the map.)
RevealMap = function()
	local minX, minY, maxX, maxY
	for _, c in pairs(RA2Data.Waypoints) do
		minX = math.min(minX or c.X, c.X)
		minY = math.min(minY or c.Y, c.Y)
		maxX = math.max(maxX or c.X, c.X)
		maxY = math.max(maxY or c.Y, c.Y)
	end
	for x = minX - 20, maxX + 20, 14 do
		for y = minY - 20, maxY + 20, 14 do
			pcall(function() Actor.Create("camera.10c0", true, { Owner = USSR, Location = CPos.New(x, y) }) end)
		end
	end
	MapRevealed = true
end

-- [Zofia Suggest Flak Cannons], [Flak Cannons Built?], [Zofia RE Terror Drones], [Zofia RE Scorpion],
-- [End Intruder Harrassing]
SetupHints = function()
	RA2.OnOwned({ "naflak" }, function() FlakCannonsUp = true end)
	Trigger.AfterDelay(DateTime.Seconds(Schedule.FlakHint), function()
		if FlakCannonsUp then return end
		FlakHinted = true
		RA2.Speech("Mis_S4_SofiaBuildFlak")
		RA2.Message("MISSION:sov04b")
	end)

	RA2.OnOwned({ "naweap" }, function()
		TerrorDroneClip = true
		RA2.RadarMovie("s04_p02e.bik")
	end)

	RA2.OnOwned({ "hyd" }, function()
		ScorpionHinted = true
		RA2.Speech("Unit_Sofia_SeaScorpion")
	end)

	RA2.OnOwned({ "orca" }, function() HarassmentOver = true end, Allies)
end

-- [_Ambient Wind 1/2], [_Ambient Ocean]
SetupAmbience = function()
	Utils.Do({ 30, 39, 38, 17, 26, 99, 36, 40, 41, 42, 43, 44, 21, 22, 20, 19, 24 }, function(n) RA2.Ambient("_Amb_WindCold", n) end)
	Utils.Do({ 45, 46, 47, 5, 48, 49, 50, 7, 8, 51 }, function(n) RA2.Ambient("_Amb_OceanHeavy", n) end)
end

-- [Win Timer], [Win], [Loss]
SetupEnd = function()
	local check
	check = function()
		if MissionOver then return end
		if FleetArrived then
			local left = Utils.Where(Allies.GetActors(), function(a) return not a.IsDead and a.HasProperty("Health") end)
			if #left == 0 then
				MissionOver = true
				Trigger.AfterDelay(DateTime.Seconds(5), function()
					InvaderObjective = InvaderObjective or USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov04e"))
					BaseObjective = BaseObjective or USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov04d"))
					if not USSR.IsObjectiveCompleted(BaseObjective) then USSR.MarkCompletedObjective(BaseObjective) end
					USSR.MarkCompletedObjective(InvaderObjective)
				end)
				return
			end
		end
		local mine = Utils.Where(USSR.GetActors(), function(a) return not a.IsDead and a.HasProperty("Health") end)
		if #mine == 0 then
			MissionOver = true
			Lost = true
			BaseObjective = BaseObjective or USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov04d"))
			if InvaderObjective then
				USSR.MarkFailedObjective(InvaderObjective)
			else
				USSR.MarkFailedObjective(BaseObjective)
			end
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), check)
	end
	Trigger.AfterDelay(DateTime.Seconds(2), check)
end
