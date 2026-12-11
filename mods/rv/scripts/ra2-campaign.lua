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

-- EVA / character speech. Lines queue one after another and play louder than effects with the music
-- ducked (Dialogue global, DialogueQueue trait), like the original's advisor voice.
RA2.Speech = function(name, fallback)
	local file = RA2Data.Speech[string.lower(name)]
	if file then
		Dialogue.Play(file)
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

-- Actors within `range` cells (square) of a cell. Map.ActorsInCircle misses actors on these isometric maps.
RA2.ActorsNear = function(cell, range, filter)
	return Utils.Where(Map.ActorsInWorld, function(a)
		if a.IsDead or not a.HasProperty("Location") then return false end
		local l = a.Location
		return math.abs(l.X - cell.X) <= range and math.abs(l.Y - cell.Y) <= range and (not filter or filter(a))
	end)
end

RA2.IsBridgeSection = function(a)
	local t = a.Type
	return (string.sub(t, 1, 5) == "lobrd" or t == "bridge1" or t == "bridge2" or t == "bridgb1" or t == "bridgb2")
end

-- Intact bridge sections near a waypoint (destroyed ones are separate ".dead" placeholder actors).
RA2.BridgeSections = function(n, range)
	return RA2.ActorsNear(RA2.WP(n), range or 2, RA2.IsBridgeSection)
end

-- Destroys bridge sections around a waypoint (the original "Apply 100 damage at" bridge breaking).
RA2.BreakBridge = function(n, range)
	local bridges = RA2.BridgeSections(n, range or 1)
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

-- Centres the starting view (re-applied over the first ticks, in case the game's own initial centring runs
-- after WorldLoaded).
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

-- "Play Ingame Movie": RA2's in-game clips play in the radar window (Bink, from movies01/02.mix).
-- The trigger's movie number N is art.ini [Movies] entry N + 1. Does nothing if the movies aren't installed.
RA2.RadarMovie = function(file, onComplete)
	local ok = pcall(function()
		Media.PlayMovieInRadar(file, function() if onComplete then onComplete() end end)
	end)
	if not ok and onComplete then
		onComplete()
	end
end

-- "Play Sound Effect At" with an _Amb_ loop: an invisible emitter at the waypoint (see ambient.yaml).
RA2.Ambient = function(name, n)
	local actor = RA2Data.Ambients[string.lower(name)]
	if not actor or not RA2Data.Waypoints[n] then
		return nil
	end

	local emitter = Actor.Create(actor, true, { Owner = RA2.Neutral(), Location = RA2.WP(n) })
	RA2.Emitters = RA2.Emitters or { }
	RA2.Emitters[#RA2.Emitters + 1] = { Actor = emitter, Waypoint = n }
	return emitter
end

-- "Stop Sounds At": silence the ambient emitters at a waypoint.
RA2.StopAmbient = function(n)
	Utils.Do(RA2.Emitters or { }, function(e)
		if e.Waypoint == n and not e.Actor.IsDead then
			e.Actor.Destroy()
		end
	end)
end

RA2.Neutral = function()
	return Player.GetPlayer("Neutral")
end

-- "Play Anim At" pointer animations (bridge huts, airport, ...): a beacon for `seconds`.
RA2.Marker = function(n, seconds)
	if RA2.Player and RA2Data.Waypoints[n] then
		Beacon.New(RA2.Player, RA2.WPos(n), DateTime.Seconds(seconds or 6), false)
	end
end

-- A repeating marker until stop() returns true (the original re-triggers the animation every few seconds).
RA2.RepeatMarker = function(n, every, stop)
	if stop() then return end
	RA2.Marker(n, every)
	Trigger.AfterDelay(DateTime.Seconds(every), function() RA2.RepeatMarker(n, every, stop) end)
end

-- "Selected by player": fn(actor) once, when the local player selects any actor accepted by filter.
RA2.OnSelected = function(filter, fn)
	local check
	check = function()
		local selected = Utils.Where(Selection.Actors, function(a) return not a.IsDead and a.Owner == RA2.Player and filter(a) end)
		if #selected > 0 then
			fn(selected[1])
			return
		end
		Trigger.AfterDelay(5, check)
	end
	check()
end

-- "Build ... Type" / "Building exists": fn() once the player owns an actor of one of the types.
RA2.OnOwned = function(types, fn, player)
	local check
	check = function()
		if #(player or RA2.Player).GetActorsByTypes(types) > 0 then
			fn()
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(1), check)
	end
	check()
