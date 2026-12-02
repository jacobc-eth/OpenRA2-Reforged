--[[
   Copyright (c) The OpenRA Developers and Contributors
   This file is part of OpenRA, which is free software. It is made
   available to you under the terms of the GNU General Public License
   as published by the Free Software Foundation, either version 3 of
   the License, or (at your option) any later version. For more
   information, see COPYING.
]]

-- Red Alert 2, Allied mission 3: "Operation: Hail to the Chief" (Washington D.C.).
-- A Lua re-implementation of the original map triggers (ALL03U.MAP). Map, briefing, text and speech are
-- converted from the player's own game files at startup; see ra2-campaign.lua and campaign/ra2/missions.yaml.
--
-- Flow (original trigger names in brackets):
--  1. Battlefield control is established over a stranded Allied force south of the Mall [!!Lock/Reveal].
--     EVA introduces the IFV: a GI and an Engineer climb into two of them and the Engineer's repair IFV mends
--     the wrecked third [Hint-IFV -- pt1-4, DamagedIFVSparks, UnlockInput].
--  2. Objective 1: destroy the Psychic Beacon by the White House [StateObjective, RepeatObjective,
--     PingObjective (Easy), RevealBeacon]. Soviet Conscripts garrison city buildings [Garrison1-3].
--  3. Mind-controlled civilians attack from three sides, then keep coming [CivAttack1-3, CivAttackRepeater1];
--     two Shock Troopers attack [ShockTroopIntro, ShockTrooperHint-pt1/2]; the southern Soviet base starts
--     its AI at 4:30 [StartProduction2] and the main base at 7:50 [StartProduction1] (AI teams by difficulty,
--     [AITriggerTypes]). Crossing north of the river brings a hunter squad [AttackParty].
--  4. Allied survivors join at 11:40 and 15:50 [ReinforcementsEastA/B, ReinforcementsWestA/B].
--  5. The Soviets send Engineers to repair the bridge by the southern base whenever it is destroyed
--     [RepairBridge, ReenableRB, BridgeEngDied]. Repairing a damaged monument with an Engineer drops power-up
--     crates [RepairedSmithCastle/Smithsonian/Lincoln/Wash/Jefferson]. The main base hunts after losing 20
--     buildings [Russia1Hunt]; the southern base's survivors join it when it falls [Russia2Hunt].
--  6. With the Beacon gone the Soviets stand down, the President is flown out of the White House and the
--     mission is won [BeaconDestroyed, MoveCam2WhiteHouse, SSExit-CopterFliesOn, PresExits, PlayMovie,
--     Dugan&SSBoardHeli, GameEnds].
--  Losing everything [PlayerDestroyed] or the White House [WhiteHouseDestroyed] fails the mission.

-- Seconds after the start for the timed triggers ("Elapsed Scenario Time").
Schedule = {
	CivAttack1 = 120, CivAttack2 = 220, CivAttack3 = 300, CivRepeat = 300,
	ShockIntro = 250, Russian2Production = 270, Russian1Production = 470,
	ReinforcementsEast = 700, ReinforcementsWest = 950
}

-- The Soviet AI teams [AITriggerTypes]: seconds to build one infantry unit (vehicles take twice as long),
-- seconds between new attack teams, and how many attack teams each base keeps in the field.
UnitBuildTime = { easy = 6, normal = 4, hard = 3 }
TeamInterval = { easy = 75, normal = 50, hard = 35 }
MaxAttackTeams = { easy = 1, normal = 2, hard = 3 }

-- [General] CampaignMoneyDeltaEasy/Hard.
MoneyDelta = { easy = 5000, normal = 0, hard = -5000 }

-- Original labels used by this mission (the importer exports exactly the quoted names it finds):
-- "MISSION:All03a" "MISSION:All03c" "MISSION:All03d" "MISSION:All03e" "MISSION:All03f" "MISSION:All03g"
-- "MISSION:All03h" "MISSION:All03i" "MISSION:All03j" "MISSION:All03m" "MISSION:All04h" "MISSION:Sov11g"
-- "Unit_Eva_IFV" "Unit_Eva_ShockTrooper" "_Amb_CricketChirps" "_Amb_CricketBed" "_Amb_WavesLake" "_Amb_OceanLight"

SovietBaseTypes = { "nacnst", "napowr", "nahand", "narefn", "naradr", "naweap", "naflak", "nalasr", "napsyb",
	"camisc01", "camisc02" }
Monuments = {
	{ Trigger = "DestroyedSmithCastle", Crates = { { "crate", 3 }, { "crate.speed", 59 } } },
	{ Trigger = "DestroyedSmithsonian", Crates = { { "crate", 1 }, { "crate.armor", 65 } } },
	{ Trigger = "DestroyedLincoln", Crates = { { "crate", 52 }, { "crate", 28 } } },
	{ Trigger = "DestroyedWashMon", Crates = { { "crate", 50 }, { "crate", 51 } } },
	{ Trigger = "DestroyedJefferson", Crates = { { "crate.veteran", 9 }, { "crate", 11 } } }
}

WorldLoaded = function()
	Allies = Player.GetPlayer("Player")
	Russians = Player.GetPlayer("Russian1")
	SouthBase = Player.GetPlayer("Russian2")
	Hordes = Player.GetPlayer("CivilianArmy")
	Civilians = Player.GetPlayer("Civilian1")
	WhiteHouseStaff = Player.GetPlayer("Other1")
	Neutral = Player.GetPlayer("Neutral")

	RA2.InitPlayer(Allies)
	Difficulty = Difficulty or "normal"
	Allies.Cash = math.max(0, Allies.Cash + MoneyDelta[Difficulty])

	Beacon = RA2.Tagged("BeaconDestroyed")[1]
	WhiteHouse = RA2.Tagged("WhiteHouseDestroyed")[1]
	RA2.FocusCamera(RA2.WPos(98))

	SetupIntro()
	SetupObjective()
	SetupGarrisons()
	SetupHordes()
	SetupSoviets()
	SetupBridge()
	SetupReinforcements()
	SetupMonuments()
	SetupHints()
	SetupAmbience()
	SetupFailure()
