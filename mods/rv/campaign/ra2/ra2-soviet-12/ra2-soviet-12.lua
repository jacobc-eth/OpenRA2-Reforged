--[[
   Copyright (c) The OpenRA Developers and Contributors
   This file is part of OpenRA, which is free software. It is made
   available to you under the terms of the GNU General Public License
   as published by the Free Software Foundation, either version 3 of
   the License, or (at your option) any later version. For more
   information, see COPYING.
]]

-- Red Alert 2, Soviet mission 12: "Operation: Polar Storm" (Alaska), the Soviet finale.
-- A Lua re-implementation of the original map triggers (SOV12S.MAP). Map, briefing, text and speech are
-- converted from the player's own game files at startup; see ra2-campaign.lua and campaign/ra2/missions.yaml.
--
-- Flow (original trigger names in brackets):
--  1. The Soviet base on the east coast; objective: build naval forces and invade the Allied base, with the
--     in-game movie [Reveal StartPoint, Text Trigger 1].
--  2. Sighting the Allied fleet (or 4:00 at the latest) wakes the Allies: BG_Naval/BadGuy1 send destroyers,
--     BadGuy1 starts its AI (and a Rocketeer squad), BadGuy2 30 s later and the Chronosphere base (BadGuy3)
--     a minute after that [First Contact, Ship_Radar_Event, BG1/BG2/BG3 Startup, Default Enable BG1,
--     AITriggerTypes by difficulty].
--  3. The Allies chronoshift troops into the Soviet base: IFVs, then (Normal/Hard) Grizzlies, SEALs by landing
--     craft, an Aircraft Carrier and more Grizzlies [Harass Enable, Chrono at Island Gold/Front, Chrono Seals,
--     Chrono Carriers Attack, Chrono Tank Attack, Sofia Re Chrono]; landing on the Allied island ends the
--     harassment [Text Trigger 2 -> Disable Chrono Harass].
--  4. Landing on the island completes the first objective and points north to the captured Kirovs
--     [Text Trigger 2]; finding them hands them back and sets the final objective: destroy the Chronosphere
--     [Kirovs Gained, Kirovs Rise].
--  5. Mining the gold fields near the Allied bases brings chronoshifted attack groups, again whenever the
--     last one is wiped out [Player at BG1/BG2/BG3 Gold, Chrono Attack at BG1/BG2/BG3, Stop/Check Mainland
--     Chrono, Start BG* triggers, Disable Chrono at BG1]. A Nuclear Missile Silo or a Kirov of the player's
--     draws Rocketeer and Harrier hunters (Normal/Hard) [Nuke Buster Jump Start, Kirov Breaker].
--  6. Destroying the Chronosphere ends the war [Win Condition_Timer, Ending Movie 1, Cheer, Win]; losing
--     everything fails [Lose Condition]. Reveals and ambient sounds [Reveal BG3 Gold, Reveal BG_Naval,
--     Reveal BG1, Ambient Ocean 1-3, Ambient Wind 1-4].
--
-- Not ported: [Create Team] and [Disable Start Mainland] (disabled, and nothing enables them), [Reveal BG3 Base]
-- (attached to nothing), [Cheer] (an infantry animation), the "Play Anim At" chronoshift flashes. AI triggers
-- that can't field a team in the original: "Carrier Trigger" (empty team), "Solar Tank Trigger" (Tesla Tanks,
-- which the Allied houses can't build), and "Chrono Trigger", "Spy Trigger", "Seal Trigger" and "BG3 5 Seal
-- Trigger", whose Chrono Legionnaires, Spies and Navy SEALs have TechLevel=-1 (the map sets [CLEG]/[SPY] to -1
-- for exactly this; SEALs are -1 in rules.ini), so the computer houses can't build them. The scripted SEALs of
-- [Chrono Seals] are a reinforcement and do come.

-- Seconds after the start for the timed triggers ("Elapsed Time").
Schedule = {
	Objective = 3, DefaultBG1 = 240, Harass = 200, BG2Startup = 30, BG3Startup = 60, SofiaChrono = 50,
	IslandGold = 60, IslandFront = 120, Seals = 120, Carriers = 60, TankAttack = 120, DisableHarass = 100,
	GoldChrono = 60
}

