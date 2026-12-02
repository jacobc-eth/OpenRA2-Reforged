-- The mission's key fight at the original pace, with a player who reacts but doesn't attack: the Soviet
-- invasion must take the German villages (the mission's story needs Soviet bases there), while the player's
-- starting base (with steady reinforcements, as if the player kept building) holds the invaders, the bases' AI
-- teams and Einstein's first assault squad for 14 minutes, and the laboratory survives with the help of the
-- Mirage Tanks and a Grizzly every two minutes guarding it; the player repairs. The production stream (about
-- 2500 credits a minute) is what the starting 10000 and the map's thin ore can pay for. Then the player
-- counterattacks the nearest Soviet base.
local labPost, basePost

local function nearestEnemy(cell, range, types)
	local best, bestD
	Utils.Do(SovietPlayers, function(p)
		Utils.Do(p.GetActors(), function(a)
			if a.IsDead or not a.IsInWorld or not a.HasProperty("Health") or not a.HasProperty("Location") then return end
			if types and not types[a.Type] then return end
			local d = math.max(math.abs(a.Location.X - cell.X), math.abs(a.Location.Y - cell.Y))
			if d <= range and (not best or d < bestD) then best, bestD = a, d end
		end)
	end)
	return best
end

-- V3 launchers shell the base and the laboratory from 18 cells, beyond the defences' reach, and the base's two
-- Patriots can't stop every rocket: on Hard their rockets killed 16 GIs, 10 tanks and then the Construction Yard
-- in minutes 11-14. A player sends a few tanks straight at each launcher that has a base building or the
-- laboratory in reach and lets them rejoin the defence once it is dead.
local hunterTypes = { mtnk = true, sref = true, mgtk = true }
Hunters = { }
local huntTargets = { }
local function dist(a, b) return math.sqrt((a.X - b.X) * (a.X - b.X) + (a.Y - b.Y) * (a.Y - b.Y)) end
local function huntV3s()
	-- Release the hunters of launchers that died.
	for key, h in pairs(Hunters) do
		if h.unit.IsDead or h.target.IsDead or (CounterAttacking and not LabGuards[key]) then Hunters[key] = nil end
	end
	local baseBuildings = Utils.Where(Allies.GetActors(), function(a)
		return not a.IsDead and a.IsInWorld and a.HasProperty("Health") and not a.HasProperty("Move")
			and dist(a.Location, labPost) > 15
	end)
	Utils.Do(SovietPlayers, function(p)
		Utils.Do(p.GetActorsByType("v3"), function(v3)
			if v3.IsDead or not v3.IsInWorld then return end
			-- In reach (18 cells) of the laboratory or of any of the base's buildings: V3s shelled the front Prism
			-- Towers and Pillboxes from over 20 cells off the Construction Yard.
			local nearLab = dist(v3.Location, labPost) <= 20
			local threat = nearLab or Utils.Any(baseBuildings, function(b) return dist(v3.Location, b.Location) <= 19 end)
			if not threat then return end
			local vkey = tostring(v3)
			if not huntTargets[vkey] then
				huntTargets[vkey] = true
				V3sHunted = (V3sHunted or 0) + 1
				Trigger.OnKilled(v3, function(self, killer)
					if killer and killer.Owner == Allies then V3sKilled = (V3sKilled or 0) + 1 end
				end)
				RVTest.Log("V3 launcher of " .. p.InternalName .. " at " .. v3.Location.X .. "," .. v3.Location.Y .. " in reach of the "
					.. (nearLab and "laboratory" or "base") .. ": sending tanks")
			end
			local assigned = 0
			for _, h in pairs(Hunters) do if h.target == v3 then assigned = assigned + 1 end end
			while assigned < 3 do
				local best, bestD
				Utils.Do(Allies.GetActors(), function(a)
					local key = tostring(a)
					if a.IsDead or not a.IsInWorld or not hunterTypes[a.Type] or Hunters[key] then return end
					if (CounterAttacking or LabGuards[key]) and not (LabGuards[key] and nearLab) then return end
					local d = dist(a.Location, v3.Location)
					if d <= 30 and (not best or d < bestD) then best, bestD = a, d end
				end)
				if not best then break end
				Hunters[tostring(best)] = { unit = best, target = v3 }
				HuntersSent = (HuntersSent or 0) + 1
				best.Stop()
				assigned = assigned + 1
			end
		end)
	end)
	-- Once close, a hunter is ordered onto its launcher outright (a player's click; idle-only orders never came
	-- while it traded shots with the launcher's escort), and the order is repeated if it lost the target.
	for _, h in pairs(Hunters) do
		local u, v3 = h.unit, h.target
		local d = dist(u.Location, v3.Location)
		if d <= 6 then
			if not h.attacking or u.IsIdle then
				h.attacking = true
				u.Stop()
				u.Attack(v3, true, true)
			end
		elseif u.IsIdle or h.attacking or not h.dest or dist(h.dest, v3.Location) > 4 then
			h.attacking, h.dest = false, v3.Location
			u.Stop()
			u.Move(v3.Location, 3)
		end
	end
end

-- Idle defenders fight enemies that come close to their post under the cover of its defences, and don't chase
-- them further out.
local function react()
	Utils.Do(Allies.GetActors(), function(a)
		if a.IsDead or not a.IsInWorld or not a.HasProperty("AttackMove") or not a.IsIdle then return end
		if Hunters[tostring(a)] then return end
		if CounterAttacking and not LabGuards[tostring(a)] then return end
		local post = LabGuards[tostring(a)] and labPost or basePost
		-- (V3 launchers, which shell the base from beyond the defences' reach, are the hunters' job, above: sending
		-- every idle defender after them drew the base's army out of its defences' cover, 16 units lost in a minute.)
		local enemy = nearestEnemy(post, 9)
		if enemy then
			a.AttackMove(enemy.Location, 2)
		elseif math.abs(a.Location.X - post.X) + math.abs(a.Location.Y - post.Y) > 6 then
			a.AttackMove(post, 3)
		end
	end)
end

-- Prism Towers the player adds over time, on free spots in front of the base and by the laboratory (the mission's
-- critical structure, so every other one goes there: with the laboratory's towers last, Hard's Einstein squads
-- destroyed it while the army was away attacking).
local towerSpots = { { 122, 17 }, { 106, 80 }, { 116, 18 }, { 104, 72 }, { 128, 18 }, { 111, 24 }, { 133, 27 }, { 122, 45 } }
local powerSpots = { { 110, 30 }, { 134, 32 }, { 111, 37 }, { 133, 36 } }
local function buildAt(spots, type)
	for i, spot in ipairs(spots) do
		local cell = CPos.New(spot[1], spot[2])
		local blocked = #RA2.ActorsNear(cell, 1, function(a) return not a.HasProperty("Move") and a.HasProperty("Health") end) > 0
		if not blocked then
			table.remove(spots, i)
			return Actor.Create(type, true, { Owner = Allies, Location = cell })
		end
	end
end
local function buildTower()
	-- A Power Plant first when the towers would run the base out of power.
	if Allies.PowerProvided - Allies.PowerDrained < 150 then buildAt(powerSpots, "gapowr") end
	for i, spot in ipairs(towerSpots) do
		local cell = CPos.New(spot[1], spot[2])
		local blocked = #RA2.ActorsNear(cell, 1, function(a) return not a.HasProperty("Move") and a.HasProperty("Health") end) > 0
		if not blocked then
			table.remove(towerSpots, i)
			Actor.Create("atesla", true, { Owner = Allies, Location = cell })
			TowersBuilt = (TowersBuilt or 0) + 1
			return
		end
	end
end

RVTest.Setup = function()
	-- Keep the camera on a quiet corner: software rendering of the battles slows the run down a lot.
	RA2.Every(3, function() Camera.Position = RA2.WPos(45) end)
	-- Waypoint 0 is the laboratory (the original centres the camera there when it falls).
	labPost = RA2.WP(0)
	LabGuards = { }
	Utils.Do(Allies.GetActorsByType("mgtk"), function(m) LabGuards[tostring(m)] = true end)
	Trigger.AfterDelay(DateTime.Seconds(60), function()
		Utils.Do(Allies.GetActorsByType("mgtk"), function(m) LabGuards[tostring(m)] = true end)
	end)
	basePost = CPos.New(RA2.WP(98).X, RA2.WP(98).Y - 8)
	Trigger.OnPlayerLost(Allies, function() RVTest.Fail("player lost (lab dead: " .. tostring(Lab.IsDead) .. ", captured: " .. tostring(LabCaptured) .. ")") end)
	RA2.Every(5, react)
	RA2.Every(3, huntV3s)
	-- The player repairs damaged buildings and Einstein's laboratory (ClickRepairable) with their money.
	RA2.Every(5, function()
		Utils.Do(Utils.Concat({ Lab }, Allies.GetActors()), function(b)
			if not b.IsDead and b.HasProperty("StartBuildingRepairs") and b.Health < b.MaxHealth then b.StartBuildingRepairs(Allies) end
		end)
	end)
	-- What the player's production would add: two GIs and a Grizzly a minute (then a Battle Lab tank, below), a
	-- Grizzly for the laboratory every two minutes, a Prism Tower every two minutes.
	RA2.Every(120, function() if #Allies.GetActorsByType("gacnst") > 0 then buildTower() end end)
	-- Against the Soviets' Rhino and V3 armies (with the Classic RA2 ruleset GIs bought at the same rate died by
	-- the dozen under the Rhinos: 28 in one minute on Hard) the player switches to the Battle Lab's tanks once one
	-- stands (about minute 5): a Mirage Tank or a Prism Tank a minute for the same money.
	local buys = 0
	RA2.Every(60, function()
		if #Allies.GetActorsByType("gaweap") > 0 then
			buys = buys + 1
			local types = { "e1", "e1", "mtnk" }
			if buys >= 5 then types = { buys % 2 == 0 and "sref" or "mgtk" } end
			Reinforcements.Reinforce(Allies, types, { basePost }, 5)
		end
	end)
	RA2.Every(120, function()
		if #Allies.GetActorsByType("gaweap") > 0 then
			Utils.Do(Reinforcements.Reinforce(Allies, { "mtnk" }, { basePost, labPost }, 5), function(u)
				-- Keyed like an actor in the world: a fresh reinforcement prints as "mtnk 123 (not in world)".
				LabGuards[(tostring(u):gsub(" %(not in world%)", ""))] = true
			end)
		end
	end)

	-- What the player loses, and to whom (a failed run says what to tune).
	Losses = { }
	local watched = { }
	RA2.Every(2, function()
		Utils.Do(Allies.GetActors(), function(a)
			local key = tostring(a)
			if watched[key] or a.IsDead or not a.HasProperty("Health") then return end
			watched[key] = true
			Trigger.OnKilled(a, function(self, killer)
				local k = self.Type .. "<" .. ((killer and killer.Owner.InternalName .. ":" .. killer.Type) or "?")
				Losses[k] = (Losses[k] or 0) + 1
			end)
		end)
	end)

	local damage = { }
	Utils.Do(Utils.Concat({ Lab }, Allies.GetActorsByTypes({ "gacnst" })), function(b)
		local last = b.Health
		Trigger.OnDamaged(b, function(self, attacker)
			local key = (attacker and not attacker.IsDead) and (attacker.Owner.InternalName .. ":" .. attacker.Type) or "?"
			damage[self.Type .. "<-" .. key] = (damage[self.Type .. "<-" .. key] or 0) + (last - self.Health)
			last = self.Health
		end)
	end)

	local report = function(what)
		local s = ""
		for k, v in pairs(damage) do s = s .. k .. "=" .. v .. " " end
		RVTest.Log(what .. " damage: " .. s)
	end
	Trigger.OnKilled(Lab, function() report("lab destroyed;") end)
	Utils.Do(Armies, function(army)
		RA2.Every(3, function()
			if army.FireSale and not army.FireSaleLogged then
				army.FireSaleLogged = true
				RVTest.Log(army.House .. " fire sale / all to hunt")
			end
		end)
	end)

	for minute = 1, 14 do
		RVTest.After(minute * 60, function()
			local yards = #Allies.GetActorsByType("gacnst")
			local units = #Utils.Where(Allies.GetActors(), function(a) return a.HasProperty("Move") end)
			local soviets = 0
			Utils.Do(SovietPlayers, function(p) soviets = soviets + #Utils.Where(p.GetActors(), function(a) return a.HasProperty("Move") end) end)
			local parts = { }
			for k, v in pairs(Losses) do parts[#parts + 1] = k .. "=" .. v end
			table.sort(parts)
			RVTest.Log("losses so far: " .. table.concat(parts, " "))
			RVTest.Log("minute " .. minute .. ": villages fallen " .. VillagesFallen .. ", yards " .. yards .. ", player units " .. units
				.. ", Soviet units " .. soviets .. ", AI teams " .. AITeamsSent .. ", lab " .. (Lab.IsDead and "dead" or (Lab.Health .. "/" .. Lab.MaxHealth))
				.. ", Einstein squads " .. EinsteinSquadsSent .. ", V3s hunted " .. (V3sHunted or 0) .. " (killed " .. (V3sKilled or 0) .. ", hunters sent " .. (HuntersSent or 0) .. ")")
		end)
	end

	-- The invasion starts about 3:30 in; the villages should fall within six minutes of it.
	RVTest.After(600, function()
		RVTest.Expect(VillagesFallen >= 2, "at least two villages fell to the invasion by 10:00 (" .. VillagesFallen .. ")")
	end)
	RVTest.After(841, function()
		local s = ""
		for k, v in pairs(damage) do s = s .. k .. "=" .. v .. " " end
		RVTest.Log("damage: " .. s)
		RVTest.Expect(not Lab.IsDead and Lab.Owner == Einstein, "the laboratory stands")
		RVTest.Expect(#Allies.GetActorsByType("gacnst") > 0, "the player's Construction Yard stands")
		RVTest.Log("held 14 minutes: lab " .. Lab.Health .. "/" .. Lab.MaxHealth .. ", villages fallen " .. VillagesFallen .. ", AI teams " .. AITeamsSent .. ", towers built " .. tostring(TowersBuilt))
		if not RVTest.Done then Counterattack() end
	end)
end

-- Then the player goes over to the attack (the mission's second objective): a strike force of what 14 minutes of
-- production pay for (6 Prism Tanks, 6 Grizzlies) plus the survivors takes the nearest Soviet base apart: its
-- Construction Yard, factories and defences must fall within six minutes.
Counterattack = function()
	local army = Armies[3]
	local targets = function()
		return Utils.Where(army.Player.GetActorsByTypes({ "nacnst", "nahand", "naweap", "tesla", "nalasr" }), function(a) return not a.IsDead end)
	end
	if #targets() == 0 then
		RVTest.Pass("held 14 minutes; " .. army.House .. " has no base to attack")
		return
	end
	local force = Reinforcements.Reinforce(Allies, { "sref", "sref", "sref", "sref", "sref", "sref", "mtnk", "mtnk", "mtnk", "mtnk", "mtnk", "mtnk" }, { basePost }, 5)
	Utils.Do(Allies.GetActors(), function(a)
		if a.HasProperty("AttackMove") and not a.IsDead and not LabGuards[tostring(a)] then force[#force + 1] = a end
	end)
	-- (Not "Attacking": campaign-global.lua owns a global table of that name, which made every idle-defender order
	-- above skip the base's units from the start.)
	CounterAttacking = true
	local killers = { }
	Utils.Do(force, function(u)
		Trigger.OnKilled(u, function(self, killer)
			local k = self.Type .. "<" .. ((killer and killer.Type) or "?")
			killers[k] = (killers[k] or 0) + 1
		end)
	end)
	local killerSummary = function()
		local parts = { }
		for k, v in pairs(killers) do parts[#parts + 1] = k .. "=" .. v end
		table.sort(parts)
		return table.concat(parts, " ")
	end
	local started = DateTime.GameTime
	Ordered = { }
	local lastCell = { }
	Stuck = function(u)
		local key, l = tostring(u), lastCell[tostring(u)]
		return l and l.X == u.Location.X and l.Y == u.Location.Y
	end
	local step
	step = function()
		local left = targets()
		local alive = Utils.Where(force, function(u) return not u.IsDead end)
		if #left == 0 then
			RVTest.Pass("held 14 minutes, then destroyed " .. army.House .. "'s base in " .. math.floor((DateTime.GameTime - started) / 25)
				.. " s (" .. #alive .. " units left; lost: " .. killerSummary() .. ")")
			return
		end
		if #alive == 0 then
			RVTest.Fail("the strike force was destroyed with " .. #left .. " Soviet base buildings left (lost: " .. killerSummary() .. ")")
			return
		end
		-- The Prism Tanks lead and shell the base's Tesla Coils and Sentry Guns from outside their reach (Prism Tank
		-- 10 cells, Tesla Coil 8) while the rest escorts them; then everything goes for the factories.
		local prisms = Utils.Where(alive, function(u) return u.Type == "sref" end)
		local lead = prisms[1] or alive[1]
		local defences = Utils.Where(left, function(a) return a.Type == "tesla" or a.Type == "nalasr" end)
		local defence = Nearest(defences, lead.Location)
		local target = defence or Nearest(left, lead.Location)
		local cell = ApproachCells(target, lead.Location)[1] or target.Location
		-- V3 launchers by the base shell the Prism Tanks from 18 cells while they work on the coils (Normal: 13
		-- Prism Tanks and the army with them lost to V3 rockets in two minutes): the escorts go for the nearest
		-- launcher within 16 cells of the lead first (the tanks; the GIs stay with the Prism Tanks against Terror Drones),
		-- ordered onto it once close, as a player would.
		local v3, v3d
		Utils.Do(SovietPlayers, function(p)
			Utils.Do(p.GetActorsByType("v3"), function(a)
				if a.IsDead or not a.IsInWorld then return end
				local d = dist(a.Location, lead.Location)
				if d <= 16 and (not v3 or d < v3d) then v3, v3d = a, d end
			end)
		end)
		Utils.Do(alive, function(u)
			if v3 and (u.Type == "mtnk" or u.Type == "mgtk") then
				local key = tostring(u)
				if dist(u.Location, v3.Location) <= 6 then
					if Ordered[key] ~= tostring(v3) or u.IsIdle then
						Ordered[key] = tostring(v3)
						u.Stop()
						u.Attack(v3, true, true)
					end
				elseif u.IsIdle or Ordered[key] ~= "v3 " .. tostring(v3) then
					Ordered[key] = "v3 " .. tostring(v3)
					u.Stop()
					u.Move(v3.Location, 3)
				end
				return
			end
			if not u.IsIdle then return end
			local d = math.abs(u.Location.X - cell.X) + math.abs(u.Location.Y - cell.Y)
			if defence and u.Type ~= "sref" and #prisms > 0 then
				-- Escort: stay with the lead Prism Tank, fighting what comes close.
				if math.abs(u.Location.X - lead.Location.X) + math.abs(u.Location.Y - lead.Location.Y) > 4 then u.AttackMove(lead.Location, 2) end
			elseif d <= 12 and u.HasProperty("Attack") and not (Ordered[tostring(u)] == tostring(target) and Stuck(u)) then
				-- (An order on a target the player can't see yet is dropped: then the unit closes in first.)
				Ordered[tostring(u)] = tostring(target)
				u.Attack(target, true, true)
			else
				Ordered[tostring(u)] = nil
				u.AttackMove(cell, 2)
			end
		end)
		Utils.Do(alive, function(u) lastCell[tostring(u)] = u.Location end)
		if (DateTime.GameTime - started) % DateTime.Seconds(60) < DateTime.Seconds(3) then
			RVTest.Log("assault " .. math.floor((DateTime.GameTime - started) / 25) .. " s: " .. #left .. " targets left, " .. #alive .. " units, lab "
				.. (Lab.IsDead and "dead" or Lab.Health) .. ", lost: " .. killerSummary())
		end
		RVTest.After(3, step)
	end
	-- First the force gathers 15 cells short of the nearest target on the way from the base (outside the coils' and
	-- Sentry Guns' reach) and goes in together: sent straight from wherever they stood, the units arrived one by one
	-- and Hard's base defenders and Terror Drones took 43 of 49 within two minutes. Go when three quarters are there
	-- or after 60 s.
	local first = Nearest(targets(), basePost)
	local dx, dy = basePost.X - first.Location.X, basePost.Y - first.Location.Y
	local len = math.max(1, math.sqrt(dx * dx + dy * dy))
	local staging
	for _, r in ipairs({ 15, 13, 17, 11, 19 }) do
		local c = CPos.New(first.Location.X + math.floor(dx * r / len + 0.5), first.Location.Y + math.floor(dy * r / len + 0.5))
		local t = Map.TerrainType(c)
		if t ~= "Water" and t ~= "Rock" and t ~= "Cliff" and t ~= "Tree" then staging = c break end
	end
	staging = staging or basePost
	local gather
	gather = function()
		local alive = Utils.Where(force, function(u) return not u.IsDead and u.IsInWorld end)
		local there = #Utils.Where(alive, function(u) return dist(u.Location, staging) <= 7 end)
		local waited = math.floor((DateTime.GameTime - started) / 25)
		if (#alive > 0 and there >= #alive * 3 / 4) or waited >= 60 then
			RVTest.Log("strike force gathered at " .. staging.X .. "," .. staging.Y .. ": " .. there .. " of " .. #alive .. " after " .. waited .. " s; "
				.. first.Type .. " at " .. first.Location.X .. "," .. first.Location.Y .. " first")
			step()
			return
		end
		Utils.Do(alive, function(u)
			if u.IsIdle and dist(u.Location, staging) > 5 then u.AttackMove(staging, 3) end
		end)
		RVTest.After(3, gather)
	end
	Utils.Do(force, function(u) if not u.IsDead and u.IsInWorld then u.Stop() end end)
	gather()
	RVTest.After(360, function() RVTest.Fail("the strike force didn't destroy " .. army.House .. "'s base within 6 minutes (" .. #targets() .. " left; lost: " .. killerSummary() .. ")") end)
end
