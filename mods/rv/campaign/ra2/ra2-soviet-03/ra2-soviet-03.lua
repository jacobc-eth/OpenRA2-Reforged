--[[
   Copyright (c) The OpenRA Developers and Contributors
   This file is part of OpenRA, which is free software. It is made
   available to you under the terms of the GNU General Public License
   as published by the Free Software Foundation, either version 3 of
   the License, or (at your option) any later version. For more
   information, see COPYING.
]]

-- Red Alert 2, Soviet mission 3: "Operation: Big Apple" (New York).
-- A Lua re-implementation of the original map triggers (SOV03U.MAP). Map, briefing, text and speech are
-- converted from the player's own game files at startup; see ra2-campaign.lua and campaign/ra2/missions.yaml.
--
-- Flow (original trigger names in brackets):
--  1. The MCV lands in Manhattan; a radar clip plays and Sofia sets Objective 1: capture the Allied Battle
--     Lab at the World Trade Center with an Engineer [_Radar Movie, Sofia 1, PIng Battle Lab, Objective 1
--     Reminder]. Destroying the lab fails the mission [Lab Destroyed, Player Loses].
--  2. The Americans patrol with IFVs, hold an outpost, garrison two buildings and harass the player at
--     fixed times [Create (IFV/IFVa-c) Patrol, Create Outpost B Team, Garrison Teams, Opening Harass 1-4];
--     their base produces AI teams by difficulty [BG1 Startup, AITriggerTypes].
--  3. Capturing the lab [Entered Battle Lab, Objective 1] sells it [Sell Lab]; the hidden comrade house
--     (Other3) builds the Psychic Beacon in its place and hands it over [Beacon Placed, Change Beacon House].
--     Yuri sends Psi-Corps troopers and Rhinos [6 Psi-Corp Create], with his radar clip the first time
--     [Play Movie, Yuri Movie, Play Audio, Yuri Audio]. Building a War Factory also brings him in
--     [Build War_Yuri Appears, 4 Psi-Corp Create].
--  4. Objective 2: defend the beacon for 5 minutes [Beacon Built, Sofia 2]. Every Allied unit hunts, attack
--     teams go for the beacon every minute [Beacon Attack Teams], and a final rush lands after ~3 minutes
--     [Final Rush, Final Announce Air/Armor, Final Attack Teams]. Losing the beacon fails [Beacon Destroyed].
--  5. When the timer runs out the beacon fires: the Allied army and base defect to you and you win [Beacon
--     Deployed, Sofia 3, Give Buildings, WF_Give Buildings, Allied Conversion (Talk), Allies Yuried, Sofia 4,
--     Annouce Win, Player Wins].
--  Losing every unit and building also fails the mission [Player Lose Conditions].

-- Seconds between the American AI's production teams [AITriggerTypes] (RA2's team delays by difficulty).
AITeamDelay = { easy = 75, normal = 45, hard = 25 }

-- Mission timer [Beacon Built: Timer Set 300].
BeaconCountdown = 300

-- Balance for RV's unit stats: share of each final-rush team that is sent [Final Attack Teams]. The full
-- 74-unit rush overran a 40-unit defence and the beacon within a minute on every difficulty
-- (soviet-03-balance); see also the beacon's damage multipliers in rules.yaml. Hard was 0.67 (50 units): in
-- 4 of 5 Hard runs of a defence of ~20 units plus Tesla Coils and Flak Cannons at the beacon it overran the
-- defenders and levelled the beacon 10-15 s before the timer ran out (the GI squads deploy next to it). 0.55 sends 39 units (teams of six: 3,
-- of ten: 6) against Normal's 37 (3 and 5); Hard stays harder by the beacon's damage multiplier and the faster
-- AI teams (AITeamDelay).
FinalRushScale = { easy = 0.34, normal = 0.5, hard = 0.55 }

-- Original labels used by this mission (the importer exports exactly the quoted names it finds):
-- "MISSION:Sov03a" "MISSION:Sov03b" "MISSION:Sov03c" "MISSION:Sov03d" "MISSION:Sov03e" "MISSION:Sov03aa"
-- "MISSION:Sov10d" "MISSION:Objective1" "MISSION:Objective2"
-- "Mis_S3_Sofia1" "Mis_S3_Sofia2" "Mis_S3_Sofia3" "Mis_S10_Yuri" "Mis_A8_AllSoldierTurned"
-- "EVA_EnemyAirArmadaDetected" "EVA_ArmorBattallianDetected" "Unit_Sofia_V3" "Unit_Sofia_Rocketeer"
-- "ChronoLegionAttack" "HealCrate" "WarningAlarm"
-- "_Amb_BirdsHarbor" "_Amb_OceanHeavy" "_Amb_OceanLight" "_Amb_Traffic" "_Amb_UrbanMurmur1" "_Amb_UrbanMurmur2"