end

-- [!!Lock/Reveal], [Hint-IFV -- pt1-4], [DamagedIFVSparks], [UnlockInput], [!CreateCrate]
SetupIntro = function()
	Utils.Do({ 98, 52, 50, 59, 65 }, function(n) RA2.Reveal(n) end)
	RA2.Speech("EVA_EstablishBattlefieldControl")

	-- The three IFVs (FlashIFV1-3 recruit them at waypoints BR/BQ/BP); the one at BR is a wreck.
	WreckedIFV = Map.NamedActor("Unit18")
	EngineerIFV = Map.NamedActor("Unit19")
	GIIFV = Map.NamedActor("Unit20")
	Trigger.AfterDelay(DateTime.Seconds(6), function()
		RA2.Flash(RA2.Alive({ WreckedIFV, EngineerIFV, GIIFV }))
		RA2.Speech("Unit_Eva_IFV")
	end)

	-- [Hint-IFV -- pt3]: Hint(IFV/GI) and Hint(IFV/Engineer) show off the IFV's morphing: a GI makes it a
	-- rocket IFV, an Engineer a repair IFV that then fixes the wreck ("Attack Waypoint" BR).
	Trigger.AfterDelay(DateTime.Seconds(10), function()
		RA2.Message("MISSION:All03g")
		BoardIFV(GIIFV, "e1", function() end)
		BoardIFV(EngineerIFV, "engineer", function()
			if WreckedIFV.IsDead or EngineerIFV.IsDead then return end
			EngineerIFV.Move(WreckedIFV.Location, 1)
		end)
	end)

	-- [UnlockInput], [StateObjective]
	Trigger.AfterDelay(DateTime.Seconds(28), function() RA2.Speech("EVA_BattlefieldControlOnline") end)
	Trigger.AfterDelay(DateTime.Seconds(34), AnnounceObjective)

	-- [!CreateCrate]
	Trigger.AfterDelay(DateTime.Seconds(10), function()
		Actor.Create("crate", true, { Owner = Neutral, Location = RA2.WP(4) })
	end)
end

-- The player's unit of `type` closest to the IFV climbs in ("Load onto Transport"); then fn().
BoardIFV = function(ifv, type, fn)
	if not ifv or ifv.IsDead then return end
	local candidates = Utils.Where(Allies.GetActorsByType(type), function(a) return not a.IsDead and a.IsInWorld end)
	local best, bestDistance
	Utils.Do(candidates, function(a)
		local d = math.abs(a.Location.X - ifv.Location.X) + math.abs(a.Location.Y - ifv.Location.Y)
		if not best or d < bestDistance then best, bestDistance = a, d end
	end)
	if not best then return end
	best.EnterTransport(ifv)
	local waited = 0
	local check
	check = function()
		if ifv.IsDead then return end
		if ifv.PassengerCount > 0 then
			fn()
			return
		end
		waited = waited + 1
		if waited < 30 then Trigger.AfterDelay(DateTime.Seconds(1), check) end
	end
	check()
end

