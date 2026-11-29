--[[
   Copyright (c) The OpenRA Developers and Contributors
   This file is part of OpenRA, which is free software. It is made
   available to you under the terms of the GNU General Public License
   as published by the Free Software Foundation, either version 3 of
   the License, or (at your option) any later version. For more
   information, see COPYING.
]]

-- Red Alert 2, Soviet mission 9: "Operation: The Fox and the Hound" (San Antonio, Texas).
-- A Lua re-implementation of the original map triggers (SOV09U.MAP). Map, briefing, text and speech are
-- converted from the player's own game files at startup; see ra2-campaign.lua and campaign/ra2/missions.yaml.
--
-- Flow (original trigger names in brackets):
--  1. The map is revealed and a Soviet airborne assault (35 Conscripts, 5 Tesla Troopers) drops on the
--     President's walled base by the Alamo, where the Prism Towers cut it down [Lock Input, Reveal All,
--     Initial Drop]. Yuri's Psi-Corps Troopers land west of town: 3 on Easy, 2 otherwise [Yuri Drop, Yuri
--     Drop - Easy]. The President arrives with his Secret Service (radar clip) and paces between two spots
--     [Scroll Camera, President Movie, create Pres Guards]. A Radar Tower is handed over at 1:05
--     [Unlock Input, Spot Radar].
--  2. Objective 1: mind-control the President [Text - Obj1, Text Object 1 Remind, Reminder]. Hints point at
--     "America's own soldiers" until one of the tagged units is taken over [Text - Hint1, Text - Use US
--     Remind, Txt Disable US Remind]; on Easy/Normal the radar pings both bases [Ping Bases, Ping Again].
--     An Engineer stands by at the Allied outpost [Easy - Extra Engineer]: taking its Barracks and Battle Lab
--     unlocks Spies (and Chrono Ivans) [Captured Barracks, Battle Lab Captured, text hint - 2]; the airport
--     brings new options [Airport Captured].
--  3. The Americans patrol with IFVs, dogs, GIs and a SEAL [Southern Patrol, ifv patrol, create patrol IFV
--     (Normal/Hard), Wall Patrol Teams, SEAL Power Plant]; freed IFVs resume patrolling [Create IFV Free
--     Teams]; the Grizzlies move up once Yuri's troops strike [Reactive Defense]; entering the base sends every
--     American unit hunting [Player in Base]; destroying the Alamo does the same for the Texans [Alamo
--     Destroyed]. Civilians stroll about [Create Civies]; loaded trucks drop crates [Crate BD-BI].
--  4. Controlling the President wins [Pres is Captured]; the Americans and their allies stand down. Any
--     damage to him fails the mission [Pres is Dead], as does losing every Psi-Corps Trooper [Enable Yuri Dead,
--     Yuri's are Dead].
--
-- Houses: the original gives Yuri's troops their own player-controlled house (Africans), allied to the player's
-- Confederation; what they mind-control or capture becomes Africans' and [Captured Barracks]/[Battle Lab
-- Captured] hand the buildings to Confederation. Here the Psi-Corps belong to the player directly, so captures
-- land with the player at once. [Yuri's are Dead] counts every Africans unit; mind-controlled units are freed
-- when their Yuri dies, so counting the Yuris is the same condition.
-- The Radar Tower [Spot Radar] stands outside the playable area in the original too (a hidden radar for the
-- player); it is handed over all the same.
--
-- Not ported: [Clear Starting Shroud] and [Yuri Drop Hard] (disabled, never enabled); [Switch Power House]
-- ("Change House" with nothing attached) and [SEALs Killed] (attached to nothing) never fire; [Make Spy Team]
-- recruits a Spy the Germans don't have; [Flip Tab] (sidebar tab) and the input lock of [Lock Input]/[Unlock
-- Input] have no Lua equivalent. No [AITriggerTypes] (IgnoreGlobalAITriggers=yes).

-- Seconds after the start for the timed triggers ("Elapsed Scenario Time").
Schedule = {
	YuriDrop = 30, PresArrives = 35, IfvPatrol = 60, Unlock = 65, NorthPatrol = 75, Civilians = 90, Hint = 93,
	YuriDeadCheck = 100, Objective = 105, PingBases = 150, PingAgain = 180, Remind1 = 300, Remind2 = 360,
	UseUSRepeat = 140, FreeIFVs = 20
}

-- [Yuri Drop] (Normal/Hard) and [Yuri Drop - Easy]; [Yuri Drop Hard] is disabled and never enabled.
YuriDropSize = { easy = 3, normal = 2, hard = 2 }