end

-- fn() once the player owns any actor accepted by filter (e.g. a garrisoned civilian building).
RA2.OnOwnedWhere = function(filter, fn, player)
	local check
	check = function()
		if #Utils.Where((player or RA2.Player).GetActors(), function(a) return not a.IsDead and filter(a) end) > 0 then
			fn()
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), check)
	end
	check()
end

-- A unit that drives/flies along waypoints and leaves (civilian traffic, cargo plane fly-overs).
RA2.Traffic = function(owner, type, waypoints, fromEdge)
	local first = RA2.WP(waypoints[1])
	local path = { fromEdge and Map.ClosestEdgeCell(first) or first }
	for i = 2, #waypoints do
		path[#path + 1] = RA2.WP(waypoints[i])
	end

	local unit = Reinforcements.Reinforce(owner, { type }, { path[1] })[1]
	for i = 2, #path do
		unit.Move(path[i], 2)
	end
	unit.Move(Map.ClosestEdgeCell(path[#path]))
	unit.Destroy()
	return unit
end

-- Scripted production for computer players. Player/actor .Build() go through RV's production queues and
-- built nothing (or one unit) for the computer players.
-- Produce() builds directly at a factory (no cost, like RA2's AI teams in scripted missions) as soon as an exit
-- is free. onBuilt(unit) is called for each finished unit.
-- The production type to build at: RV's factories produce through per-side Production traits
-- (verified: a GI is produced at an Allied Barracks only with "Infantry.Allies"; "Infantry",
-- "Infantry.Shared" and "Soldier" wait forever).
RA2.FactoryCategory = {
	gapile = "Infantry.Allies", nahand = "Infantry.Soviets", yabrck = "Infantry.Yuri",
	gaweap = "Vehicle.Allies", naweap = "Vehicle.Soviets", yaweap = "Vehicle.Yuri",
	gayard = "Ship.Allies", nayard = "Ship.Soviets", yayard = "Ship.Yuri",
	-- Airfields: "Aircraft.Shared" is only enabled with the shared-queue lobby option; with it the AI never
	-- built a Harrier (found in Soviet 12).
	gaairc = "Aircraft.Allies", naheli = "Aircraft.Soviets"
}

RA2.ProductionWaiters = { }

RA2.Produce = function(factory, unitType, onBuilt)
	if not factory or factory.IsDead then
		return false
	end

	-- One OnProduction trigger per factory dispatching to waiting callbacks in order (Lua returns a new
	-- wrapper per call for the same actor, so key by tostring, which includes the actor id).
	local key = tostring(factory)
	if not RA2.ProductionWaiters[key] then
		RA2.ProductionWaiters[key] = { }
		Trigger.OnProduction(factory, function(f, unit)
			local waiters = RA2.ProductionWaiters[key]
			for i, w in ipairs(waiters) do
				if w.Type == unit.Type then
					table.remove(waiters, i)
					if w.Callback then w.Callback(unit) end
					return
				end
			end
		end)
	end

	table.insert(RA2.ProductionWaiters[key], { Type = unitType, Callback = onBuilt })
	factory.Produce(unitType, nil, RA2.FactoryCategory[factory.Type])
	return true
end

-- Builds a team (list of unit types) at the owner's factories: factoryFor(unitType) returns the factory actor
-- type. Each factory builds its share one unit at a time, waiting RA2.BuildSeconds per unit (Produce() itself is
-- instant), so teams take about as long as in the original. done(units) gets the survivors once all are built, or
-- whatever exists after `timeout` seconds (default 180: a lost or blocked factory must not stall the AI).
RA2.BuildSeconds = { Infantry = 5, Vehicle = 10, Ship = 15, Aircraft = 12 }

RA2.BuildTeam = function(owner, unitTypes, factoryFor, done, timeout)
	local built, pending, finished = { }, #unitTypes, false
	local finish = function()
		if finished then return end
		finished = true
		done(RA2.Alive(built))
	end

	if pending == 0 then
		finish()
		return
	end

	-- Group by factory type; each group is built sequentially.
	local queues, order = { }, { }
	Utils.Do(unitTypes, function(t)
		local f = factoryFor(t)
		if not queues[f] then
			queues[f] = { }
			order[#order + 1] = f
		end
		table.insert(queues[f], t)
	end)

	Utils.Do(order, function(factoryType)
		local queue = queues[factoryType]
		local category = string.match(RA2.FactoryCategory[factoryType] or "Infantry", "^[^.]+")
		local delay = DateTime.Seconds(RA2.BuildSeconds[category] or 5)
		local nextUnit
		nextUnit = function(attempt)
			if finished or #queue == 0 then return end
			local factory = Utils.Where(owner.GetActorsByType(factoryType), function(f) return not f.IsDead and f.Owner == owner end)[1]
			if not factory then
				if attempt >= 10 then
					-- Factory gone: give up on its share.
					pending = pending - #queue
					queue = { }
					if pending <= 0 then finish() end
					return
				end
				Trigger.AfterDelay(DateTime.Seconds(3), function() nextUnit(attempt + 1) end)
				return
			end

			local t = table.remove(queue, 1)
			Trigger.AfterDelay(delay, function()
				if finished then return end
				RA2.Produce(factory, t, function(u)
					built[#built + 1] = u
					pending = pending - 1
					if pending <= 0 then finish() else nextUnit(0) end
				end)
			end)
		end
		nextUnit(0)
	end)

	Trigger.AfterDelay(DateTime.Seconds(timeout or 180), finish)
end

-- The original's AI teams for a computer player, built one unit at a time at one factory type:
--   attack groups of `AttackSize` that hunt once complete, and up to `DefenseSize` guards near `DefendCell`.
-- spec = { Factory, Unit, AttackSize, DefenseSize, DefendCell, Delay (ticks between units), Active() }
RA2.AIProduction = function(owner, spec)
	local group, guards = { }, { }
	local step
	step = function()
		local again = function(t) Trigger.AfterDelay(t or spec.Delay or DateTime.Seconds(3), step) end
		if spec.Active and not spec.Active() then return again(DateTime.Seconds(5)) end

		local factory = Utils.Where(owner.GetActorsByType(spec.Factory), function(f) return not f.IsDead and f.Owner == owner end)[1]
		if not factory then return again(DateTime.Seconds(10)) end

		guards = RA2.Alive(guards)
		local defend = (spec.DefenseSize or 0) > #guards
		if not defend and (spec.AttackSize or 0) == 0 then return again(DateTime.Seconds(10)) end

		local timeout = false
		RA2.Produce(factory, spec.Unit, function(u)
			if timeout then return end
			timeout = true
			if defend then
				guards[#guards + 1] = u
				u.AttackMove(spec.DefendCell, 3)
			else
				group[#group + 1] = u
				if #group >= (spec.AttackSize or 0) then
					Utils.Do(group, IdleHunt)
					group = { }
				end
			end
			again()
		end)

		-- A blocked or destroyed factory must not stall the AI forever.
		Trigger.AfterDelay(DateTime.Seconds(60), function()
			if timeout then return end
			timeout = true
			again()
		end)
	end
	step()
end

-- Repeats fn every `seconds` (RA2 "repeat" triggers) until stop() returns true.
RA2.Every = function(seconds, fn, stop)
	Trigger.AfterDelay(DateTime.Seconds(seconds), function()
		if stop and stop() then return end
		fn()
		RA2.Every(seconds, fn, stop)
	end)
end

-- Labels shared by both missions (scanned by the importer).
RA2.Labels = { "MessageText", "EVA_NewObjectiveReceived", "EVA_PrimaryObjectiveAchieved", "EVA_ReinforcementsHaveArrived",
	"EVA_EstablishBattlefieldControl", "EVA_BattlefieldControlOnline", "Bonus", "AirRaidSiren", "NukeSiren", "MISSION:Sov11g" }
