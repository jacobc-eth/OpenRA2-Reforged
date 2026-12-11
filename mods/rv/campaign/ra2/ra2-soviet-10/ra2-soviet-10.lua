--[[
   Copyright (c) The OpenRA Developers and Contributors
   This file is part of OpenRA, which is free software. It is made
   available to you under the terms of the GNU General Public License
   as published by the Free Software Foundation, either version 3 of
   the License, or (at your option) any later version. For more
   information, see COPYING.
]]

-- Red Alert 2, Soviet mission 10: "Operation: Weathered Alliance" (Florida Keys).
-- A Lua re-implementation of the original map triggers (SOV10T.MAP). Map, briefing, text and speech are
-- converted from the player's own game files at startup; see ra2-campaign.lua and campaign/ra2/missions.yaml.
--
-- Flow (original trigger names in brackets):
--  1. Two Amphibious Transports land the MCV, Conscripts, an Engineer and two Rhinos on the beach
--     [West Trans Arrives, East Trans Arrives, Reveal LZ, Lock Input]. Sofia shows the Allied Battle Lab and
--     the landing spot [Camera Move 1, Zofia 1-3, Zofia 1/2 Map (Return), Zofia 3 Online].
--  2. Objective 1 once ashore: capture the Battle Lab with an Engineer [Landed, Objective 1,
--     Reminder1_Capture BL]. Damaging it warns [BL Damaged]; destroying it fails the mission [BL Destroyed].
--  3. The Allies: the beach base starts its AI at 5:00 or when attacked, sending its Grizzlies and fleet
--     [BG1 Delayed Startup, Allied 1 Counter Attack]; the inland base also starts at 5:00 (its trigger is
--     enabled from the start, so the counter-attack's "Enable Trigger" changes nothing) or when attacked [BG2
--     Delayed Startup, Allied 2 Counter Attack]; the Weather Control base starts when found [Bad Guy 3
--     Startup]. AI teams by difficulty [AITriggerTypes]. On Normal/Hard landing craft, Rocketeers and
--     Intruders harass the beachhead [1 Landing Craft_5 GIs ... 4 Intruders] and Intruders go for a Nuclear
--     Missile Silo [Kill the Nuke!, Nuke Buster AI Team].
--  4. Bonuses: a stranded Dreadnought and a Psi-Corps Trooper join when found [Bonus Ship, Bonus Psy Corps];
--     the beach hotel hides a crate [Beach Hotel Bonus]; the first Giant Squid gets a radar clip [Squid
--     Intro].
--  5. Capturing the lab reveals the Weather Control Device: Objective 2, destroy it [BL Captured, Zofia 4,
--     Camera to WCD, Reminder2_Nuke BL]. A 5-minute "Weather Storm" countdown runs [WCD_Timer_fake, Weather
--     Control Device]; when it ends lightning strikes, the device comes online for the Weather Control base
--     and its fleet attacks [WCD_Attack_fake, WCD_Enabled_real, Turn On, Zofia 5].
--  6. Destroying or capturing the device wins [WCD Destroyed, WCD Captured, Winner]. The original only shows
--     the device's island once the lab is taken ("Resize Player View"); the converter opens the whole area
--     from the start, so the device can be destroyed first, which wins at once like the original's trigger.
--  Losing everything fails the mission [Player Dead, _Lose Condition, Loser].
--
-- Not ported: [Unlock Input]/[Lock Input]/[Faster Unlock Input] (input lock), [Cheer] (cheer animation), the
-- sidebar tab and cameo flash of [Squid Intro], [Winner Bonus] (sets campaign global 7; OpenRA's mission
-- chain has no campaign globals) and "Production Begins" for BadGuy1 at the start (base upkeep; its teams start with
-- the AI triggers). [BG3 Attacked] is attached to nothing. [AITriggerTypes] "Timed Attack" (its Timer Team
-- has no house) and "2 Intruders" (needs a Soviet War Factory BadGuy2 never owns) can never fire.

-- Seconds for the timed triggers.
Schedule = {
	CameraMove = 7, Sofia1 = 8, Sofia1Map = 18, Sofia1Return = 28, Sofia2 = 30, Sofia2Map = 37, Sofia3 = 39,
	Sofia2Return = 54, Online = 57, ObjectiveDelay = 2, Reminder = 100,
	BG1Startup = 300, BG2Startup = 300,
	Harass1 = 200, Harass2 = 100, Harass3 = 100, Harass4 = 100, Harass5 = 120,
	Sofia4 = 3, CameraToWCD = 3, TimerDelay = 10, StormTimer = 300, StormMovie = 275, PowerOn = 5, Zofia5 = 45,
	WinDelay = 5, LoseDelay = 3
}