-- TeamTypes (members and the gist of their ScriptTypes).
Teams = {
	["4GI Team"] = { Units = { "e1", "e1", "e1", "e1" }, Script = "hunt" },
	["Base D"] = { Units = { "e1", "e1", "e1", "e1" }, Script = "guard" },
	["2Grizzly Team"] = { Units = { "mtnk", "mtnk" }, Script = "hunt" },
	["4Rocket Team"] = { Units = { "jumpjet", "jumpjet", "jumpjet", "jumpjet" }, Script = "hunt" },
	["GI Attack Power"] = { Units = { "e1", "e1", "e1", "e1" }, Script = "power" },
	["2 IFV 2 GI Team"] = { Units = { "fv", "fv", "e1", "e1" }, Script = "hunt" },
	["10 GIs"] = { Units = { "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1" }, Script = "power" },
	["6 Grizzly Team"] = { Units = { "mtnk", "mtnk", "mtnk", "mtnk", "mtnk", "mtnk" }, Script = "power" },
	["6 Rocket Team"] = { Units = { "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet" }, Script = "sea" },
	["Re_GI"] = { Units = { "e1", "e1", "e1", "e1" }, Script = "beacon", Droppod = true },
	["Re_IFV"] = { Units = { "fv", "fv" }, Script = "beacon", Droppod = true },
	["Re_Tank"] = { Units = { "mtnk", "mtnk" }, Script = "beacon", Droppod = true },
	["Re_Rocket"] = { Units = { "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet" }, Script = "beacon" },
	["Final_Tank"] = { Units = { "mtnk", "mtnk", "mtnk", "mtnk", "mtnk", "mtnk" }, Script = "hunt" },
	["Final_IFV"] = { Units = { "fv", "fv", "fv", "fv", "fv", "fv" }, Script = "hunt" },
	["Final_Rocket"] = { Units = { "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet" }, Script = "hunt" },
	["Death Tanks"] = { Units = { "mtnk", "mtnk", "mtnk", "mtnk", "mtnk", "mtnk" }, Script = "hunt", Droppod = true },
	["Death IFVs"] = { Units = { "fv", "fv", "fv", "fv", "fv", "fv" }, Script = "hunt", Droppod = true },
	["Death GIs"] = { Units = { "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1" }, Script = "hunt", Droppod = true },
	["Death Rocketeers"] = { Units = { "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet" }, Script = "hunt" }
}
Teams["Final_Tank2"] = Teams["Final_Tank"]
Teams["Final IFV 2"] = Teams["Final_IFV"]

-- [AITriggerTypes]: team, condition (Own = BadGuy1 owns, Enemy = the player owns), weight, difficulties.
AITriggers = {
	{ Team = "Base D", Own = "gapile", Weight = 70, Defense = true },
	{ Team = "4GI Team", Own = "gapile", Weight = 60 },
	{ Team = "2Grizzly Team", Own = "gacnst", Weight = 60 },
	{ Team = "4Rocket Team", Enemy = "naweap", Weight = 60 },
	{ Team = "GI Attack Power", Enemy = "napowr", Weight = 65 },
	{ Team = "2 IFV 2 GI Team", Enemy = "nacnst", Weight = 49 },
	{ Team = "10 GIs", Enemy = "gapowr", Weight = 50 },
	{ Team = "6 Grizzly Team", Own = "gaweap", Weight = 50, Skip = { easy = true } },
	{ Team = "6 Grizzly Team", Enemy = "naweap", Weight = 50, Twice = true, Skip = { easy = true, normal = true } },
	{ Team = "6 Rocket Team", Own = "gaairc", Weight = 40, Skip = { easy = true } },
	{ Team = "6 Rocket Team", Enemy = "nalasr", Weight = 50, Twice = true, Skip = { easy = true, normal = true } }
}

