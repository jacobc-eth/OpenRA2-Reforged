--[[
   Copyright (c) The OpenRA Developers and Contributors
   This file is part of OpenRA, which is free software. It is made
   available to you under the terms of the GNU General Public License
   as published by the Free Software Foundation, either version 3 of
   the License, or (at your option) any later version. For more
   information, see COPYING.
]]

-- Red Alert 2, Allied mission 8: "Operation: Free Gateway" (St. Louis).
-- A Lua re-implementation of the original map triggers (ALL08U.MAP). Map, briefing, text and speech are
-- converted from the player's own game files at startup; see ra2-campaign.lua and campaign/ra2/missions.yaml.
--
-- Flow (original trigger names in brackets):
--  1. Tanya, five GIs and two Engineers parachute in [Player Start Force Go]. The camera shows the Psychic
--     Beacon and the objectives are given [Reveal Beacon, Camera Back to Paratroops].
--  2. The Beacon's timer starts: Tanya turns at 0:00 [Each to His Own House, Tanya Go Evil, _Loss (Tanya Movie),
--     _Loss (Tanya Movie Over)]; before that the Engineers (15:00) and GIs (18:00) turn against you and the
--     whole mind-controlled house hunts [Engineers Go Evil, GIs go Evil, Engineers/GIs Are Evil]. The original
--     splits the starting squad into three player-controlled houses (TanyaLand, GILand, EngineerLand) for this;
--     here the squad stays the player's and the script tracks who belongs to which group.
--  3. Capturing the civilian Refinery or War Factory extends the timer on Easy/Normal [Reclaimed Refinery/War
--     Factory (Engineerland/Player), Change House ..., Bonus Timer Extension (WF/Ref)]. Soviet buildings, the
--     hospital and the Beacon itself can be captured [Reclaimed Tesla 01-06, Sov Barracks1/2, Sov Refinery 1/2,
--     Sov ConYard, Sov WarFactory, Hospital]; a captured Beacon is sold [Psychic Beacon Captured/Change House].
--  4. Beacon gone [Psychic Beacon KIA]: the timer stops, its lamp goes out [Pop Beacon Light], a money crate on
--     Easy [Extra Cash], and four landing craft bring Prism Tanks, Grizzlies, GIs and an MCV [Player
--     Reinforcements Go, Play Reinforcements Arrived, Reinforcers 1-4 Here, GI/Engineers Back to Player].
--     Objective 2: drive the Soviets out of St. Louis. The freed soldiers and Technicians rejoin you and walk to
--     the Arch; on Normal/Hard a mind-controlled IFV patrol defects too [Evil Redeemed 1-4, Cons & Techs
--     Redeemed, Techs Goto Arch Start/End, Evil Armor 2 Redemption, Evil Armor Redemption MkII, Get Thee to the
--     Arch]. The Prism Tanks are shown off [Prism Flashers Enable, Prism Tank Movie Play] while Desolators
--     irradiate the POW camp [Send Desolators, Desolator Gooing, Desolator Description, POW Panic Begin].
--  5. The Soviet houses: patrols by difficulty [BG Patrols Start (Easy/Med/Hard), Harrassment Teams]; BadGuy2's
--     AI teams from 0:52 [BG2 Production Begin]; BadGuy1's base guard teams at 2:30 [BG1 Production Begin] and its
--     AI teams once you build a Construction Yard, with more Prism
--     Tanks for you on Easy/Normal [BG1 AITrig Begin, Player Reinforcers2E/M Go] ([AITriggerTypes]). Houses
--     that lose their buildings or factories hunt [BG1/BG2 Bldgs KIA, 2x Check BG2 is Hunting, BG1 Firesale,
--     No Really Go Hunt].
--  6. Victory when BadGuy1 and BadGuy2 are wiped out [_Win Occurred, _Win Game Over]. Losing Tanya [_Loss (Tanya
--     KIA)], Tanya turning, or losing everything once the reinforcements are in [_Loss (Player KIA)] fails it.
--
-- Not ported, and why:
--  - [2x Check on BG2] is attached to nothing, so it never fires in the original either.
--  - [BG1 Hates Player], the "Make enemy" actions of [BG1/BG2 Production Begin] and [BG1 AITrig Begin]: the houses
--    are enemies from the start already.
--  - The 24 [Reclaimed .../Change House ...] triggers for the Soviet Tesla Reactors, Barracks, Refineries,
--    Construction Yard, War Factory and the hospital: they only hand buildings captured by the Engineers' own
--    house to the player, which RV's capture does directly.
--  - The squad's three houses (TanyaLand, GILand, EngineerLand) and the Reinforcers house [Each to His Own House,
--    GI/Engineers Back to Player, Engineerland Revert to Player, Reinforcers ... Here]: everything is the
--    player's from the start; the script tracks the groups instead.
--  - "Production Begins" (base rebuilding) and the AI's free unit choice: RV has no scripted base AI; the
--    [AITriggerTypes] teams are built by the script below instead.
--  - [AITriggerTypes] teams a house can't complete: the map makes Attack Dogs and Soviet Engineers unbuildable
--    ([DOG]/[SENGINEER] TechLevel=-1) and BadGuy2 has no Radar, so Def_Spy, Def_Engineer, Def_GI, Attk Infantry 2,
--    Attk_Patrol1 and Attk_Engineer1-3 never form, and BadGuy2 fields only Attk Infantry 4 (reading: the original
--    AI only launches a team once every member is built).
--  - Cosmetic engine effects: Lock/Unlock input, Reshroud Map before the loss, Make side cheer.
--
-- Approximated:
--  - [Bonus Timer Extension (WF/Ref)] fires when the civilian Refinery/War Factory becomes the player's by any
--    means; the original only counts captures by EngineerLand (the starting Engineers' house). The port has no
--    separate houses, so a capture by any of the player's Engineers counts.
--  - The turned Tanya ([Tanya Converted] team: flash, change house) gets no further orders, as in the original
--    script (no hunt step); the mission is lost 103 s later anyway.

-- Seconds after the start ("Elapsed Scenario Time") and other delays.
Schedule = {
	RevealBeacon = 12, CameraBack = 25, TimerStart = 27, Timer = 1200, TimerBonus = 600, TanyaLossArmed = 50,
	BG2Production = 52, BG1Production = 150, EngineersEvil = 900, GIsEvil = 1080, Reinforcements = 15, TanyaMovie = 10, TanyaLoss = 103
}

-- The AI teams [AITriggerTypes]: seconds to build one unit, seconds between new teams (TeamDelays
-- 1500/1250/1000 frames) and how many attack teams each house keeps in the field.
BuildSeconds = { easy = { Infantry = 7, Vehicle = 14 }, normal = { Infantry = 5, Vehicle = 10 }, hard = { Infantry = 4, Vehicle = 8 } }
TeamInterval = { easy = 100, normal = 80, hard = 65 }
MaxAttackTeams = { easy = 2, normal = 3, hard = 4 }

-- Starting money on top of the house's credits ([General] CampaignMoneyDeltaEasy/Hard = +50/-50, x100).
MoneyDelta = { easy = 5000, normal = 0, hard = -5000 }

-- Original labels used by this mission (the importer exports exactly the quoted names it finds):
-- "MISSION:All08T" "MISSION:All08a1" "MISSION:All08a2" "MISSION:All08b1" "MISSION:All08b2" "MISSION:All08c1"
-- "MISSION:All08c2" "MISSION:All08d1" "MISSION:All08d2" "MISSION:All08e" "MISSION:All09c" "MISSION:ALL01q"
-- "Mis_A1_EvaTanyaDeath" "Mis_A8_AllSoldierFreed" "Mis_A8_AllSoldierTurned" "Mis_A8_TanyaTurned" "Mis_S3_UnYuriedCiv"
-- "Unit_Eva_Desolator" "CivAllFear" "_Amb_OceanLight" "_Amb_WindPlains" "_Amb_UrbanMurmur1" "_Amb_UrbanMurmur2"

-- Objective 3 has no ra2.csf label (it is only part of the briefing).
TanyaObjectiveText = "Objective 3: Don't get Tanya killed."

VehicleTypes = { htnk = true, htk = true, v3 = true, dron = true, harv = true }

WorldLoaded = function()
	Allies = Player.GetPlayer("Player")
	BadGuy1 = Player.GetPlayer("BadGuy1")
	BadGuy2 = Player.GetPlayer("BadGuy2")
	Evil = Player.GetPlayer("Evil")
	Civilians = Player.GetPlayer("Civilian1")
	Neutral = Player.GetPlayer("Neutral")

	RA2.InitPlayer(Allies)
	Difficulty = Difficulty or "normal"
	RA2.BuildSeconds = BuildSeconds[Difficulty]
	Allies.Cash = math.max(0, Allies.Cash + MoneyDelta[Difficulty])

	PsychicBeacon = RA2.Tagged("Psychic Beacon Change House")[1]
	BeaconLamp = RA2.Tagged("Pop Beacon Light")[1]
	CivilianRefinery = RA2.Tagged("Reclaimed Refinery (Player)")[1]
	CivilianFactory = RA2.Tagged("Change House War Factory (Player)")[1]
	TimerEnd = Schedule.TimerStart + Schedule.Timer

	RA2.FocusCamera(RA2.WPos(1))
	SetupStart()
	SetupBeacon()
	SetupBonuses()
	SetupSoviets()
	SetupAmbience()
	SetupFailure()
	SetupVictory()
end

-- [Player Start Force Go], [Reveal Beacon], [Camera Back to Paratroops], [Each to His Own House]
SetupStart = function()
	RA2.Speech("EVA_EstablishBattlefieldControl")
	RA2.Reveal(1)

	-- Elite (VeteranLevel=3) paratroopers.
	local types = { "tany", "e1", "e1", "e1", "e1", "e1", "engineer", "engineer" }
	StartForce = RA2.Paradrop(Allies, types, RA2.WP(1), function(u)
		-- RA2 VeteranLevel=3 is elite: RV needs three promotions for that.
		pcall(function() u.GiveLevels(3, true) end)
	end)
	Tanya = Utils.Where(StartForce, function(u) return u.Type == "tany" end)[1]
	StartGIs = Utils.Where(StartForce, function(u) return u.Type == "e1" end)
	StartEngineers = Utils.Where(StartForce, function(u) return u.Type == "engineer" end)

	Trigger.AfterDelay(DateTime.Seconds(Schedule.RevealBeacon), function()
		RA2.Reveal(38)
		RA2.Reveal(37)
		RA2.Ping(0, HSLColor.Red)
		Camera.Position = RA2.WPos(0)
		RA2.Message("MISSION:All08a1")
		RA2.Message("MISSION:All08a2")
		AddObjectives()
	end)

	Trigger.AfterDelay(DateTime.Seconds(Schedule.CameraBack), function()
		Camera.Position = RA2.WPos(1)
		RA2.Message("MISSION:ALL01q")
		RA2.Speech("EVA_BattlefieldControlOnline")
	end)

	Trigger.AfterDelay(DateTime.Seconds(Schedule.TimerStart), StartTimer)
end

AddObjectives = function()
	if BeaconObjective then return end
	BeaconObjective = Allies.AddPrimaryObjective(RA2.Text("MISSION:All08a1") .. " " .. RA2.Text("MISSION:All08a2"))
	TanyaObjective = Allies.AddPrimaryObjective(TanyaObjectiveText)
	if BeaconDown then Allies.MarkCompletedObjective(BeaconObjective) end
end

AddSovietObjective = function()
	AddObjectives()
	if not SovietObjective then
		SovietObjective = Allies.AddPrimaryObjective(RA2.Text("MISSION:All08b1") .. " " .. RA2.Text("MISSION:All08b2"))
	end
end

-- The Beacon's countdown ("Timer Text": MISSION:All08T) and what happens when it runs out [Tanya Go Evil].
StartTimer = function()
	if BeaconDown then return end
	TimerRunning = true
	local tick
	tick = function()
		if not TimerRunning then
			UserInterface.SetMissionText("")
			return
		end
		local left = math.max(0, TimerEnd - math.floor(DateTime.GameTime / DateTime.Seconds(1)))
		UserInterface.SetMissionText(RA2.Text("MISSION:All08T") .. " " .. string.format("%02d:%02d", math.floor(left / 60), left % 60))
		if left <= 0 then
			TimerRunning = false
			UserInterface.SetMissionText("")
			TanyaGoesEvil()
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(1), tick)
	end
	tick()
