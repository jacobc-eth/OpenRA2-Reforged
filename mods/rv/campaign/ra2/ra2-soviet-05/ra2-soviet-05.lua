--[[
   Copyright (c) The OpenRA Developers and Contributors
   This file is part of OpenRA, which is free software. It is made
   available to you under the terms of the GNU General Public License
   as published by the Free Software Foundation, either version 3 of
   the License, or (at your option) any later version. For more
   information, see COPYING.
]]

-- Red Alert 2, Soviet mission 5: "Operation: City of Lights" (Paris).
-- A Lua re-implementation of the original map triggers (SOV05U.MAP). Map, briefing, text and speech are
-- converted from the player's own game files at startup; see ra2-campaign.lua and campaign/ra2/missions.yaml.
--
-- Flow (original trigger names in brackets):
--  1. A Soviet strike team (Conscripts, Crazy Ivans, Engineers, a Barracks) and the comrades' Tesla Troopers
--     and Tesla Coil start south-east of the city [_Radar Movie 1, _Flip Build Tab].
--  2. Objective 1: energize the Paris Tower with Tesla Troopers [Objective1]. The comrades' house is
--     player-controlled in the original; here its units are the player's (tagged "comrade"), and every Tesla
--     Trooper the player trains joins it like the original's [Tesla Built By Player, Tesla To Other3].
--  3. The Allies hold the city with GI patrols, Grizzlies, IFVs and pillboxes [Start Patrols]; a GI makes a
--     suicide run on the base after 20 s [Suicide GI, Suicide Dies]. Whenever every Allied unit is dead, more
--     drop in by air [Reinforce BG1, Re-enable Reinforce BG1].
--  4. Found along the way: a Flak Track [Flak Trak 2 Discovered], an amphibious transport with six Tesla
--     Troopers [Transport Discovered], a Flak Track squad [Full Trak Discovered, Full Trak Change]. Spotting
--     key buildings reveals the area around them [Reveal Way A-Y]. Civilian cars drive around [CreateCivCar1-3Team].
--  5. A Tesla Trooper at the tower energizes it [Player Near Tower, Tower Energized]: Objective 2 "defend the
--     tower" [Objective 2]; 10 s later every Allied unit attacks, Objective 3 "defeat all remaining Allied
--     troops" [Final Rush, Objective 3 Reminder]. When they are all dead the mission is won [Win Timer,
--     Win Delay, Win].
--  Losing the tower [Tower Destroyed, Tower Destroyed Backup], or every comrade unit and the Barracks
--  [Player Loses], fails the mission.
--
-- Not ported: [Flak Trak 1 Discovered], [Reveal Way N] and [Reveal Way V] are attached to nothing (they never
-- fire in the original either). Cosmetic engine effects with no Lua equivalent: [Cheer] ("Make side cheer"),
-- [_Flip Build Tab] and the tab switch / cameo flash of [Ivan Hint].

-- Original labels used by this mission (the importer exports exactly the quoted names it finds):
-- "MISSION:Sov05a" "MISSION:Sov05b" "MISSION:Sov05c" "MISSION:Objective1" "MISSION:Objective2" "MISSION:Objective3"
-- "Mis_S5_TeslaGuy" "EVA_EnemyAirArmadaDetected" "FlakTroopAttackCommand" "GenSovWaterSelect"
-- "_Amb_OceanLight" "_Amb_BirdsHarbor" "_Amb_UrbanMurmur1" "_Amb_UrbanMurmur2"

-- [Reveal Way ...]: discovering any of the tagged objects reveals around these waypoints. ("Reveal Way N/V"
-- and "Flak Trak 1 Discovered" are attached to nothing and never fire in the original either.)
RevealWays = {
	["Reveal Way A"] = { 0 }, ["Reveal Way C"] = { 2 }, ["Reveal Way E"] = { 4 }, ["Reveal Way F"] = { 5 },
	["Reveal Way G"] = { 6 }, ["Reveal Way H"] = { 7, 6, 53 }, ["Reveal Way M"] = { 12 }, ["Reveal Way O"] = { 14 },
	["Reveal Way P"] = { 15 }, ["Reveal Way Q"] = { 16 }, ["Reveal Way S"] = { 18 }, ["Reveal Way T"] = { 19 },
	["Reveal Way U"] = { 20 }, ["Reveal Way W and X"] = { 22, 23 }, ["Reveal Way Y"] = { 24 }
}