-- [Final Attack Teams]: team and the waypoint it appears at.
FinalTeams = {
	{ "Final_Tank", 14 }, { "Final_IFV", 2 }, { "Final_Rocket", 9 }, { "Final_Tank2", 15 }, { "Final IFV 2", 6 },
	{ "Death Rocketeers", 5 }, { "Death GIs", 15 }, { "Death GIs", 1 }, { "Death Tanks", 18 }, { "Death Tanks", 17 },
	{ "Death IFVs", 3 }
}

InfantryTypes = { e1 = true, jumpjet = true, engineer = true, yuri = true, flakt = true, shk = true, e2 = true }

WorldLoaded = function()
	USSR = Player.GetPlayer("Player")
	America = Player.GetPlayer("BadGuy1")
	Comrades = Player.GetPlayer("Other3")
	Civilians = Player.GetPlayer("Civilian1")
	Neutral = Player.GetPlayer("Neutral")

	RA2.InitPlayer(USSR)
	Difficulty = Difficulty or "normal"

	MCV = USSR.GetActorsByType("smcv")[1]
	Lab = RA2.Tagged("Lab Damaged")[1]
	LabCell = Lab.Location
	if MCV then RA2.FocusCamera(MCV.CenterPosition) end

	LabObjective = USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov03a"))

	SetupIntro()
	SetupBattleLab()
	SetupAmerica()
	SetupHints()
	SetupAmbience()
	SetupFailure()
end

-- [BG1 Startup] (reveal), [Reveal 2nd Ore], [_Radar Movie], [Sofia 1], [PIng Battle Lab], [Objective 1 Reminder]
SetupIntro = function()
	RA2.Speech("EVA_EstablishBattlefieldControl")
	RA2.Reveal(98)
	Trigger.AfterDelay(DateTime.Seconds(1), function()
		RA2.Reveal(12)
		RA2.RadarMovie("s03_p01e.bik")
	end)
	Trigger.AfterDelay(DateTime.Seconds(4), function() RA2.Speech("EVA_BattlefieldControlOnline") end)

	Trigger.AfterDelay(DateTime.Seconds(41), function()
		if LabCaptured then return end
		RA2.Speech("Mis_S3_Sofia1")
		RA2.Message("MISSION:Sov03a")
		RA2.Speech("EVA_NewObjectiveReceived")
		RA2.Reminder("MISSION:Sov03a", 22, 80, function() return LabCaptured or LabLost end)
		Trigger.AfterDelay(DateTime.Seconds(5), function()
			RA2.Ping(22, HSLColor.Red)
			RA2.Marker(22, 8)
		end)
	end)
end

-- [Lab Damaged], [Lab Destroyed], [Entered Battle Lab], [Objective 1], [Sell Lab], [Beacon Placed],
-- [Change Beacon House]
SetupBattleLab = function()
	local warned = false
	Trigger.OnDamaged(Lab, function()
		if warned or LabCaptured or Lab.Owner == USSR then return end
		warned = true
		RA2.Sound("WarningAlarm")
		RA2.Message("MISSION:Sov10d", HSLColor.Red)
	end)

	Trigger.OnKilled(Lab, function()
		if LabCaptured then return end
		LabLost = true
		Trigger.AfterDelay(DateTime.Seconds(3), function() USSR.MarkFailedObjective(LabObjective) end)
	end)

	-- Engineers capture through an order Lua can't issue: poll the owner.
	local watch
	watch = function()
		if Lab.IsDead then return end
		if Lab.Owner ~= USSR then
			Trigger.AfterDelay(DateTime.Seconds(1), watch)
			return
		end
		LabCaptured = true
		OnLabCaptured()
	end
	watch()
end

OnLabCaptured = function()
	-- Objective 2 must exist before Objective 1 completes, or the mission would end right here.
	BeaconObjective = USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov03c"))
	USSR.MarkCompletedObjective(LabObjective)
	Trigger.AfterDelay(DateTime.Seconds(1), function() RA2.Message("MISSION:Objective1") end)

	Trigger.AfterDelay(DateTime.Seconds(2), function()
		if Lab.IsDead then return end
		Lab.Sell()
		-- In case selling is blocked, clear the site anyway.
		Trigger.AfterDelay(DateTime.Seconds(6), function()
			if not Lab.IsDead then Lab.Destroy() end
		end)
	end)

	Trigger.AfterDelay(DateTime.Seconds(3), function()
		BuildBeacon()
		PsiCorpsReinforcements()
		YuriAppears()
	end)

	Trigger.AfterDelay(DateTime.Seconds(8), function()
		BeaconHandedOver = true
		if PsychicBeacon and not PsychicBeacon.IsDead then
			PsychicBeacon.Owner = USSR
		end
	end)
