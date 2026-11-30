--[[
   Copyright (c) The OpenRA Developers and Contributors
   This file is part of OpenRA, which is free software. It is made
   available to you under the terms of the GNU General Public License
   as published by the Free Software Foundation, either version 3 of
   the License, or (at your option) any later version. For more
   information, see COPYING.
]]

-- Red Alert 2, Soviet mission 11: "Operation: Red Revolution" (Moscow).
-- A Lua re-implementation of the original map triggers (SOV11S.MAP). Map, briefing, text and speech are
-- converted from the player's own game files at startup; see ra2-campaign.lua and campaign/ra2/missions.yaml.
--
-- Flow (original trigger names in brackets):
--  1. Battlefield control is established south of Moscow; the Kremlin is pinged and revealed [Lock Input,
--     Mission Start 2]. The two Kirovs take position and the MCV rolls north and deploys [Starting Forces,
--     Starting Forces 2, Start Scroll]; once the Construction Yard stands, control comes online [Unlock Input,
--     Unlock Input 2].
--  2. Objective: destroy the Kremlin, where Yuri is cowering [Mission Start, Ping Yuri's Base every 3 min].
--     Destroying it wins [Yuri Defeated, MISSION VICTORY, Cheer]; losing everything fails [Lose Condition 1,
--     MISSION FAIL].
--  3. Three Yuri-controlled houses fight back with their AI teams [Enable Production: BadGuy1 (at once),
--     Enable Production: Bad2 (4:40), Bad Guy 3 (at once), AITriggerTypes by difficulty]; the tank teams
--     are protected by BadGuy2's Iron Curtain (recharge 10 min, map override).
--  4. At 7:30 V3s, an Apocalypse and Terror Drones arrive [Reinforcements Arrive], pinged every 90 s until
--     the player selects one of them [Ping2, Disable Ping2].
--  5. Building a Nuclear Missile Silo makes Yuri send Kirov armadas (size by difficulty) every 200 s for as
--     long as the silo stands [Start Nuke Attacks 1-5, Create Kirovs Easy/Medium/Hard a, Kirov Timer,
--     Nuke Destroyed].
--  6. Yuri taunts the player's first War Factory, Kirov and Terror Drone [Yuri Audio 1-3(b)]; radar movies
--     play for the Battle Lab, the Iron Curtain at 3:00 and Yuri's first attack [Psychic Sensor Movie,
--     Play IC Movie, Yuri Taunt Movie]. Crates, ambient sounds and the easter egg [Create Crates,
--     Start Ambient Sounds 1-3, Secret, Secret 2].
--
-- Not ported: [Base Attack 1] (attached to nothing, so it never fires in the original either), [Cheer] (an
-- infantry animation), the input lock of [Lock Input]/[Unlock Input 2] and the sidebar tab/cameo flash of
-- [Psychic Sensor Movie]; [Start Scroll] centres the view at once. AI trigger "BG1 - Tanks1" builds the player's
-- Reinforcements team type, which the enemy can't field. Team types no AI trigger uses (Conscripts4, Engineer
-- Rush) stay unused.
--
-- Tuning for RV (see tests/campaign/scenarios/soviet-11-balance): RV's Yuri mind-controls a tank per Yuri and
-- each one Yuri's house trains is copied by all eight Cloning Vats, which in RV left 120-190 Yuris round the
-- Kremlin and the mission unwinnable. The vats stop cloning once Yuri's house has YuriCap Yuris.

-- Seconds after the start for the timed triggers ("Elapsed Time").
Schedule = {
	Objective = 5, StartingForces = 3, MCV = 9, Scroll = 14, PingKremlin = 180, ICMovie = 180,
	Bad2Production = 280, Reinforcements = 450, ReinforcementPing = 90, KirovTimer = 200
}

-- [General] CampaignMoneyDeltaEasy=2500, CampaignMoneyDeltaHard=-2000 on the player's 10000.
CashDelta = { easy = 2500, normal = 0, hard = -2000 }

-- The AI teams: seconds between new attack teams ([General] TeamDelays=1000,750,500 frames) and how many
-- attack teams each house keeps in the field.
TeamInterval = { easy = 67, normal = 50, hard = 33 }
MaxAttackTeams = { easy = 1, normal = 2, hard = 3 }