-- [General] CampaignMoneyDeltaEasy/Hard.
MoneyDelta = { easy = 2000, normal = 0, hard = -2000 }

-- Original labels used by this mission (the importer exports exactly the quoted names it finds):
-- "MISSION:Sov09a" "MISSION:Sov09b" "MISSION:Sov09c" "MISSION:SOV09d" "MISSION:Objective1" "MISSION:ALL01q"
-- "EVA_EstablishBattlefieldControl" "EVA_BattlefieldControlOnline" "EVA_CriticalUnitLost"
-- "EVA_NewConstructionOptions"
-- "_Amb_Traffic" "_Amb_UrbanMurmur1" "_Amb_UrbanMurmur2" "_Amb_BirdsPark" "_Amb_BirdsTemperate1"

WorldLoaded = function()
	Latin = Player.GetPlayer("Confederation")
	America = Player.GetPlayer("Americans")
	Alliance = Player.GetPlayer("Alliance")
	French = Player.GetPlayer("French")
	Texans = Player.GetPlayer("Germans")
	British = Player.GetPlayer("British")
	SecretService = Player.GetPlayer("GDI")
	Russians = Player.GetPlayer("Russians")
	Neutral = Player.GetPlayer("Neutral")

	RA2.InitPlayer(Latin)
	Difficulty = Difficulty or "normal"
	Latin.Cash = math.max(0, Latin.Cash + (MoneyDelta[Difficulty] or 0))

	PresObjective = Latin.AddPrimaryObjective(RA2.Text("MISSION:Sov09a"))
	RA2.FocusCamera(RA2.WPos(99))

	SetupIntro()
	SetupPresident()
	SetupAmerica()
	SetupOutpost()
	SetupHints()
	SetupCivilians()
	SetupAmbience()
	SetupFailure()
end

