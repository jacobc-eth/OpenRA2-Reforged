-- The mission's opening fights at the original pace, with a player who reacts but doesn't attack: the Soviet
-- landings, paratroopers and patrols of the first ten minutes [BG2 Invader 1/2, BG2 Para 1-3, Recur Invader
-- 1/2a/2b, ParaTeam 4/5, Sea Attk] against the player's starting base (with steady reinforcements, repairs and
-- rebuilds, as if the player kept building). Then Cuba wakes up and the first nuke falls on the base [StartNukes]
-- (the player pulls the units out of the blast when the missile is launched): the base must still have its
-- Construction Yard and most of its buildings afterwards. Then the intended solution: Chronosphere shifts of
-- Prism Tanks next to the silos (see Assault).
local post, seaPost
local evacuateUntil = 0
local lastNukes = 0

local function dist(a, b)
	return math.sqrt((a.X - b.X) * (a.X - b.X) + (a.Y - b.Y) * (a.Y - b.Y))
end

local function passable(cell)
	local t = Map.TerrainType(cell)
	return t ~= "Water" and t ~= "Cliff" and t ~= "Rock" and t ~= "Tree" and t ~= "Impassable"
end

local function nearestEnemy(cell, range)
	local best, bestD
	Utils.Do({ Soviets, Player.GetPlayer("Elania") }, function(p)
		Utils.Do(p.GetActors(), function(a)
			if a.IsDead or not a.IsInWorld or not a.HasProperty("Health") or not a.HasProperty("Location") then return end
			local d = math.max(math.abs(a.Location.X - cell.X), math.abs(a.Location.Y - cell.Y))
			if d <= range and (not best or d < bestD) then best, bestD = a, d end
		end)
	end)
	return best
end

local function isStrikeForce(a)
	return StrikeForce and StrikeForce[tostring(a)]
end

-- A missile on its way (siren, beacon): the units near its target run out of the blast.
local function evacuate()
	if (NukeLaunches or 0) <= lastNukes or not NukeTarget then return end
	lastNukes = NukeLaunches
	evacuateUntil = DateTime.GameTime + DateTime.Seconds(25)
	local t = NukeTarget
	local moved = 0
	Utils.Do(Allies.GetActors(), function(a)
		if a.IsDead or not a.IsInWorld or not a.HasProperty("Move") or isStrikeForce(a) then return end
		local d = dist(a.Location, t)
		if d >= 12 then return end
		local dx, dy = a.Location.X - t.X, a.Location.Y - t.Y
		if d < 1 then dx, dy, d = 1, 1, 1.4 end
		local cell
		for _, turn in ipairs({ 0, 1, -1, 2, -2, 3, -3, 4 }) do
			local angle = math.atan2(dy, dx) + turn * math.pi / 4
			local c = CPos.New(t.X + math.floor(math.cos(angle) * 14 + 0.5), t.Y + math.floor(math.sin(angle) * 14 + 0.5))
			if passable(c) then cell = c break end
		end
		if cell then
			a.Stop()
			a.Move(cell, 3)
			moved = moved + 1
		end
	end)
	RVTest.Log("nuke launched at " .. t.X .. "," .. t.Y .. ": " .. moved .. " units pulled out of the blast")
end

local function react()
	if DateTime.GameTime < evacuateUntil then return end
	Utils.Do(Allies.GetActors(), function(a)
		if a.IsDead or not a.IsInWorld or not a.HasProperty("AttackMove") or not a.IsIdle or isStrikeForce(a) then return end
		local naval = a.Type == "dlph" or a.Type == "dest" or a.Type == "adest"
		local home = naval and seaPost or post
		local enemy = nearestEnemy(home, 16)
		if enemy then
			a.AttackMove(enemy.Location, 2)
		elseif math.abs(a.Location.X - home.X) + math.abs(a.Location.Y - home.Y) > 10 then
			a.Move(home, 4)
		end
	end)
end

local function isBuilding(a)
	return a.HasProperty("Health") and not a.HasProperty("Move")
end

