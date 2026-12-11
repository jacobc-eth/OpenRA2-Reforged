-- Plays the Soviet 06 trigger chain to victory: the landings, the Allied guards and coast guard, deploying
-- the MCV (objective 1 done, objective 2 and the Korean fleet countdown), the countdown running out (the
-- Korean fleet arrives), the airport captured (crates), the Dreadnought reinforcements, real player subs
-- torpedoing an Allied ship in Pearl Harbor, and sinking every Allied and Korean ship.

-- Loaded after the mission script, before WorldLoaded: bring the gift fleet forward (original: 800 s).
GiftFleetDelay = 150

Count = function(player, types)
	return #Utils.Where(player.GetActorsByTypes(types), function(a) return not a.IsDead and a.IsInWorld end)
end

RVTest.Setup = function()
	RVTest.Expect(RA2Data.Strings["mission:sov6a"] ~= nil, "objective text exported from ra2.csf")
	RVTest.Expect(RA2Data.Strings["mission:sov06b"] ~= nil, "timer text exported")
	RVTest.Expect(#NavalUnits(Allies) == 15, "the Allied fleet (" .. #NavalUnits(Allies) .. " ships)")
	if RVTest.Done then return end
	local cash = { easy = 15000, normal = 10000, hard = 5000 }
	RVTest.Expect(USSR.Cash == cash[Difficulty], "starting money " .. USSR.Cash .. " on " .. Difficulty)
	if RVTest.Done then return end
	Trigger.OnPlayerLost(USSR, function() RVTest.Fail("player lost") end)
	Trigger.OnPlayerWon(USSR, function() RVTest.Pass("mission won on " .. Difficulty .. " (landing parties " .. tostring(LandingsSent) .. ")") end)

	local log
	log = function()
		if RVTest.Done then return end
		RVTest.Log(string.format("e2 %d smcv %d shk %d dog %d sapc %d sub %d hyd %d dred %d nacnst %d; timer %s; Korea %d; landing parties %s",
			Count(USSR, { "e2" }), Count(USSR, { "smcv" }), Count(USSR, { "shk" }), Count(USSR, { "dog" }), Count(USSR, { "sapc" }),
			Count(USSR, { "sub" }), Count(USSR, { "hyd" }), Count(USSR, { "dred" }), Count(USSR, { "nacnst" }), tostring(TimerRunning),
			Count(Korea, NavalTypes), tostring(LandingsSent)))
		Trigger.AfterDelay(DateTime.Seconds(20), log)
	end
	log()

	RVTest.WaitFor("start forces landed", 90, function()
		return Count(USSR, { "e2" }) >= 10 and Count(USSR, { "smcv" }) == 1 and Count(USSR, { "shk" }) == 2 and Count(USSR, { "dog" }) == 2
	end, function()
		RVTest.Expect(Count(USSR, { "sub" }) == 3 and Count(USSR, { "hyd" }) == 2, "three subs and two Sea Scorpions")
		RVTest.Expect(#Utils.Where(Allies.GetActorsByType("orca"), function(h) return not h.IsDead end) >= 4, "the four Harriers")
		if RVTest.Done then return end
		-- [StartCoastGuard] fires at 30 s.
		RVTest.WaitFor("coast guard patrols", 40, function()
			return #Utils.Where(CoastGuard.GetActorsByType("cdest"), function(b) return IsMarked(b, "patrol") end) == 4
		end, function()
			DeployMCV(TestObjectives)
		end)
	end)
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

TestObjectives = function()
	RVTest.WaitFor("objective 2 and the countdown", 40, function() return FleetObjective ~= nil and TimerRunning end, function()
		-- Run the countdown out early.
		TimerEnd = DateTime.GameTime + DateTime.Seconds(3)
		RVTest.WaitFor("Korean fleet", 30, function() return KoreanFleetArrived and Count(Korea, NavalTypes) == 13 end, TestAirport)
	end)
end

TestAirport = function()
	local airport = RA2.Tagged("AirportTaken")[1]
	airport.Owner = USSR
	RVTest.WaitFor("airport crates", 10, function() return AirportCaptured end, function()
		RVTest.WaitFor("gift Dreadnoughts home", 240, function() return DreadsHome and Count(USSR, { "dred" }) == 3 end, TestTorpedo)
	end)
end

-- The fleet must be attackable by the player's own ships: two Typhoons fire on a destroyer in the harbour.
TestTorpedo = function()
	local target = Utils.Where(Allies.GetActorsByType("dest"), function(d) return not d.IsDead end)[1]
	local start = target.Health
	Actor.Create("camera.6c0", true, { Owner = USSR, Location = target.Location })
	-- Open water 5-8 cells from the destroyer.
	local spot
	for r = 5, 8 do
		for dx = -r, r do
			for dy = -r, r do
				local c = CPos.New(target.Location.X + dx, target.Location.Y + dy)
				if not spot and math.max(math.abs(dx), math.abs(dy)) == r and Map.TerrainType(c) == "Water" then spot = c end
			end
		end
	end
	RVTest.Expect(spot ~= nil, "open water near the destroyer")
	if RVTest.Done then return end
	local subs = { Actor.Create("sub", true, { Owner = USSR, Location = spot }), Actor.Create("sub", true, { Owner = USSR, Location = spot }) }
	Utils.Do(subs, function(s) s.Attack(target) end)
	RVTest.WaitFor("Typhoons torpedo a destroyer", 120, function() return target.IsDead or target.Health < start end, TestFleet)
end

TestFleet = function()
	Utils.Do(Utils.Concat(NavalUnits(Allies), NavalUnits(Korea)), function(s) if s.IsInWorld then s.Kill() end end)
	RVTest.WaitFor("fleet destroyed", 15, function() return MissionWon end, function()
		RVTest.After(30, function() RVTest.Fail("no victory 30 s after the fleet was sunk") end)
	end)
end
