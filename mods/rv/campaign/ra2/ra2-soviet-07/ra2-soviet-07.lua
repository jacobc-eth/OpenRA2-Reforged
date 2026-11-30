--[[
   Copyright (c) The OpenRA Developers and Contributors
   This file is part of OpenRA, which is free software. It is made
   available to you under the terms of the GNU General Public License
   as published by the Free Software Foundation, either version 3 of
   the License, or (at your option) any later version. For more
   information, see COPYING.
]]

-- Red Alert 2, Soviet mission 7: "Operation: Chrono Defense" (Siberia).
-- A Lua re-implementation of the original map triggers (SOV07S.MAP). Map, briefing, text and speech are
-- converted from the player's own game files at startup; see ra2-campaign.lua and campaign/ra2/missions.yaml.
--
-- Flow (original trigger names in brackets):
--  1. Objective: defend the Battle Lab against waves of Allied attackers [!DeliverObjective]. A countdown shows
--     when the next wave arrives [1st-6th Timer].
--  2. For 42 minutes the Allies send waves through the Chronosphere and by air [Sniper, Sniper/GI, GI/Tank/Rkt,
--     IFVs, MoreSpies (Normal/Hard), GI/Tanks/Prism, Rocketeers x2, Tank/Harrier/Rkt, GI/IFV/Solar, GI/Harriers,
--     2Snipers, Eng/Rkt/GI-IFV, Engineers (Normal/Hard), GI-IFV/Solar/Tanks, GI/Prism-DiffOnly (Hard), Spies x6,
--     Massive Last Attempt, Harriers/Prism-HardOnly (Hard), GIs-Solar--M/H Only], with Sofia's announcements.
--     Chrono teams warp in at their waypoints, Droppod teams are paradropped, Rocketeers and Harriers fly in.
--  3. A propaganda truck drives to the village [Propaganda Truck Start, PropEnableSpout]; every 7.5 minutes it
--     turns nine villagers against you [PropagandaSpout, AngryMob, AngryMob2] and the village refills
--     [TownRefill]. Its arrival is shown on the radar [PropTruckWarn]; destroying it reveals the map
--     [PropagandaTruckDestroyed]. Supply trucks head for the Allied camp at 30:00; if they get there, traitors
--     attack from the camp [SupplyTrucks, SuppliesArrived].
--  4. Capturing the Tech Outpost brings four Flak Troopers [CapturedOutpost]; destroying marked houses and tents
--     drops crates [HouseCrate1/2, Crate-Tent1/2]. Hints: spies [Hint-Spies(Movie), Hint-Spies(Audio)], Prism
--     Tanks [Hint-Prism], the Apocalypse tank [Hint-Apocalypse part1/2].
--  5. After the last wave, destroying every Allied unit wins [Massive Last Attempt, PlayerWin1, PlayerWin2];
--     stragglers hunt at 45:00 [MusterAnyStuckForces].
--  The Battle Lab destroyed, captured or infiltrated by a spy fails the mission [LabDestroyed, LabCaptured, LabSpied].
--
-- Not ported / approximated:
--  - Cosmetic actions with no Lua equivalent: "Make side cheer" [PlayerWin1, CheerMore], "Set Tab" and "Flash Cameo"
--    [Hint-Apocalypse part2], "Unlock input" [AmbientSounds1]. "Play Sound Effect At" for MCVMoveStart and Bonus
--    plays without a position (Media.PlaySound has none).
--  - [AITriggerTypesEnable] enables 107 global AI triggers, but no Allied house owns a factory, so none can build a
--    team: there is no AI production to port.
--  - [MakeBG1Hate], [MakeBG2Hate]: the Allied houses are the player's enemies from the start in the converted map.
--  - [MusterAnyStuckForces] leaves BadGuy2's spies out of "All to Hunt" (a hunting spy just walks into the base).
--  - [PropagandaSpout]/[AngryMob]/[AngryMob2]: ConvertedSoviets1 (change house) and ConvertedSoviets2 (attack) are one
--    step: nine villagers are replaced by armed copies owned by BadGuy1.
--  - The Propaganda Truck's own team (VeteranLevel=2) only recruits the pre-placed truck, so no promotion applies.

-- Starting money on top of the house's credits ([General] CampaignMoneyDeltaEasy/Hard).
MoneyDelta = { easy = 5000, normal = 0, hard = -10000 }

-- Seconds a chrono team stays frozen after warping in ([General] ChronoReinfDelay=140 frames).
ChronoDelay = 7

-- The playable area of the converted map (map.yaml Bounds, in map cells): units for a waypoint outside it enter
-- at the closest edge.
MapBounds = { Left = 2, Top = 28, Right = 90, Bottom = 162 }

-- Original labels used by this mission (the importer exports exactly the quoted names it finds):
-- "MISSION:Sov07a" "MISSION:Sov07b" "MISSION:Sov07c" "MISSION:Sov07d" "MISSION:Sov07e" "MISSION:Sov07f"
-- "MISSION:Sov07h" "MISSION:Sov07i" "MISSION:Sov07j" "MISSION:Sov07k" "MISSION:Sov07L"
-- "Mis_S7_SofiaChrono1" "Mis_S7_SofiaChrono2" "Mis_S7_SofiaChrono3" "Unit_Sofia_Spy" "Unit_Sofia_PrismTank"
-- "Unit_Sofia_Apocalypse" "MCVMoveStart" "Bonus"
-- "_Amb_WavesLake" "_Amb_River" "_Amb_WindCold" "_Amb_BirdsNightOwl"