-- [Start Patrols]: GI Patrol 1-6, two GIs each from their origin waypoint along their loop.
Patrols = {
	{ 37, { 38, 39, 40, 37 } }, { 78, { 83, 41, 79, 78 } }, { 46, { 49, 48, 47, 46 } },
	{ 44, { 43, 42, 45, 44 } }, { 47, { 51, 50 } }, { 58, { 59, 58 } }
}

-- [CreateCivCar1-3Team]: origin waypoint and loop of each pickup truck.
CarRoutes = {
	{ 26, { 26, 27, 28, 29, 30, 31, 32, 33, 34, 35 } },
	{ 57, { 52, 53, 54, 55, 56, 57 } },
	{ 78, { 78, 79, 80, 81, 82, 83 } }
}

-- Script tags (actor.AddTag/HasTag need the ScriptTags trait, which RV's actors don't have): a registry keyed
-- by tostring(actor) ("type id", plus " (not in world)" while carried, which is dropped here).
Marks = { }
ActorKey = function(a)
	return (string.gsub(tostring(a), " %(not in world%)", ""))
end
Mark = function(a, tag)
	Marks[tag] = Marks[tag] or { }
	Marks[tag][ActorKey(a)] = true
end
IsMarked = function(a, tag)
	return Marks[tag] ~= nil and Marks[tag][ActorKey(a)] == true
end

-- "Reveal around waypoint". Waypoints B, E and K (1, 4, 10) lie just outside the playable area, where a
-- camera actor isn't created: reveal from the closest edge cell instead.
OutsideBounds = { [1] = true, [4] = true, [10] = true }
Reveal = function(n)
	if not OutsideBounds[n] then return RA2.Reveal(n) end
	return Actor.Create("camera.6c0", true, { Owner = USSR, Location = Map.ClosestEdgeCell(RA2.WP(n)) })
end

WorldLoaded = function()
	USSR = Player.GetPlayer("Player")
	Allies = Player.GetPlayer("BadGuy1")
	Drivers = Player.GetPlayer("Other1")
	Comrades = Player.GetPlayer("Other3")

	RA2.InitPlayer(USSR)
	Difficulty = Difficulty or "normal"

	Tower = RA2.Tagged("Tower Destroyed")[1]
	Barracks = USSR.GetActorsByType("nahand")[1]
	TowerObjective = USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov05a"))
	RA2.FocusCamera(RA2.WPos(98))

	SetupComrades()
	SetupIntro()
	SetupTower()
	SetupAllies()
	SetupDiscoveries()
	SetupTraffic()
	SetupAmbience()
	SetupFailure()
end

-- The comrades' house (Other3) is controlled by the player in the original: hand its units over and keep
-- track of them (they decide [Player Loses] and only they can energize the tower).
MakeComrade = function(a)
	if a.IsDead then return end
	if a.Owner ~= USSR then a.Owner = USSR end
	if not IsMarked(a, "comrade") then Mark(a, "comrade") end
end

IsComrade = function(a)
	return not a.IsDead and a.Owner == USSR and (a.Type == "shk" or IsMarked(a, "comrade"))
end

SetupComrades = function()
	Utils.Do(Comrades.GetActors(), function(a)
		if a.HasProperty("Health") then MakeComrade(a) end
	end)

	-- [Tesla Built By Player] -> [Tesla To Other3]: every Tesla Trooper the player trains joins the comrades.
	if not Barracks then return end
	Trigger.OnProduction(Barracks, function(_, unit)
		if unit.Type == "shk" then
			TeslasTrained = (TeslasTrained or 0) + 1
			Trigger.AfterDelay(DateTime.Seconds(2), function() MakeComrade(unit) end)
		end
	end)
end

