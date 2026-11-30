-- The opening fight the mission hinges on: Einstein's Prism Towers (with the Pentagon's other defences and the
-- twenty landed GIs, who engage enemies near them) must hold the Pentagon against the Soviet probes
-- [Prism Fodder5, Prism Fodder Demo1/2], the attack after the handover [Prism Fodder 2 Go], the flank attack
-- and the southern base's first AI teams for seven minutes, as in the original, where the probes are a demo.
local start = { }
local fodderKilled = 0
local posts = { }

local function count(t) return #Allies.GetActorsByType(t) end

-- The player reacts like a defender: the GIs hold their posts by the Pentagon (deployed) and only go for enemies
-- that come within 6 cells, then return to their post.
local function react()
	local enemies = Utils.Where(Utils.Concat(BadGuy1.GetActors(), BadGuy2.GetActors()), function(a)
		return a.HasProperty("Health") and a.HasProperty("Move") and not a.IsDead
	end)
	Utils.Do(Allies.GetActorsByType("e1"), function(gi)
		if not gi.IsIdle then return end
		local key = tostring(gi)
		posts[key] = posts[key] or gi.Location
		local target = Nearest(enemies, gi.Location)
		if target and Distance(target, gi.Location) <= 6 then
			gi.AttackMove(target.Location, 1)
		elseif Distance(gi, posts[key]) > 2 then
			gi.Move(posts[key], 1)
		end
	end)
	Trigger.AfterDelay(DateTime.Seconds(3), react)
end

RVTest.Setup = function()
	Trigger.OnPlayerLost(Allies, function() RVTest.Fail("player lost") end)
	RVTest.After(1, function()
		start.atesla = count("atesla")
		start.gapowr = count("gapowr")
		start.gapill = count("gapill")
	end)
	RVTest.WaitFor("landing done", 150, function() return LandingsDone == 3 end, function()
		start.e1 = count("e1")
		react()
	end)
	for minute = 1, 7 do
		RVTest.After(minute * 60, function()
			local fodder = FodderUnits or { }
			local dead = #Utils.Where(fodder, function(u) return u.IsDead end)
			RVTest.Log("minute " .. minute .. ": Prism Towers " .. count("atesla") .. "/" .. tostring(start.atesla)
				.. ", power " .. count("gapowr") .. "/" .. tostring(start.gapowr) .. ", pillboxes " .. count("gapill")
				.. ", GIs " .. count("e1") .. "/" .. tostring(start.e1) .. ", fodder dead " .. dead .. "/" .. #fodder
				.. ", command " .. tostring(CommandTaken) .. ", AI teams " .. tostring(AITeamsBuilt))
		end)
	end
	RVTest.After(421, function()
		local fodder = FodderUnits or { }
		local dead = #Utils.Where(fodder, function(u) return u.IsDead end)
		local towers, gis = count("atesla"), count("e1")
		RVTest.Expect(towers >= 6, "at least six of the eight Prism Towers stand (" .. towers .. ")")
		-- (The GIs are logged, not judged: against the flank attack's Rhinos and the southern base's armour they
		-- are fodder in RV as well; the mission hinges on the towers, and the player builds his base meanwhile.)
		RVTest.Expect(count("gapowr") * 2 >= start.gapowr, "at least half the power plants stand (" .. count("gapowr") .. "/" .. start.gapowr .. ")")
		RVTest.Expect(dead * 10 >= #fodder * 8, "at least 80% of the probes destroyed (" .. dead .. "/" .. #fodder .. ")")
		RVTest.Pass("Pentagon held: towers " .. towers .. "/8, power " .. count("gapowr") .. "/" .. start.gapowr .. ", GIs " .. gis .. "/" .. start.e1
			.. ", probes destroyed " .. dead .. "/" .. #fodder)
	end)
end
