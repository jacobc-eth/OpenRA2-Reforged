--[[
   Copyright (c) The OpenRA Developers and Contributors
   This file is part of OpenRA, which is free software. It is made
   available to you under the terms of the GNU General Public License
   as published by the Free Software Foundation, either version 3 of
   the License, or (at your option) any later version. For more
   information, see COPYING.
]]

-- Red Alert 2, Allied mission 7: "Operation: Deep Sea" (Hawaii).
-- A Lua re-implementation of the original map triggers (ALL07T.MAP). Map, briefing, text and speech are
-- converted from the player's own game files at startup; see ra2-campaign.lua and campaign/ra2/missions.yaml.
--
-- Flow (original trigger names in brackets):
--  1. Pearl Harbor is revealed [Reveal Hawaii, Zone Reveal Hawaii]; EVA shows off the Aegis Cruisers and the
--     Aircraft Carriers [_Intro Step 1-5, Aegis Flashers, Aircraft Carrier Flashers]. A Soviet forward team
--     lands on Niihau [Forward Team].
--  2. Dreadnoughts shell the Allied outpost on Niihau [Niihau Neutralizers Go1 (Easy/Med/Hard), Niihau Softener
--     1a-c]; its defenders fight back and a radar clip plays [Niihau Defenders, Niihau Choppers/GIs/Grizzlies,
--     Niihau Softener 2/3a/3b, Niihau Neutralizers Go3], but the outpost falls [Niihau - Just Die Already].
--     Meanwhile a Soviet fleet raids Pearl Harbor [Pearl Neutralization 1 (Easy/Med/Hard), 2, 3].
--  3. With Niihau's buildings gone Soviet troops land [Niihau Lost, Niihau Invaders 1/2/1a/2a]; with all its
--     forces gone an MCV lands and the fleet takes up patrols [Niihau Captured, Niihau Invaders MCV/MCVa,
--     Niihau Softener 1a2-3b2/22]. Objective: destroy all Soviet forces around Hawaii [Can't See BG1,
--     Objective Statement, Restate Objective (Easy/Medium), Enough with the Objective].
--  4. The Soviet base grows on Niihau (the house's base nodes, incl. a Nuclear Missile Silo that fires when
--     charged) and its AI starts [BG1 Production Start, [AITriggerTypes] by difficulty]: amphibious landings,
--     naval raids, base defence. Paratroopers drop on Oahu [PAttk_Infantrys Enable (Easy/Med/Hard),
--     PAttk_Infantry1-3 Trig, End PAttk Trigs]; a patrol and spare transports appear [BG1 Niihau Patrol Start,
--     Couple Extra Transports]. Five minutes after the base is up, losing its factories makes it sell off and
--     hunt, and its transports head for the player's base [BG1 Firesale Enabler 1/2, BG1 Firesale, Transports
--     Must Die, End Transport Team Creation].
--  5. Soviet landings panic Honolulu's civilians [Honolulu Area Panic, Cultural Cntr Panic, Stop ... Panic];
--     ambient sounds [Play Heavy Surf, Play Light Surf, Play Harbor Birds, Play Urban Murmur, Play Birdsongs].
--  Destroying every Soviet building wins [_Win Occurred, _Win Game Over]; losing everything fails the mission
--  [_Loss Occured, _Loss Game Over].
--
-- Not ported, because they never fire in the original:
--  - [Niihau Neutralizers Go2], [Player Harvesters Start]: disabled and nothing enables them.
--  - [BG1 Hates Player] and the "Make ally/enemy" actions: the converted houses already have these alliances.
--  - TeamType Pearl Paradrop Attack: no trigger uses it.
--  Approximated: [Zone Reveal Hawaii] (a wide reveal), [Can't See BG1] (the outpost's shared view goes with it,
--  no explicit reshroud), [Niihau - Just Die Already] (also kills the tagged GIs). Skipped cosmetic actions:
--  Lock/Unlock input, sidebar tab and cameo flash, camera pans (the camera jumps), Make side cheer.

-- Seconds for the timed triggers.
Schedule = {
	IntroAegis = 10, IntroCarrier = 15, IntroOnline = 23,
	Niihau1 = { easy = 40, normal = 30, hard = 10 }, Pearl1 = { easy = 40, normal = 30, hard = 10 },
	Pearl2 = 12, Pearl3 = 10, NiihauGo3 = 10, JustDie = 135, ObjectiveStatement = 20, Restate = 180,
	RestateEnd = 540, FiresaleEnabler = 300, TransportsMustDie = 51, PAttk1 = 420, PAttk2 = 300, PAttk3 = 720,
	PanicEnd = 60, Win = 5, Loss = 5, NukeCharge = 600
}

-- The Soviet AI ([General] TeamDelays=1500,1000,750 frames): seconds between new teams, attack teams in the
-- field at once; the base is built node by node, BaseBuildRate seconds per 1000 credits of the building.
TeamInterval = { easy = 100, normal = 67, hard = 50 }
MaxAttackTeams = { easy = 1, normal = 2, hard = 3 }
BaseBuildRate = { easy = 40, normal = 30, hard = 24 }

-- The playable area of the converted map (map.yaml Bounds, in MPos): teams from beyond it enter at the edge.
MapBounds = { Left = 5, Top = 26, Right = 171, Bottom = 261 }

-- Original labels used by this mission (the importer exports exactly the quoted names it finds):
-- "MISSION:All07a1" "MISSION:All07a2" "MISSION:All07b" "MISSION:ALL01q" "EVA_EstablishBattlefieldControl"
-- "EVA_BattlefieldControlOnline" "Unit_Eva_Aegis" "Unit_Eva_AircraftCarrier" "Mis_A7_EvaNiihauFallen"
-- "EVA_PrimaryObjectiveAchieved" "CivAllFear" "_Amb_OceanHeavy" "_Amb_OceanLight" "_Amb_BirdsHarbor"
-- "_Amb_UrbanMurmur2" "_Amb_BirdsTemperate2" "_Amb_BirdsTemperate1"

-- The Soviet base on Niihau ([BadGuy1 House] nodes, RA2 cells; the converted map is offset by (8, -168)).
BaseNodes = {
	{ "napowr", 66, 194 }, { "napowr", 62, 194 }, { "nahand", 62, 188 }, { "narefn", 53, 186 }, { "naflak", 76, 188 },
	{ "nalasr", 72, 185 }, { "naflak", 83, 196 }, { "nalasr", 53, 183 }, { "nayard", 65, 204 }, { "napowr", 66, 191 },
	{ "naradr", 76, 197 }, { "nalasr", 61, 183 }, { "naflak", 57, 185 }, { "naweap", 54, 194 }, { "naflak", 48, 187 },
	{ "napowr", 78, 201 }, { "nalasr", 80, 191 }, { "narefn", 47, 189 }, { "naflak", 71, 198 }, { "naflak", 61, 197 },
	{ "napowr", 77, 194 }, { "naflak", 68, 188 }, { "nayard", 48, 201 }, { "napowr", 43, 191 }, { "napowr", 43, 193 },
	{ "natech", 55, 199 }, { "napowr", 48, 194 }, { "namisl", 57, 190 }, { "napowr", 74, 200 }, { "tesla", 62, 191 },
	{ "tesla", 77, 191 }, { "napowr", 78, 199 }, { "tesla", 53, 191 }, { "napowr", 78, 203 }
}
BuildingCost = { napowr = 600, nahand = 500, narefn = 2000, naflak = 1000, nalasr = 500, nayard = 1000, naradr = 1000,
	naweap = 2000, natech = 2000, namisl = 5000, tesla = 1500 }

-- Not counted by "Destroyed (Buildings) All" (RA2 Insignificant=yes).
InsignificantTypes = { camisc01 = true, camisc02 = true, caarmy01 = true, causfgl = true, caairp = true }
InfantryTypes = { e1 = true, engineer = true, jumpjet = true, spy = true, dog = true, ghost = true, tany = true,
	snipe = true, cleg = true, ggi = true, gren = true }
AircraftTypes = { orca = true, shad = true, beag = true }
NavalTypes = { dest = true, aegis = true, carrier = true, lcrf = true, dlph = true }