end

-- The comrade house (Other3, with a hidden base outside the playable area) builds the beacon on the lab's
-- site, its base node, once the lab is gone [Beacon Placed: Production Begins Other3].
BuildBeacon = function()
	local place
	place = function()
		if not Lab.IsDead then
			Trigger.AfterDelay(DateTime.Seconds(1) / 2, place)
			return
		end
		PsychicBeacon = Actor.Create("napsyb", true, { Owner = BeaconHandedOver and USSR or Comrades, Location = LabCell })
		-- Balance for RV's stats: the beacon takes less damage, by difficulty (see rules.yaml).
		PsychicBeacon.GrantCondition("sov03-" .. Difficulty)
		BeaconBuilt()
	end
	place()
end

-- [Beacon Built], [Sofia 2], [Beacon Attack Teams], [Final Rush], [Beacon Destroyed]
BeaconBuilt = function()
	RA2.Message("MISSION:Sov03c")
	RA2.Speech("EVA_NewObjectiveReceived")
	RA2.Ping(22, HSLColor.Green)
	StartTimer()
	Trigger.AfterDelay(DateTime.Seconds(3), function() RA2.Speech("Mis_S3_Sofia2") end)

	Trigger.OnKilled(PsychicBeacon, function()
		if BeaconDeployed then return end
		BeaconLost = true
		StopTimer()
		Trigger.AfterDelay(DateTime.Seconds(3), function() USSR.MarkFailedObjective(BeaconObjective) end)
	end)

	-- The Allies must see the beacon to attack it (computer players have shroud too).
	Actor.Create("camera.10c0", true, { Owner = America, Location = LabCell })

	-- [Beacon Built: All to Hunt BadGuy1]
	Utils.Do(America.GetActors(), function(a)
		if not a.IsDead and a.HasProperty("Hunt") then
			a.Stop()
			IdleHunt(a)
		end
	end)

	RA2.Every(60, function()
		SpawnTeam("Re_GI", 11)
		SpawnTeam("Re_IFV", 11)
		SpawnTeam("Re_Tank", 7)
		SpawnTeam("Re_Rocket", 11)
	end, function() return BeaconDeployed or BeaconLost end)

	Trigger.AfterDelay(DateTime.Seconds(175 + 15), function()
		if BeaconDeployed or BeaconLost then return end
		RA2.Speech("EVA_EnemyAirArmadaDetected")
		Trigger.AfterDelay(DateTime.Seconds(7), function()
			if BeaconDeployed or BeaconLost then return end
			RA2.Speech("EVA_ArmorBattallianDetected")
			Trigger.AfterDelay(DateTime.Seconds(5), function()
				if BeaconDeployed or BeaconLost then return end
				FinalRush = true
				Utils.Do(FinalTeams, function(t) SpawnTeam(t[1], t[2], FinalRushScale[Difficulty]) end)
			end)
		end)
	end)
end

-- Timer Set/Start/Text/Stop and "Mission Timer Expired".
StartTimer = function()
	TimerEnd = DateTime.GameTime + DateTime.Seconds(BeaconCountdown)
	TimerRunning = true
	local update
	update = function()
		if not TimerRunning then return end
		local left = TimerEnd - DateTime.GameTime
		if left <= 0 then
			StopTimer()
			OnBeaconDeployed()
			return
		end
		UserInterface.SetMissionText(RA2.Text("MISSION:Sov03d") .. " " .. Utils.FormatTime(left))
		Trigger.AfterDelay(5, update)
	end
	update()
end

StopTimer = function()
	TimerRunning = false
	UserInterface.SetMissionText("")
end

