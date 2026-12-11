-- The fight the mission hinges on: the starting squad (elite Tanya, five GIs, two Engineers) has to get the
-- Psychic Beacon before it turns the team (Engineers at 15:00). Modelled as a reacting player who does what the
-- original expects ("Tanya blew a hole in the wall, taking out the Tesla Reactors and Tesla Coils"): from outside
-- the coils' reach Tanya shoots the fuel barrels stacked against the compound's north-east coil, whose chain of
-- explosions destroys that coil and damages the reactors behind it; then she plants C4 on the north reactors
-- (now out of the remaining coils' reach) until BadGuy2's power fails and its coils go dark, and finally on the
-- Beacon. The squad goes round BadGuy1's base on the east (the west is the Grizzly patrol's beat), holds back while
-- armour is close (Tanya can't fight tanks, in RA2 either) and shoots dogs on sight and infantry that comes close.
-- The Engineers tag along a leg behind.
-- Passes if the Beacon falls before the Engineers turn with Tanya alive.

local log = function(msg) RVTest.Log(string.format("%4ds ", math.floor(DateTime.GameTime / 25)) .. msg) end
local Tanks = { mtnk = true, htnk = true, fv = true, dron = true, htk = true, v3 = true }

local path = {
	CPos.New(100, -30), CPos.New(100, -5), CPos.New(96, 12), CPos.New(91, 28), CPos.New(78, 30), CPos.New(68, 28),
	CPos.New(67, 21), CPos.New(66, 15), CPos.New(61, 13)
}
-- Where (elite) Tanya shoots the barrel stack from: 7 cells from the barrel at 56,18, over 9 from the coil behind it.
local barrelStand = CPos.New(54, 12)
-- Other stands within 8 cells of the barrels and more than 8 from that coil.
BarrelStands = { CPos.New(54, 12), CPos.New(53, 12), CPos.New(52, 13) }

local function fighters()
	return Utils.Where(StartForce, function(u) return not u.IsDead and u.Owner == Allies and u.Type ~= "engineer" end)
end

local function enemies(cell, range, filter)
	return RA2.ActorsNear(cell, range, function(a)
		return (a.Owner == BadGuy1 or a.Owner == BadGuy2 or a.Owner == Evil) and a.HasProperty("Health") and a.HasProperty("Move") and filter(a)
	end)
end

local function nearest(u, list)
	local best, bd
	Utils.Do(list, function(a)
		local d = math.abs(a.Location.X - u.Location.X) + math.abs(a.Location.Y - u.Location.Y)
		if not best or d < bd then best, bd = a, d end
	end)
	return best
end

local function dist(a, b) return math.sqrt((a.X - b.X) * (a.X - b.X) + (a.Y - b.Y) * (a.Y - b.Y)) end

-- Dogs (they kill infantry, Tanya included, with one bite) are shot on sight; other infantry when it comes close.
local function react()
	Utils.Do(fighters(), function(u)
		-- Once Tanya is at work by the compound she only turns on dogs that come for her and soldiers right next
		-- to her, without moving. One she has been shooting at for 3 s without hurting it (out of her shots' reach)
		-- is left alone for 10 s, as a player would, so her C4 orders aren't starved.
		if u.Type == "tany" and Demolishing then
			Ignored = Ignored or { }
			local free = function(a) return (Ignored[tostring(a)] or 0) <= DateTime.GameTime end
			local d = nearest(u, enemies(u.Location, 7, function(a) return a.Type == "dog" and free(a) end))
				or nearest(u, enemies(u.Location, 4, function(a) return not Tanks[a.Type] and free(a) end))
			if not d then
				ThreatTarget = nil
				return
			end
			if ThreatTarget ~= d or d.Health < ThreatHP then
				ThreatTarget, ThreatSince, ThreatHP = d, DateTime.GameTime, d.Health
				u.Stop()
				u.Attack(d, false, true)
			elseif DateTime.GameTime - ThreatSince > DateTime.Seconds(3) then
				Ignored[tostring(d)] = DateTime.GameTime + DateTime.Seconds(10)
				IgnoredCount = (IgnoredCount or 0) + 1
				if IgnoredCount <= 5 then log("Tanya can't hit the " .. d.Type .. " at " .. d.Location.X .. "," .. d.Location.Y .. "; back to work") end
				ThreatTarget = nil
				u.Stop()
			end
			return
		end
		-- Dogs within 6 cells and infantry within 4, whichever is closer: a GI of BadGuy1's patrol shooting from 3
		-- cells killed both GIs and Tanya on Hard while they kept aiming at dogs. A target a unit has been shooting
		-- at for 3 s without hurting it (behind the compound's wall, under the fog) is left alone for 10 s.
		Ignored = Ignored or { }
		Threats = Threats or { }
		local key = tostring(u)
		local free = function(a) return (Ignored[key .. tostring(a)] or 0) <= DateTime.GameTime end
		local dog = nearest(u, Utils.Concat(enemies(u.Location, 6, function(a) return a.Type == "dog" and free(a) end),
			enemies(u.Location, 4, function(a) return a.Type ~= "dog" and not Tanks[a.Type] and free(a) end)))
		if dog then
			local t = Threats[key]
			if not t or t.target ~= dog or dog.Health < t.hp then
				Threats[key] = { target = dog, since = DateTime.GameTime, hp = dog.Health }
				u.Attack(dog, not Defending, false)
			elseif DateTime.GameTime - t.since > DateTime.Seconds(3) then
				Ignored[key .. tostring(dog)] = DateTime.GameTime + DateTime.Seconds(10)
				Threats[key] = nil
				u.Stop()
			elseif u.IsIdle then
				u.Attack(dog, not Defending, false)
			end
			return
		end
		Threats[key] = nil
		if not u.IsIdle then return end
		local e = nearest(u, enemies(u.Location, 6, function(a) return not Tanks[a.Type] end))
		if e then u.Attack(e, not Defending, false) end
	end)
end

local function walk(cells, i, done)
	if RVTest.Done then return end
	if i > #cells then done() return end
	local lead = (not Tanya.IsDead) and Tanya or fighters()[1]
	if not lead then return end
	if #enemies(lead.Location, 7, function(a) return Tanks[a.Type] end) > 0 and (Held or 0) < 60 then
		Held = (Held or 0) + 1
		Utils.Do(fighters(), function(u) u.Stop() u.Move(cells[math.max(1, i - 1)], 3) end)
		Trigger.AfterDelay(DateTime.Seconds(4), function() walk(cells, i, done) end)
		return
	end
	-- Close to the compound nobody chases targets into the coils' reach.
	if i >= 6 and not Defending then
		Defending = true
		Utils.Do(fighters(), function(u) u.Stance = "Defend" end)
	end
	Utils.Do(fighters(), function(u)
		if u.IsIdle or dist(u.Location, cells[i]) > 3 then
			u.AttackMove(cells[i], u.Type == "tany" and 1 or 2)
		end
	end)
	-- The Engineers tag along a leg behind.
	Utils.Do(StartEngineers, function(e)
		if not e.IsDead and e.Owner == Allies and e.IsIdle then e.Move(cells[math.max(1, i - 1)], 2) end
	end)
	-- Arrived, or (stuck in a fight) not getting any closer for 20 s: on to the next leg.
	WalkStill = (LastLead and LastLead.X == lead.Location.X and LastLead.Y == lead.Location.Y) and (WalkStill or 0) + 1 or 0
	LastLead = lead.Location
	if dist(lead.Location, cells[i]) <= 3 or (dist(lead.Location, cells[i]) <= 6 and WalkStill >= 7) then
		i = i + 1
		WalkStill = 0
	end
	Trigger.AfterDelay(DateTime.Seconds(3), function() walk(cells, i, done) end)
end

-- Tanya first walks to `stand` (next to the target, outside the coils' reach), then plants the C4 from there.
local function demolish(target, nextStep, stand)
	if RVTest.Done then return end
	if stand and not Tanya.IsDead and dist(Tanya.Location, stand) > 0 then
		Demolishing = true
		Tanya.Stop()
		Tanya.Move(stand, 0)
		RVTest.WaitFor("Tanya at " .. stand.X .. "," .. stand.Y, 90, function()
			if not Tanya.IsDead and Tanya.IsIdle and dist(Tanya.Location, stand) > 1 then Tanya.Move(stand, 0) end
			return Tanya.IsDead or dist(Tanya.Location, stand) <= 1
		end, function()
			demolish(target, nextStep)
		end)
		return
	end
	if Tanya.IsDead then RVTest.Fail("Tanya died") return end
	if target.IsDead then
		log("blew up " .. target.Type .. ", BG2 power " .. tostring(BadGuy2.PowerState))
		nextStep()
		return
	end
	Demolishing = true
	DemolishTicks = (DemolishTicks or 0) + 1
	-- A C4 run that gets nowhere for 30 s (blocked approach): try the next target.
	if not Skip and DemolishTicks % 15 == 0 then
		log("C4 run on the " .. target.Type .. " stalled; ordering it again")
		Tanya.Stop()
	elseif Skip and DemolishTicks % 15 == 0 then
		log("no way to plant the C4 on this " .. target.Type .. "; trying the next")
		Skipped = Skipped or { }
		Skipped[tostring(target)] = true
		Tanya.Stop()
		nextStep()
		return
	end
	-- Busy without moving for 6 s (her own target picking: shooting at something behind the compound's buildings,
	-- in reach of the classic pistols' 8 cells): a player re-issues the C4 order.
	DemolishStill = (DemolishAt and DemolishAt.X == Tanya.Location.X and DemolishAt.Y == Tanya.Location.Y) and (DemolishStill or 0) + 1 or 0
	DemolishAt = Tanya.Location
	if Tanya.IsIdle then
		Tanya.Demolish(target)
	elseif DemolishStill >= 3 and DemolishStill % 3 == 0 then
		Reordered = (Reordered or 0) + 1
		if Reordered <= 5 then log("Tanya busy on the spot at " .. Tanya.Location.X .. "," .. Tanya.Location.Y .. ": C4 order re-issued") end
		Tanya.Stop()
		Tanya.Demolish(target)
	end
	if DemolishTicks % 5 == 0 then
		log("Tanya at " .. Tanya.Location.X .. "," .. Tanya.Location.Y .. " idle=" .. tostring(Tanya.IsIdle) .. " -> " .. target.Type)
	end
	Trigger.AfterDelay(DateTime.Seconds(2), function() demolish(target, nextStep) end)
end

local function at(owner, types, x, y)
	return Utils.Where(owner.GetActorsByTypes(types), function(r) return r.Location.X == x and r.Location.Y == y end)[1]
end

-- Shoots the barrels in order (from the farthest from the coil) until the coil is gone.
local function shootBarrels(barrels, coil, done)
	if RVTest.Done then return end
	if Tanya.IsDead then RVTest.Fail("Tanya died") return end
	if coil.IsDead then
		log("the north-east coil is down; BG2 power " .. tostring(BadGuy2.PowerState))
		done()
		return
	end
	local b = Utils.Where(barrels, function(x) return not x.IsDead end)[1]
	if not b then
		RVTest.Fail("all barrels gone but the coil stands (" .. coil.Health .. "/" .. coil.MaxHealth .. ")")
		return
	end
	-- From a stand out of the coil's reach (6.9 cells) and within her pistols' (elite: 8): if the barrel takes no
	-- damage for 12 s (her shots blocked by the compound's wall from where she ended up, or she is busy with
	-- something else on the spot), a player moves her to the next stand and orders the shot again.
	if BarrelHP ~= b.Health or BarrelShot ~= b then
		BarrelShot, BarrelHP, ShootStill = b, b.Health, 0
	else
		ShootStill = (ShootStill or 0) + 1
	end
	if ShootStill >= 6 then
		StandIndex = (StandIndex or 1) % #BarrelStands + 1
		local stand = BarrelStands[StandIndex]
		log("barrel untouched for 12 s from " .. Tanya.Location.X .. "," .. Tanya.Location.Y .. "; moving to the stand at " .. stand.X .. "," .. stand.Y)
		ShootStill = 0
		Tanya.Stop()
		Tanya.Move(stand, 0)
	elseif Tanya.IsIdle then
		Tanya.Attack(b, false, true)
	end
	Trigger.AfterDelay(DateTime.Seconds(2), function() shootBarrels(barrels, coil, done) end)
end

local function demolishAll(targets, done, all)
	if RVTest.Done then return end
	if not all and BadGuy2.PowerState ~= "Normal" then done() return end
	if all and #Utils.Where(targets, function(x) return not x.IsDead end) == 0 then done() return end
	local t = Utils.Where(targets, function(x) return not x.IsDead and not (Skipped or { })[tostring(x)] end)[1]
	if not t then
		-- Everything tried once: try the skipped ones again.
		Skipped = { }
		t = Utils.Where(targets, function(x) return not x.IsDead end)[1]
	end
	if not t then RVTest.Fail("all north reactors gone and BG2 power still " .. tostring(BadGuy2.PowerState)) return end
	Skip = true
	DemolishTicks = 0
	demolish(t, function() demolishAll(targets, done, all) end)
end

RVTest.Setup = function()
	Trigger.OnPlayerLost(Allies, function() RVTest.Fail("player lost") end)
	Utils.Do(StartForce, function(u)
		local last
		Trigger.OnDamaged(u, function() if not u.IsDead then last = u.Location end end)
		Trigger.OnKilled(u, function(self, killer)
			log(u.Type .. " killed by " .. (killer and (killer.Type .. " of " .. killer.Owner.InternalName .. " at " .. killer.Location.X .. "," .. killer.Location.Y) or "?")
				.. (last and (" (last seen at " .. last.X .. "," .. last.Y .. ")") or ""))
		end)
	end)
	log("barrel stand " .. barrelStand.X .. "," .. barrelStand.Y .. ": " .. tostring(Map.TerrainType(barrelStand)))
	Utils.Do(path, function(c) log("route cell " .. c.X .. "," .. c.Y .. ": " .. tostring(Map.TerrainType(c))) end)
	local coil = at(BadGuy2, { "tesla" }, 57, 20)
	local barrels = Utils.Where({ at(BadGuy2, { "camisc01" }, 56, 18), at(BadGuy2, { "camisc02" }, 56, 19), at(BadGuy2, { "camisc01" }, 56, 20) },
		function(x) return x ~= nil end)
	local reactors = Utils.Where({ at(BadGuy2, { "napowr" }, 53, 18), at(BadGuy2, { "napowr" }, 50, 18), at(BadGuy2, { "napowr" }, 50, 20),
		at(BadGuy2, { "napowr" }, 53, 20) }, function(x) return x ~= nil end)
	RVTest.Expect(coil and #barrels == 3 and #reactors == 4, "the north-east coil, its barrels and the north reactors found")
	if RVTest.Done then return end

	RVTest.After(30, function()
		RA2.Every(1, react, function() return RVTest.Done end)
		walk(path, 1, function()
			log("north-east of the compound, " .. #fighters() .. " fighters, held back " .. tostring(Held or 0) .. "x")
			-- First deal with the compound's dog patrol from here (up to a minute).
			local waited = 0
			RA2.Every(1, function()
				waited = waited + 1
				if Tanya.IsDead or waited >= 60 or #enemies(Tanya.Location, 12, function(a) return a.Type == "dog" end) == 0 then
					log("dogs dealt with after " .. waited .. "s")
					DogsCleared = true
				end
			end, function() return DogsCleared or RVTest.Done end)
		end)
	end)
	RVTest.WaitFor("ready for the barrels", 850, function() return DogsCleared or RVTest.Done end, function()
		do
			if Tanya.IsDead then RVTest.Fail("Tanya died before reaching the barrels") return end
			Demolishing = true
			Tanya.Stop()
			-- Round the north of the coil's reach, not straight past it.
			Utils.Do({ CPos.New(58, 10), barrelStand }, function(c) Tanya.Move(c, 0) end)
			RVTest.WaitFor("Tanya at the barrel stack", 60, function()
				if not Tanya.IsDead and Tanya.IsIdle and dist(Tanya.Location, barrelStand) > 0 then Tanya.Move(barrelStand, 0) end
				return Tanya.IsDead or dist(Tanya.Location, barrelStand) <= 1
			end, function()
			shootBarrels(barrels, coil, function()
				demolishAll(reactors, function()
					log("BG2 power " .. tostring(BadGuy2.PowerState) .. ": the coils are dark; the two by the Beacon go first")
					-- The Beacon itself draws power: once it is gone the coils light up again, so the two right next to
					-- it are blown up while they are dark, and Tanya runs north as soon as her C4 is on the Beacon.
					local coils = Utils.Where({ at(BadGuy2, { "tesla" }, 57, 27), at(BadGuy2, { "tesla" }, 54, 28) }, function(x) return x ~= nil end)
					demolishAll(coils, function()
						log("coils by the Beacon gone, BG2 power " .. tostring(BadGuy2.PowerState))
						local plant = function()
							Tanya.Stop()
							Tanya.Demolish(PsychicBeacon)
							Tanya.Move(CPos.New(55, 20), 0)
						end
						plant()
						RA2.Every(8, function()
							if not Tanya.IsDead and Tanya.IsIdle and not PsychicBeacon.IsDead then plant() end
						end, function() return RVTest.Done or BeaconDown end)
					end, true)
				end)
			end)
			end)
		end
	end)
	RVTest.WaitFor("Tanya destroys the Beacon", Schedule.EngineersEvil - 5, function() return BeaconDown end, function()
		RVTest.After(2, function()
			RVTest.Expect(not Tanya.IsDead, "Tanya survives")
			RVTest.Pass(string.format("Beacon down at %ds with %d of 6 fighters left (Tanya %d/%d), held back %dx", math.floor(DateTime.GameTime / 25),
				#fighters(), Tanya.Health, Tanya.MaxHealth, Held or 0))
		end)
	end)
	RA2.Every(30, function()
		local lead = Tanya.IsDead and fighters()[1] or Tanya
		log("fighters: " .. #fighters() .. " (Tanya " .. (Tanya.IsDead and "dead" or (Tanya.Health .. "/" .. Tanya.MaxHealth)) .. ")"
			.. (lead and (" at " .. lead.Location.X .. "," .. lead.Location.Y) or "") .. ", BG2 power " .. tostring(BadGuy2.PowerState))
	end, function() return RVTest.Done end)
end
