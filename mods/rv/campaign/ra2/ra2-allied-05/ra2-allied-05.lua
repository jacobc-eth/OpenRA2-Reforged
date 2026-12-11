--[[
   Copyright (c) The OpenRA Developers and Contributors
   This file is part of OpenRA, which is free software. It is made
   available to you under the terms of the GNU General Public License
   as published by the Free Software Foundation, either version 3 of
   the License, or (at your option) any later version. For more
   information, see COPYING.
]]

-- Red Alert 2, Allied mission 5: "Operation: Dark Night" (Poland).
-- A Lua re-implementation of the original map triggers (ALL05S.MAP). Map, briefing, text and speech are
-- converted from the player's own game files at startup; see ra2-campaign.lua and campaign/ra2/missions.yaml.
--
-- Flow (original trigger names in brackets):
--  1. "Somewhere in Poland...": Tanya waits by a signal flare; a helicopter drops three Spies [Mission Start
--     1-4, Change Tanya House 1/2, Starting Forces, Helicopter Lands, Change Spies House, Play Spies Movie].
--     On Easy three veteran GIs join [Create Seals]. Hints explain disguises [Hint: Spies, Hint: Spies 2].
--  2. Objective 1 (announced as a secondary objective): infiltrate the Soviet Battle Lab with a Spy [Objective 1
--     Given, Objective 1, BattleLab Entered, BattleLab Entered 2, Objective 1 Complete]. Destroying the lab fails
--     the mission [BattleLab Destroyed, Mission Failed]; so does losing Tanya [Enable Tanya Dies, Tanya Dies 1/2].
--     Whenever every Spy is lost the helicopter brings three more [Spies Dead 1-4 (a-d), Enable Spies Dead].
--  3. Soviet patrols walk the base and an AI hunts for the Spies [Red Patrol 1-7, Start Red Patrols,
--     AITriggerTypes]; Tesla Coils are announced as they are spotted [Tesla Coil Spotted 1-13]; nearing the
--     Tesla Reactors brings the Spy sabotage hint [Hint: Power Plant 1/2, Enable Hint:Power*, Anim: Power
--     Plants]. Losing all reactors cuts each base's hidden power [No Power Plants 1-3]. Rescued Allied soldiers,
--     prisoners and cows join the player [Rebels 1b/2b, Prisoners 1/1b/1c, Cow 1/1b/1c]; three crates lie around
--     [Create Crate].
--  4. With the silo coordinates, Objective 2: destroy (or capture) both nuclear missile silos [Objective 2
--     Given, Objective 2/2b/2c, Resize Player View, Enable Yellow/Orange Patrols, Yellow Patrol 1-6, Orange
--     Patrol 2-9, Nuke 1/2 Entered/Destroyed, Victory 0/0b/0c/0d]. Both down wins [Victory 1/1b/1c/1d,
--     Victory 2]. The converter makes the whole "Resize Player View" area playable from the start, so the silos
--     can be reached before the lab; as in [Victory 1/1b/1c/1d], both silos down wins either way.
--
-- Not ported: [Unally], [Unally 2] (the converted player relations already make Tanya and the Yellow base
-- enemies), [Change Hospital Owner] (nothing enables it), [Hint: Seals] (its tag is attached to nothing),
-- [Cheer], "Lock/Unlock input"; the AI trigger "Hunt for Spies 2" ([AITriggerTypesEnable] = no) and the unused
-- TeamTypes (Reinforcement Spies 1, Helicopter, 3 Rebels, Border Guard 1, Rebels 2, Engineers (3), Yellow Patrol 7,
-- Orange Patrol 1, Truck, Shock Trooper 1/2). Approximated: the patrols loop their routes without the scripts'
-- waits; [Helicopter Lands] fires when the first Spy leaves the helicopter; the heal-base crate heals units.