local function buildings()
	return #Utils.Where(Allies.GetActors(), isBuilding)
end

-- Repairs every damaged building; rebuilds lost ones with the Construction Yard, one at a time (40 s each,
-- paid from the player's money).
local rebuildQueue = { }
local rebuilt = 0
local Costs = { gapowr = 800, gapile = 500, garefn = 2000, gapill = 500, nasam = 1000, gaairc = 1000, gayard = 1000, atesla = 1500 }
local function watchBuilding(b)
	if not Costs[b.Type] then return end
	Trigger.OnKilled(b, function()
		rebuildQueue[#rebuildQueue + 1] = { Type = b.Type, Location = b.Location }
	end)
end

local function maintain()
	Utils.Do(Allies.GetActors(), function(a)
		if not a.IsDead and isBuilding(a) and a.Health < a.MaxHealth and a.HasProperty("StartBuildingRepairs") then
			a.StartBuildingRepairs()
		end
	end)
end

local function rebuildNext()
	local job = rebuildQueue[1]
	if not job or #Allies.GetActorsByType("gacnst") == 0 or Allies.Cash < Costs[job.Type] then return end
	table.remove(rebuildQueue, 1)
	Allies.Cash = Allies.Cash - Costs[job.Type]
	local b = Actor.Create(job.Type, true, { Owner = Allies, Location = job.Location })
	rebuilt = rebuilt + 1
	watchBuilding(b)
end

Schedule.FirstNuke = 30

RVTest.Setup = function()
	-- Keep the camera on a quiet corner: software rendering of the battles slows the run down a lot.
	RA2.Every(3, function() Camera.Position = RA2.WPos(86) end)
	post = RA2.WP(98)
	seaPost = RA2.WP(93)
	Trigger.OnPlayerLost(Allies, function() RVTest.Fail("player lost") end)
	RA2.Every(1, evacuate)
	RA2.Every(5, react)
	RA2.Every(5, maintain)
	RA2.Every(40, rebuildNext)
	Utils.Do(Utils.Where(Allies.GetActors(), isBuilding), watchBuilding)
	-- What the player's production would add with the starting 10000: three GIs a minute, and from the third
	-- minute (a War Factory built) a Grizzly and an IFV a minute.
	RA2.Every(60, function()
		if #Allies.GetActorsByType("gapile") > 0 then
			Reinforcements.Reinforce(Allies, { "e1", "e1", "e1" }, { CPos.New(post.X + 2, post.Y + 2) }, 5)
		end
		if DateTime.GameTime >= DateTime.Seconds(180) and #Allies.GetActorsByType("gacnst") > 0 then
			Reinforcements.Reinforce(Allies, { "mtnk", "fv" }, { CPos.New(post.X - 2, post.Y + 2) }, 5)
		end
	end)
	local startBuildings
	RVTest.After(1, function() startBuildings = buildings() end)
	for minute = 1, 11 do
		RVTest.After(minute * 60, function()
			local units = #Utils.Where(Allies.GetActors(), function(a) return a.HasProperty("Move") end)
			local soviets = #Utils.Where(Soviets.GetActors(), function(a) return a.HasProperty("Move") and a.IsInWorld end)
			RVTest.Log("minute " .. minute .. ": buildings " .. buildings() .. "/" .. startBuildings .. " (" .. rebuilt .. " rebuilt), yards " .. #Allies.GetActorsByType("gacnst")
				.. ", player units " .. units .. ", Soviet units " .. soviets .. ", landings " .. Landings .. "/" .. tostring(LandingsLanded)
				.. ", paradrops " .. Paradrops .. ", nukes " .. tostring(NukeLaunches) .. ", cash " .. Allies.Cash)
		end)
	end
	RVTest.After(600, function()
		RVTest.Expect(#Allies.GetActorsByType("gacnst") > 0, "the Construction Yard survives the first ten minutes")
		RVTest.Expect(buildings() * 4 >= startBuildings * 3, "three quarters of the base stand after ten minutes (" .. buildings() .. "/" .. startBuildings .. ")")
		CubaRevealed()
	end)
	local beforeNuke
	RVTest.After(625, function() beforeNuke = buildings() end)
	RVTest.After(690, function()
		RVTest.Expect((NukeLaunches or 0) >= 1, "the first nuke was launched")
		RVTest.Expect(#Allies.GetActorsByType("gacnst") > 0, "the Construction Yard survives the first nuke")
		RVTest.Expect(buildings() * 2 >= startBuildings, "half the base stands after the first nuke (" .. buildings() .. "/" .. startBuildings .. ")")
		RVTest.Log("base held: " .. buildings() .. "/" .. startBuildings .. " buildings (" .. beforeNuke .. " before the nuke, " .. rebuilt
			.. " rebuilt), landings " .. Landings .. ", paradrops " .. Paradrops)
		if not RVTest.Done then Assault() end
	end)
end

-- The intended solution: the Chronosphere drops Prism Tanks near the silos, nine vehicles a shift (its 3x3 area),
-- one shift each time it has recharged ([ChronoSphereSpecial] RechargeTime=5: about 3 minutes), three shifts at
-- most (27 tanks: what the player can build by the time Cuba wakes up). Like a player, each shift lands on open
-- ground out of the Tesla Coils' reach (8 cells; Prism Tanks fire 10), as close to a silo and as far from the
-- Soviet troops as possible; the tanks fire at a silo whenever one is in range, else fight off units that close
-- in, burn down the Coils covering the silos from outside their range, and move on the silos. The silos must fall.
StrikeForce = { }

local function siloCenter(s) return CPos.New(s.Location.X + 1, s.Location.Y + 1) end

local function landingSpot(silos)
	local coils = Utils.Where(Soviets.GetActorsByType("tesla"), function(c) return not c.IsDead end)
	local troops = Utils.Where(Soviets.GetActors(), function(a) return not a.IsDead and a.IsInWorld and a.HasProperty("Move") end)
	local blocked = { }
	Utils.Do(Map.ActorsInWorld, function(a)
		if a.IsDead or a.HasProperty("Move") or not a.HasProperty("Health") or not a.HasProperty("Location") then return end
		for x = a.Location.X, a.Location.X + 2 do
			for y = a.Location.Y, a.Location.Y + 2 do blocked[x .. "," .. y] = true end
		end
	end)
	local centers = { }
	Utils.Do(silos, function(s) centers[#centers + 1] = siloCenter(s) end)
	local origin = centers[1]
	local best, bestScore
	for x = origin.X - 16, origin.X + 16 do
		for y = origin.Y - 16, origin.Y + 16 do
			local c = CPos.New(x, y)
			local ok = true
			for dx = -1, 1 do
				for dy = -1, 1 do
					local cc = CPos.New(x + dx, y + dy)
					if ok and (blocked[cc.X .. "," .. cc.Y] or not passable(cc)) then ok = false end
				end
			end
			if ok then
				local coilD = 99
				Utils.Do(coils, function(k) coilD = math.min(coilD, dist(k.Location, c)) end)
				local siloD = 99
				Utils.Do(centers, function(s) siloD = math.min(siloD, dist(s, c)) end)
				if coilD > 9.5 then
					local enemies = #Utils.Where(troops, function(t) return dist(t.Location, c) <= 7 end)
					local score = enemies * 10 + siloD + (siloD <= 10.5 and 0 or 1000)
					if not best or score < bestScore then best, bestScore = c, score end
				end
			end
		end
	end
	return best or CPos.New(origin.X - 8, origin.Y + 10)
end

Assault = function()
	local force = { }
	local waves = 0
	local killers = { }
	local coilsAtStart = #Soviets.GetActorsByType("tesla")
	local orders = { }
	local wave = function()
		local silos = Utils.Where(NukeSilos, function(s) return not s.IsDead end)
		if #silos == 0 then return end
		waves = waves + 1
		local spot = landingSpot(silos)
		local near = #Utils.Where(Soviets.GetActors(), function(a) return not a.IsDead and a.IsInWorld and a.HasProperty("Move") and dist(a.Location, spot) <= 12 end)
		RVTest.Log("shift " .. waves .. " lands at " .. spot.X .. "," .. spot.Y .. ": " .. #silos .. " silos, " .. #Soviets.GetActorsByType("tesla")
			.. " Tesla Coils, " .. near .. " Soviet units within 12 cells")
		for dx = -1, 1 do
			for dy = -1, 1 do
				local u = Actor.Create("sref", true, { Owner = Allies, Location = CPos.New(spot.X + dx, spot.Y + dy) })
				force[#force + 1] = u
				StrikeForce[tostring(u)] = true
				Trigger.OnKilled(u, function(self, killer)
					local k = (killer and killer.Type) or "?"
					killers[k] = (killers[k] or 0) + 1
				end)
			end
		end
	end
	local killerSummary = function()
		local parts = { }
		for k, n in pairs(killers) do parts[#parts + 1] = k .. "=" .. n end
		table.sort(parts)
		return table.concat(parts, " ")
	end
	wave()
	local started = DateTime.GameTime
	local step
	step = function()
		local silos = Utils.Where(NukeSilos, function(s) return not s.IsDead end)
		local alive = Utils.Where(force, function(u) return not u.IsDead end)
		local coils = Utils.Where(Soviets.GetActorsByType("tesla"), function(c) return not c.IsDead end)
		if #silos == 0 then
			RVTest.Pass("base held, then " .. waves .. " Chronosphere shifts of Prism Tanks destroyed the silos in "
				.. math.floor((DateTime.GameTime - started) / 25) .. " s (" .. #alive .. "/" .. #force .. " tanks left, Tesla Coils "
				.. #coils .. "/" .. coilsAtStart .. "; tanks lost to: " .. killerSummary() .. ")")
			return
		end
		if #alive == 0 and waves >= 3 then
			RVTest.Fail("three shifts of Prism Tanks were destroyed with " .. #silos .. " silos left (Tesla Coils " .. #coils .. "/"
				.. coilsAtStart .. "; tanks lost to: " .. killerSummary() .. ")")
			return
		end
		local centers = { }
		Utils.Do(silos, function(s) centers[#centers + 1] = siloCenter(s) end)
		local covering = Utils.Where(coils, function(k)
			return Utils.Any(centers, function(c) return dist(k.Location, c) <= 10 end)
		end)
		local troops = Utils.Where(Soviets.GetActors(), function(a)
			return not a.IsDead and a.IsInWorld and a.HasProperty("Move") and a.HasProperty("Health")
		end)
		Utils.Do(alive, function(u)
			-- A silo in range comes first: that's what the shift is for.
			local target, bestD
			local silo = Nearest(silos, u.Location)
			if silo and dist(siloCenter(silo), u.Location) <= 10.5 then target, bestD = silo, 0 end
			if not target then Utils.Do(troops, function(t)
				local d = dist(t.Location, u.Location)
				if d <= 6 and (not bestD or d < bestD) then target, bestD = t, d end
			end) end
			if not target then
				local coil = Nearest(covering, u.Location)
				if coil and dist(coil.Location, u.Location) <= 16 then target = coil else target = Nearest(silos, u.Location) end
			end
			if not target then return end
			local key = tostring(u)
			if orders[key] ~= tostring(target) or u.IsIdle then
				orders[key] = tostring(target)
				u.Stop()
				u.Attack(target, true, true)
			end
		end)
		RVTest.After(2, step)
	end
	step()
	RVTest.After(172, wave)
	RVTest.After(344, wave)
	RVTest.After(120, function()
		RVTest.Log("2 min into the assault: silos " .. #Utils.Where(NukeSilos, function(s) return not s.IsDead end) .. ", tanks "
			.. #Utils.Where(force, function(u) return not u.IsDead end) .. "/" .. #force .. ", lost to: " .. killerSummary())
	end)
	RVTest.After(540, function() RVTest.Fail("the silos still stand 9 minutes into the assault (lost to: " .. killerSummary() .. ")") end)
end
