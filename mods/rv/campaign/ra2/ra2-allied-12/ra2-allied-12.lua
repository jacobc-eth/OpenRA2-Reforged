--[[
   Copyright (c) The OpenRA Developers and Contributors
   This file is part of OpenRA, which is free software. It is made
   available to you under the terms of the GNU General Public License
   as published by the Free Software Foundation, either version 3 of
   the License, or (at your option) any later version. For more
   information, see COPYING.
]]

-- Red Alert 2, Allied mission 12: "Operation: Chrono Storm" (Moscow, the Allied finale).
-- A Lua re-implementation of the original map triggers (ALL12S.MAP). Map, briefing, text and speech are
-- converted from the player's own game files at startup; see ra2-campaign.lua and campaign/ra2/missions.yaml.
--
-- Flow (original trigger names in brackets):
--  1. Three elite Navy SEALs parachute into a Tesla-coil compound west of the Kremlin [ParaSEALS,
--     Reveal Starting area]. Objective 1: clear the area for the Chronosphere by destroying the reactor that
--     powers the coils [Enable Objective 1, Generators Destroyed].
--  2. With the reactor gone a radar clip plays, EVA counts down and an MCV and eight IFVs are chronoshifted in
--     [Generators Destroyed 2, Prepare to Chrono, Chrono 1/2, Chrono 1b/2b]; eight Grizzlies follow after
--     4 minutes and four Prism Tanks with four IFVs after 8:20 [Prepare to Chrono 2/3, Chrono 3/4, Chrono 3b/4b].
--     The Soviet main base starts building and attacking [Begin Prod: Bad Guy 1, AITriggerTypes by difficulty]
--     and uses its superweapons (Iron Curtain on attack teams, the nuclear missile every 20 minutes; the
--     original AI fires them by itself, recharge times from the map's [IronCurtainSpecial]/[MultiSpecial]).
--  3. Objective 2 once the Construction Yard stands: eliminate Romanov's Black Guard around the Kremlin
--     (four Apocalypse tanks and the guard's Tesla coil, flak cannons and sentry guns) [Enable Objective 2/2b,
--     Objective 2 (reminder), MammothDead1-4, Kremlin Secured 1].
--  4. Then the Soviets surrender, a cutscene plays and Tanya is chronoshifted in by IFV to capture Romanov in
--     the Kremlin [Kremlin Secured 1/1a/1b/2/3/3b, Ally with Player, Ally With Bad Guy, Tanya Laugh(2),
--     Tanya enters Kremlin, Kremlin is Secured 4, Failsafe End Mission, Mission Victory].
--  Side events: shooting the barrels by the prison camp (or walking in) frees six GIs and two Engineers
--  [Prisoners 1a/1b/1c]; building a Weather Control Device plays a radar clip [Weather Storm Movie(2)]; the
--  first Chrono Legionnaire is introduced [Hint: Chrono Guy(2)]; an easter egg [Secret 1/2]; ambient sounds
--  [Start Ambient Sounds 1-3].
--  Losing every unit and building [Player Dead] or the Kremlin [Kremlin is Destroyed(2)] fails the mission.
--  Not ported: [Play MCV Movie] (disabled, nothing enables it: [Chrono 1]'s third "Enable Trigger" has no
--  target), [Kremlin Secured 5], [Kremlin Secured 6], [Kremlin Secured 6b] (nothing enables 5 or 6b, only 5
--  enables 6), and cosmetic actions with no Lua equivalent: [Cheers]/[Stop Cheers] ("Make side cheer"),
--  "Set Tab to"/"Flash Cameo" in [Weather Storm Movie 2], "Lock input" in [Kremlin Secured 1] (the player's
--  units are set to return fire only instead). "Make ally" is approximated: the Soviet main base holds its fire
--  and its AI stops. [Tanya enters Kremlin] needs Tanya to enter the building, which her team script never
--  orders; her script's "Set Local Play Final Movie" at waypoint BH drives the ending [Kremlin is Secured 4].
--  RA2's global AI teams (ai.ini; the map has IgnoreGlobalAITriggers=no) are not part of the map data and
--  are not modelled; the map's own [AITriggerTypes] are.

-- Seconds for the timed triggers (tests shorten them before WorldLoaded runs).
Schedule = {
	ObjectiveOne = 8, MCVMovie = 4, Countdown = 15, ChronoMCV = 10, ChronoIFVs = 14,
	GrizzlyWave = 240, PrismWave = 500, ChronoGrizzlies = 10, ChronoPrisms = 11,
	ObjectiveTwo = 4, ObjectiveReminder = 120,
	-- Superweapon recharge ([MultiSpecial] RechargeTime=20, [IronCurtainSpecial] RechargeTime=10, minutes).
	Nuke = 1200, IronCurtain = 600
}

-- The Soviet AI teams [AITriggerTypes]: build time per unit as in RA2 (rules.ini BuildSpeed=.7 minutes per
-- 1000 credits of Cost, MultipleFactory=0.8 per extra factory of the type; on Hard the computer plays with the
-- [Easy] handicap BuildTime=.8, otherwise 1.0), seconds between new attack teams ([General]
-- TeamDelays=1000,750,500 frames, harder = more frequent) and attack teams kept in the field.
UnitCost = { e2 = 100, flakt = 300, dog = 200, engineer = 500, dron = 500, htnk = 900, htk = 500, apoc = 1750, v3 = 800,
	ttnk = 1200, zep = 2000 }
AIBuildTime = { easy = 1.0, normal = 1.0, hard = 0.8 }

-- [General] CampaignMoneyDeltaEasy=4000 / CampaignMoneyDeltaHard=-4000 (PlayerControl houses only).
MoneyDelta = { easy = 4000, normal = 0, hard = -4000 }
TeamInterval = { easy = 67, normal = 50, hard = 33 }
MaxAttackTeams = { easy = 1, normal = 2, hard = 3 }

-- Original labels used by this mission (the importer exports exactly the quoted names it finds):
-- "MISSION:All12a" "MISSION:All12b" "MISSION:All12c" "MISSION:All12d" "MISSION:All01r" "MISSION:Sov11k"
-- "MISSION:Sov11f" "Mis_A12_EvaCountdown" "Mis_A12_SoldierNoSurrender" "Mis_A5_AllSoldier2"
-- "EVA_CriticalStrucureLost" "Unit_Eva_ChronoLegion" "PowerOff" "HealCrate" "TanyaCreated" "BuildingGarrisoned"
-- "WallCrushSandbag" "ChronoMinerTeleport" "_Amb_WindCold" "_Amb_WindPlains" "_Amb_UrbanMurmur1" "_Amb_UrbanMurmur2"
-- "_Amb_BirdsMorning" "_Amb_WavesLake" "_Amb_BirdsTemperate1" "_Amb_BirdsTemperate2" "_Amb_BirdsPark"

BlackGuardDefenses = { "nalasr", "naflak", "tesla" }

WorldLoaded = function()
	Allies = Player.GetPlayer("Player")
	Soviets = Player.GetPlayer("BadGuy1")
	CoilGuard = Player.GetPlayer("BadGuy2")
	BlackGuard = Player.GetPlayer("BadGuy3")
	Civilians = Player.GetPlayer("Civilian1")
	Strike = Player.GetPlayer("Other2")
	Neutral = Player.GetPlayer("Neutral")

	RA2.InitPlayer(Allies)
	Difficulty = Difficulty or "normal"
	Allies.Cash = math.max(0, Allies.Cash + (MoneyDelta[Difficulty] or 0))

	Kremlin = RA2.Tagged("Tanya enters Kremlin")[1]
	Mammoths = { }
	for i = 1, 4 do
		local m = RA2.Tagged("MammothDead" .. i)[1]
		if m then Mammoths[#Mammoths + 1] = m end
	end
	RA2.FocusCamera(RA2.WPos(3))

	SetupIntro()
	SetupObjectives()
	SetupSoviets()
	SetupSuperweapons()
	SetupBlackGuard()
	SetupPrisoners()
	SetupHints()
	SetupAmbience()
	SetupFailure()
end

-- [ParaSEALS], [Reveal Starting area], [Enable Objective 1]
SetupIntro = function()
	Utils.Do({ 3, 6, 7, 8, 9, 10, 99, 1, 2, 11, 52 }, function(n) RA2.Reveal(n) end)
	RA2.Speech("EVA_EstablishBattlefieldControl")

	-- aaaParaSEALS: three elite SEALs (VeteranLevel=3) drop in.
	SEALs = RA2.Paradrop(Allies, { "ghost", "ghost", "ghost" }, RA2.WP(3), function(seal)
		pcall(function() seal.GiveLevels(seal.MaxLevel, true) end)
	end)

	Trigger.AfterDelay(DateTime.Seconds(Schedule.ObjectiveOne), function()
		ReactorObjective = ReactorObjective or Allies.AddPrimaryObjective(RA2.Text("MISSION:All12a"))
		if ReactorDown then return end
		RA2.Message("MISSION:All12a")
		RA2.Ping(10, HSLColor.Red)
		RA2.Speech("EVA_NewObjectiveReceived")
	end)

	-- The original's harvesters start on Harvest.
	for name, mission in pairs(RA2Data.ActorMissions or { }) do
		if mission == "Harvest" then
			local a = Map.NamedActor(name)
			if a and not a.IsDead and a.HasProperty("FindResources") then a.FindResources() end
		end
	end
end

-- [Generators Destroyed], [Generators Destroyed 2], [Enable Objective 2/2b], [Objective 2]
SetupObjectives = function()
	-- "Building does not exist" for BadGuy2: the reactor is destroyed (or no longer theirs).
	local watch
	watch = function()
		if #CoilGuard.GetActorsByType("napowr") > 0 then
			Trigger.AfterDelay(DateTime.Seconds(1), watch)
			return
		end
		ReactorDestroyed()
	end
	watch()

	RA2.OnOwned({ "gacnst" }, function()
		Trigger.AfterDelay(DateTime.Seconds(Schedule.ObjectiveTwo), AnnounceObjectiveTwo)
	end)
end

ReactorDestroyed = function()
	if ReactorDown then return end
	ReactorDown = true
	RA2.Sound("PowerOff")
	RA2.Speech("EVA_PrimaryObjectiveAchieved")
	RA2.Message("MISSION:All12d")
	-- Objective 2 joins the list before objective 1 completes, or the mission would end here (it is announced
	-- once the Construction Yard stands).
	ReactorObjective = ReactorObjective or Allies.AddPrimaryObjective(RA2.Text("MISSION:All12a"))
	KremlinObjective = KremlinObjective or Allies.AddPrimaryObjective(RA2.Text("MISSION:All12b"))
	Allies.MarkCompletedObjective(ReactorObjective)

	Trigger.AfterDelay(DateTime.Seconds(Schedule.MCVMovie), function()
		RA2.RadarMovie("a12_p01e.bik")
		PrepareToChrono()
	end)
end

AnnounceObjectiveTwo = function()
	if ObjectiveTwoAnnounced then return end
	ObjectiveTwoAnnounced = true
	KremlinObjective = KremlinObjective or Allies.AddPrimaryObjective(RA2.Text("MISSION:All12b"))
	if KremlinSecured then return end
	RA2.Reveal(26)
	RA2.Ping(26, HSLColor.Red)
	RA2.Message("MISSION:All12b")
	RA2.Speech("EVA_NewObjectiveReceived")
	RA2.Every(Schedule.ObjectiveReminder, function()
		RA2.Ping(26, HSLColor.Red)
		RA2.Message("MISSION:All12b")
	end, function() return KremlinSecured end)
end

-- "Reinforcement by Chrono": the units appear at the waypoint in a flash.
-- RA2 puts a chronoshifted unit on the nearest free cell; so do we (units parked on a chrono point would
-- otherwise end up stacked with the new arrival).
FreeCellNear = function(cell)
	for r = 0, 4 do
		for dx = -r, r do
			for dy = -r, r do
				if math.max(math.abs(dx), math.abs(dy)) == r then
					local c = CPos.New(cell.X + dx, cell.Y + dy)
					local t = Map.TerrainType(c)
					if t ~= "Water" and t ~= "Rock" and t ~= "Cliff" and #RA2.ActorsNear(c, 0, function(a) return a.HasProperty("Health") end) == 0 then
						return c
					end
				end
			end
		end
	end
	return cell
end

ChronoIn = function(owner, types, n)
	local units = { }
	Utils.Do(types, function(t)
		local u = Actor.Create(t, true, { Owner = owner, Location = FreeCellNear(RA2.WP(n)) })
		u.Flash(HSLColor.White, 6, 4)
		units[#units + 1] = u
	end)
	return units
end

-- [Prepare to Chrono], [Chrono 1], [Chrono 1b], [Chrono 2], [Chrono 2b], [Prepare to Chrono 2/3], [Chrono 3/4],
-- [Chrono 3b/4b]
ChronoPoints = { 1, 2, 14, 12, 13, 17, 15, 16 }
ChronoArrivals = { }
ChronoUnits = { }

PrepareToChrono = function()
	Trigger.AfterDelay(DateTime.Seconds(Schedule.Countdown), function()
		RA2.Speech("Mis_A12_EvaCountdown")

		Trigger.AfterDelay(DateTime.Seconds(Schedule.ChronoMCV), function()
			RA2.Sound("ChronoMinerTeleport")
			MCV = ChronoIn(Allies, { "amcv" }, 10)[1]
			RA2.Marker(20, 4)
			ChronoArrivals[#ChronoArrivals + 1] = "MCV"
			Trigger.AfterDelay(DateTime.Seconds(1), BeginSovietProduction)
		end)

		Trigger.AfterDelay(DateTime.Seconds(Schedule.ChronoIFVs), function()
			ChronoWave({ "fv", "fv", "fv", "fv", "fv", "fv", "fv", "fv" }, "IFVs")
		end)

		-- [Prepare to Chrono 2] -> [Chrono 3]: eight Grizzlies.
		Trigger.AfterDelay(DateTime.Seconds(Schedule.GrizzlyWave), function()
			if KremlinSecured then return end
			RA2.Speech("Mis_A12_EvaCountdown")
			Trigger.AfterDelay(DateTime.Seconds(Schedule.ChronoGrizzlies), function()
				ChronoWave({ "mtnk", "mtnk", "mtnk", "mtnk", "mtnk", "mtnk", "mtnk", "mtnk" }, "Grizzlies")
			end)
		end)

		-- [Prepare to Chrono 3] -> [Chrono 4]: four Prism Tanks (wp1/14/15/2) and four IFVs (wp12/13/17/16).
		Trigger.AfterDelay(DateTime.Seconds(Schedule.PrismWave), function()
			if KremlinSecured then return end
			RA2.Speech("Mis_A12_EvaCountdown")
			Trigger.AfterDelay(DateTime.Seconds(Schedule.ChronoPrisms), function()
				ChronoWave({ "sref", "sref", "sref", "sref", "fv", "fv", "fv", "fv" }, "Prisms", { 1, 14, 15, 2, 12, 13, 17, 16 })
			end)
		end)
	end)
end

ChronoWave = function(types, name, points)
	-- [Kremlin Secured 1] disables the waves that haven't arrived yet.
	if KremlinSecured then return end
	points = points or ChronoPoints
	RA2.Sound("ChronoMinerTeleport")
	local units = { }
	for i, n in ipairs(points) do
		units[#units + 1] = ChronoIn(Allies, { types[i] }, n)[1]
	end
	Utils.Do({ 18, 19 }, function(n)
		RA2.Ping(n, HSLColor.Green)
		RA2.Marker(n, 4)
	end)
	ChronoArrivals[#ChronoArrivals + 1] = name
	ChronoUnits[name] = units
	return units
end

-- Target classes of the original team scripts ("Attack" quarry types) among the player's actors.
Quarry = {
	Any = function(a) return true end,
	Building = function(a) return a.HasProperty("StartBuildingRepairs") end,
	Infantry = function(a) return a.HasProperty("Move") and Utils.Any({ "e1", "engineer", "jumpjet", "ghost", "snipe", "spy", "tany", "dog", "cleg", "ccomand" }, function(t) return t == a.Type end) end,
	Vehicle = function(a) return a.HasProperty("Move") and not Quarry.Infantry(a) end,
	Harvester = function(a) return a.Type == "cmin" or a.Type == "harv" end,
	Factory = function(a) return Utils.Any({ "gapile", "gaweap", "gaairc", "gayard", "gacnst", "nahand", "naweap", "nacnst" }, function(t) return t == a.Type end) end,
	Defense = function(a) return Utils.Any({ "gapill", "nasam", "atesla", "gagap", "gawall", "tesla", "naflak", "nalasr" }, function(t) return t == a.Type end) end,
	Tech = function(a) return Utils.Any({ "caoild", "caairp", "caoutp", "gatech", "natech" }, function(t) return t == a.Type end) end,
	Type = function(t) return function(a) return a.Type == t end end
}

PlayerTargets = function(filter)
	return Utils.Where(Allies.GetActors(), function(a)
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

Active = function()
	return not KremlinSecured
end

-- A team works through its quarry list like the original scripts: attack-move on the closest target of the
-- first class that exists, then the next, and finally hunt. `via` are waypoints to pass first; onArrival()
-- runs once they're through (the backdoor teams' Iron Curtain).
TeamAttack = function(units, quarries, via, onArrival)
	local alive = RA2.Alive(units)
	if #alive == 0 then return end
	Utils.Do(alive, function(u)
		Utils.Do(via or { }, function(n) u.AttackMove(RA2.WP(n), 3) end)
	end)
	local arrived = not via
	local lastSeen = { }
	local step
	step = function()
		alive = Utils.Where(RA2.Alive(units), function(u) return u.IsInWorld end)
		if #alive == 0 or not Active() then return end
		if not arrived then
			local last = RA2.WP(via[#via])
			arrived = Utils.Any(alive, function(u) return math.abs(u.Location.X - last.X) + math.abs(u.Location.Y - last.Y) <= 5 end)
				or Utils.All(alive, function(u) return u.IsIdle end)
			if not arrived then
				Trigger.AfterDelay(DateTime.Seconds(3), step)
				return
			end
			if onArrival then onArrival(alive) end
		end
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
				-- No path to that spot (crowded or walled in): let the unit find its own way.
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

-- Engineers vs Tech Buildings: they capture the player's tech buildings (Lua can't issue the capture order, so
-- the building changes hands when an Engineer reaches it).
TeamCapture = function(units, quarries)
	Utils.Do(units, function(e)
		local target
		local step
		step = function()
			if e.IsDead or not Active() then return end
			if not target or target.IsDead or target.Owner ~= Allies then
				target = nil
				for _, q in ipairs(quarries) do
					target = Nearest(PlayerTargets(function(a) return Quarry.Building(a) and q(a) end), e.Location)
					if target then break end
				end
				if not target then
					-- Nothing to take: the team stays home.
					e.Stop()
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

-- Soviet Occupy Structure: Conscripts garrison the city building closest to the player's base.
TeamOccupy = function(units)
	local base = PlayerTargets(Quarry.Building)[1] or PlayerTargets(Quarry.Any)[1]
	local from = base and base.Location or RA2.WP(10)
	local buildings = Utils.Where(Civilians.GetActors(), function(a)
		return not a.IsDead and a.HasProperty("GarrisonerCount") and a.GarrisonerCount == 0 and a ~= Kremlin
	end)
	local building = Nearest(buildings, from)
	if not building then
		TeamAttack(units, { Quarry.Any })
		return
	end
	-- Orders of the rest of the squad are dropped when the building changes hands as the first ones get in:
	-- re-issue them to idle members for a while.
	local tries = 0
	local enter
	enter = function()
		tries = tries + 1
		if building.IsDead or tries > 15 or not Active() then return end
		Utils.Do(RA2.Alive(units), function(c)
			if c.IsInWorld and c.IsIdle then c.EnterGarrisonable(building) end
		end)
		Trigger.AfterDelay(DateTime.Seconds(2), enter)
	end
	Utils.Do(RA2.Alive(units), function(c) c.EnterGarrisonable(building) end)
	Trigger.AfterDelay(DateTime.Seconds(2), enter)
end

-- [AITriggerTypes]: Owner <all>, used by BadGuy1 once [Begin Prod: Bad Guy 1] runs. Diff = enabled on
-- Easy/Normal/Hard; IronCurtain = the script's "Iron Curtain me" step (at the start, or after the backdoor route).
SetupSoviets = function()
	local all = { easy = true, normal = true, hard = true }
	local normalHard = { normal = true, hard = true }
	local hardOnly = { hard = true }
	local owns = function(t) return function() return #Soviets.GetActorsByType(t) > 0 end end
	local playerOwns = function(t) return function() return #PlayerTargets(Quarry.Type(t)) > 0 end end
	local Q = Quarry

	SovietTeams = {
		{ Name = "BG2 - Occupy Structures", Units = { "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2" }, Weight = 60,
			Diff = normalHard, Cond = owns("nahand"), Occupy = true },
		{ Name = "BG2 - Terror Drones 1", Units = { "dron", "dron", "dron", "dron" }, Weight = 40, IronCurtain = "start",
			Diff = all, Cond = owns("naweap"), Targets = { Q.Vehicle, Q.Any } },
		{ Name = "BG2 - Engineers 1", Units = { "engineer", "engineer" }, Weight = 30, Capture = true,
			Diff = all, Cond = owns("nahand"), Targets = { Q.Tech, Q.Building } },
		{ Name = "BG2 - TerrorDrones 2", Units = { "dron", "dron", "dron" }, Weight = 40,
			Diff = all, Cond = owns("naweap"), Targets = { Q.Harvester, Q.Vehicle } },
		{ Name = "BG2 - Apocs 1", Units = { "apoc", "apoc", "apoc" }, Weight = 40, IronCurtain = "start",
			Diff = all, Cond = owns("naweap"), Targets = { Q.Vehicle, Q.Any } },
		{ Name = "BG2 - Apocs 2", Units = { "apoc", "apoc", "v3", "v3", "ttnk", "ttnk" }, Weight = 50, IronCurtain = "start",
			Diff = normalHard, Cond = owns("naweap"), Targets = { Q.Building } },
		{ Name = "BG2 - V3s 1", Units = { "v3", "v3", "v3" }, Weight = 50, IronCurtain = "start",
			Diff = normalHard, Cond = owns("naweap"), Targets = { Q.Defense, Q.Building } },
		{ Name = "BG2 - Weather 1", Units = { "v3", "v3", "v3", "apoc", "apoc", "ttnk" }, Weight = 70, IronCurtain = "start",
			Diff = all, Cond = playerOwns("gaweat"), Targets = { Q.Type("gaweat"), Q.Any } },
		{ Name = "BG1 - Apoc Rush", Units = { "apoc", "apoc", "apoc", "apoc", "apoc" }, Weight = 40, IronCurtain = "start",
			Diff = hardOnly, Cond = owns("naweap"), Targets = { Q.Building } },
		{ Name = "Backdoor L1", Units = { "v3", "v3", "htk" }, Weight = 50, Via = { 61, 27 }, IronCurtain = "arrival",
			Diff = normalHard, Cond = owns("naweap"), Targets = { Q.Building } },
		{ Name = "Backdoor L2", Units = { "htnk", "htnk", "htnk" }, Weight = 50, Via = { 61, 27 }, IronCurtain = "arrival",
			Diff = all, Cond = owns("naweap"), Targets = { Q.Building } },
		{ Name = "Backdoor R1", Units = { "v3", "v3", "htk" }, Weight = 50, Via = { 60, 34 }, IronCurtain = "arrival",
			Diff = normalHard, Cond = owns("naweap"), Targets = { Q.Building } },
		{ Name = "Backdoor R2", Units = { "htnk", "htnk", "htnk" }, Weight = 50, Via = { 60, 34 }, IronCurtain = "arrival",
			Diff = all, Cond = owns("naweap"), Targets = { Q.Building } },
		{ Name = "Kirov Medium", Units = { "zep" }, Weight = 40,
			Diff = normalHard, Cond = owns("natech"), Targets = { Q.Factory, Q.Any } },
		{ Name = "Kirov Hard", Units = { "zep", "zep" }, Weight = 30,
			Diff = hardOnly, Cond = playerOwns("gaweap"), Targets = { Q.Factory, Q.Any } }
	}
	SovietDefense = {
		{ Name = "BG1 - Defense 1", Units = { "flakt", "flakt", "flakt", "flakt", "dog", "dog" }, Weight = 40, Diff = all, Cond = owns("nahand") },
		{ Name = "BG1 - Defense 2", Units = { "dron", "dron", "dron" }, Weight = 40, Diff = normalHard, Cond = owns("naweap") },
		{ Name = "BG1 - Defense 3", Units = { "htnk", "htnk", "htnk" }, Weight = 50, Diff = all, Cond = owns("naweap") },
		{ Name = "BG1 - Defense 4", Units = { "ttnk", "ttnk", "htk" }, Weight = 50, Diff = hardOnly, Cond = owns("naweap") },
		{ Name = "BG1 - Dogs 1d", Units = { "dog", "dog", "dog", "dog" }, Weight = 30, Diff = all, Cond = owns("nahand") }
	}
end

VehicleTypes = { htnk = true, htk = true, apoc = true, v3 = true, ttnk = true, dron = true }
AircraftTypes = { zep = true }
SovietProduced = 0

-- Builds a team one unit at a time at random living factories of the house (scripted production ignores the
-- tech tree); Kirovs (RA2 builds them at the War Factory, RV's has no airship queue) fly in from the map edge
-- next to a War Factory. onDone(units) once the team is complete.
ProduceTeam = function(owner, types, onDone)
	local built = { }
	local i = 0
	local nextUnit
	nextUnit = function()
		i = i + 1
		if not Active() then return end
		if i > #types then
			onDone(RA2.Alive(built))
			return
		end
		local type = types[i]
		local vehicle = VehicleTypes[type] or AircraftTypes[type]
		local factoryType = vehicle and "naweap" or "nahand"
		local factories = Utils.Where(owner.GetActorsByType(factoryType), function(f) return not f.IsDead and f.Owner == owner end)
		if #factories == 0 then
			nextUnit()
			return
		end
		local factory = Utils.Random(factories)
		local delay = (UnitCost[type] or 1000) / 1000 * 42 * math.pow(0.8, #factories - 1) * AIBuildTime[Difficulty]
		Trigger.AfterDelay(DateTime.Seconds(delay), function()
			if factory.IsDead or factory.Owner ~= owner or not Active() then
				nextUnit()
				return
			end
			if AircraftTypes[type] then
				local entry = Map.ClosestEdgeCell(factory.Location)
				local kirov = Reinforcements.Reinforce(owner, { type }, { entry, factory.Location })[1]
				SovietProduced = SovietProduced + 1
				built[#built + 1] = kirov
				nextUnit()
				return
			end
			local done = false
			RA2.Produce(factory, type, function(unit)
				if done then return end
				done = true
				SovietProduced = SovietProduced + 1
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

-- [Begin Prod: Bad Guy 1]: "Production Begins" + "AI triggers begin" once the MCV has arrived.
BeginSovietProduction = function()
	if SovietAIStarted then return end
	SovietAIStarted = true
	Soviets.Cash = math.max(Soviets.Cash, 100000)

	-- RA2 picks every new team among all AI triggers whose condition holds, by weight, one team per TeamDelays
	-- interval. Base defence teams ("Guard Area") are part of the same pool; each runs once at a time.
	local attackTeams = { }
	local guards = { }
	local busy = false
	local lastTeam = -100000
	local tick
	tick = function()
		if not Active() then return end
		Trigger.AfterDelay(DateTime.Seconds(3), tick)
		if busy then return end
		if DateTime.GameTime - lastTeam < DateTime.Seconds(TeamInterval[Difficulty]) then return end

		attackTeams = Utils.Where(attackTeams, function(t) return #RA2.Alive(t) > 0 end)
		local attacksFull = #attackTeams >= MaxAttackTeams[Difficulty]
		local eligible = { }
		for i, d in ipairs(SovietDefense) do
			if d.Diff[Difficulty] and #RA2.Alive(guards[i] or { }) == 0 and d.Cond() then
				eligible[#eligible + 1] = { Team = d, Guard = i }
			end
		end
		if not attacksFull then
			Utils.Do(SovietTeams, function(t)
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
		ProduceTeam(Soviets, team.Units, function(units)
			busy = false
			if #units == 0 then return end
			if pick.Guard then
				guards[pick.Guard] = units
				DefenseTeamsBuilt = (DefenseTeamsBuilt or 0) + 1
				Utils.Do(units, function(u) u.AttackMove(u.Location, 3) end)
				return
			end
			attackTeams[#attackTeams + 1] = units
			AITeamsSent = (AITeamsSent or 0) + 1
			AITeamNames = AITeamNames or { }
			AITeamNames[#AITeamNames + 1] = team.Name
			if team.IronCurtain == "start" then IronCurtainTeam(units) end
			if team.Occupy then
				TeamOccupy(units)
			elseif team.Capture then
				TeamCapture(units, team.Targets)
			else
				TeamAttack(units, team.Targets, team.Via, team.IronCurtain == "arrival" and IronCurtainTeam or nil)
			end
		end)
	end
	tick()
end

-- The AI's superweapons: RA2 computer players with IQ >= [IQ] SuperWeapons fire them as soon as they are
-- ready. The Iron Curtain goes on the next attack team whose script asks for it; the nuclear missile hits the
-- player's base. Both need the Soviets' power and their building.
SetupSuperweapons = function()
	NextIronCurtain = DateTime.Seconds(Schedule.IronCurtain)
	NukesLaunched = 0
	IronCurtains = 0
	local powered = function() return Soviets.PowerState == "Normal" end

	local launch
	launch = function()
		if not Active() then return end
		local silo = Utils.Where(Soviets.GetActorsByType("namisl"), function(s) return not s.IsDead and s.Owner == Soviets end)[1]
		if not silo then return end
		local target = NukeTarget()
		if not powered() or not target then
			Trigger.AfterDelay(DateTime.Seconds(10), launch)
			return
		end
		silo.ActivateNukePower(target)
		NukesLaunched = NukesLaunched + 1
		Trigger.AfterDelay(DateTime.Seconds(Schedule.Nuke), launch)
	end
	Trigger.AfterDelay(DateTime.Seconds(Schedule.Nuke), launch)

	IronCurtainTeam = function(units)
		if not Active() or DateTime.GameTime < NextIronCurtain or not powered() then return end
		local device = Utils.Where(Soviets.GetActorsByType("nairon"), function(s) return not s.IsDead and s.Owner == Soviets end)[1]
		if not device then return end
		local protected = 0
		Utils.Do(RA2.Alive(units), function(u)
			if u.HasProperty("GrantCondition") and u.AcceptsCondition("invulnerability") then
				u.GrantCondition("invulnerability", 500)
				protected = protected + 1
			end
		end)
		if protected == 0 then return end
		NextIronCurtain = DateTime.GameTime + DateTime.Seconds(Schedule.IronCurtain)
		IronCurtains = IronCurtains + 1
		pcall(function() Media.PlaySpeechNotification(Allies, "IronCurtainActivated") end)
	end
end

-- The player's building with the most of the player's buildings around it, away from the Kremlin.
NukeTarget = function()
	local buildings = PlayerTargets(Quarry.Building)
	if #buildings == 0 then buildings = PlayerTargets(Quarry.Any) end
	local kremlin = Kremlin and not Kremlin.IsDead and Kremlin.Location or RA2.WP(26)
	local best, bestCount
	Utils.Do(buildings, function(b)
		if math.abs(b.Location.X - kremlin.X) + math.abs(b.Location.Y - kremlin.Y) < 16 then return end
		local count = 0
		Utils.Do(buildings, function(o)
			if math.abs(o.Location.X - b.Location.X) <= 4 and math.abs(o.Location.Y - b.Location.Y) <= 4 then count = count + 1 end
		end)
		if not best or count > bestCount then best, bestCount = b, count end
	end)
	return best and best.Location
end

-- [MammothDead1-4], [Kremlin Secured 1]: the Black Guard's four Apocalypse tanks are dead and its sentry guns,
-- flak cannons and Tesla coil are gone ("Building does not exist" for BadGuy3).
SetupBlackGuard = function()
	local check
	check = function()
		if KremlinSecured or Lost then return end
		local mammoths = Utils.All(Mammoths, function(m) return m.IsDead end)
		local defenses = Utils.Where(BlackGuard.GetActorsByTypes(BlackGuardDefenses), function(a) return not a.IsDead end)
		if mammoths and #defenses == 0 then
			SecureKremlin()
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), check)
	end
	check()
end

-- "Make ally": everything the house owns stops and holds its fire, and its AI stands down.
CeaseFire = function(players)
	Utils.Do(players, function(p)
		Utils.Do(p.GetActors(), function(a)
			if a.IsDead then return end
			if a.HasProperty("Stop") then a.Stop() end
			if a.HasProperty("Stance") then a.Stance = "HoldFire" end
		end)
	end)
	-- The original locks the player's input for the finale and BadGuy1 becomes an ally: the player's units stop
	-- and only return fire (the coil compound and Black Guard survivors are still hostile).
	Utils.Do(Allies.GetActors(), function(a)
		if not a.IsDead and a.HasProperty("Stance") then
			a.Stance = "ReturnFire"
			if a.HasProperty("Hunt") then a.Stop() end
		end
	end)
end

-- [Kremlin Secured 1/1a/1b/2/3/3b], [Ally with Player], [Ally With Bad Guy], [Failsafe End Mission]
SecureKremlin = function()
	if KremlinSecured then return end
	KremlinSecured = true
	KremlinObjective = KremlinObjective or Allies.AddPrimaryObjective(RA2.Text("MISSION:All12b"))
	RA2.Speech("Mis_A12_SoldierNoSurrender")
	CeaseFire({ Soviets })

	Trigger.AfterDelay(DateTime.Seconds(1), function()
		Camera.Position = RA2.WPos(57)
		RA2.Reveal(57, "camera.10c0")
	end)
	Trigger.AfterDelay(DateTime.Seconds(6), function()
		RA2.Speech("EVA_PrimaryObjectiveAchieved")
	end)
	-- [Kremlin Secured 2] "Play Movie" 139 = art.ini [Movies] 140, then [Kremlin Secured 3] 3 s later.
	Trigger.AfterDelay(DateTime.Seconds(12), function()
		local played = pcall(function()
			Media.PlayMovieFullscreen("a13_f00e.bik", function()
				Trigger.AfterDelay(DateTime.Seconds(3), TanyaArrives)
			end)
		end)
		if not played then
			Trigger.AfterDelay(DateTime.Seconds(3), TanyaArrives)
		end
	end)
	-- [Failsafe End Mission]: 35 s after the surrender the mission is won whatever happened to Tanya.
	Trigger.AfterDelay(DateTime.Seconds(35), function() Victory(true) end)
end

-- IFV-Tanya ("Unload", "Set Local TanyaLaugh", "Move to BH", "Set Local Play Final Movie", "Delete Team
-- Members"): Tanya and her IFV are chronoshifted next to the Kremlin; she unloads [Tanya Laugh(2)] and walks to
-- the palace gate (waypoint BH), which sets off [Kremlin is Secured 4]. If she never gets there, [Failsafe End
-- Mission] still ends it.
TanyaArrives = function()
	if TanyaIFV then return end
	RA2.Sound("ChronoMinerTeleport")
	RA2.Marker(57, 4)
	TanyaIFV = ChronoIn(Strike, { "fv" }, 58)[1]
	Tanya = Actor.Create("tany", false, { Owner = Strike })
	pcall(function() Tanya.GiveLevels(Tanya.MaxLevel, true) end)
	TanyaIFV.LoadPassenger(Tanya)
	Trigger.AfterDelay(DateTime.Seconds(1), function()
		if not TanyaIFV.IsDead then TanyaIFV.UnloadPassengers() end
	end)

	local target = RA2.WP(59)
	local enter
	enter = function()
		if Won or Tanya.IsDead then return end
		if Tanya.IsInWorld then
			if not TanyaUnloaded then
				TanyaUnloaded = true
				-- [Tanya Laugh] -> [Tanya Laugh 2]
				Trigger.AfterDelay(DateTime.Seconds(2), function() RA2.Sound("TanyaCreated") end)
				Tanya.Move(target, 1)
				if not TanyaIFV.IsDead then TanyaIFV.Move(target, 2) end
			end
			local d = math.abs(Tanya.Location.X - target.X) + math.abs(Tanya.Location.Y - target.Y)
			if d <= 2 then
				-- "Delete Team Members": she goes in, the IFV leaves.
				if not Tanya.IsDead then Tanya.Destroy() end
				if not TanyaIFV.IsDead then TanyaIFV.Destroy() end
				KremlinSecuredFour()
				return
			end
			if Tanya.IsIdle then Tanya.Move(target, 1) end
		end
		Trigger.AfterDelay(DateTime.Seconds(1), enter)
	end
	enter()
end

-- [Kremlin is Secured 4], [Kremlin Secured 4b]: Romanov is captured.
KremlinSecuredFour = function()
	if TanyaInKremlin then return end
	TanyaInKremlin = true
	RA2.Sound("BuildingGarrisoned")
	RA2.Sound("WallCrushSandbag")
	Trigger.AfterDelay(DateTime.Seconds(1), function()
		RA2.Message("MISSION:All12c")
		Trigger.AfterDelay(DateTime.Seconds(3), function() Victory(false) end)
	end)
end

-- [Mission Victory]
Victory = function(failsafe)
	if Won or Lost then return end
	Won = true
	WonByFailsafe = failsafe
	ReactorObjective = ReactorObjective or Allies.AddPrimaryObjective(RA2.Text("MISSION:All12a"))
	KremlinObjective = KremlinObjective or Allies.AddPrimaryObjective(RA2.Text("MISSION:All12b"))
	if not Allies.IsObjectiveCompleted(ReactorObjective) then Allies.MarkCompletedObjective(ReactorObjective) end
	Allies.MarkCompletedObjective(KremlinObjective)
end

-- [Prisoners 1a/1b/1c]: shooting a barrel at the prison camp, or walking into it, frees the prisoners.
SetupPrisoners = function()
	Prisoners = RA2.Tagged("Prisoners 1b")
	local freed = false
	local free = function()
		if freed then return end
		freed = true
		Trigger.AfterDelay(DateTime.Seconds(1), function()
			RA2.Speech("Mis_A5_AllSoldier2")
			RA2.Message("MISSION:All01r")
			Utils.Do(RA2.Alive(Prisoners), function(a) a.Owner = Allies end)
			RA2.Ping(52, HSLColor.Green)
			-- Flash GI / Flash Engineer
			RA2.Flash(Prisoners)
			PrisonersFreed = true
		end)
	end
	Utils.Do(RA2.Tagged("Prisoners 1a"), function(barrel)
		Trigger.OnKilled(barrel, free)
	end)
	RA2.OnCellTag("Prisoners 1c", free)
end

-- [Weather Storm Movie(2)], [Hint: Chrono Guy(2)], [Secret 1/2]
SetupHints = function()
	RA2.OnOwned({ "gaweat" }, function()
		Trigger.AfterDelay(DateTime.Seconds(4), function()
			WeatherMoviePlayed = true
			RA2.RadarMovie("a12_p02e.bik")
		end)
	end)

	RA2.OnOwned({ "cleg" }, function()
		Trigger.AfterDelay(DateTime.Seconds(2), function()
			ChronoLegionHinted = true
			RA2.Speech("Unit_Eva_ChronoLegion")
			RA2.Flash(Allies.GetActorsByType("cleg"))
		end)
	end)

	RA2.OnCellTag("Secret 1", function()
		RA2.Sound("HealCrate")
		RA2.Message("MISSION:Sov11k")
		Trigger.AfterDelay(DateTime.Seconds(2), function() RA2.Message("MISSION:Sov11f") end)
	end)
end

-- [Start Ambient Sounds 1-3]
SetupAmbience = function()
	local sounds = {
		{ "_Amb_WindCold", 6 }, { "_Amb_WindPlains", 2 }, { "_Amb_UrbanMurmur1", 27 }, { "_Amb_UrbanMurmur2", 37 },
		{ "_Amb_WindCold", 28 }, { "_Amb_BirdsMorning", 29 }, { "_Amb_BirdsMorning", 32 }, { "_Amb_WindCold", 30 },
		{ "_Amb_WindPlains", 24 }, { "_Amb_WindCold", 22 }, { "_Amb_WindPlains", 21 },
		{ "_Amb_WindCold", 18 }, { "_Amb_WindCold", 31 }, { "_Amb_WindPlains", 33 }, { "_Amb_UrbanMurmur2", 34 },
		{ "_Amb_WavesLake", 35 }, { "_Amb_WavesLake", 36 }, { "_Amb_WavesLake", 38 }, { "_Amb_WavesLake", 39 },
		{ "_Amb_UrbanMurmur2", 40 }, { "_Amb_WindCold", 41 }, { "_Amb_WindPlains", 42 },
		{ "_Amb_WindCold", 43 }, { "_Amb_WindPlains", 44 }, { "_Amb_BirdsTemperate1", 26 }, { "_Amb_BirdsPark", 45 },
		{ "_Amb_BirdsTemperate2", 46 }, { "_Amb_BirdsTemperate1", 47 }, { "_Amb_BirdsMorning", 48 },
		{ "_Amb_BirdsTemperate1", 49 }, { "_Amb_BirdsTemperate2", 50 }
	}
	Utils.Do(sounds, function(s) RA2.Ambient(s[1], s[2]) end)
end

-- [Player Dead], [Kremlin is Destroyed(2)], [Mission Failed]; switched off by [Kremlin Secured 1] and
-- [Tanya enters Kremlin].
Fail = function()
	if Won or Lost then return end
	Lost = true
	ReactorObjective = ReactorObjective or Allies.AddPrimaryObjective(RA2.Text("MISSION:All12a"))
	if not Allies.IsObjectiveCompleted(ReactorObjective) then
		Allies.MarkFailedObjective(ReactorObjective)
	else
		KremlinObjective = KremlinObjective or Allies.AddPrimaryObjective(RA2.Text("MISSION:All12b"))
		Allies.MarkFailedObjective(KremlinObjective)
	end
end

SetupFailure = function()
	if Kremlin then
		Trigger.OnKilled(Kremlin, function()
			if TanyaInKremlin then return end
			KremlinLost = true
			Trigger.AfterDelay(DateTime.Seconds(3), function()
				RA2.Ping(26, HSLColor.Red)
				RA2.Speech("EVA_CriticalStrucureLost")
				Trigger.AfterDelay(DateTime.Seconds(2), Fail)
			end)
		end)
	end

	local check
	check = function()
		if KremlinSecured then return end
		local alive = Utils.Where(Allies.GetActors(), function(a)
			return a.HasProperty("Health") and not a.IsDead and a.Type ~= "pdplane.reinforcements"
		end)
		if #alive == 0 then
			Trigger.AfterDelay(DateTime.Seconds(2), Fail)
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), check)
	end
	-- "Elapsed Scenario Time 10": start once the SEALs are on the ground.
	local start
	start = function()
		if (RA2.Landed or 0) > 0 or DateTime.GameTime > DateTime.Seconds(60) then
			check()
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(1), start)
	end
	Trigger.AfterDelay(DateTime.Seconds(10), start)
end
