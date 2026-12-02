-- The fight Objective 1 hinges on, played the way the map's hints mean it, as a reacting player: Tanya fights her
-- way north from the landing site through the Red base's patrols ([Red Patrol 1-7], the Spy hunters) to the south
-- gate, staying out of reach of the powered Tesla Coils that flank it (one 3-bolt volley kills her), and shoots what comes
-- out. Then disguised Spies walk through the gate towards a Tesla Reactor (dogs see through disguises: a Spy with a
-- dog on him runs back to Tanya as bait). Once one is in ([Hint: Power Plant 1/2]: the base's power goes out for
-- 67 s), Tanya runs in to the Battle Lab's entrance while the coils are dark and covers the next Spy into the lab
-- (if the blackout runs out first, she falls back and another Spy goes for a reactor). Passes if a Spy gets into
-- the lab and Tanya lives.
local log = function(msg)
	RVTest.Log(msg .. " (t=" .. math.floor(DateTime.GameTime / 25) .. "s, Tanya HP " .. (Tanya.IsDead and 0 or Tanya.Health) .. "/" .. Tanya.MaxHealth
		.. " at " .. TanyaCell.X .. "," .. TanyaCell.Y .. ")")
end

-- A player keeps Tanya out of the reach of powered Tesla Coils (range 6.9 cells here; one volley kills her), with a margin.
local coilSafe = function(cell)
	if RedTeam.PowerState ~= "Normal" then return true end
	return #RA2.ActorsNear(cell, 10, function(a) return a.Type == "tesla" and a.Owner == RedTeam end) == 0
end

local enemiesNear = function(cell, range)
	return RA2.ActorsNear(cell, range, function(a)
		return (a.Owner == RedTeam or a.Owner == SpyHunters) and a.HasProperty("Move") and a.IsInWorld and coilSafe(a.Location)
	end)
end

local kills = 0
TanyaCell = CPos.New(0, 0)

