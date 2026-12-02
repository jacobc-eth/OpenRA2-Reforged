-- The fights the mission hinges on early: the Soviet raid on Pearl Harbor [Pearl Neutralization 1-3] against the
-- player's starting fleet and base defences, and Niihau's fall to the Dreadnoughts [Niihau Neutralizers,
-- Niihau Defenders, Niihau - Just Die Already], which must happen (the rest of the mission waits for it).
-- The player reacts: idle ships and vehicles attack-move to Soviet units that come within 40 cells of the base
-- (the harbour and the waters the raiders shell it from).
local start = { }
local function count(types) return #Allies.GetActorsByTypes(types) end
local ships = { "aegis", "carrier", "dest" }
local factories = { "gacnst", "gaweap", "gapile", "gayard", "garefn", "gaairc" }

local function react()
	local enemies = Utils.Where(BadGuy1.GetActors(), function(a)
		return not a.IsDead and a.IsInWorld and a.HasProperty("Health") and a.HasProperty("Move")
	end)
	Utils.Do(Allies.GetActorsByTypes({ "aegis", "carrier", "dest", "mtnk", "fv" }), function(u)
		if u.IsDead or not u.IsIdle then return end
		local near = Utils.Where(enemies, function(e) return Distance(e, RA2.WP(98)) <= 40 end)
		local target = Nearest(near, u.Location)
		if target then u.AttackMove(target.Location, 2) end
	end)
	Trigger.AfterDelay(DateTime.Seconds(3), react)
end

RVTest.Setup = function()
	react()
	Trigger.OnPlayerLost(Allies, function() RVTest.Fail("player lost") end)
	RVTest.After(1, function()
		start.ships = count(ships)
		start.factories = count(factories)
	end)
	-- The raid is over after four minutes: no production building may be lost to it.
	RVTest.After(240, function() start.raidFactories = count(factories) end)
	for minute = 1, 9 do
		RVTest.After(minute * 60, function()
			local fleet = PearlFleet or { }
			local dead = #Utils.Where(fleet, function(u) return u.IsDead end)
			RVTest.Log("minute " .. minute .. ": ships " .. count(ships) .. "/" .. start.ships .. ", factories " .. count(factories) .. "/" .. start.factories
				.. ", raiders sunk " .. dead .. "/" .. #fleet .. ", Niihau buildings " .. #Utils.Where(NiihauBuildings, function(b) return not b.IsDead end)
				.. ", Niihau fell " .. tostring(NiihauFell) .. ", captured " .. tostring(NiihauTaken) .. ", base " .. tostring(BaseStarted))
		end)
	end
	-- Niihau only counts as captured once every original Niihau object is gone: log what is left while it isn't.
	for minute = 3, 9 do
		RVTest.After(minute * 60 + 5, function()
			if NiihauTaken then return end
			local left = { }
			Utils.Do(Niihau.GetActors(), function(a)
				if a.IsDead or not a.HasProperty("Health") or InsignificantTypes[a.Type] or a.Type == "flameguy" then return end
				left[#left + 1] = a.Type .. "@" .. a.Location.X .. "," .. a.Location.Y .. (a.IsInWorld and "" or "(out)")
					.. (a.IsIdle and "(idle)" or "")
			end)
			local t = ChopperTarget
			RVTest.Log("Niihau not captured yet, left: " .. table.concat(left, " ") .. "; helicopters' target: "
				.. (t and not t.IsDead and (t.Type .. "@" .. t.Location.X .. "," .. t.Location.Y .. " " .. t.Health .. "/" .. t.MaxHealth) or "none"))
		end)
	end
	RVTest.After(541, function()
		local fleet = PearlFleet or { }
		local dead = #Utils.Where(fleet, function(u) return u.IsDead end)
		RVTest.Expect(#fleet > 0 and dead * 10 >= #fleet * 8, "at least 80% of the raiders sunk (" .. dead .. "/" .. #fleet .. ")")
		RVTest.Expect(count(ships) >= 2, "at least two of the seven starting ships survive (" .. count(ships) .. "/" .. start.ships .. ")")
		RVTest.Expect(start.raidFactories == start.factories, "no production building lost to the raid (" .. tostring(start.raidFactories) .. "/" .. start.factories .. ")")
		RVTest.Expect(NiihauTaken and BaseStarted, "Niihau captured and the Soviet base founded")
		RVTest.Expect(NiihauFell, "Niihau's buildings fell within nine minutes")
		RVTest.Pass("raid repelled: ships " .. count(ships) .. "/" .. start.ships .. ", raiders sunk " .. dead .. "/" .. #fleet
			.. "; Niihau fell " .. tostring(NiihauFell) .. ", captured " .. tostring(NiihauTaken))
	end)
end
