--[[
   Copyright (c) The OpenRA Developers and Contributors
   This file is part of OpenRA, which is free software. It is made
   available to you under the terms of the GNU General Public License
   as published by the Free Software Foundation, either version 3 of
   the License, or (at your option) any later version. For more
   information, see COPYING.
]]

-- Red Alert 2, Allied mission 4: "Operation: Last Chance" (Chicago).
-- A Lua re-implementation of the original map triggers (ALL04U.MAP). Map, briefing, text and speech are
-- converted from the player's own game files at startup; see ra2-campaign.lua and campaign/ra2/missions.yaml.
--
-- Flow (original trigger names in brackets):
--  1. Six Destroyers and four landing craft (the MCV, Grizzlies and GIs) sail into Lake Michigan; on Easy and
--     Normal Rocketeers fly ahead [StartNavyEnters1-4, StartingDest1-6, StartingForce1-4, Hint -- Destroyer,
--     StartRocketeers - EASY/MED]. Objective 1: clear the shore defences (two Grand Cannons) and establish a
--     base [StartNavyEnters4, RestateObjective1]. Once the MCV is ashore EVA asks for it to be deployed
--     [GrabMCV, Hint-MCV]; losing it before that fails the mission [PlayerLoss3].
--  2. Soviet Conscripts garrison the city by difficulty [Garrison1-3, GarrByBase - Easy/Med/Hard], subs guard
--     the lake [GenerateSubs - MED/HARD] and two patrols set out at 3:20 [RussianPatrols].
--  3. A Construction Yard completes Objective 1 [ConYdBuilt-Obj2Movie, Obj1CompleteSpeech]. 30 s later
--     Objective 2: destroy the Psychic Amplifier before its 50-minute countdown ends [DisplayObjective2,
--     CountdownBegins, RestateObjective2, TimerWarn - 10/5/4/3/2/1min]. Transports with tanks and GIs arrive
--     [BringInTransports, PingTextTransports]; the Soviets sell their lakeside base [RuskySellConYard,
--     RuskySellRefinery] and start their AI 250 s later [StartEnemyProduction, AITriggerTypes]; subs keep
--     coming on Normal/Hard [EnemySubReinforce].
--  4. Destroying the main Construction Yard brings Destroyers [BringInDestroyers1/2, PingTextDestroyers];
--     destroying a Flak Cannon brings ten Rocketeers, while Shock Troopers rush the bridge [BringInRocketeers,
--     PingTextRocketeers]. Garrisoning certain buildings draws tank attacks [TankAttackGar1-4]; capturing the
--     airport sends Rhinos after it on Hard [PlayerCapturedAirport]. The Soviets repair the Amplifier's bridge
--     whenever it falls [CheckBridge, BridgeEngDied, BridgeRepaired] and sell damaged buildings
--     [RuskySellShipyard, RuskySellPower1-3, PlayerCap-Disable1-3, ConYardCaptured, RefineryCaptured]. A
--     police set piece plays out when the player nears the Shock Troopers by the park [TriggeredByAir/Ground/
--     GroundAlt, CopCarSetpiece2]. Monkeys, the Sears Tower's view and a crate are hidden extras
--     [MonkeyForce5, SearsCaptured, Crate - WaterTreatment, Hint-Garrison].
--  5. The Amplifier destroyed: the Soviets stand down, a radar clip plays, the air-raid siren sounds and the
--     mission is won [AmplifierDestroyed, PlayerWin2/3/4].
--  Losing everything [PlayerLoss2] or the countdown running out [PlayerLoss1a-e: the player's forces fall
--  under Yuri's control] fails the mission.
--
-- Not ported: [CreateNewPatrol3] (attached to the Patrol3 team, which nothing creates), [StartRocketeers - HARD]
-- (no difficulty set, never fires), [ChangePlayerAlt2House] (the PlayerAlt2 forces are created as the player's
-- own), the unused TeamTypes BaseDef1-3, V3HintTeam, Garrison5, !Engineers4SovConYard and the cosmetic "Lock/
-- Unlock input", "Make side cheer", "Ion Storm start" and [HackCivilianForEnding]. Approximated: the patrols
-- loop their routes without the scripts' waits/facings; the Soviet AI builds its teams at its own factories but
-- doesn't rebuild its base; after the win the comrade house's silo appears instead of being built
-- [PlayerWin2]; the bridge hut is repaired by destroying the arriving Engineer and restoring the sections.

-- Seconds for the timed triggers ("Elapsed Time" after the enabling trigger). Tests shorten these.
Schedule = {
	Objective1 = 22, Objective2Delay = 30, Transports = 50, SellConYard = 180, AIStart = 250, Countdown = 3000,
	Patrols = 200, SubReinforce = 1100, Restate = 200, WinDelay = 76
}

-- The Soviet AI ([AITriggerTypes], RA2's [General] TeamDelays 3000/2000/1000 frames): seconds between new
-- attack teams and how many attack teams it keeps in the field.
TeamInterval = { easy = 100, normal = 67, hard = 33 }
MaxAttackTeams = { easy = 1, normal = 2, hard = 3 }

-- [General] CampaignMoneyDeltaEasy/Hard.
MoneyDelta = { easy = 5000, normal = 0, hard = -5000 }

-- Original labels used by this mission (the importer exports exactly the quoted names it finds):
-- "MISSION:All04a" "MISSION:All04b" "MISSION:All04c" "MISSION:All04d" "MISSION:All04e" "MISSION:All04g"
-- "MISSION:All04k" "MISSION:All04l" "MISSION:All04m"
-- "Unit_Eva_Destroyer" "EVA_10MinutesRemaining" "EVA_5MinutesRemaining" "EVA_4MinutesRemaining"
-- "EVA_3MinutesRemaining" "EVA_2MinutesRemaining" "EVA_1MinuteRemaining" "CameraSwitch" "PowerOn"
-- "_Amb_OceanLight" "_Amb_BirdsHarbor" "_Amb_BirdsPark" "_Amb_BirdsTemperate1" "_Amb_UrbanMurmur1" "_Amb_UrbanMurmur2"

-- TeamTypes (members).
Teams = {
	Attack01 = { "e2", "e2", "e2", "e2", "e2", "e2", "shk", "shk", "shk", "shk" },
	Attack02 = { "htk", "htk", "htk", "e2", "e2", "e2", "e2", "e2", "e2", "shk", "shk", "shk", "shk" },
	Attack03 = { "htnk", "htnk", "htnk", "htnk" },
	Attack04 = { "v3", "v3" },
	Attack05 = { "e2", "e2", "e2", "e2", "e2", "e2", "e2", "v3", "v3" },
	Attack06 = { "htnk", "htnk", "htnk", "htnk", "v3", "v3", "shk", "shk" },
	Attack07 = { "htnk", "htnk", "htnk", "htnk", "v3", "v3" },
	Attack08 = { "htnk", "htnk" },
	Attack09 = { "shk", "shk" },
	Attack10 = { "htnk", "v3", "shk" },
	V3Escort = { "shk", "shk", "shk", "shk" },
	SubAttack = { "sub", "sub" },
	OneSub = { "sub" },
	DestroyAirport = { "htnk", "htnk" },
	Patrol = { "e2", "e2", "e2", "shk", "shk", "htk" }
}

WorldLoaded = function()
	Allies = Player.GetPlayer("Player")
	Russians = Player.GetPlayer("Russian1")
	AmpHouse = Player.GetPlayer("Russian2")
	Cops = Player.GetPlayer("Cops")
	Civilians = Player.GetPlayer("Civilian1")
	Dominated = Player.GetPlayer("Other1")
	Comrades = Player.GetPlayer("Russian3")
	Neutral = Player.GetPlayer("Neutral")

	RA2.InitPlayer(Allies)
	Difficulty = Difficulty or "normal"
	Allies.Cash = Allies.Cash + MoneyDelta[Difficulty]
	Russians.Cash = math.max(Russians.Cash, 100000)

	Amplifier = RA2.Tagged("AmplifierDestroyed")[1]
	-- Dead actors have no properties left: remember the site for the silo.
	AmplifierSite = Amplifier.Location
	RA2.FocusCamera(RA2.WPos(98))

	SetupIntro()
	SetupObjectives()
	SetupGarrisons()
	SetupSoviets()
	SetupBridge()
	SetupSetPieces()
	SetupHints()
	SetupAmbience()
	SetupFailure()
end

-- Map helpers ------------------------------------------------------------------------------------------

-- Is a cell inside the playable bounds (RectangularIsometric: MPos u = (x - y) / 2, v = x + y), at least
-- `margin` cells from the edge? (Could be promoted to ra2-campaign.lua, reading the bounds from the map.)
InBounds = function(cell, margin)
	local m = margin or 0
	local d = cell.X - cell.Y
	local u = d >= 0 and math.floor(d / 2) or -math.floor(-d / 2)
	local v = cell.X + cell.Y
	return u >= 2 + m and u < 108 - m and v >= 24 + m and v < 152 - m
end

-- The closest cell a few rows inside the playable area. Units placed on (or created at) the map's outermost
-- rows can't path out of them (Map.ClosestEdgeCell returns such a row here), so clamp in map coordinates.
Inside = function(cell)
	local m = 3
	local d = cell.X - cell.Y
	local u = d >= 0 and math.floor(d / 2) or -math.floor(-d / 2)
	local v = cell.X + cell.Y
	u = math.max(2 + m, math.min(107 - m, u))
	v = math.max(24 + m, math.min(151 - m, v))
	local y = (v - (v % 2)) / 2 - u
	return CPos.New(v - y, y)
end

-- Where a "Reinforcement (team)" from waypoint n appears: the waypoint, or the closest cell inside the
-- playable area if the waypoint lies outside it (actors created there never appear).
Origin = function(n)
	local cell = RA2.WP(n)
	if InBounds(cell, 1) then return cell end
	return Inside(cell)
end

Spawn = function(owner, types, n)
	return Reinforcements.Reinforce(owner, types, { Origin(n) }, 3)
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

-- "Entered by (house)" on a civilian building: the player's infantry garrisons it (RV hands the building to
-- the garrison's owner); on an enemy building: an Engineer captured it.
PlayerInside = function(building)
	if building.IsDead then return false end
	if building.Owner == Allies then return true end
	if building.HasProperty("GarrisonerCount") and building.GarrisonerCount > 0 then
		return building.Garrisoners[1].Owner == Allies
	end
	return false
end

OnPlayerEnters = function(building, fn)
	if not building then return end
	local check
	check = function()
		if building.IsDead then return end
		if PlayerInside(building) then
			fn()
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(1), check)
	end
	check()
end

OnFirstDiscovered = function(actors, fn)
	local done = false
	Utils.Do(actors, function(a)
		if not a.HasProperty("Health") then return end
		Trigger.OnDiscovered(a, function(self, discoverer)
			if done or discoverer ~= Allies then return end
			done = true
			fn()
		end)
	end)
end

GetObjective1 = function()
	if not Objective1 then
		Objective1 = Allies.AddPrimaryObjective(RA2.Text("MISSION:All04a"))
	end
	return Objective1
end

GetObjective2 = function()
	if not Objective2 then
		Objective2 = Allies.AddPrimaryObjective(RA2.Text("MISSION:All04b"))
	end
	return Objective2
end

-- Intro --------------------------------------------------------------------------------------------------

-- [StartNavyEnters1-4], [StartingDest1-6], [StartingForce1-4], [Hint -- Destroyer], [StartRocketeers - *],
-- [StartingDestroyersDead - Easy]
SetupIntro = function()
	RA2.Reveal(98)
	RA2.Speech("EVA_EstablishBattlefieldControl")

	-- The six Destroyers waiting at the map edge (BV..BZ, BU) sail to their stations.
	StartingDestroyers = RA2.Tagged("StartingDestroyersDead - Easy")
	local stations = { 16, 1, 17, 19, 20, 47 }
	for i, d in ipairs(StartingDestroyers) do
		-- They are placed one row beyond the playable area, where they can't path: start them at the edge.
		if not InBounds(d.Location, 1) then d.Teleport(Inside(d.Location)) end
		if stations[i] then d.Move(RA2.WP(stations[i]), 1) end
	end

	-- StartingForce1-4: landing craft from waypoint C with the MCV, Grizzlies and GIs. They wait offshore
	-- for the player to bring them in (the original's PlayerAlt2 units are the player's from the start).
	Trigger.AfterDelay(DateTime.Seconds(1), function()
		local entry = Inside(RA2.WP(2))
		local mcv = Reinforcements.ReinforceWithTransport(Allies, "lcrf", { "amcv" }, { entry, RA2.WP(0) }, nil, function() end)
		MCVTransport = mcv[1]
		MCV = mcv[2][1]
		WatchMCV()
		LandingCraft = { MCVTransport }
		Utils.Do({ 21, 22, 46 }, function(n)
			local lc = Reinforcements.ReinforceWithTransport(Allies, "lcrf", { "mtnk", "e1", "e1", "e1", "e1", "e1" },
				{ entry, RA2.WP(n) }, nil, function() end)
			LandingCraft[#LandingCraft + 1] = lc[1]
		end)
	end)

	Trigger.AfterDelay(DateTime.Seconds(2), function()
		RA2.Message("MISSION:All04d")
		PlayerLossArmed = true
	end)

	Trigger.AfterDelay(DateTime.Seconds(7), function()
		RA2.Speech("Unit_Eva_Destroyer")
		RA2.Flash(StartingDestroyers)
	end)

	-- Rocketeers fly ahead to the Grand Cannons on Easy (and attack them), to two lookouts on Normal. The
	-- Hard version of the trigger has no difficulty set and never fires.
	Trigger.AfterDelay(DateTime.Seconds(3), function()
		local origin = Origin(18)
		local cannon = function() return Nearest(Russians.GetActorsByType("gtgcan"), RA2.WP(24)) end
		if Difficulty == "easy" then
			local right = Reinforcements.Reinforce(Allies, { "jumpjet", "jumpjet", "jumpjet" }, { origin }, 2)
			local left = Reinforcements.Reinforce(Allies, { "jumpjet", "jumpjet", "jumpjet" }, { origin }, 2)
			Utils.Do(right, function(r)
				r.Move(RA2.WP(19), 2)
				r.Wait(DateTime.Seconds(10))
				r.Move(RA2.WP(94), 2)
				r.CallFunc(function() local c = cannon() if c then r.Attack(c) end end)
			end)
			Utils.Do(left, function(r)
				r.Move(RA2.WP(16), 2)
				r.Wait(DateTime.Seconds(10))
				r.Move(RA2.WP(95), 2)
				r.Move(RA2.WP(24), 2)
				r.CallFunc(function() local c = cannon() if c then r.Attack(c) end end)
			end)
			StartingRocketeers = Utils.Concat(right, left)
		elseif Difficulty == "normal" then
			local right = Reinforcements.Reinforce(Allies, { "jumpjet", "jumpjet" }, { origin }, 2)
			local left = Reinforcements.Reinforce(Allies, { "jumpjet", "jumpjet" }, { origin }, 2)
			Utils.Do(right, function(r) r.Move(RA2.WP(19), 2) r.Move(RA2.WP(94), 2) end)
			Utils.Do(left, function(r) r.Move(RA2.WP(16), 2) r.Move(RA2.WP(95), 2) end)
			StartingRocketeers = Utils.Concat(right, left)
		end
	end)

	-- [StartingDestroyersDead - Easy]: four new Destroyers if all six are sunk.
	if Difficulty == "easy" then
		Trigger.OnAllKilled(StartingDestroyers, function()
			-- If that was the player's last force, [PlayerLoss2] ends the mission first.
			Trigger.AfterDelay(DateTime.Seconds(1), function()
				if MissionOver then return end
				local left = Utils.Where(Allies.GetActors(), function(a)
					return a.HasProperty("Health") and not a.IsDead and string.sub(a.Type, 1, 7) ~= "pdplane"
				end)
				if #left == 0 then return end
				local stations = { { 73, 16 }, { 74, 1 }, { 75, 17 }, { 76, 19 } }
				Utils.Do(stations, function(s)
					local d = Spawn(Allies, { "dest" }, s[1])[1]
					d.Move(RA2.WP(s[2]), 1)
				end)
				ReplacementDestroyers = true
			end)
		end)
	end
end

-- [GrabMCV], [Hint-MCV], [Hint-MCV2], [PlayerLoss3]: once the MCV is ashore, EVA asks to deploy it. Losing it
-- (or its landing craft with it aboard) before that fails the mission.
WatchMCV = function()
	local lost = function()
		if MCVUnloaded or ConYardBuilt or MissionOver then return end
		MCVLost = true
		MissionOver = true
		Trigger.AfterDelay(DateTime.Seconds(2), function() Allies.MarkFailedObjective(GetObjective1()) end)
	end
	Trigger.OnKilled(MCVTransport, lost)
	Trigger.OnKilled(MCV, lost)

	local check
	check = function()
		if MCVUnloaded or ConYardBuilt then return end
		if not MCV.IsDead and MCV.IsInWorld then
			MCVUnloaded = true
			RA2.Flash({ MCV })
			RA2.Message("MISSION:All04m")
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(1), check)
	end
	check()
end

-- Objectives ---------------------------------------------------------------------------------------------

-- [StartNavyEnters4], [RestateObjective1], [ConYdBuilt-Obj2Movie], [AmplifierDestroyed]
SetupObjectives = function()
	GetObjective1()

	Trigger.AfterDelay(DateTime.Seconds(Schedule.Objective1), function()
		RA2.Message("MISSION:All04a")
		RA2.Speech("EVA_BattlefieldControlOnline")
		Utils.Do({ 49, 50, 24, 8, 9, 88, 89, 90, 91 }, function(n) RA2.Reveal(n) end)
		RA2.Ping(24, HSLColor.Red)
		RA2.Ping(9, HSLColor.Red)
		RA2.Every(Schedule.Restate, function() RA2.Message("MISSION:All04l") end, function() return ConYardBuilt or MissionOver end)
	end)

	RA2.OnOwned({ "gacnst" }, ConYardBuiltEvent)
	Trigger.OnKilled(Amplifier, AmplifierDestroyed)
end

-- [ConYdBuilt-Obj2Movie], [Obj1CompleteSpeech], [EnemySubReinforce]
ConYardBuiltEvent = function()
	if ConYardBuilt or MissionOver then return end
	ConYardBuilt = true
	RA2.RadarMovie("a04_p01e.bik")
	-- Objective 2 must exist before Objective 1 completes, or the mission would end right here.
	GetObjective2()
	Allies.MarkCompletedObjective(GetObjective1())
	Trigger.AfterDelay(DateTime.Seconds(5), function() RA2.Speech("EVA_PrimaryObjectiveAchieved") end)

	Trigger.AfterDelay(DateTime.Seconds(Schedule.Objective2Delay), DisplayObjective2)
	Trigger.AfterDelay(DateTime.Seconds(Schedule.Transports), BringInTransports)
	Trigger.AfterDelay(DateTime.Seconds(Schedule.SellConYard), SellLakesideBase)
	if Difficulty ~= "easy" then
		RA2.Every(Schedule.SubReinforce, function()
			local sub = Spawn(Russians, Teams.OneSub, 4)[1]
			sub.Move(RA2.WP(26), 2)
			sub.AttackMove(RA2.WP(26), 3)
			SubReinforcements = (SubReinforcements or 0) + 1
		end, function() return MissionOver end)
	end
end

-- [DisplayObjective2], [RestateObjective2], [StartEnemyProduction]
DisplayObjective2 = function()
	if MissionOver then return end
	RA2.Message("MISSION:All04b")
	RA2.Speech("EVA_NewObjectiveReceived")
	RA2.Ping(10, HSLColor.Red)
	RA2.Every(Schedule.Restate, function() RA2.Message("MISSION:All04g") end, function() return MissionOver end)
	StartCountdown()
	Trigger.AfterDelay(DateTime.Seconds(Schedule.AIStart), function()
		if MissionOver then return end
		StartAI()
	end)
end

-- [CountdownBegins]: Timer Set 3000 / Timer Text, [TimerWarn - 10/5/4/3/2/1min].
StartCountdown = function()
	TimerEnd = DateTime.GameTime + DateTime.Seconds(Schedule.Countdown)
	TimerRunning = true
	local warnings = { { 600, "EVA_10MinutesRemaining" }, { 300, "EVA_5MinutesRemaining" }, { 240, "EVA_4MinutesRemaining" },
		{ 180, "EVA_3MinutesRemaining" }, { 120, "EVA_2MinutesRemaining" }, { 60, "EVA_1MinuteRemaining" } }
	Utils.Do(warnings, function(w)
		if Schedule.Countdown <= w[1] then return end
		Trigger.AfterDelay(DateTime.Seconds(Schedule.Countdown - w[1]), function()
			if not TimerRunning then return end
			RA2.Speech(w[2])
			if w[1] == 300 then RA2.Reveal(10) end
		end)
	end)

	local update
	update = function()
		if not TimerRunning then return end
		local left = TimerEnd - DateTime.GameTime
		if left <= 0 then
			StopCountdown()
			AmplifierOnline()
			return
		end
		UserInterface.SetMissionText(RA2.Text("MISSION:All04c") .. " " .. Utils.FormatTime(left))
		Trigger.AfterDelay(5, update)
	end
	update()
end

StopCountdown = function()
	TimerRunning = false
	UserInterface.SetMissionText("")
end

-- [PlayerLoss1a-e]: the Amplifier comes online. The player's forces fall under Yuri's control (Other1), sell
-- their own base and the mission is lost.
AmplifierOnline = function()
	if MissionOver then return end
	MissionOver = true
	AmplifierActivated = true
	Camera.Position = RA2.WPos(10)
	RA2.Sound("CameraSwitch")
	Utils.Do(Allies.GetActors(), function(a)
		if a.IsDead or not a.HasProperty("Health") then return end
		if a.HasProperty("Stop") then a.Stop() end
		a.Owner = Dominated
	end)
	Trigger.AfterDelay(DateTime.Seconds(5), function()
		RA2.Sound("PowerOn")
		Utils.Do(Dominated.GetActors(), function(a)
			if not a.IsDead and a.HasProperty("Hunt") then a.Hunt() end
		end)
	end)
	-- [PlayerLoss1d]: Fire Sale.
	Trigger.AfterDelay(DateTime.Seconds(20), function()
		Utils.Do(Dominated.GetActors(), function(a)
			if not a.IsDead and a.HasProperty("Sell") then pcall(function() a.Sell() end) end
		end)
	end)
	Trigger.AfterDelay(DateTime.Seconds(40), function()
		Allies.MarkFailedObjective(GetObjective2())
	end)
end

-- [AmplifierDestroyed], [PlayerWin2 (NukeBuilds)], [PlayerWin3 (Siren)], [PlayerWin4 (DeclareWin)]
AmplifierDestroyed = function()
	if MissionOver then return end
	MissionOver = true
	AmplifierDown = true
	StopCountdown()
	GetObjective2()
	Camera.Position = RA2.WPos(10)
	RA2.Sound("CameraSwitch")
	RA2.Speech("EVA_PrimaryObjectiveAchieved")
	CeaseFire({ Russians, AmpHouse, Comrades })
	RA2.RadarMovie("a04_p02e.bik")

	-- The hidden comrade house starts building a missile silo on the Amplifier's site (its base node).
	Trigger.AfterDelay(DateTime.Seconds(20), function()
		Silo = Actor.Create("namisl", true, { Owner = Comrades, Location = AmplifierSite })
	end)

	Trigger.AfterDelay(DateTime.Seconds(Schedule.WinDelay), function()
		RA2.Sound("AirRaidSiren")
		Trigger.AfterDelay(DateTime.Seconds(1), function()
			Allies.MarkCompletedObjective(GetObjective1())
			Allies.MarkCompletedObjective(GetObjective2())
		end)
	end)
end

-- "Make ally": the Soviets stop and hold their fire, and their AI and teams stand down.
CeaseFire = function(players)
	Utils.Do(players, function(p)
		Utils.Do(p.GetActors(), function(a)
			if a.IsDead then return end
			pcall(function() Trigger.ClearAll(a) end)
			if a.HasProperty("Stop") then a.Stop() end
			if a.HasProperty("Stance") then a.Stance = "HoldFire" end
		end)
	end)
	Utils.Do(Allies.GetActors(), function(a)
		if not a.IsDead and a.HasProperty("Stance") then
			a.Stance = "HoldFire"
			if a.HasProperty("Hunt") then a.Stop() end
		end
	end)
end

-- [StartNavyEnters3: PlayerLoss2], [PlayerLoss2]
SetupFailure = function()
	local check
	check = function()
		if MissionOver then return end
		if PlayerLossArmed then
			local alive = Utils.Where(Allies.GetActors(), function(a)
				return a.HasProperty("Health") and not a.IsDead and string.sub(a.Type, 1, 7) ~= "pdplane"
			end)
			if #alive == 0 then
				MissionOver = true
				Wiped = true
				Trigger.AfterDelay(DateTime.Seconds(2), function()
					Allies.MarkFailedObjective(Objective2 or GetObjective1())
				end)
				return
			end
		end
		Trigger.AfterDelay(DateTime.Seconds(2), check)
	end
	Trigger.AfterDelay(DateTime.Seconds(5), check)
end

-- Reinforcements -----------------------------------------------------------------------------------------

-- [BringInTransports], [PingTextTransports]: Reinforce1-4-Trans from waypoint S, plus a sub to hunt them
-- [EnemySubs].
BringInTransports = function()
	if MissionOver then return end
	EnemySubHunt()
	local loads = {
		{ { "mtnk", "mtnk" }, 1, 56 },
		{ { "mtnk", "e1", "e1", "e1", "e1", "e1" }, 16, 57 },
		{ { "e1", "e1", "e1", "e1", "mtnk", "engineer" }, 47, 58 },
		{ { "mtnk", "e1", "e1", "e1", "e1", "e1" }, 22, 59 }
	}
	TransportReinforcements = { }
	Utils.Do(loads, function(l)
		local lc = Reinforcements.ReinforceWithTransport(Allies, "lcrf", l[1], { Origin(18), RA2.WP(l[2]), RA2.WP(l[3]) }, nil, function() end)
		TransportReinforcements[#TransportReinforcements + 1] = lc[1]
	end)
	Trigger.AfterDelay(DateTime.Seconds(10), function()
		RA2.Ping(22, HSLColor.Green)
		RA2.Message("MISSION:All04e")
		RA2.Speech("EVA_ReinforcementsHaveArrived")
	end)
end

-- EnemySubs: a sub from waypoint AA patrols to wp8, waits, then hunts.
EnemySubHunt = function()
	local sub = Spawn(Russians, Teams.OneSub, 26)[1]
	sub.AttackMove(RA2.WP(8), 2)
	sub.Wait(DateTime.Seconds(20))
	IdleHunt(sub)
	EnemySubsSent = (EnemySubsSent or 0) + 1
	return sub
end

-- [BringInDestroyers1/2], [PingTextDestroyers]: the main Construction Yard destroyed or captured.
BringInDestroyers = function()
	if DestroyersSent then return end
	DestroyersSent = true
	EnemySubHunt()
	local routes = { { 1, 56 }, { 16, 57 }, { 47, 58 }, { 22, 59 } }
	DestroyerReinforcements = { }
	Utils.Do(routes, function(r)
		local d = Reinforcements.Reinforce(Allies, { "dest" }, { Origin(18), RA2.WP(r[1]), RA2.WP(r[2]) }, 0)[1]
		DestroyerReinforcements[#DestroyerReinforcements + 1] = d
	end)
	Trigger.AfterDelay(DateTime.Seconds(10), function()
		RA2.Ping(22, HSLColor.Green)
		RA2.Message("MISSION:All04e")
		RA2.Speech("EVA_ReinforcementsHaveArrived")
	end)
end

-- [BringInRocketeers], [PingTextRocketeers], ShockBridgeGuards
BringInRocketeers = function()
	if RocketeersSent then return end
	RocketeersSent = true
	local types = { }
	for i = 1, 10 do types[i] = "jumpjet" end
	RocketeerReinforcements = Spawn(Allies, types, 51)
	Utils.Do(RocketeerReinforcements, function(r) r.Move(RA2.WP(28), 2) end)
	Trigger.AfterDelay(DateTime.Seconds(15), function()
		RA2.Ping(28, HSLColor.Green)
		RA2.Message("MISSION:All04d")
		RA2.Speech("EVA_ReinforcementsHaveArrived")
	end)

	if MissionOver then return end
	BridgeGuards = Spawn(Russians, { "shk", "shk", "shk", "shk", "shk" }, 60)
	TeamAttack(BridgeGuards, { Quarry.Vehicle, Quarry.Infantry, Quarry.Any }, { 55 })
end

-- Soviets ------------------------------------------------------------------------------------------------

-- [Garrison1-3], [GarrByBase - Easy/Med/Hard]: Conscript squads move into city buildings ("Attack enemy
-- structure" on a civilian type means garrisoning it).
SetupGarrisons = function()
	local garrisons = {
		{ 20, 14, "canewy11", 10 }, { 20, 78, "canewy11", 10 }, { 20, 12, "canwy22", 10 },
		{ 30, 7, "canewy18", ({ easy = 2, normal = 5, hard = 10 })[Difficulty] }
	}
	if Difficulty ~= "easy" then
		garrisons[#garrisons + 1] = { 25, 82, "canewy18", 10 }
		garrisons[#garrisons + 1] = { 25, 14, "cachig01", 10 }
		garrisons[#garrisons + 1] = { 25, 54, "canwy23", 10 }
		garrisons[#garrisons + 1] = { 25, 15, "canewy10", 10 }
		garrisons[#garrisons + 1] = { 25, 25, "cachig01", 10 }
	end
	if Difficulty == "hard" then
		garrisons[#garrisons + 1] = { 12, 15, "cachig04", 10 }
	end

	GarrisonSquads = 0
	Utils.Do(garrisons, function(g)
		Trigger.AfterDelay(DateTime.Seconds(g[1]), function()
			local types = { }
			for i = 1, g[4] do types[i] = "e2" end
			local squad = Spawn(Russians, types, g[2])
			GarrisonSquads = GarrisonSquads + 1
			local building = Nearest(Utils.Where(Civilians.GetActorsByType(g[3]), function(b)
				return b.HasProperty("GarrisonerCount")
			end), RA2.WP(g[2]))
			Utils.Do(squad, function(c)
				if building and not building.IsDead and building.Owner ~= Allies then
					c.EnterGarrisonable(building)
				end
				-- Whoever finds no room stays to guard the spot.
				Trigger.AfterDelay(DateTime.Seconds(40), function()
					if not c.IsDead and c.IsInWorld and c.IsIdle then c.AttackMove(RA2.WP(g[2]), 3) end
				end)
			end)
		end)
	end)
end

-- Target classes of the original team scripts ("Attack" quarry types) among the player's actors.
Quarry = {
	Any = function(a) return true end,
	Building = function(a) return a.HasProperty("StartBuildingRepairs") end,
	Infantry = function(a) return a.HasProperty("Move") and Utils.Any({ "e1", "engineer", "jumpjet", "dog", "ggi", "spy", "snipe" }, function(t) return t == a.Type end) end,
	Vehicle = function(a) return a.HasProperty("Move") and not Quarry.Infantry(a) end,
	Harvester = function(a) return a.Type == "cmin" end,
	Factory = function(a) return Utils.Any({ "gapile", "gaweap", "gaairc", "gayard", "gacnst" }, function(t) return t == a.Type end) end,
	Defense = function(a) return Utils.Any({ "gapill", "nasam", "gawall", "atesla", "gtgcan" }, function(t) return t == a.Type end) end,
	Power = function(a) return a.Type == "gapowr" end,
	Type = function(t) return function(a) return a.Type == t end end,
	Actor = function(actor) return function(a) return a == actor end end
}

PlayerTargets = function(filter)
	return Utils.Where(Allies.GetActors(), function(a)
		return not a.IsDead and a.IsInWorld and a.HasProperty("Health") and filter(a)
	end)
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
				-- No path to that spot: let the unit find its own way.
				u.Hunt()
			else
				local clamp = function(v) return math.max(-3, math.min(3, v)) end
				u.AttackMove(CPos.New(target.Location.X + clamp(dx), target.Location.Y + clamp(dy)), 2)
			end
			lastSeen[key] = u.Location
		end)
		Trigger.AfterDelay(DateTime.Seconds(4), step)
	end
	step()
end

-- The original ScriptTypes by their quarry lists.
Scripts = {
	refinery = { Quarry.Type("garefn"), Quarry.Harvester, Quarry.Building, Quarry.Any },
	infantry = { Quarry.Infantry, Quarry.Any },
	tanks = { Quarry.Defense, Quarry.Vehicle, Quarry.Type("gacnst"), Quarry.Building, Quarry.Any },
	power = { Quarry.Power, Quarry.Defense, Quarry.Factory, Quarry.Building, Quarry.Any },
	armor = { Quarry.Defense, Quarry.Factory, Quarry.Building, Quarry.Vehicle, Quarry.Any },
	basedef = { Quarry.Defense, Quarry.Building, Quarry.Any },
	any = { Quarry.Any },
	navy = { Quarry.Type("gayard"), Quarry.Vehicle, Quarry.Any },
	airport = { Quarry.Type("caairp"), Quarry.Type("cahosp"), Quarry.Building, Quarry.Any }
}

-- [AITriggerTypes] for Russian1 (from [StartEnemyProduction]), [RussianPatrols], [GenerateSubs - MED/HARD],
-- [AllRussianHunt], [PlayerCapturedAirport], [TankAttackGar1-4], [RuskySellShipyard], [RuskySellPower1-3],
-- [BringInDestroyers1/2], [BringInRocketeers]
SetupSoviets = function()
	-- Conditions are the original's ("enemy owns" = the player owns).
	local enemyOwns = function(t, n) return function() return #PlayerTargets(Quarry.Type(t)) >= (n or 1) end end
	local enemyOwnsAtMost = function(t, n) return function() return #PlayerTargets(Quarry.Type(t)) <= n end end
	local owns = function(t) return function() return #Russians.GetActorsByType(t) >= 1 end end
	local ownsExactly = function(t, n) return function() return #Russians.GetActorsByType(t) == n end end
	-- "Enemy house in red power": drain above output (RV's Low or Critical).
	local lowPower = function() return Allies.PowerState ~= "Normal" end
	local E, N, H = { easy = true }, { normal = true, hard = true }, { hard = true }
	local all = { easy = true, normal = true, hard = true }
	local concat = function(a, b)
		local t = { }
		Utils.Do(a, function(x) t[#t + 1] = x end)
		Utils.Do(b, function(x) t[#t + 1] = x end)
		return t
	end

	AITriggers = {
		{ Name = "!InfantryRush(M-H)", Units = Teams.Attack01, Weight = 70, Diff = N, Cond = enemyOwns("garefn"), Script = "refinery" },
		{ Name = "!Flak-InfantryTeam", Units = Teams.Attack02, Weight = 60, Diff = all, Cond = enemyOwns("gapile"), Script = "infantry" },
		{ Name = "!SubsNavyYardTeam", Units = Teams.SubAttack, Weight = 40, Diff = N, Cond = enemyOwns("gayard"), Script = "navy" },
		{ Name = "!TankRush", Units = Teams.Attack03, Weight = 50, Diff = all, Cond = owns("naweap"), Script = "tanks" },
		{ Name = "!V3Bombard1", Units = concat(Teams.Attack04, Teams.V3Escort), Weight = 60, Diff = all, Cond = owns("naweap"), Script = "power" },
		{ Name = "!V3Bombard2", Units = concat(Teams.Attack05, Teams.V3Escort), Weight = 40, Diff = N, Cond = enemyOwns("gapowr", 5), Script = "power" },
		{ Name = "!ArmorAttack(MED)", Units = Teams.Attack06, Weight = 40, Diff = N, Cond = owns("nacnst"), Script = "armor" },
		{ Name = "!ArmorAttack(LRG)", Units = concat(Teams.Attack06, Teams.Attack03), Weight = 50, Diff = H, Cond = owns("nacnst"), Script = "armor" },
		{ Name = "!ArmorVSBaseDef", Units = Teams.Attack07, Weight = 40, Diff = N, Cond = lowPower, Script = "basedef" },
		{ Name = "!InfantryAttack", Units = Teams.Attack01, Weight = 50, Diff = N, Cond = owns("nacnst"), Script = "refinery" },
		{ Name = "!EarlyTanks", Units = Teams.Attack08, Weight = 70, Diff = all, Cond = enemyOwnsAtMost("garefn", 1), Script = "any" },
		{ Name = "!EarlyShockTroops", Units = Teams.Attack09, Weight = 60, Diff = all, Cond = enemyOwnsAtMost("gapowr", 1), Script = "any" },
		{ Name = "!SmallSubHunt", Units = Teams.OneSub, Weight = 40, Diff = N, Cond = ownsExactly("nayard", 1), Script = "subhunt" },
		{ Name = "!ArmorAttack(SML)", Units = Teams.Attack10, Weight = 50, Diff = E, Cond = owns("nacnst"), Script = "armor" },
		{ Name = "!ArmorVSBaseDef2", Units = Teams.Attack08, Weight = 50, Diff = E, Cond = lowPower, Script = "any" },
		{ Name = "!SubsNavyYardTeamEasy", Units = Teams.OneSub, Weight = 40, Diff = E, Cond = enemyOwns("gayard"), Script = "navy" },
		{ Name = "!AttackAirport(Hard)", Units = Teams.DestroyAirport, Weight = 60, Diff = H, Cond = function() return #PlayerTargets(Quarry.Type("caairp")) == 1 end, Script = "airport" },
		{ Name = "!InfantryRush(EASY)", Units = Teams.Attack01, Weight = 60, Diff = E, Cond = enemyOwns("garefn", 2), Script = "refinery" }
	}

	-- [RussianPatrols]: Patrol1/Patrol2 march through the city from the map edge.
	Trigger.AfterDelay(DateTime.Seconds(Schedule.Patrols), function()
		if MissionOver then return end
		local routes = { { 5, { 78, 79, 80, 81, 82, 83 } }, { 6, { 84, 80, 85, 86, 81 } } }
		Patrols = { }
		Utils.Do(routes, function(r)
			local team = Spawn(Russians, Teams.Patrol, r[1])
			local cells = { }
			Utils.Do(r[2], function(n) cells[#cells + 1] = RA2.WP(n) end)
			Utils.Do(team, function(u) u.Patrol(cells, true, 30) end)
			Patrols[#Patrols + 1] = team
		end)
	end)

	-- [GenerateSubs - MED/HARD]
	if Difficulty == "hard" then
		Spawn(Russians, Teams.OneSub, 92)
	end
	if Difficulty ~= "easy" then
		Spawn(Russians, Teams.OneSub, 93)
	end

	-- [AllRussianHunt]: "Destroyed Buildings All" counts sold and captured buildings too (OnAllKilledOrCaptured
	-- misses sold ones), so poll for the house's last building.
	local huntCheck
	huntCheck = function()
		if MissionOver then return end
		local left = Utils.Where(Russians.GetActors(), function(a)
			return not a.IsDead and a.HasProperty("StartBuildingRepairs")
		end)
		if #left > 0 then
			Trigger.AfterDelay(DateTime.Seconds(3), huntCheck)
			return
		end
		RussiansHunt = true
		Utils.Do(Russians.GetActors(), function(a)
			if not a.IsDead and a.HasProperty("Hunt") then
				a.Stop()
				IdleHunt(a)
			end
		end)
	end
	Trigger.AfterDelay(DateTime.Seconds(3), huntCheck)

	-- [PlayerCapturedAirport] (Normal/Hard): Rhinos go for the airport once the player holds it.
	if Difficulty ~= "easy" then
		OnPlayerEnters(RA2.Tagged("PlayerCapturedAirport")[1], function()
			if MissionOver then return end
			AirportAttack = true
			RA2.BuildTeam(Russians, Teams.DestroyAirport, FactoryFor, function(units)
				TeamAttack(units, Scripts.airport)
			end)
		end)
	end

	-- [TankAttackGar1-4]: garrisoning these buildings draws Rhinos (from waypoint BI, via wp80).
	local tankAttacks = {
		{ "TankAttackGar1", H, { "htnk", "htnk" }, 63 },
		{ "TankAttackGar2", N, { "htnk", "htnk" }, 64 },
		{ "TankAttackGar3", H, { "htnk" }, 64 },
		{ "TankAttackGar4", all, { "htnk" }, 65 }
	}
	TankAttacksSent = 0
	Utils.Do(tankAttacks, function(t)
		if not t[2][Difficulty] then return end
		local building = RA2.Tagged(t[1])[1]
		OnPlayerEnters(building, function()
			if MissionOver then return end
			TankAttacksSent = TankAttacksSent + 1
			local tanks = Spawn(Russians, t[3], 60)
			TeamAttack(tanks, { Quarry.Actor(building), Quarry.Building, Quarry.Any }, { 80, t[4] })
		end)
	end)

	-- [RuskySellShipyard] at half health, [RuskySellPower1-3] at a quarter, unless the player took them
	-- [PlayerCap-Disable1-3].
	local sellAt = function(building, fraction)
		if not building then return end
		Trigger.OnDamaged(building, function()
			if building.IsDead or building.Owner ~= Russians or MissionOver then return end
			if building.Health <= building.MaxHealth * fraction then
				Trigger.ClearAll(building)
				SoldBuildings = (SoldBuildings or 0) + 1
				building.Sell()
			end
		end)
	end
	sellAt(RA2.Tagged("RuskySellShipyard")[1], 0.5)
	Utils.Do({ "PlayerCap-Disable1", "PlayerCap-Disable2", "PlayerCap-Disable3" }, function(t)
		sellAt(RA2.Tagged(t)[1], 0.25)
	end)

	-- [BringInDestroyers1/2]: the main Construction Yard destroyed or captured.
	local mainYard = RA2.Tagged("BringInDestroyers2")[1]
	if mainYard then
		Trigger.OnKilled(mainYard, BringInDestroyers)
		OnPlayerEnters(mainYard, BringInDestroyers)
	end

	-- [BringInRocketeers]: either Flak Cannon destroyed.
	Utils.Do(RA2.Tagged("BringInRocketeers"), function(flak)
		Trigger.OnKilled(flak, BringInRocketeers)
	end)
end

-- [RuskySellConYard], [RuskySellRefinery], [ConYardCaptured], [RefineryCaptured]: 3 minutes after the
-- player's base is up the Soviets sell their lakeside Construction Yard, then its refinery.
SellLakesideBase = function()
	if MissionOver then return end
	local yard = RA2.Tagged("ConYardCaptured")[1]
	local refinery = RA2.Tagged("RefineryCaptured")[1]
	if not yard or yard.IsDead or yard.Owner ~= Russians then return end
	LakesideYardSold = true
	yard.Sell()
	Trigger.AfterDelay(DateTime.Seconds(3), function()
		if refinery and not refinery.IsDead and refinery.Owner == Russians then
			LakesideRefinerySold = true
			refinery.Sell()
		end
	end)
end

FactoryFor = function(unit)
	if unit == "sub" then return "nayard" end
	if unit == "htnk" or unit == "htk" or unit == "v3" then return "naweap" end
	return "nahand"
end

CanProduce = function(units)
	for _, u in ipairs(units) do
		if #Russians.GetActorsByType(FactoryFor(u)) == 0 then return false end
	end
	return true
end

-- [StartEnemyProduction]: the Soviet AI. Teams are built at the base's own factories, one team at a time,
-- picked by weight among the AITriggerTypes whose condition holds on this difficulty.
StartAI = function()
	AIStarted = true
	local attackTeams = { }
	local busy = false
	local lastAttack = -100000
	local tick
	tick = function()
		if MissionOver then return end
		Trigger.AfterDelay(DateTime.Seconds(3), tick)
		if busy then return end
		attackTeams = Utils.Where(attackTeams, function(t) return #RA2.Alive(t) > 0 end)
		if #attackTeams >= MaxAttackTeams[Difficulty] then return end
		if DateTime.GameTime - lastAttack < DateTime.Seconds(TeamInterval[Difficulty]) then return end

		local eligible, total = { }, 0
		Utils.Do(AITriggers, function(t)
			if t.Diff[Difficulty] and t.Cond() and CanProduce(t.Units) then
				eligible[#eligible + 1] = t
				total = total + t.Weight
			end
		end)
		if total == 0 then return end
		local roll = Utils.RandomInteger(0, total)
		local team = eligible[#eligible]
		for _, t in ipairs(eligible) do
			roll = roll - t.Weight
			if roll < 0 then
				team = t
				break
			end
		end

		busy = true
		lastAttack = DateTime.GameTime
		RA2.BuildTeam(Russians, team.Units, FactoryFor, function(units)
			busy = false
			if #units == 0 or MissionOver then return end
			attackTeams[#attackTeams + 1] = units
			AITeamsSent = (AITeamsSent or 0) + 1
			LastAITeam = team.Name
			if team.Script == "subhunt" then
				Utils.Do(units, function(u)
					u.AttackMove(RA2.WP(8), 2)
					u.Wait(DateTime.Seconds(20))
					IdleHunt(u)
				end)
			else
				TeamAttack(units, Scripts[team.Script])
			end
		end)
	end
	tick()
end

-- [CheckBridge], [BridgeEngDied], [BridgeRepaired]: when the bridge to the Amplifier falls, the Soviets send an
-- Engineer into its hut (it is used up), and another whenever one dies on the way.
SetupBridge = function()
	BridgeCell = RA2Data.CellTags["CheckBridge"][1]
	BridgeHut = RA2.Tagged("BridgeRepaired")[1]
	local onBridge = function(a) return RA2.IsBridgeSection(a) and a.Location.X == BridgeCell.X end
	BridgeSectionsAtStart = #RA2.ActorsNear(BridgeCell, 5, onBridge)
	BridgeOpen = true

	local watch
	watch = function()
		Trigger.AfterDelay(DateTime.Seconds(2), watch)
		if not BridgeOpen or MissionOver then return end
		if #RA2.ActorsNear(BridgeCell, 5, onBridge) < BridgeSectionsAtStart then
			BridgeOpen = false
			SendBridgeEngineer()
		end
	end
	Trigger.AfterDelay(DateTime.Seconds(2), watch)
end

SendBridgeEngineer = function()
	if BridgeOpen or MissionOver or not BridgeHut or BridgeHut.IsDead then return end
	RA2.BuildTeam(Russians, { "engineer" }, FactoryFor, function(units)
		local engineer = units[1]
		if not engineer then
			Trigger.AfterDelay(DateTime.Seconds(30), SendBridgeEngineer)
			return
		end
		BridgeEngineersSent = (BridgeEngineersSent or 0) + 1
		BridgeEngineer = engineer
		-- The hut's own cell is a building, and a move order onto it goes nowhere: walk to the free cells around
		-- it in turn (closest first) until one is reached.
		local spots = { }
		for r = 1, 3 do
			for dx = -r, r do
				for dy = -r, r do
					if math.max(math.abs(dx), math.abs(dy)) == r then
						spots[#spots + 1] = CPos.New(BridgeHut.Location.X + dx, BridgeHut.Location.Y + dy)
					end
				end
			end
		end
		local spot = 1
		engineer.Move(spots[spot], 0)
		Trigger.OnKilled(engineer, function()
			Trigger.AfterDelay(DateTime.Seconds(5), SendBridgeEngineer)
		end)
		local arrive
		local lastCell, stuck = nil, 0
		arrive = function()
			if engineer.IsDead or BridgeOpen then return end
			local d = math.max(math.abs(engineer.Location.X - BridgeHut.Location.X), math.abs(engineer.Location.Y - BridgeHut.Location.Y))
			if d <= 3 then
				Trigger.ClearAll(engineer)
				engineer.Destroy()
				RepairBridge()
				return
			end
			if engineer.IsIdle then
				stuck = (lastCell and lastCell.X == engineer.Location.X and lastCell.Y == engineer.Location.Y) and stuck + 1 or 0
				if stuck >= 2 then
					spot = spot % #spots + 1
					stuck = 0
				end
				engineer.Move(spots[spot], 0)
			end
			lastCell = engineer.Location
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
	Utils.Do(dead, function(d)
		Actor.Create(string.sub(d.Type, 1, -6), true, { Owner = d.Owner, Location = d.Location })
		d.Destroy()
	end)
	BridgeOpen = true
	BridgeRepairs = (BridgeRepairs or 0) + 1
end

-- Set pieces ---------------------------------------------------------------------------------------------

-- [TriggeredByAir], [TriggeredByGround], [TriggeredByGroundAlt], [CopCarSetpiece2]: spotting the three Shock
-- Troopers by the park (or crossing the line west of the lakeside base) brings three police cars; when the
-- first arrives the Shock Troopers come out and hunt.
SetupSetPieces = function()
	local shockTroopers = RA2.Tagged("TriggeredByGroundAlt")
	local line = RA2Data.CellTags["TriggeredByGroundAlt"][2].X

	local copsArrived = function()
		if CopKillersSent then return end
		CopKillersSent = true
		RA2.Reveal(62)
		Utils.Do(RA2.Alive(shockTroopers), function(s)
			s.Stop()
			IdleHunt(s)
		end)
	end

	local started = false
	local start = function()
		if started then return end
		started = true
		CopsSent = { }
		Utils.Do({ 1, 2, 3 }, function(i)
			Trigger.AfterDelay(DateTime.Seconds(i - 1) + 1, function()
				local car = Spawn(Cops, { "cop.armed" }, 61)[1]
				CopsSent[#CopsSent + 1] = car
				car.Move(RA2.WP(62), 1)
				if i == 1 then
					local arrived
					arrived = function()
						if car.IsDead then return copsArrived() end
						if math.abs(car.Location.X - RA2.WP(62).X) + math.abs(car.Location.Y - RA2.WP(62).Y) <= 3 then
							return copsArrived()
						end
						Trigger.AfterDelay(DateTime.Seconds(1), arrived)
					end
					arrived()
				end
				car.CallFunc(function()
					local target = Nearest(RA2.Alive(shockTroopers), car.Location)
					if target then car.Attack(target) end
				end)
			end)
		end)
	end

	OnFirstDiscovered(shockTroopers, start)
	local watch
	watch = function()
		if started then return end
		local crossed = Utils.Any(Allies.GetActors(), function(a)
			return not a.IsDead and a.IsInWorld and a.HasProperty("Move") and a.Location.X <= line
		end)
		if crossed then
			start()
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(1), watch)
	end
	watch()
end

-- [MonkeyForce5], [SearsCaptured], [Crate - WaterTreatment], [Hint-Garrison]
SetupHints = function()
	OnFirstDiscovered(RA2.Tagged("Hint-Garrison"), function()
		RA2.Message("MISSION:All04k")
	end)

	if Difficulty ~= "easy" then
		OnPlayerEnters(RA2.Tagged("MonkeyForce5")[1], function()
			Monkeys = Spawn(Allies, { "josh", "josh", "josh", "josh", "josh" }, 3)
			RA2.Sound("Bonus")
		end)
	end

	OnPlayerEnters(RA2.Tagged("SearsCaptured")[1], function()
		MapRevealed = true
		Actor.Create("all04.revealmap", true, { Owner = Allies, Location = RA2.WP(98) })
	end)

	local crateDropped = false
	Utils.Do(RA2.Tagged("Crate - WaterTreatment"), function(b)
		Trigger.OnKilled(b, function()
			if crateDropped then return end
			crateDropped = true
			Actor.Create("crate", true, { Owner = Neutral, Location = RA2.WP(71) })
		end)
	end)
end

-- [AmbientSounds1/2]
SetupAmbience = function()
	local sounds = {
		{ "_Amb_OceanLight", 23 }, { "_Amb_OceanLight", 29 }, { "_Amb_OceanLight", 30 }, { "_Amb_OceanLight", 31 },
		{ "_Amb_OceanLight", 32 }, { "_Amb_OceanLight", 33 }, { "_Amb_OceanLight", 34 }, { "_Amb_OceanLight", 35 },
		{ "_Amb_OceanLight", 36 },
		{ "_Amb_BirdsHarbor", 37 }, { "_Amb_BirdsPark", 38 }, { "_Amb_BirdsPark", 39 }, { "_Amb_BirdsPark", 41 },
		{ "_Amb_BirdsTemperate1", 40 }, { "_Amb_BirdsHarbor", 42 }, { "_Amb_UrbanMurmur1", 43 }, { "_Amb_UrbanMurmur1", 44 },
		{ "_Amb_UrbanMurmur2", 45 }
	}
	Utils.Do(sounds, function(s) RA2.Ambient(s[1], s[2]) end)
end