RVTest.Setup = function()
	Trigger.OnPlayerLost(Allies, function() RVTest.Fail("player lost") end)
	RVTest.After(1000, function() RVTest.Fail("no verdict after 1000s, kills " .. kills) end)

	RVTest.WaitFor("Tanya handed over", 10, function() return Tanya.Owner == Allies end, function()
		Trigger.OnKilled(Tanya, function() RVTest.Fail("Tanya died at " .. TanyaCell.X .. "," .. TanyaCell.Y .. " (" .. kills .. " kills)") end)
		local hurt = { }
		local where
		where = function() if not Tanya.IsDead then TanyaCell = Tanya.Location Trigger.AfterDelay(5, where) end end
		where()
		DogGuard()
		Trigger.OnDamaged(Tanya, function(_, attacker, damage)
			local k = attacker and attacker.Type or "?"
			if not hurt[k] then log("first hit by " .. k .. " (" .. damage .. ")") end
			hurt[k] = (hurt[k] or 0) + damage
		end)
		local report
		report = function()
			if RVTest.Done then return end
			local parts = { }
			for k, v in pairs(hurt) do parts[#parts + 1] = k .. "=" .. v end
			log(kills .. " kills; damage taken: " .. table.concat(parts, " "))
			Trigger.AfterDelay(DateTime.Seconds(10), report)
		end
		Trigger.AfterDelay(DateTime.Seconds(10), report)
		Utils.Do(Utils.Concat(RedTeam.GetActors(), SpyHunters.GetActors()), function(a)
			if a.HasProperty("Move") then
				Trigger.OnKilled(a, function(_, killer) if killer and killer.Type == "tany" then kills = kills + 1 end end)
			end
		end)

		-- Phase 1: advance on the base, reacting to whatever comes close, to a spot outside the reach of the two
		-- coils at the southern entrance (a player keeps Tanya away from them until their power is cut).
		local route = { RA2.WP(6), CPos.New(110, 80) }
		local leg = 1
		local waited = 0
		local stuck, lastCell = 0, nil
		local advance
		advance = function()
			if RVTest.Done or Tanya.IsDead then return end
			if leg > #route then
				log("Tanya at the base entrance, " .. kills .. " kills")
				return Escort()
			end
			if Tanya.IsIdle then
				-- Enemies close: stand and shoot (her pistols outrange Conscripts; dogs come to her anyway).
				local threats = enemiesNear(Tanya.Location, 8)
				waited = #threats > 0 and waited + 1 or 0
				if waited >= 4 then
					-- They don't come: go for the nearest.
					Tanya.AttackMove(threats[1].Location, 1)
					waited = 0
				elseif #threats == 0 then
					local d = math.abs(Tanya.Location.X - route[leg].X) + math.abs(Tanya.Location.Y - route[leg].Y)
					-- Arrived, or as close as she can get.
					stuck = (lastCell and lastCell.X == Tanya.Location.X and lastCell.Y == Tanya.Location.Y) and stuck + 1 or 0
					lastCell = Tanya.Location
					if d <= 3 or stuck >= 3 then leg = leg + 1 stuck = 0 else Tanya.AttackMove(route[leg], 2) end
				end
			end
			Trigger.AfterDelay(DateTime.Seconds(1), advance)
		end
		advance()
	end)
end

-- Phase 2: every way into the Red base passes a pair of Tesla Coils (the south gate at 109-111,66 between the coils
-- at 105,67 and 115,67; the walls are Neutral, so Tanya can't C4 them), so Tanya waits at the gate just out of their
-- reach and shoots what comes out ([Red Patrol 6] walks past it; dogs that spot her run at her). Then the Spies,
-- disguised as Conscripts (coils and Conscripts ignore them, dogs don't), go in. The helicopter brings more Spies
-- whenever all are lost, as in the original.
local walkTo = function(unit, cell, done, abort)
	local last, stuck, walkOnly, seenKills = nil, 0, 0, kills
	-- Tanya attack-moves while enemy soldiers are about (she fights on the way, as a player would order her), else
	-- she just walks (an attack-move stalls next to buildings she can only C4); Spies just walk.
	local go = function()
		if unit.Type == "tany" and walkOnly <= 0 and #enemiesNear(unit.Location, 8) > 0 then unit.AttackMove(cell, 0) else unit.Move(cell, 0) end
	end
	local check
	check = function()
		if RVTest.Done or unit.IsDead or (abort and abort()) then return end
		walkOnly = walkOnly - 1
		local d = math.max(math.abs(unit.Location.X - cell.X), math.abs(unit.Location.Y - cell.Y))
		-- Arrived, or as close as the cell allows (another unit or a prop on it).
		if last and last.X == unit.Location.X and last.Y == unit.Location.Y then stuck = stuck + 1 else stuck = 0 end
		last = unit.Location
		if d <= 1 or (d <= 4 and stuck >= 3) then return done() end
		-- Standing still while scoring kills is fighting, not being stuck.
		if kills > seenKills then seenKills = kills stuck = 0 end
		if stuck >= 20 then
			log(unit.Type .. " can't get closer than " .. d .. " cells to " .. cell.X .. "," .. cell.Y)
			return done()
		end
		if unit.IsIdle then
			go()
		elseif stuck >= 5 and stuck % 5 == 0 then
			-- Busy for a while without moving (shooting at something she can't reach, e.g. on a cliff, or out of
			-- range): a player would order her to walk on for a few seconds.
			unit.Stop()
			walkOnly = 4
			go()
		end
		Trigger.AfterDelay(DateTime.Seconds(1), check)
	end
	go()
	Trigger.AfterDelay(DateTime.Seconds(1), check)
end

local walkPath = function(unit, cells, done, abort)
	local i = 0
	local nextLeg
	nextLeg = function()
		i = i + 1
		if i > #cells then return done() end
		walkTo(unit, cells[i], nextLeg, abort)
	end
	nextLeg()
end

-- The watch spot south of the gate is 7.8 cells from both gate coils (reach 6.9, plus room for her place in the
-- cell) and covers the gate's mouth down to y=68 and the path of [Red Patrol 6] (103-117,70); the gate itself and
-- the cells just inside it.
local watch, gate, inside = CPos.New(110, 73), CPos.New(110, 67), CPos.New(110, 64)
local concat = function(a, b) local t = { } for _, x in ipairs(a) do t[#t + 1] = x end for _, x in ipairs(b) do t[#t + 1] = x end return t end

Escort = function()
	Actor.Create("camera.6c0", true, { Owner = Allies, Location = Lab.Location })
	walkTo(Tanya, watch, function()
		-- Hold the spot: shoot what comes into reach, don't chase it towards the coils.
		Tanya.Stance = "Defend"
		Cover()
	end)
end

local alive = function(a) return a and not a.IsDead and a.IsInWorld end
local nearest = function(actors, cell)
	local best, bd
	Utils.Do(actors, function(a)
		if not alive(a) then return end
		local d = (a.Location.X - cell.X) * (a.Location.X - cell.X) + (a.Location.Y - cell.Y) * (a.Location.Y - cell.Y)
		if not best or d < bd then best, bd = a, d end
	end)
	return best
end

-- Sends disguised Spies one after the other from Tanya's watch spot through the gate into `target` until `done()`;
-- the helicopter brings three more whenever all are lost, as in the original. Dogs see through the disguise, so a
-- Spy with a dog on him runs back to Tanya (the dog chasing him into her pistols' reach) and tries again: the usual
-- way to use a Spy as bait.
local spiesSent = 0
local dogsNear = function(cell, range)
	return RA2.ActorsNear(cell, range, function(a) return a.Type == "dog" and a.IsInWorld and (a.Owner == RedTeam or a.Owner == SpyHunters) end)
end
local sendSpies = function(target, what, done)
	local spy, state, quiet, walk
	-- Each walk gets a number; luring the Spy away ends the walk he was on.
	local walkOn = function(cells, after)
		walk = (walk or 0) + 1
		local mine = walk
		state = "walking"
		walkPath(spy, cells, function() if walk == mine then after() end end, function() return walk ~= mine end)
	end
	local step
	step = function()
		if RVTest.Done or Tanya.IsDead or done() then return end
		if not alive(spy) then
			spy = Utils.Where(Allies.GetActorsByType("spy"), alive)[1]
			if spy then
				spiesSent = spiesSent + 1
				local n, s = spiesSent, spy
				s.DisguiseAsType("e2", RedTeam)
				local where = s.Location
				local track
				track = function() if not s.IsDead then where = s.Location Trigger.AfterDelay(5, track) end end
				track()
				Trigger.OnKilled(s, function(_, killer)
					log("Spy " .. n .. " (" .. what .. ") killed by " .. (killer and killer.Type or "?") .. " at " .. where.X .. "," .. where.Y)
				end)
				-- In through the gate first: a player only orders a Spy into a building he has seen.
				walkOn({ watch, gate, inside }, function() state = "in" end)
			end
		elseif state == "luring" then
			-- Back with Tanya: wait for the dog (she shoots it as it comes) or try again once it has gone.
			if spy.IsIdle then
				quiet = quiet + 1
				if quiet >= 10 or #dogsNear(spy.Location, 8) == 0 then
					walkOn({ gate, inside }, function() state = "in" end)
				end
			end
		elseif spy.Location.Y <= watch.Y - 2 and #dogsNear(spy.Location, 4) > 0 then
			-- A dog is on him: back to Tanya, who shoots it when it follows into her reach.
			local dog = dogsNear(spy.Location, 4)[1]
			state = "luring"
			walk = walk + 1
			quiet = 0
			Lured = (Lured or 0) + 1
			if Lured <= 20 then log("Spy at " .. spy.Location.X .. "," .. spy.Location.Y .. " runs from a dog at " .. dog.Location.X .. "," .. dog.Location.Y) end
			spy.Stop()
			spy.Move(Tanya.Location, 0)
		elseif state == "in" and spy.IsIdle and alive(target) then
			spy.Infiltrate(target)
		end
		Trigger.AfterDelay(4, step)
	end
	step()
end

Cover = function()
	log("Tanya watching the south gate, " .. kills .. " kills")
	local started = DateTime.GameTime
	local reactors = Utils.Where(RedTeam.GetActorsByType("napowr"), alive)
	local outage, outageAt = false, 0
	local escort, sabotage

	Utils.Do(reactors, function(r)
		Trigger.OnInfiltrated(r, function(_, who)
			if who.Owner ~= Allies or outage then return end
			outage, outageAt = true, DateTime.GameTime
			Blackouts = (Blackouts or 0) + 1
			log("Spy in the Tesla Reactor at " .. r.Location.X .. "," .. r.Location.Y)
			Trigger.AfterDelay(5, function() log("Red power " .. RedTeam.PowerState .. " after the sabotage") end)
			escort()
		end)
	end)

	-- The player starts Tanya back 40 s into the 67 s blackout: the walk out from the lab past the gate coils takes
	-- up to 20 s under fire, and one classic coil volley (3 x 20000 at her doubled HP) kills her.
	FallBackAfter = 40
	-- The coils are dark: Tanya runs in through the gate and round the lab's compound to its entrance (north side),
	-- shooting the dogs of the lab patrol ([Red Patrol 4]), while the next Spy walks in behind her. If the blackout
	-- is about to end before he is in, she gets back out of the coils' reach and another Spy goes for a reactor.
	escort = function()
		walkPath(Tanya, { gate, inside, CPos.New(114, 57), CPos.New(113, 48) }, function() log("Tanya at the Battle Lab's entrance") end,
			function() return DateTime.GameTime - outageAt > DateTime.Seconds(FallBackAfter) end)
		sendSpies(Lab, "lab", function() return LabInfiltrated or not outage end)
		local back
		back = function()
			if RVTest.Done or Tanya.IsDead or LabInfiltrated then return end
			if DateTime.GameTime - outageAt <= DateTime.Seconds(FallBackAfter) then return Trigger.AfterDelay(DateTime.Seconds(1), back) end
			log("blackout ending: Tanya falls back to the gate")
			Tanya.Stop()
			walkPath(Tanya, { CPos.New(114, 57), inside, gate, watch }, function()
				outage = false
				sabotage()
			end)
		end
		back()
	end

	sabotage = function()
		local target = nearest(reactors, inside)
		log("a Spy goes for the Tesla Reactor at " .. target.Location.X .. "," .. target.Location.Y .. " (" .. kills .. " kills)")
		sendSpies(target, "reactor", function() return outage end)
	end

	local phase
	phase = function()
		if RVTest.Done or Tanya.IsDead then return end
		if LabInfiltrated then
			return RVTest.Pass("Tanya killed " .. kills .. " Soviets; " .. (Blackouts or 0) .. " Spy sabotage(s) blacked out the base and she covered a Spy into the Battle Lab (" .. spiesSent .. " Spies sent, " .. (Lured or 0) .. " dog alarms), HP " .. Tanya.Health .. "/" .. Tanya.MaxHealth)
		end
		if DateTime.GameTime - started > DateTime.Seconds(600) then
			return RVTest.Fail("no Spy in the Battle Lab after 600s (" .. spiesSent .. " Spies sent, " .. (Lured or 0) .. " dog alarms, " .. kills .. " kills, " .. (Blackouts or 0) .. " blackouts)")
		end
		Trigger.AfterDelay(DateTime.Seconds(1), phase)
	end
	phase()

	-- First the patrols that come by (their dogs would find the Spy) get shot: the Spy sets out once no dog has been
	-- within 10 cells of Tanya for 10 s (or after 60 s).
	local quiet = 0
	local wait
	wait = function()
		if RVTest.Done or Tanya.IsDead then return end
		quiet = #dogsNear(Tanya.Location, 10) == 0 and quiet + 1 or 0
		if quiet >= 10 or DateTime.GameTime - started > DateTime.Seconds(60) then
			log("patrols near the gate cleared")
			return sabotage()
		end
		Trigger.AfterDelay(DateTime.Seconds(1), wait)
	end
	wait()
end

-- A player watches for dogs around Tanya and has her shoot them first (a bite kills her, as in RA2): the nearest dog
-- within 6 cells becomes her target, whatever she was doing, and she shoots it from where she stands once it is in
-- her pistols' reach (no chasing it into a coil's); her other orders are re-issued once she is idle.
local guarding
DogGuard = function()
	if RVTest.Done or Tanya.IsDead then return end
	local dog = nearest(dogsNear(Tanya.Location, 6), Tanya.Location)
	if dog and (dog ~= guarding or Tanya.IsIdle) then
		guarding = dog
		Tanya.Stop()
		Tanya.Attack(dog, false)
	end
	Trigger.AfterDelay(4, DogGuard)
end
