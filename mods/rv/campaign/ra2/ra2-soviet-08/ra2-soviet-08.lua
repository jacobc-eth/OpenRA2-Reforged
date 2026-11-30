--[[
   Copyright (c) The OpenRA Developers and Contributors
   This file is part of OpenRA, which is free software. It is made
   available to you under the terms of the GNU General Public License
   as published by the Free Software Foundation, either version 3 of
   the License, or (at your option) any later version. For more
   information, see COPYING.
]]

-- Red Alert 2, Soviet mission 8: "Operation: Desecration" (Washington D.C.).
-- A Lua re-implementation of the original map triggers (SOV08U.MAP). Map, briefing, text and speech are
-- converted from the player's own game files at startup; see ra2-campaign.lua and campaign/ra2/missions.yaml.
--
-- Flow (original trigger names in brackets):
--  1. Objective: capture the White House to apprehend the traitor Vladimir [!!DeliverObjective, RepeatObjective].
--     The monuments are revealed [Reveal Monuments]; Conscripts garrison three buildings [GarrisonTroops];
--     patrols set out [StartPatrols]; on Hard two Apocalypse tanks guard Vladimir's base [EliteApocGuard - H only].
--  2. Vladimir's Conscripts drop on the player's base at 1:00 (Normal/Hard), 2:00 and 3:30 [Drop Paratroopers x3];
--     scouts look for the Construction Yard at 3:20 [Send Scouts].
--  3. Vladimir's northern base (Vlad2) starts its AI at 4:10 and rebuilds its base [Vlad2 Production], the
--     southern one (Vlad1) at 5:00 [Vlad1 Production] (AI teams by difficulty, [AITriggerTypes]); Desolator
--     squads hunt at 10:00 and 13:20 [DesolatorSquad, SendTanks-Deso]. The southern base hunts once it has lost
--     18 buildings [HuntAtBaseDie].
--  4. Destroying monuments drops crates [SmithCastleDestroy, SmithDestroyed, WashDestroyed, MonLincolnDestroyed,
--     MonJeffersonDestroyed]; Sofia points that out once the player builds a refinery [Monument Speech].
--     Vladimir taunts the player crossing into his part of town [VladTaunt]; Sofia comments on the destroyed
--     Psychic Beacon [Beacon Speech].
--  5. Capturing (or destroying) the White House wins [WHCaptured, WHDestroyed, WhiteHouseTaken2].
--  Losing every unit and building fails the mission [PlayerLoss].
--
-- Not ported / approximated:
--  - [BeaconDestroyed] is owned by a house the map doesn't have (Americans) and attached to nothing, so it never
--    fires in the original; [BeaconDestroyed1/2/3] (Vladimir's GIs and the civilians joining the CivilianArmy) are
--    only enabled by it and stay dead too. [!SendTanks] has no tag and never fires either.
--  - Cosmetic: "Make side cheer" [WHCaptured, WHDestroyed, CheerMore], "Unlock input" [Water].
--  - [Vlad1 Production], [Vlad2 Production]: RA2's AI is replaced by a scheduler over the map's [AITriggerTypes]
--    (TeamDelays, weights, conditions, Max teams per type, difficulty flags); Vlad2's eight base nodes are rebuilt
--    in place 45 s after they fall while its Construction Yard stands. As in RA2 the houses pay for teams and
--    rebuilt nodes from their credits and their War Miners' ore.
--  - "Create Team" [DesolatorSquad, SendTanks-Deso] builds the Desolators at Vladimir's barracks.
--  - [HuntAtBaseDie] counts Vlad1's buildings (pre-placed, built later or garrisoned civilian buildings it holds) as
--    they die; with 14 pre-placed buildings it needs garrisons or a rebuilt base to reach 18, as in the original.
--  - ShockPatrol has no origin waypoint: it starts at the first waypoint of its patrol (wp4).

-- Starting money on top of the house's credits ([General] CampaignMoneyDeltaEasy/Hard).
MoneyDelta = { easy = 5000, normal = 0, hard = -5000 }

-- Seconds between the AI houses' team decisions ([General] TeamDelays=2000,1750,1500 frames).
TeamDelay = { easy = 100, normal = 85, hard = 70 }

-- Seconds before Vladimir's northern base rebuilds a destroyed base node (its house has eight).
RebuildDelay = 45

-- The playable area of the converted map (map.yaml Bounds, in map cells).
MapBounds = { Left = 18, Top = 24, Right = 94, Bottom = 172 }

-- Original labels used by this mission (the importer exports exactly the quoted names it finds):
-- "MISSION:Sov08a" "MISSION:Sov08b" "Mis_S8_SofiaMonHint" "Mis_S8_SofiaBeaconDest"
-- "_Amb_WavesLake" "_Amb_UrbanMurmur1" "_Amb_UrbanMurmur2" "_Amb_OceanLight" "_Amb_BirdsBeach" "_Amb_BirdsPark"
-- "_Amb_BirdsTemperate1"

E2x5 = { "e2", "e2", "e2", "e2", "e2" }

-- TeamTypes: members and the original ScriptType as a quarry list (see Quarry). Guard = area guard at home;
-- Via = waypoints first; Load = the infantry rides in the Flak Tracks; Capture = Engineers capture their targets;
-- Gather = "Gather at enemy base" first; Veteran = promotions (VeteranLevel=2: 1, VeteranLevel=3 elite: 3).
Teams = {
	BaseDef1 = { House = "Vlad1", Units = E2x5, Guard = true, Max = 2 },
	BaseDef2 = { House = "Vlad1", Units = { "htnk", "htnk", "htnk" }, Guard = true, Max = 1 },
	["!Attack01"] = { House = "Vlad1", Units = { "htnk", "htnk", "htnk", "htnk", "v3", "v3" }, Max = 2, Gather = true,
		Targets = { "Defense", "Vehicle", "ConYard", "Building", "Any" } },
	["!Attack02"] = { House = "Vlad1", Units = { "htnk", "htnk", "htnk", "htnk", "htnk", "htnk" }, Max = 3, Targets = { "Power", "Building", "Any" } },
	["!Attack03"] = { House = "Vlad1", Units = { "apoc", "apoc", "htnk", "htnk", "htnk" }, Max = 1, Gather = true,
		Targets = { "Refinery", "Refinery", "Defense", "Building", "Any" } },
	["!Attack04"] = { House = "Vlad1", Units = { "v3", "v3", "v3" }, Max = 2, Targets = { "Defense", "Factory", "Power", "Building", "Any" } },
	["!Attack05"] = { House = "Vlad1", Units = { "htnk", "htnk", "htnk" }, Max = 1, Targets = { "Defense", "Any" } },
	["!Attack06"] = { House = "Vlad1", Units = { "engineer", "engineer", "engineer", "engineer" }, Max = 1, Capture = true,
		Targets = { "Factory", "Refinery", "Power", "Factory", "Lab", "Building" } },
	["!WHAttack01"] = { House = "Vlad2", Units = { "dog", "dog", "dog", "e2", "e2" }, Max = 2, Targets = { "Infantry", "Any" } },
	["!WHAttack02"] = { House = "Vlad2", Units = { "apoc", "apoc" }, Max = 1, Gather = true, Targets = { "Power", "Building", "Any" } },
	["!WHAttack03"] = { House = "Vlad2", Units = { "htnk", "htnk", "htnk", "htnk", "htnk", "htnk" }, Max = 3, Gather = true, Targets = { "Power", "Building", "Any" } },
	["!WHAttack04"] = { House = "Vlad2", Units = { "engineer", "engineer", "engineer", "htk" }, Max = 2, Capture = true, Load = true,
		Destination = "Barracks", Targets = { "Factory", "Building" } },
	["!WHAttack05"] = { House = "Vlad2", Units = { "dog", "dog", "dog", "dog", "dog" }, Max = 1, Targets = { "Infantry" } },
	["!WHAttack06"] = { House = "Vlad2", Units = { "htk", "htk", "shk", "shk", "shk", "shk", "shk", "shk", "shk", "shk", "shk", "shk" }, Max = 3,
		Load = true, Via = { 11 }, Destination = "ConYard", Targets = { "Building", "Any" } },
	["!WHAttack07"] = { House = "Vlad2", Units = { "apoc", "apoc", "apoc" }, Max = 3, Targets = { "Vehicle", "Factory", "Building", "Any" } },
	["!WHAttack08"] = { House = "Vlad2", Units = { "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "shk", "shk", "shk", "shk", "shk" },
		Max = 1, Gather = true, Veteran = 1, Targets = { "Defense", "Vehicle", "ConYard", "Building", "Any" } },
	["!WHAttack09"] = { House = "Vlad2", Units = { "dron", "dron" }, Max = 1, Targets = { "Vehicle", "Infantry", "Vehicle", "Harvester", "Any" } },
	["!WHAttack10"] = { House = "Vlad2", Units = { "shk", "shk", "shk", "shk", "shk", "shk", "shk" }, Max = 1, Targets = { "Vehicle", "Factory", "Power", "Any" } },
	["!WHAttack11"] = { House = "Vlad2", Units = { "dron", "dron" }, Max = 1, Via = { 11 }, Targets = { "Harvester", "Vehicle", "Any" } },
	["!WHAttack12"] = { House = "Vlad2", Units = { "deso", "deso", "deso", "deso" }, Max = 1, Targets = { "Infantry" } },
	["!WHAttack13"] = { House = "Vlad2", Units = { "apoc", "apoc", "apoc", "apoc" }, Max = 1, Targets = { "Vehicle", "Defense", "Vehicle", "Building", "Any" } },
	["!WHAttack14"] = { House = "Vlad2", Units = { "apoc" }, Max = 1, Targets = { "Vehicle", "Defense", "Vehicle", "Building", "Any" } },
	["!WHBaseDef1"] = { House = "Vlad2", Units = { "htnk", "htnk", "htnk" }, Max = 1, Guard = true, Via = { 28 } },
	["!WHBaseDef2"] = { House = "Vlad2", Units = { "htk", "htk", "htk" }, Max = 1, Guard = true },
	["!WHBaseDef3"] = { House = "Vlad2", Units = { "e2", "e2", "e2", "e2", "e2", "dog", "dog", "dog" }, Max = 2, Guard = true },
	HarrassInfantry = { House = "Vlad2", Units = { "deso", "deso", "deso", "deso" }, Max = 2, Targets = { } },
	Scouts1 = { House = "Vlad2", Units = { "e2", "e2", "e2", "e2", "e2", "flakt", "flakt", "flakt", "flakt", "flakt" }, Max = 3,
		Via = { 13 }, Destination = "ConYard", Targets = { "Infantry", "Any" } },
	Paratroopers = { House = "Vlad1", Units = { "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2" },
		Targets = { "Any" } }
}

-- [AITriggerTypes]: team (and second team), condition, starting weight, difficulties.
-- Conditions: Own = the house owns at least N; Enemy = the player owns at least N; Power = the player's power
-- is low ("yellow") or critical ("red").
All = { easy = true, normal = true, hard = true }
NormalHard = { normal = true, hard = true }
AITriggers = {
	Vlad1 = {
		{ Team = "BaseDef1", Own = { "naweap", 1 }, Weight = 60, Diff = All },
		{ Team = "BaseDef2", Own = { "naweap", 1 }, Weight = 60, Diff = All },
		{ Team = "!Attack01", Enemy = { "tesla", 1 }, Weight = 50, Diff = NormalHard },
		{ Team = "!Attack02", Enemy = { "napowr", 2 }, Weight = 60, Diff = All },
		{ Team = "!Attack04", Team2 = "!WHAttack03", Own = { "naweap", 1 }, Weight = 60, Diff = All },
		{ Team = "!Attack03", Enemy = { "narefn", 3 }, Weight = 40, Diff = NormalHard },
		{ Team = "!Attack05", Enemy = { "tesla", 2 }, Weight = 60, Diff = NormalHard },
		{ Team = "!Attack06", Power = "red", Weight = 60, Diff = All }
	},
	Vlad2 = {
		{ Team = "!WHAttack06", Power = "yellow", Weight = 60, Diff = All },
		{ Team = "!WHAttack07", Team2 = "!WHAttack09", Enemy = { "apoc", 5 }, Weight = 50, Diff = NormalHard },
		{ Team = "!WHAttack08", Team2 = "!WHAttack08", Power = "red", Weight = 50, Diff = All },
		{ Team = "!WHBaseDef1", Own = { "naweap", 1 }, Weight = 40, Diff = All },
		{ Team = "!WHBaseDef2", Own = { "naweap", 1 }, Weight = 50, Diff = NormalHard },
		{ Team = "!WHBaseDef3", Own = { "nahand", 1 }, Weight = 50, Diff = All },
		{ Team = "!WHAttack09", Enemy = { "naweap", 1 }, Weight = 40, Diff = NormalHard },
		{ Team = "!WHAttack03", Enemy = { "narefn", 2 }, Weight = 50, Diff = All },
		{ Team = "!WHAttack10", Enemy = { "naweap", 1 }, Weight = 60, Diff = All },
		{ Team = "!WHAttack11", Enemy = { "narefn", 1 }, Weight = 50, Diff = NormalHard },
		{ Team = "!WHAttack12", Own = { "nahand", 1 }, Weight = 50, Diff = All },
		{ Team = "!WHAttack01", Enemy = { "nahand", 1 }, Weight = 60, Diff = All },
		{ Team = "!WHAttack02", Enemy = { "apoc", 4 }, Weight = 50, Diff = NormalHard },
		{ Team = "!WHAttack04", Power = "yellow", Weight = 60, Diff = NormalHard },
		{ Team = "!WHAttack05", Own = { "nahand", 2 }, Weight = 70, Diff = NormalHard },
		{ Team = "!WHAttack13", Enemy = { "narefn", 2 }, Weight = 60, Diff = { hard = true } },
		{ Team = "!WHAttack14", Enemy = { "apoc", 3 }, Weight = 40, Diff = { easy = true } }
	}
}

-- Vladimir's northern base nodes ([Vlad2 House] NodeCount=8): rebuilt while its Construction Yard stands.
BaseNodes = { "Structure1029819", "Structure1029822", "Structure1029825", "Structure1029831", "Structure1029832",
	"Structure1029835", "Structure1029838", "Structure1029841" }

-- [Monument crates]: trigger, crates (RA2 crate types 10 speed, 14 veteran; false = untyped: random by the map's
-- [Powerups] weights) with their waypoints.
Monuments = {
	{ "SmithCastleDestroy", { { false, 9 }, { "crate.speed", 25 } } },
	{ "SmithDestroyed", { { "crate.veteran", 18 }, { false, 30 } } },
	{ "WashDestroyed", { { false, 3 } } },
	{ "MonLincolnDestroyed", { { "crate.veteran", 10 }, { false, 8 } } },
	{ "MonJeffersonDestroyed", { { false, 54 } } }
}
CrateWeights = { { "crate.armor", 20 }, { "crate.firepower", 20 }, { "crate.money", 100 }, { "crate.reveal", 5 },
	{ "crate.speed", 20 }, { "crate.veteran", 30 } }

InfantryTypes = { e1 = true, e2 = true, shk = true, flakt = true, dog = true, engineer = true, deso = true, ivan = true,
	ctech = true, civ1 = true, civ2 = true, civ3 = true, terror = true }
VehicleTypes = { htnk = true, htk = true, v3 = true, apoc = true, dron = true, harv = true }

Quarry = {
	Any = function(a) return true end,
	Building = function(a) return a.HasProperty("StartBuildingRepairs") end,
	Infantry = function(a) return InfantryTypes[a.Type] == true end,
	Vehicle = function(a) return a.HasProperty("Move") and not InfantryTypes[a.Type] end,
	Harvester = function(a) return a.Type == "harv" end,
	Defense = function(a) return a.Type == "nalasr" or a.Type == "tesla" or a.Type == "naflak" end,
	Power = function(a) return a.Type == "napowr" or a.Type == "nanrct" end,
	Factory = function(a) return a.Type == "nahand" or a.Type == "naweap" or a.Type == "nayard" or a.Type == "nacnst" end,
	Refinery = function(a) return a.Type == "narefn" end,
	ConYard = function(a) return a.Type == "nacnst" end,
	Barracks = function(a) return a.Type == "nahand" end,
	Lab = function(a) return a.Type == "natech" end
}

WorldLoaded = function()
	USSR = Player.GetPlayer("Player")
	Vlad1 = Player.GetPlayer("Vlad1")
	Vlad2 = Player.GetPlayer("Vlad2")
	CivilianArmy = Player.GetPlayer("CivilianArmy")
	Civilians = Player.GetPlayer("Civilian1")
	Neutral = Player.GetPlayer("Neutral")
	Houses = { Vlad1 = Vlad1, Vlad2 = Vlad2 }

	RA2.InitPlayer(USSR)
	Difficulty = Difficulty or "normal"
	USSR.Cash = math.max(0, USSR.Cash + MoneyDelta[Difficulty])

	WhiteHouse = RA2.Tagged("WHDestroyed")[1]
	PsychicBeacon = RA2.Tagged("Beacon Speech")[1]
	Fired = { }
	TeamsBuilt = 0
	ActiveTeams = { }
	RA2.FocusCamera(RA2.WPos(98))

	-- The original AI sees the whole map; RV's computer players need vision to attack.
	Utils.Do({ Vlad1, Vlad2 }, function(p)
		Actor.Create("sov08.revealmap", true, { Owner = p, Location = WhiteHouse.Location })
	end)
	-- Units that start with the Harvest mission.
	Utils.Do(Utils.Concat(Vlad1.GetActorsByType("harv"), Vlad2.GetActorsByType("harv")), function(h) h.FindResources() end)

	SetupObjective()
	SetupVladimir()
	SetupGarrisons()
	SetupMonuments()
	SetupHints()
	SetupAmbience()
	SetupFailure()
end

-- Elapsed scenario time in seconds. Tests may fast-forward it with ClockSkip.
Elapsed = function()
	return math.floor(DateTime.GameTime / DateTime.Seconds(1)) + (ClockSkip or 0)
end

At = function(at, fn)
	local check
	check = function()
		if Elapsed() >= at then
			fn()
			return
		end
		Trigger.AfterDelay(5, check)
	end
	check()
end

Active = function()
	return not WhiteHouseTaken and not PlayerLost
end

-- [!!DeliverObjective], [RepeatObjective], [WHCaptured], [WHDestroyed], [WhiteHouseTaken2], [Reveal Monuments]
SetupObjective = function()
	WhiteHouseObjective = USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov08a"))
	RA2.Speech("EVA_EstablishBattlefieldControl")
	Trigger.AfterDelay(DateTime.Seconds(4), function() RA2.Speech("EVA_BattlefieldControlOnline") end)
	Utils.Do({ 5, 9, 18, 10 }, function(n) RA2.Reveal(n) end)

	At(5, function()
		RA2.Message("MISSION:Sov08a")
		RA2.Speech("EVA_NewObjectiveReceived")
		RA2.Reveal(21)
		RA2.Ping(21, HSLColor.Red)
		local remind
		remind = function(at)
			At(at, function()
				if not Active() then return end
				RA2.Message("MISSION:Sov08a")
				remind(at + 200)
			end)
		end
		remind(205)
	end)

	local taken = function(how)
		if WhiteHouseTaken or PlayerLost then return end
		WhiteHouseTaken = how
		RA2.Reveal(21)
		Trigger.AfterDelay(DateTime.Seconds(9), function() USSR.MarkCompletedObjective(WhiteHouseObjective) end)
	end
	Trigger.OnKilled(WhiteHouse, function() taken("destroyed") end)
	Trigger.OnCapture(WhiteHouse, function() taken("captured") end)
	local watch
	watch = function()
		if WhiteHouse.IsDead or WhiteHouseTaken then return end
		if WhiteHouse.Owner == USSR then
			taken("captured")
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(1), watch)
	end
	watch()
end

-- [StartPatrols], [EliteApocGuard - H only], [Drop Paratroopers] x3, [Send Scouts], [Vlad2 Production],
-- [Vlad1 Production], [DesolatorSquad], [SendTanks-Deso], [HuntAtBaseDie]
SetupVladimir = function()
	At(1, function()
		Fired["StartPatrols"] = true
		-- ConscriptPatrol: from wp2 along 78-81 and back.
		local conscripts = Reinforcements.Reinforce(Vlad2, E2x5, { ArrivalCell(2) }, 2)
		local route = { RA2.WP(78), RA2.WP(79), RA2.WP(80), RA2.WP(81), RA2.WP(80), RA2.WP(79) }
		Utils.Do(conscripts, function(c) c.Patrol(route, true, 0) end)
		-- ShockPatrol: between wp4 and wp0.
		local shocks = Reinforcements.Reinforce(Vlad1, { "shk", "shk" }, { ArrivalCell(4) }, 2)
		Utils.Do(shocks, function(s) s.Patrol({ RA2.WP(4), RA2.WP(0) }, true, 0) end)
	end)

	if Difficulty == "hard" then
		At(10, function()
			Fired["EliteApocGuard"] = true
			-- VeteranLevel=3: elite.
			EliteApocs = Reinforcements.Reinforce(Vlad2, { "apoc", "apoc" }, { ArrivalCell(15) }, 5)
			Utils.Do(EliteApocs, function(a)
				pcall(function() a.GiveLevels(3, true) end)
				a.AttackMove(RA2.WP(15), 3)
			end)
		end)
	end

	local paratroopers = function(name, wp)
		if not Active() then return end
		Fired[name] = true
		-- Paratroopers: VeteranLevel=2.
		RA2.Paradrop(Vlad1, Teams.Paratroopers.Units, RA2.WP(wp), function(u)
			pcall(function() u.GiveLevels(1, true) end)
			u.Hunt()
			IdleHunt(u)
		end)
	end
	if Difficulty ~= "easy" then
		At(60, function() paratroopers("Drop Paratroopers 60", 14) end)
	end
	At(120, function() paratroopers("Drop Paratroopers 120", 17) end)
	At(210, function() paratroopers("Drop Paratroopers 210", 16) end)

	At(200, function()
		if not Active() then return end
		Fired["Send Scouts"] = true
		local scouts = Reinforcements.Reinforce(Vlad2, Teams.Scouts1.Units, { ArrivalCell(22) }, 2)
		RunTeam(scouts, Teams.Scouts1)
	end)

	At(250, function()
		Fired["Vlad2 Production"] = true
		Vlad2Producing = true
		StartAI(Vlad2, AITriggers.Vlad2, RA2.WP(28))
		SetupRebuild()
	end)
	At(300, function()
		Fired["Vlad1 Production"] = true
		StartAI(Vlad1, AITriggers.Vlad1, RA2.WP(1))
	end)

	-- "Create Team": Vladimir's northern base builds the Desolators.
	At(600, function()
		Fired["DesolatorSquad"] = true
		BuildTeam("HarrassInfantry")
	end)
	At(800, function()
		Fired["SendTanks-Deso"] = true
		BuildTeam("!WHAttack12")
	end)

	-- [HuntAtBaseDie]: Vlad1 loses 18 buildings: everything hunts and the rest of the base is sold. Buildings it gets
	-- later (garrisoned civilian buildings, anything built) are counted too.
	local lost = 0
	local watched = { }
	local counted = function(b)
		local key = tostring(b)
		if watched[key] then return end
		watched[key] = true
		Trigger.OnKilled(b, function()
			if b.Owner ~= Vlad1 then return end
			lost = lost + 1
			Vlad1BuildingsLost = lost
			if lost ~= 18 or not Active() then return end
			Vlad1Hunting = true
			Utils.Do(Vlad1.GetActors(), function(a)
				if a.IsDead then return end
				if a.HasProperty("Hunt") then
					a.Stop()
					a.Hunt()
					IdleHunt(a)
				elseif a.HasProperty("StartBuildingRepairs") then
					pcall(function() a.Sell() end)
				end
			end)
		end)
	end
	local scan
	scan = function()
		Utils.Do(Utils.Where(Vlad1.GetActors(), function(a) return not a.IsDead and a.HasProperty("StartBuildingRepairs") end), counted)
		Trigger.AfterDelay(DateTime.Seconds(2), scan)
	end
	scan()
end

-- Whether a cell lies in the playable area (isometric cell -> map cell, as CPos.ToMPos).
Inside = function(cell)
	local v = cell.X + cell.Y
	local d = cell.X - cell.Y
	local u = d >= 0 and math.floor(d / 2) or -math.floor(-d / 2)
	return u >= MapBounds.Left and u < MapBounds.Right and v >= MapBounds.Top and v < MapBounds.Bottom
end

ArrivalCell = function(n)
	local cell = RA2.WP(n)
	if Inside(cell) then return cell end
	return Map.ClosestEdgeCell(cell)
end

-- [GarrisonTroops]: Garrison3 (Vlad1) at wp7 into the Washington building there, Garrison2 and Garrison1 (Vlad2)
-- at wp13 and wp29.
SetupGarrisons = function()
	-- A garrisoned building fights for whoever is inside (and goes back to the city once empty).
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

	At(2, function()
		Fired["GarrisonTroops"] = true
		GarrisonOrders = 0
		Utils.Do({ { Vlad1, 7, "cawash05" }, { Vlad2, 13, "cawash07" }, { Vlad2, 29, "canewy12" } }, function(g)
			local building = Nearest(Civilians.GetActorsByType(g[3]), RA2.WP(g[2]))
			local squad = Reinforcements.Reinforce(g[1], { "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2" }, { ArrivalCell(g[2]) }, 2)
			if building and building.HasProperty("GarrisonerCount") then
				GarrisonOrders = GarrisonOrders + 1
				-- Orders of the rest of the squad are dropped when the building changes owner as the first ones get
				-- in: re-issue them to idle members for a while.
				local tries = 0
				local enter
				enter = function()
					if building.IsDead then return end
					Utils.Do(RA2.Alive(squad), function(c)
						if c.IsInWorld and c.IsIdle then c.EnterGarrisonable(building) end
					end)
					tries = tries + 1
					if tries < 20 then Trigger.AfterDelay(DateTime.Seconds(2), enter) end
				end
				enter()
			end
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

Distance = function(a, b)
	return math.abs(a.X - b.X) + math.abs(a.Y - b.Y)
end

PlayerTargets = function(filter)
	return Utils.Where(USSR.GetActors(), function(a)
		return not a.IsDead and a.IsInWorld and a.HasProperty("Health") and filter(a)
	end)
end

FirstTarget = function(quarries, from, extra)
	for _, q in ipairs(quarries) do
		local target = Nearest(PlayerTargets(function(a) return Quarry[q](a) and (not extra or extra(a)) end), from)
		if target then return target end
	end
end

PlayerOwns = function(type, count)
	return #Utils.Where(USSR.GetActorsByType(type), function(a) return not a.IsDead end) >= (count or 1)
end

-- The AI houses: every TeamDelay seconds one AI trigger whose condition holds on this difficulty is picked by
-- weight, if its team has fewer than Max out, and its team(s) are built at the house's factories.
StartAI = function(house, triggers, home)
	Utils.Do(house.GetActors(), function(a)
		if a.HasProperty("Stance") and a.HasProperty("Move") then a.Stance = "AttackAnything" end
	end)
	local busy = false
	local tick
	tick = function()
		if not Active() then return end
		Trigger.AfterDelay(DateTime.Seconds(TeamDelay[Difficulty]), tick)
		if busy then return end

		local eligible, total = { }, 0
		Utils.Do(triggers, function(t)
			if not t.Diff[Difficulty] then return end
			if t.Own and #Utils.Where(house.GetActorsByType(t.Own[1]), function(a) return not a.IsDead end) < t.Own[2] then return end
			if t.Enemy and not PlayerOwns(t.Enemy[1], t.Enemy[2]) then return end
			if t.Power == "yellow" and USSR.PowerState == "Normal" then return end
			if t.Power == "red" and USSR.PowerState ~= "Critical" then return end
			if TeamsOut(t.Team) >= Teams[t.Team].Max then return end
			eligible[#eligible + 1] = t
			total = total + t.Weight
		end)
		if total == 0 then return end

		local roll = Utils.RandomInteger(0, total)
		local pick = eligible[#eligible]
		for _, t in ipairs(eligible) do
			roll = roll - t.Weight
			if roll < 0 then
				pick = t
				break
			end
		end

		-- Like the original AI, the houses pay for their teams (starting credits plus their War Miners' ore).
		local cost = TeamCost(pick.Team) + (pick.Team2 and TeamCost(pick.Team2) or 0)
		if not Spend(house, cost) then return end
		busy = true
		BuildTeam(pick.Team, function() busy = false end, true)
		if pick.Team2 then BuildTeam(pick.Team2, nil, true) end
	end
	tick()
end

TeamCost = function(name)
	local cost = 0
	Utils.Do(Teams[name].Units, function(t) cost = cost + Actor.Cost(t) end)
	return cost
end

-- Takes `cost` from the house's credits and stored ore; false (and nothing taken) if it can't pay.
Spend = function(house, cost)
	if house.Cash + house.Resources < cost then return false end
	local fromCash = math.min(house.Cash, cost)
	house.Cash = house.Cash - fromCash
	house.Resources = house.Resources - (cost - fromCash)
	Spent = Spent or { }
	Spent[house.InternalName] = (Spent[house.InternalName] or 0) + cost
	return true
end

-- How many teams of a type still have a living member (TeamTypes Max= limits teams, not units).
TeamsOut = function(name)
	return #Utils.Where(ActiveTeams[name] or { }, function(units) return #RA2.Alive(units) > 0 end)
end

FactoryFor = function(unit)
	return VehicleTypes[unit] and "naweap" or "nahand"
end

-- A team built at its house's factories (Vlad2 builds the northern base's teams even when Vlad1 asks for them).
BuildTeam = function(name, done, paid)
	local team = Teams[name]
	local house = Houses[team.House]
	if not paid and not Spend(house, TeamCost(name)) then
		-- "Create Team" with no money: try again in a while.
		Trigger.AfterDelay(DateTime.Seconds(30), function() if Active() then BuildTeam(name, done) end end)
		return
	end
	RA2.BuildTeam(house, team.Units, FactoryFor, function(units)
		if done then done() end
		if #units == 0 or not Active() then return end
		TeamsBuilt = TeamsBuilt + 1
		BuiltByName = BuiltByName or { }
		BuiltByName[name] = (BuiltByName[name] or 0) + 1
		ActiveTeams[name] = ActiveTeams[name] or { }
		table.insert(ActiveTeams[name], units)
		if team.Veteran then
			Utils.Do(units, function(u) pcall(function() u.GiveLevels(team.Veteran, true) end) end)
		end
		RunTeam(units, team)
	end)
end

RunTeam = function(units, team)
	units = RA2.Alive(units)
	if #units == 0 then return end

	if team.Guard then
		Utils.Do(units, function(u)
			Utils.Do(team.Via or { }, function(n) u.Move(RA2.WP(n), 3) end)
			u.AttackMove(team.Via and RA2.WP(team.Via[#team.Via]) or u.Location, 3)
		end)
		return
	end

	if #team.Targets == 0 then
		-- HarrassInfantry: hunt.
		Utils.Do(units, function(u) u.Hunt() IdleHunt(u) end)
		return
	end

	if team.Load then
		LoadAndRide(units, team)
		return
	end

	local go = function()
		local engineers = Utils.Where(units, function(u) return u.Type == "engineer" end)
		local others = Utils.Where(units, function(u) return u.Type ~= "engineer" end)
		Utils.Do(engineers, function(e) CaptureRun(e, team.Targets) end)
		TeamAttack(others, team.Targets)
	end

	local via = team.Via or { }
	if team.Destination then
		local target = FirstTarget({ team.Destination }, units[1].Location)
		if target then via = Utils.Concat(via, { target.Location }) end
	end
	if team.Gather then
		-- "Gather at enemy base": a few cells short of the player's Construction Yard (or anything).
		local target = FirstTarget({ "ConYard", "Building", "Any" }, units[1].Location)
		if target then
			local c = target.Location
			local f = units[1].Location
			via = { CPos.New(c.X + math.max(-8, math.min(8, f.X - c.X)), c.Y + math.max(-8, math.min(8, f.Y - c.Y))) }
		end
	end
	if #via > 0 then
		MoveVia(units, via, go)
	else
		go()
	end
end

-- Moves along waypoints (numbers) or cells, then fn() once the first unit has arrived or stopped moving.
MoveVia = function(units, via, fn)
	local cells = { }
	Utils.Do(via, function(v)
		cells[#cells + 1] = type(v) == "number" and RA2.WP(v) or v
	end)
	Utils.Do(units, function(u)
		Utils.Do(cells, function(c) u.AttackMove(c, 4) end)
	end)
	local waited = 0
	local check
	check = function()
		waited = waited + 1
		local alive = RA2.Alive(units)
		if #alive == 0 then return end
		local last = cells[#cells]
		local arrived = Utils.Any(alive, function(u) return u.IsInWorld and Distance(u.Location, last) <= 5 end)
		local idle = Utils.All(alive, function(u) return not u.IsInWorld or u.IsIdle end)
		if arrived or idle or waited > 180 then
			fn()
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(1), check)
	end
	Trigger.AfterDelay(DateTime.Seconds(1), check)
end

-- "Load onto Transport" ... "Unload": the infantry climbs into the Flak Tracks (5 each), they drive to their
-- destination (via waypoints), unload, and everyone attacks; Engineers capture.
LoadAndRide = function(units, team)
	local tracks = Utils.Where(units, function(u) return u.Type == "htk" end)
	local riders = Utils.Where(units, function(u) return u.Type ~= "htk" end)
	for i, r in ipairs(riders) do
		local t = tracks[math.floor((i - 1) / 5) % math.max(1, #tracks) + 1]
		if t and not t.IsDead then r.EnterTransport(t) end
	end
	Trigger.AfterDelay(DateTime.Seconds(6), function()
		local alive = RA2.Alive(tracks)
		if #alive == 0 then
			RunTeam(riders, { Targets = team.Targets })
			return
		end
		local via = { }
		Utils.Do(team.Via or { }, function(n) via[#via + 1] = RA2.WP(n) end)
		local target = FirstTarget({ team.Destination or "Building" }, alive[1].Location)
		if target then via[#via + 1] = target.Location end
		local unload = function()
			Utils.Do(RA2.Alive(tracks), function(t)
				if t.PassengerCount > 0 then
					t.Stop()
					t.UnloadPassengers()
				end
			end)
			Trigger.AfterDelay(DateTime.Seconds(3), function()
				local everyone = Utils.Where(RA2.Alive(units), function(u) return u.IsInWorld end)
				local engineers = Utils.Where(everyone, function(u) return u.Type == "engineer" end)
				Utils.Do(engineers, function(e) CaptureRun(e, team.Targets) end)
				TeamAttack(Utils.Where(everyone, function(u) return u.Type ~= "engineer" end), team.Capture and { "Factory", "Building", "Any" } or team.Targets)
			end)
		end
		if #via == 0 then unload() else MoveVia(alive, via, unload) end
	end)
end

-- A team works through its quarry list like the original scripts: closest target of the first class that
-- exists, then the next, and finally hunt.
TeamAttack = function(units, quarries)
	local lastSeen = { }
	local step
	step = function()
		if #RA2.Alive(units) == 0 or not Active() then return end
		-- Units created this tick or riding a transport are not in the world yet.
		local alive = Utils.Where(RA2.Alive(units), function(u) return u.IsInWorld end)
		if #alive == 0 then
			Trigger.AfterDelay(DateTime.Seconds(2), step)
			return
		end
		local target = FirstTarget(quarries, alive[1].Location)
		Utils.Do(alive, function(u)
			if not u.IsIdle then return end
			if not target then
				if u.HasProperty("Hunt") then u.Hunt() end
				return
			end
			local key = tostring(u)
			local last = lastSeen[key]
			if Distance(u.Location, target.Location) <= 6 and u.HasProperty("Attack") and u.CanTarget(target) then
				u.Attack(target, true, true)
			elseif last and last.X == u.Location.X and last.Y == u.Location.Y and u.HasProperty("Hunt") then
				u.Hunt()
			else
				local clamp = function(v) return math.max(-3, math.min(3, v)) end
				local dx, dy = u.Location.X - target.Location.X, u.Location.Y - target.Location.Y
				u.AttackMove(CPos.New(target.Location.X + clamp(dx), target.Location.Y + clamp(dy)), 2)
			end
			lastSeen[key] = u.Location
		end)
		Trigger.AfterDelay(DateTime.Seconds(4), step)
	end
	step()
end

-- Engineers "attack" buildings by capturing them.
CaptureRun = function(e, quarries)
	local target
	local step
	step = function()
		if e.IsDead or not Active() then return end
		if not e.IsInWorld then
			Trigger.AfterDelay(DateTime.Seconds(2), step)
			return
		end
		if not target or target.IsDead or target.Owner ~= USSR then
			target = FirstTarget(quarries, e.Location, function(a) return a.HasProperty("StartBuildingRepairs") and e.CanCapture(a) end)
			if not target then
				Trigger.AfterDelay(DateTime.Seconds(5), step)
				return
			end
			e.Stop()
			e.Capture(target)
		elseif e.IsIdle then
			e.Capture(target)
		end
		Trigger.AfterDelay(DateTime.Seconds(3), step)
	end
	step()
end

-- [Vlad2 House] base nodes: a destroyed node is rebuilt in place while the Construction Yard stands.
SetupRebuild = function()
	local conyard = Map.NamedActor("Structure1029694")
	local watch
	watch = function(building)
		local type, cell = building.Type, building.Location
		Trigger.OnKilled(building, function()
			local rebuild
			rebuild = function()
				if not Active() or not conyard or conyard.IsDead or conyard.Owner ~= Vlad2 then return end
				local blocked = #RA2.ActorsNear(cell, 1, function(a) return a.HasProperty("Move") end) > 0
				if blocked then
					Trigger.AfterDelay(DateTime.Seconds(10), rebuild)
					return
				end
				-- The rebuilt node is paid for like a new building.
				if not Spend(Vlad2, Actor.Cost(type)) then
					Trigger.AfterDelay(DateTime.Seconds(30), rebuild)
					return
				end
				local b = Actor.Create(type, true, { Owner = Vlad2, Location = cell })
				Rebuilt = (Rebuilt or 0) + 1
				watch(b)
			end
			Trigger.AfterDelay(DateTime.Seconds(RebuildDelay), rebuild)
		end)
	end
	Utils.Do(BaseNodes, function(name)
		local b = Map.NamedActor(name)
		if b and not b.IsDead and b.Owner == Vlad2 then watch(b) end
	end)
end

-- [SmithCastleDestroy], [SmithDestroyed], [WashDestroyed], [MonLincolnDestroyed], [MonJeffersonDestroyed]
SetupMonuments = function()
	CratesDropped = 0
	Utils.Do(Monuments, function(m)
		Utils.Do(RA2.Tagged(m[1]), function(b)
			Trigger.OnKilled(b, function()
				Utils.Do(m[2], function(c)
					local type = c[1] or RandomCrate()
					Actor.Create(type, true, { Owner = Neutral, Location = RA2.WP(c[2]) })
					CratesDropped = CratesDropped + 1
				end)
				RA2.Sound("Bonus")
			end)
		end)
	end)
end

RandomCrate = function()
	local total = 0
	Utils.Do(CrateWeights, function(w) total = total + w[2] end)
	local roll = Utils.RandomInteger(0, total)
	for _, w in ipairs(CrateWeights) do
		roll = roll - w[2]
		if roll < 0 then return w[1] end
	end
	return "crate.money"
end

-- [Monument Speech], [VladTaunt], [Beacon Speech]
SetupHints = function()
	RA2.OnOwned({ "narefn" }, function()
		MonumentHint = true
		RA2.Speech("Mis_S8_SofiaMonHint")
		RA2.Message("MISSION:Sov08b")
	end)

	-- "Crosses Horizontal Line": a player unit north of the line through the cell tag.
	local line = RA2Data.CellTags["VladTaunt"][1].Y
	local watch
	watch = function()
		local crossed = Utils.Any(USSR.GetActors(), function(a)
			return not a.IsDead and a.IsInWorld and a.HasProperty("Move") and a.Location.Y <= line
		end)
		if crossed then
			VladTaunted = true
			RA2.RadarMovie("s08_p01e.bik")
			return
		end
		-- (Often: the line runs through Vladimir's Tesla Coils, which kill infantry fast.)
		Trigger.AfterDelay(5, watch)
	end
	watch()

	if PsychicBeacon then
		Trigger.OnKilled(PsychicBeacon, function()
			BeaconDestroyed = true
			RA2.Speech("Mis_S8_SofiaBeaconDest")
		end)
	end
end

-- [PlayerLoss]: every unit and building lost.
SetupFailure = function()
	local check
	check = function()
		if WhiteHouseTaken then return end
		local alive = Utils.Where(USSR.GetActors(), function(a)
			return a.HasProperty("Health") and not a.IsDead and string.sub(a.Type, 1, 7) ~= "pdplane"
		end)
		if #alive == 0 then
			PlayerLost = true
			USSR.MarkFailedObjective(WhiteHouseObjective)
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), check)
	end
	Trigger.AfterDelay(DateTime.Seconds(5), check)
end

-- [Water], [Birds]
SetupAmbience = function()
	local sounds = {
		{ "_Amb_WavesLake", 20 }, { "_Amb_WavesLake", 23 }, { "_Amb_WavesLake", 24 }, { "_Amb_WavesLake", 51 },
		{ "_Amb_UrbanMurmur1", 44 }, { "_Amb_UrbanMurmur2", 52 }, { "_Amb_OceanLight", 45 }, { "_Amb_OceanLight", 46 },
		{ "_Amb_OceanLight", 47 }, { "_Amb_OceanLight", 48 }, { "_Amb_OceanLight", 49 }, { "_Amb_BirdsBeach", 50 },
		{ "_Amb_BirdsPark", 33 }, { "_Amb_BirdsTemperate1", 34 }, { "_Amb_BirdsPark", 35 }, { "_Amb_BirdsTemperate1", 36 },
		{ "_Amb_BirdsPark", 37 }, { "_Amb_BirdsTemperate1", 38 }, { "_Amb_BirdsPark", 39 }, { "_Amb_BirdsTemperate1", 40 },
		{ "_Amb_BirdsPark", 41 }, { "_Amb_BirdsTemperate1", 42 }, { "_Amb_BirdsPark", 43 }, { "_Amb_BirdsBeach", 53 }
	}
	Utils.Do(sounds, function(s) RA2.Ambient(s[1], s[2]) end)
end
