-- Soviet 04 balance: the invasion against the base a player has after the 10 minute countdown. A scripted
-- base (Construction Yard, two Tesla Reactors, Barracks, War Factory, Refinery, two Flak Cannons, a Sentry Gun)
-- and army (six Rhinos, two Flak Tracks, two V3 Launchers, eight Conscripts, two Typhoon subs) faces the Harrier raids, the
-- feint landings, the paratroopers and the fleet; then the army counterattacks the Allied beachhead as soon as
-- the Allied Construction Yard has unpacked.
-- A reacting player: idle units attack enemies within 8 cells; subs guard the Naval Yard.
-- Pass: the Construction Yard and Naval Yard survive the landings and the fleet, and the counterattack
-- destroys the Allied Construction Yard (or what the Allies have there) within 6 minutes.

Schedule.TimerStart = 5
Schedule.Invasion = 60
Schedule.InvasionParas = 55

RVTest.Setup = function()
	local add = function(t, x, y) return Actor.Create(t, true, { Owner = USSR, Location = CPos.New(x, y) }) end
	local mcv = USSR.GetActorsByType("smcv")[1]
	local yardCell = mcv.Location
	mcv.Destroy()
	CY = add("nacnst", yardCell.X - 1, yardCell.Y - 1)
	add("napowr", 62, 40)
	add("nahand", 61, 45)
	add("naweap", 58, 36)
	add("narefn", 72, 40)
	add("naflak", 70, 44)
	add("naflak", 74, 50)
	add("nalasr", 76, 46)
	Army = { }
	for i = 1, 6 do Army[#Army + 1] = add("htnk", 68 + i, 37) end
	for i = 1, 2 do Army[#Army + 1] = add("htk", 69 + i, 35) end
	for i = 1, 2 do Army[#Army + 1] = add("v3", 66 + i, 33) end
	for i = 1, 8 do Army[#Army + 1] = add("e2", 64 + (i % 4), 41 + math.floor(i / 4)) end
	Subs = { USSR.GetActorsByType("sub")[1], add("sub", 80, 51) }
	NavalYard = USSR.GetActorsByType("nayard")[1]

	Trigger.OnPlayerLost(USSR, function() RVTest.Fail("player lost") end)
	local losses = { }
	Utils.Do(USSR.GetActors(), function(a)
		if a.HasProperty("Health") then
			Trigger.OnKilled(a, function(self, killer)
				local k = killer and killer.Type or "?"
				losses[k] = (losses[k] or 0) + 1
			end)
		end
	end)

	local react
	react = function()
		if RVTest.Done then return end
		Utils.Do(CounterAttack and RA2.Alive(Subs) or Utils.Concat(RA2.Alive(Army), RA2.Alive(Subs)), function(u)
			if not u.IsIdle then return end
			local foe = RA2.ActorsNear(u.Location, 8, function(a) return (a.Owner == Allies or a.Owner == Harassers) and a.HasProperty("Health") and a.Type ~= "pdplane" end)[1]
			if foe then u.Attack(foe) end
		end)
		Trigger.AfterDelay(DateTime.Seconds(2), react)
	end
	react()

	-- The intended solution: hold the coast, then strike the beachhead as soon as the Allied MCV has unpacked.
	RVTest.WaitFor("Allied AI established", 600, function() return AlliedAIStarted end, function()
		RVTest.After(10, function()
			local alive = #RA2.Alive(Army)
			local lossText = ""
			for k, v in pairs(losses) do lossText = lossText .. k .. "=" .. v .. " " end
			RVTest.Log(string.format("after the landings: yard %s, naval yard %s, army %d/18, subs %d/2, losses by %s",
				tostring(not CY.IsDead), tostring(not NavalYard.IsDead), alive, #RA2.Alive(Subs), lossText))
			RVTest.Expect(not CY.IsDead, "Construction Yard survives the invasion")
			RVTest.Expect(not NavalYard.IsDead, "Naval Yard survives the fleet")
			if RVTest.Done then return end
			-- Counterattack.
			local target = Allies.GetActorsByType("gacnst")[1]
			local cell = target and target.Location or RA2.WP(2)
			Utils.Do(RA2.Alive(Army), function(u) u.AttackMove(cell, 2) end)
			-- A player orders the attack on the buildings (attack-move only engages units and defences).
			CounterAttack = true
			local push
			push = function()
				if RVTest.Done then return end
				local buildings = Utils.Where(Allies.GetActors(), function(a) return not a.IsDead and a.HasProperty("StartBuildingRepairs") end)
				local yard = Allies.GetActorsByType("gacnst")[1]
				Utils.Do(RA2.Alive(Army), function(u)
					if not u.IsIdle then return end
					local foe = RA2.ActorsNear(u.Location, 8, function(a) return a.Owner == Allies and a.HasProperty("Health") and a.HasProperty("Move") end)[1]
					if foe then u.Attack(foe)
					elseif yard then u.Attack(yard, true, true)
					elseif #buildings > 0 then u.Attack(buildings[1], true, true) end
				end)
				Trigger.AfterDelay(DateTime.Seconds(3), push)
			end
			Trigger.AfterDelay(DateTime.Seconds(3), push)
			local report
			report = function()
				if RVTest.Done then return end
				local s = ""
				Utils.Do(RA2.Alive(Army), function(u) s = s .. u.Type .. "@" .. u.Location.X .. "," .. u.Location.Y .. " " end)
				local yard = Allies.GetActorsByType("gacnst")[1]
				RVTest.Log(string.format("counterattack: %d/18 alive, Allied yard %s, Allied buildings %d, units %d: %s",
					#RA2.Alive(Army), yard and (yard.Health .. "@" .. yard.Location.X .. "," .. yard.Location.Y) or "gone",
					#Utils.Where(Allies.GetActors(), function(a) return not a.IsDead and a.HasProperty("StartBuildingRepairs") end),
					#Utils.Where(Allies.GetActors(), function(a) return not a.IsDead and a.HasProperty("Move") end), s))
				Trigger.AfterDelay(DateTime.Seconds(30), report)
			end
			report()
			RVTest.WaitFor("Allied Construction Yard destroyed", 360, function()
				return #Allies.GetActorsByType("gacnst") == 0
			end, function()
				RVTest.Pass(string.format("counterattack took the beachhead with %d/18 units left, Allies built %d units and %d base nodes",
					#RA2.Alive(Army), AlliedProduced, NodesBuilt))
			end)
		end)
	end)
end