-- [_Radar Movie 1], [Objective1], [Tesla Selected] -> [Tesla Talk], [Ivan Hint], [_Radar Movie 2]
SetupIntro = function()
	RA2.RadarMovie("s05_p01e.bik")
	Trigger.AfterDelay(DateTime.Seconds(3), function()
		if TowerReached then return end
		RA2.Message("MISSION:Sov05a")
	end)

	-- [Tesla Selected] is attached to the comrades' four starting Tesla Troopers.
	local talkers = { }
	Utils.Do(RA2.Tagged("Tesla Selected"), function(a) talkers[ActorKey(a)] = true end)
	RA2.OnSelected(function(a) return talkers[ActorKey(a)] == true end, function()
		if TowerReached then return end
		Trigger.AfterDelay(DateTime.Seconds(2), function() RA2.Speech("Mis_S5_TeslaGuy") end)
	end)

	-- (The original also opens the infantry tab and flashes the Crazy Ivan cameo.)
	RA2.OnSelected(function(a) return a.Type == "ivan" end, function()
		RA2.RadarMovie("s10_p01e.bik")
	end)

	RA2.OnCellTag("_Radar Movie 2", function() RA2.RadarMovie("s05_p02e.bik") end, IsComrade)
end

-- [Player Near Tower], [Objective 2], [Tower Energized], [Final Rush], [Objective 3 Reminder], [Win Timer],
-- [Win Delay], [Cheer], [Win]
SetupTower = function()
	RA2.OnCellTag("Player Near Tower", function(a) TowerReachedBy(a) end, function(a)
		return IsComrade(a) and a.HasProperty("Move")
	end)
end

TowerReachedBy = function()
	if TowerReached or Tower.IsDead then return end
	TowerReached = true
	-- Objective 2 is added before Objective 1 is marked done, or the mission would end right here.
	DefendObjective = USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov05b"))
	USSR.MarkCompletedObjective(TowerObjective)
	RA2.Message("MISSION:Objective1")

	Trigger.AfterDelay(DateTime.Seconds(1), function()
		if Tower.IsDead then return end
		MakeComrade(Tower)
		Tower.GrantCondition("energized")
		TowerEnergized = true
	end)

	Trigger.AfterDelay(DateTime.Seconds(2), function() RA2.Message("MISSION:Sov05b") end)

	Trigger.AfterDelay(DateTime.Seconds(10), function()
		if MissionWon then return end
		FinalRush = true
		AlliesHunt()
		RA2.Message("MISSION:Sov05c")
		AlliesObjective = AlliesObjective or USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov05c"))
		RA2.Every(100, function()
			RA2.Message("MISSION:Sov05c")
			AlliesHunt()
		end, function() return AlliesBeaten end)
	end)

	local watch
	watch = function()
		if #AlliedUnits() > 0 then
			Trigger.AfterDelay(DateTime.Seconds(2), watch)
			return
		end
		AlliesBeaten = true
		RA2.Message("MISSION:Objective2")
		RA2.Message("MISSION:Objective3")
		Trigger.AfterDelay(DateTime.Seconds(25), function()
			if Tower.IsDead then return end
			MissionWon = true
			AlliesObjective = AlliesObjective or USSR.AddPrimaryObjective(RA2.Text("MISSION:Sov05c"))
			USSR.MarkCompletedObjective(AlliesObjective)
			USSR.MarkCompletedObjective(DefendObjective)
		end)
	end
	Trigger.AfterDelay(DateTime.Seconds(2), watch)
end

