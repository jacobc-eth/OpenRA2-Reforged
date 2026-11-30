-- Balance measurement for the approach (the fight the mission hinges on before the tower): can the
-- starting force with the troops found on the way get a Tesla Trooper to the Paris Tower through the
-- Allied-held city? Played the way the original sets it up: the Crazy Ivan hint (selecting an Ivan plays
-- the Ivan radar movie and flashes the Ivan cameo; the map makes Ivans buildable at the Barracks) says
-- the pillboxes are the Ivans' job.
-- A reacting player: the force waits at a staging point out of the pillboxes' reach and fights the GIs and
-- tanks that come at it there (never chasing anything into a live pillbox's range). Then it assaults the
-- next pillbox on the road (75,36, 60,29, then the two at the tower compound's south gate): two troopers
-- first shoot the barrels next to it from outside its reach (the map's barrels sit by the pillboxes; their
-- chain blast weakens the pillbox and can't catch the assault later), then the troops open fire on it (and on the defenders next to it) to draw its fire, and once they are engaged a Crazy
-- Ivan runs in and plants his bomb; the force then moves on to the next staging point. Lost Ivans are
-- replaced from the Barracks (one unit per 25 s, at RA2 prices), the rest of the money trains Tesla
-- Troopers. The transport and the Flak Track are found by scouting (a camera on them); units that would
-- cross a live pillbox's range to join wait where they are. With the gate open the force clears the area in
-- front of it and the Tesla Troopers walk into the tower's ring.
-- Pass: a trooper reaches the tower within 15 minutes.

ApBoxCells = { { 75, 36 }, { 60, 29 }, { 60, 17 }, { 57, 17 } }
ApStageBoxes = { { 1 }, { 2 }, { 3, 4 } }
ApDanger = 6.5
ApGate = CPos.New(58, 17)

ApDist = function(a, b) return math.sqrt((a.X - b.X) * (a.X - b.X) + (a.Y - b.Y) * (a.Y - b.Y)) end

-- Who kills the player's units, for tuning.
ApWatchLosses = function()
	ApLosses = ApLosses or { }
	Utils.Do(USSR.GetActors(), function(a)
		if a.IsDead or not a.HasProperty("Move") or IsMarked(a, "watched") then return end
		Mark(a, "watched")
		Trigger.OnKilled(a, function(self, killer)
			local k = self.Type .. "<" .. (killer and (killer.Type .. "@" .. killer.Owner.InternalName) or "?")
			ApLosses[k] = (ApLosses[k] or 0) + 1
		end)
	end)
	Trigger.AfterDelay(DateTime.Seconds(2), ApWatchLosses)
end

ApLossSummary = function()
	local parts = { }
	for k, n in pairs(ApLosses or { }) do parts[#parts + 1] = k .. "=" .. n end
	table.sort(parts)
	return table.concat(parts, " ")
end

ApUnits = function(types)
	return Utils.Where(USSR.GetActors(), function(a)
		if a.IsDead or not a.IsInWorld or not a.HasProperty("Move") or not a.HasProperty("Attack") then return false end
		if a.Type == "engineer" or a.Type == "sapc" then return false end
		return types == nil or types[a.Type] == true
	end)
end

ApEnemies = function()
	return Utils.Where(Utils.Concat(Allies.GetActors(), Player.GetPlayer("BadGuy2").GetActors()), function(e)
		return not e.IsDead and e.IsInWorld and e.HasProperty("Health") and e.HasProperty("Move") and e.Type ~= "pdplane"
	end)
end

ApLiveBoxes = function()
	return Utils.Where(Allies.GetActorsByType("gapill"), function(b) return not b.IsDead end)
end

ApCovered = function(cell, boxes)
	return Utils.Any(boxes, function(b) return ApDist(b.Location, cell) <= ApDanger end)
end

-- Would walking straight from one cell to another cross a live pillbox's range?
ApPathSafe = function(from, to, boxes)
	local n = math.max(1, math.ceil(ApDist(from, to)))
	for i = 0, n do
		local c = CPos.New(math.floor(from.X + (to.X - from.X) * i / n + 0.5), math.floor(from.Y + (to.Y - from.Y) * i / n + 0.5))
		if ApCovered(c, boxes) then return false end
	end
	return true
end

-- Barrels within 3 cells of the stage's pillboxes that a unit can shoot from outside every pillbox's reach
-- (4 cells from the barrel towards the staging point), nearest to the staging point first.
ApBarrels = function(targets, hold, boxes)
	local civ = Player.GetPlayer("Civilian1")
	local barrels = Utils.Concat(civ.GetActorsByType("camisc01"), civ.GetActorsByType("camisc02"))
	local list = { }
	Utils.Do(barrels, function(b)
		if b.IsDead or not Utils.Any(targets, function(t) return ApDist(t.Location, b.Location) <= 3 end) then return end
		local d = ApDist(b.Location, hold)
		if d < 1 then return end
		local from = CPos.New(math.floor(b.Location.X + (hold.X - b.Location.X) * 4 / d + 0.5), math.floor(b.Location.Y + (hold.Y - b.Location.Y) * 4 / d + 0.5))
		if Utils.Any(boxes, function(x) return ApDist(x.Location, from) <= 6 end) then return end
		list[#list + 1] = { barrel = b, d = d }
	end)
	table.sort(list, function(a, b) return a.d < b.d end)
	return list
end

-- Cells 4 cells from a pillbox: towards the staging point first, then turning away from that line.
FrontIdx = { }
ApFrontAngles = { 0, 35, -35, 70, -70, 105, -105, 140, -140, 180 }
ApFront = function(cell, hold, i)
	local a = math.atan2(hold.Y - cell.Y, hold.X - cell.X) + math.rad(ApFrontAngles[i])
	return CPos.New(math.floor(cell.X + 4 * math.cos(a) + 0.5), math.floor(cell.Y + 4 * math.sin(a) + 0.5))
end

ApOrders = { }
ApOrderAt = { }
ApOrder = function(u, what, fn)
	-- Re-issue an order only when it changes or the unit fell idle (a player clicking once).
	local key = ActorKey(u)
	if ApOrders[key] == what and not u.IsIdle then return end
	if ApOrders[key] ~= what then ApOrderAt[key] = DateTime.GameTime end
	ApOrders[key] = what
	u.Stop()
	fn()
end

BoxKillers = { }
ApKillerSummary = function()
	local parts = { }
	for k, n in pairs(BoxKillers) do parts[#parts + 1] = k .. "=" .. n end
	table.sort(parts)
	return table.concat(parts, " ")
end

RVTest.Setup = function()
	ApWatchLosses()
	Trigger.OnPlayerLost(USSR, function()
		RVTest.Fail(Difficulty .. ": player lost before reaching the tower; losses " .. ApLossSummary())
	end)
	RVTest.After(2, function()
		ApRouteBoxes = { }
		Utils.Do(ApBoxCells, function(c)
			local box = Utils.Where(Allies.GetActorsByType("gapill"), function(b) return b.Location.X == c[1] and b.Location.Y == c[2] end)[1]
			if not box then RVTest.Fail("no pillbox at " .. c[1] .. "," .. c[2]) end
			ApRouteBoxes[#ApRouteBoxes + 1] = box
			-- Who destroys the route's pillboxes (an Ivan's bomb counts as the Ivan's kill).
			Trigger.OnKilled(box, function(self, killer)
				local k = killer and killer.Type or "?"
				BoxKillers[k] = (BoxKillers[k] or 0) + 1
			end)
		end)
		ApHolds = { CPos.New(83, 43), RA2.WP(9), RA2.WP(21), CPos.New(58, 21) }
		ApInside = CPos.New(57, 13)

		-- Scouting finds the Flak Track and the transport's pickup truck.
		Utils.Do({ "Flak Trak 2 Discovered", "Transport Discovered" }, function(t)
			local a = RA2.Tagged(t)[1]
			if a then Actor.Create("camera.6c0", true, { Owner = USSR, Location = a.Location }) end
		end)

		-- The comrades start with their Guard mission; the Ivans don't bomb on their own.
		Utils.Do(ApUnits(), function(u)
			u.Stop()
			u.Stance = u.Type == "ivan" and "HoldFire" or "Defend"
		end)

		Stage = 1
		StageSince = DateTime.GameTime
		IvansBought, TeslasBought, Planted = 0, 0, { }
		BarrelCount, BarrelsShot = 0, { }
		ApTick()
		RA2.Every(25, ApProduce, function() return RVTest.Done or TowerReached end)
		ApLog()
	end)
	RVTest.After(880, function()
		Utils.Do(ApUnits(), function(u)
			RVTest.Log(string.format("left: %s at %d,%d idle %s order %s", u.Type, u.Location.X, u.Location.Y, tostring(u.IsIdle),
				tostring(ApOrders[ActorKey(u)])))
		end)
	end)
	RVTest.After(900, function()
		RVTest.Fail(string.format("%s: no trooper at the tower after 15 minutes (stage %d, final %s, troopers %d, route pillboxes left %d, Allied units %d; losses %s)",
			Difficulty, Stage or 0, tostring(Final), #USSR.GetActorsByType("shk"), #RA2.Alive(ApRouteBoxes or { }), #AlliedUnits(), ApLossSummary()))
	end)
	RVTest.WaitFor("tower energized", 920, function() return TowerReached end, function()
		RVTest.Pass(string.format("%s: tower reached after %ds; route pillboxes destroyed by %s, barrels shot %d, Ivans bought %d, Teslas bought %d, player units left %d (Tesla Troopers %d), Allied units left %d; losses %s",
			Difficulty, math.floor(DateTime.GameTime / 25), ApKillerSummary(), BarrelCount, IvansBought, TeslasBought, #ApUnits(),
			#USSR.GetActorsByType("shk"), #AlliedUnits(), ApLossSummary()))
	end)
end

ApLog = function()
	if RVTest.Done or TowerReached then return end
	RVTest.Log(string.format("stage %d final %s, units %d (shk %d, ivan %d), cash %d, route pillboxes %d, Allied units %d; losses %s",
		Stage, tostring(Final), #ApUnits(), #USSR.GetActorsByType("shk"), #USSR.GetActorsByType("ivan"), USSR.Cash,
		#RA2.Alive(ApRouteBoxes), #AlliedUnits(), ApLossSummary()))
	Trigger.AfterDelay(DateTime.Seconds(30), ApLog)
end

-- The Barracks: replace lost Ivans while route pillboxes stand, keep money for the Ivans still needed
-- (one per pillbox), spend the rest on Tesla Troopers.
ApProduce = function()
	if Barracks.IsDead then return end
	local boxes = #RA2.Alive(ApRouteBoxes)
	local ivans = #ApUnits({ ivan = true })
	if boxes > 0 and ivans < math.min(2, boxes) and USSR.Cash >= 600 then
		USSR.Cash = USSR.Cash - 600
		IvansBought = IvansBought + 1
		Barracks.Produce("ivan", nil, "Infantry.Soviets")
	elseif USSR.Cash - 500 >= 600 * math.max(0, boxes - ivans) then
		USSR.Cash = USSR.Cash - 500
		TeslasBought = TeslasBought + 1
		Barracks.Produce("shk", nil, "Infantry.Soviets")
	end
end

ApStageTargets = function()
	if Stage > #ApStageBoxes then return { } end
	local list = { }
	Utils.Do(ApStageBoxes[Stage], function(i)
		if not ApRouteBoxes[i].IsDead then list[#list + 1] = ApRouteBoxes[i] end
	end)
	return list
end

ApTick = function()
	if RVTest.Done or TowerReached then return end
	Trigger.AfterDelay(DateTime.Seconds(1), ApTick)

	local targets = ApStageTargets()
	while Stage <= #ApStageBoxes and #targets == 0 do
		Stage = Stage + 1
		StageSince = DateTime.GameTime
				RVTest.Log("stage " .. Stage .. " at " .. math.floor(DateTime.GameTime / 25) .. "s; pillboxes destroyed by " .. ApKillerSummary() .. "; losses " .. ApLossSummary())
		targets = ApStageTargets()
	end
	local hold = ApHolds[Stage]
	local boxes = ApLiveBoxes()
	local enemies = ApEnemies()

	if Stage > #ApStageBoxes and not Final then
		local near = Utils.Where(enemies, function(e) return ApDist(e.Location, ApGate) <= 8 and not ApCovered(e.Location, boxes) end)
		if #near == 0 or DateTime.GameTime - StageSince > DateTime.Seconds(75) then
			Final = true
			RVTest.Log("gate area clear at " .. math.floor(DateTime.GameTime / 25) .. "s: Tesla Troopers go for the tower")
		end
	end

	-- Before the assault, shoot the barrels next to the pillbox from outside its reach: the chain blast
	-- weakens it and can't go off next to the assaulting troops (30 s at most).
	Shooters = { }
	Barrel = nil
	if #targets > 0 and DateTime.GameTime - StageSince < DateTime.Seconds(30) then
		local barrels = ApBarrels(targets, hold, boxes)
		if #barrels > 0 then
			Barrel = barrels[1].barrel
			local candidates = Utils.Where(ApUnits(), function(u) return u.Type ~= "ivan" and ApDist(u.Location, hold) <= 16 end)
			table.sort(candidates, function(a, b)
				local pa, pb = a.Type == "e2" and 0 or 1, b.Type == "e2" and 0 or 1
				if pa ~= pb then return pa < pb end
				return ApDist(a.Location, Barrel.Location) < ApDist(b.Location, Barrel.Location)
			end)
			for i = 1, math.min(2, #candidates) do Shooters[ActorKey(candidates[i])] = true end
			if not BarrelsShot[ActorKey(Barrel)] then
				BarrelsShot[ActorKey(Barrel)] = true
				BarrelCount = BarrelCount + 1
			end
		end
	end

	ApIvans(targets, hold, boxes)
	Utils.Do(ApUnits(), function(u)
		if u.Type ~= "ivan" then ApGroupUnit(u, hold, boxes, enemies, targets) end
	end)
end

ApIvans = function(targets, hold, boxes)
	local ivans = ApUnits({ ivan = true })
	local target = targets[1]
	if target and Planted[ActorKey(target)] and DateTime.GameTime - Planted[ActorKey(target)] < DateTime.Seconds(10) then
		target = nil -- the bomb is ticking
	end
	local engaged = target and Utils.Any(ApUnits(), function(u)
		return u.Type ~= "ivan" and ApDist(u.Location, target.Location) <= 6
	end)
	if target and not Barrel and (engaged or #ApUnits() == #ivans) then
		if not Runner or Runner.IsDead then
			Runner = Nearest(ivans, target.Location)
		end
		if Runner then
			if ApDist(Runner.Location, target.Location) <= 2 and BombBox ~= target then
				BombBox, BombAt = target, DateTime.GameTime
			end
			if Runner.CanTarget(target) then
				ApOrder(Runner, "bomb " .. ActorKey(target), function() Runner.Attack(target) end)
			else
				-- Planted: the pillbox is no Ivan target any more until the bomb goes off.
				Planted[ActorKey(target)] = DateTime.GameTime
				local r = Runner
				ApOrder(r, "back", function() r.Move(hold, 2) end)
				Runner = nil
			end
		end
	end
	Utils.Do(ivans, function(u)
		if u.Stance ~= "HoldFire" then u.Stance = "HoldFire" end
		if u == Runner then return end
		local o = ApOrders[ActorKey(u)]
		if o == "back" and not u.IsIdle then return end
		if ApDist(u.Location, hold) > 4 and (ApDist(u.Location, hold) <= 14 or ApPathSafe(u.Location, hold, boxes)) then
			ApOrder(u, "hold " .. Stage, function() u.Move(hold, 2) end)
		end
	end)
end

ApIgnore = { }
ApGroupUnit = function(u, hold, boxes, enemies, targets)
	local key = ActorKey(u)
	local o = ApOrders[key]
	if u.Stance ~= "Defend" then u.Stance = "Defend" end

	if Final then
		if u.Type == "shk" then
			ApOrder(u, "tower", function() u.Move(RA2.WP(7)) end)
			return
		end
		hold = ApInside
	end

	if Barrel and Shooters[key] then
		local b = Barrel
		ApOrder(u, "barrel " .. ActorKey(b), function() u.Attack(b, true, true) end)
		return
	end

	-- An Ivan at the pillbox: keep clear of his bomb's blast.
	if BombBox and not BombBox.IsDead and DateTime.GameTime - BombAt < DateTime.Seconds(7) and ApDist(u.Location, BombBox.Location) <= 3 then
		ApOrder(u, "clear " .. ActorKey(BombBox), function() u.Move(hold, 2) end)
		return
	end

	-- The assault on the stage's pillbox: the defenders next to the unit first, then the pillbox.
	local box = targets[1]
	if box and not Barrel and ApDist(u.Location, hold) <= 16 then
		-- (Kept out of the actual 5.5-cell range of the other pillboxes: 66,17 is 6 cells from the gate's 60,17.)
		local others = Utils.Where(boxes, function(b) return not Utils.Any(targets, function(t) return t == b end) end)
		if not Utils.Any(others, function(b) return ApDist(b.Location, u.Location) <= 5.5 end) then
			local close = Nearest(Utils.Where(enemies, function(e)
				return ApDist(e.Location, u.Location) <= 5 and u.CanTarget(e) and not ApIgnore[key .. "|" .. ActorKey(e)]
			end), u.Location)
			if close then
				ApOrder(u, "attack " .. ActorKey(close), function() u.Attack(close) end)
			elseif ApDist(u.Location, box.Location) > 5.5 then
				-- Not in sight yet (an Attack order on a pillbox the player hasn't seen does nothing): move up
				-- to a cell 4 cells in front of it. A move onto a blocked cell (a building) ends at once: then
				-- try the next cell around the pillbox.
				local bk = ActorKey(box)
				FrontIdx[bk] = FrontIdx[bk] or 1
				if o == "approach " .. bk .. " " .. FrontIdx[bk] and u.IsIdle and DateTime.GameTime - (ApOrderAt[key] or 0) > DateTime.Seconds(2) then
					FrontIdx[bk] = FrontIdx[bk] % #ApFrontAngles + 1
				end
				local front = ApFront(box.Location, hold, FrontIdx[bk])
				ApOrder(u, "approach " .. bk .. " " .. FrontIdx[bk], function() u.AttackMove(front, 1) end)
			else
				ApOrder(u, "assault " .. ActorKey(box), function() u.Attack(box) end)
			end
			if string.sub(ApOrders[key], 1, 6) == "attack" and DateTime.GameTime - (ApOrderAt[key] or 0) > DateTime.Seconds(20) then
				ApIgnore[key .. "|" .. string.sub(ApOrders[key], 8)] = true
			end
			return
		end
	end

	-- Inside a live pillbox's reach: back off to the staging point.
	if ApCovered(u.Location, boxes) and (ApDist(u.Location, hold) <= 14 or ApPathSafe(u.Location, hold, boxes)) then
		ApOrder(u, "hold " .. Stage, function() u.Move(hold, 2) end)
		return
	end

	-- An attack that got nowhere in 20 s (a target behind walls): give up on that target.
	if o and string.sub(o, 1, 6) == "attack" and DateTime.GameTime - (ApOrderAt[key] or 0) > DateTime.Seconds(20) then
		ApIgnore[key .. "|" .. string.sub(o, 8)] = true
	end

	-- Fight what comes close, unless it stands under a pillbox's cover.
	local target, best
	Utils.Do(enemies, function(e)
		local d = ApDist(e.Location, u.Location)
		if d > 7 or (best and d >= best) or ApCovered(e.Location, boxes) or ApIgnore[key .. "|" .. ActorKey(e)] or not u.CanTarget(e) then return end
		target, best = e, d
	end)
	if target then
		ApOrder(u, "attack " .. ActorKey(target), function() u.Attack(target) end)
		return
	end

	local d = ApDist(u.Location, hold)
	if d > 4 then
		if d <= 14 or ApPathSafe(u.Location, hold, boxes) then
			ApOrder(u, "hold " .. Stage, function() u.Move(hold, 2) end)
		end
	elseif o and string.sub(o, 1, 6) == "attack" then
		ApOrders[key] = nil -- target gone: stand at the staging point and return fire
	end
end