-- [Lock Input], [Reveal All], [Initial Drop], [Yuri Drop], [Scroll Camera], [Unlock Input], [Spot Radar]
SetupIntro = function()
	RA2.Speech("EVA_EstablishBattlefieldControl")
	Actor.Create("sov09.revealmap", true, { Owner = Latin, Location = RA2.WP(99) })

	-- Drop Group 1-3 ("patrol to A"): they land by the base and charge its centre.
	local drops = {
		{ 34, { "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2" } }, { 34, { "e2", "e2", "e2", "e2", "e2", "e2", "e2" } },
		{ 36, { "shk", "shk", "shk", "shk", "shk" } },
		{ 35, { "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2" } }, { 35, { "e2", "e2", "e2", "e2", "e2", "e2", "e2" } }
	}
	Utils.Do(drops, function(d)
		RA2.Paradrop(Russians, d[2], RA2.WP(d[1]), function(u)
			ParatroopersLanded = (ParatroopersLanded or 0) + 1
			if not u.IsDead then u.AttackMove(RA2.WP(0), 2) end
		end)
	end)

	PsiCorps = { }
	Trigger.AfterDelay(DateTime.Seconds(Schedule.YuriDrop), function()
		local yuris = { }
		for i = 1, YuriDropSize[Difficulty] or 2 do yuris[i] = "yuri" end
		RA2.Paradrop(Latin, yuris, RA2.WP(37), function(u)
			PsiCorps[#PsiCorps + 1] = u
		end)
	end)

	Trigger.AfterDelay(DateTime.Seconds(Schedule.PresArrives), function()
		Camera.Position = RA2.WPos(37)
	end)

	Trigger.AfterDelay(DateTime.Seconds(Schedule.Unlock), function()
		Unlocked = true
		-- [Text - Use US Remind] repeats until one of America's soldiers is turned.
		RA2.Every(Schedule.UseUSRepeat, function() RA2.Message("MISSION:Sov09b") end, function()
			return USRemindOff or PresCaptured
		end)

		RadarTower = RA2.Tagged("Spot Radar")[1]
		if RadarTower and not RadarTower.IsDead then
			RadarTower.Owner = Latin
		end
		RA2.Message("MISSION:ALL01q")
		RA2.Speech("EVA_BattlefieldControlOnline")
	end)
end

-- [create Pres Guards], [President Movie], [Pres is Captured], [Pres is Dead], ally triggers
SetupPresident = function()
	Trigger.AfterDelay(DateTime.Seconds(Schedule.PresArrives), function()
		RA2.RadarMovie("s09_p01e.bik")

		President = Actor.Create("pres", true, { Owner = French, Location = RA2.WP(61) })
		Bodyguards = { }
		Utils.Do({ 1, 2 }, function()
			local agent = Actor.Create("ssrv", true, { Owner = SecretService, Location = RA2.WP(61) })
			agent.AttackMove(RA2.WP(62), 2)
			Bodyguards[#Bodyguards + 1] = agent
		end)

		-- "President Script": to wp 62, wait, to wp 71, wait, back, and so on.
		local spots = { 62, 71 }
		local leg = 0
		local pace
		pace = function()
			if President.IsDead or President.Owner ~= French then return end
			leg = leg + 1
			President.Move(RA2.WP(spots[(leg - 1) % 2 + 1]), 1)
			Trigger.AfterDelay(DateTime.Seconds(30), pace)
		end
		pace()

		-- Mind control hands him over before his own side opens fire on him: a hit on a President who already
		-- changed sides counts as the capture (the watch below polls every few ticks).
		Trigger.OnDamaged(President, function(self, attacker)
			if PresCaptured or PresHurt then return end
			if self.Owner == Latin then return PresidentCaptured() end
			if not self.IsDead and self.Health >= self.MaxHealth then return end
			PresidentHurt(attacker)
		end)
		Trigger.OnKilled(President, function(self)
			if PresCaptured or PresHurt then return end
			if self.Owner == Latin then return PresidentCaptured() end
			PresidentHurt()
		end)

		local watch
		watch = function()
			if PresCaptured or PresHurt or President.IsDead then return end
			if President.Owner == Latin then
				PresidentCaptured()
				return
			end
			Trigger.AfterDelay(5, watch)
		end
		watch()
	end)
end

PresidentCaptured = function()
	if PresCaptured then return end
	PresCaptured = true
	RA2.Message("MISSION:Objective1")
	-- [Ally Americans], [Allly Latin], [Ally British], [Ally Germans]: "Make ally" -> they stand down.
	CeaseFire({ America, Alliance, British, Texans, SecretService, French })
	Trigger.AfterDelay(DateTime.Seconds(2), function()
		Latin.MarkCompletedObjective(PresObjective)
	end)
end

PresidentHurt = function(attacker)
	if PresHurt or PresCaptured then return end
	PresHurt = true
	RA2.Speech("EVA_CriticalUnitLost")
	Trigger.AfterDelay(DateTime.Seconds(2), function()
		Latin.MarkFailedObjective(PresObjective)
	end)
end

-- "Make ally": the house's units stop and hold their fire.
CeaseFire = function(players)
	Utils.Do(players, function(p)
		Utils.Do(p.GetActors(), function(a)
			if a.IsDead then return end
			if a.HasProperty("Stop") then a.Stop() end
			if a.HasProperty("Stance") then a.Stance = "HoldFire" end
		end)
	end)
	Utils.Do(Latin.GetActors(), function(a)
		if not a.IsDead and a.HasProperty("Stance") then
			a.Stance = "HoldFire"
			if a.HasProperty("Hunt") then a.Stop() end
		end
	end)
end

Cells = function(waypoints)
	local cells = { }
	Utils.Do(waypoints, function(n) cells[#cells + 1] = RA2.WP(n) end)
	return cells
end

-- A looping "Patrol" script over waypoints.
PatrolLoop = function(units, waypoints, wait)
	local cells = Cells(waypoints)
	Utils.Do(units, function(u)
		if not u.IsDead then u.Patrol(cells, true, wait or 0) end
	end)
end

-- [Wall Patrol Teams], [SEAL Power Plant], [Southern Patrol], [ifv patrol], [create patrol IFV], [Create IFV
-- Free Teams], [Reactive Defense], [Player in Base]
SetupAmerica = function()
	PatrolLoop(Reinforcements.Reinforce(America, { "dog", "dog", "e1" }, { RA2.WP(26) }), { 26, 27 })
	PatrolLoop(Reinforcements.Reinforce(America, { "dog", "dog", "e1" }, { RA2.WP(28) }), { 28, 29 })
	PatrolLoop(Reinforcements.Reinforce(America, { "ghost" }, { RA2.WP(30) }), { 30, 31 })

	-- "Create Team" recruits the IFV already out on the road.
	local southIFV = Map.NamedActor("Unit20") or America.GetActorsByType("fv")[1]
	if southIFV then PatrolLoop({ southIFV }, { 14, 15, 14, 17, 14, 16 }) end

	Trigger.AfterDelay(DateTime.Seconds(Schedule.IfvPatrol), function()
		PatrolLoop(Reinforcements.Reinforce(America, { "fv" }, { RA2.WP(24) }), { 24, 25 })
	end)
	if Difficulty ~= "easy" then
		Trigger.AfterDelay(DateTime.Seconds(Schedule.NorthPatrol), function()
			PatrolLoop(Reinforcements.Reinforce(America, { "fv" }, { RA2.WP(7) }), { 18, 7, 8, 7, 20, 7 })
		end)
	end

	-- "2nd Patrol": an IFV that is free again (no longer mind-controlled) unloads and patrols the town.
	RA2.Every(Schedule.FreeIFVs, function()
		Utils.Do(America.GetActorsByType("fv"), function(ifv)
			if ifv.IsDead or not ifv.IsIdle then return end
			FreedIFVs = (FreedIFVs or 0) + 1
			if ifv.HasProperty("UnloadPassengers") and ifv.PassengerCount > 0 then ifv.UnloadPassengers() end
			ifv.Patrol(Cells({ 49, 50, 51, 52 }), true, DateTime.Seconds(15))
		end)
	end, function() return PresCaptured end)

	-- [Reactive Defense]: Yuri's troops strike an American unit -> "Northern Defenders" (the Grizzlies).
	OnStruck(function() return America.GetActors() end, function()
		DefendersSent = true
		Utils.Do(America.GetActorsByType("mtnk"), function(t)
			if t.IsDead then return end
			t.Stop()
			t.AttackMove(RA2.WP(14), 2)
		end)
	end)

	RA2.OnCellTag("Player in Base", function()
		if PresCaptured then return end
		BaseAlerted = true
		Utils.Do(America.GetActors(), function(a)
			if not a.IsDead and a.HasProperty("Hunt") then
				a.Stop()
				a.Hunt()
			end
		end)
	end)
end

-- fn() once when the player's forces damage or take over (mind control, capture) one of the actors
-- ("Attacked by (house)" Africans). `actors` is a list, or a function returning the current members (new
-- ones are picked up every second).
OnStruck = function(actors, fn)
	local done = false
	local known = { }
	local fire = function()
		if done then return end
		done = true
		fn()
	end
	local watch
	watch = function()
		if done then return end
		local current = type(actors) == "function" and actors() or actors
		Utils.Do(current, function(a)
			local key = tostring(a)
			if known[key] or a.IsDead or not a.HasProperty("Health") then return end
			known[key] = a
			Trigger.OnDamaged(a, function(self, attacker)
				if attacker and not attacker.IsDead and attacker.Owner == Latin then fire() end
			end)
		end)
		for _, a in pairs(known) do
			if not a.IsDead and a.Owner == Latin then
				fire()
				return
			end
		end
		Trigger.AfterDelay(DateTime.Seconds(1), watch)
	end
	watch()
end

-- [Easy - Extra Engineer], [Captured Barracks], [Battle Lab Captured], [text hint - 2], [Airport Captured],
-- [Txt Disable US Remind]
SetupOutpost = function()
	ExtraEngineer = Reinforcements.Reinforce(British, { "engineer" }, { RA2.WP(53) })[1]

	Barracks = RA2.Tagged("Captured Barracks")[1]
	Lab = RA2.Tagged("Battle Lab Captured")[1]
	Airport = Alliance.GetActorsByType("caairp")[1]

	RA2.OnOwned({ "gapile" }, function()
		RA2.OnOwned({ "gatech" }, function()
			SpyHint = true
			RA2.Message("MISSION:SOV09d")
		end)
	end)
	RA2.OnOwned({ "caairp" }, function()
		AirportTaken = true
		RA2.Speech("EVA_NewConstructionOptions")
	end)

	OnStruck(RA2.Tagged("Txt Disable US Remind"), function()
		USRemindOff = true
	end)
end

-- [Text - Hint1], [Text - Obj1], [Text Object 1 Remind], [Reminder], [Ping Bases], [Ping Again],
-- [Crate BD-BI], [Alamo Destroyed]
SetupHints = function()
	Trigger.AfterDelay(DateTime.Seconds(Schedule.Hint), function() RA2.Message("MISSION:Sov09b") end)
	Trigger.AfterDelay(DateTime.Seconds(Schedule.Objective), function()
		ObjectiveAnnounced = true
		if PresCaptured then return end
		RA2.Message("MISSION:Sov09a")
		RA2.Ping(0, HSLColor.Red)
	end)
	Utils.Do({ Schedule.Remind1, Schedule.Remind2 }, function(t)
		Trigger.AfterDelay(DateTime.Seconds(t), function()
			if not PresCaptured then RA2.Message("MISSION:Sov09a") end
		end)
	end)

	if Difficulty ~= "hard" then
		Utils.Do({ Schedule.PingBases, Schedule.PingAgain }, function(t)
			Trigger.AfterDelay(DateTime.Seconds(t), function()
				BasesPinged = (BasesPinged or 0) + 1
				RA2.Ping(23, HSLColor.Red)
				RA2.Ping(33, HSLColor.Red)
				RA2.Message("MISSION:Sov09c")
			end)
		end)
	end

	local crates = {
		{ "Crate BD", "crate", 55 }, { "Crate BE", "crate", 56 }, { "Crate BF", "crate", 57 },
		{ "Crate BG", "crate.armor", 58 }, { "Crate BH", "crate.firepower", 59 }, { "Crate BI", "crate.veteran", 60 }
	}
	Utils.Do(crates, function(c)
		Utils.Do(RA2.Tagged(c[1]), function(truck)
			Trigger.OnKilled(truck, function()
				Actor.Create(c[2], true, { Owner = Neutral, Location = RA2.WP(c[3]) })
			end)
		end)
	end)

	Utils.Do(RA2.Tagged("Alamo Destroyed"), function(alamo)
		Trigger.OnKilled(alamo, function()
			AlamoDown = true
			Utils.Do(Texans.GetActors(), function(a)
				if not a.IsDead and a.HasProperty("Hunt") then
					a.Stop()
					a.Hunt()
				end
			end)
		end)
	end)
end

-- [Create Civies]: Texans stroll between waypoints (the team recruits the nearest civilians of its types).
SetupCivilians = function()
	local teams = {
		{ Types = { "civa" }, From = 72, Route = { 74, 75 } },
		{ Types = { "civb" }, From = 74, Route = { 74, 75 } },
		{ Types = { "civc", "civ1" }, From = 50, Route = { 50, 76, 77 } },
		{ Types = { "civa", "civ1" }, From = 78, Route = { 78, 19 } }
	}
	Trigger.AfterDelay(DateTime.Seconds(Schedule.Civilians), function()
		local taken = { }
		Utils.Do(teams, function(team)
			local members = { }
			Utils.Do(team.Types, function(type)
				local best, bestDistance
				Utils.Do(Texans.GetActorsByType(type), function(c)
					if c.IsDead or taken[tostring(c)] then return end
					local from = RA2.WP(team.From)
					local d = math.abs(c.Location.X - from.X) + math.abs(c.Location.Y - from.Y)
					if not best or d < bestDistance then best, bestDistance = c, d end
				end)
				if best then
					taken[tostring(best)] = true
					members[#members + 1] = best
				end
			end)
			CivilianWalkers = (CivilianWalkers or 0) + #members
			PatrolLoop(members, team.Route, DateTime.Seconds(5))
		end)
	end)
end

-- [Ambient Sounds], [Ambient Birds]
SetupAmbience = function()
	local sounds = {
		{ "_Amb_Traffic", 44 }, { "_Amb_UrbanMurmur1", 45 }, { "_Amb_UrbanMurmur2", 46 }, { "_Amb_Traffic", 47 },
		{ "_Amb_Traffic", 28 }, { "_Amb_UrbanMurmur2", 68 }, { "_Amb_UrbanMurmur2", 18 }, { "_Amb_UrbanMurmur2", 12 },
		{ "_Amb_UrbanMurmur2", 17 }, { "_Amb_UrbanMurmur2", 16 }, { "_Amb_UrbanMurmur1", 69 },
		{ "_Amb_BirdsPark", 26 }, { "_Amb_BirdsTemperate1", 63 }, { "_Amb_BirdsPark", 64 }, { "_Amb_BirdsTemperate1", 65 },
		{ "_Amb_BirdsPark", 66 }, { "_Amb_BirdsPark", 67 }, { "_Amb_BirdsTemperate1", 70 }
	}
	Utils.Do(sounds, function(s) RA2.Ambient(s[1], s[2]) end)
end

-- [Enable Yuri Dead], [Yuri's are Dead]: without a Psi-Corps Trooper nobody can take the President (the units
-- they controlled are freed when they die, so the Yuris are all of the original's Africans house).
SetupFailure = function()
	Trigger.AfterDelay(DateTime.Seconds(Schedule.YuriDeadCheck), function()
		local check
		check = function()
			if PresCaptured or PresHurt then return end
			if #Latin.GetActorsByType("yuri") == 0 then
				PsiCorpsLost = true
				Latin.MarkFailedObjective(PresObjective)
				return
			end
			Trigger.AfterDelay(DateTime.Seconds(2), check)
		end
		check()
	end)
end