-- [Beacon Deployed], [Sofia 3], [Give Buildings], [WF_Give Buildings], [Allied Conversion],
-- [Allied Conversion Talk], [Allies Yuried], [Sofia 4], [Annouce Win], [Player Wins]
OnBeaconDeployed = function()
	if BeaconLost then return end
	BeaconDeployed = true
	AIStopped = true
	RA2.Speech("Mis_S3_Sofia3")
	RA2.Message("MISSION:Objective2")
	RA2.Sound("ChronoLegionAttack")
	Actor.Create("sov03.lightning", true, { Owner = Neutral, Location = RA2.WP(3) }).Kill()

	RA2.ChangeOwner(RA2.Tagged("Give Buildings"), USSR)
	RA2.ChangeOwner(RA2.Tagged("WF_Give Buildings"), USSR)

	Trigger.AfterDelay(DateTime.Seconds(5), function()
		RA2.Message("MISSION:Sov03e")
		Utils.Do(America.GetActors(), function(a)
			if not a.IsDead and a.HasProperty("Health") then
				Trigger.Clear(a, "OnIdle")
				if a.HasProperty("Stop") then a.Stop() end
				a.Owner = USSR
			end
		end)
		Converted = true
		RevealMap()

		Trigger.AfterDelay(DateTime.Seconds(5), function() RA2.Speech("Mis_A8_AllSoldierTurned") end)
		Trigger.AfterDelay(DateTime.Seconds(5 + 3 + 5 + 1 + 5), function()
			USSR.MarkCompletedObjective(BeaconObjective)
		end)
	end)
end

-- [6 Psi-Corp Create]: Yuri's Psi-Corps troopers with Flak and Tesla troopers drop at the beacon and two
-- pairs of Rhinos drive up to it ([2 Grizzly RE Team] x2, which are Rhinos despite the name).
PsiCorpsReinforcements = function()
	RA2.Paradrop(USSR, { "yuri", "yuri", "yuri", "flakt", "flakt", "flakt", "shk", "shk" }, RA2.WP(28))
	RA2.Paradrop(USSR, { "yuri", "yuri", "yuri", "flakt", "flakt", "shk", "shk", "shk" }, RA2.WP(28))
	Utils.Do({ 0, 4 }, function(delay)
		Trigger.AfterDelay(DateTime.Seconds(delay) + 1, function()
			local tanks = Reinforcements.Reinforce(USSR, { "htnk", "htnk" }, { Map.ClosestEdgeCell(RA2.WP(36)), RA2.WP(36) }, 15)
			Utils.Do(tanks, function(t)
				t.Move(RA2.WP(10), 2)
				t.Move(RA2.WP(28), 2)
			end)
		end)
	end)
	Trigger.AfterDelay(DateTime.Seconds(5), function() RA2.Ping(28, HSLColor.Green) end)
end

-- [Play Movie] / [Play Audio]: Yuri's radar clip the first time, then only his line ([Yuri Movie], [Yuri Audio]).
YuriAppears = function()
	Trigger.AfterDelay(DateTime.Seconds(8), function()
		if YuriMovieShown then
			RA2.Speech("Mis_S10_Yuri")
		else
			YuriMovieShown = true
			RA2.RadarMovie("s01_p01e.bik")
		end
	end)
end