-- The Spy hunters ([AITriggerTypes] "Hunt for Spies"; "Hunt for Spies 2" is disabled in the map): seconds
-- between teams and the teams kept out. The map doesn't set TeamDelays, so rules.ini's 2000,2500,3500 frames
-- apply, indexed with Hard first as in the other missions (Hard 133 s, Normal 167 s, Easy 233 s); the team
-- ("Red Patrol 6") has Max=3 and the AI trigger is on for every difficulty.
HunterInterval = { easy = 233, normal = 167, hard = 133 }
MaxHunterTeams = { easy = 3, normal = 3, hard = 3 }

-- Original labels used by this mission (the importer exports exactly the quoted names it finds):
-- "MISSION:All05a" "MISSION:All05b" "MISSION:All05c" "MISSION:All05d" "MISSION:All05e" "MISSION:All05f"
-- "MISSION:All05g" "MISSION:All05j" "MISSION:All05k" "MISSION:All05l" "MISSION:All05m" "MISSION:All05n"
-- "MISSION:All05o" "MISSION:All05p" "MISSION:All05q" "MISSION:All05r" "MISSION:All05s" "MISSION:All01J"
-- "Mis_A5_EvaMapEnlarging" "EVA_SecondaryObjectiveAchieved" "Mis_A5_EvaBattleLabDestroyed" "Mis_A1_EvaTanyaDeath"
-- "EVA_CriticalUnitLost" "Mis_A5_EvaSpyHint" "Mis_A5_TanyaNeedSpies1" "Mis_A5_TanyaNeedSpies2"
-- "Mis_A5_TanyaNeedSpies3" "Mis_A5_AllSoldier1" "Mis_A5_AllSoldier2" "Mis_A5_AllSoldier3"
-- "Mis_A5_EvaMissileDestroyed" "Mis_A5_EvaMissileCaptured" "WarningAlarm" "Flare" "TanyaCreated" "CowFear"
-- "_Amb_WindCold" "_Amb_CricketBed" "_Amb_BirdsTemperate2" "_Amb_WindPlains" "_Amb_CricketChirps"
-- "_Amb_BirdsNightOwl" "_Amb_BirdsMorning"

-- [Tesla Coil Spotted 1-13]: tagged coils and the waypoint revealed for each.
TeslaSpotted = { { 1, 18 }, { 2, 19 }, { 3, 61 }, { 4, 62 }, { 5, 63 }, { 6, 64 }, { 7, 65 }, { 8, 66 }, { 9, 67 },
	{ 10, 68 }, { 11, 69 }, { 12, 70 }, { 13, 71 } }

-- Patrol teams: origin waypoint, members, patrol route.
RedPatrols = {
	{ 2, { "e2", "dog", "dog" }, { 3, 4, 5, 6, 8, 6, 5, 4, 3, 2, 1 } },
	{ 14, { "e2" }, { 15, 14 } },
	{ 30, { "dog", "dog", "shk" }, { 31, 32, 33, 34, 35, 34, 33, 32, 31, 30 } },
	{ 26, { "dog", "dog", "shk" }, { 27, 28, 29, 26 } },
	{ 23, { "e2", "dog" }, { 24, 23 } },
	{ 38, { "dog", "dog", "shk" }, { 39, 38 } },
	{ 23, { "e2", "dog" }, { 24, 23 } }
}
YellowPatrols = {
	{ 45, { "e2", "dog", "dog" }, { 46, 47, 48, 45 } },
	{ 56, { "e2", "dog" }, { 55, 56 } },
	{ 49, { "e2", "dog" }, { 50, 49 } },
	{ 52, { "e2", "dog" }, { 51, 52 } },
	{ 53, { "e2", "dog" }, { 54, 53 } },
	{ 60, { "dog", "e2", "e2", "e2" }, { 57, 58, 59, 60 } }
}
OrangePatrols = {
	{ 75, { "e2", "dog" }, { 76, 73, 74, 75 } },
	{ 77, { "dog", "e2", "e2", "e2" }, { 78, 77 } },
	{ 79, { "e2", "dog" }, { 80, 79 } },
	{ 81, { "e2", "dog" }, { 82, 81 } },
	{ 83, { "e2", "dog" }, { 84, 83 } },
	{ 85, { "e2", "dog", "dog" }, { 86, 87, 88, 85 } },
	{ 89, { "dog", "e2", "e2", "e2" }, { 90, 91, 92, 89 } },
	{ 93, { "e2", "dog" }, { 94, 95, 96, 93 } }
}