-- TeamTypes: members, the original ScriptType as a quarry list (see Quarry), and how they arrive.
-- Droppod = paradropped; Guard = the script starts with a short area guard; Board = the GI/Engineer rides in the
-- IFV; Air = Harriers flying in from the closest edge; Spies = BadGuy2's spies.
GIs10 = { "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1" }
Teams = {
	["!Sniper - Inf"] = { Units = { "snipe" }, Droppod = true, Guard = true, Targets = { "Infantry", "Defense", "Infantry", "Any" } },
	["!Sniper/GI Squad - Inf"] = { Units = { "snipe", "e1", "e1", "e1", "e1" }, Droppod = true, Guard = true,
		Targets = { "Infantry", "Building", "Infantry", "Any" } },
	["!GI Rush (10) - Power"] = { Units = GIs10, Droppod = true, Guard = true, Targets = { "Power", "Building", "Any" } },
	["!GI Rush (10) - Buildings, Any"] = { Units = GIs10, Droppod = true, Guard = true, Targets = { "Building", "Any" } },
	["!Tank Team (2) - Def,Any"] = { Units = { "mtnk", "mtnk" }, Targets = { "Flak", "Defense", "Building", "Any" } },
	["!Tank Team (4) - Def,Any"] = { Units = { "mtnk", "mtnk", "mtnk", "mtnk" }, Targets = { "Flak", "Defense", "Building", "Any" } },
	["!Tank Team (4) - Def,Power"] = { Units = { "mtnk", "mtnk", "mtnk", "mtnk" }, Targets = { "Defense", "Power", "Building", "Vehicle", "Any" } },
	["!Tank Team (6) - Def, Battle Lab"] = { Units = { "mtnk", "mtnk", "mtnk", "mtnk", "mtnk", "mtnk" }, Targets = { "Defense", "Lab", "Building", "Any" } },
	["!Rocketeer (2) - BattleLab"] = { Units = { "jumpjet", "jumpjet" }, Targets = { "Lab", "Power", "Building", "Any" } },
	["!Rocketeer (3) - Buildings, Any"] = { Units = { "jumpjet", "jumpjet", "jumpjet" }, Targets = { "Building", "Any" } },
	["!Rocketeer (3) - Vehicles"] = { Units = { "jumpjet", "jumpjet", "jumpjet" }, Targets = { "Vehicle", "Any" } },
	["!Rocketeer (5) - Vehicles"] = { Units = { "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet" }, Targets = { "Vehicle", "Any" } },
	["!Rocketeer (5) - Vehicles, BatLab"] = { Units = { "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet" },
		Targets = { "Vehicle", "Lab", "Building", "Any" } },
	["!Rocketeer (3) - BaseDef,BatLab"] = { Units = { "jumpjet", "jumpjet", "jumpjet" }, Targets = { "Defense", "Lab", "Building", "Any" } },
	["!Rocketeer (4) - Flak,BaseDef"] = { Units = { "jumpjet", "jumpjet", "jumpjet", "jumpjet" }, Targets = { "Flak", "Defense", "Vehicle", "Any" } },
	["!Harriers (4) - Power"] = { Units = { "orca", "orca", "orca", "orca" }, Air = true, Targets = { "Power", "Vehicle" } },
	["!Harriers (5) - Refinery"] = { Units = { "orca", "orca", "orca", "orca", "orca" }, Air = true, Targets = { "Refinery", "Building", "Any" } },
	["!Harriers (6) - Battle Lab"] = { Units = { "orca", "orca", "orca", "orca", "orca", "orca" }, Air = true, Targets = { "Lab", "Building", "Any" } },
	["!IFV (2) -  Veh,Any"] = { Units = { "fv", "fv" }, Targets = { "Vehicle", "Building", "Any" } },
	["!GI/IFV Combo - Inf, Buildings Any"] = { Units = { "fv", "e1" }, Board = true, Targets = { "Infantry", "Building", "Any" } },
	["!GI/IFV Combo - Inf, Battle Lab"] = { Units = { "fv", "e1" }, Board = true, Targets = { "Infantry", "Lab", "Building", "Any" } },
	["!Solar Hint (3) - Veh,Def,Fact,Any"] = { Units = { "sref", "sref", "sref" }, PrismHint = true, Targets = { "Vehicle", "Defense", "Factory", "Any" } },
	["!Solar (3) - Veh,Def,Fact,Any"] = { Units = { "sref", "sref", "sref" }, Targets = { "Vehicle", "Defense", "Factory", "Any" } },
	["!Solar (4) - Veh,Def,Fact,Any"] = { Units = { "sref", "sref", "sref", "sref" }, Targets = { "Vehicle", "Defense", "Factory", "Any" } },
	["!Solar (6) - Fact,Ref,BattleLab"] = { Units = { "sref", "sref", "sref", "sref", "sref", "sref" }, Targets = { "Factory", "Refinery", "Lab", "Any" } },
	["!Spy (1) - Power"] = { Units = { "spy" }, Droppod = true, Guard = true, Spies = true, Targets = { "Power", "Radar", "Refinery", "Building" } },
	["!Spy (1) - Radar"] = { Units = { "spy" }, Droppod = true, Guard = true, Spies = true, Targets = { "Radar", "Power", "Refinery", "Building" } },
	["!Engineer (3), GI (10) - Battle Lab"] = { Units = { "engineer", "engineer", "engineer", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1" },
		Droppod = true, Guard = true, Targets = { "Power", "Lab", "Power", "Building", "Any" } },
	["!Engineer (4), GIs (10) - Battle Lab"] = { Units = { "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "engineer", "engineer", "engineer", "engineer" },
		Droppod = true, Guard = true, Targets = { "Refinery", "Lab", "Building", "Any" } },
	-- EngineerWarFactory / EngineerBarracks: the Engineer rides to the factory in the IFV, gets out and captures it.
	-- VeteranLevel=2: they arrive promoted.
	["!Engineer/IFV 1"] = { Units = { "fv", "engineer" }, Board = true, Veteran = 1, Targets = { "WarFactory", "Factory", "Building" } },
	["!Engineer/IFV 2"] = { Units = { "fv", "engineer" }, Board = true, Veteran = 1, Targets = { "Barracks", "Factory", "Building" } }
}

-- The timed triggers ("Elapsed Scenario Time", seconds): teams with their waypoint; Chrono = "Reinforcement by
-- Chrono". Diff limits a trigger to difficulties.
Waves = {
	{ 150, "Sniper", { { "!Sniper/GI Squad - Inf", 31 } }, Text = "MISSION:Sov07d", Speech = "Mis_S7_SofiaChrono1" },
	{ 250, "Spies 250", { { "!Spy (1) - Power", 26 } }, SpyHint = true },
	{ 320, "Sniper/GI", { { "!Sniper/GI Squad - Inf", 26 }, { "!GI Rush (10) - Buildings, Any", 27 } } },
	{ 400, "GI/Tank/Rkt", { { "!GI Rush (10) - Power", 28 }, { "!Tank Team (2) - Def,Any", 34, Chrono = true },
		{ "!Rocketeer (2) - BattleLab", 49 }, { "!Rocketeer (3) - Buildings, Any", 15 }, { "!GI Rush (10) - Buildings, Any", 35 } } },
	{ 650, "IFVs", { { "!IFV (2) -  Veh,Any", 68, Chrono = true } }, Text = "MISSION:Sov07e", Speech = "Mis_S7_SofiaChrono2", DogHint = true },
	{ 650, "Spies 650", { { "!Spy (1) - Power", 34 } } },
	{ 670, "MoreSpies", { { "!Spy (1) - Radar", 28 } }, Diff = { normal = true, hard = true } },
	{ 700, "GI/Tanks/Prism", { { "!Sniper/GI Squad - Inf", 37 }, { "!Tank Team (4) - Def,Any", 36, Chrono = true },
		{ "!Tank Team (6) - Def, Battle Lab", 35, Chrono = true }, { "!Solar Hint (3) - Veh,Def,Fact,Any", 26, Chrono = true } } },
	{ 850, "Rocketeers 850", { { "!Rocketeer (3) - Buildings, Any", 15 }, { "!Rocketeer (3) - Vehicles", 49 },
		{ "!Rocketeer (5) - Vehicles, BatLab", 17 } } },
	{ 1150, "Tank/Harrier/Rkt", { { "!Tank Team (4) - Def,Power", 11, Chrono = true }, { "!Harriers (4) - Power", 15 },
		{ "!Rocketeer (3) - Buildings, Any", 49 }, { "!Rocketeer (3) - Buildings, Any", 17 } }, Text = "MISSION:Sov07e", Speech = "Mis_S7_SofiaChrono2" },
	{ 1150, "Spies 1150", { { "!Spy (1) - Radar", 52 } } },
	{ 1300, "Rocketeers 1300", { { "!Rocketeer (3) - Buildings, Any", 15 }, { "!Rocketeer (4) - Flak,BaseDef", 17 },
		{ "!Rocketeer (3) - BaseDef,BatLab", 49 }, { "!Rocketeer (3) - Vehicles", 76 } } },
	{ 1600, "GI/IFV/Solar", { { "!IFV (2) -  Veh,Any", 67, Chrono = true }, { "!GI Rush (10) - Power", 28 },
		{ "!GI/IFV Combo - Inf, Buildings Any", 29, Chrono = true }, { "!GI/IFV Combo - Inf, Buildings Any", 30, Chrono = true },
		{ "!Solar (6) - Fact,Ref,BattleLab", 36, Chrono = true } }, Text = "MISSION:Sov07e", Speech = "Mis_S7_SofiaChrono2" },
	{ 1670, "GI/Harriers", { { "!IFV (2) -  Veh,Any", 51, Chrono = true }, { "!Harriers (5) - Refinery", 15 } } },
	{ 2000, "2Snipers", { { "!Sniper - Inf", 26 }, { "!Sniper - Inf", 36 } }, Text = "MISSION:Sov07e", Speech = "Mis_S7_SofiaChrono2" },
	{ 2050, "Eng/Rkt/GI-IFV", { { "!Engineer (3), GI (10) - Battle Lab", 45 }, { "!Rocketeer (5) - Vehicles", 49 },
		{ "!GI/IFV Combo - Inf, Buildings Any", 37, Chrono = true }, { "!GI/IFV Combo - Inf, Buildings Any", 75, Chrono = true },
		{ "!GI/IFV Combo - Inf, Buildings Any", 35, Chrono = true }, { "!GI/IFV Combo - Inf, Buildings Any", 36, Chrono = true } } },
	{ 2050, "Spies 2050", { { "!Spy (1) - Radar", 35 }, { "!Spy (1) - Power", 26 }, { "!Spy (1) - Power", 86 } } },
	{ 2100, "Engineers", { { "!Engineer (4), GIs (10) - Battle Lab", 35 }, { "!Engineer/IFV 1", 35, Chrono = true },
		{ "!Engineer/IFV 1", 26, Chrono = true }, { "!Engineer/IFV 2", 86, Chrono = true } }, Diff = { normal = true, hard = true } },
	{ 2160, "GI-IFV/Solar/Tanks", { { "!GI/IFV Combo - Inf, Battle Lab", 37, Chrono = true }, { "!Solar (6) - Fact,Ref,BattleLab", 29, Chrono = true },
		{ "!GI/IFV Combo - Inf, Buildings Any", 75, Chrono = true }, { "!Tank Team (4) - Def,Any", 30, Chrono = true },
		{ "!Tank Team (4) - Def,Power", 32, Chrono = true } } },
	{ 2160, "GI/Prism-DiffOnly", { { "!GI Rush (10) - Power", 26 }, { "!Solar (6) - Fact,Ref,BattleLab", 45, Chrono = true } }, Diff = { hard = true } },
	{ 2450, "Spies 2450", { { "!Spy (1) - Power", 35 }, { "!Spy (1) - Power", 37 }, { "!Spy (1) - Power", 26 }, { "!Spy (1) - Power", 86 } },
		Text = "MISSION:Sov07f", Speech = "Mis_S7_SofiaChrono3" },
	{ 2550, "Massive Last Attempt", { { "!Rocketeer (5) - Vehicles, BatLab", 49 }, { "!Harriers (6) - Battle Lab", 15 },
		{ "!Tank Team (6) - Def, Battle Lab", 36, Chrono = true }, { "!GI/IFV Combo - Inf, Battle Lab", 75, Chrono = true },
		{ "!Tank Team (4) - Def,Power", 37, Chrono = true }, { "!Solar (6) - Fact,Ref,BattleLab", 32, Chrono = true } }, Final = true },
	-- The third team has no waypoint in the original (it would use the team's own, which is unset): it shares the second's.
	{ 2550, "Harriers/Prism-HardOnly", { { "!Harriers (4) - Power", 17 }, { "!Solar (6) - Fact,Ref,BattleLab", 27, Chrono = true },
		{ "!Solar (3) - Veh,Def,Fact,Any", 27, Chrono = true } }, Diff = { hard = true } },
	{ 2550, "GIs-Solar--M/H Only", { { "!GI Rush (10) - Buildings, Any", 26 }, { "!Solar (4) - Veh,Def,Fact,Any", 45, Chrono = true } },
		Diff = { normal = true, hard = true } }
}

-- [1st-6th Timer]: start time and countdown.
Timers = { { 15, 135 }, { 400, 250 }, { 900, 250 }, { 1350, 250 }, { 1750, 250 }, { 2200, 250 } }

InfantryTypes = { e1 = true, e2 = true, snipe = true, jumpjet = true, engineer = true, spy = true, dog = true, shk = true,
	flakt = true, ivan = true, deso = true, terror = true, yuri = true, ctech = true }
AirTypes = { orca = true, jumpjet = true, zep = true, shad = true, hind = true, schp = true }

-- The original quarry classes ("Attack" script steps) among the player's actors.
Quarry = {
	Any = function(a) return true end,
	Building = function(a) return a.HasProperty("StartBuildingRepairs") end,
	Infantry = function(a) return InfantryTypes[a.Type] == true end,
	Vehicle = function(a) return a.HasProperty("Move") and not InfantryTypes[a.Type] and not AirTypes[a.Type] end,
	Defense = function(a) return a.Type == "nalasr" or a.Type == "tesla" or a.Type == "naflak" end,
	Flak = function(a) return a.Type == "naflak" end,
	Power = function(a) return a.Type == "napowr" or a.Type == "nanrct" end,
	Factory = function(a) return a.Type == "nahand" or a.Type == "naweap" or a.Type == "nayard" or a.Type == "nacnst" end,
	Refinery = function(a) return a.Type == "narefn" end,
	Radar = function(a) return a.Type == "naradr" end,
	Harvester = function(a) return a.Type == "harv" end,
	Lab = function(a) return a.Type == "natech" end,
	WarFactory = function(a) return a.Type == "naweap" end,
	Barracks = function(a) return a.Type == "nahand" end
}

WorldLoaded = function()
	USSR = Player.GetPlayer("Player")
	America = Player.GetPlayer("BadGuy1")
	SpyHouse = Player.GetPlayer("BadGuy2")
	Civilians = Player.GetPlayer("Civilian1")
	Germans = Player.GetPlayer("Other1")
	Neutral = Player.GetPlayer("Neutral")

	RA2.InitPlayer(USSR)
	Difficulty = Difficulty or "normal"
	USSR.Cash = math.max(0, USSR.Cash + MoneyDelta[Difficulty])

	Lab = RA2.Tagged("LabSpied")[1]
	Truck = RA2.Tagged("PropagandaTruckDestroyed")[1]
	Outpost = RA2.Tagged("CapturedOutpost")[1]
	-- Balance for RV's stats: the lab takes less damage on Easy (see rules.yaml).
	if Difficulty == "easy" then Lab.GrantCondition("sov07-easy") end
	Fired = { }
	TeamsSent = 0
	SentByName = { }
	RA2.FocusCamera(RA2.WPos(98))

	-- The original AI sees the whole map; RV's computer players need vision to attack.
	Utils.Do({ America, SpyHouse }, function(p)
		Actor.Create("sov07.revealmap", true, { Owner = p, Location = Lab.Location })
	end)

	SetupIntro()
	SetupLab()
	SetupWaves()
	SetupPropaganda()
	SetupSupplyTrucks()
	SetupHints()
	SetupAmbience()
end

-- Elapsed scenario time in seconds. Tests may fast-forward it with ClockSkip.
Elapsed = function()
	return math.floor(DateTime.GameTime / DateTime.Seconds(1)) + (ClockSkip or 0)
end

-- Runs fn once Elapsed() reaches `at` seconds.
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

-- [AmbientSounds1] (Unlock input), [!DeliverObjective], [MakeBG1Hate], [MakeBG2Hate] (the Allies are enemies
-- from the start here).
SetupIntro = function()
	LabObjective = USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov07a"))
	RA2.Speech("EVA_EstablishBattlefieldControl")
	Trigger.AfterDelay(DateTime.Seconds(4), function() RA2.Speech("EVA_BattlefieldControlOnline") end)
	At(10, function()
		RA2.Message("MISSION:Sov07a")
		RA2.Speech("EVA_NewObjectiveReceived")
		RA2.Ping(98, HSLColor.Green)
	end)
end

-- [LabDestroyed], [LabCaptured], [LabSpied], [MusterAnyStuckForces]
SetupLab = function()
	local lose = function(label)
		if LabLost or MissionWon then return end
		LabLost = label
		StopTimer()
		RA2.Message(label, HSLColor.Red)
		Trigger.AfterDelay(DateTime.Seconds(3), function() USSR.MarkFailedObjective(LabObjective) end)
	end

	Trigger.OnKilled(Lab, function() lose("MISSION:Sov07j") end)
	Trigger.OnInfiltrated(Lab, function() lose("MISSION:Sov07i") end)
	Trigger.OnCapture(Lab, function() lose("MISSION:Sov07h") end)
	local watch
	watch = function()
		if Lab.IsDead or LabLost then return end
		if Lab.Owner ~= USSR then
			lose("MISSION:Sov07h")
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(1), watch)
	end
	watch()

	At(2700, function()
		if LabLost then return end
		Fired["MusterAnyStuckForces"] = true
		Utils.Do({ America, SpyHouse }, function(p)
			Utils.Do(p.GetActors(), function(a)
				if not a.IsDead and a.IsInWorld and a.HasProperty("Hunt") and a.HasProperty("Health") and a.Type ~= "spy" then
					a.Stop()
					a.Hunt()
					IdleHunt(a)
				end
			end)
		end)
	end)
end

-- [PlayerWin1] (enabled by [Massive Last Attempt]), [PlayerWin2]: every BadGuy1 unit gone.
WatchVictory = function()
	VictoryEnabled = true
	local check
	check = function()
		if LabLost then return end
		if #AlliedUnitsLeft() == 0 then
			MissionWon = true
			StopTimer()
			RA2.Speech("EVA_PrimaryObjectiveAchieved")
			Trigger.AfterDelay(DateTime.Seconds(5), function() USSR.MarkCompletedObjective(LabObjective) end)
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), check)
	end
	-- The last teams are still on their way in.
	Trigger.AfterDelay(DateTime.Seconds(20), check)