-- "Destroyed, Units, All" of the Allied house: its infantry and vehicles, including paratroopers still in
-- their plane (GetActors only lists actors in the world).
InFlight = { }
AlliedUnits = function()
	local units = Utils.Where(Allies.GetActors(), function(a)
		return not a.IsDead and a.HasProperty("Move") and a.Type ~= "pdplane"
	end)
	InFlight = Utils.Where(InFlight, function(a) return not a.IsDead and not a.IsInWorld end)
	Utils.Do(InFlight, function(a) units[#units + 1] = a end)
	return units
end

AlliedDrop = function(types, wp)
	Utils.Do(RA2.Paradrop(Allies, types, RA2.WP(wp)), function(a) InFlight[#InFlight + 1] = a end)
end

AlliesHunt = function()
	Utils.Do(AlliedUnits(), function(a)
		if a.IsInWorld and a.HasProperty("Hunt") then
			a.Stop()
			IdleHunt(a)
		end
	end)
end

-- [Start Patrols], [Suicide GI], [Suicide Dies], [Reinforce BG1], [Re-enable Reinforce BG1]
SetupAllies = function()
	Utils.Do(Patrols, function(p)
		local cells = { }
		Utils.Do(p[2], function(n) cells[#cells + 1] = RA2.WP(n) end)
		local team = Reinforcements.Reinforce(Allies, { "e1", "e1" }, { RA2.WP(p[1]) }, 5)
		Utils.Do(team, function(a) a.Patrol(cells, true, 0) end)
	end)

	Trigger.AfterDelay(DateTime.Seconds(20), function()
		local gi = Nearest(Allies.GetActorsByType("e1"), RA2.WP(1))
		if not gi then return end
		SuicideGI = gi
		gi.Stop()
		gi.AttackMove(RA2.WP(3), 2)
		IdleHunt(gi)
		Trigger.OnKilled(gi, function() Reveal(1) end)
	end)

	-- [Reinforce BG1] fires whenever no Allied unit is left (the dropped ones count from the moment the
	-- planes take off); [Re-enable Reinforce BG1] re-arms it 2 s later with the air armada warning.
	local check
	check = function()
		if TowerReached then return end
		Trigger.AfterDelay(DateTime.Seconds(2), check)
		if #AlliedUnits() > 0 then return end
		-- Re_3 IFV Team at BG, Re_6 GIs_2 Tanks Team at G (Droppod teams).
		AirDrops = (AirDrops or 0) + 1
		AlliedDrop({ "fv", "fv", "fv" }, 58)
		AlliedDrop({ "e1", "e1", "e1", "e1", "e1", "e1" }, 6)
		AlliedDrop({ "mtnk", "mtnk" }, 6)
		RA2.Message("MISSION:Sov05a")
		Trigger.AfterDelay(DateTime.Seconds(2), function() RA2.Speech("EVA_EnemyAirArmadaDetected") end)
	end
	Trigger.AfterDelay(DateTime.Seconds(5), check)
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

-- Fires fn once, the first time the player discovers any of the actors ("Discovered by player"). Lamp posts
-- (always visible, no health) count as discovered once a player unit comes within sight of them.
OnFirstDiscovered = function(actors, fn)
	local done = false
	local fire = function(a)
		if done then return end
		done = true
		fn(a)
	end
	Utils.Do(Utils.Where(actors, function(a) return a.HasProperty("Health") end), function(a)
		Trigger.OnDiscovered(a, function(self, discoverer)
			if discoverer == USSR then fire(self) end
		end)
	end)
	local lamps = Utils.Where(actors, function(a) return not a.HasProperty("Health") end)
	if #lamps == 0 then return end
	local check
	check = function()
		if done then return end
		local units = Utils.Where(USSR.GetActors(), function(u) return u.HasProperty("Move") and u.IsInWorld end)
		for _, lamp in ipairs(lamps) do
			local l = lamp.Location
			if Utils.Any(units, function(u) return math.abs(u.Location.X - l.X) <= 6 and math.abs(u.Location.Y - l.Y) <= 6 end) then
				fire(lamp)
				return
			end
		end
		Trigger.AfterDelay(DateTime.Seconds(2), check)
	end
	check()
end

-- [Reveal Way ...], [Flak Trak 2 Discovered], [Transport Discovered], [Full Trak Discovered], [Full Trak Change]
SetupDiscoveries = function()
	for trigger, waypoints in pairs(RevealWays) do
		OnFirstDiscovered(RA2.Tagged(trigger), function()
			Utils.Do(waypoints, Reveal)
		end)
	end

	OnFirstDiscovered(RA2.Tagged("Flak Trak 2 Discovered"), function(htk)
		Reveal(10)
		htk.Owner = USSR
		RA2.Ping(25, HSLColor.Green)
		RA2.Sound("FlakTroopAttackCommand")
		RA2.Speech("EVA_ReinforcementsHaveArrived")
		FlakTrackJoined = true
	end)

	-- Full Transport Team: an amphibious transport with six Tesla Troopers sails to waypoint BJ and unloads;
	-- the team then becomes the player's.
	OnFirstDiscovered(RA2.Tagged("Transport Discovered"), function()
		local result = Reinforcements.ReinforceWithTransport(USSR, "sapc", { "shk", "shk", "shk", "shk", "shk", "shk" },
			{ RA2.WP(11), RA2.WP(61) })
		TransportCraft = result[1]
		TransportTeam = result[2]
		RA2.Reveal(11)
		RA2.Ping(11, HSLColor.Green)
		RA2.Sound("GenSovWaterSelect")
		RA2.Speech("EVA_ReinforcementsHaveArrived")
	end)

	-- Full Trak Team: two Conscripts and three Tesla Troopers (comrades) and a Flak Track that joins the
	-- player itself 2 s later ([Full Trak Change]: 1 Flak Trak Team changes to the player), so it is no comrade.
	OnFirstDiscovered(RA2.Tagged("Full Trak Discovered"), function()
		local cell = RA2.WP(17)
		FullTrakTeam = Reinforcements.Reinforce(USSR, { "e2", "e2", "shk", "shk", "shk", "htk" }, { cell }, 5)
		Utils.Do(FullTrakTeam, function(a) if a.Type ~= "htk" then MakeComrade(a) end end)
		RA2.Reveal(17)
		RA2.Ping(17, HSLColor.Green)
		RA2.Sound("FlakTroopAttackCommand")
		RA2.Speech("EVA_ReinforcementsHaveArrived")
	end)
end

-- [CreateCivCar1Team], [CreateCivCar2Team], [CreateCivCar3Team]: the pickup trucks drive their loops.
SetupTraffic = function()
	local trucks = Drivers.GetActorsByType("pick")
	Utils.Do(CarRoutes, function(route)
		local truck = Nearest(Utils.Where(trucks, function(t) return not IsMarked(t, "driving") end), RA2.WP(route[1]))
		if not truck then return end
		Mark(truck, "driving")
		local loop
		loop = function()
			if truck.IsDead then return end
			Utils.Do(route[2], function(n) truck.Move(RA2.WP(n), 2) end)
			truck.CallFunc(loop)
		end
		Trigger.AfterDelay(DateTime.Seconds(2), loop)
	end)
end

-- [Ambient Ocean], [Ambient City]
SetupAmbience = function()
	local sounds = {
		{ "_Amb_OceanLight", 52 }, { "_Amb_BirdsHarbor", 52 }, { "_Amb_OceanLight", 57 }, { "_Amb_BirdsHarbor", 57 },
		{ "_Amb_OceanLight", 13 }, { "_Amb_BirdsHarbor", 13 },
		{ "_Amb_UrbanMurmur1", 80 }, { "_Amb_UrbanMurmur2", 83 }, { "_Amb_UrbanMurmur1", 28 }, { "_Amb_UrbanMurmur2", 2 },
		{ "_Amb_UrbanMurmur1", 26 }, { "_Amb_UrbanMurmur2", 17 }
	}
	Utils.Do(sounds, function(s) RA2.Ambient(s[1], s[2]) end)
end

CurrentObjective = function()
	if TowerReached then return DefendObjective end
	return TowerObjective
end

-- [Tower Destroyed], [Tower Destroyed Backup], [Player Loses]
SetupFailure = function()
	Trigger.OnKilled(Tower, function()
		if MissionWon then return end
		TowerLost = true
		USSR.MarkFailedObjective(CurrentObjective())
	end)

	-- [Player Loses]: every comrade unit/building (Other3) is gone and so is the Barracks.
	local check
	check = function()
		if MissionWon or TowerLost then return end
		local comrades = Utils.Where(USSR.GetActors(), function(a) return a.HasProperty("Health") and IsComrade(a) end)
		local barracks = Utils.Where(USSR.GetActorsByType("nahand"), function(b) return not b.IsDead end)
		if #comrades == 0 and #barracks == 0 then
			ComradesLost = true
			USSR.MarkFailedObjective(CurrentObjective())
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), check)
	end
	Trigger.AfterDelay(DateTime.Seconds(5), check)
end
