--[[
   Copyright (c) The OpenRA Developers and Contributors
   This file is part of OpenRA, which is free software. It is made
   available to you under the terms of the GNU General Public License
   as published by the Free Software Foundation, either version 3 of
   the License, or (at your option) any later version. For more
   information, see COPYING.
]]

-- Shared helpers for the original Red Alert 2 campaign missions.
-- Map data (waypoints, cell tags, tagged actors) and all original text/speech come from mission-data.lua,
-- which is generated from the player's own game files when the game starts (ImportRA2MissionCommand).
-- Every quoted string literal in these scripts is used to decide which strings/speech/sounds to export,
-- so refer to original labels verbatim (e.g. "MISSION:All01a", "Mis_A1_EvaReachFort", "MessageText").

RA2 = {}

RA2.WP = function(n)
	return RA2Data.Waypoints[n]
end

RA2.WPos = function(n)
	return Map.CenterOfCell(RA2Data.Waypoints[n])
end

RA2.Text = function(label)
	return RA2Data.Strings[string.lower(label)] or label
end

RA2.Sound = function(name)
	local files = RA2Data.Sounds[string.lower(name)]
	if files then
		Media.PlaySound(Utils.Random(files))
	end
end

-- EVA / character speech. Uses the original line if available, otherwise the given RV notification.
RA2.Speech = function(name, fallback)
	local file = RA2Data.Speech[string.lower(name)]
	if file then
		Media.PlaySound(file)
	elseif fallback and RA2.Player then
		Media.PlaySpeechNotification(RA2.Player, fallback)
	end
end

RA2.Message = function(label, color)
	RA2.Sound("MessageText")
	-- Passing nil for the optional color does not convert, so leave it out entirely.
	if color then
		Media.DisplayMessage(RA2.Text(label), "Mission", color)
	else
		Media.DisplayMessage(RA2.Text(label), "Mission")
	end
end

RA2.Ping = function(n, color)
	if RA2.Player and RA2Data.Waypoints[n] then
		Radar.Ping(RA2.Player, RA2.WPos(n), color or HSLColor.Yellow)
	end
end

-- "Reveal around waypoint": a permanent shroud reveal for the player.
RA2.Reveal = function(n, camera)
	if not RA2Data.Waypoints[n] then
		return nil
	end

	return Actor.Create(camera or "camera.6c0", true, { Owner = RA2.Player, Location = RA2.WP(n) })
end

RA2.Tagged = function(triggerName)
	local actors = { }
	Utils.Do(RA2Data.TaggedActors[triggerName] or { }, function(name)
		local a = Map.NamedActor(name)
		if a and not a.IsDead then
			actors[#actors + 1] = a
		end
	end)
	return actors
end

-- Fires once when an actor matching filter (default: owned by the player) enters a cell tag's cells.
RA2.OnCellTag = function(triggerName, fn, filter)
	local cells = RA2Data.CellTags[triggerName]
	if not cells then
		return false
	end

	filter = filter or function(a) return a.Owner == RA2.Player end
	Trigger.OnEnteredFootprint(cells, function(a, id)
		if filter(a) then
			Trigger.RemoveFootprintTrigger(id)
			fn(a)
		end
	end)

	return true
end

RA2.Alive = function(actors)
	return Utils.Where(actors, function(a) return not a.IsDead end)
end

RA2.ChangeOwner = function(actors, owner)
	Utils.Do(actors, function(a)
		if not a.IsDead then
			a.Owner = owner
		end
	end)
end

RA2.Flash = function(actors)
	Utils.Do(actors, function(a)
		if not a.IsDead then
			a.Flash(HSLColor.White, 6, 4)
		end
	end)
end

-- Paratroopers delivered by a cargo plane flying in from the closest map edge. Returns the dropped units.
-- onLanded(unit) is called for each unit as it lands.
RA2.Paradrop = function(owner, types, target, onLanded)
	local entry = Map.ClosestEdgeCell(target)
	-- Paradrop() queues the flight, the drop and leaving the map itself, so no exit path here
	-- (ReinforceWithTransport would queue the exit before the drop).
	local plane = owner == RA2.Player and "pdplane.reinforcements" or "pdplane"
	local result = Reinforcements.ReinforceWithTransport(owner, plane, types, { entry }, nil,
		function(transport, cargo)
			transport.Paradrop(target)
		end)
	local cargo = result[2] or { }
	Utils.Do(cargo, function(c)
		Trigger.OnAddedToWorld(c, function()
			RA2.Landed = (RA2.Landed or 0) + 1
			if onLanded then onLanded(c) end
		end)
	end)
	return cargo
end

-- Destroys bridge sections around a waypoint (the original "Apply 100 damage at" bridge breaking).
RA2.BreakBridge = function(n, range)
	local bridges = Map.ActorsInCircle(RA2.WPos(n), WDist.FromCells(range or 2), function(a)
		return string.sub(a.Type, 1, 5) == "lobrd" and not a.IsDead
	end)
	Utils.Do(bridges, function(b) b.Kill() end)
	return #bridges
end

-- Units that attack-move along waypoints and then hunt.
RA2.AttackVia = function(actors, waypoints)
	Utils.Do(actors, function(a)
		if a.IsDead then return end
		Utils.Do(waypoints, function(n)
			a.AttackMove(RA2.WP(n), 2)
		end)
		IdleHunt(a)
	end)
end

-- Something re-centres the initial view during the first ticks (measured: a position set in WorldLoaded or
-- one tick later is gone by tick 100, one set at tick 100 sticks), so set it again a little later.
RA2.FocusCamera = function(pos)
	Camera.Position = pos
	Utils.Do({ 1, 10, 25 }, function(t)
		Trigger.AfterDelay(t, function() Camera.Position = pos end)
	end)
end

RA2.InitPlayer = function(player)
	RA2.Player = player
	InitObjectives(player)

	-- Starting credits from the original houses.
	for name, credits in pairs(RA2Data.Credits or { }) do
		local p = Player.GetPlayer(name)
		if p then
			p.Cash = credits
		end
	end
end

-- Repeats an objective reminder like the original (every `interval` seconds until `stop()` returns true).
RA2.Reminder = function(label, wp, interval, stop)
	Trigger.AfterDelay(DateTime.Seconds(interval), function()
		if stop() then return end
		RA2.Message(label)
		RA2.Ping(wp)
		RA2.Reminder(label, wp, interval, stop)
	end)
end

-- Builds infantry/vehicles for a computer player from its factories and sends groups to attack.
RA2.AttackWaves = function(owner, types, groupSize, delay, isActive)
	local group = { }
	local function produce()
		if not isActive() then
			Trigger.AfterDelay(DateTime.Seconds(5), produce)
			return
		end

		local buildable = Utils.Where(types, function(t) return #owner.GetActorsByType(t.Factory) > 0 end)
		if #buildable == 0 then
			return
		end

		local t = Utils.Random(buildable)
		owner.Build({ t.Unit }, function(units)
			Utils.Do(units, function(u) group[#group + 1] = u end)
			if #group >= groupSize then
				Utils.Do(group, IdleHunt)
				group = { }
			end
			Trigger.AfterDelay(delay, produce)
		end)
	end

	produce()
end

-- Labels shared by both missions (scanned by the importer).
RA2.Labels = { "MessageText", "EVA_NewObjectiveReceived", "EVA_PrimaryObjectiveAchieved", "EVA_ReinforcementsHaveArrived",
	"EVA_EstablishBattlefieldControl", "EVA_BattlefieldControlOnline", "Bonus", "AirRaidSiren", "NukeSiren", "MISSION:Sov11g" }