-- The AI teams: seconds between new attack teams and how many attack teams each house keeps in the field.
TeamInterval = { easy = 120, normal = 90, hard = 60 }
MaxAttackTeams = { easy = 1, normal = 2, hard = 3 }

-- Original labels used by this mission (the importer exports exactly the quoted names it finds):
-- "MISSION:Sov12a" "MISSION:Sov12b" "MISSION:Sov12c" "MISSION:Objective1" "MISSION:Objective2"
-- "Mis_S12_Sofia1" "Mis_S12_Sofia2" "EVA_EnemyFleetDetected" "EVA_ArmorBattallianDetected" "ChronosphereMove"
-- "_Amb_OceanHeavy" "_Amb_WindCold"

WorldLoaded = function()
	USSR = Player.GetPlayer("Player")
	Island = Player.GetPlayer("BadGuy1")
	North = Player.GetPlayer("BadGuy2")
	Allies = Player.GetPlayer("BadGuy3")
	Navy = Player.GetPlayer("BG_Naval")
	ChronoForce = Player.GetPlayer("Other3")
	Civilians = Player.GetPlayer("Civilian1")
	Neutral = Player.GetPlayer("Neutral")

	RA2.InitPlayer(USSR)
	Difficulty = Difficulty or "normal"

	-- RV's Allied airfield produces through "Aircraft.Allies" (its "Aircraft.Shared" production is switched off
	-- by the multi-queue default), so the shared table's entry never built a Harrier. (Could be fixed in
	-- ra2-campaign.lua.)
	RA2.FactoryCategory.gaairc = "Aircraft.Allies"

	Chronosphere = RA2.Tagged("Win Condition_Timer")[1]
	CapturedKirovs = RA2.Tagged("Kirovs Gained")
	InvadeObjective = USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov12a"))
	RA2.FocusCamera(RA2.WPos(98))

	SetupIntro()
	SetupObjectives()
	SetupStartup()
	SetupHarassment()
	SetupGoldFields()
	SetupHunters()
	SetupAmbience()
	SetupFailure()
end

-- [Reveal StartPoint], [Text Trigger 1], [Reveal BG3 Gold], [Reveal BG_Naval], [Reveal BG1]
SetupIntro = function()
	Utils.Do({ 98, 15, 16, 17, 18, 19, 20, 46, 29, 34, 89 }, function(n) RA2.Reveal(n) end)
	Trigger.AfterDelay(DateTime.Seconds(Schedule.Objective), function()
		RA2.Message("MISSION:Sov12a")
		RA2.Speech("EVA_NewObjectiveReceived")
		RA2.RadarMovie("s12_p01e.bik")
	end)

	RA2.OnCellTag("Reveal BG3 Gold", function()
		RA2.Reveal(23)
		RA2.Reveal(24)
	end)
	RA2.OnCellTag("Reveal BG_Naval", function() RA2.Reveal(22) end)
	RA2.OnCellTag("Reveal BG1", function() RA2.Reveal(21) end)
end

