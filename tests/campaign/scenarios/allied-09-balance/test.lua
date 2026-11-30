-- The fight the mission hinges on: five elite SEALs against the village and the prison camp guards. Modelled as
-- a reacting player: the SEALs clear the camp (wp18) and then the vehicle pen (wp13), attacking whatever comes
-- close. Passes if both groups of prisoners are freed with at least three SEALs left. Also checks that the
-- pyramids stay dormant while their unpowered house owns them (RA2: Powered=yes, Power=-100, no power plants).

local log = function(msg) RVTest.Log(string.format("%4ds ", math.floor(DateTime.GameTime / 25)) .. msg) end
local zapped = 0

local function seals()
	return Utils.Where(SEALs, function(u) return not u.IsDead end)
end

local function react()
	Utils.Do(seals(), function(u)
		if not u.IsIdle then return end
		local best, bd
		Utils.Do(RA2.ActorsNear(u.Location, 7, function(a)
			return (a.Owner == BadGuy1 or a.Owner == BadGuy2) and a.HasProperty("Move") and a.HasProperty("Health")
		end), function(a)
			local d = math.abs(a.Location.X - u.Location.X) + math.abs(a.Location.Y - u.Location.Y)
			if not best or d < bd then best, bd = a, d end
		end)
		if best then u.Attack(best, true, false) end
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
