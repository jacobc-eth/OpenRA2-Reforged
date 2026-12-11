-- Allied 12 balance: breaking into the Soviet main base to Romanov's Black Guard (4 Apocalypse tanks, a Tesla
-- Coil, Flak Cannons and Sentry Guns next to the Kremlin) [Objective 2, MammothDead1-4, Kremlin Secured 1] while
-- the Soviet AI sends its teams and fires its superweapons.
-- A reacting player with an economy, starting the push with a mid-game army: the chronoshifted reinforcements
-- (8 IFVs, 8 Grizzlies, 4 Prism Tanks and 4 IFVs), the starting money (12000, +-4000 by difficulty) plus ten
-- minutes of income (25000) spent on Prism Tanks and Grizzlies, then 2500 credits a minute of production (about
-- three Chrono Miners on the map's double-value ore). Siege tactics: the Prism Tanks (range 10) shell the closest
-- Soviet defence from outside Tesla Coil range (7 here), the escort attacks the same objective at close range,
-- stuck units blast the walls; the army regroups at the base until it has 20 units and falls back when it
-- drops below 10. The player's base: Construction Yard, five Power Plants, Barracks, War Factory, Refinery,
-- Air Force Command, and as base defence three Patriot Missiles and three Prism Towers (8500 of the money; with
-- two, Hard's five-Apocalypse rush on the base finished off the player in one run).
-- Every fourth unit bought is an IFV (every other one while a Kirov is about), lost base structures are
-- rebuilt one at a time, when a Kirov comes over the army or the base the IFVs focus on it while the rest
-- move out from under it, and when an attack team reaches the base the army breaks off and defends it. Without base defence and anti-air the base, or every new unit at the rally
-- point, was lost in some Hard runs: Hard sends two Kirovs at a time at the player's War Factory (measured with
-- RV's stats, whose Kirov has 200x RA2's Strength and 300x its bomb damage: one Kirov left alone killed 58 units;
-- the Classic RA2 ruleset now gives it RA2's 2000/250 at the same 100x scale as the tanks).
-- Pass: the Black Guard falls with the Kremlin standing within 35 minutes of the push (the map's par times are
-- 50/90/130 minutes for the whole mission). The reactor is removed by script (allied-12-balance covers that
-- fight) and the chrono timers are shortened.
-- Measured on Normal with an economy only (2500/min from 12000, no head start, 14-unit groups): after 45
-- minutes 33 of 44 Soviet defences and 46 of 75 units were down, 8 of 9 Black Guard targets left.

Schedule.MCVMovie = 1
Schedule.Countdown = 1
Schedule.ChronoMCV = 1
Schedule.ChronoIFVs = 2
Schedule.GrizzlyWave = 20
Schedule.ChronoGrizzlies = 3
Schedule.PrismWave = 40
Schedule.ChronoPrisms = 3

Defences = { tesla = true, naflak = true, nalasr = true }
Prices = { sref = 1200, mtnk = 700, fv = 600 }
-- gaairc 1000, 3 x gapowr 800, 3 x nasam 500, 3 x atesla 1200
BaseDefenceCost = 8500
Rally = CPos.New(66, 24)
BuyCycle = { "sref", "sref", "mtnk", "fv" }
Prices.gaairc, Prices.gapowr, Prices.nasam, Prices.atesla = 1000, 800, 500, 1200
BaseDefences = { }

RVTest.Setup = function()
	Trigger.OnPlayerLost(Allies, function() RVTest.Fail("player lost" .. (KremlinLost and " (the Kremlin was destroyed)" or "")) end)
	RVTest.WaitFor("SEALs on the ground", 90, function() return #Allies.GetActorsByType("ghost") == 3 end, function()
		CoilGuard.GetActorsByType("napowr")[1].Kill()
		RVTest.WaitFor("all chrono waves", 200, function() return ChronoUnits["Prisms"] ~= nil end, function()
			MCV.Move(CPos.New(56, 20))
			MCV.Deploy()
			-- The rest of the player's base (a single Construction Yard would fall to the first nuclear missile).
			Utils.Do({ { "gapowr", 50, 26 }, { "gapowr", 53, 26 }, { "gapile", 47, 21 }, { "gaweap", 50, 15 }, { "garefn", 44, 26 } }, function(b)
				Actor.Create(b[1], true, { Owner = Allies, Location = CPos.New(b[2], b[3]) })
			end)
			-- Base defence, paid from the siege money (BaseDefenceCost): an Air Force Command (radar), three more
			-- Power Plants, Patriot Missiles over the base and the rally point (the Soviets send Kirovs and Iron
			-- Curtained Apocalypse rushes at the base) and three Prism Towers. Without any, bought units arriving
			-- one by one at the rally point died there and the player was wiped out in some Hard runs.
			-- (Placed once the Construction Yard has unpacked, so they don't land on its site.)
			Trigger.AfterDelay(DateTime.Seconds(20), function()
				Utils.Do({ { "gaairc", CPos.New(44, 18), 3, 6 }, { "gapowr", CPos.New(44, 22), 2, 6 }, { "gapowr", CPos.New(56, 27), 2, 6 },
					{ "nasam", CPos.New(52, 21), 2, 5 }, { "nasam", Rally, 2, 4 }, { "nasam", CPos.New(48, 14), 2, 5 },
					{ "atesla", CPos.New(61, 20), 1, 4 }, { "atesla", CPos.New(60, 27), 1, 4 }, { "gapowr", CPos.New(47, 25), 2, 6 },
					{ "atesla", CPos.New(54, 17), 1, 4 } }, function(b)
					local a = PlaceStructure(b[1], b[2], b[3], b[4])
					if TallyLoss then TallyLoss(a) end
					BaseDefences[#BaseDefences + 1] = { Type = b[1], Cell = a.Location, Actor = a }
				end)
			end)
			Siege()
		end)
	end)
end

Siege = function()
	local army = Utils.Concat(Utils.Concat(ChronoUnits["IFVs"], ChronoUnits["Grizzlies"]), ChronoUnits["Prisms"])
	local start = DateTime.GameTime
	local cash = Allies.Cash + 25000 - BaseDefenceCost
	local bought, lost = 0, 0
	local nextBuy = "sref"
	local buy
	buy = function()
		if RVTest.Done or KremlinSecured then return end
		while cash >= Prices[nextBuy] do
			cash = cash - Prices[nextBuy]
			army[#army + 1] = Actor.Create(nextBuy, true, { Owner = Allies, Location = CPos.New(Rally.X - 4 + bought % 8, Rally.Y + 2 + math.floor(bought / 8) % 6) })
			if TallyLoss then TallyLoss(army[#army]) end
			bought = bought + 1
			-- Two Prism Tanks, a Grizzly and an IFV (anti-air for the Kirovs over the siege) in turn.
			nextBuy = BuyCycle[bought % 4 + 1]
			-- While a Kirov is about, every other unit is an IFV.
			if #EnemyAircraft() > 0 and bought % 2 == 1 then nextBuy = "fv" end
		end
		-- Lost base structures are rebuilt one at a time (the next purchase waits for the money).
		local lostBase = Utils.Where(BaseDefences, function(d) return d.Actor.IsDead end)[1]
		-- (Not while enemies are on the site.)
		if lostBase and #RA2.ActorsNear(lostBase.Cell, 8, function(a) return a.Owner == Soviets and a.HasProperty("Move") end) > 0 then lostBase = nil end
		if lostBase and cash >= Prices[lostBase.Type] and DateTime.GameTime >= (NextRebuild or 0) then
			cash = cash - Prices[lostBase.Type]
			lostBase.Actor = Actor.Create(lostBase.Type, true, { Owner = Allies, Location = lostBase.Cell })
			TallyLoss(lostBase.Actor)
			Rebuilt = (Rebuilt or 0) + 1
			NextRebuild = DateTime.GameTime + DateTime.Seconds(20)
		end
		cash = cash + 2500 / 12
		Trigger.AfterDelay(DateTime.Seconds(5), buy)
	end
	buy()

	local blackGuard = function()
		return Utils.Where(Utils.Concat(Mammoths, BlackGuard.GetActorsByTypes(BlackGuardDefenses)), function(a) return not a.IsDead end)
	end
	local total = #blackGuard()
	local defences = function()
		return Utils.Where(Utils.Concat(Soviets.GetActors(), BlackGuard.GetActors()), function(a) return not a.IsDead and Defences[a.Type] end)
	end
	local enemyUnit = function(a)
		return (a.Owner == Soviets or a.Owner == BlackGuard or a.Owner == CoilGuard) and not a.IsDead and a.HasProperty("Move") and a.HasProperty("Health")
	end
	local attacking = false
	local step
	step = function()
		if KremlinSecured or RVTest.Done then return end
		local alive = Utils.Where(RA2.Alive(army), function(u) return u.IsInWorld end)
		local prisms = Utils.Where(alive, function(u) return u.Type == "sref" end)
		local escort = Utils.Where(alive, function(u) return u.Type ~= "sref" end)
		-- A Kirov over the army or the base: every unit that can hit it (IFVs) fires at it, the rest pull away
		-- from under it (its bombs flatten a tank a drop).
		local kirov
		Utils.Do(EnemyAircraft(), function(k)
			if kirov then return end
			if math.abs(k.Location.X - Rally.X) + math.abs(k.Location.Y - Rally.Y) <= 16 or #Utils.Where(alive, function(u)
				return math.abs(k.Location.X - u.Location.X) + math.abs(k.Location.Y - u.Location.Y) <= 10 end) > 0 then kirov = k end
		end)
		if kirov then
			KirovAlerts = (KirovAlerts or 0) + 1
			Utils.Do(alive, function(u)
				if u.CanTarget(kirov) then
					u.Attack(kirov)
				elseif math.abs(kirov.Location.X - u.Location.X) + math.abs(kirov.Location.Y - u.Location.Y) <= 6 then
					-- Out from under it, 8 cells away from it (it is slow and bombs whatever it passes over).
					local dx, dy = u.Location.X - kirov.Location.X, u.Location.Y - kirov.Location.Y
					if dx == 0 and dy == 0 then dx = 1 end
					u.Stop()
					u.Move(CPos.New(u.Location.X + clamp4(dx * 4) * 2, u.Location.Y + clamp4(dy * 4) * 2), 2)
				end
			end)
		end
		-- An attack team at the base (three or more Soviet units within 12 cells of it): the army breaks off
		-- the siege and defends the base with the Prism Towers, then regroups as usual.
		-- (At most 60 s at a time, so units the army can't get at don't stall the siege for good.)
		local threats = BaseThreats()
		if #threats < 3 then BaseAlertSince = nil end
		if #threats >= 3 and not BaseAlertSince then BaseAlertSince = DateTime.GameTime end
		if #threats >= 3 and DateTime.GameTime - BaseAlertSince > DateTime.Seconds(60) then
			if DateTime.GameTime - BaseAlertSince > DateTime.Seconds(120) then BaseAlertSince = DateTime.GameTime end
		elseif #threats >= 3 then
			local fresh = BaseAlertSince == DateTime.GameTime
			if fresh then BaseAlerts = (BaseAlerts or 0) + 1 end
			attacking = false
			Utils.Do(alive, function(u)
				if kirov and u.CanTarget(kirov) then return end
				local target = Nearest(Utils.Where(threats, function(e) return u.CanTarget(e) end), u.Location)
				if target and fresh then u.Stop() end
				if target and (fresh or u.IsIdle) then u.AttackMove(target.Location, 3) end
			end)
			Trigger.AfterDelay(DateTime.Seconds(3), step)
			return
		end
		if not attacking and #alive >= 20 then attacking = true end
		if attacking and (#prisms == 0 or #alive < 10) then
			-- Too weak to go on: fall back to the base and regroup.
			attacking = false
			Utils.Do(alive, function(u) u.Stop() u.Move(Rally, 4) end)
		end
		if not attacking then
			Utils.Do(alive, function(u) if u.IsIdle then u.AttackMove(Rally, 4) end end)
		else
			-- The next objective: the Black Guard if a Prism Tank is near it, else the defence closest to the front
			-- (the Prism Tank furthest from the base).
			local lead = prisms[1]
			Utils.Do(prisms, function(u)
				if math.abs(u.Location.X - Rally.X) + math.abs(u.Location.Y - Rally.Y) > math.abs(lead.Location.X - Rally.X) + math.abs(lead.Location.Y - Rally.Y) then lead = u end
			end)
			local centre = lead.Location
			local bg = blackGuard()
			local target = Nearest(bg, centre)
			if not target or math.abs(target.Location.X - centre.X) + math.abs(target.Location.Y - centre.Y) > 14 then
				target = Nearest(defences(), centre) or target
			end
			if target then
				Utils.Do(prisms, function(u)
					if not u.IsIdle then return end
					local foe = RA2.ActorsNear(u.Location, 5, enemyUnit)[1]
					-- Orders can only target what the player sees: close in to sight range first.
					if foe then u.Attack(foe, true, true) else Advance(u, target, 9) end
				end)
				Utils.Do(escort, function(u)
					if u.IsIdle then Advance(u, target, 5) end
				end)
			end
		end
		Trigger.AfterDelay(DateTime.Seconds(3), step)
	end
	step()

	-- What the army and the base lose to (a failed run says what to tune).
	Losses = { }
	local tally = function(a)
		Trigger.OnKilled(a, function(self, killer)
			local k = self.Type .. "<" .. (killer and killer.Type or "?")
			Losses[k] = (Losses[k] or 0) + 1
		end)
	end
	Utils.Do(RA2.Alive(army), tally)
	Utils.Do(Allies.GetActors(), function(a) if a.HasProperty("StartBuildingRepairs") then tally(a) end end)
	TallyLoss = tally

	local report
	report = function()
		if RVTest.Done or KremlinSecured then return end
		local parts = { }
		for k, v in pairs(Losses) do parts[#parts + 1] = k .. "=" .. v end
		RVTest.Log("losses: " .. table.concat(parts, " ") .. "; Kirovs " .. #Soviets.GetActorsByType("zep") .. " (alerts " .. tostring(KirovAlerts)
			.. "), base alerts " .. tostring(BaseAlerts) .. ", rebuilt " .. tostring(Rebuilt) .. ", nukes " .. tostring(NukesLaunched)
			.. ", teams " .. table.concat(AITeamNames or { }, ","))
		local alive = RA2.Alive(army)
		RVTest.Log(string.format("siege %ds: army %d (Prism Tanks %d), bought %d, Soviet defences %d, Black Guard %d/%d, Soviet units %d, Kremlin %s",
			(DateTime.GameTime - start) / 25, #alive, #Utils.Where(alive, function(u) return u.Type == "sref" end), bought,
			#defences(), #blackGuard(), total, #Utils.Where(Soviets.GetActors(), function(a) return not a.IsDead and a.HasProperty("Move") end),
			Kremlin.IsDead and "destroyed" or tostring(Kremlin.Health)))
		Trigger.AfterDelay(DateTime.Seconds(60), report)
	end
	report()
	RVTest.WaitFor("the Black Guard falls", 2100, function() return KremlinSecured end, function()
		RVTest.Expect(not Kremlin.IsDead, "the Kremlin survived")
		RVTest.Pass(string.format("Black Guard destroyed after %d s; %d units bought, %d alive", (DateTime.GameTime - start) / 25,
			bought, #RA2.Alive(army)))
	end)
end

-- The Soviet base and the Kremlin are walled in (Soviet walls, Kremlin walls, sandbags, fences): a unit that
-- can't find a way to its target blasts the wall segment next to it that lies closest to the target, as a player
-- would (force-fire).
clamp4 = function(v) return math.max(-4, math.min(4, v)) end
WallTypes = { nawall = true, cakrmw = true, gasand = true, cafncp = true, cafncb = true, gawall = true }
LastCell = { }
Advance = function(u, target, range)
	local key = tostring(u)
	local d = math.abs(target.Location.X - u.Location.X) + math.abs(target.Location.Y - u.Location.Y)
	if d <= range then
		u.Attack(target, true, true)
	else
		local last = LastCell[key]
		if last and last.X == u.Location.X and last.Y == u.Location.Y then
			local walls = RA2.ActorsNear(u.Location, 5, function(a) return WallTypes[a.Type] end)
			local best, bestD
			Utils.Do(walls, function(w)
				local wd = math.abs(target.Location.X - w.Location.X) + math.abs(target.Location.Y - w.Location.Y)
				if wd < d and (not best or wd < bestD) then best, bestD = w, wd end
			end)
			if best then
				Breaches = (Breaches or 0) + 1
				u.Attack(best, true, true)
			else
				-- No way to the target itself: advance a few cells towards it (with some spread) until a wall is close.
				local clamp = function(v) return math.max(-8, math.min(8, v)) end
				local dx = clamp(target.Location.X - u.Location.X) + Utils.RandomInteger(-3, 4)
				local dy = clamp(target.Location.Y - u.Location.Y) + Utils.RandomInteger(-3, 4)
				u.AttackMove(CPos.New(u.Location.X + dx, u.Location.Y + dy), 2)
			end
		else
			-- Head for a cell on this side of the target (a cell inside a building or a crowd can't be pathed to).
			local clamp = function(v) return math.max(-4, math.min(4, v)) end
			u.AttackMove(CPos.New(target.Location.X + clamp(u.Location.X - target.Location.X), target.Location.Y + clamp(u.Location.Y - target.Location.Y)), 2)
		end
	end
	LastCell[key] = u.Location
end

BuildTerrain = { Clear = true, Road = true, Rough = true, DirtRoad = true }
-- Footprints (cells across) of the player's structures; anything else static counts as 4x4.
Footprint = { gapowr = 2, gapile = 3, nasam = 1, atesla = 1, gaairc = 3 }

-- A structure on the free buildable cell closest to the centre, between minRange and maxRange cells away.
-- Cells covered by a structure, prop or tree are skipped, as are cells right next to the player's own.
PlaceStructure = function(type, centre, minRange, maxRange)
	local statics = RA2.ActorsNear(centre, maxRange + 5, function(a) return a.HasProperty("Health") and not a.HasProperty("Move") end)
	local size = Footprint[type] or 4
	local free = function(cell)
		for x = 0, size - 1 do
			for y = 0, size - 1 do
				if not BuildTerrain[Map.TerrainType(cell + CVec.New(x, y))] then return false end
			end
		end
		for _, a in ipairs(statics) do
			local l, s = a.Location, Footprint[a.Type] or 4
			local gap = a.Owner == Allies and 1 or 0
			if cell.X + size > l.X - gap and cell.X < l.X + s + gap and cell.Y + size > l.Y - gap and cell.Y < l.Y + s + gap then return false end
		end
		return true
	end
	local best, bestD
	for dx = -maxRange, maxRange do
		for dy = -maxRange, maxRange do
			local d = math.abs(dx) + math.abs(dy)
			if math.max(math.abs(dx), math.abs(dy)) >= minRange and (not best or d < bestD) then
				local cell = centre + CVec.New(dx, dy)
				if free(cell) then best, bestD = cell, d end
			end
		end
	end
	if not best then
		RVTest.Log("no room for a " .. type .. " near " .. tostring(centre) .. ", placed there anyway")
		best = centre
	end
	local a = Actor.Create(type, true, { Owner = Allies, Location = best })
	RVTest.Log(type .. " at " .. tostring(best))
	return a
end

EnemyAircraft = function()
	return Utils.Where(Soviets.GetActorsByType("zep"), function(k) return not k.IsDead and k.IsInWorld end)
end

BaseCentre = CPos.New(52, 20)

-- Soviet ground units within 12 cells of the base or the rally point.
BaseThreats = function()
	return Utils.Where(Soviets.GetActors(), function(a)
		if a.IsDead or not a.IsInWorld or not a.HasProperty("Move") or not a.HasProperty("Health") or a.Type == "zep" or a.Type == "harv" then return false end
		local l = a.Location
		return (math.abs(l.X - BaseCentre.X) <= 12 and math.abs(l.Y - BaseCentre.Y) <= 12) or (math.abs(l.X - Rally.X) <= 8 and math.abs(l.Y - Rally.Y) <= 8)
	end)
end