-- [Text Trigger 2], [Kirovs Gained], [Kirovs Rise], [Win Condition_Timer], [Ending Movie 1], [Cheer], [Win]
-- The original only prints "Objective N Complete"; here each new objective is added before the previous one
-- is marked complete (completing every primary objective wins the mission).
SetupObjectives = function()
	RA2.OnCellTag("Text Trigger 2", function()
		if KirovsGained or ChronosphereDestroyed then return end
		IslandReached = true
		RA2.Message("MISSION:Objective1")
		RA2.Speech("Mis_S12_Sofia1")
		RA2.Message("MISSION:Sov12b")
		KirovObjective = KirovObjective or USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov12b"))
		USSR.MarkCompletedObjective(InvadeObjective)
		RA2.Ping(14)
		-- [Disable Chrono at BG1], [Disable Chrono Harass]
		DisableHarassLater()
		DisableBG1ChronoLater()
	end)

	OnSighted(CapturedKirovs, function()
		KirovsGained = true
		RA2.ChangeOwner(CapturedKirovs, USSR)
		RA2.Reveal(14)
		RA2.Sound("Bonus")
		RA2.Message("MISSION:Objective2")
		RA2.Message("MISSION:Sov12c")
		ChronosphereObjective = ChronosphereObjective or USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov12c"))
		if KirovObjective then USSR.MarkCompletedObjective(KirovObjective) end
		if not USSR.IsObjectiveCompleted(InvadeObjective) then USSR.MarkCompletedObjective(InvadeObjective) end
		RA2.Ping(99, HSLColor.Red)
		-- [Kirovs Rise] only turns the airships round; they flash to show they are the player's again.
		RA2.Flash(RA2.Alive(CapturedKirovs))
	end)

	Trigger.OnKilled(Chronosphere, function()
		ChronosphereDestroyed = true
		RA2.Message("MISSION:Objective1")
		ChronosphereObjective = ChronosphereObjective or USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov12c"))
		local complete = function()
			Utils.Do({ ChronosphereObjective, KirovObjective, InvadeObjective }, function(o)
				if o and not USSR.IsObjectiveCompleted(o) then USSR.MarkCompletedObjective(o) end
			end)
		end
		-- [Ending Movie 1] then [Win] 7 s later.
		Trigger.AfterDelay(DateTime.Seconds(2), function()
			local ok = pcall(function() Media.PlayMovieFullscreen("s13_f00e.bik", function() end) end)
			EndingMoviePlayed = ok
		end)
		Trigger.AfterDelay(DateTime.Seconds(9), complete)
	end)
end

-- "Discovered by player": fn() once, when one of the player's units or buildings comes within sight range
-- (`range` cells) of any of the actors. (Trigger.OnDiscovered relies on AnnounceOnSeen, which RV's actors
-- don't have, so it never fires.)
OnSighted = function(actors, fn, range)
	local check
	check = function()
		local alive = RA2.Alive(actors)
		if #alive == 0 then return end
		local r = range or 8
		local seen = Utils.Any(USSR.GetActors(), function(o)
			if o.IsDead or not o.IsInWorld or not o.HasProperty("Location") or not o.HasProperty("Health") then return false end
			return Utils.Any(alive, function(a)
				return math.abs(a.Location.X - o.Location.X) <= r and math.abs(a.Location.Y - o.Location.Y) <= r
			end)
		end)
		if seen then
			fn()
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(1), check)
	end
	check()
end

-- [First Contact], [Ship_Radar_Event], [BG1 Startup], [BG2 Startup], [BG3 Startup], [Default Enable BG1],
-- [Sofia Re Chrono]
SetupStartup = function()
	OnSighted(RA2.Tagged("First Contact"), FirstContact)
	-- [Default Enable BG1] enables [BG1 Startup], which fires 5 s later.
	Trigger.AfterDelay(DateTime.Seconds(Schedule.DefaultBG1 + 5), BG1Startup)
end

FirstContact = function()
	FirstContactMade = true
	RA2.Sound("NukeSiren")
	local wps = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 }
	Utils.Do(wps, function(n) RA2.Reveal(n) end)
	-- "Destroyer (1) Team": one of the sighted destroyers goes hunting.
	local destroyer = Utils.Where(Island.GetActorsByType("dest"), function(d) return not d.IsDead end)[1]
	if destroyer then TeamAttack({ destroyer }, { Quarry.Any }) end
	-- [Ship_Radar_Event]: another destroyer at waypoint 13 (the "Carrier (1) Team" has no members).
	local reinforcement = Reinforcements.Reinforce(Island, { "dest" }, { RA2.WP(13) })
	TeamAttack(reinforcement, { Quarry.Any })
	Utils.Do(wps, function(n) RA2.Ping(n, HSLColor.Red) end)
	Trigger.AfterDelay(DateTime.Seconds(5), BG1Startup)
end

BG1Startup = function()
	if BG1Started then return end
	BG1Started = true
	StartAI(Island, IslandTeams(), IslandDefense(), RA2.WP(9))
	-- "Create Team: Rocketeer (4) Team".
	local rocketeers = { "jumpjet", "jumpjet", "jumpjet", "jumpjet" }
	if Spend(Island, TeamCost(rocketeers)) then
		RA2.BuildTeam(Island, rocketeers, FactoryFor, function(units) TeamAttack(units, { Quarry.Any }) end)
	end
	StartHarassment()
	Trigger.AfterDelay(DateTime.Seconds(Schedule.SofiaChrono), function()
		if not ChronosphereDestroyed then RA2.Speech("Mis_S12_Sofia2") end
	end)
	Trigger.AfterDelay(DateTime.Seconds(Schedule.BG2Startup), function()
		StartAI(North, NorthTeams(), NorthDefense(), RA2.WP(30))
		Trigger.AfterDelay(DateTime.Seconds(Schedule.BG3Startup), function()
			StartAI(Allies, AlliedTeams(), AlliedDefense(), RA2.WP(99))
		end)
	end)