end

AlliedUnitsLeft = function()
	return Utils.Where(America.GetActors(), function(a)
		return not a.IsDead and a.HasProperty("Health") and a.HasProperty("Move") and string.sub(a.Type, 1, 7) ~= "pdplane"
	end)
end

-- [Sniper] ... [Massive Last Attempt], [Spies] x6, [1st-6th Timer]
SetupWaves = function()
	Utils.Do(Waves, function(w)
		At(w[1], function()
			if LabLost or MissionWon then return end
			if w.Diff and not w.Diff[Difficulty] then return end
			Fired[w[2]] = true
			Utils.Do(w[3], function(t) SendTeam(t[1], t[2], t.Chrono) end)
			if w.Text then RA2.Message(w.Text) end
			if w.Speech then RA2.Speech(w.Speech) end
			if w.SpyHint then SpyMovieHint() end
			if w.DogHint then DogHint() end
			if w.Final then WatchVictory() end
		end)
	end)

	Utils.Do(Timers, function(t)
		At(t[1], function()
			if LabLost or MissionWon then return end
			StartTimer(t[1] + t[2])
		end)
	end)
end

-- Timer Set / Timer Text / Timer Start: "Enemy Forces Arriving In:"
StartTimer = function(endsAt)
	TimerEnd = endsAt
	local update
	update = function()
		if TimerEnd ~= endsAt then return end
		local left = TimerEnd - Elapsed()
		if left <= 0 then
			StopTimer()
			return
		end
		UserInterface.SetMissionText(RA2.Text("MISSION:Sov07L") .. " " .. Utils.FormatTime(DateTime.Seconds(left)))
		Trigger.AfterDelay(5, update)
	end
	update()
