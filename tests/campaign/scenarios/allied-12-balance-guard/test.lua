-- Allied 12 balance: breaking into the Soviet main base to Romanov's Black Guard (4 Apocalypse tanks, a Tesla
-- Coil, Flak Cannons and Sentry Guns next to the Kremlin) [Objective 2, MammothDead1-4, Kremlin Secured 1] while
-- the Soviet AI sends its teams and fires its superweapons.
-- A reacting player with an economy, starting the push with a mid-game army: the chronoshifted reinforcements
-- (8 IFVs, 8 Grizzlies, 4 Prism Tanks and 4 IFVs), the starting money (12000, +-4000 by difficulty) plus ten
-- minutes of income (25000) spent on Prism Tanks and Grizzlies, then 2500 credits a minute of production (about
-- three Chrono Miners on the map's double-value ore). Siege tactics: the Prism Tanks (range 10) shell the closest
-- Soviet defence from outside Tesla Coil range (7 here), the escort attacks the same objective at close range,
-- stuck units blast the walls; the army regroups at the base until it has 20 units and falls back when it
-- drops below 10. The player's base: Construction Yard, two Power Plants, Barracks, War Factory, Refinery.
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
Prices = { sref = 1200, mtnk = 700 }
Rally = CPos.New(66, 24)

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
			Siege()
		end)
	end)
end

Siege = function()
	local army = Utils.Concat(Utils.Concat(ChronoUnits["IFVs"], ChronoUnits["Grizzlies"]), ChronoUnits["Prisms"])
	local start = DateTime.GameTime
	local cash = Allies.Cash + 25000
	local bought, lost = 0, 0
	local nextBuy = "sref"
	local buy
	buy = function()
		if RVTest.Done or KremlinSecured then return end
		while cash >= Prices[nextBuy] do
			cash = cash - Prices[nextBuy]
			army[#army + 1] = Actor.Create(nextBuy, true, { Owner = Allies, Location = CPos.New(Rally.X - 4 + bought % 8, Rally.Y + 2 + math.floor(bought / 8) % 6) })
			bought = bought + 1
			nextBuy = (bought % 3 == 2) and "mtnk" or "sref"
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

	local report
	report = function()
		if RVTest.Done or KremlinSecured then return end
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
