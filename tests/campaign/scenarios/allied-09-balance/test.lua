-- The fight the mission hinges on: five elite SEALs against the village and the prison camp guards. Modelled as
-- a reacting player: the SEALs clear the camp (wp18) and then the vehicle pen (wp13), shooting the infantry that
-- comes close, with the freed Grizzlies as escort against the Flak Tracks. Passes if both groups of prisoners are freed with at least three SEALs left. Also checks that the
-- pyramids stay dormant while their unpowered house owns them (RA2: Powered=yes, Power=-100, no power plants).

local log = function(msg) RVTest.Log(string.format("%4ds ", math.floor(DateTime.GameTime / 25)) .. msg) end
local zapped = 0

local function seals()
	return Utils.Where(SEALs, function(u) return not u.IsDead end)
end

-- The SEALs' MP5s only hurt infantry (RA2: 1% against vehicles), so they shoot the soldiers and dogs; the two
-- Grizzlies freed from the vehicle pen deal with the Flak Track patrols (Normal/Hard) near the SEALs.
local Infantry = { e1 = true, e2 = true, shk = true, dog = true, flakt = true, deso = true, engineer = true }
local function nearestFoe(cell, range, filter)
	local best, bd
	Utils.Do(RA2.ActorsNear(cell, range, function(a)
		return (a.Owner == BadGuy1 or a.Owner == BadGuy2) and a.HasProperty("Move") and a.HasProperty("Health") and filter(a)
	end), function(a)
		local d = math.abs(a.Location.X - cell.X) + math.abs(a.Location.Y - cell.Y)
		if not best or d < bd then best, bd = a, d end
	end)
	return best
end

local function react()
	Utils.Do(seals(), function(u)
		if not u.IsIdle then return end
		local best = nearestFoe(u.Location, 7, function(a) return Infantry[a.Type] end)
		if best then u.Attack(best, true, false) end
	end)
	if not VehiclesFreed then return end
	local lead = seals()[1]
	Utils.Do(RA2.Alive(RA2.Tagged("POW Vehicles Freed")), function(t)
		if t.Owner ~= Allies or not t.IsIdle then return end
		local foe = lead and nearestFoe(lead.Location, 10, function(a) return not Infantry[a.Type] end)
		if foe then
			t.AttackMove(foe.Location, 1)
		elseif lead and math.abs(t.Location.X - lead.Location.X) + math.abs(t.Location.Y - lead.Location.Y) > 4 then
			t.AttackMove(lead.Location, 3)
		end
	end)
end

local function sweep(cell)
	Utils.Do(seals(), function(u) u.AttackMove(cell, 2) end)
end

RVTest.Setup = function()
	Trigger.OnPlayerLost(Allies, function() RVTest.Fail("player lost") end)
	Utils.Do(SEALs, function(u) Trigger.OnKilled(u, function(self, killer) log("SEAL killed by " .. (killer and killer.Type or "?")) end) end)

	-- A GI near pyramid 2 (far from the Soviets): the pyramid must not fire at it.
	local probe = Actor.Create("e1", true, { Owner = Allies, Location = CPos.New(Pyramid2.Location.X - 6, Pyramid2.Location.Y + 6) })
	probe.Stance = "HoldFire"
	Trigger.OnDamaged(probe, function(self, attacker) if attacker and attacker.Type == "mayan" then zapped = zapped + 1 end end)

	RVTest.WaitFor("SEALs landed", 60, function() return Landed end, function()
		sweep(RA2.WP(18))
		RA2.Every(3, react, function() return RVTest.Done end)
		RA2.Every(20, function()
			if POWsRescued then sweep(RA2.WP(13)) else sweep(RA2.WP(18)) end
			log("SEALs " .. #seals() .. "/5, POWs " .. tostring(POWsRescued) .. ", vehicles " .. tostring(VehiclesFreed))
		end, function() return RVTest.Done end)
		RVTest.WaitFor("both prisoner groups freed", 480, function() return POWsRescued and VehiclesFreed end, function()
			RVTest.Expect(zapped == 0, "the Balabos pyramid stayed dormant (" .. zapped .. " shots)")
			RVTest.Expect(#seals() >= 3, "at least three SEALs left (" .. #seals() .. ")")
			RVTest.Pass(string.format("prisoners freed at %ds with %d/5 SEALs", math.floor(DateTime.GameTime / 25), #seals()))
		end)
	end)
end