-- [StateObjective], [RepeatObjective], [PingObjective] (Easy), [RevealBeacon], [BeaconDestroyed]
SetupObjective = function()
	Trigger.OnKilled(Beacon, BeaconDestroyed)

	-- (The red lamp in the tag can't carry triggers; the two Sentry Guns do.)
	local revealed = false
	Utils.Do(Utils.Where(RA2.Tagged("RevealBeacon"), function(a) return a.HasProperty("Health") end), function(a)
		Trigger.OnDiscovered(a, function(self, discoverer)
			if revealed or discoverer ~= Allies then return end
			revealed = true
			RA2.Reveal(57)
		end)
	end)
end

AnnounceObjective = function()
	if not BeaconObjective then
		BeaconObjective = Allies.AddPrimaryObjective(RA2.Text("MISSION:All03a"))
	end
	if BeaconDown then return end

	RA2.Message("MISSION:All03a")
	RA2.Speech("EVA_NewObjectiveReceived")
	RA2.Ping(57, HSLColor.Red)
	RA2.Every(200, function() RA2.Message("MISSION:All03a") end, function() return BeaconDown end)
	if Difficulty == "easy" then
		RA2.Every(150, function() RA2.Ping(57, HSLColor.Red) end, function() return BeaconDown end)
	end
end

-- [BeaconDestroyed] -> [MoveCam2WhiteHouse] -> [SSExit-CopterFliesOn] -> [PresExits] -> [PlayMovie]
-- -> [Dugan&SSBoardHeli] -> [GameEnds]. The Soviets become allies ("Make ally"): here they cease fire.
BeaconDestroyed = function()
	if BeaconDown then return end
	BeaconDown = true
	CeaseFire({ Russians, Hordes })
	if not BeaconObjective then
		BeaconObjective = Allies.AddPrimaryObjective(RA2.Text("MISSION:All03a"))
	end

	Trigger.AfterDelay(DateTime.Seconds(1), function()
		Camera.Position = RA2.WPos(22)
		RA2.Reveal(22, "camera.10c0")
		CeaseFire({ SouthBase })
		RA2.Speech("EVA_PrimaryObjectiveAchieved")
	end)

	-- The presidential helicopter lands on the White House lawn while the Secret Service clears the way.
	Trigger.AfterDelay(DateTime.Seconds(6), function()
		local entry = Map.ClosestEdgeCell(RA2.WP(0))
		Helicopter = Reinforcements.Reinforce(WhiteHouseStaff, { "shad" }, { entry })[1]
		Helicopter.Move(RA2.WP(7))
		Helicopter.LandOnGround(RA2.WP(7))
		SecretService = { }
		Utils.Do({ 62, 22 }, function(n)
			local agent = Actor.Create("ssrv", true, { Owner = WhiteHouseStaff, Location = RA2.WP(n) })
			agent.Move(RA2.WP(27), 2)
			SecretService[#SecretService + 1] = agent
		end)
	end)

	Trigger.AfterDelay(DateTime.Seconds(13), function()
		President = Actor.Create("pres", true, { Owner = WhiteHouseStaff, Location = RA2.WP(62) })
		President.Move(RA2.WP(27), 2)
		-- The President must make it to the helicopter (an unused original failure line).
		Trigger.OnKilled(President, function()
			if Boarded then return end
			RA2.Message("MISSION:All03h", HSLColor.Red)
			Allies.MarkFailedObjective(BeaconObjective)
		end)
		RA2.RadarMovie("a03_p01e.bik")
	end)

	Trigger.AfterDelay(DateTime.Seconds(47), function()
		local passengers = RA2.Alive({ President, SecretService[1], SecretService[2] })
		Utils.Do(passengers, function(p)
			if not Helicopter.IsDead then p.EnterTransport(Helicopter) end
		end)
		-- Whoever can't get in by themselves (heli still in the air, path blocked) is helped aboard.
		Trigger.AfterDelay(DateTime.Seconds(6), function()
			Utils.Do(RA2.Alive(passengers), function(p)
				if p.IsInWorld and not Helicopter.IsDead then
					p.Stop()
					Trigger.AfterDelay(1, function()
						if not p.IsDead and p.IsInWorld and not Helicopter.IsDead then
							pcall(function() Helicopter.LoadPassenger(p) end)
						end
					end)
				end
			end)
			Trigger.AfterDelay(2, function()
				Boarded = President.IsDead == false and not President.IsInWorld
			end)
		end)
	end)

	Trigger.AfterDelay(DateTime.Seconds(57), function()
		if President and President.IsDead then return end
		Boarded = true
		Allies.MarkCompletedObjective(BeaconObjective)
	end)
end

-- "Make ally": everything the house owns stops and holds its fire, and its AI and teams stand down.
CeaseFire = function(players)
	Utils.Do(players, function(p)
		StoodDown = StoodDown or { }
		StoodDown[p.InternalName] = true
		Utils.Do(p.GetActors(), function(a)
			if a.IsDead then return end
			pcall(function() Trigger.ClearAll(a) end)
			if a.HasProperty("Stop") then a.Stop() end
			if a.HasProperty("Stance") then a.Stance = "HoldFire" end
		end)
	end)
	-- The player's side doesn't shoot at its new allies either (the original locks input here).
	Utils.Do(Allies.GetActors(), function(a)
		if not a.IsDead and a.HasProperty("Stance") then
			a.Stance = "HoldFire"
			if a.HasProperty("Hunt") then a.Stop() end
		end
	end)
end

Active = function(p)
	return not BeaconDown and not (StoodDown and StoodDown[p.InternalName])
end

-- [Garrison1-3]: squads of seven Conscripts occupy city buildings near their waypoints.
SetupGarrisons = function()
	-- A garrisoned building fights for whoever is inside, like in RA2. The converted map makes the city's
	-- house an ally of every side, and RV only hands a building over to a non-allied garrison, so do it here
	-- (and hand it back to the city once it is empty again).
	local buildings = Utils.Where(Civilians.GetActors(), function(a) return a.HasProperty("GarrisonerCount") end)
	local sync
	sync = function()
		Utils.Do(buildings, function(b)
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

	local garrisons = { { 3, 40, "cawash03" }, { 12, 39, "cawash10" }, { 12, 42, "cawash04" }, { 15, 8, "cawash11" } }
	Utils.Do(garrisons, function(g)
		Trigger.AfterDelay(DateTime.Seconds(g[1]), function()
			local building = Nearest(Civilians.GetActorsByType(g[3]), RA2.WP(g[2]))
			local squad = Reinforcements.Reinforce(Russians, { "e2", "e2", "e2", "e2", "e2", "e2", "e2" }, { RA2.WP(g[2]) }, 2)
			Utils.Do(squad, function(c)
				if building and not building.IsDead then
					c.EnterGarrisonable(building)
				end
			end)
		end)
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

-- [CivAttack1-3], [CivAttackRepeater1]: mind-controlled civilians armed with pistols.
HordeTypes = { "ctech", "ctech", "ctech", "ctech", "ctech", "e2", "e2", "civc.armed", "civsfm.armed", "civstm.armed",
	"civa.armed", "civa.armed" }
-- ArmedHordes1-3: origin waypoint CA/CB/CC, first stop.
HordeRoutes = { { 78, 55 }, { 79, 54 }, { 80, 56 } }

-- Where units arriving from beyond the map edge near waypoint `from` (headed for `to`) enter: the edge cells
-- in the map's eastern corners are blocked, so step a quarter of the way in.
Entry = function(from, to)
	local edge = Map.ClosestEdgeCell(RA2.WP(from))
	local dest = RA2.WP(to)
	return CPos.New(edge.X + math.floor((dest.X - edge.X) / 4), edge.Y + math.floor((dest.Y - edge.Y) / 4))
end

SendHorde = function(i)
	if not Active(Hordes) then return end
	local route = HordeRoutes[i]
	local entry = Entry(route[1], route[2])
	local horde = Reinforcements.Reinforce(Hordes, HordeTypes, { entry }, 5)
	HordesSent = (HordesSent or 0) + 1
	Utils.Do(horde, function(c)
		c.AttackMove(RA2.WP(route[2]), 2)
		IdleHunt(c)
	end)
	return horde
end

SetupHordes = function()
	Trigger.AfterDelay(DateTime.Seconds(Schedule.CivAttack1), function() SendHorde(1) end)
	Trigger.AfterDelay(DateTime.Seconds(Schedule.CivAttack2), function()
		SendHorde(2)
		SendHorde(3)
	end)
	Trigger.AfterDelay(DateTime.Seconds(Schedule.CivAttack3), function()
		SendHorde(1)
		SendHorde(2)
		SendHorde(3)
		RA2.Every(Schedule.CivRepeat, function() SendHorde(3) end, function() return not Active(Hordes) end)
	end)
end

-- Target classes of the original team scripts ("Attack" quarry types) among the player's actors.
Quarry = {
	Any = function(a) return true end,
	Building = function(a) return a.HasProperty("StartBuildingRepairs") end,
	Infantry = function(a) return a.HasProperty("Move") and Utils.Any({ "e1", "engineer", "jumpjet", "ggi", "snipe", "spy", "tany", "dog", "ghost" }, function(t) return t == a.Type end) end,
	Vehicle = function(a) return a.HasProperty("Move") and not Quarry.Infantry(a) end,
	Factory = function(a) return Utils.Any({ "gapile", "gaweap", "gaairc", "gayard", "gacnst" }, function(t) return t == a.Type end) end,
	Defense = function(a) return Utils.Any({ "gapill", "nasam", "atesla", "gtgcan", "gawall", "gagap", "gaprism" }, function(t) return t == a.Type end) end,
	Power = function(a) return a.Type == "gapowr" end,
	-- Civilian buildings the player garrisons become the player's.
	Garrisoned = function(a) return string.sub(a.Type, 1, 2) == "ca" and a.Type ~= "cahosp" end,
	Tech = function(a) return a.Type == "cahosp" end,
	Type = function(t) return function(a) return a.Type == t end end
}

PlayerTargets = function(filter)
	return Utils.Where(Allies.GetActors(), function(a)
		return not a.IsDead and a.IsInWorld and a.HasProperty("Health") and filter(a)
	end)
end

PlayerOwns = function(type, count)
	return #PlayerTargets(Quarry.Type(type)) >= (count or 1)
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
		if #alive == 0 or BeaconDown then return end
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
			local dx, dy = u.Location.X - target.Location.X, u.Location.Y - target.Location.Y
			if math.abs(dx) + math.abs(dy) <= 6 and u.HasProperty("Attack") then
				u.Attack(target, true, true)
			elseif lastSeen[u] and lastSeen[u].X == u.Location.X and lastSeen[u].Y == u.Location.Y and u.HasProperty("Hunt") then
				-- No path to that spot (crowded or walled in): let the unit find its own way.
				u.Hunt()
			else
				-- Head for a cell short of the target: a cell inside a crowd or a building can't be pathed to.
				local clamp = function(v) return math.max(-3, math.min(3, v)) end
				u.AttackMove(CPos.New(target.Location.X + clamp(dx), target.Location.Y + clamp(dy)), 2)
			end
			lastSeen[u] = u.Location
		end)
		Trigger.AfterDelay(DateTime.Seconds(4), step)
	end
	step()
end

-- Engineer teams capture their target building (Lua can't issue the capture order, so it changes hands when
-- an Engineer reaches it) [!Engineer/FlakAttack, !EngineerAttack].
TeamCapture = function(units, quarries)
	local engineers = Utils.Where(units, function(u) return u.Type == "engineer" end)
	local escort = Utils.Where(units, function(u) return u.Type ~= "engineer" end)
	TeamAttack(escort, quarries)
	Utils.Do(engineers, function(e)
		local target
		local step
		step = function()
			if e.IsDead or BeaconDown then return end
			if not target or target.IsDead or target.Owner ~= Allies then
				target = nil
				for _, q in ipairs(quarries) do
					target = Nearest(PlayerTargets(function(a) return Quarry.Building(a) and q(a) end), e.Location)
					if target then break end
				end
				if not target then
					e.Stop()
					e.Move(RA2.WP(53))
					return
				end
				e.Stop()
				e.Move(target.Location, 1)
			end
			local d = math.abs(e.Location.X - target.Location.X) + math.abs(e.Location.Y - target.Location.Y)
			if d <= 3 then
				target.Owner = e.Owner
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
	Utils.Do(RA2.Alive(units), function(u) u.AttackMove(cell, 3) end)
end

-- Computer production: each unit comes out of a living Barracks or War Factory of the house (scripted
-- production ignores the tech tree). onDone(units) once the team is complete.
VehicleTypes = { htnk = true, htk = true }
Pending = { }

ProduceTeam = function(owner, types, onDone)
	local built = { }
	local i = 0
	local nextUnit
	nextUnit = function()
		i = i + 1
		if not Active(owner) then return end
		if i > #types then
			onDone(built)
			return
		end
		local type = types[i]
		local factories = owner.GetActorsByTypes(VehicleTypes[type] and { "naweap" } or { "nahand" })
		local factory = Utils.Where(factories, function(f) return not f.IsDead and f.Owner == owner end)[1]
		if not factory then
			nextUnit()
			return
		end
		local delay = UnitBuildTime[Difficulty] * (VehicleTypes[type] and 2 or 1)
		Trigger.AfterDelay(DateTime.Seconds(delay), function()
			if factory.IsDead or factory.Owner ~= owner or not Active(owner) then
				nextUnit()
				return
			end
			local key = owner.InternalName .. ":" .. type
			local done = false
			Pending[key] = Pending[key] or { }
			table.insert(Pending[key], function(unit)
				done = true
				built[#built + 1] = unit
				nextUnit()
			end)
			-- RV's barracks only produce through their faction queue's production type.
			if VehicleTypes[type] then factory.Produce(type) else factory.Produce(type, nil, "Infantry.Soviets") end
			-- Blocked exit or lost factory: move on without this unit.
			Trigger.AfterDelay(DateTime.Seconds(20), function()
				if not done then
					table.remove(Pending[key], 1)
					if not factory.IsDead then factory.Stop() end
					nextUnit()
				end
			end)
		end)
	end
	nextUnit()
end

-- [AITriggerTypes]: Russian1 (main base, from [StartProduction1]) and Russian2 (southern base, from
-- [StartProduction2]). Diff = enabled on Easy/Normal/Hard. Conditions are the original's.
SetupSoviets = function()
	-- Scripted production is only ever done by the bases' own factories (the AI builds no structures).
	Utils.Do(Utils.Concat(Russians.GetActorsByTypes({ "nahand", "naweap" }), SouthBase.GetActorsByTypes({ "nahand", "naweap" })), function(f)
		Trigger.OnProduction(f, function(producer, produced)
			local key = produced.Owner.InternalName .. ":" .. produced.Type
			local queue = Pending[key]
			if queue and #queue > 0 then
				table.remove(queue, 1)(produced)
			end
		end)
	end)

	local mainBase = RA2.WP(57)
	local southBase = RA2.WP(53)
	local lowPower = function() return Allies.PowerState ~= "Normal" end
	local ownsR1 = function(t) return function() return #Russians.GetActorsByType(t) > 0 end end
	local ownsR2 = function(t) return function() return #SouthBase.GetActorsByType(t) > 0 end end
	local playerOwns = function(t, n) return function() return PlayerOwns(t, n) end end
	local all = { easy = true, normal = true, hard = true }
	local normalHard = { normal = true, hard = true }
	local hardOnly = { hard = true }
	local Q = Quarry

	Russian1Teams = {
		{ Name = "!Shock-TanksVS AirCommand", Units = { "shk", "shk", "shk", "htnk", "htnk", "htnk", "htnk" }, Weight = 50,
			Diff = all, Cond = playerOwns("gaairc"), Targets = { Q.Type("gaairc"), Q.Power, Q.Vehicle, Q.Any } },
		{ Name = "!RhinoVSAny, BaseDef", Units = { "htnk", "htnk", "htnk", "htk" }, Weight = 60,
			Diff = all, Cond = ownsR1("naweap"), Targets = { Q.Building, Q.Defense, Q.Any } },
		{ Name = "!Shock-TanksVS Barracks", Units = { "htnk", "htnk", "shk", "shk", "shk", "shk" }, Weight = 50,
			Diff = all, Cond = playerOwns("gapile"), Targets = { Q.Type("gapile"), Q.Factory, Q.Building, Q.Any } },
		{ Name = "!SmallShockAttack", Units = { "shk", "shk", "shk" }, Weight = 40,
			Diff = all, Cond = ownsR1("nahand"), Targets = { Q.Any } },
		{ Name = "!TanksVSBase", Units = { "htnk", "htnk", "htnk" }, Weight = 30, Via = { 36, 45 },
			Diff = all, Cond = playerOwns("gacnst"), Targets = { Q.Defense, Q.Type("gacnst"), Q.Building, Q.Any } },
		{ Name = "!FlakAttack1", Units = { "e2", "e2", "e2", "shk", "shk", "htk" }, Weight = 40,
			Diff = all, Cond = playerOwns("gacnst"), Targets = { Q.Type("gacnst"), Q.Any } },
		{ Name = "!TankAttack(SML)", Units = { "htnk", "htnk", "htnk" }, Weight = 70,
			Diff = all, Cond = ownsR1("naweap"), Targets = { Q.Garrisoned, Q.Any } },
		{ Name = "!TankAttack(SML) + !FlakAttack1", Units = { "htnk", "htnk", "htnk", "e2", "e2", "e2", "shk", "shk", "htk" },
			Weight = 40, Diff = all, Cond = playerOwns("gacnst"), Targets = { Q.Garrisoned, Q.Type("gacnst"), Q.Any } },
		{ Name = "TanksVSHosp&Garr", Units = { "htnk", "htnk" }, Weight = 40, Via = { 36, 45 },
			Diff = normalHard, Cond = playerOwns("cahosp"), Targets = { Q.Tech, Q.Garrisoned, Q.Any } },
		{ Name = "!TankAttack(MED)", Units = { "htnk", "htnk", "htnk", "htnk", "shk", "shk", "shk" }, Weight = 50,
			Diff = normalHard, Cond = playerOwns("garefn", 2), Targets = { Q.Building, Q.Any } },
		{ Name = "!TankAttack(LRG)", Units = { "htnk", "htnk", "htnk", "htnk", "htnk", "htnk" }, Weight = 50,
			Diff = hardOnly, Cond = playerOwns("garefn", 4), Targets = { Q.Building, Q.Any } },
		{ Name = "!Engineer/FlakAttack", Units = { "engineer", "engineer", "engineer", "htk" }, Weight = 60, Capture = true,
			Diff = normalHard, Cond = lowPower, Targets = { Q.Power, Q.Factory, Q.Type("gacnst"), Q.Building } },
		{ Name = "!FlakAttack2", Units = { "htk", "htk", "htk", "htk" }, Weight = 40,
			Diff = normalHard, Cond = playerOwns("jumpjet", 10), Targets = { Q.Infantry } },
		{ Name = "!AttackWash7Garr", Units = { "htnk", "htnk", "htnk" }, Weight = 70,
			Diff = normalHard, Cond = playerOwns("cawash07"), Targets = { Q.Type("cawash07"), Q.Building, Q.Vehicle, Q.Any } }
	}
	Russian1Defense = {
		{ Name = "!BaseDef1", Units = { "dog", "dog", "dog" }, Cond = ownsR1("nahand") },
		{ Name = "!BaseDef2", Units = { "htk" }, Cond = ownsR1("naweap") },
		{ Name = "!BaseDef3", Units = { "htnk" }, Cond = ownsR1("nahand") },
		{ Name = "!BaseDef4", Units = { "flakt", "flakt", "flakt", "flakt", "flakt" }, Cond = playerOwns("orca", 5) }
	}
	Russian2Teams = {
		{ Name = "!EngineerAttack", Units = { "engineer", "engineer" }, Weight = 50, Capture = true,
			Diff = all, Cond = ownsR2("nahand"), Targets = { Q.Power, Q.Factory, Q.Building } },
		{ Name = "!TankAttack(XTRA-SML)", Units = { "htnk", "htnk" }, Weight = 60,
			Diff = all, Cond = ownsR2("naweap"), Targets = { Q.Defense, Q.Building, Q.Any } },
		{ Name = "!ShockAttack", Units = { "shk", "shk", "shk" }, Weight = 50,
			Diff = all, Cond = ownsR2("nahand"), Targets = { Q.Defense, Q.Building, Q.Any } },
		{ Name = "!ConAttack", Units = { "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2" }, Weight = 60, Via = { 36, 45 },
			Diff = all, Cond = ownsR2("nahand"), Targets = { Q.Any } },
		{ Name = "!DogAttack", Units = { "dog", "dog", "dog" }, Weight = 40,
			Diff = normalHard, Cond = playerOwns("e1", 20), Targets = { Q.Infantry, Q.Any } }
	}
	Russian2Defense = {
		{ Name = "!R2BaseDef1", Units = { "dog", "e2", "e2" }, Cond = ownsR2("nahand") },
		{ Name = "!R2BaseDef2", Units = { "shk" }, Cond = ownsR2("nahand") }
	}

	Trigger.AfterDelay(DateTime.Seconds(Schedule.Russian2Production), function()
		StartAI(SouthBase, Russian2Teams, Russian2Defense, southBase)
	end)
	Trigger.AfterDelay(DateTime.Seconds(Schedule.Russian1Production), function()
		StartAI(Russians, Russian1Teams, Russian1Defense, mainBase)
	end)

	-- [ShockTroopIntro]: ShockAttack-Intro (the two Shock Troopers by the southern base) attacks.
	ShockIntroTeam = RA2.Tagged("ShockTrooperHint-pt1")
	Trigger.AfterDelay(DateTime.Seconds(Schedule.ShockIntro), function()
		if not Active(SouthBase) then return end
		TeamAttack(ShockIntroTeam, { Quarry.Defense, Quarry.Power, Quarry.Any })
	end)

	-- [AttackParty]: crossing the line north of the river brings Hunters(Shock&Flak).
	local line = RA2Data.CellTags["AttackParty"][1].Y
	local watchLine
	watchLine = function()
		local crossed = Utils.Any(Allies.GetActors(), function(a)
			return not a.IsDead and a.IsInWorld and a.HasProperty("Move") and a.Location.Y <= line
		end)
		if crossed then
			AttackPartySent = true
			HuntersTeam()
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(1), watchLine)
	end
	watchLine()

	-- [Russia1Hunt]: after losing 20 buildings, the main base throws everything at the player.
	local lost = 0
	Utils.Do(Russians.GetActorsByTypes(SovietBaseTypes), function(b)
		Trigger.OnKilled(b, function()
			lost = lost + 1
			if lost == 20 and Active(Russians) then
				Utils.Do(Russians.GetActors(), function(a)
					if not a.IsDead and a.HasProperty("Hunt") then
						a.Stop()
						IdleHunt(a)
					end
				end)
			end
		end)
	end)

	-- [Russia2Hunt]: when the southern base is gone, its survivors join the main base.
	local southBuildings = SouthBase.GetActorsByTypes(SovietBaseTypes)
	Trigger.OnAllKilledOrCaptured(southBuildings, function()
		if not Active(SouthBase) then return end
		SouthBaseDestroyed = true
		Utils.Do(SouthBase.GetActors(), function(a)
			if not a.IsDead and a.HasProperty("Health") then a.Owner = Russians end
		end)
	end)
end

-- Hunters(Shock&Flak): six Shock Troopers and two Flak Tracks from the southern base; whatever it already has
-- joins, the rest is built.
HuntersTeam = function()
	if not Active(SouthBase) then return end
	local want = { shk = 6, htk = 2 }
	local team = { }
	Utils.Do(SouthBase.GetActorsByTypes({ "shk", "htk" }), function(a)
		if want[a.Type] > 0 and not a.IsDead then
			want[a.Type] = want[a.Type] - 1
			team[#team + 1] = a
		end
	end)
	local missing = { }
	for type, n in pairs(want) do
		for _ = 1, n do missing[#missing + 1] = type end
	end
	local go = function(units)
		Utils.Do(units, function(u) team[#team + 1] = u end)
		TeamAttack(team, { Quarry.Vehicle, Quarry.Infantry, Quarry.Any })
	end
	if #missing == 0 then go({ }) else ProduceTeam(SouthBase, missing, go) end
end

StartAI = function(owner, teams, defense, home)
	Utils.Do(owner.GetActors(), function(a)
		if a.HasProperty("Stance") and a.HasProperty("Move") then a.Stance = "AttackAnything" end
	end)
	local attackTeams = { }
	local guards = { }
	local busy = false
	local lastAttack = -1000
	local tick
	tick = function()
		if not Active(owner) then return end
		Trigger.AfterDelay(DateTime.Seconds(3), tick)
		if busy then return end

		-- Base defence teams are kept up first.
		for i, d in ipairs(defense) do
			if #RA2.Alive(guards[i] or { }) == 0 and d.Cond() then
				busy = true
				ProduceTeam(owner, d.Units, function(units)
					busy = false
					guards[i] = units
					TeamGuard(units, home)
				end)
				return
			end
		end

		attackTeams = Utils.Where(attackTeams, function(t) return #RA2.Alive(t) > 0 end)
		if #attackTeams >= MaxAttackTeams[Difficulty] then return end
		if DateTime.GameTime - lastAttack < DateTime.Seconds(TeamInterval[Difficulty]) then return end

		local eligible = Utils.Where(teams, function(t) return t.Diff[Difficulty] and t.Cond() end)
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
		lastAttack = DateTime.GameTime
		ProduceTeam(owner, team.Units, function(units)
			busy = false
			if #units == 0 then return end
			attackTeams[#attackTeams + 1] = units
			AITeamsSent = (AITeamsSent or 0) + 1
			if team.Capture then
				TeamCapture(units, team.Targets)
			else
				TeamAttack(units, team.Targets, team.Via)
			end
		end)
	end
	tick()
end

-- [RepairBridge], [ReenableRB], [BridgeEngDied]: when the bridge next to the southern base's hut is destroyed,
-- the main base sends an Engineer into the hut (it is used up), and another whenever one dies on the way.
SetupBridge = function()
	BridgeCell = RA2Data.CellTags["RepairBridge"][1]
	BridgeHut = RA2.Tagged("ReenableRB")[1]
	local onBridge = function(a) return a.Location.X == BridgeCell.X end
	BridgeSectionsAtStart = #RA2.ActorsNear(BridgeCell, 5, function(a) return RA2.IsBridgeSection(a) and onBridge(a) end)
	BridgeOpen = true

	local watch
	watch = function()
		Trigger.AfterDelay(DateTime.Seconds(2), watch)
		if not BridgeOpen or not Active(Russians) then return end
		local intact = #RA2.ActorsNear(BridgeCell, 5, function(a) return RA2.IsBridgeSection(a) and onBridge(a) end)
		if intact < BridgeSectionsAtStart then
			BridgeOpen = false
			SendBridgeEngineer()
		end
	end
	Trigger.AfterDelay(DateTime.Seconds(2), watch)
end

SendBridgeEngineer = function()
	if BridgeOpen or not Active(Russians) or not BridgeHut or BridgeHut.IsDead then return end
	-- EngineerBridgeRepair: built by the main base, or the southern one when that is all that is left.
	local owner = #Russians.GetActorsByType("nahand") > 0 and Russians or SouthBase
	ProduceTeam(owner, { "engineer" }, function(units)
		local engineer = units[1]
		if not engineer then
			Trigger.AfterDelay(DateTime.Seconds(30), SendBridgeEngineer)
			return
		end
		BridgeEngineer = engineer
		BridgeEngineersSent = (BridgeEngineersSent or 0) + 1
		engineer.Move(RA2.WP(53))
		engineer.Move(BridgeHut.Location, 1)
		Trigger.OnKilled(engineer, function()
			Trigger.AfterDelay(DateTime.Seconds(5), SendBridgeEngineer)
		end)
		local arrive
		arrive = function()
			if engineer.IsDead or BridgeOpen then return end
			local d = math.abs(engineer.Location.X - BridgeHut.Location.X) + math.abs(engineer.Location.Y - BridgeHut.Location.Y)
			if d <= 2 then
				Trigger.ClearAll(engineer)
				engineer.Destroy()
				RepairBridge()
				return
			end
			if engineer.IsIdle then engineer.Move(BridgeHut.Location, 1) end
			Trigger.AfterDelay(DateTime.Seconds(1), arrive)
		end
		arrive()
	end)
end

-- What the hut does for an Engineer: every destroyed section of its bridge is rebuilt.
RepairBridge = function()
	local dead = RA2.ActorsNear(BridgeCell, 5, function(a)
		return a.Location.X == BridgeCell.X and string.sub(a.Type, -5) == ".dead"
	end)
	-- The new section takes over the cell in the bridge layer before the placeholder leaves (it only clears
	-- cells that still point at itself), so the hut never sees a cell without a segment.
	Utils.Do(dead, function(d)
		Actor.Create(string.sub(d.Type, 1, -6), true, { Owner = d.Owner, Location = d.Location })
		d.Destroy()
	end)
	BridgeOpen = true
	BridgeRepairs = (BridgeRepairs or 0) + 1
end

-- [ReinforcementsEastA/B], [ReinforcementsWestA/B]
SetupReinforcements = function()
	Trigger.AfterDelay(DateTime.Seconds(Schedule.ReinforcementsEast), function()
		local entry = Entry(46, 49)
		EastSquad = Reinforcements.Reinforce(Allies, { "fv", "fv", "fv", "fv" }, { entry, RA2.WP(49) }, 15)
		Trigger.AfterDelay(DateTime.Seconds(10), function()
			RA2.Ping(49, HSLColor.Green)
			RA2.Reveal(49)
			RA2.Message("MISSION:All03j")
			RA2.Speech("EVA_ReinforcementsHaveArrived")
			RA2.Sound("Bonus")
		end)
	end)

	Trigger.AfterDelay(DateTime.Seconds(Schedule.ReinforcementsWest), function()
		local entry = Entry(47, 48)
		WestSquad = Reinforcements.Reinforce(Allies, { "mtnk", "mtnk", "fv", "fv" }, { entry, RA2.WP(48) }, 15)
		-- ReinforcementsWest2: an Engineer rides in on an IFV (DriveOnWestTransport).
		local pair = Reinforcements.Reinforce(Allies, { "fv", "engineer" }, { entry, RA2.WP(44) }, 15)
		WestSquad[#WestSquad + 1] = pair[1]
		WestSquad[#WestSquad + 1] = pair[2]
		Trigger.AfterDelay(DateTime.Seconds(4), function()
			if pair[1].IsDead or pair[2].IsDead then return end
			pair[2].EnterTransport(pair[1])
			pair[1].Wait(DateTime.Seconds(5))
			pair[1].Move(RA2.WP(48), 2)
		end)
		Trigger.AfterDelay(DateTime.Seconds(20), function()
			RA2.Ping(48, HSLColor.Green)
			RA2.Reveal(48)
			RA2.Message("MISSION:All03i")
			RA2.Speech("EVA_ReinforcementsHaveArrived")
			RA2.Sound("Bonus")
		end)
	end)
end

-- [RepairedSmithCastle/Smithsonian/Lincoln/Wash/Jefferson] (linked to [Destroyed...]): an Engineer repairing
-- the damaged monument (or the player moving in) uncovers power-up crates.
SetupMonuments = function()
	MonumentsRepaired = 0
	Utils.Do(Monuments, function(m)
		local building = RA2.Tagged(m.Trigger)[1]
		if not building then return end
		local last = building.Health
		local check
		check = function()
			if building.IsDead then return end
			local repaired = building.Health >= building.MaxHealth and last < building.MaxHealth
			if repaired or building.Owner == Allies then
				MonumentsRepaired = MonumentsRepaired + 1
				Utils.Do(m.Crates, function(c)
					Actor.Create(c[1], true, { Owner = Neutral, Location = RA2.WP(c[2]) })
				end)
				RA2.Sound("Bonus")
				RA2.Message("MISSION:Sov11g")
				RA2.Ping(m.Crates[1][2], HSLColor.Green)
				return
			end
			last = building.Health
			Trigger.AfterDelay(DateTime.Seconds(1), check)
		end
		check()
	end)
end

-- [ProtectWhiteHouseHint], [EnemyGarrisonHint], [Hint-RepairBuildings], [ShockTrooperHint-pt1/2],
-- [Hint - Garrison pt1/pt2], [Arrows - Garrison] (Easy), [Hint - Hospital]
SetupHints = function()
	local onFirstDiscovered = function(actors, fn)
		local done = false
		Utils.Do(Utils.Where(actors, function(a) return a.HasProperty("Health") end), function(a)
			Trigger.OnDiscovered(a, function(self, discoverer)
				if done or discoverer ~= Allies then return end
				done = true
				fn()
			end)
		end)
	end

	onFirstDiscovered(RA2.Tagged("ProtectWhiteHouseHint"), function()
		if not BeaconDown then RA2.Message("MISSION:All03d") end
	end)
	onFirstDiscovered(RA2.Tagged("EnemyGarrisonHint"), function()
		if not BeaconDown then RA2.Message("MISSION:All03c") end
	end)
	onFirstDiscovered(RA2.Tagged("Hint - Hospital"), function()
		RA2.Message("MISSION:All04h")
		RA2.Reveal(70)
	end)
	onFirstDiscovered(ShockIntroTeam or RA2.Tagged("ShockTrooperHint-pt1"), function()
		Trigger.AfterDelay(DateTime.Seconds(6), function()
			if BeaconDown then return end
			RA2.Speech("Unit_Eva_ShockTrooper")
			RA2.Flash(RA2.Alive(ShockIntroTeam))
		end)
	end)
	if Difficulty == "easy" then
		onFirstDiscovered(RA2.Tagged("Hint - Garrison pt1"), function()
			RA2.Message("MISSION:All03m")
			RA2.Reveal(60)
			RA2.Reveal(66)
			-- [Arrows - Garrison] every 3 s until [Hint - Garrison pt2] stops them 16 s later.
			local stopAt = DateTime.GameTime + DateTime.Seconds(16)
			RA2.RepeatMarker(60, 3, function() return DateTime.GameTime >= stopAt end)
			RA2.RepeatMarker(66, 3, function() return DateTime.GameTime >= stopAt end)
		end)
	end

	RA2.OnSelected(function(a) return a.Type == "engineer" end, function()
		if not BeaconDown then RA2.Message("MISSION:All03f") end
	end)
end

-- [AmbientSounds1/2]
SetupAmbience = function()
	local sounds = {
		{ "_Amb_CricketChirps", 9 }, { "_Amb_CricketBed", 11 }, { "_Amb_CricketBed", 12 }, { "_Amb_CricketChirps", 10 },
		{ "_Amb_CricketBed", 13 }, { "_Amb_CricketChirps", 14 }, { "_Amb_CricketBed", 15 }, { "_Amb_WavesLake", 16 },
		{ "_Amb_CricketChirps", 17 }, { "_Amb_OceanLight", 18 }, { "_Amb_OceanLight", 19 }, { "_Amb_OceanLight", 20 },
		{ "_Amb_OceanLight", 21 }, { "_Amb_OceanLight", 23 }, { "_Amb_OceanLight", 32 },
		{ "_Amb_CricketChirps", 33 }, { "_Amb_CricketBed", 34 }
	}
	Utils.Do(sounds, function(s) RA2.Ambient(s[1], s[2]) end)
end

-- [PlayerDestroyed], [WhiteHouseDestroyed]; both are switched off once the Beacon is down.
SetupFailure = function()
	local fail = function()
		if not BeaconObjective then
			BeaconObjective = Allies.AddPrimaryObjective(RA2.Text("MISSION:All03a"))
		end
		Allies.MarkFailedObjective(BeaconObjective)
	end

	Trigger.OnKilled(WhiteHouse, function()
		if BeaconDown then return end
		RA2.Message("MISSION:All03e", HSLColor.Red)
		Trigger.AfterDelay(DateTime.Seconds(3), fail)
	end)

	local check
	check = function()
		if BeaconDown then return end
		local alive = Utils.Where(Allies.GetActors(), function(a)
			return a.HasProperty("Health") and not a.IsDead
		end)
		if #alive == 0 then
			Trigger.AfterDelay(DateTime.Seconds(2), fail)
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), check)
	end
	check()
end