WorldLoaded = function()
	Allies = Player.GetPlayer("Player")
	Helpers = Player.GetPlayer("Reinforcements")
	RedTeam = Player.GetPlayer("RedTeam")
	YellowTeam = Player.GetPlayer("YellowTeam")
	OrangeTeam = Player.GetPlayer("OrangeTeam")
	SpyHunters = Player.GetPlayer("Engineers")
	Civilians = Player.GetPlayer("Civilians")
	Neutral = Player.GetPlayer("Neutral")
	Nobody = Player.GetPlayer("Mr. Neutral") or Neutral

	RA2.InitPlayer(Allies)
	Difficulty = Difficulty or "normal"
	-- rules.ini [General] CampaignMoneyDeltaEasy/Hard (the map doesn't override them).
	Allies.Cash = math.max(0, Allies.Cash + ({ easy = 50, normal = 0, hard = -50 })[Difficulty])

	Tanya = Utils.Where(Helpers.GetActorsByType("tany"), function(a) return not a.IsDead end)[1]
	Lab = RA2.Tagged("BattleLab Entered")[1]
	Silos = { RA2.Tagged("Nuke 1 Entered")[1], RA2.Tagged("Nuke 2 Destroyed")[1] }

	SetupIntro()
	SetupSpies()
	SetupLab()
	SetupSilos()
	SetupSoviets()
	SetupHints()
	SetupRescues()
	SetupAmbience()
end

Over = function() return Won or Lost end

GetObjective1 = function()
	if not Objective1 then
		-- The original announces "Objective 1" and completes it as a secondary objective.
		Objective1 = Allies.AddSecondaryObjective(RA2.Text("MISSION:All05a"))
	end
	return Objective1
end

GetObjective2 = function()
	if not Objective2 then
		Objective2 = Allies.AddPrimaryObjective(RA2.Text("MISSION:All05b"))
	end
	return Objective2
end

Fail = function()
	if Over() then return end
	Lost = true
	Allies.MarkFailedObjective(GetObjective2())
end

-- Intro --------------------------------------------------------------------------------------------------

-- [Mission Start 1-4], [Change Tanya House], [Change Tanya House 2], [Enable Tanya Dies], [Create Seals],
-- [Create Crate]
SetupIntro = function()
	Camera.Position = RA2.WPos(98)
	RA2.FocusCamera(RA2.WPos(98))
	Utils.Do({ 98, 97, 100 }, function(n) RA2.Reveal(n) end)
	RA2.Message("MISSION:All05r")
	RA2.Speech("EVA_EstablishBattlefieldControl")

	Trigger.AfterDelay(DateTime.Seconds(4), function()
		Camera.Position = RA2.WPos(99)
		RA2.Sound("TanyaCreated")
	end)

	Trigger.AfterDelay(DateTime.Seconds(6), function()
		-- The signal flare by Tanya.
		Flare = Actor.Create("all05.flare", true, { Owner = Neutral, Location = RA2.WP(12) })
		RA2.Reveal(12)
		RA2.Sound("Flare")
		RA2.Message("MISSION:All05s")
		Trigger.AfterDelay(DateTime.Seconds(30), function() if not Flare.IsDead then Flare.Destroy() end end)

		if Tanya and not Tanya.IsDead then Tanya.Owner = Allies end
		TanyaHandedOver = true
		Trigger.AfterDelay(DateTime.Seconds(17), function()
			if not Tanya or Tanya.IsDead then return end
			Trigger.OnKilled(Tanya, TanyaDies)
		end)

		if Difficulty == "easy" then
			Seals = Reinforcements.Reinforce(Allies, { "e1", "e1", "e1" }, { RA2.WP(7) }, 2)
			Utils.Do(Seals, function(s)
				-- VeteranLevel=2: elite.
				pcall(function() s.GiveLevels(2, true) end)
				s.Scatter()
			end)
		end
	end)

	Trigger.AfterDelay(DateTime.Seconds(1), function()
		Actor.Create("crate.speed", true, { Owner = Neutral, Location = RA2.WP(41) })
		Actor.Create("crate.armor", true, { Owner = Neutral, Location = RA2.WP(42) })
		Actor.Create("crate.heal", true, { Owner = Neutral, Location = RA2.WP(43) })
	end)
end

-- [Tanya Dies], [Tanya Dies 2], [Mission Failed]
TanyaDies = function()
	if Over() then return end
	TanyaLost = true
	RA2.Message("MISSION:All05k", HSLColor.Red)
	RA2.Speech("Mis_A1_EvaTanyaDeath")
	Trigger.AfterDelay(DateTime.Seconds(6), function()
		RA2.Speech("EVA_CriticalUnitLost")
		Trigger.AfterDelay(DateTime.Seconds(4), Fail)
	end)
end

-- Spies --------------------------------------------------------------------------------------------------

-- [Starting Forces], [Helicopter Lands], [Change Spies House], [Mission Start 4], [Play Spies Movie],
-- [Objective 1 Given], [Enable Spies Dead], [Spies Dead 1-4 (a-d)]
SetupSpies = function()
	SpyDrops = 0
	Trigger.AfterDelay(DateTime.Seconds(7), function() SendSpies(nil) end)
end

-- "Reinforcements 1": the helicopter flies in from waypoint N, lands at the flare (wp12), lets three Spies out
-- and flies off. The Spies become the player's once they are out.
SendSpies = function(line)
	if Over() then return end
	SpyDrops = SpyDrops + 1
	if line then RA2.Speech(line) end
	local entry = Map.ClosestEdgeCell(RA2.WP(13))
	local result = Reinforcements.ReinforceWithTransport(Helpers, "shad", { "spy", "spy", "spy" },
		{ entry, RA2.WP(12) }, { RA2.WP(13), entry })
	local heli = result[1]
	if heli.HasProperty("Stance") then heli.Stance = "HoldFire" end
	local spies = result[2]
	local landed = false
	Utils.Do(spies, function(s)
		Trigger.OnAddedToWorld(s, function()
			if not landed then
				landed = true
				SpiesLanded()
			end
			-- [Change Spies House]
			Trigger.AfterDelay(DateTime.Seconds(3), function()
				if not s.IsDead then s.Owner = Allies end
			end)
		end)
	end)
	if line then
		Trigger.AfterDelay(DateTime.Seconds(8), function()
			RA2.Message("MISSION:All05f")
			RA2.Speech("EVA_ReinforcementsHaveArrived")
			RA2.Ping(12, HSLColor.Green)
		end)
	end
end

SpiesLanded = function()
	if not FirstLanding then
		FirstLanding = true
		-- [Mission Start 4], [Play Spies Movie]
		Trigger.AfterDelay(DateTime.Seconds(5), function()
			RA2.Message("MISSION:All05q")
			RA2.Speech("EVA_BattlefieldControlOnline")
		end)
		Trigger.AfterDelay(DateTime.Seconds(6), function() RA2.RadarMovie("a05_p03e.bik") end)
	end
	-- [Enable Spies Dead] / [Spies Dead Nd]: the next "all Spies lost" check is armed a little later.
	Trigger.AfterDelay(DateTime.Seconds(FirstLanding and SpyDrops == 1 and 8 or 33), function()
		SpyWatchArmed = true
	end)
end

SpyLines = { "Mis_A5_TanyaNeedSpies1", "Mis_A5_TanyaNeedSpies2", "Mis_A5_TanyaNeedSpies3", "Mis_A5_TanyaNeedSpies1" }

WatchSpies = function()
	if Over() then return end
	Trigger.AfterDelay(DateTime.Seconds(1), WatchSpies)
	if not SpyWatchArmed then return end
	local spies = Utils.Where(Allies.GetActorsByType("spy"), function(s) return not s.IsDead end)
	if #spies > 0 then return end
	SpyWatchArmed = false
	SpiesLost = (SpiesLost or 0) + 1
	SendSpies(SpyLines[((SpiesLost - 1) % 4) + 1])
end

-- Objectives ---------------------------------------------------------------------------------------------

-- [Objective 1 Given], [Objective 1], [BattleLab Entered], [BattleLab Entered 2], [Objective 1 Complete (b)],
-- [BattleLab Destroyed], [Hint: Spies], [Hint: Spies 2]
SetupLab = function()
	WatchSpies()

	Trigger.AfterDelay(DateTime.Seconds(73), function()
		if LabInfiltrated or Over() then return end
		GetObjective1()
		RA2.Message("MISSION:All05a")
		RA2.Speech("EVA_NewObjectiveReceived")
		RA2.Ping(11, HSLColor.Red)
		RA2.Reveal(11)
		RA2.Every(40, function()
			RA2.Message("MISSION:All05a")
			RA2.Ping(11, HSLColor.Red)
		end, function() return LabInfiltrated or Over() end)
	end)

	Trigger.OnInfiltrated(Lab, function(self, infiltrator)
		if infiltrator.Owner == Allies then LabEntered() end
	end)

	Trigger.OnKilled(Lab, function()
		if Over() then return end
		LabDestroyed = true
		RA2.Message("MISSION:All05l", HSLColor.Red)
		RA2.Speech("Mis_A5_EvaBattleLabDestroyed")
		Trigger.AfterDelay(DateTime.Seconds(4), Fail)
	end)

	Trigger.AfterDelay(DateTime.Seconds(48), function()
		RA2.Message("MISSION:All05c")
		RA2.Flash(Allies.GetActorsByType("spy"))
		Trigger.AfterDelay(DateTime.Seconds(9), function()
			RA2.Message("MISSION:All05d")
			-- Flash Conscript x8: the soldiers to disguise as.
			local spy = Allies.GetActorsByType("spy")[1]
			local near = spy and spy.Location or RA2.WP(12)
			local conscripts = Utils.Where(RedTeam.GetActorsByType("e2"), function(c) return not c.IsDead and c.IsInWorld end)
			table.sort(conscripts, function(a, b)
				return math.abs(a.Location.X - near.X) + math.abs(a.Location.Y - near.Y) < math.abs(b.Location.X - near.X) + math.abs(b.Location.Y - near.Y)
			end)
			local flashed = { }
			for i = 1, math.min(8, #conscripts) do flashed[i] = conscripts[i] end
			RA2.Flash(flashed)
		end)
	end)
end

LabEntered = function()
	if LabInfiltrated or Over() then return end
	LabInfiltrated = true
	RA2.RadarMovie("a05_p01e.bik")
	-- Objective 2 must exist before Objective 1 completes, or the mission would end right here.
	GetObjective1()
	GetObjective2()
	Trigger.AfterDelay(DateTime.Seconds(20), function()
		RA2.Speech("Mis_A5_EvaMapEnlarging")
		RA2.Message("MISSION:All05p")
	end)
	Trigger.AfterDelay(DateTime.Seconds(32), function()
		Allies.MarkCompletedObjective(Objective1)
		RA2.Message("MISSION:All01J")
		RA2.Speech("EVA_SecondaryObjectiveAchieved")
	end)
	Trigger.AfterDelay(DateTime.Seconds(58), Objective2Given)
end

-- [Objective 2 Given], [Objective 2/2b/2c], [Enable Yellow/Orange Patrols]
Objective2Given = function()
	if Over() then return end
	Objective2Announced = true
	RA2.Message("MISSION:All05b")
	RA2.Speech("EVA_NewObjectiveReceived")
	RA2.Reveal(9)
	RA2.Reveal(10)
	if not SiloDone[1] then RA2.Ping(9, HSLColor.Red) end
	if not SiloDone[2] then RA2.Ping(10, HSLColor.Red) end
	RA2.Every(40, function()
		RA2.Message("MISSION:All05b")
		if not SiloDone[1] then RA2.Ping(9, HSLColor.Red) end
		if not SiloDone[2] then RA2.Ping(10, HSLColor.Red) end
	end, function() return Over() end)

	PatrolsSent = PatrolsSent or 0
	SpawnPatrols(OrangeTeam, OrangePatrols)
	Trigger.AfterDelay(DateTime.Seconds(2), function() SpawnPatrols(YellowTeam, YellowPatrols) end)
	CheckVictory()
end

-- [Nuke 1/2 Entered], [Nuke 1/2 Destroyed], [Victory 0/0b/0c/0d], [Victory 1/1b/1c/1d], [Victory 2], [Cheer]
SetupSilos = function()
	SiloDone = { }
	local guards = { YellowTeam, OrangeTeam }
	local pings = { 9, 74 }
	Utils.Do({ 1, 2 }, function(i)
		local silo = Silos[i]
		local done = function(captured)
			if SiloDone[i] or Over() then return end
			SiloDone[i] = captured and "captured" or "destroyed"
			-- All to Hunt (the silo's base).
			Utils.Do(guards[i].GetActors(), function(a)
				if not a.IsDead and a.HasProperty("Hunt") then
					a.Stop()
					IdleHunt(a)
				end
			end)
			local other = SiloDone[3 - i]
			if not other then
				if captured then
					RA2.Message("MISSION:All05n")
					RA2.Speech("Mis_A5_EvaMissileCaptured")
				else
					RA2.Message("MISSION:All05m")
					RA2.Speech("Mis_A5_EvaMissileDestroyed")
				end
				RA2.Ping(pings[i], HSLColor.Green)
			end
			CheckVictory()
		end
		Trigger.OnKilled(silo, function() done(false) end)
		local watch
		watch = function()
			if silo.IsDead or SiloDone[i] then return end
			if silo.Owner == Allies then
				done(true)
				return
			end
			Trigger.AfterDelay(DateTime.Seconds(1), watch)
		end
		watch()
	end)
end

CheckVictory = function()
	if not (SiloDone[1] and SiloDone[2]) or Over() or Victorious then return end
	Victorious = true
	GetObjective2()
	RA2.Speech("EVA_PrimaryObjectiveAchieved")
	Trigger.AfterDelay(DateTime.Seconds(10), function()
		if Lost then return end
		Won = true
		if Objective1 and LabInfiltrated then Allies.MarkCompletedObjective(Objective1) end
		Allies.MarkCompletedObjective(Objective2)
	end)
end

-- Soviets ------------------------------------------------------------------------------------------------

SpawnPatrols = function(owner, patrols)
	Utils.Do(patrols, function(p)
		local team = Reinforcements.Reinforce(owner, p[2], { RA2.WP(p[1]) }, 2)
		local route = { }
		Utils.Do(p[3], function(n) route[#route + 1] = RA2.WP(n) end)
		Utils.Do(team, function(u) u.Patrol(route, true, 40) end)
		PatrolsSent = (PatrolsSent or 0) + 1
	end)
end

-- [Red Patrol 1-7], [Start Red Patrols] + [AITriggerTypes], [No Power Plants 1-3]
SetupSoviets = function()
	SpawnPatrols(RedTeam, RedPatrols)

	-- "Hunt for Spies" (Engineers house, while it has a Barracks): a Conscript with a dog (team "Red Patrol 6",
	-- script "Patrol for Spies") patrol to wp8 and then go after the player's infantry.
	local team = { "e2", "dog" }
	local out = { }
	local busy = false
	local last = -100000
	local tick
	tick = function()
		if Over() then return end
		Trigger.AfterDelay(DateTime.Seconds(3), tick)
		if busy then return end
		out = Utils.Where(out, function(t) return #RA2.Alive(t) > 0 end)
		if #out >= MaxHunterTeams[Difficulty] then return end
		if DateTime.GameTime - last < DateTime.Seconds(HunterInterval[Difficulty]) then return end
		if #SpyHunters.GetActorsByType("nahand") == 0 then return end
		busy = true
		last = DateTime.GameTime
		RA2.BuildTeam(SpyHunters, team, function() return "nahand" end, function(units)
			busy = false
			if #units == 0 or Over() then return end
			out[#out + 1] = units
			HunterTeams = (HunterTeams or 0) + 1
			Utils.Do(units, function(u)
				u.AttackMove(RA2.WP(8), 2)
				u.CallFunc(function()
					local target = Nearest(Utils.Where(Allies.GetActors(), function(a)
						return not a.IsDead and a.IsInWorld and Utils.Any({ "spy", "tany", "e1", "engineer" }, function(t) return t == a.Type end)
					end), u.Location)
					if target then u.AttackMove(target.Location, 2) end
				end)
				IdleHunt(u)
			end)
		end)
	end
	tick()

	-- [No Power Plants 1-3]: each base's hidden reactor stops powering it once its Tesla Reactors are gone.
	local reactors = { { RedTeam, "No Power Plants" }, { OrangeTeam, "No Power Plants 2" }, { YellowTeam, "No Power Plants 3" } }
	Utils.Do(reactors, function(r)
		local reactor = RA2.Tagged(r[2])[1]
		if not reactor then return end
		local check
		check = function()
			if reactor.IsDead or reactor.Owner ~= r[1] then return end
			if #r[1].GetActorsByType("napowr") == 0 then
				reactor.Owner = Nobody
				ReactorsCut = (ReactorsCut or 0) + 1
				return
			end
			Trigger.AfterDelay(DateTime.Seconds(2), check)
		end
		check()
	end)
end

Nearest = function(actors, cell)
	local best, bestDistance
	Utils.Do(actors, function(a)
		local d = math.abs(a.Location.X - cell.X) + math.abs(a.Location.Y - cell.Y)
		if not best or d < bestDistance then best, bestDistance = a, d end
	end)
	return best
end

-- Hints --------------------------------------------------------------------------------------------------

-- [Tesla Coil Spotted 1-13], [Hint: Power Plant 1/2], [Enable Hint:Power*], [Anim: Power Plants (2)]
SetupHints = function()
	Utils.Do(TeslaSpotted, function(t)
		local coils = RA2.Tagged("Tesla Coil Spotted " .. t[1])
		local seen = false
		Utils.Do(coils, function(c)
			Trigger.OnDiscovered(c, function(self, discoverer)
				if seen or discoverer ~= Allies then return end
				seen = true
				TeslasSpotted = (TeslasSpotted or 0) + 1
				RA2.Sound("WarningAlarm")
				RA2.Reveal(t[2])
				RA2.Ping(t[2], HSLColor.Red)
				RA2.Message("MISSION:All05e", HSLColor.Red)
			end)
		end)
	end)

	local hint = function(reveals)
		if PowerHintGiven then return end
		PowerHintGiven = true
		RA2.Speech("Mis_A5_EvaSpyHint")
		RA2.Message("MISSION:All05o")
		Utils.Do(reveals, function(n)
			RA2.Reveal(n)
			RA2.Ping(n)
		end)
		local stopAt = DateTime.GameTime + DateTime.Seconds(12)
		Utils.Do({ 16, 22, 20 }, function(n)
			RA2.RepeatMarker(n, 2, function() return DateTime.GameTime >= stopAt end)
		end)
	end
	RA2.OnCellTag("Enable Hint:Power1d", function() hint({ 16, 22 }) end)
	RA2.OnCellTag("Enable Hint:Power2d", function() hint({ 20 }) end)
end

-- [Rebels 1b], [Rebels 2b], [Prisoners 1], [Prisoners 1b], [Prisoners 1c], [Cow 1], [Cow 1b], [Cow 1c]
SetupRescues = function()
	local join = function(actors)
		Utils.Do(actors, function(a)
			if not a.IsDead then
				a.Owner = Allies
				if a.HasProperty("Stance") then a.Stance = "Defend" end
			end
		end)
	end
	local onFirstDiscovered = function(actors, fn)
		local done = false
		Utils.Do(actors, function(a)
			Trigger.OnDiscovered(a, function(self, discoverer)
				if done or discoverer ~= Allies then return end
				done = true
				fn()
			end)
		end)
	end

	local rebels1 = RA2.Tagged("Rebels 1b")
	onFirstDiscovered(rebels1, function()
		RA2.Message("MISSION:All05g")
		RA2.Ping(37, HSLColor.Green)
		RA2.Reveal(37)
		join(rebels1)
		RA2.Speech("Mis_A5_AllSoldier2")
		Rescued = (Rescued or 0) + 1
	end)

	local rebels2 = RA2.Tagged("Rebels 2b")
	onFirstDiscovered(rebels2, function()
		RA2.Ping(43, HSLColor.Green)
		RA2.Message("MISSION:All05g")
		RA2.Reveal(44)
		RA2.Speech("Mis_A5_AllSoldier1")
		join(rebels2)
		local flare = Actor.Create("all05.flare", true, { Owner = Neutral, Location = RA2.WP(44) })
		Trigger.AfterDelay(DateTime.Seconds(20), function() if not flare.IsDead then flare.Destroy() end end)
		Rescued = (Rescued or 0) + 1
	end)

	local prisoners = RA2.Tagged("Prisoners 1b")
	local freed = false
	local free = function()
		if freed then return end
		freed = true
		Trigger.AfterDelay(DateTime.Seconds(2), function()
			join(prisoners)
			RA2.Ping(72, HSLColor.Green)
			RA2.Message("MISSION:All05g")
			RA2.Speech("Mis_A5_AllSoldier3")
			PrisonersFreed = true
		end)
	end
	local cage = RA2.Tagged("Prisoners 1")[1]
	if cage then Trigger.OnKilled(cage, free) end
	RA2.OnCellTag("Prisoners 1c", free, function(a) return a.Owner == Allies end)

	local cows = RA2.Tagged("Cow 1b")
	local rescued = false
	local rescueCows = function()
		if rescued then return end
		rescued = true
		Trigger.AfterDelay(DateTime.Seconds(1), function()
			join(cows)
			RA2.Sound("CowFear")
			RA2.Ping(21, HSLColor.Green)
			RA2.Message("MISSION:All05j")
			Trigger.AfterDelay(DateTime.Seconds(1), function() RA2.Flash(cows) end)
			CowsRescued = true
		end)
	end
	local barrel = RA2.Tagged("Cow 1")[1]
	if barrel then Trigger.OnKilled(barrel, rescueCows) end
	RA2.OnCellTag("Cow 1c", rescueCows, function(a) return a.Owner == Allies end)
end

-- [Start Ambient Sounds], [Start Ambient Sounds 2]
SetupAmbience = function()
	local sounds = {
		{ "_Amb_WindCold", 99 }, { "_Amb_CricketBed", 12 }, { "_Amb_BirdsTemperate2", 4 }, { "_Amb_WindCold", 6 },
		{ "_Amb_WindCold", 37 }, { "_Amb_WindPlains", 39 }, { "_Amb_CricketBed", 36 }, { "_Amb_CricketChirps", 42 },
		{ "_Amb_WindCold", 31 }, { "_Amb_WindPlains", 35 }, { "_Amb_CricketBed", 57 },
		{ "_Amb_WindPlains", 59 }, { "_Amb_BirdsNightOwl", 58 }, { "_Amb_CricketBed", 37 }, { "_Amb_WindCold", 67 },
		{ "_Amb_WindPlains", 48 }, { "_Amb_BirdsMorning", 75 }, { "_Amb_WindCold", 70 }, { "_Amb_WindPlains", 89 },
		{ "_Amb_BirdsNightOwl", 94 }, { "_Amb_CricketBed", 86 }, { "_Amb_BirdsMorning", 43 }, { "_Amb_WindCold", 69 }
	}
	Utils.Do(sounds, function(s) RA2.Ambient(s[1], s[2]) end)
end