end

StopTimer = function()
	TimerRunning = false
	UserInterface.SetMissionText("")
end

-- [Tanya Go Evil], [Tanya Converted] team, [_Loss (Tanya Converted)], [_Loss (Tanya Movie)], [_Loss (Tanya Movie Over)]
TanyaGoesEvil = function()
	if BeaconDown or TanyaConverted or not Tanya or Tanya.IsDead then return end
	TanyaConverted = true
	if Tanya.IsInWorld then Camera.Position = Tanya.CenterPosition end
	Tanya.Flash(HSLColor.White, 15, 4)
	RA2.Speech("Mis_A8_TanyaTurned")
	Tanya.Owner = Evil
	Trigger.AfterDelay(DateTime.Seconds(Schedule.TanyaMovie), function() RA2.RadarMovie("a08_p01e.bik") end)
	Trigger.AfterDelay(DateTime.Seconds(Schedule.TanyaLoss), function()
		if MissionWon then return end
		MissionFailed = true
		AddObjectives()
		-- The loss is unconditional in the original (even if the Beacon falls meanwhile), so fail the objective
		-- that is certainly still open.
		Allies.MarkFailedObjective(TanyaObjective)
	end)
end

-- [Engineers Go Evil], [GIs go Evil], [GIs/Engineers KIA], [GIs/Engineers Are Evil]
GoEvil = function(units)
	local turned = Utils.Where(units, function(u) return not u.IsDead and u.Owner == Allies end)
	if #turned == 0 then return false end
	Utils.Do(turned, function(u)
		pcall(function()
			u.Owner = Evil
			if u.HasProperty("Stop") then u.Stop() end
		end)
	end)
	RA2.Speech("Mis_A8_AllSoldierTurned")
	RA2.Message("MISSION:All08d1")
	RA2.Message("MISSION:All08d2")
	-- "All to Hunt": the whole mind-controlled house goes after the player (owner changes apply at the end
	-- of the tick).
	Trigger.AfterDelay(2, function() HuntAll(Evil) end)
	return true