WorldLoaded = function()
	Allies = Player.GetPlayer("Player")
	BadGuy1 = Player.GetPlayer("BadGuy1")
	Niihau = Player.GetPlayer("Other1")
	Civilians = Player.GetPlayer("Civilian1")
	Honolulu = Player.GetPlayer("Civilian2")
	Neutral = Player.GetPlayer("Neutral")

	RA2.InitPlayer(Allies)
	Difficulty = Difficulty or "normal"
	Busy = { }

	RA2.FocusCamera(RA2.WPos(98))
	SetupIntro()
	SetupNiihau()
	SetupBase()
	SetupPanic()
	SetupAmbience()
	SetupEndgame()
end

-- Helpers ----------------------------------------------------------------------------------------------------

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

-- Up to n free land cells near `center` (nearest first) for helicopters to set down on.
ChopperLandingCells = function(center, n)
	local land = { Clear = true, Road = true, DirtRoad = true, Rough = true, Beach = true, Ore = true, Gems = true }
	local cells = { }
	for r = 0, 6 do
		for dx = -r, r do
			for dy = -r, r do
				if #cells < n and math.max(math.abs(dx), math.abs(dy)) == r then
					local c = CPos.New(center.X + dx * 2, center.Y + dy * 2)
					if InBounds(c) and land[Map.TerrainType(c)]
						and #RA2.ActorsNear(c, 0, function(a) return not a.IsDead and a.HasProperty("StartBuildingRepairs") end) == 0 then
						cells[#cells + 1] = c
					end
				end
			end
		end
	end
	return cells
end

-- RA2 cell (base node, "x,y") to the converted map's cell.
NodeCell = function(x, y) return CPos.New(x + 8, y - 168) end

InBounds = function(cell)
	local u = math.floor((cell.X - cell.Y) / 2)
	local v = cell.X + cell.Y
	return u >= MapBounds.Left and u <= MapBounds.Right and v >= MapBounds.Top and v <= MapBounds.Bottom
end

-- Where a team from waypoint `wp` appears: the waypoint, or the closest map edge (water for ships).
Origin = function(wp, naval)
	local cell = RA2.WP(wp)
	if InBounds(cell) then return cell end
	if naval then
		return Map.ClosestMatchingEdgeCell(cell, function(c) return Map.TerrainType(c) == "Water" end)
	end
	return Map.ClosestEdgeCell(cell)
end

ObjectiveText = function(a, b)
	return RA2.Text(a) .. " " .. RA2.Text(b)
end

-- Target classes of the original team scripts ("Attack ..." quarry types).
Quarry = {
	Any = function(a) return true end,
	Building = function(a) return a.HasProperty("StartBuildingRepairs") end,
	Infantry = function(a) return InfantryTypes[a.Type] == true end,
	Vehicle = function(a) return a.HasProperty("Move") and not InfantryTypes[a.Type] and not AircraftTypes[a.Type] end,
	Harvester = function(a) return a.Type == "cmin" or a.Type == "harv" end,
	Factory = function(a) return Utils.Any({ "gapile", "gaweap", "gaairc", "gayard", "gacnst", "nahand", "naweap", "nacnst", "nayard" }, function(t) return t == a.Type end) end,
	Defense = function(a) return Utils.Any({ "gapill", "nasam", "atesla", "gawall", "nalasr", "tesla", "naflak" }, function(t) return t == a.Type end) end,
	Power = function(a) return a.Type == "gapowr" or a.Type == "napowr" end,
	Garrisoned = function(a) return string.sub(a.Type, 1, 2) == "ca" and a.HasProperty("GarrisonerCount") end,
	Type = function(t) return function(a) return a.Type == t end end
}

TargetsOf = function(owner, filter)
	return Utils.Where(owner.GetActors(), function(a)
		return not a.IsDead and a.IsInWorld and a.HasProperty("Health") and filter(a)
	end)
end

PlayerOwns = function(type, count)
	return #TargetsOf(Allies, Quarry.Type(type)) >= (count or 1)
end

-- A team works through its quarry list like the original scripts: attack-move on the closest target of the
-- first class that exists among `enemy`'s actors (default: the player), then the next, and finally hunt.
TeamAttack = function(units, quarries, via, enemy, onDone)
	enemy = enemy or Allies
	local alive = RA2.Alive(units)
	if #alive == 0 then return end
	Utils.Do(alive, function(u)
		Busy[Key(u)] = true
		Utils.Do(via or { }, function(n) u.AttackMove(RA2.WP(n), 3) end)
	end)
	local lastSeen = { }
	local step
	step = function()
		if MissionOver then return end
		local living = RA2.Alive(units)
		alive = Utils.Where(living, function(u) return u.IsInWorld end)
		if #alive == 0 then
			-- Reinforcements join the world one after another: wait for them.
			if #living > 0 then Trigger.AfterDelay(DateTime.Seconds(1), step) end
			return
		end
		local target
		for _, q in ipairs(quarries) do
			target = Nearest(TargetsOf(enemy, q), alive[1].Location)
			if target then break end
		end
		if not target then
			if onDone then onDone(alive) else Utils.Do(alive, IdleHunt) end
			return
		end
		if Utils.Any(alive, function(u) return Distance(u, target.Location) <= 10 end) then Spot(alive[1].Owner, target.Location) end
		Utils.Do(alive, function(u)
			if not u.IsIdle then return end
			local dx, dy = u.Location.X - target.Location.X, u.Location.Y - target.Location.Y
			local k = Key(u)
			if math.abs(dx) + math.abs(dy) <= 8 and u.HasProperty("Attack") then
				u.Attack(target, true, true)
			elseif lastSeen[k] and lastSeen[k].X == u.Location.X and lastSeen[k].Y == u.Location.Y and u.HasProperty("Hunt") then
				u.Hunt()
			else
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

-- "Attack Waypoint": each listed waypoint's structure in turn (whatever stands nearest to it), then `after`.
AttackWaypoints = function(units, wps, enemy, after)
	local i = 0
	local nextTarget
	nextTarget = function()
		local alive = RA2.Alive(units)
		if #alive == 0 or MissionOver then return end
		i = i + 1
		local wp = wps[i]
		if not wp then
			if after then after(alive) end
			return
		end
		local target
		if type(wp) == "function" then
			target = wp(alive)
		elseif type(wp) == "string" then
			-- "Attack enemy structure" of a type: the nearest one.
			target = Nearest(TargetsOf(enemy, Quarry.Type(wp)), alive[1].Location)
		else
			target = Nearest(TargetsOf(enemy, Quarry.Any), RA2.WP(wp))
			if target and Distance(target, RA2.WP(wp)) > 3 then target = nil end
		end
		if not target then
			nextTarget()
			return
		end
		-- (Computer players can't attack what they can't see.)
		local camera = Actor.Create("camera.6c0", true, { Owner = alive[1].Owner, Location = target.Location })
		Utils.Do(alive, function(u) if u.HasProperty("Attack") then u.Attack(target, true, true) end end)
		local waited = 0
		local wait
		wait = function()
			waited = waited + 2
			if target.IsDead or #RA2.Alive(units) == 0 or waited > 120 then
				camera.Destroy()
				nextTarget()
				return
			end
			-- Re-issue the attack to anyone who dropped it.
			Utils.Do(RA2.Alive(units), function(u) if u.IsIdle and u.HasProperty("Attack") then u.Attack(target, true, true) end end)
			Trigger.AfterDelay(DateTime.Seconds(2), wait)
		end
		Trigger.AfterDelay(DateTime.Seconds(2), wait)
	end
	nextTarget()
end

-- One target after another (the nearest accepted by `filter`) until none is left, then `after`.
AttackRemaining = function(units, enemy, filter, after)
	local picks = { }
	for i = 1, 40 do
		picks[i] = function(alive) return Nearest(TargetsOf(enemy, filter), alive[1].Location) end
	end
	AttackWaypoints(units, picks, enemy, after)
end

NiihauStructure = function(a) return a.HasProperty("StartBuildingRepairs") and not InsignificantTypes[a.Type] end

-- Engineer teams capture their target building (Lua can't issue the capture order, so it changes hands when
-- an Engineer reaches it).
TeamCapture = function(units, quarries, enemy)
	enemy = enemy or Allies
	local engineers = Utils.Where(units, function(u) return u.Type == "engineer" end)
	local escort = Utils.Where(units, function(u) return u.Type ~= "engineer" end)
	if #escort > 0 then TeamAttack(escort, quarries) end
	Utils.Do(engineers, function(e)
		Busy[Key(e)] = true
		local target
		local step
		step = function()
			if e.IsDead or MissionOver then return end
			if not target or target.IsDead or target.Owner ~= enemy then
				target = nil
				for _, q in ipairs(quarries) do
					target = Nearest(TargetsOf(enemy, function(a) return Quarry.Building(a) and q(a) end), e.Location)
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

-- Patrol along waypoints, guarding `wait` seconds at each ("Patrol to waypoint" + "Guard area").
TeamPatrol = function(units, wps, wait, loop)
	local route = { }
	Utils.Do(wps, function(n) route[#route + 1] = RA2.WP(n) end)
	Utils.Do(RA2.Alive(units), function(u)
		Busy[Key(u)] = true
		if loop then
			u.Patrol(route, true, DateTime.Seconds(wait or 8))
		else
			Utils.Do(route, function(c)
				u.AttackMove(c, 3)
				u.Wait(DateTime.Seconds(wait or 8))
			end)
		end
	end)
end

-- "Reinforcement (team)": a new team appears at its origin waypoint.
SpawnTeam = function(owner, types, wp, naval)
	local units = Reinforcements.Reinforce(owner, types, { Origin(wp, naval) }, 5)
	Utils.Do(units, function(u) Busy[Key(u)] = true end)
	return units
end

-- "Create Team": the house's idle units of the team's types join it (closest to `cell` first).
Recruit = function(owner, types, cell, anyone)
	local team = { }
	Utils.Do(types, function(t)
		local candidates = Utils.Where(owner.GetActorsByType(t), function(a)
			return not a.IsDead and a.IsInWorld and (anyone or not Busy[Key(a)])
		end)
		local pick = Nearest(Utils.Where(candidates, function(a)
			return not Utils.Any(team, function(m) return Key(m) == Key(a) end)
		end), cell)
		if pick then
			Busy[Key(pick)] = true
			team[#team + 1] = pick
		end
	end)
	return team
end

-- "Discovered by player"/"Entered by": fn() once a player unit comes within `range` cells of `cell`.
OnNear = function(cell, range, owner, fn)
	local check
	check = function()
		if #RA2.ActorsNear(cell, range, function(a) return a.Owner == owner and a.HasProperty("Move") end) > 0 then
			fn()
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), check)
	end
	check()
end

-- Scripted production at the house's factories (ignores the tech tree, like RA2's AI teams).
FactoryOf = {
	htnk = "naweap", htk = "naweap", v3 = "naweap", dron = "naweap", smcv = "naweap",
	dred = "nayard", hyd = "nayard", sub = "nayard", sapc = "nayard"
}
FactoryFor = function(t) return FactoryOf[t] or "nahand" end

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

-- 1. Intro ------------------------------------------------------------------------------------------------

-- [Reveal Hawaii], [Zone Reveal Hawaii], [_Intro Step 1-5], [Forward Team]
SetupIntro = function()
	Utils.Do({ 1, 2, 3, 4, 5, 95 }, function(n) RA2.Reveal(n) end)
	Utils.Do({ 6, 7, 9 }, function(n) RA2.Reveal(n, "a07.zonereveal") end)
	RA2.Speech("EVA_EstablishBattlefieldControl")

	-- Forward Team: the three Conscripts by the Sentry Gun. Their script attacks a building type that isn't on
	-- the map (CACHIG06), so they hold their ground.
	ForwardTeam = Recruit(BadGuy1, { "e2", "e2", "e2" }, CPos.New(100, 38))
	TeamGuard(ForwardTeam, CPos.New(100, 38))

	Trigger.AfterDelay(DateTime.Seconds(Schedule.IntroAegis), function()
		Camera.Position = RA2.WPos(100)
		RA2.Flash(Allies.GetActorsByType("aegis"))
		RA2.Speech("Unit_Eva_Aegis")
		Trigger.AfterDelay(DateTime.Seconds(Schedule.IntroCarrier), function()
			Camera.Position = RA2.WPos(38)
			RA2.Flash(Allies.GetActorsByType("carrier"))
			RA2.Speech("Unit_Eva_AircraftCarrier")
			Trigger.AfterDelay(DateTime.Seconds(Schedule.IntroOnline), function()
				IntroDone = true
				Camera.Position = RA2.WPos(98)
				RA2.Speech("EVA_BattlefieldControlOnline")
				RA2.Message("MISSION:ALL01q")
				Trigger.AfterDelay(DateTime.Seconds(Schedule.Niihau1[Difficulty]), NiihauNeutralizers)
				Trigger.AfterDelay(DateTime.Seconds(Schedule.Pearl1[Difficulty]), PearlNeutralization)
			end)
		end)
	end)
end

-- 2. Niihau --------------------------------------------------------------------------------------------------

-- [Niihau Neutralizers Go1 (Easy/Med/Hard)]: Niihau Softener 1a-c, two Dreadnoughts each, shell the outpost's
-- defences at their waypoints (1c also its oil drums), then guard the area: like RA2's Guard Area they keep
-- shelling what is left of the outpost.
NiihauNeutralizers = function()
	if NiihauShelled then return end
	NiihauShelled = true
	Softeners = { }
	local teams = {
		{ From = 10, Via = 14, Targets = { 48, 50, 56, 54, 52 } },
		{ From = 96, Via = 15, Targets = { 53, 50, 56, 51 } },
		{ From = 97, Via = 16, Targets = { 48, "camisc01", "camisc01", 56, 55, 51 } }
	}
	Utils.Do(teams, function(t)
		local dreads = SpawnTeam(BadGuy1, { "dred", "dred" }, t.From, true)
		Utils.Do(dreads, function(d)
			Softeners[#Softeners + 1] = d
			d.Move(RA2.WP(t.Via), 3)
		end)
		Trigger.AfterDelay(DateTime.Seconds(5), function()
			AttackWaypoints(dreads, t.Targets, Niihau, function(alive)
				AttackRemaining(alive, Niihau, NiihauStructure, function(rest) TeamGuard(rest, RA2.WP(t.Via)) end)
			end)
		end)
	end)
end

-- [Niihau Defenders], [Niihau - Just Die Already], [Niihau Neutralizers Go3], [Niihau Lost], [Niihau Captured],
-- [Can't See BG1], [Objective Statement], [Restate Objective], [Enough with the Objective]
SetupNiihau = function()
	local patriots = RA2.Tagged("Niihau Defenders")
	Utils.Do(patriots, function(p)
		Trigger.OnDamaged(p, function()
			if NiihauDefending then return end
			NiihauDefending = true
			NiihauDefenders()
		end)
	end)

	NiihauBuildings = Utils.Where(Niihau.GetActors(), function(a)
		return a.HasProperty("StartBuildingRepairs") and not InsignificantTypes[a.Type]
	end)
	Trigger.OnAllKilledOrCaptured(NiihauBuildings, NiihauLost)

	local everything = Utils.Where(Niihau.GetActors(), function(a) return a.HasProperty("Health") and not InsignificantTypes[a.Type] end)
	Trigger.OnAllKilledOrCaptured(everything, NiihauCaptured)
end

NiihauDefenders = function()
	-- Niihau Choppers (attack vehicles), Niihau GIs (to wp R, deploy), Niihau Grizzlies (to wp R).
	-- (Their script is only "Attack vehicles": with none left they hold their position.)
	NiihauChoppers = Recruit(Niihau, { "shad", "shad", "shad", "shad" }, RA2.WP(0), true)
	local hunt
	hunt = function()
		local alive = RA2.Alive(NiihauChoppers)
		if #alive == 0 or MissionOver then return end
		-- (Submerged submarines can't be targeted: the helicopters would hover over them forever.)
		ChopperSkip = ChopperSkip or { }
		local target = Nearest(TargetsOf(BadGuy1, function(a)
			return Quarry.Vehicle(a) and a.Type ~= "sub" and not ChopperSkip[tostring(a)]
		end), alive[1].Location)
		-- (Computer players can't attack what they can't see: without a look at the target the helicopters
		-- hovered over Niihau for good, and Niihau never counted as taken [Niihau Captured]. They keep a look at
		-- it while they hunt it; one they haven't hurt in 20 s is out of their reach and dropped.)
		if target and (not ChopperTarget or ChopperTarget.IsDead or not ChopperTarget.IsInWorld) then
			ChopperTarget, ChopperTargetHP, ChopperTargetSince = target, target.Health, DateTime.GameTime
			ChoppersLandedAt = nil
			Spot(Niihau, target.Location)
			Utils.Do(alive, function(c)
				c.Stop()
				c.Attack(target, true, true)
			end)
		elseif ChopperTarget and not ChopperTarget.IsDead then
			if ChopperTarget.Health < ChopperTargetHP then
				ChopperTargetHP, ChopperTargetSince = ChopperTarget.Health, DateTime.GameTime
			end
			if DateTime.GameTime - ChopperTargetSince > DateTime.Seconds(20) then
				ChopperSkip[tostring(ChopperTarget)] = true
				ChopperTarget = nil
			else
				Spot(Niihau, ChopperTarget.Location)
				Utils.Do(alive, function(c) if c.IsIdle then c.Attack(ChopperTarget, true, true) end end)
			end
		elseif not target and (not ChopperTarget or ChopperTarget.IsDead)
			and (not ChoppersLandedAt or DateTime.GameTime - ChoppersLandedAt > DateTime.Seconds(20)) then
			-- (RA2 helicopters with nothing left to do land, and the island's invaders then shoot them on the
			-- ground; OpenRA's hover in place for good, out of reach of everything but flak, and [Niihau Captured]
			-- never fired (Hard balance runs). With no vehicle left to attack they land by waypoint R, on the
			-- invaders' patrol route, re-ordered every 20 s as an auto-targeted attack lifts them off again.)
			ChoppersLandedAt = DateTime.GameTime
			local spots = ChopperLandingCells(RA2.WP(18), #alive)
			for i, c in ipairs(alive) do
				if spots[i] then
					c.Stop()
					c.LandOnGround(spots[i])
				end
			end
		end
		Trigger.AfterDelay(DateTime.Seconds(4), hunt)
	end
	hunt()
	local gis = Recruit(Niihau, { "e1", "e1", "e1", "e1", "e1", "e1" }, RA2.WP(17), true)
	Utils.Do(gis, function(g)
		g.Move(RA2.WP(18), 3)
		g.CallFunc(function() if g.HasProperty("Deploy") then g.Deploy() end end)
	end)
	local grizzlies = Recruit(Niihau, { "mtnk", "mtnk" }, RA2.WP(18), true)
	TeamGuard(grizzlies, RA2.WP(18))
	RA2.RadarMovie("a07_p01e.bik")

	Trigger.AfterDelay(DateTime.Seconds(Schedule.JustDie), function()
		JustDied = true
		Utils.Do(RA2.Tagged("Niihau - Just Die Already"), function(a)
			if not a.IsDead and a.Owner == Niihau then a.Kill() end
		end)
	end)

	-- Niihau Softener 2: three Sea Scorpions patrol around the island; then two subs [Go3].
	SoftenerScorpions = SpawnTeam(BadGuy1, { "hyd", "hyd", "hyd" }, 10, true)
	TeamPatrol(SoftenerScorpions, { 11, 19, 20, 21, 20 }, 12, true)
	Trigger.AfterDelay(DateTime.Seconds(Schedule.NiihauGo3), function()
		SoftenerSubs = { }
		Utils.Do({ 12, 13 }, function(wp)
			local sub = SpawnTeam(BadGuy1, { "sub" }, 10, true)
			TeamPatrol(sub, { wp }, 8)
			SoftenerSubs[#SoftenerSubs + 1] = sub[1]
		end)
	end)
end

-- Niihau Invaders 1/2: an Armored Transport with eight Conscripts and one with two Rhinos land; the troops then
-- patrol the island (Invaders 1a/2a).
NiihauLost = function()
	if NiihauFell then return end
	NiihauFell = true
	Landing(BadGuy1, { "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2" }, 10, 22, function(troops)
		NiihauInvaders1 = troops
		TeamPatrol(troops, { 18, 57, 24 }, 6)
	end, nil, 87)
	Landing(BadGuy1, { "htnk", "htnk" }, 10, 23, function(troops)
		NiihauInvaders2 = troops
		TeamPatrol(troops, { 57, 18, 25 }, 8)
	end, nil, 88)
end

-- An Armored Transport arrives from `from` with `cargo`, drives to `to` and unloads; then fn(troops), and the
-- transport moves on to waypoint `away` (if given).
Landing = function(owner, cargo, from, to, fn, via, away)
	local path = { Origin(from, true) }
	Utils.Do(via or { }, function(n) path[#path + 1] = RA2.WP(n) end)
	path[#path + 1] = RA2.WP(to)
	local result = Reinforcements.ReinforceWithTransport(owner, "sapc", cargo, path, nil, function(transport, passengers)
		transport.UnloadPassengers()
		transport.CallFunc(function()
			Utils.Do(passengers, function(p) Busy[Key(p)] = true end)
			-- Unloaded passengers join the world at the end of the frame: give them orders a moment later.
			Trigger.AfterDelay(DateTime.Seconds(1), function() fn(RA2.Alive(passengers)) end)
		end)
		if away then transport.Move(RA2.WP(away), 2) end
	end)
	Busy[Key(result[1])] = true
	return result
end

NiihauCaptured = function()
	if NiihauTaken then return end
	NiihauTaken = true
	NiihauLost()

	-- "Destroy Team" only disbands the softeners; they are recruited into patrols: 1a2-1c2 (Dreadnoughts),
	-- 3a2/3b2 (subs), 22 (Sea Scorpions).
	Trigger.AfterDelay(DateTime.Seconds(2), function()
		Utils.Do(RA2.Alive(Softeners or { }), function(u) u.Stop() end)
		local patrols = { { "dred", 29 }, { "dred", 28 }, { "dred", 30 } }
		Utils.Do(patrols, function(p)
			local team = Recruit(BadGuy1, { p[1], p[1] }, RA2.WP(p[2]), true)
			TeamPatrol(team, { p[2] }, 8)
		end)
		Utils.Do({ 31, 32 }, function(wp)
			TeamPatrol(Recruit(BadGuy1, { "sub" }, RA2.WP(wp), true), { wp }, 8)
		end)
		local scorpions = Recruit(BadGuy1, { "hyd", "hyd", "hyd" }, RA2.WP(33), true)
		TeamPatrol(scorpions, { 33, 34, 35, 34 }, 8, true)
	end)

	-- Niihau Invaders MCV / MCVa: the MCV lands and deploys at wp A.
	Landing(BadGuy1, { "smcv" }, 10, 49, function(units)
		local mcv = units[1]
		if not mcv or mcv.IsDead then return end
		SovietMCV = mcv
		DeployMCV(mcv, RA2.WP(0))
	end, { 19 })

	-- [Can't See BG1] -> [Objective Statement] (the outpost's view of the island goes with it).
	Trigger.AfterDelay(DateTime.Seconds(Schedule.ObjectiveStatement), function()
		if MissionOver then return end
		AnnounceObjective()
		RA2.Ping(18, HSLColor.Red)
		RA2.Speech("Mis_A7_EvaNiihauFallen")
		if Difficulty ~= "hard" then
			local stopAt = DateTime.GameTime + DateTime.Seconds(Schedule.Restate + Schedule.RestateEnd)
			RA2.Every(Schedule.Restate, function()
				RA2.Ping(18, HSLColor.Red)
				RA2.Message("MISSION:All07a1")
				RA2.Message("MISSION:All07a2")
			end, function() return MissionOver or DateTime.GameTime > stopAt end)
		end
	end)
end

-- "Move to waypoint" + "Deploy": if the site is blocked the MCV tries cells around it, and as a last resort the
-- yard unpacks where the MCV stands (RA2's AI always gets its yard down).
DeployMCV = function(mcv, cell)
	local offsets = { { 0, 0 }, { 3, 0 }, { 0, 3 }, { -3, 0 }, { 0, -3 }, { 3, 3 }, { -3, -3 } }
	local attempt = 0
	local try
	try = function()
		if mcv.IsDead then return end
		if not mcv.IsInWorld then
			Trigger.AfterDelay(DateTime.Seconds(1), try)
			return
		end
		attempt = attempt + 1
		local o = offsets[attempt]
		if not o then
			local at = mcv.Location
			mcv.Destroy()
			Actor.Create("nacnst", true, { Owner = BadGuy1, Location = CPos.New(at.X - 1, at.Y - 1) })
			return
		end
		mcv.Stop()
		mcv.Move(CPos.New(cell.X + o[1], cell.Y + o[2]), 1)
		mcv.CallFunc(function() mcv.Deploy() end)
		Trigger.AfterDelay(DateTime.Seconds(15), try)
	end
	try()
end

AnnounceObjective = function()
	if not SovietObjective then
		SovietObjective = Allies.AddPrimaryObjective(ObjectiveText("MISSION:All07a1", "MISSION:All07a2"))
	end
	RA2.Message("MISSION:All07a1")
	RA2.Message("MISSION:All07a2")
end

-- 3. Pearl Harbor raid -------------------------------------------------------------------------------------

-- [Pearl Neutralization 1 (Easy/Med/Hard)], [2], [3]: Pearl Attack Fleet 1a-c (subs), 3a-c (Sea Scorpions),
-- 2a/2b (Dreadnoughts). (Started from the intro.)
PearlNeutralization = function()
	if PearlRaided then return end
	PearlRaided = true
	RA2.Message("MISSION:All07b", HSLColor.Red)
	PearlFleet = { }
	local add = function(units) Utils.Do(units, function(u) PearlFleet[#PearlFleet + 1] = u end) end

	-- 1a/1b: patrol to wp5 and on, then attack vehicles; 1c: wp5 and guard.
	Utils.Do({ { 37 }, { 38 }, { } }, function(route)
		local sub = SpawnTeam(BadGuy1, { "sub" }, 26, true)
		add(sub)
		local wps = { 5 }
		Utils.Do(route, function(n) wps[#wps + 1] = n end)
		TeamPatrol(sub, wps, 2)
		if #route > 0 then
			Trigger.AfterDelay(DateTime.Seconds(40), function() TeamAttack(sub, { Quarry.Vehicle, Quarry.Any }) end)
		end
	end)

	Trigger.AfterDelay(DateTime.Seconds(Schedule.Pearl2), function()
		local fleets = { { 27, { 40 } }, { 59, { 41 } }, { 26, { 5, 38 } } }
		Utils.Do(fleets, function(f)
			local scorpions = SpawnTeam(BadGuy1, { "hyd", "hyd" }, f[1], true)
			add(scorpions)
			TeamPatrol(scorpions, f[2], 8)
		end)
		Trigger.AfterDelay(DateTime.Seconds(Schedule.Pearl3), function()
			local d1 = SpawnTeam(BadGuy1, { "dred" }, 27, true)
			local d2 = SpawnTeam(BadGuy1, { "dred" }, 59, true)
			add(d1)
			add(d2)
			Utils.Do(d1, function(d) d.Move(RA2.WP(42), 3) end)
			Utils.Do(d2, function(d) d.Move(RA2.WP(43), 3) end)
			Trigger.AfterDelay(DateTime.Seconds(20), function()
				AttackWaypoints(d1, { 45 }, Allies, function(alive)
					TeamAttack(alive, { Quarry.Type("gaweap"), Quarry.Defense, Quarry.Vehicle, Quarry.Building, Quarry.Any })
				end)
				AttackWaypoints(d2, { 44 }, Allies, function(alive)
					TeamAttack(alive, { Quarry.Type("gayard"), Quarry.Type("gaairc"), Quarry.Vehicle, Quarry.Building, Quarry.Any })
				end)
			end)
		end)
	end)
end

-- 4. The Soviet base ---------------------------------------------------------------------------------------

SetupBase = function()
	local wait
	wait = function()
		if #BadGuy1.GetActorsByType("nacnst") > 0 then
			BaseFounded()
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), wait)
	end
	wait()
end

-- [BG1 Production Start], [Couple Extra Transports], [BG1 Firesale Enabler 1], [PAttk_Infantrys Enable (Hard)]
BaseFounded = function()
	if BaseStarted or MissionOver then return end
	BaseStarted = true
	BuildBase()
	StartAI()

	-- Extra Transport 1-3: spare Armored Transports for the landings.
	SpareTransports = { }
	Utils.Do({ 93, 90, 89 }, function(wp)
		local t = SpawnTeam(BadGuy1, { "sapc" }, 10, true)
		Utils.Do(t, function(u)
			u.Move(RA2.WP(wp), 2)
			SpareTransports[#SpareTransports + 1] = u
			Busy[Key(u)] = nil
		end)
	end)

	Trigger.AfterDelay(DateTime.Seconds(Schedule.FiresaleEnabler), function() FiresaleArmed = true end)

	-- [PAttk_Infantrys Enable]: Hard at once, Normal with the Barracks, Easy with the Refinery. The Refinery also
	-- brings [BG1 Niihau Patrol Start].
	local enable = { hard = "nacnst", normal = "nahand", easy = "narefn" }
	RA2.OnOwned({ enable[Difficulty] }, EnableParadrops, BadGuy1)
	RA2.OnOwned({ "narefn" }, function()
		if MissionOver then return end
		NiihauPatrol = SpawnTeam(BadGuy1, { "e2", "e2", "e2", "e2", "e2", "shk", "dog", "dog" }, 57)
		TeamPatrol(NiihauPatrol, { 89, 23, 47, 92, 91, 25, 88 }, 10, true)
	end, BadGuy1)
end

-- The base nodes are built one after another (and rebuilt when lost) while a Construction Yard stands.
BuildBase = function()
	BaseBuilt = 0
	NodeActors = { }
	local step
	step = function()
		if MissionOver then return end
		local yard = BadGuy1.GetActorsByType("nacnst")[1]
		if not yard then
			Trigger.AfterDelay(DateTime.Seconds(5), step)
			return
		end
		local missing
		for i, n in ipairs(BaseNodes) do
			local cell = NodeCell(n[2], n[3])
			local built = NodeActors[i]
			local present = (built and not built.IsDead and built.Owner == BadGuy1)
				or #RA2.ActorsNear(cell, 0, function(a) return a.Type == n[1] and a.Owner == BadGuy1 end) > 0
			if not present then
				missing = { Index = i, Type = n[1], Cell = cell }
				break
			end
		end
		BaseComplete = missing == nil
		if not missing then
			Trigger.AfterDelay(DateTime.Seconds(10), step)
			return
		end
		local seconds = math.max(5, math.floor(BuildingCost[missing.Type] * BaseBuildRate[Difficulty] / 1000))
		Trigger.AfterDelay(DateTime.Seconds(seconds), function()
			if MissionOver or #BadGuy1.GetActorsByType("nacnst") == 0 then
				step()
				return
			end
			local b = Actor.Create(missing.Type, true, { Owner = BadGuy1, Location = missing.Cell })
			BaseBuilt = BaseBuilt + 1
			NodeActors[missing.Index] = b
			BaseLog = BaseLog or { }
			BaseLog[#BaseLog + 1] = missing.Index .. ":" .. missing.Type
			OnStructureBuilt(b)
			step()
		end)
	end
	step()
end

OnStructureBuilt = function(b)
	if b.Type == "namisl" then ArmNuke(b) end
end

-- The AI fires its Nuclear Missile Silo whenever it has charged, at the player's base.
ArmNuke = function(silo)
	Trigger.AfterDelay(DateTime.Seconds(Schedule.NukeCharge), function()
		if silo.IsDead or silo.Owner ~= BadGuy1 or MissionOver then return end
		local target = Nearest(TargetsOf(Allies, Quarry.Type("gacnst")), RA2.WP(98))
			or Nearest(TargetsOf(Allies, Quarry.Factory), RA2.WP(98))
			or Nearest(TargetsOf(Allies, Quarry.Building), RA2.WP(98))
		if target then
			NukesFired = (NukesFired or 0) + 1
			silo.ActivateNukePower(target.Location)
		end
		ArmNuke(silo)
	end)
end

-- [PAttk_Infantry1-3 Trig], [End PAttk Trigs]: paratroopers on Oahu.
EnableParadrops = function()
	if ParadropsEnabled or MissionOver then return end
	ParadropsEnabled = true
	local active = function() return not MissionOver and not BaseDestroyed end
	local drops = {
		{ Units = { "e2", "e2", "e2", "e2", "e2", "shk", "shk" }, Wp = 66, Via = 6, Every = Schedule.PAttk1, Now = true,
			Targets = { Quarry.Type("gapowr"), Quarry.Infantry, Quarry.Vehicle, Quarry.Any } },
		{ Units = { "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2" }, Wp = 65, Via = 8, Every = Schedule.PAttk2, Now = true,
			Targets = { Quarry.Garrisoned, Quarry.Infantry, Quarry.Any } },
		{ Units = { "flakt", "flakt", "shk", "shk", "engineer", "engineer" }, Wp = 98, Via = 98, Every = Schedule.PAttk3, Hard = true,
			Targets = { Quarry.Type("garefn"), Quarry.Type("gacnst"), Quarry.Type("gaweap"), Quarry.Building }, Capture = true }
	}
	Utils.Do(drops, function(d)
		if d.Hard and Difficulty == "easy" then return end
		local drop = function()
			if not active() then return end
			Paradrops = (Paradrops or 0) + 1
			local landed = { }
			local started = false
			local go = function()
				if started or #landed == 0 then return end
				started = true
				if d.Capture then TeamCapture(landed, d.Targets) else TeamAttack(landed, d.Targets, { d.Via }) end
			end
			local units = RA2.Paradrop(BadGuy1, d.Units, RA2.WP(d.Wp), function(u)
				landed[#landed + 1] = u
				if #landed == #d.Units then go() end
			end)
			-- (If the plane is shot down on the way, whoever made it goes anyway.)
			Trigger.AfterDelay(DateTime.Seconds(60), go)
			Utils.Do(units, function(u) Busy[Key(u)] = true end)
		end
		if d.Now then drop() end
		RA2.Every(d.Every, drop, function() return not active() end)
	end)
end

-- The AI teams [AITriggerTypes]. Diff = enabled on Easy/Normal/Hard; Weight = the starting weight; Cond = the
-- original condition. Def = base defence (area guard at home, one of each kind at a time); Naval = guards the
-- waters by wp68; Land = an amphibious landing (the Armored Transport carries the rest to `Land`); Pair = the
-- second team created with it.
SetupTeams = function()
	local Q = Quarry
	local owns = function(t, n) return function() return PlayerOwns(t, n) end end
	local fewer = function(t, n) return function() return not PlayerOwns(t, n) end end
	local all = { easy = true, normal = true, hard = true }
	local nh = { normal = true, hard = true }
	local h = { hard = true }

	Teams = {
		{ Name = "LDEF_Carrier", Def = true, Units = { "v3", "flakt", "flakt" }, Weight = 50, Diff = all, Cond = owns("carrier", 2) },
		{ Name = "LDEF_Destroyer", Def = true, Units = { "v3" }, Weight = 50, Diff = all, Cond = owns("dest", 4) },
		{ Name = "LDEF_GI2", Def = true, Units = { "e2", "e2", "e2", "e2", "e2", "shk", "shk" }, Weight = 50, Diff = all, Cond = fewer("e1", 6) },
		{ Name = "LDEF_GI1", Def = true, Units = { "e2", "e2", "e2", "e2", "e2", "dog", "flakt" }, Weight = 50, Diff = all, Cond = owns("e1", 6) },
		{ Name = "LDEF_Engineer2", Def = true, Units = { "e2", "e2", "e2", "dog", "dog" }, Weight = 50, Diff = all, Cond = owns("engineer", 4) },
		{ Name = "LDEF_Engineer1", Def = true, Units = { "e2", "e2", "e2", "e2" }, Weight = 40, Diff = all, Cond = fewer("engineer", 4) },
		{ Name = "LDEF_Spy", Def = true, Units = { "dog", "dog", "dog", "dog", "e2", "e2", "e2", "e2", "e2", "e2" }, Weight = 60, Diff = all, Cond = owns("spy", 1) },
		{ Name = "LDEF_AirAttk2", Def = true, Units = { "htk", "htk", "htk", "flakt", "flakt" }, Weight = 50, Diff = all, Cond = owns("orca", 4) },
		{ Name = "LDEF_Rocketeer", Def = true, Units = { "flakt", "flakt", "flakt" }, Weight = 50, Diff = all, Cond = owns("jumpjet", 3) },
		{ Name = "LDEF_Intruder", Def = true, Units = { "htk", "htk" }, Weight = 50, Diff = all, Cond = fewer("orca", 4) },
		{ Name = "LDEF_IFV", Def = true, Units = { "flakt", "flakt", "shk" }, Weight = 50, Diff = all, Cond = owns("fv", 2) },
		{ Name = "LDEF_Grizzly", Def = true, Units = { "dron", "dron", "shk", "shk", "shk" }, Weight = 50, Diff = all, Cond = owns("mtnk", 3) },
		{ Name = "LDEF_AirAttk1", Def = true, Units = { "flakt", "flakt", "flakt", "flakt", "htk", "htk" }, Weight = 50, Diff = all, Cond = owns("carrier", 1) },
		{ Name = "WDEF_Lander", Naval = true, Units = { "sub", "hyd", "hyd" }, Weight = 50, Diff = all, Cond = owns("lcrf", 1) },
		{ Name = "WDEF_Destroyers2", Naval = true, Units = { "sub", "sub" }, Weight = 40, Diff = all, Cond = owns("dest", 1) },
		{ Name = "WDEF_Destroyers1", Naval = true, Units = { "sub", "sub", "sub", "hyd", "hyd" }, Weight = 50, Diff = all, Cond = owns("dest", 3) },
		{ Name = "WDEF_Aegis", Naval = true, Units = { "hyd", "hyd" }, Weight = 40, Diff = all, Cond = owns("aegis", 2) },
		{ Name = "WDEF_Carriers", Naval = true, Units = { "hyd", "hyd", "hyd", "sub", "sub" }, Weight = 50, Diff = all,
			Cond = function() return #TargetsOf(Allies, Quarry.Type("carrier")) == 3 end },

		{ Name = "WAttk_Subs", Units = { "sub", "sub", "sub" }, Weight = 50, Diff = all, Cond = owns("gayard", 1), Targets = { Q.Any } },
		{ Name = "WAttk_Scorpions", Units = { "hyd", "hyd", "hyd", "hyd" }, Weight = 50, Diff = all, Cond = owns("gayard", 1), Targets = { Q.Vehicle, Q.Any } },
		{ Name = "WAttk_Dreadnought1", Units = { "dred", "dred", "hyd", "hyd" }, Weight = 40, Diff = h, Cond = owns("gapowr", 3),
			Targets = { Q.Power, Q.Factory, Q.Any } },
		{ Name = "WAttk_Dreadnought2", Units = { "dred", "dred", "hyd", "hyd" }, Weight = 40, Diff = h, Cond = owns("gapile", 1),
			Targets = { Q.Type("gapile"), Q.Defense, Q.Factory, Q.Any } },
		{ Name = "WAttk_Hard1", Units = { "dred", "dred", "hyd", "hyd", "hyd", "hyd", "sub", "sub", "sub" }, Weight = 40, Diff = h, Cond = owns("gayard", 1),
			Targets = { Q.Type("gayard"), Q.Vehicle, Q.Factory, Q.Any } },
		{ Name = "WAttk_Hard2", Units = { "hyd", "hyd", "hyd", "hyd", "sub", "sub", "sub", "sub" }, Weight = 50, Diff = h, Cond = owns("gayard", 1),
			Targets = { Q.Type("gayard"), Q.Vehicle, Q.Any } },

		{ Name = "IAttk_Rhino1", Units = { "htnk", "htnk" }, Land = 61, Weight = 50, Diff = all, Cond = owns("gaweap", 1), Pair = "IAttk_Infantry1",
			Targets = { Q.Type("gapowr"), Q.Vehicle, Q.Infantry, Q.Any } },
		{ Name = "IAttk_Rhino2", Units = { "htnk", "htnk" }, Land = 60, Weight = 50, Diff = all, Cond = owns("garefn", 1), Pair = "IAttk_Infantry2",
			Targets = { Q.Type("garefn"), Q.Harvester, Q.Any } },
		{ Name = "IAttk_Rhino3", Units = { "htnk", "htnk" }, Land = 64, Weight = 50, Diff = all, Cond = owns("gapile", 1), Pair = "PAttk_Infantry3",
			Targets = { Q.Type("gapowr"), Q.Vehicle, Q.Defense, Q.Any } },
		{ Name = "IAttk_Infantry3", Units = { "dog", "dog", "dog", "e2", "e2", "e2", "e2", "e2" }, Land = 61, Weight = 50, Diff = all, Cond = owns("e1", 3),
			Pair = "IAttk_Rhino3", Targets = { Q.Infantry, Q.Any } },
		{ Name = "IAttk_Infantry2", Units = { "e2", "e2", "e2", "e2", "e2", "shk", "shk", "shk" }, Land = 62, Weight = 50, Diff = all, Cond = owns("cmin", 1),
			Pair = "IAttk_Rhino2", Targets = { Q.Harvester, Q.Infantry, Q.Any } },
		{ Name = "IAttk_Infantry1", Units = { "e2", "e2", "e2", "e2", "e2", "flakt", "flakt", "flakt" }, Land = 63, Weight = 50, Diff = all, Cond = owns("gapile", 1),
			Pair = "IAttk_Rhino1", Targets = { Q.Infantry, Q.Any } },
		{ Name = "IAttk_V31", Units = { "v3", "shk", "shk", "flakt", "flakt" }, Land = 63, Weight = 50, Diff = all, Cond = owns("gapill", 1), Pair = "IAttk_V32",
			Targets = { Q.Defense, Q.Factory, Q.Any } },
		{ Name = "IAttk_V32", Units = { "v3", "shk", "shk", "flakt", "flakt" }, Land = 64, Weight = 40, Diff = all, Cond = owns("gayard", 1), Pair = "IAttk_V31",
			Targets = { Q.Type("gayard"), Q.Power, Q.Any } },
		{ Name = "IAttk_V33", Units = { "flakt", "flakt", "dron", "dron", "v3" }, Land = 61, Weight = 50, Diff = all, Cond = owns("gapile", 1), Pair = "IAttk_V34",
			Targets = { Q.Any } },
		{ Name = "IAttk_V34", Units = { "flakt", "flakt", "dron", "dron", "v3" }, Land = 62, Weight = 50, Diff = all, Cond = owns("atesla", 1), Pair = "IAttk_V33",
			Targets = { Q.Type("gaweap"), Q.Defense, Q.Any } },
		{ Name = "IAttk_Hard1", Units = { "flakt", "flakt", "shk", "shk", "e2", "e2", "e2", "e2", "dron", "dron" }, Land = 60, Weight = 50, Diff = h,
			Cond = owns("gaweap", 1), Targets = { Q.Any } },
		{ Name = "IAttk_Engineers3", Units = { "engineer", "engineer", "engineer", "engineer" }, Land = 61, Weight = 50, Diff = all, Capture = true,
			Cond = owns("gapile", 1), Targets = { Q.Type("gapile"), Q.Type("gaweap"), Q.Building } },
		{ Name = "IAttk_Engineers2", Units = { "engineer", "engineer", "engineer", "engineer" }, Land = 62, Weight = 50, Diff = all, Capture = true,
			Cond = owns("garefn", 1), Targets = { Q.Type("garefn"), Q.Power } },
		{ Name = "IAttk_Engineers1", Units = { "engineer", "engineer", "engineer", "engineer" }, Land = 63, Weight = 50, Diff = all, Capture = true,
			Cond = owns("gapowr", 3), Targets = { Q.Power, Q.Factory } },
		{ Name = "IAttk_Engineers4", Units = { "e2", "e2", "e2", "e2", "e2", "e2", "engineer", "engineer" }, Land = 67, Weight = 50, Diff = all, Capture = true,
			Cond = owns("caairp", 1), Targets = { Q.Type("caairp"), Q.Garrisoned, Q.Any } },
		{ Name = "IAttk_Airport Conquest", Units = { "engineer", "engineer" }, Land = 67, Weight = 60, Diff = all, Capture = true, Airport = true,
			Cond = function() return PlayerOwns("caairp") or (Difficulty ~= "easy" and #TargetsOf(Civilians, Quarry.Type("caairp")) > 0) end,
			Targets = { Q.Type("caairp"), Q.Building } },
		{ Name = "BG1 Rebuild ConYard", Units = { "smcv" }, Rebuild = true, Weight = 70, Diff = nh,
			Cond = function() return #BadGuy1.GetActorsByType("nacnst") == 0 end },
		{ Name = "LDEF_ReEngineers", Units = { "engineer", "engineer" }, Weight = 60, Diff = all, Capture = true,
			Cond = function()
				return PlayerOwns("namisl") or PlayerOwns("nahand") or (Difficulty ~= "easy" and (PlayerOwns("nacnst") or PlayerOwns("naweap") or PlayerOwns("napowr")))
			end,
			Targets = { Q.Type("nacnst"), Q.Type("namisl"), Q.Type("naweap"), Q.Type("nahand"), Q.Building } }
	}
	-- PAttk_Infantry3 (paired with IAttk_Rhino3) drops by parachute on the player's base.
	TeamByName = { }
	Utils.Do(Teams, function(t) TeamByName[t.Name] = t end)
	TeamByName["PAttk_Infantry3"] = { Name = "PAttk_Infantry3", Drop = 98, Units = { "flakt", "flakt", "shk", "shk", "engineer", "engineer" },
		Capture = true, Targets = { Q.Type("garefn"), Q.Type("gacnst"), Q.Type("gaweap"), Q.Building } }
end

-- The AI ("Production Begins" + "AI triggers begin"): one team at a time from its own Barracks, War Factory and
-- Shipyards.
StartAI = function()
	if AIStarted then return end
	AIStarted = true
	if not Teams then SetupTeams() end
	local attacks = { }
	local guards = { }
	local busy = false
	local lastTeam = -DateTime.Seconds(1000)

	local tick
	tick = function()
		if MissionOver or BaseDestroyed then return end
		Trigger.AfterDelay(DateTime.Seconds(3), tick)
		if busy then return end
		if #BadGuy1.GetActorsByTypes({ "nahand", "naweap", "nayard" }) == 0 then return end
		if DateTime.GameTime - lastTeam < DateTime.Seconds(TeamInterval[Difficulty]) then return end

		attacks = Utils.Where(attacks, function(t) return #RA2.Alive(t) > 0 end)
		local eligible = Utils.Where(Teams, function(t)
			if not t.Diff[Difficulty] then return false end
			if t.Def or t.Naval or t.Rebuild then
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
		local pending = team.Pair and 2 or 1
		local done = function() pending = pending - 1; if pending == 0 then busy = false end end
		LaunchTeam(team, attacks, guards, done)
		if team.Pair then LaunchTeam(TeamByName[team.Pair], attacks, guards, done) end
	end
	tick()
end

LaunchTeam = function(team, attacks, guards, done)
	if team.Drop then
		-- A paradrop team.
		Paradrops = (Paradrops or 0) + 1
		local landed = { }
		local started = false
		local go = function()
			if started or #landed == 0 then return end
			started = true
			TeamCapture(landed, team.Targets)
		end
		RA2.Paradrop(BadGuy1, team.Units, RA2.WP(team.Drop), function(u)
			landed[#landed + 1] = u
			Busy[Key(u)] = true
			if #landed == #team.Units then go() end
		end)
		Trigger.AfterDelay(DateTime.Seconds(60), go)
		done()
		return
	end

	local types = { }
	Utils.Do(team.Units, function(t) types[#types + 1] = t end)
	if team.Land then types[#types + 1] = "sapc" end
	BuildUnits(BadGuy1, types, function(units)
		done()
		if #units == 0 then return end
		AITeamsBuilt = (AITeamsBuilt or 0) + 1
		AITeamLog = AITeamLog or { }
		AITeamLog[#AITeamLog + 1] = team.Name
		local home = Nearest(BadGuy1.GetActorsByType("nacnst"), RA2.WP(0))
		local homeCell = home and home.Location or RA2.WP(0)
		if team.Def then
			guards[team.Name] = units
			TeamGuard(units, homeCell)
		elseif team.Naval then
			guards[team.Name] = units
			TeamPatrol(units, { 68 }, 8)
		elseif team.Rebuild then
			guards[team.Name] = units
			DeployMCV(units[1], RA2.WP(0))
		elseif team.Land then
			attacks[#attacks + 1] = units
			Amphibious(units, team)
		elseif team.Capture then
			attacks[#attacks + 1] = units
			TeamCapture(units, team.Targets)
		else
			attacks[#attacks + 1] = units
			TeamAttack(units, team.Targets)
		end
	end)
end

-- "Load onto Transport", "Move to waypoint", "Unload": the team boards its Armored Transport, which carries it
-- across to its landing waypoint; then the team goes for its targets.
Amphibious = function(units, team)
	local transport = Utils.Where(units, function(u) return u.Type == "sapc" end)[1]
	local troops = Utils.Where(units, function(u) return u.Type ~= "sapc" end)
	local attack = function(list)
		if team.Capture then
			TeamCapture(list, team.Targets, team.Airport and #TargetsOf(Civilians, Quarry.Type("caairp")) > 0 and Civilians or Allies)
		else
			TeamAttack(list, team.Targets)
		end
	end
	if not transport then
		TeamGuard(troops, RA2.WP(0))
		return
	end
	-- The transport is amphibious: it drives up to the troops, who climb in.
	local rally = troops[1] and troops[1].Location or transport.Location
	transport.Move(rally, 2)
	Utils.Do(troops, function(t) t.EnterTransport(transport) end)
	local waited = 0
	local board
	board = function()
		if transport.IsDead or MissionOver then return end
		local outside = Utils.Where(troops, function(t) return not t.IsDead and t.IsInWorld end)
		waited = waited + 1
		if #outside > 0 and waited < 45 then
			if waited % 8 == 0 then Utils.Do(outside, function(t) t.EnterTransport(transport) end) end
			Trigger.AfterDelay(DateTime.Seconds(1), board)
			return
		end
		-- Whoever couldn't board guards the base.
		TeamGuard(outside, RA2.WP(0))
		local aboard = Utils.Where(troops, function(t) return not t.IsDead and not t.IsInWorld end)
		transport.Move(RA2.WP(team.Land), 2)
		transport.UnloadPassengers()
		transport.CallFunc(function()
			Landings = (Landings or 0) + 1
			Trigger.AfterDelay(DateTime.Seconds(3), function() attack(RA2.Alive(aboard)) end)
			transport.Move(RA2.WP(0), 3)
		end)
	end
	Trigger.AfterDelay(DateTime.Seconds(2), board)
end

-- 5. Panic and ambience --------------------------------------------------------------------------------------

-- [Honolulu Area Panic], [Cultural Cntr Panic], [Stop Honolulu Panic], [Stop Cntr Panic]
SetupPanic = function()
	local panic = function(teams, sound)
		local panicked = { }
		Utils.Do(teams, function(t)
			Utils.Do(Recruit(Honolulu, t.Units, RA2.WP(t.Wp), true), function(c)
				panicked[#panicked + 1] = c
				if c.HasProperty("Panic") then c.Panic() elseif c.HasProperty("Scatter") then c.Scatter() end
			end)
		end)
		RA2.Sound("CivAllFear")
		-- "Destroy Team" disbands the team: the civilians calm down.
		Trigger.AfterDelay(DateTime.Seconds(Schedule.PanicEnd), function()
			Utils.Do(panicked, function(c) if not c.IsDead then c.Stop() end end)
		end)
		return panicked
	end
	local soviet = function(a) return a.Owner == BadGuy1 end
	RA2.OnCellTag("Honolulu Area Panic", function()
		HonoluluPanicked = panic({
			{ Units = { "civ3", "civ3", "civ3", "civ1", "civ2", "civ2", "civsfm" }, Wp = 8 },
			{ Units = { "civbtm", "civbf", "civbf", "civbfm" }, Wp = 65 }
		})
	end, soviet)
	RA2.OnCellTag("Cultural Cntr Panic", function()
		CulturalCenterPanicked = panic({ { Units = { "civ1", "civ1", "civ2", "civ2", "civbf", "civbf", "civbtm" }, Wp = 60 } })
	end, soviet)
end

-- [Play Heavy Surf], [Play Light Surf], [Play Harbor Birds], [Play Urban Murmur], [Play Birdsongs]
SetupAmbience = function()
	Utils.Do({ 69, 70, 71, 72, 73, 76, 77, 78, 79, 81, 82, 83, 84, 28, 30 }, function(n) RA2.Ambient("_Amb_OceanHeavy", n) end)
	Utils.Do({ 37, 74, 75, 80, 85, 15, 16 }, function(n) RA2.Ambient("_Amb_OceanLight", n) end)
	RA2.Ambient("_Amb_BirdsHarbor", 38)
	RA2.Ambient("_Amb_BirdsHarbor", 39)
	RA2.Ambient("_Amb_UrbanMurmur2", 65)
	RA2.Ambient("_Amb_BirdsTemperate2", 86)
	RA2.Ambient("_Amb_BirdsTemperate2", 58)
	RA2.Ambient("_Amb_BirdsTemperate1", 9)
end

-- 6. Endgame ----------------------------------------------------------------------------------------------

SovietBuildings = function()
	return Utils.Where(BadGuy1.GetActors(), function(a)
		return not a.IsDead and a.HasProperty("StartBuildingRepairs") and not InsignificantTypes[a.Type]
			and string.sub(a.Type, 1, 2) ~= "ca"
	end)
end

SetupEndgame = function()
	local factories = { "nacnst", "nahand", "naweap", "nayard" }
	local check
	check = function()
		if MissionOver then return end

		-- [BG1 Firesale] -> [Transports Must Die], [End Transport Team Creation]
		if FiresaleArmed and not FireSold and #BadGuy1.GetActorsByTypes(factories) == 0 then
			FireSold = true
			FireSale()
		end

		-- [_Win Occurred] -> [_Win Game Over]
		if #SovietBuildings() == 0 then
			BaseDestroyed = true
			MissionOver = true
			RA2.Speech("EVA_PrimaryObjectiveAchieved")
			Trigger.AfterDelay(DateTime.Seconds(Schedule.Win), function()
				if not SovietObjective then
					SovietObjective = Allies.AddPrimaryObjective(ObjectiveText("MISSION:All07a1", "MISSION:All07a2"))
				end
				Allies.MarkCompletedObjective(SovietObjective)
			end)
			return
		end

		-- [_Loss Occured] -> [_Loss Game Over]
		-- (The player's oil drums on Niihau are Insignificant: they don't count.)
		local alive = Utils.Where(Allies.GetActors(), function(a)
			return a.HasProperty("Health") and not a.IsDead and not InsignificantTypes[a.Type]
		end)
		if #alive == 0 then
			PlayerWiped = true
			MissionOver = true
			Trigger.AfterDelay(DateTime.Seconds(Schedule.Loss), function()
				if not SovietObjective then
					SovietObjective = Allies.AddPrimaryObjective(ObjectiveText("MISSION:All07a1", "MISSION:All07a2"))
				end
				Allies.MarkFailedObjective(SovietObjective)
			end)
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), check)
	end
	Trigger.AfterDelay(DateTime.Seconds(2), check)
end

FireSale = function()
	Utils.Do(BadGuy1.GetActors(), function(a)
		if not a.IsDead and a.HasProperty("Sell") and string.sub(a.Type, 1, 2) ~= "ca" then
			pcall(function() a.Sell() end)
		end
	end)
	Utils.Do(BadGuy1.GetActors(), function(a)
		if not a.IsDead and a.HasProperty("Hunt") and a.HasProperty("Move") and a.Type ~= "sapc" then
			a.Stop()
			a.Hunt()
			IdleHunt(a)
		end
	end)
	-- Stupid Transports Must Die: every 5 s for 51 s, the transports head for the player's Construction Yard.
	local stopAt = DateTime.GameTime + DateTime.Seconds(Schedule.TransportsMustDie)
	RA2.Every(5, function()
		local yard = Nearest(TargetsOf(Allies, Quarry.Type("gacnst")), RA2.WP(98))
		local cell = yard and yard.Location or RA2.WP(98)
		Utils.Do(BadGuy1.GetActorsByType("sapc"), function(t)
			if t.IsIdle then t.Move(cell, 3) end
		end)
	end, function() return DateTime.GameTime > stopAt end)
end