-- [IronCurtainSpecial] RechargeTime=10 (minutes); the AI's Iron Curtain charges from the start.
IronCurtainRecharge = 600

-- Kirov armadas per difficulty [Create Kirovs Easy/Medium/Hard a]: { waypoint, Kirov (Left) script }.
KirovWaves = {
	easy = { { 42, true }, { 49, false } },
	normal = { { 42, true }, { 41, true }, { 49, false }, { 48, false } },
	hard = { { 42, true }, { 41, true }, { 40, true }, { 49, false }, { 48, false }, { 49, false } }
}
KirovPings = { easy = { 42, 49 }, normal = { 41, 48 }, hard = { 40, 48 } }

-- Balance (RV): the most Yuris Yuri's house keeps; clones beyond this are not made.
YuriCap = { easy = 20, normal = 30, hard = 40 }

-- Original labels used by this mission (the importer exports exactly the quoted names it finds):
-- "MISSION:Sov11a" "MISSION:Sov11b" "MISSION:Sov11d" "MISSION:Sov11k" "MISSION:Sov11f" "MISSION:All01q"
-- "Mis_S11_SofiaStopYuri" "Mis_S11_SofiaKirovWarning" "Mis_S11_SofiaBuildFlakCannons" "Mis_S11_YuriTaunt1"
-- "Mis_S11_YuriTaunt2" "Mis_S11_YuriTaunt4" "Mis_S11_YuriTaunt5" "EVA_EnemyAirArmadaDetected" "HealCrate"
-- "_Amb_WindCold" "_Amb_BirdsNightOwl" "_Amb_WindPlains" "_Amb_CricketBed" "_Amb_CricketChirps"
-- "_Amb_UrbanMurmur1" "_Amb_UrbanMurmur2" "_Amb_WavesLake"

WorldLoaded = function()
	USSR = Player.GetPlayer("Player")
	Occupied1 = Player.GetPlayer("BadGuy1")
	Occupied2 = Player.GetPlayer("BadGuy2")
	YuriHouse = Player.GetPlayer("BadGuy3")
	Civilians = Player.GetPlayer("Civilian1")
	Neutral = Player.GetPlayer("Neutral")

	RA2.InitPlayer(USSR)
	Difficulty = Difficulty or "normal"
	USSR.Cash = USSR.Cash + CashDelta[Difficulty]

	Kremlin = RA2.Tagged("Yuri Defeated")[1]
	MCV = USSR.GetActorsByType("smcv")[1]
	KremlinObjective = USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov11a"))
	RA2.FocusCamera(MCV.CenterPosition)

	SetupIntro()
	SetupKremlin()
	SetupReinforcements()
	SetupNukeAttacks()
	SetupTaunts()
	SetupEnemies()
	SetupExtras()
	SetupAmbience()
	SetupFailure()
end