end

-- "Reinforcement by Chrono": the team appears round the waypoint (on cells of the waypoint's terrain type)
-- with the Chronosphere's sound.
ChronoIn = function(owner, types, n)
	local center = RA2.WP(n)
	local kind = Map.TerrainType(center)
	local cells = { center }
	for r = 1, 3 do
		for dx = -r, r do
			for dy = -r, r do
				if math.max(math.abs(dx), math.abs(dy)) == r then
					local c = center + CVec.New(dx, dy)
					local ok, t = pcall(function() return Map.TerrainType(c) end)
					if ok and t == kind then cells[#cells + 1] = c end
				end
			end
		end
	end
	local units = { }
	for i, t in ipairs(types) do
		units[#units + 1] = Actor.Create(t, true, { Owner = owner, Location = cells[(i - 1) % #cells + 1] })
	end
	RA2.Sound("ChronosphereMove")
	ChronoTeams = (ChronoTeams or 0) + 1
	return units
end

-- [Harass Enable], [Chrono at Island Gold], [Chrono at Island Front], [Chrono Seals], [Chrono Carriers Attack],
-- [Chrono Tank Attack]. (The "Play Anim At" chrono flashes have no equivalent effect actor.)
SetupHarassment = function()
	Trigger.AfterDelay(DateTime.Seconds(Schedule.Harass), StartHarassment)
end

StartHarassment = function()
	if HarassStarted then return end
	HarassStarted = true
	Trigger.AfterDelay(DateTime.Seconds(Schedule.IslandGold), function()
		if HarassDisabled or ChronosphereDestroyed then return end
		TeamAttack(ChronoIn(Island, { "fv", "fv", "fv", "fv", "fv", "fv" }, 29), { Quarry.Any })
		if Difficulty == "easy" then return end

		Trigger.AfterDelay(DateTime.Seconds(Schedule.IslandFront), function()
			if HarassDisabled or ChronosphereDestroyed then return end
			TeamAttack(ChronoIn(Island, { "mtnk", "mtnk", "mtnk", "mtnk", "mtnk", "mtnk" }, 17), { Quarry.Any })

			Trigger.AfterDelay(DateTime.Seconds(Schedule.Seals), function()
				if ChronosphereDestroyed then return end
				ChronoSeals()
				Trigger.AfterDelay(DateTime.Seconds(Schedule.Carriers), function()
					if ChronosphereDestroyed then return end
					RA2.Reveal(36)
					RA2.Ping(36, HSLColor.Red)
					RA2.Speech("EVA_EnemyFleetDetected")
					TeamAttack(ChronoIn(Island, { "carrier" }, 36),
						{ Quarry.Refinery, Quarry.Vehicle, Quarry.Defense, Quarry.Building, Quarry.Any })
					Trigger.AfterDelay(DateTime.Seconds(Schedule.TankAttack), function()
						if ChronosphereDestroyed then return end
						RA2.Reveal(37)
						RA2.Ping(37, HSLColor.Red)
						RA2.Speech("EVA_ArmorBattallianDetected")
						TeamAttack(ChronoIn(Island, { "mtnk", "mtnk", "mtnk", "mtnk", "mtnk", "mtnk" }, 37), { Quarry.Any })
					end)
				end)
			end)
		end)
	end)
end

-- Chrono Seals: four SEALs in a landing craft come ashore at waypoint 35 and go for the power plants.
ChronoSeals = function()
	RA2.Reveal(34)
	RA2.Ping(34, HSLColor.Red)
	RA2.Speech("EVA_EnemyFleetDetected")
	RA2.Sound("ChronosphereMove")
	ChronoTeams = (ChronoTeams or 0) + 1
	local result = Reinforcements.ReinforceWithTransport(Island, "lcrf", { "ghost", "ghost", "ghost", "ghost" },
		{ RA2.WP(34), RA2.WP(35) }, nil)
	local seals = result[2] or { }
	SealTeam = seals
	local sent = false
	local go = function()
		if sent then return end
		sent = true
		TeamAttack(seals, { Quarry.Power, Quarry.Building, Quarry.Any })
	end
	if result[1] then Trigger.OnPassengerExited(result[1], function() Trigger.AfterDelay(DateTime.Seconds(2), go) end) end
	Trigger.AfterDelay(DateTime.Seconds(60), go)
end

-- [Player at BG1/BG2/BG3 Gold], [Chrono Attack at BG1/BG2/BG3], [Stop Mainland Chrono], [Check Mainland Chrono],
-- [Start BG1 BG2 ...], [Disable Chrono at BG1], [Disable Chrono Harass]: a minute after the player first enters
-- a gold field near an Allied base, the Chronosphere drops an attack group there (house Other3); once every
-- chronoshifted unit of Other3 is destroyed, every field the player has entered is armed again.
GoldFields = {
	{ Tag = "Player at BG1 Gold ", Units = { "fv", "fv", "fv", "fv", "fv", "fv" }, Waypoint = 28, BG1 = true },
	{ Tag = "Player at BG2 Gold", Units = { "mtnk", "mtnk", "mtnk", "mtnk", "mtnk", "mtnk" }, Waypoint = 26, BG2 = true },
	{ Tag = "Player at BG3 Gold", Units = { "sref", "sref", "sref", "sref" }, Waypoint = 27 }
}

SetupGoldFields = function()
	GoldAttacks = 0
	ChronoAttackers = { }
	Utils.Do(GoldFields, function(f)
		RA2.OnCellTag(f.Tag, function()
			f.Entered = true
			ArmGoldAttack(f)
		end)
	end)

	-- [Check Mainland Chrono] (enabled by each attack through [Stop Mainland Chrono]) -> [Start BG* ...].
	local check
	check = function()
		if ChronosphereDestroyed then return end
		Trigger.AfterDelay(DateTime.Seconds(2), check)
		if not CheckMainland or #RA2.Alive(ChronoAttackers) > 0 then return end
		CheckMainland = false
		Utils.Do(GoldFields, function(f) if f.Entered then ArmGoldAttack(f) end end)
	end
	check()
end

-- "Enable Trigger: Chrono Attack at BGn": it fires Schedule.GoldChrono seconds later unless it is disabled
-- meanwhile ([Disable Chrono at BG1]).
ArmGoldAttack = function(f)
	if f.Armed or ChronosphereDestroyed then return end
	local token = { }
	f.Armed = token
	Trigger.AfterDelay(DateTime.Seconds(Schedule.GoldChrono), function()
		if f.Armed ~= token then return end
		f.Armed = nil
		GoldChronoAttack(f)
	end)
end

GoldChronoAttack = function(f)
	if ChronosphereDestroyed then return end
	GoldAttacks = GoldAttacks + 1
	CheckMainland = true
	local units = ChronoIn(ChronoForce, f.Units, f.Waypoint)
	Utils.Do(units, function(u) ChronoAttackers[#ChronoAttackers + 1] = u end)
	TeamAttack(units, { Quarry.Any })
	-- The BG1 attack enables [Disable Chrono Harass], the BG2 attack [Disable Chrono at BG1].
	if f.BG1 then DisableHarassLater() end
	if f.BG2 then DisableBG1ChronoLater() end
end

-- [Disable Chrono Harass] (once): 100 s after it is enabled, the pending base raids at the island stop.
DisableHarassLater = function()
	if DisableHarassArmed then return end
	DisableHarassArmed = true
	Trigger.AfterDelay(DateTime.Seconds(Schedule.DisableHarass), function() HarassDisabled = true end)
end

-- [Disable Chrono at BG1] (once): 200 s after it is enabled, a pending BG1 gold field attack is called off.
DisableBG1ChronoLater = function()
	if DisableBG1Armed then return end
	DisableBG1Armed = true
	Trigger.AfterDelay(DateTime.Seconds(200), function()
		if GoldFields[1].Armed then
			GoldFields[1].Armed = nil
			BG1AttackCancelled = true
		end
	end)
end

-- [Nuke Buster Jump Start], [Kirov Breaker] (Normal/Hard).
SetupHunters = function()
	if Difficulty == "easy" then return end
	RA2.OnOwned({ "namisl" }, function()
		if not Spend(Allies, TeamCost(NukeBreakerUnits)) then return end
		NukeBreakerSent = true
		RA2.BuildTeam(Allies, NukeBreakerUnits, FactoryFor, function(units)
			TeamAttack(units, { Quarry.Type("namisl"), Quarry.Power, Quarry.Vehicle, Quarry.Building, Quarry.Any })
		end)
	end)

	local sent = false
	Trigger.OnAnyProduction(function(producer, produced)
		if sent or produced.Owner ~= USSR or produced.Type ~= "zep" then return end
		sent = true
		local hunters = { "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet" }
		if not Spend(Allies, TeamCost(hunters)) then return end
		KirovBreakerSent = true
		RA2.BuildTeam(Allies, hunters, FactoryFor, function(units)
			-- ChronoSphere Defense (Air): patrol round the Chronosphere.
			local route = { RA2.WP(31), RA2.WP(99), RA2.WP(32), RA2.WP(33) }
			Utils.Do(units, function(u) if u.HasProperty("Patrol") then u.Patrol(route, true, 25) else MoveNear(u, route[1], 3) end end)
		end)
	end)
end

NukeBreakerUnits = { "orca", "orca", "orca", "orca", "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet" }

-- The [AITriggerTypes] of each house. "<all>" triggers are built by every Allied house that meets the
-- condition. Their conditions are "owns at most one" of the factory (Comparator <= 1); the Chronosphere
-- base's own are "owns at least one". (Teams the original can't field are listed in the header.)
local all = { easy = true, normal = true, hard = true }
local normalHard = { normal = true, hard = true }
local atMostOne = function(p, t) return function() local n = #p.GetActorsByType(t) return n >= 1 and n <= 1 end end
local atLeastOne = function(p, t) return function() return #p.GetActorsByType(t) >= 1 end end
local playerOwns = function(t) return function() return #USSR.GetActorsByType(t) > 0 end end

SharedTeams = function(p)
	local Q = Quarry
	return {
		{ Name = "GBT Trigger", Units = { "mtnk", "mtnk" }, Weight = 60, Diff = all, Cond = atMostOne(p, "gaweap"), Targets = { Q.Any } },
		{ Name = "Rocketeer Trigger", Units = { "jumpjet", "jumpjet", "jumpjet", "jumpjet" }, Weight = 50, Diff = all,
			Cond = atMostOne(p, "gapile"), Targets = { Q.Any } },
		{ Name = "GI Trigger", Units = { "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1" }, Weight = 60, Diff = all,
			Cond = atMostOne(p, "gapile"), Targets = { Q.Any } }
	}
end

SharedDefense = function(p)
	return {
		{ Name = "Mirage Trigger", Units = { "mgtk", "mgtk" }, Diff = all, Cond = atMostOne(p, "gaweap") },
		{ Name = "GI Defense", Units = { "e1", "e1", "e1", "e1" }, Diff = all, Cond = atMostOne(p, "gapile") }
	}
end

IslandTeams = function()
	local Q = Quarry
	local teams = SharedTeams(Island)
	Utils.Do({
		{ Name = "Aegis Trigger", Units = { "aegis" }, Weight = 40, Diff = all, Cond = atMostOne(Island, "gayard"), Targets = { Q.Any } },
		{ Name = "Destroyer Trigger", Units = { "dest", "dest" }, Weight = 50, Diff = all, Cond = atMostOne(Island, "gayard"), Targets = { Q.Any } },
		{ Name = "Dolphin", Units = { "dlph" }, Weight = 40, Diff = all, Cond = atMostOne(Island, "gayard"), Targets = { Q.Any } }
	}, function(t) teams[#teams + 1] = t end)
	return teams
end

IslandDefense = function() return SharedDefense(Island) end
NorthTeams = function() return SharedTeams(North) end
NorthDefense = function() return SharedDefense(North) end

AlliedTeams = function()
	local Q = Quarry
	local teams = SharedTeams(Allies)
	Utils.Do({
		{ Name = "Intruder Trigger", Units = { "orca", "orca" }, Weight = 60, Diff = all, Cond = atMostOne(Allies, "gaairc"),
			Targets = { Q.Refinery, Q.Any } },
		{ Name = "BG3 10 GI Trigger", Units = { "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1" }, Weight = 60, Diff = all,
			Cond = atLeastOne(Allies, "gapile"), Targets = { Q.Any } },
		{ Name = "BG3 10 GI 4 Grizzly Trigger", Units = { "mtnk", "mtnk", "mtnk", "mtnk", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1" },
			Weight = 60, Diff = all, Cond = atLeastOne(Allies, "gaweap"), Targets = { Q.Vehicle, Q.Any } },
		{ Name = "BG3 10 GI 8 Dog Trigger", Units = { "dog", "dog", "dog", "dog", "dog", "dog", "dog", "dog", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1" },
			Weight = 50, Diff = all, Cond = atLeastOne(Allies, "gapile"), Targets = { Q.Infantry, Q.Any } },
		{ Name = "BG3 20 GI Trigger", Units = { "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1" },
			Weight = 70, Diff = normalHard, Cond = atLeastOne(Allies, "gapile"), Targets = { Q.Vehicle, Q.Any } },
		{ Name = "BG3 4 Prism Tank Trigger", Units = { "sref", "sref", "sref", "sref" }, Weight = 60, Diff = normalHard,
			Cond = atLeastOne(Allies, "gatech"), Targets = { Q.Vehicle, Q.Any } },
		{ Name = "BG3 6 Grizzly Trigger", Units = { "mtnk", "mtnk", "mtnk", "mtnk", "mtnk", "mtnk" }, Weight = 40, Diff = all,
			Cond = atLeastOne(Allies, "gaweap"), Targets = { Q.Any } },
		{ Name = "BG3 6 IFV Trigger", Units = { "fv", "fv", "fv", "fv", "fv", "fv" }, Weight = 50, Diff = all,
			Cond = atLeastOne(Allies, "gaweap"), Targets = { Q.Vehicle, Q.Any } },
		{ Name = "BG3 8 Rocketeer Trigger", Units = { "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet", "jumpjet" },
			Weight = 60, Diff = normalHard, Cond = atLeastOne(Allies, "gaairc"), Targets = { Q.Refinery, Q.Any } },
		{ Name = "Nuke Attack", Units = NukeBreakerUnits, Weight = 70, Diff = all, Cond = playerOwns("namisl"),
			Targets = { Q.Type("namisl"), Q.Power, Q.Vehicle, Q.Building, Q.Any } }
	}, function(t) teams[#teams + 1] = t end)
	return teams
end

AlliedDefense = function()
	local defense = SharedDefense(Allies)
	defense[#defense + 1] = { Name = "BG3 20 GI 5 IFV Trigger", Units = { "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "fv", "fv", "fv", "fv", "fv" },
		Diff = all, Cond = atLeastOne(Allies, "gaweap"), Home = RA2.WP(30) }
	defense[#defense + 1] = { Name = "BG3 Inner Base Defense", Units = { "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "e1", "fv", "fv", "fv", "fv", "fv" },
		Diff = all, Cond = atLeastOne(Allies, "gacnst") }
	return defense
end

InfantryTypes = { e2 = true, shk = true, yuri = true, dog = true, engineer = true, ivan = true, flakt = true, terror = true, deso = true }

-- Target classes of the original team scripts ("Attack" quarry types) among the player's actors.
Quarry = {
	Any = function(a) return true end,
	Building = function(a) return a.HasProperty("StartBuildingRepairs") end,
	Infantry = function(a) return InfantryTypes[a.Type] == true end,
	Vehicle = function(a) return a.HasProperty("Move") and not InfantryTypes[a.Type] end,
	Power = function(a) return a.Type == "napowr" or a.Type == "nanrct" end,
	Refinery = function(a) return a.Type == "narefn" or a.Type == "harv" end,
	Defense = function(a) return a.Type == "nalasr" or a.Type == "naflak" or a.Type == "tesla" end,
	Type = function(t) return function(a) return a.Type == t end end
}

PlayerTargets = function(filter)
	return Utils.Where(USSR.GetActors(), function(a)
		return not a.IsDead and a.IsInWorld and a.HasProperty("Health") and not string.find(a.Type, "husk", 1, true) and filter(a)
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
		Utils.Do(via or { }, function(n) MoveNear(u, RA2.WP(n), 3) end)
	end)
	local lastSeen = { }
	local step
	step = function()
		alive = Utils.Where(RA2.Alive(units), function(u) return u.IsInWorld end)
		if #alive == 0 or ChronosphereDestroyed then return end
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
				-- No path to that spot (water in the way, crowded or walled in): let the unit find its own way.
				u.Hunt()
			else
				-- Head for a cell short of the target: a cell inside a crowd or a building can't be pathed to.
				local clamp = function(v) return math.max(-3, math.min(3, v)) end
				MoveNear(u, CPos.New(target.Location.X + clamp(dx), target.Location.Y + clamp(dy)), 2)
			end
			lastSeen[key] = u.Location
		end)
		Trigger.AfterDelay(DateTime.Seconds(4), step)
	end
	step()
end

TeamGuard = function(units, cell)
	Utils.Do(RA2.Alive(units), function(u) MoveNear(u, cell, 4) end)
end

-- Attack-move where the unit can (Spies and the like only move).
MoveNear = function(u, cell, range)
	if u.IsDead then return end
	if u.HasProperty("AttackMove") then
		u.AttackMove(cell, range)
	elseif u.HasProperty("Move") then
		u.Move(cell, range)
	end
end

-- The houses pay for their teams like RA2's AI does (BadGuy1 50000, BadGuy2 15000, BadGuy3 60000 credits,
-- plus what their Chrono Miners bring in).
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

FactoryTypes = {
	mtnk = "gaweap", mgtk = "gaweap", fv = "gaweap", sref = "gaweap",
	aegis = "gayard", dest = "gayard", dlph = "gayard", carrier = "gayard",
	orca = "gaairc"
}
FactoryFor = function(t) return FactoryTypes[t] or "gapile" end

StartAI = function(owner, teams, defense, home)
	AITeamsBuilt = AITeamsBuilt or 0
	DefenseTeamsBuilt = DefenseTeamsBuilt or 0
	StartedAI = (StartedAI or 0) + 1
	local attackTeams, guards = { }, { }
	local busy = false
	local lastAttack = -100000
	local tick
	tick = function()
		if ChronosphereDestroyed then return end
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
					TeamGuard(units, d.Home or home)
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
			TeamAttack(units, team.Targets, team.Via)
		end)
	end
	tick()
end

-- [Ambient Ocean 1-3], [Ambient Wind 1-4] (one entry names no waypoint and plays nowhere).
SetupAmbience = function()
	local ocean = { 38, 39, 40, 41, 42, 43, 44, 45, 46, 47, 48, 36, 49, 50, 51, 52, 53, 54, 55, 56, 57, 58, 59, 3, 5, 12, 8 }
	local wind = { 11, 98, 16, 17, 29, 60, 28, 61, 62, 63, 64, 65, 66, 67, 26, 68, 69, 70, 71, 72, 30, 73, 74, 75, 76, 77,
		27, 78, 31, 79, 24, 25, 32, 99, 80, 81, 82, 83, 84, 85 }
	Utils.Do(ocean, function(n) RA2.Ambient("_Amb_OceanHeavy", n) end)
	Utils.Do(wind, function(n) RA2.Ambient("_Amb_WindCold", n) end)
end

-- [Lose Condition]
SetupFailure = function()
	local check
	check = function()
		if ChronosphereDestroyed then return end
		local alive = Utils.Where(USSR.GetActors(), function(a)
			return a.HasProperty("Health") and not a.IsDead and not string.find(a.Type, "husk", 1, true)
		end)
		if #alive == 0 then
			PlayerWiped = true
			Utils.Do({ InvadeObjective, KirovObjective, ChronosphereObjective }, function(o)
				if o and not USSR.IsObjectiveCompleted(o) and not USSR.IsObjectiveFailed(o) then USSR.MarkFailedObjective(o) end
			end)
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), check)
	end
	Trigger.AfterDelay(DateTime.Seconds(5), check)
end
