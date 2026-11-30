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

-- Idle defenders fight enemies that come close to their post under the cover of its defences, and don't chase
-- them further out.
local function react()
	Utils.Do(Allies.GetActors(), function(a)
		if a.IsDead or not a.IsInWorld or not a.HasProperty("AttackMove") or not a.IsIdle then return end
		if Attacking and not LabGuards[tostring(a)] then return end
		local post = LabGuards[tostring(a)] and labPost or basePost
		-- V3 launchers shell the base from out of the defences' reach: go for them first.
		local enemy = nearestEnemy(post, 22, { v3 = true }) or nearestEnemy(post, 9)
		if enemy then
			a.AttackMove(enemy.Location, 2)
		elseif math.abs(a.Location.X - post.X) + math.abs(a.Location.Y - post.Y) > 6 then
			a.AttackMove(post, 3)
		end
	end)
end

-- Prism Towers the player adds over time, on free spots in front of the base and by the laboratory.
local towerSpots = { { 122, 17 }, { 116, 18 }, { 128, 18 }, { 111, 24 }, { 106, 80 }, { 133, 27 }, { 104, 72 }, { 122, 45 } }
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
	-- The player repairs damaged buildings and Einstein's laboratory (ClickRepairable) with their money.
	RA2.Every(5, function()
		Utils.Do(Utils.Concat({ Lab }, Allies.GetActors()), function(b)
			if not b.IsDead and b.HasProperty("StartBuildingRepairs") and b.Health < b.MaxHealth then b.StartBuildingRepairs(Allies) end
		end)
	end)
	-- What the player's production would add: two GIs and a Grizzly a minute, a Grizzly for the laboratory every
	-- two minutes, a Prism Tower every two minutes.
	RA2.Every(120, function() if #Allies.GetActorsByType("gacnst") > 0 then buildTower() end end)
	RA2.Every(60, function()
		if #Allies.GetActorsByType("gaweap") > 0 then
			Reinforcements.Reinforce(Allies, { "e1", "e1", "mtnk" }, { basePost }, 5)
		end
	end)
	RA2.Every(120, function()
		if #Allies.GetActorsByType("gaweap") > 0 then
			Utils.Do(Reinforcements.Reinforce(Allies, { "mtnk" }, { basePost, labPost }, 5), function(u) LabGuards[tostring(u)] = true end)
		end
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
			RVTest.Log("minute " .. minute .. ": villages fallen " .. VillagesFallen .. ", yards " .. yards .. ", player units " .. units
				.. ", Soviet units " .. soviets .. ", AI teams " .. AITeamsSent .. ", lab " .. (Lab.IsDead and "dead" or (Lab.Health .. "/" .. Lab.MaxHealth))
				.. ", Einstein squads " .. EinsteinSquadsSent)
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
	Attacking = true
	local started = DateTime.GameTime
	local step
	step = function()
		local left = targets()
		local alive = Utils.Where(force, function(u) return not u.IsDead end)
		if #left == 0 then
			RVTest.Pass("held 14 minutes, then destroyed " .. army.House .. "'s base in " .. math.floor((DateTime.GameTime - started) / 25)
				.. " s (" .. #alive .. " units left)")
			return
		end
		if #alive == 0 then
			RVTest.Fail("the strike force was destroyed with " .. #left .. " Soviet base buildings left")
			return
		end
		local target = Nearest(left, alive[1].Location)
		local cell = ApproachCells(target, alive[1].Location)[1] or target.Location
		Utils.Do(alive, function(u)
			if not u.IsIdle then return end
			if math.abs(u.Location.X - cell.X) + math.abs(u.Location.Y - cell.Y) <= 8 and u.HasProperty("Attack") then
				u.Attack(target, true, true)
			else
				u.AttackMove(cell, 2)
			end
		end)
		RVTest.After(3, step)
	end
	step()
	RVTest.After(360, function() RVTest.Fail("the strike force didn't destroy " .. army.House .. "'s base within 6 minutes (" .. #targets() .. " left)") end)
end