end

GroupGone = function(units)
	return #Utils.Where(units, function(u) return not u.IsDead and u.Owner == Allies end) == 0
end

SetupBeacon = function()
	Trigger.AfterDelay(DateTime.Seconds(Schedule.EngineersEvil), function()
		if BeaconDown or EngineersKIA then return end
		EngineersEvil = GoEvil(StartEngineers)
		if not EngineersEvil then EngineersKIA = true end
	end)
	Trigger.AfterDelay(DateTime.Seconds(Schedule.GIsEvil), function()
		if BeaconDown or GIsKIA then return end
		GIsEvil = GoEvil(StartGIs)
		if not GIsEvil then GIsKIA = true end
	end)

	-- [GIs KIA], [Engineers KIA] (enabled at 0:50): the whole group is gone.
	Trigger.AfterDelay(DateTime.Seconds(Schedule.TanyaLossArmed), function()
		RA2.Every(1, function()
			if not GIsEvil and GroupGone(StartGIs) then GIsKIA = true end
			if not EngineersEvil and GroupGone(StartEngineers) then EngineersKIA = true end
		end, function() return Redeemed end)
	end)

	-- [Psychic Beacon KIA]
	Trigger.OnKilled(PsychicBeacon, function() BeaconDestroyed() end)

	-- [Psychic Beacon Captured], [Psychic Beacon Change House]: a captured Beacon is sold.
	local watch
	watch = function()
		if BeaconDown or PsychicBeacon.IsDead then return end
		if PsychicBeacon.Owner == Allies then
			Trigger.AfterDelay(DateTime.Seconds(2), function()
				if PsychicBeacon.IsDead then return end
				Trigger.ClearAll(PsychicBeacon)
				local sold = pcall(function() PsychicBeacon.Sell() end)
				if not sold then PsychicBeacon.Destroy() end
				BeaconCaptured = true
				BeaconDestroyed()
			end)
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(1), watch)
	end
	watch()

	-- [Evil Redeemed 1-4] (checked once the Beacon is down)
	RA2.Every(1, function()
		if not BeaconDown or Redeemed then return end
		if (EngineersEvil or EngineersKIA) and (GIsEvil or GIsKIA) then Redeem() end
	end, function() return Redeemed end)
end

-- [Psychic Beacon KIA] / [Psychic Beacon Change House], [Pop Beacon Light], [Extra Cash] (Easy)
BeaconDestroyed = function()
	if BeaconDown then return end
	BeaconDown = true
	StopTimer()
	AddObjectives()
	RA2.Message("MISSION:All09c")
	RA2.Speech("EVA_PrimaryObjectiveAchieved")
	Allies.MarkCompletedObjective(BeaconObjective)
	if BeaconLamp and not BeaconLamp.IsDead then BeaconLamp.Destroy() end

	if Difficulty == "easy" then
		Actor.Create("crate.money", true, { Owner = Neutral, Location = RA2.WP(0) })
		RA2.Sound("Bonus")
	end

	Trigger.AfterDelay(DateTime.Seconds(Schedule.Reinforcements), PlayerReinforcements)
end