-- [General] CampaignMoneyDeltaEasy/Hard.
MoneyDelta = { easy = 5000, normal = 0, hard = -5000 }

-- The AI bases' teams [AITriggerTypes]: seconds between new teams and how many teams each base keeps in the
-- field (RA2's AI ran one team per trigger at a time).
TeamInterval = { easy = 90, normal = 60, hard = 40 }
MaxTeams = { easy = 2, normal = 3, hard = 4 }

-- Once the Weather Control Device is online its base uses it on the player like any RA2 AI with a superweapon,
-- whenever it has recharged ([LightningStormSpecial] RechargeTime=10 minutes on every difficulty).
StormInterval = { easy = 600, normal = 600, hard = 600 }

-- Original labels used by this mission (the importer exports exactly the quoted names it finds):
-- "MISSION:Sov10a" "MISSION:Sov10c" "MISSION:Sov10d" "MISSION:Objective1" "MISSION:Objective2" "Name:Storm"
-- "Mis_S10_Sofia1" "Mis_S10_Sofia2" "Mis_S10_Sofia3" "Mis_S10_Sofia4" "Mis_S10_Yuri"
-- "EVA_EstablishBattlefieldControl" "EVA_BattlefieldControlOnline"
-- "CameraSwitch" "Bonus" "GenSovWaterSelect" "CivAllFear" "NukeSiren"
-- "_Amb_OceanHeavy" "_Amb_BirdsBeach" "_Amb_OceanLight"

WorldLoaded = function()
	USSR = Player.GetPlayer("Player")
	BG1 = Player.GetPlayer("BadGuy1")
	BG2 = Player.GetPlayer("BadGuy2")
	BG3 = Player.GetPlayer("BadGuy3")
	Civilians = Player.GetPlayer("Civilian1")
	WeatherHouse = Player.GetPlayer("Other3")
	Neutral = Player.GetPlayer("Neutral")

	RA2.InitPlayer(USSR)
	Difficulty = Difficulty or "normal"
	USSR.Cash = math.max(0, USSR.Cash + (MoneyDelta[Difficulty] or 0))

	BattleLab = RA2.Tagged("BL Captured")[1]
	WCD = RA2.Tagged("WCD Destroyed")[1]
	RA2.FocusCamera(RA2.WPos(98))

	SetupLanding()
	SetupIntro()
	SetupBattleLab()
	SetupAllies()
	SetupHarassment()
	SetupBonuses()
	SetupAmbience()
	SetupFailure()
end

-- "Discovered by player": RV actors carry no AnnounceOnSeen, so Trigger.OnDiscovered never fires. Approximate
-- the shroud reveal: fn(actor) once when one of the player's units or buildings comes within `range` cells of
-- any of the actors (sight ranges are 5-10 cells).
OnSeen = function(actors, fn, range)
	range = range or 8
	local check
	check = function()
		local targets = Utils.Where(actors, function(a) return not a.IsDead and a.IsInWorld end)
		if #targets == 0 then return end
		local seers = Utils.Where(USSR.GetActors(), function(a) return not a.IsDead and a.IsInWorld and a.HasProperty("Location") end)
		for _, t in ipairs(targets) do
			for _, s in ipairs(seers) do
				if math.abs(s.Location.X - t.Location.X) <= range and math.abs(s.Location.Y - t.Location.Y) <= range then
					fn(t)
					return
				end
			end
		end
		Trigger.AfterDelay(DateTime.Seconds(1), check)
	end
	check()
end

-- [West Trans Arrives], [East Trans Arrives], [Reveal LZ]
SetupLanding = function()
	RA2.Speech("EVA_EstablishBattlefieldControl")
	Utils.Do({ 0, 36, 37, 18, 17 }, function(n) RA2.Reveal(n) end)

	local land = function(cargo, path)
		local cells = { }
		Utils.Do(path, function(n) cells[#cells + 1] = RA2.WP(n) end)
		local result = Reinforcements.ReinforceWithTransport(USSR, "sapc", cargo, cells, nil)
		LandingParty = LandingParty or { }
		Utils.Do(result[2] or { }, function(u) LandingParty[#LandingParty + 1] = u end)
		Transports = Transports or { }
		Transports[#Transports + 1] = result[1]
	end
	-- West Trans Lands: G -> B, Y, Z, AA -> F, unload. East Trans Lands: H -> X, AB, AC, AD -> I, unload.
	land({ "smcv", "e2", "e2", "e2", "e2", "engineer" }, { 6, 1, 24, 25, 26, 5 })
	land({ "htnk", "htnk" }, { 7, 23, 27, 28, 29, 8 })
end

-- [Camera Move 1], [Zofia 1-3], [Zofia 1/2 Map], [Zofia 1/2 Map Return], [Zofia 3 Online]
SetupIntro = function()
	local at = function(t, fn) Trigger.AfterDelay(DateTime.Seconds(t), fn) end
	local jump = function(n)
		Camera.Position = RA2.WPos(n)
		RA2.Sound("CameraSwitch")
	end

	at(Schedule.CameraMove, function() Camera.Position = RA2.WPos(41) end)
	at(Schedule.Sofia1, function() RA2.Speech("Mis_S10_Sofia1") end)
	at(Schedule.Sofia1Map, function()
		jump(40)
		RA2.Reveal(40)
		RA2.Ping(40, HSLColor.Red)
	end)
	at(Schedule.Sofia1Return, function() jump(42) end)
	at(Schedule.Sofia2, function()
		RA2.Speech("Mis_S10_Sofia2")
		RA2.Ping(2)
		RA2.Reveal(2)
	end)
	at(Schedule.Sofia2Map, function() jump(2) end)
	at(Schedule.Sofia3, function() RA2.Speech("Mis_S10_Sofia3") end)
	at(Schedule.Sofia2Return, function() jump(4) end)
	at(Schedule.Online, function() RA2.Speech("EVA_BattlefieldControlOnline") end)
end

-- [Landed], [Objective 1], [Reminder1_Capture BL], [BL Damaged], [BL Destroyed], [BL Captured], [Zofia 4],
-- [Camera to WCD], [Reminder2_Nuke BL]
SetupBattleLab = function()
	local announce = function()
		if LabObjectiveAnnounced then return end
		LabObjectiveAnnounced = true
		Trigger.AfterDelay(DateTime.Seconds(Schedule.ObjectiveDelay), function()
			LabObjective = LabObjective or USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov10a"))
			if LabCaptured then return end
			RA2.Message("MISSION:Sov10a")
			RA2.Every(Schedule.Reminder, function()
				RA2.Message("MISSION:Sov10a")
				RA2.Ping(40, HSLColor.Red)
			end, function() return LabCaptured or LabLost end)
		end)
	end
	RA2.OnCellTag("Landed", announce)

	if not BattleLab then return end

	Trigger.OnDamaged(BattleLab, function(self, attacker)
		if LabWarned or LabCaptured then return end
		LabWarned = true
		RA2.Message("MISSION:Sov10d", HSLColor.Red)
		RA2.Sound("NukeSiren")
	end)

	Trigger.OnKilled(BattleLab, function()
		if LabCaptured or WinScheduled then return end
		LabLost = true
		LabObjective = LabObjective or USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov10a"))
		Trigger.AfterDelay(DateTime.Seconds(Schedule.LoseDelay), function() USSR.MarkFailedObjective(LabObjective) end)
	end)

	-- An Engineer captures the lab ("Entered by" the player); poll the owner, however it changed hands.
	local watch
	watch = function()
		if BattleLab.IsDead or LabCaptured then return end
		if BattleLab.Owner == USSR then
			LabTaken()
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(1), watch)
	end
	watch()
end

LabTaken = function()
	LabCaptured = true
	LabObjective = LabObjective or USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov10a"))
	-- Objective 2 first: completing the only primary objective would end the mission.
	WCDObjective = WCDObjective or USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov10c"))
	USSR.MarkCompletedObjective(LabObjective)
	RA2.Message("MISSION:Objective1")
	RA2.Ping(15, HSLColor.Red)
	RA2.Reveal(15, "camera.10c0")

	Trigger.AfterDelay(DateTime.Seconds(Schedule.Sofia4), function()
		RA2.Speech("Mis_S10_Sofia4")
		Trigger.AfterDelay(DateTime.Seconds(Schedule.CameraToWCD), function()
			Camera.Position = RA2.WPos(15)
			RA2.Sound("CameraSwitch")
			Trigger.AfterDelay(DateTime.Seconds(Schedule.TimerDelay), StartStormTimer)
		end)
	end)

	RA2.Every(Schedule.Reminder, function()
		RA2.Message("MISSION:Sov10c")
		RA2.Ping(15, HSLColor.Red)
	end, function() return WCDDown end)

	-- The device may already be gone.
	if WCDDown or (WCD and WCD.IsDead) then
		WCDGone()
	end
end

-- [WCD_Timer_fake], [Weather Control Device], [WCD_Attack_fake], [WCD_Enabled_real], [Turn On], [Zofia 5]
StartStormTimer = function()
	if WCDDown then return end
	StormTimerRunning = true
	local ends = DateTime.GameTime + DateTime.Seconds(Schedule.StormTimer)
	local label = RA2.Text("Name:Storm")
	local tick
	tick = function()
		if WCDDown then
			UserInterface.SetMissionText("")
			return
		end
		local left = math.max(0, ends - DateTime.GameTime)
		UserInterface.SetMissionText(label .. ": " .. Utils.FormatTime(left), HSLColor.Red)
		if left > 0 then
			Trigger.AfterDelay(DateTime.Seconds(1), tick)
			return
		end
		UserInterface.SetMissionText("")
		StormTimerRunning = false
		StormBreaks()
	end
	tick()

	Trigger.AfterDelay(DateTime.Seconds(Schedule.StormMovie), function()
		if not WCDDown then RA2.RadarMovie("s10_p02e.bik") end
	end)
end

-- One Weather Control bolt on a cell.
Bolt = function(cell)
	local dummy = Actor.Create("sov10.lightning", true, { Owner = WeatherHouse, Location = cell })
	Trigger.AfterDelay(1, function() if not dummy.IsDead then dummy.Kill() end end)
end

-- A Lightning Storm: bolts around a cell for a while.
LightningStorm = function(center)
	Storms = (Storms or 0) + 1
	for i = 0, 24 do
		Trigger.AfterDelay(DateTime.Seconds(1) + i * 15, function()
			Bolt(CPos.New(center.X + Utils.RandomInteger(-5, 6), center.Y + Utils.RandomInteger(-5, 6)))
		end)
	end
end

StormBreaks = function()
	StormBroke = true
	LightningStorm(RA2.WP(93))
	Utils.Do({ 32, 16, 60, 81 }, function(n) Bolt(RA2.WP(n)) end)

	Trigger.AfterDelay(DateTime.Seconds(Schedule.PowerOn), function()
		if WCDDown or not WCD or WCD.IsDead then return end
		WCD.Owner = BG3
		WCDOnline = true
		-- Its new owner strikes the player's base whenever the device has recharged.
		RA2.Every(StormInterval[Difficulty], function()
			local targets = Utils.Where(USSR.GetActors(), function(a)
				return not a.IsDead and a.IsInWorld and a.HasProperty("StartBuildingRepairs")
			end)
			if #targets > 0 then LightningStorm(Utils.Random(targets).Location) end
		end, function() return WCDDown or WCD.IsDead or WCD.Owner ~= BG3 end)
	end)

	Trigger.AfterDelay(DateTime.Seconds(Schedule.Zofia5), function()
		if WCDDown then return end
		StartBG3()
	end)
end

-- [WCD Destroyed], [WCD Captured], [Winner Bonus], [Winner]
SetupWCD = function()
	if not WCD then return end
	Trigger.OnKilled(WCD, WCDGone)
	local watch
	watch = function()
		if WCD.IsDead or WCDDown then return end
		if WCD.Owner == USSR then
			WCDCapturedByPlayer = true
			WCDGone()
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(1), watch)
	end
	watch()
end

WCDGone = function()
	WCDDown = true
	if WinScheduled or LabLost or PlayerWiped then return end
	WinScheduled = true
	UserInterface.SetMissionText("")
	RA2.Message("MISSION:Objective2")
	-- [WCD Destroyed] enables [Winner] whether or not the lab was taken.
	WCDObjective = WCDObjective or USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov10c"))
	LabObjective = LabObjective or USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov10a"))
	Trigger.AfterDelay(DateTime.Seconds(Schedule.WinDelay), function()
		USSR.MarkCompletedObjective(WCDObjective)
		if not USSR.IsObjectiveCompleted(LabObjective) then USSR.MarkCompletedObjective(LabObjective) end
	end)
end

InfantryTypes = { e2 = true, shk = true, engineer = true, dog = true, flakt = true, ivan = true, ptroop = true }

-- Target classes of the original team scripts ("Attack" quarry types) among the player's actors.
Quarry = {
	Any = function(a) return true end,
	Building = function(a) return a.HasProperty("StartBuildingRepairs") end,
	Infantry = function(a) return InfantryTypes[a.Type] == true end,
	Vehicle = function(a) return a.HasProperty("Move") and not InfantryTypes[a.Type] end,
	Power = function(a) return a.Type == "napowr" or a.Type == "nanrct" end,
	Type = function(t) return function(a) return a.Type == t end end
}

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

-- A team works through its quarry list like the original scripts: attack-move on the closest target of the
-- first class that exists, then the next, and finally hunt. `via` are waypoints to pass first.
TeamAttack = function(units, quarries, via)
	local alive = RA2.Alive(units)
	if #alive == 0 then return end
	Utils.Do(alive, function(u)
		Utils.Do(via or { }, function(n) u.AttackMove(RA2.WP(n), 3) end)
	end)
	local step
	step = function()
		alive = Utils.Where(RA2.Alive(units), function(u) return u.IsInWorld end)
		if #alive == 0 or WinScheduled then return end
		local target
		for _, q in ipairs(quarries) do
			target = Nearest(PlayerTargets(q), alive[1].Location)
			if target then break end
		end
		if not target then
			Utils.Do(alive, IdleHunt)
			return
		end
		GiveVision(alive[1].Owner, target)
		Utils.Do(alive, function(u)
			if not u.IsIdle then return end
			if u.HasProperty("Attack") then
				u.Attack(target, true, true)
			elseif u.HasProperty("Hunt") then
				u.Hunt()
			end
		end)
		Trigger.AfterDelay(DateTime.Seconds(5), step)
	end
	step()
end

-- Computer players can't Attack() what they can't see: a short-lived camera on the target, renewed while
-- the team keeps after it.
GiveVision = function(owner, target)
	if target.IsDead or not target.IsInWorld then return end
	local camera = Actor.Create("camera.6c0", true, { Owner = owner, Location = target.Location })
	Trigger.AfterDelay(DateTime.Seconds(6), function()
		if not camera.IsDead then camera.Destroy() end
	end)
end

TeamGuard = function(units, cell)
	Utils.Do(RA2.Alive(units), function(u) u.AttackMove(cell, 3) end)
end

TeamPatrol = function(units, waypoints)
	local cells = { }
	Utils.Do(waypoints, function(n) cells[#cells + 1] = RA2.WP(n) end)
	Utils.Do(RA2.Alive(units), function(u) u.Patrol(cells, true, DateTime.Seconds(5)) end)
end

FactoryFor = function(unitType)
	local kinds = {
		e1 = "gapile", ghost = "gapile", jumpjet = "gapile",
		mtnk = "gaweap", mgtk = "gaweap",
		orca = "gaairc",
		dest = "gayard", aegis = "gayard", dlph = "gayard", carrier = "gayard"
	}
	return kinds[unitType] or "gapile"
end

-- Runs a team's script: attack teams work through their quarries, guards hold the base, patrols patrol.
RunTeam = function(team, units, home)
	if team.Script == "guard" then
		TeamGuard(units, team.Home and RA2.WP(team.Home) or home)
	elseif team.Script == "patrol" then
		TeamPatrol(units, team.Route)
	else
		TeamAttack(units, team.Targets, team.Via)
	end
end

-- [AITriggerTypes]: a base keeps one of each of its base defence teams, and picks its attack teams by weight,
-- builds them at its own factories and sends them, up to MaxTeams at a time.
StartAI = function(owner, teams, home)
	AIStarted = AIStarted or { }
	if AIStarted[owner.InternalName] then return end
	AIStarted[owner.InternalName] = true
	Utils.Do(owner.GetActors(), function(a)
		if a.HasProperty("Stance") and a.HasProperty("Move") then a.Stance = "AttackAnything" end
	end)

	local fielded = { }
	local guards = { }
	local busy = false
	local lastTeam = -100000
	local build = function(team, onBuilt)
		busy = true
		RA2.BuildTeam(owner, team.Units, FactoryFor, function(units)
			busy = false
			if #units == 0 then return end
			AITeamsBuilt = (AITeamsBuilt or 0) + 1
			onBuilt(units)
			RunTeam(team, units, home)
		end, 240)
	end
	local tick
	tick = function()
		if WinScheduled then return end
		Trigger.AfterDelay(DateTime.Seconds(3), tick)
		if busy then return end
		if DateTime.GameTime - lastTeam < DateTime.Seconds(TeamInterval[Difficulty]) then return end

		-- Base defence teams ("Base Defense" scripts) are kept up first, one of each.
		for i, t in ipairs(teams) do
			if t.Script and t.Diff[Difficulty] and t.Cond() and #RA2.Alive(guards[i] or { }) == 0 then
				lastTeam = DateTime.GameTime
				build(t, function(units) guards[i] = units end)
				return
			end
		end

		fielded = Utils.Where(fielded, function(t) return #RA2.Alive(t) > 0 end)
		if #fielded >= MaxTeams[Difficulty] then return end

		local eligible = Utils.Where(teams, function(t) return not t.Script and t.Diff[Difficulty] and t.Cond() end)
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
		lastTeam = DateTime.GameTime
		build(team, function(units) fielded[#fielded + 1] = units end)
	end
	tick()
end

-- [BG1 Delayed Startup], [Allied 1 Counter Attack], [BG2 Delayed Startup], [Allied 2 Counter Attack],
-- [Bad Guy 3 Startup]. (BG3 Attacked is tagged to nothing, so it never fires in the original either.)
-- [Allied 1 Counter Attack] also enables [BG2 Delayed Startup], which is already enabled from the start.
SetupAllies = function()
	local all = { easy = true, normal = true, hard = true }
	local normalHard = { normal = true, hard = true }
	local owns = function(p, t) return function() return #p.GetActorsByType(t) > 0 end end
	local Q = Quarry

	local bg1Home = Map.NamedActor("Structure1038537") and Map.NamedActor("Structure1038537").Location or RA2.WP(40)
	local bg2Home = Map.NamedActor("Structure1038178") and Map.NamedActor("Structure1038178").Location or RA2.WP(40)
	local bg3Home = WCD and WCD.Location or RA2.WP(15)

	BG1Teams = {
		{ Name = "Allied Base Defense", Units = { "e1", "e1", "e1", "e1", "e1" }, Weight = 50, Diff = all, Cond = owns(BG1, "gapile"), Script = "guard" },
		{ Name = "AB1 Beach Defense", Units = { "e1", "e1", "e1" }, Weight = 50, Diff = all, Cond = owns(BG1, "gapile"), Script = "patrol", Route = { 32 } },
		{ Name = "Seal Attack", Units = { "ghost", "ghost" }, Weight = 70, Diff = all, Cond = owns(BG1, "gapile"), Targets = { Q.Power, Q.Any } },
		{ Name = "Rocketeer Attack", Units = { "jumpjet", "jumpjet", "jumpjet", "jumpjet" }, Weight = 70, Diff = all, Cond = owns(BG1, "gapile"), Via = { 39 }, Targets = { Q.Building, Q.Any } },
		{ Name = "BG1 Carrier Trigger", Units = { "carrier" }, Weight = 60, Diff = normalHard, Cond = owns(BG1, "gayard"), Targets = { Q.Any } },
		{ Name = "BG1 Destroyer Trigger", Units = { "dest", "dest" }, Weight = 60, Diff = all, Cond = owns(BG1, "gayard"), Via = { 39 }, Targets = { Q.Any } },
		{ Name = "BG1 Aegis Trigger", Units = { "aegis" }, Weight = 50, Diff = all, Cond = owns(BG1, "gayard"), Script = "guard", Home = 39 },
		{ Name = "BG1 Dolphin Trigger", Units = { "dlph" }, Weight = 50, Diff = all, Cond = owns(BG1, "gayard"), Targets = { Q.Any } }
	}
	BG2Teams = {
		{ Name = "Grizzly Tank Defense", Units = { "mtnk", "mtnk" }, Weight = 50, Diff = all, Cond = owns(BG2, "gaweap"), Script = "guard" },
		{ Name = "Mirage Tank Attack", Units = { "mgtk" }, Weight = 40, Diff = all, Cond = owns(BG2, "gaweap"), Script = "guard" },
		{ Name = "Rocketeer Attack BG2", Units = { "jumpjet", "jumpjet", "jumpjet", "jumpjet" }, Weight = 50, Diff = all, Cond = function() return #USSR.GetActorsByType("napowr") > 0 end, Via = { 39 }, Targets = { Q.Building, Q.Any } }
	}
	BG3Teams = {
		{ Name = "BG3 GI Team", Units = { "e1", "e1", "e1", "e1", "e1" }, Weight = 60, Diff = all, Cond = owns(BG3, "gapile"), Script = "guard" },
		{ Name = "BG3 Tank Team", Units = { "mtnk", "mtnk" }, Weight = 60, Diff = all, Cond = owns(BG3, "gaweap"), Script = "guard" },
		{ Name = "BG3 Intruder Team", Units = { "orca" }, Weight = 50, Diff = all, Cond = function() return true end, Targets = { Q.Building, Q.Infantry, Q.Vehicle, Q.Any } },
		{ Name = "BG3 Destroyer Trigger", Units = { "dest", "dest" }, Weight = 60, Diff = all, Cond = owns(BG3, "gayard"), Via = { 39 }, Targets = { Q.Any } },
		{ Name = "BG3 Carrier Trigger", Units = { "carrier" }, Weight = 50, Diff = normalHard, Cond = owns(BG3, "gayard"), Via = { 39 }, Targets = { Q.Building, Q.Any } },
		{ Name = "BG3 Dolphin Trigger", Units = { "dlph" }, Weight = 40, Diff = all, Cond = owns(BG3, "gayard"), Via = { 39 }, Targets = { Q.Any } },
		{ Name = "BG3 Aegis Trigger", Units = { "aegis" }, Weight = 40, Diff = all, Cond = owns(BG3, "gayard"), Script = "guard", Home = 39 },
		-- "Nuke Buster AI Team": condition "enemy owns <= 1 Nuclear Missile Silo" (always true as decoded), Normal/Hard.
		{ Name = "Nuke Buster AI Team", Units = { "orca", "orca", "orca", "orca" }, Weight = 60, Diff = normalHard, Cond = function() return #USSR.GetActorsByType("namisl") <= 1 end, Targets = { Q.Type("namisl"), Q.Building, Q.Any } }
	}
	StartBG1 = function()
		if BG1Started then return end
		BG1Started = true
		StartAI(BG1, BG1Teams, bg1Home)
	end
	StartBG2 = function()
		if BG2Started then return end
		BG2Started = true
		StartAI(BG2, BG2Teams, bg2Home)
	end

	Trigger.AfterDelay(DateTime.Seconds(Schedule.BG1Startup), StartBG1)
	Trigger.AfterDelay(DateTime.Seconds(Schedule.BG2Startup), StartBG2)

	local struck = function(actors, fn)
		local done = false
		Utils.Do(actors, function(a)
			if not a.HasProperty("Health") then return end
			Trigger.OnDamaged(a, function(self, attacker)
				if done or not attacker or attacker.IsDead then return end
				if attacker.Owner == USSR or attacker.Owner.IsAlliedWith(USSR) then
					done = true
					fn()
				end
			end)
		end)
	end

	struck(RA2.Tagged("Allied 1 Counter Attack"), function()
		BG1CounterAttack = true
		StartBG1()
		-- "Grizzly 4 Tank Defense" and "BG 1 Naval Team" recruit the base's tanks and fleet.
		local tanks = BG1.GetActorsByType("mtnk")
		Utils.Do(tanks, function(t) t.AttackMove(RA2.WP(33), 3) end)
		Trigger.AfterDelay(DateTime.Seconds(20), function() TeamAttack(tanks, { Quarry.Any }) end)
		TeamAttack(BG1.GetActorsByTypes({ "dlph", "aegis", "dest", "carrier" }), { Quarry.Any })
	end)

	struck(RA2.Tagged("Allied 2 Counter Attack"), function()
		BG2CounterAttack = true
		StartBG2()
	end)

	StartBG3 = function()
		if BG3Started then return end
		BG3Started = true
		StartAI(BG3, BG3Teams, bg3Home)
		-- The existing fleet and garrison set out ("Create Team" of the BG3 teams).
		TeamAttack(BG3.GetActorsByTypes({ "dest", "carrier", "dlph" }), { Quarry.Any }, { 39 })
		TeamGuard(BG3.GetActorsByType("aegis"), RA2.WP(39))
		TeamAttack(BG3.GetActorsByType("orca"), { Quarry.Building, Quarry.Infantry, Quarry.Vehicle, Quarry.Any })
	end
	local bg3Actors = Utils.Where(BG3.GetActors(), function(a) return a.HasProperty("Health") end)
	OnSeen(bg3Actors, function() StartBG3() end)

	SetupWCD()
end

-- Harassment by sea and air on Normal/Hard [1 Landing Craft_5 GIs], [Landing Craft_5 GIs Again],
-- [2 Landing Craft_2 Tanks], [4 Rocketeers], [4 Intruders]; [Kill the Nuke!].
SetupHarassment = function()
	if Difficulty == "easy" then return end

	local landing = function(cargo, dropAt, quarries)
		local result = Reinforcements.ReinforceWithTransport(BG1, "lcrf", cargo, { RA2.WP(9), RA2.WP(dropAt) }, nil)
		local units = result[2] or { }
		HarassTeams = (HarassTeams or 0) + 1
		local wait
		wait = function()
			local landed = Utils.Where(units, function(u) return not u.IsDead and u.IsInWorld end)
			if #landed == #RA2.Alive(units) and #landed > 0 then
				TeamAttack(landed, quarries)
				return
			end
			if #RA2.Alive(units) == 0 then return end
			Trigger.AfterDelay(DateTime.Seconds(2), wait)
		end
		Trigger.AfterDelay(DateTime.Seconds(5), wait)
	end

	local t = Schedule.Harass1
	Trigger.AfterDelay(DateTime.Seconds(t), function()
		landing({ "e1", "e1", "e1", "e1", "e1" }, 35, { Quarry.Power, Quarry.Any })
	end)
	t = t + Schedule.Harass2
	Trigger.AfterDelay(DateTime.Seconds(t), function()
		landing({ "e1", "e1", "e1", "e1", "e1" }, 90, { Quarry.Building, Quarry.Any })
	end)
	t = t + Schedule.Harass3
	Trigger.AfterDelay(DateTime.Seconds(t), function()
		landing({ "mtnk" }, 91, { Quarry.Any })
		landing({ "mtnk" }, 91, { Quarry.Any })
	end)
	t = t + Schedule.Harass4
	Trigger.AfterDelay(DateTime.Seconds(t), function()
		HarassTeams = (HarassTeams or 0) + 1
		local rocketeers = Reinforcements.Reinforce(BG1, { "jumpjet", "jumpjet", "jumpjet", "jumpjet" }, { Map.ClosestEdgeCell(RA2.WP(94)), RA2.WP(94) }, 5)
		TeamAttack(rocketeers, { Quarry.Any })
	end)
	t = t + Schedule.Harass5
	Trigger.AfterDelay(DateTime.Seconds(t), function()
		HarassTeams = (HarassTeams or 0) + 1
		local intruders = Reinforcements.Reinforce(BG2, { "orca", "orca", "orca", "orca" }, { Map.ClosestEdgeCell(RA2.WP(9)) }, 5)
		TeamAttack(intruders, { Quarry.Building, Quarry.Infantry, Quarry.Vehicle, Quarry.Any })
	end)

	-- [Kill the Nuke!]: "Nuke Buster Team", four Intruders after the silo.
	RA2.OnOwned({ "namisl" }, function()
		NukeBusters = Reinforcements.Reinforce(BG3, { "orca", "orca", "orca", "orca" }, { Map.ClosestEdgeCell(RA2.WP(95)) }, 5)
		TeamAttack(NukeBusters, { Quarry.Type("namisl"), Quarry.Building })
	end)
end

-- [Bonus Ship], [Bonus Psy Corps], [Beach Hotel Bonus], [Squid Intro]
SetupBonuses = function()
	local onSeen = function(actor, fn)
		if not actor then return end
		OnSeen({ actor }, fn)
	end

	BonusShip = RA2.Tagged("Bonus Ship")[1]
	onSeen(BonusShip, function(ship)
		ship.Owner = USSR
		BonusShipJoined = true
		RA2.Reveal(11)
		RA2.Sound("Bonus")
		RA2.Ping(11, HSLColor.Green)
		RA2.Sound("GenSovWaterSelect")
		RA2.Sound("CivAllFear")
		-- "Beach Panic People": the bathers run.
		Utils.Do(RA2.ActorsNear(RA2.WP(11), 12, function(a)
			return a.Owner == Civilians and (a.Type == "civbf" or a.Type == "civbfm" or a.Type == "civbtm" or a.Type == "civ3")
		end), function(c)
			if c.HasProperty("Panic") then c.Panic() elseif c.HasProperty("Scatter") then c.Scatter() end
		end)
	end)

	BonusPsiCorps = RA2.Tagged("Bonus Psy Corps")[1]
	onSeen(BonusPsiCorps, function(trooper)
		trooper.Owner = USSR
		BonusPsiJoined = true
		RA2.Reveal(97)
		RA2.Ping(97, HSLColor.Green)
		RA2.Sound("Bonus")
		RA2.Speech("Mis_S10_Yuri")
	end)

	Utils.Do(RA2.Tagged("Beach Hotel Bonus"), function(hotel)
		Trigger.OnKilled(hotel, function()
			HotelCrate = Actor.Create("crate", true, { Owner = Neutral, Location = RA2.WP(96) })
		end)
	end)

	RA2.OnOwned({ "sqd" }, function()
		SquidIntroduced = true
		RA2.RadarMovie("s10_p03e.bik")
	end)
end

-- [Ocean Heavy], [Ambient Birds], [Ambient Birds 2], [Ocean Lite], [Ocean Lite 2]
SetupAmbience = function()
	Utils.Do({ 51, 11, 44, 43, 42, 29, 36, 45, 46, 35, 62, 61, 60, 10 }, function(n) RA2.Ambient("_Amb_OceanHeavy", n) end)
	Utils.Do({ 11, 43, 42, 29, 36, 62, 61, 60, 59, 76, 73, 77, 79, 81, 71, 69, 86, 84, 83, 82 }, function(n)
		RA2.Ambient("_Amb_BirdsBeach", n)
	end)
	Utils.Do({ 50, 14, 49, 48, 47, 56, 57, 58, 55, 54, 53, 52, 63, 65, 67, 68, 70, 72, 75, 74, 78, 80, 89, 87, 85 }, function(n)
		RA2.Ambient("_Amb_OceanLight", n)
	end)
end

-- [Player Dead], [_Lose Condition], [Loser]
SetupFailure = function()
	local check
	check = function()
		if WinScheduled then return end
		local alive = Utils.Where(USSR.GetActors(), function(a)
			return a.HasProperty("Health") and not a.IsDead and a.Type ~= "pdplane"
		end)
		if #alive == 0 then
			PlayerWiped = true
			Trigger.AfterDelay(DateTime.Seconds(Schedule.LoseDelay), function()
				LabObjective = LabObjective or USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov10a"))
				USSR.MarkFailedObjective(LabObjective)
				if WCDObjective then USSR.MarkFailedObjective(WCDObjective) end
			end)
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), check)
	end
	-- The landing party is aboard its transports at first.
	Trigger.AfterDelay(DateTime.Seconds(5), check)
end