end

StopTimer = function()
	TimerEnd = nil
	UserInterface.SetMissionText("")
end

-- Whether a cell lies in the playable area (isometric cell -> map cell, as CPos.ToMPos).
Inside = function(cell)
	local v = cell.X + cell.Y
	local d = cell.X - cell.Y
	local u = d >= 0 and math.floor(d / 2) or -math.floor(-d / 2)
	return u >= MapBounds.Left and u < MapBounds.Right and v >= MapBounds.Top and v < MapBounds.Bottom
end

-- Where a unit arriving "at" a waypoint appears: the waypoint, or the closest map edge if it is outside the map.
ArrivalCell = function(n)
	local cell = RA2.WP(n)
	if Inside(cell) then return cell end
	return Map.ClosestEdgeCell(cell)
end

ChronoOffsets = { CVec.New(0, 0), CVec.New(1, 0), CVec.New(0, 1), CVec.New(-1, 0), CVec.New(0, -1), CVec.New(1, 1),
	CVec.New(-1, -1), CVec.New(1, -1), CVec.New(-1, 1) }

-- "Reinforcement (team) [at waypoint]" / "Reinforcement by Chrono".
SendTeam = function(name, wp, chrono)
	local team = Teams[name]
	TeamsSent = TeamsSent + 1
	SentByName[name] = (SentByName[name] or 0) + 1
	local owner = team.Spies and SpyHouse or America

	if team.Droppod then
		RA2.Paradrop(owner, team.Units, RA2.WP(wp), function(u)
			RunTeam({ u }, team)
		end)
		return
	end

	if team.Air then
		local entry = Map.ClosestEdgeCell(RA2.WP(wp))
		local units = Reinforcements.Reinforce(owner, team.Units, { entry }, 5)
		RunTeam(units, team)
		return
	end

	local cell = ArrivalCell(wp)
	if chrono then
		local units = { }
		local vehicles = 0
		Utils.Do(team.Units, function(type)
			local at = cell
			if not InfantryTypes[type] then
				vehicles = vehicles + 1
				at = cell + ChronoOffsets[(vehicles - 1) % #ChronoOffsets + 1]
			end
			units[#units + 1] = Actor.Create(type, true, { Owner = owner, Location = at })
		end)
		Actor.Create("sov07.warpin", true, { Owner = Neutral, Location = cell }).Kill()
		if team.PrismHint then PrismHint(units) end
		Utils.Do(units, function(u) u.Wait(DateTime.Seconds(ChronoDelay)) end)
		Trigger.AfterDelay(DateTime.Seconds(ChronoDelay), function() RunTeam(units, team) end)
		return
	end

	local units = Reinforcements.Reinforce(owner, team.Units, { cell }, 2)
	RunTeam(units, team)
end

RunTeam = function(units, team)
	-- Chrono teams wake up after a delay: some may have died meanwhile.
	units = RA2.Alive(units)
	if team.PrismHint then PrismHint(units) end
	if team.Veteran then
		Utils.Do(units, function(u) pcall(function() u.GiveLevels(team.Veteran, true) end) end)
	end

	local go = function()
		if team.Spies then
			Utils.Do(units, function(u) SpyRun(u, team.Targets) end)
			return
		end
		if team.Air then
			Utils.Do(units, function(u) AirStrike(u, team.Targets) end)
			return
		end

		local engineers = Utils.Where(units, function(u) return u.Type == "engineer" end)
		local others = Utils.Where(units, function(u) return u.Type ~= "engineer" end)
		Utils.Do(engineers, function(e) CaptureRun(e, team.Targets) end)
		TeamAttack(others, team.Targets)
	end

	if team.Board then
		-- The infantry member climbs into the IFV ("Load onto Transport"); an Engineer gets out at the target.
		local ifv = Utils.Where(units, function(u) return u.Type == "fv" end)[1]
		local rider = Utils.Where(units, function(u) return u.Type ~= "fv" end)[1]
		if ifv and rider and not ifv.IsDead and not rider.IsDead then
			rider.EnterTransport(ifv)
			Trigger.AfterDelay(DateTime.Seconds(4), function()
				if rider.Type == "engineer" then
					EngineerRide(ifv, rider, team.Targets)
				else
					TeamAttack({ ifv, rider }, team.Targets)
				end
			end)
			return
		end
	end

	if team.Guard then
		Trigger.AfterDelay(DateTime.Seconds(5), go)
	else
		go()
	end
end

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

FirstTarget = function(quarries, from, extra)
	for _, q in ipairs(quarries) do
		local target = Nearest(PlayerTargets(function(a) return Quarry[q](a) and (not extra or extra(a)) end), from)
		if target then return target end
	end
end

Distance = function(a, b)
	return math.abs(a.X - b.X) + math.abs(a.Y - b.Y)
end

-- A team works through its quarry list like the original scripts: closest target of the first class that
-- exists, then the next, and finally hunt.
TeamAttack = function(units, quarries)
	local lastSeen = { }
	local step
	step = function()
		if #RA2.Alive(units) == 0 or LabLost then return end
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
				-- No path to that spot: let the unit find its own way.
				u.Hunt()
			else
				-- Head for a cell short of the target: a cell inside a building can't be pathed to.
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

-- Harriers strike the first target class, then fly back out and leave ("Move to waypoint", "Delete team members").
AirStrike = function(u, quarries)
	local struck = false
	local leave = function()
		if u.IsDead or not u.IsInWorld then return end
		u.Stop()
		u.Move(Map.ClosestEdgeCell(u.Location))
		u.Destroy()
	end
	local step
	step = function()
		if u.IsDead then return end
		if not u.IsInWorld then
			Trigger.AfterDelay(DateTime.Seconds(1), step)
			return
		end
		if not struck then
			local target = FirstTarget(quarries, u.Location)
			if target then
				struck = true
				u.Attack(target, true, true)
			end
		elseif u.IsIdle then
			leave()
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), step)
	end
	step()
	-- Nothing to strike or stuck: leave after a while.
	Trigger.AfterDelay(DateTime.Seconds(75), leave)