-- Units for a team: infantry droppod teams are paradropped, everything else appears at the waypoint
-- ("Reinforcement (team) [at waypoint]").
SpawnTeam = function(name, wp, scale)
	local team = Teams[name]
	local members = team.Units
	if scale then
		local count = math.max(1, math.floor(#members * scale + 0.5))
		members = { }
		for i = 1, count do members[i] = team.Units[i] end
	end

	local infantry, others = { }, { }
	Utils.Do(members, function(u)
		if team.Droppod and InfantryTypes[u] then infantry[#infantry + 1] = u else others[#others + 1] = u end
	end)

	local units = { }
	if #infantry > 0 then
		RA2.Paradrop(America, infantry, RA2.WP(wp), function(u) RunScript({ u }, team.Script) end)
	end
	if #others > 0 then
		units = Reinforcements.Reinforce(America, others, { RA2.WP(wp) }, 5)
		RunScript(units, team.Script)
	end
	NoteRocketeers(members)
	SpawnedTeams = (SpawnedTeams or 0) + 1
	return units
end

-- The original ScriptTypes, by gist.
RunScript = function(units, script)
	Utils.Do(units, function(u)
		if u.IsDead then return end
		if script == "beacon" then
			-- [Sov03 Lab/Beacon Attack]: attack the beacon (fighting through its defenders), then anything.
			if PsychicBeacon and not PsychicBeacon.IsDead then
				u.AttackMove(PsychicBeacon.Location, 3)
				u.Attack(PsychicBeacon, true, true)
			end
			IdleHunt(u)
		elseif script == "power" then
			-- [Attack Player Base]: go for the player's power, then anything.
			local target = PlayerTarget({ "napowr" })
			if target then u.AttackMove(target, 3) end
			IdleHunt(u)
		elseif script == "sea" then
			-- [Attack from Sea]: in over the river at wp16, then the player's base.
			u.Move(RA2.WP(16), 3)
			local target = PlayerTarget({ "nacnst", "napowr", "naweap", "nahand" })
			if target then u.AttackMove(target, 3) end
			IdleHunt(u)
		elseif script == "guard" then
			-- [Base Defense]: area guard where they were built.
			u.AttackMove(u.Location, 3)
		else
			IdleHunt(u)
		end
	end)
end

PlayerTarget = function(types)
	local buildings = USSR.GetActorsByTypes(types)
	if #buildings == 0 then
		buildings = Utils.Where(USSR.GetActors(), function(a) return a.HasProperty("StartBuildingRepairs") end)
	end
	if #buildings == 0 then return nil end
	return Utils.Random(buildings).Location
end

-- [Rocketeer Detected], [Rocketeer Audio]: the first Rocketeers the Americans field.
NoteRocketeers = function(units)
	if RocketeersSeen then return end
	for _, u in ipairs(units) do
		if u == "jumpjet" then
			RocketeersSeen = true
			RA2.Speech("EVA_EnemyAirArmadaDetected")
			Trigger.AfterDelay(DateTime.Seconds(7), function() RA2.Speech("Unit_Sofia_Rocketeer") end)
			return
		end
	end
end

-- [Create Outpost B Team], [Create IFV Patrol], [Create IFVa/b/c Patrol], [Garrison Teams],
-- [Opening Harass 1-4], [Rubblizer], [BG1 Startup], [AITriggerTypes]
SetupAmerica = function()
	America.Cash = math.max(America.Cash, 100000)

	local outpost = Reinforcements.Reinforce(America, Teams["Base D"].Units, { RA2.WP(1) }, 2)
	Utils.Do(outpost, function(u) u.AttackMove(RA2.WP(1), 2) end)

	local patrols = { { 0, 2, { 3, 2 } }, { 2, 4, { 5, 4 } }, { 4, 6, { 7, 6 } }, { 6, 9, { 8, 9 } } }
	Utils.Do(patrols, function(p)
		Trigger.AfterDelay(DateTime.Seconds(p[1]) + 1, function()
			local ifvs = Reinforcements.Reinforce(America, { "fv", "fv" }, { RA2.WP(p[2]) }, 10)
			local route = { RA2.WP(p[3][1]), RA2.WP(p[3][2]) }
			Utils.Do(ifvs, function(u) u.Patrol(route, true, 25) end)
		end)
	end)

	-- [Garrison Teams]: a GI moves into the buildings at wp31 and wp32 (after the rubblizer has run).
	Trigger.AfterDelay(DateTime.Seconds(2), function()
		local recruited = { }
		Utils.Do({ 31, 32 }, function(wp)
			local building = Closest(RA2.ActorsNear(RA2.WP(wp), 4, function(a)
				return (a.Owner == Civilians or a.Owner == America) and a.HasProperty("HasGarrisoners") and not a.HasGarrisoners
			end), RA2.WP(wp))
			local gi = Closest(Utils.Where(America.GetActorsByType("e1"), function(a) return not Contains(recruited, a) end), RA2.WP(wp))
			if building and gi then
				recruited[#recruited + 1] = gi
				gi.Stop()
				gi.EnterGarrisonable(building)
				GarrisonOrders = (GarrisonOrders or 0) + 1
			end
		end)
	end)

	-- [Rubblizer]: two skyscrapers start the mission already destroyed.
	Trigger.AfterDelay(DateTime.Seconds(1), function()
		Utils.Do(RA2.Tagged("Rubblizer"), function(b) b.Kill() end)
	end)

	-- [Opening Harass 1-4] ("Create Team": formed at the base's factories).
	local harass = {
		{ 200, { "4Rocket Team", "6 Rocket Team" } },
		{ 360, { "10 GIs", "2Grizzly Team" } },
		{ 500, { "2Grizzly Team", "4Rocket Team" } },
		{ 600, { "6 Grizzly Team", "10 GIs", "6 Rocket Team" } }
	}
	Utils.Do(harass, function(h)
		Trigger.AfterDelay(DateTime.Seconds(h[1]), function()
			if AIStopped then return end
			Utils.Do(h[2], function(name) FormTeamAtBase(name) end)
		end)
	end)

	Trigger.AfterDelay(DateTime.Seconds(30), AITeamLoop)
end

-- Lua wrappers of the same actor are different table keys: compare with == instead.
Contains = function(actors, actor)
	for _, a in ipairs(actors) do
		if a == actor then return true end
	end
	return false
end

Closest = function(actors, cell)
	local best, bestDist
	Utils.Do(actors, function(a)
		if a.IsDead then return end
		local d = math.abs(a.Location.X - cell.X) + math.abs(a.Location.Y - cell.Y)
		if not bestDist or d < bestDist then best, bestDist = a, d end
	end)
	return best
end

FactoryFor = function(unit)
	if unit == "mtnk" or unit == "fv" then return "gaweap" end
	if unit == "jumpjet" then return "gaairc" end
	return "gapile"
end

-- A "Create Team" team: the members appear at the factory that would build them (skipped if it is gone).
FormTeamAtBase = function(name)
	local team = Teams[name]
	local units = { }
	Utils.Do(team.Units, function(u)
		local factories = America.GetActorsByType(FactoryFor(u))
		if #factories > 0 then
			local factory = Utils.Random(factories)
			units[#units + 1] = Actor.Create(u, true, { Owner = America, Location = factory.Location + CVec.New(1, 3) })
		end
	end)
	NoteRocketeers(team.Units)
	RunScript(units, team.Script)
	HarassTeams = (HarassTeams or 0) + 1
end

-- The American AI ([AI triggers begin BadGuy1]): one team at a time from the base's factories, chosen by
-- weight among the AITriggerTypes whose condition holds on this difficulty.
AITeamLoop = function()
	if AIStopped then return end
	local again = function(s) Trigger.AfterDelay(DateTime.Seconds(s), AITeamLoop) end

	local eligible, total = { }, 0
	Utils.Do(AITriggers, function(t)
		if t.Skip and t.Skip[Difficulty] then return end
		if t.Own and #America.GetActorsByType(t.Own) == 0 then return end
		if t.Enemy and #USSR.GetActorsByType(t.Enemy) == 0 then return end
		if t.Defense and BaseDefenders and #RA2.Alive(BaseDefenders) > 0 then return end
		if not CanProduce(Teams[t.Team].Units) then return end
		eligible[#eligible + 1] = t
		total = total + t.Weight
	end)
	if #eligible == 0 then return again(10) end

	local roll = Utils.RandomInteger(0, total)
	local pick = eligible[#eligible]
	for _, t in ipairs(eligible) do
		roll = roll - t.Weight
		if roll < 0 then
			pick = t
			break
		end
	end

	local units = { }
	for _, u in ipairs(Teams[pick.Team].Units) do units[#units + 1] = u end
	if pick.Twice then
		for _, u in ipairs(Teams[pick.Team].Units) do units[#units + 1] = u end
	end

	ProduceTeam(units, function(team)
		if pick.Defense then BaseDefenders = team end
		NoteRocketeers(units)
		RunScript(team, Teams[pick.Team].Script)
		AITeamsBuilt = (AITeamsBuilt or 0) + 1
		again(AITeamDelay[Difficulty])
	end)
end

CanProduce = function(units)
	for _, u in ipairs(units) do
		if #America.GetActorsByType(FactoryFor(u)) == 0 then return false end
		if u == "jumpjet" and #America.GetActorsByType("gapile") == 0 then return false end
	end
	return true
end

-- Builds the units through the Americans' production queues (infantry and vehicles in parallel) and calls
-- done(units) once every part has finished. Gives up on a part after two minutes (e.g. its factory was lost).
ProduceTeam = function(units, done)
	if AIStopped then return done({ }) end
	RA2.BuildTeam(America, units, function(u) return InfantryTypes[u] and "gapile" or "gaweap" end, done)
end

-- [Hint_Oil Derricks], [Hint_Oil Derricks_2], [Left/Right Tower Destroyed/Garrisoned], [Truck_Smoke],
-- [Crater_Smoke], [V3 New Build Option], [V3 Audio], [Build War_Yuri Appears], [4 Psi-Corp Create]
SetupHints = function()
	RA2.OnCellTag("Hint_Oil Derricks", function()
		RA2.Message("MISSION:Sov03aa")
		RA2.Reveal(13)
		RA2.Sound("HealCrate")
		RA2.Ping(13)
	end)

	-- "Selected by player" on the derricks, which the player doesn't own (RA2.OnSelected only checks own units).
	local derricks = RA2.Tagged("Hint_Oil Derricks_2")
	local checkDerricks
	checkDerricks = function()
		for _, a in ipairs(Selection.Actors) do
			if Contains(derricks, a) then
				RA2.Message("MISSION:Sov03aa")
				return
			end
		end
		Trigger.AfterDelay(5, checkDerricks)
	end
	checkDerricks()

	local towers = { { "Left Tower Destroyed", 29 }, { "Right Tower Destroyed", 30 } }
	Utils.Do(towers, function(t)
		local tower = RA2.Tagged(t[1])[1]
		if not tower then return end
		Trigger.OnKilled(tower, function()
			Actor.Create("crate", true, { Owner = Neutral, Location = RA2.WP(t[2]) })
		end)
		-- Garrisoned by the player: the view from the top reveals the whole map.
		local watch
		watch = function()
			if tower.IsDead then return end
			if tower.Owner == USSR then
				RevealMap()
				return
			end
			Trigger.AfterDelay(DateTime.Seconds(1), watch)
		end
		watch()
	end)

	Actor.Create("sov03.smoke", true, { Owner = Neutral, Location = RA2.WP(34) })
	local truck = RA2.Tagged("Truck_Smoke")[1]
	if truck then
		Trigger.OnDiscovered(truck, function(self, discoverer)
			if discoverer ~= USSR or TruckSmoke then return end
			TruckSmoke = Actor.Create("sov03.smoke", true, { Owner = Neutral, Location = RA2.WP(33) })
		end)
	end

	RA2.OnOwned({ "v3" }, function()
		Trigger.AfterDelay(DateTime.Seconds(5), function() RA2.Speech("Unit_Sofia_V3") end)
	end)

	RA2.OnOwned({ "naweap" }, function()
		YuriAppears()
		PsiCorps4 = RA2.Paradrop(USSR, { "yuri", "yuri", "yuri", "yuri" }, RA2.WP(34))
		Trigger.AfterDelay(DateTime.Seconds(5), function() RA2.Ping(34, HSLColor.Green) end)
	end)
end

RevealMap = function()
	if MapRevealed then return end
	MapRevealed = true
	Actor.Create("sov03.revealmap", true, { Owner = USSR, Location = LabCell })
end

-- [Player Lose Conditions], [Player Loses]
SetupFailure = function()
	local check
	check = function()
		if BeaconDeployed or LabLost or BeaconLost then return end
		local alive = Utils.Where(USSR.GetActors(), function(a)
			return a.HasProperty("Health") and not a.IsDead and string.sub(a.Type, 1, 7) ~= "pdplane"
		end)
		if #alive == 0 then
			Trigger.AfterDelay(DateTime.Seconds(3), function()
				USSR.MarkFailedObjective(BeaconObjective or LabObjective)
			end)
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), check)
	end
	Trigger.AfterDelay(DateTime.Seconds(5), check)
end

-- [Ambient Ocean], [Ambient City]
SetupAmbience = function()
	local sounds = {
		{ "_Amb_BirdsHarbor", 19 }, { "_Amb_OceanHeavy", 19 }, { "_Amb_OceanHeavy", 20 }, { "_Amb_OceanLight", 21 },
		{ "_Amb_OceanLight", 23 }, { "_Amb_BirdsHarbor", 23 }, { "_Amb_OceanHeavy", 24 }, { "_Amb_BirdsHarbor", 24 },
		{ "_Amb_OceanLight", 25 },
		{ "_Amb_Traffic", 26 }, { "_Amb_UrbanMurmur1", 26 }, { "_Amb_Traffic", 14 }, { "_Amb_UrbanMurmur2", 14 },
		{ "_Amb_Traffic", 3 }, { "_Amb_UrbanMurmur1", 3 }, { "_Amb_Traffic", 11 }, { "_Amb_UrbanMurmur2", 11 },
		{ "_Amb_Traffic", 27 }, { "_Amb_UrbanMurmur1", 27 }
	}
	Utils.Do(sounds, function(s) RA2.Ambient(s[1], s[2]) end)
end