-- Landing craft coming up the river (wp5) unloading at `unload`, then moving on to `park`.
-- onArrived() when it passes wp5, onUnloaded(cargo) when it has emptied.
Landing = function(cargoTypes, unload, park, delay, onUnloaded, onArrived)
	Trigger.AfterDelay(DateTime.Seconds(delay or 0), function()
		-- The team's origin (wp3) and the closest edge cell are a blocked corner of the river: enter at wp5.
		local path = { RA2.WP(5), RA2.WP(unload) }
		local result
		result = Reinforcements.ReinforceWithTransport(Allies, "lcrf", cargoTypes, path, nil, nil, function(craft)
			EmptyCraft(craft, unload, function()
				craft.Move(RA2.WP(park), 2)
				LandingsUnloaded = (LandingsUnloaded or 0) + 1
				if onUnloaded then onUnloaded(result and result[2] or { }) end
			end)
		end)
		local craft = result[1]
		LandingCraft = LandingCraft or { }
		LandingCraft[#LandingCraft + 1] = craft
		local arrived
		arrived = function()
			if craft.IsDead then return end
			local d = math.abs(craft.Location.X - RA2.WP(5).X) + math.abs(craft.Location.Y - RA2.WP(5).Y)
			if d <= 4 then
				if onArrived then onArrived() end
				return
			end
			Trigger.AfterDelay(DateTime.Seconds(1), arrived)
		end
		arrived()
	end)
end

-- Makes sure the craft is empty before it moves on: if its own unload stopped short (no room on the beach),
-- unload again around the drop point, and as a last resort put the remaining passengers ashore there.
EmptyCraft = function(craft, unload, done)
	local tries = 0
	local check
	check = function()
		if craft.IsDead then return end
		if craft.PassengerCount == 0 then
			done()
			return
		end
		tries = tries + 1
		if tries == 1 or tries == 6 then
			craft.UnloadPassengers(RA2.WP(unload), 6)
		elseif tries > 12 then
			local types = { }
			Utils.Do(craft.Passengers, function(p) types[#types + 1] = p.Type end)
			for _ = 1, #types do
				pcall(function()
					local p = craft.UnloadPassenger()
					if p then p.Destroy() end
				end)
			end
			Reinforcements.Reinforce(Allies, types, { RA2.WP(unload) }, 5)
			LandingFallbacks = (LandingFallbacks or 0) + 1
			done()
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), check)
	end
	check()
end

-- [Player Reinforcements Go], [Play Reinforcements Arrived], [Reinforcers 1-4 Here], [_Loss (player KIA) enabled],
-- [GI Back to Player], [Engineers Back to Player], [Prism Flashers Enable], [Send Desolators]
PlayerReinforcements = function()
	ReinforcementsSent = true
	RA2.Ping(5, HSLColor.Green)
	RA2.Reveal(5)
	Actor.Create("crate", true, { Owner = Neutral, Location = RA2.WP(21) })
	RA2.Message("MISSION:All08b1")
	RA2.Message("MISSION:All08b2")
	RA2.Sound("Bonus")
	AddSovietObjective()

	local arrived = function()
		if ReinforcementsArrived then return end
		ReinforcementsArrived = true
		-- The squads' houses hand everything back to the player, so they count as gone.
		GIsKIA = GIsKIA or not GIsEvil
		EngineersKIA = EngineersKIA or not EngineersEvil
		RA2.Speech("EVA_ReinforcementsHaveArrived")
	end
	local prisms = 0
	local prismUnloaded = function()
		prisms = prisms + 1
		if prisms == 2 then
			PrismFlashers()
			SendDesolators()
		end
	end

	Landing({ "sref", "mtnk" }, 18, 45, 0, prismUnloaded, arrived)
	Landing({ "mtnk", "sref" }, 19, 46, 2, prismUnloaded, arrived)
	Landing({ "mtnk", "mtnk" }, 17, 45, 4, nil, arrived)
	Landing({ "amcv", "e1", "e1", "e1", "e1", "e1" }, 4, 46, 6, nil, arrived)
end

-- [Prism Tank Movie Play]
PrismFlashers = function()
	Trigger.AfterDelay(DateTime.Seconds(1), function()
		Camera.Position = RA2.WPos(4)
		RA2.Flash(Allies.GetActorsByType("sref"))
		RA2.RadarMovie("a08_p02e.bik")
		PrismMovieShown = true
	end)
end

-- [Send Desolators] (1st Desolator Usage), [Desolator Gooing], [Desolator Description], [POW Panic Begin].
-- RV has no scripted deploy order, so the Desolators open fire on the camp instead of deploying in it.
SendDesolators = function()
	local desos = Utils.Where(BadGuy1.GetActorsByType("deso"), function(d) return not d.IsDead and d.IsInWorld end)
	local team = { }
	for i = 1, math.min(3, #desos) do team[i] = desos[i] end
	if #team == 0 then return end
	DesolatorTeam = team
	Utils.Do(team, function(d)
		d.Stop()
		d.Move(RA2.WP(20), 2)
	end)

	local check
	check = function()
		local alive = RA2.Alive(team)
		if #alive == 0 then return end
		local there = Utils.Any(alive, function(d)
			return math.abs(d.Location.X - RA2.WP(20).X) + math.abs(d.Location.Y - RA2.WP(20).Y) <= 4
		end)
		if not there then
			Utils.Do(alive, function(d) if d.IsIdle then d.Move(RA2.WP(20), 2) end end)
			Trigger.AfterDelay(DateTime.Seconds(1), check)
			return
		end
		DesolatorGooing()
	end
	Trigger.AfterDelay(DateTime.Seconds(3), check)
end

DesolatorGooing = function()
	if Gooing then return end
	Gooing = true
	local team = RA2.Alive(DesolatorTeam)
	RA2.Ping(20, HSLColor.Red)
	RA2.Reveal(20)
	RA2.Flash(team)
	Camera.Position = RA2.WPos(20)
	Trigger.AfterDelay(DateTime.Seconds(5), function()
		RA2.Speech("Unit_Eva_Desolator")
		RA2.Message("MISSION:All08c1")
		RA2.Message("MISSION:All08c2")
	end)

	-- [POW Panic Begin]: the prisoners scatter.
	RA2.Sound("CivAllFear")
	local pows = RA2.ActorsNear(RA2.WP(20), 8, function(a) return a.Owner == Civilians and a.HasProperty("Move") end)
	Utils.Do(pows, function(c)
		if c.HasProperty("Panic") then c.Panic() else c.Scatter() end
	end)
	Utils.Do(team, function(d)
		Utils.Do(pows, function(c)
			if not c.IsDead then d.Attack(c, true, true) end
		end)
		-- Then on to the player's base [47: move to enemy Construction Yard].
		IdleHunt(d)
	end)
end

-- [Evil Redeemed 1-4], [Cons & Techs Redeemed], [Techs Goto Arch Start/End], [Engineerland Revert to Player],
-- [Evil Armor 2 Redemption], [Evil Armor Redemption MkII], [Get Thee to the Arch]
Redeem = function()
	Redeemed = true
	local anyTurned = EngineersEvil or GIsEvil
	Utils.Do(Evil.GetActors(), function(a)
		if not a.IsDead and a.HasProperty("Health") then
			pcall(function()
				a.Owner = Allies
				if a.HasProperty("Stop") then a.Stop() end
			end)
		end
	end)
	if anyTurned then RA2.Speech("Mis_A8_AllSoldierFreed") end
	Trigger.AfterDelay(2, TechsToArch)

	Trigger.AfterDelay(DateTime.Seconds(12), function()
		local freed = Utils.Where(EvilPatrols or { }, function(a) return not a.IsDead and a.Owner == BadGuy1 end)
		Utils.Do(freed, function(a)
			pcall(function()
				a.Stop()
				a.Owner = Allies
			end)
		end)
		PatrolsFreed = #freed
		RA2.Speech("Mis_S3_UnYuriedCiv")
		Trigger.AfterDelay(2, TechsToArch)
	end)

	if Difficulty ~= "easy" then
		Trigger.AfterDelay(DateTime.Seconds(8), EvilArmor2Redemption)
	end
end

-- The freed Technicians walk to the Gateway Arch (wp17).
TechsToArch = function()
	Utils.Do(Allies.GetActorsByType("ctech"), function(t)
		if not t.IsDead and t.IsInWorld then
			t.Stop()
			t.Move(RA2.WP(17), 3)
		end
	end)
end

EvilArmor2Redemption = function()
	local team = Utils.Where(EvilArmor2 or { }, function(a) return not a.IsDead and a.Owner == BadGuy2 end)
	if #team == 0 then return end
	Utils.Do(team, function(a)
		a.Stop()
		a.Move(RA2.WP(32), 2)
		a.UnloadPassengers()
	end)
	Trigger.AfterDelay(DateTime.Seconds(20), function()
		local all = Utils.Where(team, function(a) return not a.IsDead and a.Owner == BadGuy2 end)
		-- The GIs that rode in the IFVs.
		Utils.Do(RA2.ActorsNear(RA2.WP(32), 6, function(a) return a.Owner == BadGuy2 and a.Type == "e1" end), function(a)
			all[#all + 1] = a
		end)
		Utils.Do(all, function(a)
			pcall(function()
				a.Stop()
				a.Owner = Allies
			end)
		end)
		Trigger.AfterDelay(2, function()
			Utils.Do(all, function(a)
				if not a.IsDead and a.Owner == Allies then a.Move(RA2.WP(48), 3) end
			end)
		end)
		ArmorRedeemed = #all
		RA2.Speech("Mis_A8_AllSoldierFreed")
	end)
end

-- [Reclaimed Refinery/War Factory (Engineerland/Player)], [Change House Refinery/War Factory], [Bonus Timer
-- Extension (WF/Ref)] (Easy/Normal): capturing them while the timer runs extends it.
-- The other "Reclaimed"/"Change House" triggers only give buildings captured by the starting Engineers' house
-- to the player, which RV's capture already does.
SetupBonuses = function()
	local bonus = function(building)
		if not building then return end
		local check
		check = function()
			if building.IsDead then return end
			if building.Owner ~= Allies then
				Trigger.AfterDelay(DateTime.Seconds(1), check)
				return
			end
			if TimerRunning and Difficulty ~= "hard" then
				TimerEnd = TimerEnd + Schedule.TimerBonus
				TimerBonuses = (TimerBonuses or 0) + 1
				RA2.Message("MISSION:All08e")
				RA2.Sound("Bonus")
			end
		end
		check()
	end
	bonus(CivilianRefinery)
	bonus(CivilianFactory)
end

-- Target classes of the original team scripts among the player's actors.
Quarry = {
	Any = function(a) return true end,
	Building = function(a) return a.HasProperty("StartBuildingRepairs") end,
	Infantry = function(a) return a.HasProperty("Move") and Utils.Any({ "e1", "engineer", "jumpjet", "spy", "tany", "dog", "ctech", "civ1", "civ2", "civ3" }, function(t) return t == a.Type end) end,
	Vehicle = function(a) return a.HasProperty("Move") and not Quarry.Infantry(a) end,
	Harvester = function(a) return a.Type == "cmin" end,
	Factory = function(a) return Utils.Any({ "gapile", "gaweap", "gaairc", "gacnst", "gayard" }, function(t) return t == a.Type end) end,
	Defense = function(a) return Utils.Any({ "gapill", "nasam", "atesla", "gawall" }, function(t) return t == a.Type end) end,
	Power = function(a) return a.Type == "gapowr" end,
	Garrisoned = function(a) return string.sub(a.Type, 1, 2) == "ca" and a.Type ~= "cahosp" end,
	Type = function(t) return function(a) return a.Type == t end end
}

PlayerTargets = function(filter)
	return Utils.Where(Allies.GetActors(), function(a)
		return not a.IsDead and a.IsInWorld and a.HasProperty("Health") and filter(a)
	end)
end

PlayerOwns = function(type, count)
	return function() return #Utils.Where(Allies.GetActorsByType(type), function(a) return not a.IsDead end) >= (count or 1) end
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
-- first class that exists, then the next, and finally hunt.
TeamAttack = function(units, quarries)
	local lastSeen = { }
	local step
	step = function()
		local alive = Utils.Where(RA2.Alive(units), function(u) return u.IsInWorld and u.Owner ~= Allies end)
		if #alive == 0 then return end
		local target
		for _, q in ipairs(quarries) do
			target = Nearest(PlayerTargets(q), alive[1].Location)
			if target then break end
		end
		if not target then
			Utils.Do(alive, function(u)
				if u.IsIdle then u.Hunt() end
				IdleHunt(u)
			end)
			return
		end
		Utils.Do(alive, function(u)
			if not u.IsIdle then return end
			local dx, dy = u.Location.X - target.Location.X, u.Location.Y - target.Location.Y
			local key = tostring(u)
			if math.abs(dx) + math.abs(dy) <= 6 and u.HasProperty("Attack") then
				u.Attack(target, true, true)
			elseif lastSeen[key] and lastSeen[key].X == u.Location.X and lastSeen[key].Y == u.Location.Y and u.HasProperty("Hunt") then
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

-- Engineer teams capture their target building; their escort attacks it.
TeamCapture = function(units, quarries)
	local engineers = Utils.Where(units, function(u) return u.Type == "engineer" end)
	local escort = Utils.Where(units, function(u) return u.Type ~= "engineer" end)
	TeamAttack(escort, quarries)
	Utils.Do(engineers, function(e)
		local target
		local step
		step = function()
			if e.IsDead or e.Owner == Allies then return end
			if not target or target.IsDead or target.Owner ~= Allies then
				target = nil
				for _, q in ipairs(quarries) do
					target = Nearest(PlayerTargets(function(a) return Quarry.Building(a) and q(a) end), e.Location)
					if target then break end
				end
				if not target then return end
				e.Stop()
			end
			if e.IsIdle then
				local ok = pcall(function() e.Capture(target) end)
				if not ok then e.Move(target.Location, 1) end
			end
			Trigger.AfterDelay(DateTime.Seconds(2), step)
		end
		step()
	end)
end

PatrolRoute = function(units, waypoints, wait)
	local cells = { }
	Utils.Do(waypoints, function(n) cells[#cells + 1] = RA2.WP(n) end)
	Utils.Do(units, function(u)
		if not u.IsDead and u.HasProperty("Patrol") then u.Patrol(cells, true, DateTime.Seconds(wait or 10)) end
	end)
end

-- "Create Team": the owner's nearest idle-enough units of each type join (each unit only once).
Recruited = { }
Recruit = function(owner, types, cell)
	local team = { }
	Utils.Do(types, function(t)
		local best = Nearest(Utils.Where(owner.GetActorsByType(t), function(a)
			return not Recruited[tostring(a)] and not Utils.Any(DesolatorTeam or { }, function(d) return d == a end)
		end), cell)
		if best then
			Recruited[tostring(best)] = true
			team[#team + 1] = best
		end
	end)
	return team
end

-- A team "Reinforcement" at its origin waypoint.
SpawnTeam = function(owner, types, wp)
	return Reinforcements.Reinforce(owner, types, { RA2.WP(wp) }, 0)
end

-- [BG Patrols Start (Easy/Med/Hard)], [Harrassment Teams] (Normal/Hard), [BG2 Production Begin],
-- [BG1 AITrig Begin], [BG1/BG2 Bldgs KIA], [2x Check BG2 is Hunting], [BG1 Firesale], [No Really Go Hunt]
SetupSoviets = function()
	local mh = Difficulty ~= "easy"
	EvilPatrols = { }
	local evilPatrol = function(units)
		Utils.Do(units, function(u) EvilPatrols[#EvilPatrols + 1] = u end)
		return units
	end

	-- Beacon Perimeter Patrol (BadGuy2, wp G).
	PatrolRoute(SpawnTeam(BadGuy2, { "e2", "e2", "e2", "e2", "e2", "dog", "dog" }, 6), { 7, 8, 9, 10, 11, 10, 9, 8, 7, 6 }, 10)
	-- Evil Patrol 1-3: mind-controlled GIs and Technicians of BadGuy1 (they carry [Cons & Techs Redeemed]).
	PatrolRoute(evilPatrol(SpawnTeam(BadGuy1, { "ctech", "e1", "e1", "e1", "e1", "dog" }, 12)), { 4, 13, 14, 15, 16, 12 }, 12)
	PatrolRoute(evilPatrol(SpawnTeam(BadGuy1, { "ctech", "ctech", "e1", "e1", "e1" }, 24)), { 22, 23, 7, 24 }, 15)
	PatrolRoute(evilPatrol(SpawnTeam(BadGuy1, { "ctech", "ctech", "dog", "dog", "e1", "e1" }, 28)), { 25, 26, 27, 28 }, 15)
	-- Evil Armor 1: three Grizzlies (also redeemed).
	PatrolRoute(evilPatrol(SpawnTeam(BadGuy1, { "mtnk", "mtnk", "mtnk" }, 29)), { 27, 30, 32, 22, 24, 33, 29 }, 12)
	-- POW Patrol 1 (and 2 on Normal/Hard) round the prison camp.
	PatrolRoute(SpawnTeam(BadGuy1, { "e2", "e2" }, 41), { 42, 44, 43, 41 }, 10)

	if mh then
		-- Evil Armor 2: two IFVs with GIs aboard.
		EvilArmor2 = { }
		Utils.Do({ 1, 2 }, function()
			local r = Reinforcements.ReinforceWithTransport(BadGuy2, "fv", { "e1" }, { RA2.WP(13) }, nil, function() end)
			EvilArmor2[#EvilArmor2 + 1] = r[1]
		end)
		PatrolRoute(EvilArmor2, { 14, 11, 34, 23, 22, 28, 12, 13 }, 25)
		PatrolRoute(SpawnTeam(BadGuy1, { "e2", "e2" }, 44), { 43, 41, 42, 44 }, 10)
		-- Harrassment Team hunts.
		Utils.Do(SpawnTeam(BadGuy1, { "dog", "e2", "e2", "e2", "e2", "shk" }, 24), IdleHunt)
	end
	if Difficulty == "hard" then
		-- Terror On Patrol: three Terror Drones.
		PatrolRoute(SpawnTeam(BadGuy1, { "dron", "dron", "dron" }, 4), { 14, 34, 23, 36, 35, 32, 16, 4 }, 25)
	end

	-- Pre-placed units: harvesters harvest, the two "Hunt" GIs hunt.
	Utils.Do(BadGuy1.GetActorsByType("harv"), function(h) pcall(function() h.FindResources() end) end)
	for name, mission in pairs(RA2Data.ActorMissions or { }) do
		if mission == "Hunt" then
			local a = Map.NamedActor(name)
			if a and not a.IsDead then IdleHunt(a) end
		end
	end

	SetupAITeams()

	Trigger.AfterDelay(DateTime.Seconds(Schedule.BG2Production), function()
		StartAI(BadGuy2, BadGuy2Teams, BadGuy2.GetActorsByType("nahand")[1])
	end)

	-- [BG1 Production Begin] (2:30): Def_GI, Def_IFV and Def_Spy are formed from BadGuy1's own units and guard
	-- the base (Def_Base: area guard).
	Trigger.AfterDelay(DateTime.Seconds(Schedule.BG1Production), function()
		local yard = BadGuy1.GetActorsByType("nacnst")[1]
		if not yard or yard.IsDead then return end
		local home = yard.Location
		BG1Defenders = { }
		Utils.Do({ { "e2", "e2", "e2", "dog", "deso" }, { "htnk", "v3", "shk" }, { "dog", "dog", "dog" } }, function(types)
			Utils.Do(Recruit(BadGuy1, types, home), function(u)
				BG1Defenders[#BG1Defenders + 1] = u
				u.Stop()
				u.AttackMove(home, 4)
			end)
		end)
	end)
	RA2.OnOwned({ "gacnst" }, function()
		BG1AIStarted = true
		Media.PlayMusic("destroy")
		StartAI(BadGuy1, BadGuy1Teams, BadGuy1.GetActorsByType("nacnst")[1])
		-- [Player Reinforcers2E Go] (Easy: two craft), [Player Reinforcers2M Go] (Normal: one).
		local craft = ({ easy = 2, normal = 1, hard = 0 })[Difficulty]
		if craft > 0 then
			Trigger.AfterDelay(DateTime.Seconds(5), function()
				RA2.Ping(5, HSLColor.Green)
				RA2.Speech("EVA_ReinforcementsHaveArrived")
			end)
			Landing({ "sref", "sref" }, 18, 45, 5)
			if craft > 1 then Landing({ "sref", "sref" }, 19, 46, 7) end
			ExtraPrismCraft = craft
		end
	end)

	-- [BG2 Bldgs KIA] -> [2x Check BG2 is Hunting], [BG1 Bldgs KIA]
	Trigger.OnAllKilledOrCaptured(Utils.Where(BadGuy2.GetActors(), IsSovietBuilding), function()
		Trigger.AfterDelay(DateTime.Seconds(60), function() HuntAll(BadGuy2) end)
	end)
	Trigger.OnAllKilledOrCaptured(Utils.Where(BadGuy1.GetActors(), IsSovietBuilding), function()
		HuntAll(BadGuy1)
	end)

	-- [BG1 Firesale], [No Really Go Hunt]: no factories left.
	local factories = BadGuy1.GetActorsByTypes({ "nacnst", "nahand", "naweap" })
	Trigger.OnAllKilledOrCaptured(factories, function()
		FireSale = true
		Utils.Do(BadGuy1.GetActors(), function(a)
			if not a.IsDead and IsSovietBuilding(a) then pcall(function() a.Sell() end) end
		end)
		Utils.Do({ 0, 5 }, function(s)
			Trigger.AfterDelay(DateTime.Seconds(s), function()
				HuntAll(BadGuy1)
				HuntAll(BadGuy2)
				HuntAll(Evil)
			end)
		end)
	end)
end

HuntAll = function(p)
	Utils.Do(p.GetActors(), function(a)
		if not a.IsDead and a.IsInWorld and a.HasProperty("Hunt") then
			a.Stop()
			a.Hunt()
			IdleHunt(a)
		end
	end)
end

-- The Soviet houses' buildings (not the barrels, gates and guard shacks they also own).
IsSovietBuilding = function(a)
	if a.IsDead or not a.HasProperty("Health") or a.HasProperty("Move") then return false end
	local t = a.Type
	return string.sub(t, 1, 2) == "na" or t == "tesla" or t == "gadept"
end

-- [AITriggerTypes]. Cond = what the player owns; Diff = difficulties it is enabled on; Order "guard" = the
-- Def_Base script (area guard), Targets = the attack script's target classes in order, Capture = Engineers,
-- Patrol = waypoints, Hunt = hunt after the first targets.
SetupAITeams = function()
	local all = { easy = true, normal = true, hard = true }
	local nh = { normal = true, hard = true }
	local hard = { hard = true }
	local Q = Quarry
	local T = Q.Type
	local owns = PlayerOwns
	local credits = function() return Allies.Cash + Allies.Resources > 11000 end

	AITeams = {
		{ Name = "Def_Spy", Units = { "dog", "dog", "dog" }, Diff = all, Cond = owns("spy"), Order = "guard" },
		{ Name = "Def_Engineer", Units = { "dog", "e2", "e2", "e2", "e2" }, Diff = all, Cond = owns("engineer"), Order = "guard" },
		{ Name = "Def_Rocketeer", Units = { "flakt", "flakt", "flakt", "htk" }, Diff = all, Cond = owns("jumpjet"), Order = "guard" },
		{ Name = "Def_GI", Units = { "e2", "e2", "e2", "dog", "deso" }, Diff = all, Cond = owns("e1"), Order = "guard" },
		{ Name = "Def_Grizzly", Units = { "dron", "dron", "htnk", "shk", "shk" }, Diff = all, Cond = owns("mtnk"), Order = "guard" },
		{ Name = "Def_IFV", Units = { "htnk", "v3", "shk" }, Diff = all, Cond = owns("fv"), Order = "guard" },
		{ Name = "Def_Intruder", Units = { "htk", "htk", "flakt", "flakt" }, Diff = all, Cond = owns("orca"), Order = "guard" },
		{ Name = "Def_Blackhawk", Units = { "htk", "flakt" }, Diff = all, Cond = owns("shad"), Order = "guard" },
		{ Name = "Def_Hard1", Units = { "dron", "dron", "dron", "shk", "shk", "shk", "deso", "deso" }, Diff = hard, Cond = owns("mtnk", 3), Order = "guard" },
		{ Name = "Def_Hard2", Units = { "v3", "v3", "htnk", "htnk", "htk" }, Diff = hard, Cond = owns("fv", 3), Order = "guard" },

		{ Name = "Attk_Rhino2", Units = { "htnk", "htnk", "htk", "e2", "e2", "e2" }, Diff = all, Cond = owns("gapile"),
			Targets = { Q.Vehicle, T("gapowr"), Q.Power, T("gapile"), Q.Building, Q.Any } },
		{ Name = "Attk_Rhino1", Units = { "htnk", "htnk", "htnk" }, Diff = all, Cond = owns("gaweap"),
			Targets = { Q.Vehicle, T("atesla"), Q.Defense, T("gaweap"), Q.Building, Q.Any } },
		{ Name = "Attk_V3 2", Units = { "v3", "v3", "flakt", "flakt", "e2", "e2", "shk" }, Diff = all, Cond = owns("gapowr", 2),
			Targets = { T("gapowr"), Q.Power, T("gaairc"), T("gacnst"), Q.Building, Q.Any } },
		{ Name = "Attk_V3 1", Units = { "v3", "v3", "dron", "dron", "flakt", "flakt" }, Diff = all, Cond = owns("gaweap"),
			Targets = { T("atesla"), Q.Defense, Q.Power, T("gaweap"), Q.Building, Q.Any } },
		{ Name = "Attk_FlakTrack", Units = { "htk", "htk", "flakt", "flakt", "flakt" }, Diff = all, Cond = owns("gaairc"),
			Targets = { Q.Infantry, T("gaairc"), T("gacnst"), Q.Any } },
		{ Name = "Attk_Terror 2", Units = { "dron", "dron" }, Diff = nh, Cond = owns("gaweap"), Targets = { Q.Vehicle, Q.Infantry }, Hunt = true },
		{ Name = "Attk_Terror 1 A", Units = { "dron", "dron" }, Diff = nh, Cond = owns("garefn", 3), Targets = { Q.Harvester, Q.Vehicle }, Hunt = true },
		{ Name = "Attk_Terror 1 B", Units = { "dron", "dron" }, Diff = hard, Cond = owns("cmin", 3), Targets = { Q.Harvester, Q.Vehicle }, Hunt = true },
		{ Name = "Attk Infantry 4", Units = { "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2" }, Diff = nh, Cond = owns("gapile"), Weight = 60,
			Targets = { Q.Garrisoned, Q.Any } },
		{ Name = "Attk Infantry 3", Units = { "flakt", "flakt", "flakt", "flakt", "flakt", "e2", "e2", "e2", "e2", "e2" }, Diff = all,
			Cond = owns("jumpjet", 5), Targets = { T("gapile"), Q.Infantry, Q.Any } },
		{ Name = "Attk Infantry 2", Units = { "dog", "dog", "deso", "deso", "e2", "e2", "e2", "e2", "flakt", "flakt" }, Diff = all,
			Cond = owns("e1", 8), Targets = { Q.Infantry }, Hunt = true },
		{ Name = "Attk Infantry 1", Units = { "e2", "e2", "e2", "e2", "e2", "e2", "flakt", "flakt", "shk", "shk" }, Diff = all,
			Cond = owns("gapile"), Targets = { Q.Infantry, T("gapowr"), Q.Power, T("gapile"), Q.Any } },
		{ Name = "Attk_Hard3", Units = { "htnk", "htnk", "htnk", "htnk", "htnk", "htk", "shk", "shk" }, Diff = hard, Cond = owns("gaairc"),
			Targets = { T("gaairc"), T("gaweap"), T("garefn"), Q.Factory, Q.Any } },
		{ Name = "Attk_Hard2", Units = { "deso", "deso", "deso", "deso", "dron", "dron", "dron" }, Diff = hard, Cond = owns("gapile"),
			Targets = { Q.Infantry, Q.Vehicle }, Hunt = true },
		{ Name = "Attk_Hard1", Units = { "v3", "v3", "v3", "htnk", "htnk", "htk", "htk" }, Diff = hard, Cond = owns("gaweap"),
			Targets = { T("gaweap"), T("gacnst"), Q.Building } },
		{ Name = "Attk_Engineer3 A", Units = { "dron", "dron", "engineer", "engineer" }, Diff = all, Cond = owns("garefn", 3), Capture = true,
			Targets = { T("garefn"), T("gacnst"), Q.Power } },
		{ Name = "Attk_Engineer3 B", Units = { "dron", "dron", "engineer", "engineer" }, Diff = all, Cond = credits, Capture = true,
			Targets = { T("garefn"), T("gacnst"), Q.Power } },
		{ Name = "Attk_Engineer2", Units = { "e2", "e2", "e2", "engineer", "engineer" }, Diff = all, Cond = owns("gapowr", 3), Capture = true,
			Targets = { T("gapowr"), Q.Power } },
		{ Name = "Attk_Engineer1", Units = { "engineer", "engineer" }, Diff = all, Cond = owns("gaairc"), Capture = true,
			Targets = { T("gaairc"), T("gapile"), T("gacnst"), Q.Factory, Q.Building } },
		{ Name = "Attk_Patrol1", Units = { "e2", "e2", "e2", "dog", "dog" }, Diff = all, Cond = owns("tany"),
			Patrol = { 22, 28, 16, 31, 32, 14, 10, 8 } },
		{ Name = "Attk_Desolators", Units = { "deso", "deso", "deso" }, Diff = nh, Cond = owns("gapile"), Targets = { T("gapile"), Q.Infantry, Q.Any } }
	}

	-- The original's AI triggers are for any Soviet house, but a house only completes a team whose every member
	-- it can build (see UnitPrereqs): BadGuy2 has just a Barracks, so it can field only Attk Infantry 4.
	BadGuy1Teams = AITeams
	BadGuy2Teams = AITeams
end

-- What a Soviet house needs to build each team member in the original (rules.ini Prerequisite= after the map's
-- overrides). The map sets [DOG] and [SENGINEER] to TechLevel=-1, so teams with dogs or Engineers are never
-- completed (Def_Spy, Def_Engineer, Def_GI, Attk Infantry 2, Attk_Patrol1, Attk_Engineer1-3).
UnitPrereqs = {
	e2 = { "nahand" }, shk = { "nahand" }, flakt = { "nahand", "naradr" }, deso = { "nahand", "naradr" },
	htnk = { "naweap" }, htk = { "naweap" }, dron = { "naweap" }, v3 = { "naweap", "naradr" },
	dog = false, engineer = false
}

CanBuild = function(owner, unit)
	local req = UnitPrereqs[unit]
	if not req then return false end
	return Utils.All(req, function(b) return #owner.GetActorsByType(b) > 0 end)
end

FactoryFor = function(type)
	return VehicleTypes[type] and "naweap" or "nahand"
end

StartAI = function(owner, teams, homeActor)
	if not homeActor then return end
	local home = homeActor.Location
	local attackTeams, guards = { }, { }
	local busy = false
	local lastTeam = -100000
	AIStarted = AIStarted or { }
	AIStarted[owner.InternalName] = true

	local tick
	tick = function()
		Trigger.AfterDelay(DateTime.Seconds(3), tick)
		if busy then return end
		local hasBarracks = #owner.GetActorsByType("nahand") > 0
		local hasFactory = #owner.GetActorsByType("naweap") > 0
		if not hasBarracks and not hasFactory then return end
		if DateTime.GameTime - lastTeam < DateTime.Seconds(TeamInterval[Difficulty]) then return end
		attackTeams = Utils.Where(attackTeams, function(t) return #RA2.Alive(t) > 0 end)

		local buildable = function(t)
			return Utils.All(t.Units, function(u) return CanBuild(owner, u) end)
		end
		local eligible = Utils.Where(teams, function(t)
			if not t.Diff[Difficulty] or not buildable(t) or not t.Cond() then return false end
			if t.Order == "guard" then return #RA2.Alive(guards[t.Name] or { }) == 0 end
			return #attackTeams < MaxAttackTeams[Difficulty]
		end)
		local total = 0
		Utils.Do(eligible, function(t) total = total + (t.Weight or 50) end)
		if total == 0 then return end
		local roll = Utils.RandomInteger(0, total)
		local team
		for _, t in ipairs(eligible) do
			roll = roll - (t.Weight or 50)
			if roll < 0 then
				team = t
				break
			end
		end
		team = team or eligible[#eligible]

		busy = true
		lastTeam = DateTime.GameTime
		RA2.BuildTeam(owner, team.Units, FactoryFor, function(units)
			busy = false
			if #units == 0 then return end
			AITeamsBuilt = AITeamsBuilt or { }
			AITeamsBuilt[owner.InternalName] = (AITeamsBuilt[owner.InternalName] or 0) + 1
			if team.Order == "guard" then
				guards[team.Name] = units
				Utils.Do(units, function(u) u.AttackMove(home, 4) end)
			elseif team.Patrol then
				attackTeams[#attackTeams + 1] = units
				PatrolRoute(units, team.Patrol, 10)
			elseif team.Capture then
				attackTeams[#attackTeams + 1] = units
				TeamCapture(units, team.Targets)
			else
				attackTeams[#attackTeams + 1] = units
				TeamAttack(units, team.Targets)
			end
		end)
	end
	tick()
end

-- [Play Shore Sounds], [Play Winds Sound], [Play City1 Sounds], [Play City2 Sounds]
SetupAmbience = function()
	RA2.Ambient("_Amb_OceanLight", 39)
	RA2.Ambient("_Amb_WindPlains", 40)
	RA2.Ambient("_Amb_UrbanMurmur1", 28)
	Trigger.AfterDelay(DateTime.Seconds(15), function() RA2.Ambient("_Amb_UrbanMurmur2", 36) end)
end

-- [_Loss (Tanya KIA) enabled], [_Loss (Tanya KIA)], [_Loss (Player KIA)], [_Loss Game Over]
SetupFailure = function()
	local fail = function(objective)
		if MissionFailed or MissionWon then return end
		MissionFailed = true
		Trigger.AfterDelay(DateTime.Seconds(5), function()
			AddObjectives()
			Allies.MarkFailedObjective(objective())
		end)
	end

	Trigger.OnKilled(Tanya, function()
		if TanyaConverted then return end
		TanyaKilled = true
		-- The loss is armed 50 s in (she is still in the air before that).
		local lose = function()
			RA2.Speech("Mis_A1_EvaTanyaDeath")
			fail(function() return TanyaObjective end)
		end
		if DateTime.GameTime >= DateTime.Seconds(Schedule.TanyaLossArmed) then
			lose()
		else
			Trigger.AfterDelay(DateTime.Seconds(Schedule.TanyaLossArmed) - DateTime.GameTime, lose)
		end
	end)

	local check
	check = function()
		if MissionFailed or MissionWon then return end
		if ReinforcementsArrived then
			local alive = Utils.Where(Allies.GetActors(), function(a)
				return a.HasProperty("Health") and not a.IsDead and a.Type ~= "pdplane.reinforcements"
			end)
			if #alive == 0 then
				fail(function() return SovietObjective or BeaconObjective end)
				return
			end
		end
		Trigger.AfterDelay(DateTime.Seconds(2), check)
	end
	check()
end

-- [_Win Occurred], [_Win Game Over]
SovietsLeft = function()
	return Utils.Where(Utils.Concat(BadGuy1.GetActors(), BadGuy2.GetActors()), function(a)
		if a.IsDead or not a.HasProperty("Health") then return false end
		local t = a.Type
		return string.sub(t, 1, 2) ~= "ca" and string.sub(t, 1, 6) ~= "gagate"
	end)
end

SetupVictory = function()
	local check
	check = function()
		if MissionFailed or TanyaConverted then return end
		if BeaconDown and #SovietsLeft() == 0 then
			MissionWon = true
			Trigger.AfterDelay(DateTime.Seconds(5), function()
				AddSovietObjective()
				Allies.MarkCompletedObjective(BeaconObjective)
				Allies.MarkCompletedObjective(TanyaObjective)
				Allies.MarkCompletedObjective(SovietObjective)
			end)
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), check)
	end
	Trigger.AfterDelay(DateTime.Seconds(5), check)
end