end

-- Spies infiltrate the first building of their target classes (power, radar, ... or any building, the lab too).
SpyRun = function(spy, quarries)
	local target
	local order = function()
		local ok = pcall(function() spy.Infiltrate(target) end)
		if not ok then spy.Move(target.Location, 2) end
	end
	local step
	step = function()
		if spy.IsDead or LabLost then return end
		if not spy.IsInWorld then
			Trigger.AfterDelay(DateTime.Seconds(2), step)
			return
		end
		if not target or target.IsDead or target.Owner ~= USSR then
			target = FirstTarget(quarries, spy.Location, function(a) return a.HasProperty("StartBuildingRepairs") end)
			if not target then
				Trigger.AfterDelay(DateTime.Seconds(5), step)
				return
			end
			spy.Stop()
			order()
		elseif spy.IsIdle then
			order()
		end
		Trigger.AfterDelay(DateTime.Seconds(3), step)
	end
	step()
end

-- Engineers "attack" buildings by capturing them; the lab captured fails the mission.
CaptureRun = function(e, quarries)
	local target
	local step
	step = function()
		if e.IsDead or LabLost then return end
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

-- EngineerWarFactory / EngineerBarracks: the IFV drives the Engineer to the factory, unloads him there and both attack.
EngineerRide = function(ifv, engineer, quarries)
	if ifv.IsDead then return end
	local target = FirstTarget(quarries, ifv.Location, function(a) return a.HasProperty("StartBuildingRepairs") end)
	if not target or ifv.PassengerCount == 0 then
		TeamAttack({ ifv }, quarries)
		if not engineer.IsDead then CaptureRun(engineer, quarries) end
		return
	end
	ifv.Move(target.Location, 4)
	local waited = 0
	local check
	check = function()
		if ifv.IsDead then return end
		waited = waited + 1
		if ifv.IsIdle or waited > 60 then
			if ifv.PassengerCount > 0 then ifv.UnloadPassengers() end
			Trigger.AfterDelay(DateTime.Seconds(2), function()
				if not engineer.IsDead then CaptureRun(engineer, quarries) end
				TeamAttack({ ifv }, { "Factory", "Building", "Any" })
			end)
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(1), check)
	end
	check()
