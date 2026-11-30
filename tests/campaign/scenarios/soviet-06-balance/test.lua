-- Balance check for the naval battle the mission hinges on ("Destroy the Allied fleet": 6 destroyers, 3 Aegis
-- cruisers and 6 carriers in Pearl Harbor under Prism Towers and Patriots, then the 13 ships of the Korean
-- fleet). A reacting player: deploys the MCV, buys Typhoons (1600) and Sea Scorpions (600, against the
-- carriers' Hornets) with the starting money left after a base (difficulty money 15000/10000/5000, ~4000 for
-- the base), then one more ship a minute from the refinery (Typhoon and Sea Scorpion in turn),
-- keeps the fleet at home engaging ships that come close until the gift Dreadnoughts arrive, then sails
-- into the harbour as a group, every ship on the enemy ship closest to the group. Pass: every Allied and
-- Korean ship sunk within 30 minutes.

Bought = { easy = { 5, 3 }, normal = { 3, 2 }, hard = { 0, 1 } }
Home = 75

Losses = { }
Kills = { }
Track = function(a, book)
	if IsMarked(a, "tracked") then return end
	Mark(a, "tracked")
	Trigger.OnKilled(a, function(self, killer)
		local k = (killer and not killer.IsDead and killer.Type or (killer and killer.Type) or "?")
		local key = self.Type .. "<" .. k
		book[key] = (book[key] or 0) + 1
	end)
end

Summary = function(book)
	local parts = { }
	for k, n in pairs(book) do parts[#parts + 1] = k .. "=" .. n end
	table.sort(parts)
	return table.concat(parts, " ")
end

Fleet = function()
	return Utils.Where(USSR.GetActorsByTypes({ "sub", "hyd", "dred" }), function(a) return not a.IsDead and a.IsInWorld end)
end

EnemyShips = function()
	return Utils.Where(Utils.Concat(NavalUnits(Allies), NavalUnits(Korea)), function(a) return a.IsInWorld end)
end

Status = function()
	local n = function(p, types) return #Utils.Where(p.GetActorsByTypes(types), function(a) return not a.IsDead end) end
	return string.format("t=%ds player subs %d hyd %d dred %d; Allies dest %d aegis %d carrier %d; Korea %d; losses %s; kills %s",
		math.floor(DateTime.GameTime / 25), n(USSR, { "sub" }), n(USSR, { "hyd" }), n(USSR, { "dred" }), n(Allies, { "dest" }), n(Allies, { "aegis" }),
		n(Allies, { "carrier" }), #NavalUnits(Korea), Summary(Losses), Summary(Kills))
end

RVTest.Setup = function()
	Trigger.OnPlayerLost(USSR, function() RVTest.Fail("player lost: " .. Status()) end)
	Trigger.OnPlayerWon(USSR, function() RVTest.Pass(Difficulty .. ": every ship sunk; " .. Status()) end)
	RVTest.After(1800, function() RVTest.Fail(Difficulty .. ": fleet not sunk after 30 minutes; " .. Status()) end)

	RVTest.WaitFor("MCV landed", 90, function() return MCV ~= nil and MCV.IsInWorld end, function()
		DeployMCV(function() RVTest.Log("MCV deployed") end)
	end)
	-- The shipyard is up at ~3 minutes: what the money left after the base buys, then a Typhoon a minute.
	RVTest.After(180, function()
		local buy = function(t) Reinforcements.Reinforce(USSR, { t }, { SeaEntry.Landing, RA2.WP(Home) }) end
		for _ = 1, Bought[Difficulty][1] do buy("sub") end
		for _ = 1, Bought[Difficulty][2] do buy("hyd") end
		local n = 0
		RA2.Every(60, function()
			n = n + 1
			buy(n % 2 == 1 and "sub" or "hyd")
		end, function() return RVTest.Done end)
	end)

	local tick
	tick = function()
		if RVTest.Done then return end
		Utils.Do(Fleet(), function(a) Track(a, Losses) end)
		Utils.Do(EnemyShips(), function(a) Track(a, Kills) end)
		Act()
		Trigger.AfterDelay(DateTime.Seconds(5), tick)
	end
	RVTest.After(10, tick)

	local log
	log = function()
		if RVTest.Done then return end
		RVTest.Log(Status())
		Trigger.AfterDelay(DateTime.Seconds(60), log)
	end
	RVTest.After(10, log)
end

-- Deploys the MCV like a player would: drive it inland (around waypoint 73, where the camera opens) and
-- deploy; try the next spot if it can't unfold there.
DeployMCV = function(done)
	local spots = { CVec.New(0, 0), CVec.New(3, 0), CVec.New(0, 3), CVec.New(-3, 0), CVec.New(0, -3), CVec.New(4, 4), CVec.New(-4, -4) }
	local i = 0
	local try
	try = function()
		if #USSR.GetActorsByType("nacnst") > 0 then done() return end
		i = i + 1
		if i > #spots or MCV.IsDead then RVTest.Fail("MCV could not deploy") return end
		MCV.Stop()
		MCV.Move(RA2.WP(73) + spots[i], 1)
		MCV.Deploy()
		Trigger.AfterDelay(DateTime.Seconds(25), try)
	end
	try()
end

Act = function()
	local fleet = Fleet()
	if #fleet == 0 then return end
	local x, y = 0, 0
	Utils.Do(fleet, function(a) x, y = x + a.Location.X, y + a.Location.Y end)
	local centre = CPos.New(math.floor(x / #fleet), math.floor(y / #fleet))
	local target = Nearest(EnemyShips(), centre)
	local attacking = DreadsHome or DateTime.GameTime > DateTime.Seconds(900)
	if attacking and not AttackStarted then
		AttackStarted = true
		RVTest.Log("attack starts: " .. Status())
	end
	Utils.Do(fleet, function(a)
		if not a.IsIdle then return end
		if target and (attacking or math.abs(target.Location.X - a.Location.X) + math.abs(target.Location.Y - a.Location.Y) <= 14) then
			a.AttackMove(target.Location, 2)
		else
			a.AttackMove(RA2.WP(Home), 3)
		end
	end)
end
