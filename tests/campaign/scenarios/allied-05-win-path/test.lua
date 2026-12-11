-- Plays the Allied 05 trigger chain to victory: Tanya handed over, the Spies flown in, the disguise hints,
-- Objective 1, a fresh Spy drop after all Spies are lost, the Tesla Coil warnings and the reactor hint, rescued
-- soldiers, prisoners and cows, a cut reactor, the Spy hunters, then a Spy infiltrates the Battle Lab, Objective 2
-- is given, Tanya blows up one silo and a rescued Engineer captures the other (real orders, real paths), and the
-- mission is won. Player units are invulnerable.

local near = function(cell, dx, dy) return CPos.New(cell.X + dx, cell.Y + dy) end

RVTest.Setup = function()
	RVTest.Expect(Tanya ~= nil, "Tanya found")
	RVTest.Expect(Lab ~= nil and Lab.Type == "natech", "Battle Lab found")
	RVTest.Expect(Silos[1] ~= nil and Silos[2] ~= nil and Silos[1].Type == "namisl", "both silos found")
	RVTest.Expect(RA2Data.Strings["mission:all05a"] ~= nil, "objective text exported from ra2.csf")
	RVTest.Expect(RA2Data.Speech["mis_a5_evaspyhint"] ~= nil, "EVA lines exported from eva.ini")
	if RVTest.Done then return end

	Trigger.OnPlayerLost(Allies, function() RVTest.Fail("player lost") end)
	Trigger.OnPlayerWon(Allies, function()
		RVTest.Expect(SiloDone[1] == "destroyed" and SiloDone[2] == "captured", "one silo destroyed, one captured")
		RVTest.Pass("mission won")
	end)

	RVTest.WaitFor("Tanya handed over", 10, function() return Tanya.Owner == Allies end, function() end)
	RVTest.WaitFor("three Spies landed and handed over", 90, function() return #Allies.GetActorsByType("spy") == 3 end, function()
		RVTest.After(10, function()
			-- All Spies lost: a new helicopter brings three more.
			Utils.Do(Allies.GetActorsByType("spy"), function(s) s.Kill() end)
			RVTest.WaitFor("second Spy drop", 60, function() return SpyDrops == 2 end, function()
				RVTest.WaitFor("new Spies handed over", 90, function() return #Allies.GetActorsByType("spy") == 3 end, Scouting)
			end)
		end)
	end)
	RVTest.WaitFor("Objective 1", 90, function() return Objective1 ~= nil end, function() end)
	RVTest.WaitFor("Spy hunters sent", 200, function() return (HunterTeams or 0) >= 1 end, function() HuntersChecked = true end)
end

Scouting = function()
	-- Rescues: the prisoners' and the cows' barrels, the two groups of survivors.
	RA2.Tagged("Prisoners 1")[1].Kill()
	RA2.Tagged("Cow 1")[1].Kill()
	Utils.Do({ "Rebels 1b", "Rebels 2b" }, function(t)
		local a = RA2.Tagged(t)[1]
		Actor.Create("e1", true, { Owner = Allies, Location = near(a.Location, 1, 1) })
	end)
	RVTest.WaitFor("prisoners join", 10, function() return PrisonersFreed end, function()
		RVTest.Expect(RA2.Tagged("Prisoners 1b")[1].Owner == Allies, "the prisoners' tank is the player's")
	end)
	RVTest.WaitFor("cows rescued", 10, function() return CowsRescued end, function() end)
	RVTest.WaitFor("both survivor groups join", 10, function() return Rescued == 2 end, function()
		RVTest.Expect(RA2.Tagged("Rebels 2b")[1].Owner == Allies, "survivors are the player's")
	end)

	-- Tesla Coil warnings and the reactor hint.
	Utils.Do({ "Tesla Coil Spotted 1", "Tesla Coil Spotted 3" }, function(t)
		local c = RA2.Tagged(t)[1]
		Actor.Create("e1", true, { Owner = Allies, Location = near(c.Location, 2, 2) })
	end)
	RVTest.WaitFor("Tesla Coils announced", 10, function() return (TeslasSpotted or 0) >= 2 end, function() end)
	RVTest.EnterCellTag("Enable Hint:Power1d", Allies)
	RVTest.WaitFor("Spy sabotage hint", 5, function() return PowerHintGiven end, function() end)

	-- [No Power Plants]: the Red base's reactors gone.
	Utils.Do(RedTeam.GetActorsByType("napowr"), function(p) p.Kill() end)
	RVTest.WaitFor("Red base's hidden reactor cut", 10, function() return (ReactorsCut or 0) >= 1 end, Infiltrate)
end

Infiltrate = function()
	RVTest.WaitFor("hunters checked", 200, function() return HuntersChecked end, function()
		-- One of the player's Spies walks into the Battle Lab.
		local spy = Utils.Where(Allies.GetActorsByType("spy"), function(s) return not s.IsDead and s.IsInWorld end)[1]
		RVTest.Expect(spy ~= nil, "a Spy to infiltrate with")
		if RVTest.Done then return end
		spy.Infiltrate(Lab)
		RVTest.WaitFor("Spy infiltrates the Battle Lab", 240, function() return LabInfiltrated end, function()
			RVTest.WaitFor("Objective 1 completed", 40, function() return Allies.IsObjectiveCompleted(Objective1) end, function() end)
			RVTest.WaitFor("Objective 2 announced", 70, function() return Objective2Announced end, Silos2)
		end)
	end)
end

-- A player walking a unit to a target behind the bases' Soviet walls ([NAWALL] Strength=20 in the map, so they
-- are meant to be shot through): the unit moves as close as it can; whenever it is stuck it shoots the wall
-- segment that lies best on its way (canShoot(wall), nil for units that can't), then moves on. `finish` is the
-- order given once within `range`.
local dist = function(a, b) return math.abs(a.X - b.X) + math.abs(a.Y - b.Y) end
Breach = function(unit, target, range, finish, done, canShoot, lead)
	local lastCell, stuck = nil, 0
	local step
	step = function()
		if RVTest.Done or unit.IsDead or done() then return end
		if unit.IsIdle then
			local goal = lead and lead() or target.Location
			if dist(unit.Location, target.Location) <= range then
				finish()
			else
				stuck = (lastCell and dist(lastCell, unit.Location) == 0) and stuck + 1 or 0
				lastCell = unit.Location
				local walls = canShoot and stuck >= 2 and RA2.ActorsNear(unit.Location, 7, function(a) return a.Type == "nawall" end) or { }
				table.sort(walls, function(a, b)
					return dist(unit.Location, a.Location) + dist(a.Location, goal) < dist(unit.Location, b.Location) + dist(b.Location, goal)
				end)
				if canShoot and stuck >= 2 and not walls[1] then
					-- Nothing to shoot here: the target's enclosure can't be pathed to at all, so go for the segment of
					-- the walls around it that is nearest to the unit (the attack order walks it there).
					walls = RA2.ActorsNear(target.Location, 25, function(a) return a.Type == "nawall" end)
					table.sort(walls, function(a, b) return dist(unit.Location, a.Location) < dist(unit.Location, b.Location) end)
				end
				if walls[1] then
					canShoot(walls[1])
					WallsBreached = (WallsBreached or 0) + 1
					stuck = 0
				else
					unit.Move(goal, 1)
				end
			end
		end
		Trigger.AfterDelay(DateTime.Seconds(2), step)
	end
	step()
	local track
	track = function()
		if RVTest.Done or unit.IsDead or done() then return end
		RVTest.Log(unit.Type .. " at " .. unit.Location.X .. "," .. unit.Location.Y .. " (" .. dist(unit.Location, target.Location) .. " cells from its target, " .. tostring(WallsBreached) .. " wall shots)")
		Trigger.AfterDelay(DateTime.Seconds(30), track)
	end
	track()
end

-- Objective 2 by real units: the rescued prisoners' Grizzly breaks into the Orange base and a rescued Engineer
-- (brought up to it; the walk across the map is not the point) captures that silo; Tanya and the Grizzly break into
-- the Yellow base and Tanya blows up its silo with C4.
Silos2 = function()
	RVTest.WaitFor("Yellow and Orange patrols out", 10, function()
		return #YellowTeam.GetActorsByTypes({ "e2", "dog" }) >= 10 and #OrangeTeam.GetActorsByTypes({ "e2", "dog" }) >= 15
	end, function() end)
	local engineer = Utils.Where(RA2.Tagged("Rebels 2b"), function(a) return a.Type == "engineer" and a.Owner == Allies end)[1]
	local tank = Utils.Where(RA2.Tagged("Prisoners 1b"), function(a) return a.Type == "mtnk" and a.Owner == Allies end)[1]
	RVTest.Expect(engineer ~= nil, "a rescued Engineer")
	RVTest.Expect(tank ~= nil, "the prisoners' Grizzly")
	if RVTest.Done then return end
	local silo1, silo2 = Silos[1], Silos[2]
	RVTest.Expect(engineer.CanCapture(silo2), "an Engineer can capture the silo ([NAMISL] Capturable=true)")
	local inBounds = function(c)
		local d = c.X - c.Y
		local u = d >= 0 and math.floor(d / 2) or -math.floor(-d / 2)
		local v = c.X + c.Y
		return u >= 2 and u < 49 and v >= 24 and v < 272
	end
	RVTest.Expect(inBounds(silo1.Location) and inBounds(silo2.Location), "both silos inside the playable area")
	if RVTest.Done then return end
	local captured = function() return silo2.IsDead or silo2.Owner == Allies end
	-- The tank holds its fire (the silo is to be captured, not shelled) except on the walls it is told to hit.
	tank.Stance = "HoldFire"
	Breach(tank, silo2, 3, function()
		TankAtSilo = true
		RVTest.Log("Grizzly at the Orange silo; the Engineer joins it")
		engineer.Teleport(tank.Location)
		engineer.Capture(silo2)
		local again
		again = function()
			if RVTest.Done or captured() or engineer.IsDead then return end
			if engineer.IsIdle then engineer.Capture(silo2) end
			Trigger.AfterDelay(DateTime.Seconds(2), again)
		end
		Trigger.AfterDelay(DateTime.Seconds(2), again)
	end, function() return TankAtSilo or captured() end, function(wall) tank.Attack(wall, true, true) end)
	Breach(Tanya, silo1, 3, function() Tanya.Demolish(silo1) end, function() return silo1.IsDead end,
		function(wall) Tanya.Demolish(wall) end)
	RVTest.WaitFor("the Engineer captures the Orange silo", 900, function() return silo2.Owner == Allies end, function()
		-- Then the Grizzly heads for the Yellow silo too.
		tank.Stance = "AttackAnything"
		Breach(tank, silo1, 5, function() tank.Attack(silo1, true, true) end, function() return silo1.IsDead end,
			function(wall) tank.Attack(wall, true, true) end)
	end)
	RVTest.WaitFor("the Yellow silo destroyed by Tanya/the Grizzly", 1500, function() return silo1.IsDead end, function()
		RVTest.After(60, function() RVTest.Fail("no victory after both silos") end)
	end)
end