end

-- [Propaganda Truck Start], [PropEnableSpout], [PropTruckWarn], [PropagandaSpout], [AngryMob], [AngryMob2],
-- [PropagandaTruckDestroyed]
SetupPropaganda = function()
	if not Truck then return end
	Trigger.OnKilled(Truck, function()
		TruckDestroyed = true
		-- CarriesCrate=yes, then "Reveal all map".
		DropCrate(Truck.Location)
		Actor.Create("sov07.revealmap", true, { Owner = USSR, Location = Lab.Location })
		RA2.Message("MISSION:Sov07k")
	end)

	local drive = function()
		for n = 0, 14 do Truck.Move(RA2.WP(n), 2) end
	end
	At(50, function()
		if Truck.IsDead then return end
		drive()
		local check
		check = function()
			if Truck.IsDead then return end
			if Distance(Truck.Location, RA2.WP(14)) <= 3 then
				PropagandaArrived()
				return
			end
			if Truck.IsIdle then drive() end
			Trigger.AfterDelay(DateTime.Seconds(1), check)
		end
		check()
	end)
end

PropagandaArrived = function()
	TruckArrived = true
	local loop = { }
	for n = 78, 85 do loop[#loop + 1] = RA2.WP(n) end
	-- (The truck has no Patrol: drive the loop and start over whenever it is done.)
	Truck.Stop()
	local circle
	circle = function()
		if Truck.IsDead then return end
		if Truck.IsIdle then
			Utils.Do(loop, function(c) Truck.Move(c, 2) end)
		end
		Trigger.AfterDelay(DateTime.Seconds(2), circle)
	end
	circle()

	local arrived = Elapsed()
	-- [PropTruckWarn]
	At(arrived + 100, function()
		if TruckDestroyed then return end
		TruckWarned = true
		RA2.Ping(19, HSLColor.Red)
		RA2.Reveal(69)
		RA2.Reveal(70)
		RA2.Message("MISSION:Sov07b")
		RA2.RadarMovie("s07_p01e.bik")
	end)

	-- [PropagandaSpout] every 450 s while the truck lives.
	local spout
	spout = function(at)
		At(at, function()
			if TruckDestroyed then return end
			ConvertVillagers()
			spout(at + 450)
		end)
	end
	spout(arrived + 450)
end

-- ConvertedSoviets1/2: nine villagers turn hostile and attack (AngryMobAttack: infantry, power, anything);
-- [AngryMob2] TownRefill: nine new villagers walk into the village.
ConvertVillagers = function()
	if LabLost or MissionWon then return end
	local mob = { }
	Utils.Do({ "civsfm", "civsf", "civstm" }, function(type)
		local candidates = Utils.Where(Civilians.GetActorsByType(type), function(c) return not c.IsDead and c.IsInWorld end)
		for i = 1, 3 do
			local c = Nearest(candidates, RA2.WP(78))
			if not c then break end
			candidates = Utils.Where(candidates, function(x) return x ~= c end)
			local armed = Actor.Create(type .. ".armed", true, { Owner = America, Location = c.Location })
			c.Destroy()
			mob[#mob + 1] = armed
		end
	end)
	Conversions = (Conversions or 0) + 1
	Converted = (Converted or 0) + #mob
	TeamAttack(mob, { "Infantry", "Power", "Any" })

	Trigger.AfterDelay(DateTime.Seconds(1), function()
		local refill = Reinforcements.Reinforce(Civilians, { "civsfm", "civsfm", "civsfm", "civsf", "civsf", "civsf", "civstm", "civstm", "civstm" },
			{ ArrivalCell(74) }, 5)
		Utils.Do(refill, function(c) c.Move(RA2.WP(19), 3) end)
	end)
end

-- [SupplyTrucks], [SuppliesArrived]
SetupSupplyTrucks = function()
	At(1800, function()
		if LabLost or MissionWon then return end
		Fired["SupplyTrucks"] = true
		RA2.Sound("MCVMoveStart")
		local route = { 52, 53, 54, 55, 56, 57, 58, 59, 60, 61, 62, 1, 0, 77 }
		SupplyTrucks = Reinforcements.Reinforce(Germans, { "truckb", "truckb", "truckb" }, { ArrivalCell(18) }, 15)
		Utils.Do(SupplyTrucks, function(t)
			Utils.Do(route, function(n) t.Move(RA2.WP(n), 2) end)
			-- CarriesCrate=yes
			Trigger.OnKilled(t, function() DropCrate(t.Location) end)
		end)

		local check
		check = function()
			if SuppliesArrived then return end
			local arrived = Utils.Any(SupplyTrucks, function(t) return not t.IsDead and Distance(t.Location, RA2.WP(77)) <= 3 end)
			if arrived then
				SuppliesArrived = true
				TraitorsAttack()
				return
			end
			if #RA2.Alive(SupplyTrucks) == 0 then return end
			Trigger.AfterDelay(DateTime.Seconds(1), check)
		end
		check()
	end)
end

-- TraitorousSoviets: technicians, GIs and villagers storm out of the camp (scatter, wp3, infantry, vehicles, anything).
TraitorsAttack = function()
	if LabLost or MissionWon then return end
	local types = { "ctech", "ctech", "ctech", "ctech", "ctech", "ctech", "e1", "e1", "e1", "e1", "e1",
		"civsfm.armed", "civsfm.armed", "civstm.armed", "civsf.armed" }
	Traitors = Reinforcements.Reinforce(SpyHouse, types, { RA2.WP(77) }, 2)
	Utils.Do(Traitors, function(u) u.Move(RA2.WP(3), 3) end)
	-- TraitorInfantry: harvesters, vehicles, anything.
	Trigger.AfterDelay(DateTime.Seconds(15), function() TeamAttack(Traitors, { "Harvester", "Vehicle", "Any" }) end)
end

-- "Create Crate" without a type and CarriesCrate: a power-up picked by the map's [Powerups] weights (see rules.yaml).
CrateWeights = { { "crate.armor", 20 }, { "crate.firepower", 20 }, { "crate.money", 100 }, { "crate.speed", 20 }, { "crate.veteran", 10 } }
DropCrate = function(cell, type)
	if not type then
		local total = 0
		Utils.Do(CrateWeights, function(w) total = total + w[2] end)
		local roll = Utils.RandomInteger(0, total)
		for _, w in ipairs(CrateWeights) do
			roll = roll - w[2]
			if roll < 0 then
				type = w[1]
				break
			end
		end
	end
	Actor.Create(type or "crate.money", true, { Owner = Neutral, Location = cell })
	CrateTypes = CrateTypes or { }
	CrateTypes[#CrateTypes + 1] = type
end

-- [Hint-Spies(Movie)]
SpyMovieHint = function()
	Trigger.AfterDelay(DateTime.Seconds(5), function()
		SpyHintShown = true
		RA2.Message("MISSION:Sov07c")
		RA2.RadarMovie("s07_p02e.bik")
	end)
end

-- [Hint-Spies(Audio)]: 50 s after the IFVs, the first Attack Dog the player trains.
DogHint = function()
	Trigger.AfterDelay(DateTime.Seconds(50), function()
		local dogs = #USSR.GetActorsByType("dog")
		local check
		check = function()
			local now = #USSR.GetActorsByType("dog")
			if now > dogs then
				DogHinted = true
				RA2.Speech("Unit_Sofia_Spy")
				return
			end
			dogs = math.min(dogs, now)
			Trigger.AfterDelay(DateTime.Seconds(1), check)
		end
		check()
	end)
end

-- [Hint-Prism]: the player attacks the first Prism Tanks.
PrismHint = function(units)
	PrismWatched = PrismWatched or { }
	Utils.Do(units, function(u)
		-- Registered when a chrono team appears and again when it wakes up: once per living tank.
		if u.IsDead or PrismWatched[tostring(u)] then return end
		PrismWatched[tostring(u)] = true
		Trigger.OnDamaged(u, function(self, attacker)
			if PrismHinted or not attacker or attacker.Owner ~= USSR then return end
			PrismHinted = true
			RA2.Speech("Unit_Sofia_PrismTank")
		end)
	end)
end

-- [CapturedOutpost], [HouseCrate1/2], [Crate-Tent1/2], [Hint-Apocalypse part1/2]
SetupHints = function()
	if Outpost then
		local watch
		watch = function()
			if Outpost.IsDead then return end
			if Outpost.Owner ~= USSR then
				Trigger.AfterDelay(DateTime.Seconds(1), watch)
				return
			end
			-- OutpostGuards (GuardOutpost: area guard).
			OutpostGuards = { }
			Utils.Do({ 64, 65, 66, 63 }, function(n)
				local g = Reinforcements.Reinforce(USSR, { "flakt" }, { RA2.WP(n) })[1]
				g.AttackMove(RA2.WP(n), 2)
				OutpostGuards[#OutpostGuards + 1] = g
			end)
		end
		watch()
	end

	-- RA2 crate type 9 is an armour power-up; the others are random.
	local crates = { { "HouseCrate1", "crate.armor", 83 }, { "HouseCrate2", nil, 81 }, { "Crate-Tent1", nil, 71 },
		{ "Crate-Tent2", nil, 72 } }
	Utils.Do(crates, function(c)
		Utils.Do(RA2.Tagged(c[1]), function(b)
			Trigger.OnKilled(b, function()
				DropCrate(RA2.WP(c[3]), c[2])
				RA2.Sound("Bonus")
				CratesDropped = (CratesDropped or 0) + 1
			end)
		end)
	end)

	RA2.OnOwned({ "naweap" }, function()
		Trigger.AfterDelay(DateTime.Seconds(10), function()
			ApocalypseHinted = true
			RA2.Speech("Unit_Sofia_Apocalypse")
		end)
	end)
end

-- [AmbientSounds1-3]
SetupAmbience = function()
	local sounds = {
		{ "_Amb_WavesLake", 41 }, { "_Amb_WavesLake", 42 }, { "_Amb_WavesLake", 40 }, { "_Amb_River", 20 }, { "_Amb_River", 21 },
		{ "_Amb_River", 22 }, { "_Amb_River", 23 }, { "_Amb_River", 24 }, { "_Amb_River", 25 },
		{ "_Amb_WindCold", 34 }, { "_Amb_WindCold", 33 }, { "_Amb_WindCold", 37 }, { "_Amb_WindCold", 43 }, { "_Amb_WindCold", 44 },
		{ "_Amb_WindCold", 38 }, { "_Amb_WindCold", 27 }, { "_Amb_WindCold", 39 }, { "_Amb_WindCold", 26 }, { "_Amb_WindCold", 28 },
		{ "_Amb_WindCold", 30 }, { "_Amb_WindCold", 29 }, { "_Amb_WindCold", 45 },
		{ "_Amb_BirdsNightOwl", 35 }, { "_Amb_BirdsNightOwl", 46 }, { "_Amb_WindCold", 47 }, { "_Amb_WindCold", 48 },
		{ "_Amb_WindCold", 50 }, { "_Amb_BirdsNightOwl", 73 }
	}
	Utils.Do(sounds, function(s) RA2.Ambient(s[1], s[2]) end)
end