-- [Lock Input], [Mission Start 2], [Starting Forces], [Starting Forces 2], [Start Scroll], [Unlock Input],
-- [Unlock Input 2], [Mission Start], [Ping Yuri's Base], [Play IC Movie]
SetupIntro = function()
	RA2.Speech("EVA_EstablishBattlefieldControl")
	RA2.Ping(98, HSLColor.Red)
	Utils.Do({ 7, 8, 9, 10 }, function(n) RA2.Reveal(n) end)

	-- "Create Team" recruits the two Kirovs (Player Kirov 1/2 -> waypoints 45/44) and the MCV (-> 46, deploy).
	Trigger.AfterDelay(DateTime.Seconds(Schedule.StartingForces), function()
		local kirovs = USSR.GetActorsByType("zep")
		table.sort(kirovs, function(a, b) return a.Location.X < b.Location.X end)
		if kirovs[1] then kirovs[1].Move(RA2.WP(45)) end
		if kirovs[2] then kirovs[2].Move(RA2.WP(44)) end
	end)
	Trigger.AfterDelay(DateTime.Seconds(Schedule.MCV), function()
		if MCV.IsDead or MCV.Owner ~= USSR then return end
		MCV.Move(RA2.WP(46))
		MCV.Deploy()
	end)
	Trigger.AfterDelay(DateTime.Seconds(Schedule.Scroll), function() Camera.Position = RA2.WPos(99) end)

	RA2.OnOwned({ "nacnst" }, function()
		Trigger.AfterDelay(DateTime.Seconds(3), function()
			ControlOnline = true
			RA2.Speech("EVA_BattlefieldControlOnline")
			RA2.Message("MISSION:All01q")
		end)
	end)

	Trigger.AfterDelay(DateTime.Seconds(Schedule.Objective), function()
		RA2.Message("MISSION:Sov11a")
		RA2.Speech("Mis_S11_SofiaStopYuri")
	end)
	RA2.Every(Schedule.PingKremlin, function()
		RA2.Ping(98, HSLColor.Red)
		RA2.Message("MISSION:Sov11a")
	end, function() return KremlinDestroyed end)

	Trigger.AfterDelay(DateTime.Seconds(Schedule.ICMovie), function() RA2.RadarMovie("s11_p03e.bik") end)
end

-- [Yuri Defeated], [MISSION VICTORY]. ([Cheer] makes the infantry cheer: an animation Lua can't trigger.)
SetupKremlin = function()
	Trigger.OnKilled(Kremlin, function()
		KremlinDestroyed = true
		Trigger.AfterDelay(DateTime.Seconds(10), function()
			USSR.MarkCompletedObjective(KremlinObjective)
		end)
	end)
end

-- [Reinforcements Arrive], [Ping2], [Disable Ping2]
SetupReinforcements = function()
	Trigger.AfterDelay(DateTime.Seconds(Schedule.Reinforcements), function()
		RA2.Ping(6, HSLColor.Green)
		RA2.Speech("EVA_ReinforcementsHaveArrived")
		ReinforcementTeam = Reinforcements.Reinforce(USSR, { "v3", "v3", "apoc", "dron", "dron", "dron", "dron" },
			{ RA2.WP(5), RA2.WP(6) }, 10)
		local selected = false
		RA2.OnSelected(function(a)
			return Utils.Any(ReinforcementTeam, function(r) return r == a end)
		end, function() selected = true end)
		RA2.Every(Schedule.ReinforcementPing, function()
			RA2.Ping(6, HSLColor.Green)
			RA2.Speech("EVA_ReinforcementsHaveArrived")
		end, function() return selected or #RA2.Alive(ReinforcementTeam) == 0 end)
	end)
end

-- [Start Nuke Attacks 1-5], [Create Kirovs Easy/Medium/Hard a], [Kirov Timer], [Nuke Destroyed]
SetupNukeAttacks = function()
	KirovWavesSent = 0
	local hasSilo = function() return #USSR.GetActorsByType("namisl") > 0 end
	local generation = 0

	local watch
	watch = function()
		if KremlinDestroyed then return end
		if not hasSilo() then
			Trigger.AfterDelay(DateTime.Seconds(2), watch)
			return
		end

		generation = generation + 1
		local gen = generation
		local current = function() return gen == generation and not KremlinDestroyed end
		-- [Start Nuke Attacks 2-4]: taunt at +3 s, siren at +7 s, Sofia's warning at +9 s (which arms the Kirov
		-- Timer), [Create Kirovs ... a] 5 s later, the flak hint at +20 s [Start Nuke Attacks 5]. [Nuke Destroyed]
		-- only stops the Kirov Timer, so the rest of this sequence runs even if the silo falls meanwhile.
		Trigger.AfterDelay(DateTime.Seconds(3), function() if not KremlinDestroyed then RA2.Speech("Mis_S11_YuriTaunt4") end end)
		Trigger.AfterDelay(DateTime.Seconds(7), function() if not KremlinDestroyed then RA2.Sound("NukeSiren") end end)
		Trigger.AfterDelay(DateTime.Seconds(9), function()
			if not current() then return end
			RA2.Speech("Mis_S11_SofiaKirovWarning")
			KirovTimer(current)
		end)
		Trigger.AfterDelay(DateTime.Seconds(14), function()
			if not KremlinDestroyed then SendKirovs() end
		end)
		Trigger.AfterDelay(DateTime.Seconds(20), function()
			if KremlinDestroyed then return end
			RA2.Speech("Mis_S11_SofiaBuildFlakCannons")
			RA2.Message("MISSION:Sov11d")
		end)

		-- [Nuke Destroyed]: without a silo the armadas stop; building another starts them again.
		local gone
		gone = function()
			if not current() then return end
			if hasSilo() then
				Trigger.AfterDelay(DateTime.Seconds(2), gone)
				return
			end
			generation = generation + 1
			watch()
		end
		Trigger.AfterDelay(DateTime.Seconds(2), gone)
	end
	watch()
end

KirovTimer = function(current)
	Trigger.AfterDelay(DateTime.Seconds(Schedule.KirovTimer), function()
		if not current() then return end
		RA2.Speech("EVA_EnemyAirArmadaDetected")
		RA2.Message("MISSION:Sov11b")
		Trigger.AfterDelay(DateTime.Seconds(5), function()
			if not current() then return end
			SendKirovs()
			KirovTimer(current)
		end)
	end)
end

-- BG3 - Kirovs 1 ("Kirov": the player's Nuclear Missile Silo, then buildings, then anything) and
-- BG3 - Kirovs2 (Left) (the same by way of waypoint 20).
SendKirovs = function()
	KirovWavesSent = KirovWavesSent + 1
	Kirovs = Kirovs or { }
	Utils.Do(KirovWaves[Difficulty], function(w)
		local kirov = Reinforcements.Reinforce(YuriHouse, { "zep" }, { RA2.WP(w[1]) })[1]
		Kirovs[#Kirovs + 1] = kirov
		TeamAttack({ kirov }, { Quarry.Type("namisl"), Quarry.Building, Quarry.Any }, w[2] and { 20 } or nil)
	end)
	Utils.Do(KirovPings[Difficulty], function(n) RA2.Ping(n, HSLColor.Red) end)
end

-- [Yuri Audio 1/1b/2/2b/3/3b], [Psychic Sensor Movie], [Yuri Taunt Movie]
SetupTaunts = function()
	RA2.OnOwned({ "naweap" }, function()
		Trigger.AfterDelay(DateTime.Seconds(3), function() RA2.Speech("Mis_S11_YuriTaunt1") end)
	end)

	local taunted = { }
	Trigger.OnAnyProduction(function(producer, produced)
		if produced.Owner ~= USSR then return end
		local line = ({ zep = "Mis_S11_YuriTaunt2", dron = "Mis_S11_YuriTaunt5" })[produced.Type]
		if line and not taunted[produced.Type] then
			taunted[produced.Type] = true
			Trigger.AfterDelay(DateTime.Seconds(3), function() RA2.Speech(line) end)
		end
	end)

	-- (Set Tab / Flash Cameo point at the Psychic Sensor; the sidebar can't be driven from Lua.)
	RA2.OnOwned({ "natech" }, function() RA2.RadarMovie("s11_p04e.bik") end)

	OnAttackedBy(YuriHouse, function()
		YuriAttacked = true
		RA2.RadarMovie("s11_p01e.bik")
	end)
end

-- "Attacked by (house)": fn() once, the first time any of the player's actors is damaged by `house`.
OnAttackedBy = function(house, fn)
	local hooked, done = { }, false
	local hook
	hook = function()
		if done then return end
		Utils.Do(USSR.GetActors(), function(a)
			if a.IsDead or not a.HasProperty("Health") then return end
			local key = tostring(a)
			if hooked[key] then return end
			hooked[key] = true
			Trigger.OnDamaged(a, function(self, attacker)
				if done or not attacker or attacker.Owner ~= house then return end
				done = true
				fn()
			end)
		end)
		Trigger.AfterDelay(DateTime.Seconds(2), hook)
	end
	hook()
end

-- The computer houses. Each one builds its [AITriggerTypes] teams at its own factories: base defence teams
-- first (kept alive), then weighted attack teams. Conditions are the original's (the house owns a Barracks,
-- War Factory or Iron Curtain).
SetupEnemies = function()
	local all = { easy = true, normal = true, hard = true }
	local normalHard = { normal = true, hard = true }
	local hardOnly = { hard = true }
	local Q = Quarry
	local owns = function(p, t) return function() return #p.GetActorsByType(t) > 0 end end

	-- Starting units keep guarding; the harvesters go back to work.
	Utils.Do({ Occupied1, Occupied2, YuriHouse }, function(p)
		Utils.Do(p.GetActorsByType("harv"), function(h) h.FindResources() end)
	end)

	-- BadGuy1 ("BG1 - Tanks1" uses the player's Reinforcements team type and never fields an enemy team).
	-- Team types listed twice in a trigger (Team 1 and Team 2) are built as one double-size team.
	Occupied1Teams = {
		{ Name = "BG1 - Drones3", Units = { "dron", "dron", "dron" }, Weight = 50, Diff = hardOnly,
			Cond = owns(Occupied1, "naweap"), Targets = { Q.Vehicle, Q.Any } },
		{ Name = "BG1 - V32", Units = { "v3", "v3", "htnk" }, Weight = 50, Diff = hardOnly, IronCurtain = true,
			Cond = owns(Occupied1, "naweap"), Targets = { Q.Building, Q.Any } },
		{ Name = "BG1 - FlakTrack3", Units = { "htk", "htk", "htk" }, Weight = 40, Diff = all, IronCurtain = true,
			Cond = owns(Occupied1, "naweap"), Targets = { Q.Infantry, Q.Any } },
		{ Name = "BG1 - MixedInfantry6", Units = { "shk", "shk", "dog", "dog", "dog", "dog", "shk", "shk", "dog", "dog", "dog", "dog" },
			Weight = 70, Diff = all, Cond = owns(Occupied1, "nahand"), Targets = { Q.Infantry, Q.Any } },
		{ Name = "BG1 - MixedInfantry4", Units = { "shk", "shk", "shk", "yuri", "htnk", "htnk", "htnk" }, Weight = 50,
			Diff = all, Cond = owns(Occupied1, "nahand"), Targets = { Q.Vehicle, Q.Any } },
		{ Name = "BG1 - Conscripts8", Units = { "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2" },
			Weight = 60, Diff = all, Cond = owns(Occupied1, "nahand"), Targets = { Q.Infantry, Q.Any } }
	}
	Occupied1Defense = {
		{ Name = "BG1 - Tanks1D", Units = { "htnk", "htnk", "htnk" }, Diff = all, Cond = owns(Occupied1, "naweap") },
		{ Name = "BG1 - Conscripts1D", Units = { "e2", "e2", "e2", "e2" }, Diff = all, Cond = owns(Occupied1, "nahand") },
		{ Name = "BG1 - Drones1D", Units = { "dron", "dron", "dron", "dron" }, Diff = normalHard, Cond = owns(Occupied1, "naweap") }
	}

	-- BadGuy2: "Backdoor" teams come round by waypoints 2, 3 and 4; its tank teams are Iron Curtained.
	local backdoor = { 2, 3, 4 }
	Occupied2Teams = {
		{ Name = "BG2 - Yuri1", Units = { "yuri", "yuri", "e2", "e2", "e2", "e2" }, Weight = 70, Diff = hardOnly,
			Cond = owns(Occupied2, "nahand"), Targets = { Q.Any } },
		{ Name = "BG2 - Yuris3", Units = { "yuri", "yuri", "yuri" }, Weight = 60, Diff = normalHard,
			Cond = owns(Occupied2, "nahand"), Targets = { Q.Any } },
		{ Name = "BG2 - Tanks3", Units = { "apoc", "htnk", "htnk" }, Weight = 50, Diff = normalHard, IronCurtain = true,
			Cond = owns(Occupied2, "naweap"), Targets = { Q.Building, Q.Any } },
		{ Name = "BG2 - Conscripts14", Units = { "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2" },
			Weight = 40, Diff = all, Cond = owns(Occupied2, "naweap"), Targets = { Q.Infantry, Q.Any } },
		{ Name = "BG2 - 3Tanks", Units = { "v3", "htnk", "htnk", "htnk" }, Weight = 70, Diff = normalHard, IronCurtain = true,
			Via = backdoor, Cond = owns(Occupied2, "naweap"), Targets = { Q.Any } },
		{ Name = "BG2 - Drones 3", Units = { "dron", "dron", "dron" }, Weight = 70, Diff = normalHard, IronCurtain = true,
			Via = backdoor, Cond = owns(Occupied2, "naweap"), Targets = { Q.Any } },
		{ Name = "BG2 - Conscripts20", Units = { "shk", "shk", "dog", "dog", "dog", "dog" }, Weight = 70, Diff = all,
			Via = backdoor, Cond = owns(Occupied2, "nahand"), Targets = { Q.Any } },
		{ Name = "Iron Curtain 1e", Units = { "htnk", "htnk", "htnk" }, Weight = 60, Diff = { easy = true }, IronCurtain = true,
			Cond = owns(Occupied2, "nairon"), Targets = { Q.Building, Q.Any } },
		{ Name = "Iron Curtain 1m", Units = { "apoc", "htnk", "htnk" }, Weight = 60, Diff = { normal = true }, IronCurtain = true,
			Cond = owns(Occupied2, "nairon"), Targets = { Q.Building, Q.Any } },
		{ Name = "Iron Curtain 1h", Units = { "apoc", "apoc", "apoc" }, Weight = 60, Diff = hardOnly, IronCurtain = true,
			Cond = owns(Occupied2, "nairon"), Targets = { Q.Building, Q.Any } }
	}
	Occupied2Defense = {
		{ Name = "BG2 - ShockTroopers5D", Units = { "shk", "shk", "shk", "shk", "shk" }, Diff = all, Cond = owns(Occupied2, "nahand") },
		{ Name = "BG2 - Yuris4D", Units = { "yuri", "yuri", "yuri", "yuri" }, Diff = all, Cond = owns(Occupied2, "nahand") },
		{ Name = "BG2 - Tank1D", Units = { "htnk", "htnk", "htnk" }, Diff = all, Cond = owns(Occupied2, "naweap") }
	}

	-- BadGuy3: Yuri's own guard and lone Yuris (Hard: BG3 - Yuri 1, two at a time; Normal: BG3 - Yuri 1b).
	YuriTeams = {
		{ Name = "BG3 - Yuri 1", Units = { "yuri", "yuri" }, Weight = 60, Diff = hardOnly,
			Cond = owns(YuriHouse, "nahand"), Targets = { Q.Any } },
		{ Name = "BG3 - Yuri 1b", Units = { "yuri" }, Weight = 60, Diff = { normal = true },
			Cond = owns(YuriHouse, "nahand"), Targets = { Q.Any } }
	}
	YuriDefense = {
		{ Name = "BG3 - Yuri 1d", Units = { "yuri", "yuri", "yuri", "yuri", "yuri", "yuri", "yuri", "yuri", "yuri", "yuri" },
			Diff = all, Cond = owns(YuriHouse, "nahand") }
	}

	-- [Enable Production: BadGuy1], [Bad Guy 3] at once, [Enable Production: Bad2] at 4:40.
	StartAI(Occupied1, Occupied1Teams, Occupied1Defense, RA2.WP(2))
	StartAI(YuriHouse, YuriTeams, YuriDefense, RA2.WP(98))
	Trigger.AfterDelay(DateTime.Seconds(Schedule.Bad2Production), function()
		local yard = Occupied2.GetActorsByType("nacnst")[1]
		StartAI(Occupied2, Occupied2Teams, Occupied2Defense, yard and yard.Location or RA2.WP(26))
	end)

	-- Balance (RV): the Cloning Vats stop copying Yuris once Yuri's house has YuriCap of them.
	YuriClones, YuriClonesCapped = 0, 0
	Trigger.OnAnyProduction(function(producer, produced)
		if produced.Owner ~= YuriHouse or produced.Type ~= "yuri" or producer.Type ~= "naclon" then return end
		if #YuriHouse.GetActorsByType("yuri") > YuriCap[Difficulty] then
			YuriClonesCapped = YuriClonesCapped + 1
			produced.Destroy()
			return
		end
		YuriClones = YuriClones + 1
	end)
end

InfantryTypes = { e2 = true, shk = true, yuri = true, dog = true, engineer = true, ivan = true, flakt = true }

-- Target classes of the original team scripts ("Attack" quarry types) among the player's actors.
Quarry = {
	Any = function(a) return true end,
	Building = function(a) return a.HasProperty("StartBuildingRepairs") end,
	Infantry = function(a) return InfantryTypes[a.Type] == true end,
	Vehicle = function(a) return a.HasProperty("Move") and not InfantryTypes[a.Type] end,
	Type = function(t) return function(a) return a.Type == t end end
}

PlayerTargets = function(filter)
	return Utils.Where(USSR.GetActors(), function(a)
		return not a.IsDead and a.IsInWorld and a.HasProperty("Health") and a.Type ~= "pdplane.reinforcements"
			and not string.find(a.Type, "husk", 1, true) and filter(a)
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
		if #alive == 0 or KremlinDestroyed then return end
		local target
		for _, q in ipairs(quarries) do
			target = Nearest(PlayerTargets(q), alive[1].Location)
			if target then break end
		end
		if not target then
			Utils.Do(alive, function(u) if u.IsIdle then IdleHunt(u) end end)
			Trigger.AfterDelay(DateTime.Seconds(8), step)
			return
		end
		Utils.Do(alive, function(u)
			if not u.IsIdle then return end
			local key = tostring(u)
			local dx, dy = u.Location.X - target.Location.X, u.Location.Y - target.Location.Y
			if math.abs(dx) + math.abs(dy) <= 7 and u.HasProperty("Attack") then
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

TeamGuard = function(units, cell)
	Utils.Do(RA2.Alive(units), function(u) u.AttackMove(cell, 4) end)
end

-- "Iron Curtain Me": the house's Iron Curtain protects the team when it is charged.
NextIronCurtain = { }
IronCurtainTeam = function(owner, units)
	local key = owner.InternalName
	NextIronCurtain[key] = NextIronCurtain[key] or DateTime.Seconds(IronCurtainRecharge)
	local curtains = Utils.Where(owner.GetActorsByType("nairon"), function(a) return not a.IsDead end)
	if #curtains == 0 or DateTime.GameTime < NextIronCurtain[key] then return false end
	NextIronCurtain[key] = DateTime.GameTime + DateTime.Seconds(IronCurtainRecharge)
	Utils.Do(RA2.Alive(units), function(u) pcall(function() u.GrantCondition("invulnerability", 500) end) end)
	Media.PlaySound("siroon.wav")
	IronCurtainsUsed = (IronCurtainsUsed or 0) + 1
	return true
end

-- The houses pay for their teams like RA2's AI does: BadGuy3 starts with 20000 credits (and two War Miners),
-- which is what caps Yuri's guard; every Yuri it trains is copied by each of its eight Cloning Vats.
TeamCost = function(units)
	local cost = 0
	Utils.Do(units, function(t) cost = cost + Actor.Cost(t) end)
	return cost
end

Spend = function(owner, cost)
	if owner.Cash + owner.Resources < cost then return false end
	local fromCash = math.min(owner.Cash, cost)
	owner.Cash = owner.Cash - fromCash
	owner.Resources = owner.Resources - (cost - fromCash)
	return true
end

VehicleTypes = { htnk = true, htk = true, apoc = true, v3 = true, dron = true }
FactoryFor = function(t) return VehicleTypes[t] and "naweap" or "nahand" end

StartAI = function(owner, teams, defense, home)
	AITeamsBuilt = AITeamsBuilt or 0
	DefenseTeamsBuilt = DefenseTeamsBuilt or 0
	local attackTeams, guards = { }, { }
	local busy = false
	local lastAttack = -100000
	local tick
	tick = function()
		if KremlinDestroyed then return end
		Trigger.AfterDelay(DateTime.Seconds(3), tick)
		if busy then return end

		-- Base defence teams are kept up first.
		for i, d in ipairs(defense) do
			if d.Diff[Difficulty] and #RA2.Alive(guards[i] or { }) == 0 and d.Cond() and Spend(owner, TeamCost(d.Units)) then
				busy = true
				RA2.BuildTeam(owner, d.Units, FactoryFor, function(units)
					busy = false
					guards[i] = units
					DefenseTeamsBuilt = DefenseTeamsBuilt + 1
					Utils.Do(units, function(u) u.Stance = "AttackAnything" end)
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
		if not Spend(owner, TeamCost(team.Units)) then return end

		busy = true
		lastAttack = DateTime.GameTime
		RA2.BuildTeam(owner, team.Units, FactoryFor, function(units)
			busy = false
			if #units == 0 then return end
			attackTeams[#attackTeams + 1] = units
			AITeamsBuilt = AITeamsBuilt + 1
			Utils.Do(units, function(u) u.Stance = "AttackAnything" end)
			if team.IronCurtain then IronCurtainTeam(owner, units) end
			TeamAttack(units, team.Targets, team.Via)
		end)
	end
	tick()
end

-- [Create Crates], [Secret], [Secret 2]; oil derricks and barrels blowing up take nearby walls with them
-- ([OilExplosionWH] WallAbsoluteDestroyer=yes, CellSpread=2).
SetupExtras = function()
	local crates = { { "crate", 11 }, { "crate.firepower", 12 }, { "crate.heal", 13 }, { "crate", 14 }, { "crate.heal", 15 } }
	Utils.Do(crates, function(c) Actor.Create(c[1], true, { Owner = Neutral, Location = RA2.WP(c[2]) }) end)

	RA2.OnCellTag("Secret", function()
		RA2.Message("MISSION:Sov11k")
		RA2.Sound("HealCrate")
		Trigger.AfterDelay(DateTime.Seconds(2), function() RA2.Message("MISSION:Sov11f") end)
	end)

	local wallTypes = { cakrmw = true, nawall = true, cafncp = true, gawall = true }
	Utils.Do(Utils.Where(Map.ActorsInWorld, function(a) return a.Type == "caoild" or a.Type == "camisc01" end), function(oil)
		local cell = oil.Location
		Trigger.OnKilled(oil, function()
			Utils.Do(RA2.ActorsNear(cell, 3, function(w) return wallTypes[w.Type] == true end), function(w) w.Kill() end)
		end)
	end)
end

-- [Start Ambient Sounds 1-3] (one of them names no waypoint and plays nowhere).
SetupAmbience = function()
	local sounds = {
		{ "_Amb_WindCold", 6 }, { "_Amb_BirdsNightOwl", 16 }, { "_Amb_WindPlains", 4 }, { "_Amb_CricketBed", 17 },
		{ "_Amb_WindCold", 18 }, { "_Amb_WindCold", 3 }, { "_Amb_WindPlains", 19 }, { "_Amb_CricketChirps", 20 },
		{ "_Amb_BirdsNightOwl", 38 },
		{ "_Amb_UrbanMurmur1", 21 }, { "_Amb_UrbanMurmur2", 22 }, { "_Amb_UrbanMurmur1", 23 }, { "_Amb_BirdsNightOwl", 15 },
		{ "_Amb_WindCold", 24 }, { "_Amb_WindPlains", 25 }, { "_Amb_WindCold", 26 }, { "_Amb_WindCold", 27 },
		{ "_Amb_WindPlains", 28 }, { "_Amb_CricketBed", 39 },
		{ "_Amb_WavesLake", 29 }, { "_Amb_WavesLake", 30 }, { "_Amb_WavesLake", 31 }, { "_Amb_WavesLake", 32 },
		{ "_Amb_WavesLake", 33 }, { "_Amb_WavesLake", 34 }, { "_Amb_WavesLake", 35 }, { "_Amb_WavesLake", 36 },
		{ "_Amb_WavesLake", 37 }, { "_Amb_WindCold", 11 }
	}
	Utils.Do(sounds, function(s) RA2.Ambient(s[1], s[2]) end)
end

-- [Lose Condition 1], [MISSION FAIL]
SetupFailure = function()
	local check
	check = function()
		if KremlinDestroyed then return end
		local alive = Utils.Where(USSR.GetActors(), function(a)
			return a.HasProperty("Health") and not a.IsDead and a.Type ~= "pdplane.reinforcements"
				and not string.find(a.Type, "husk", 1, true)
		end)
		if #alive == 0 then
			PlayerWiped = true
			Trigger.AfterDelay(DateTime.Seconds(4), function() USSR.MarkFailedObjective(KremlinObjective) end)
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), check)
	end
	Trigger.AfterDelay(DateTime.Seconds(5), check)
end
