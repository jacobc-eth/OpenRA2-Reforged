-- Once the Soviet AI starts ([StartEnemyProduction]) its Barracks, War Factory and Shipyard really build the
-- AI teams [AITriggerTypes] and send them out.
Schedule.Objective2Delay = 3
Schedule.AIStart = 5

local produced = { }
RVTest.Setup = function()
	Utils.Do(Russians.GetActorsByTypes({ "nahand", "naweap", "nayard" }), function(f)
		Trigger.OnProduction(f, function(p, unit) produced[unit.Type] = (produced[unit.Type] or 0) + 1 end)
	end)
	RVTest.After(3, function()
		Actor.Create("gacnst", true, { Owner = Allies, Location = RA2.WP(39) })
		Actor.Create("garefn", true, { Owner = Allies, Location = RA2.WP(61) })
		Actor.Create("gapile", true, { Owner = Allies, Location = RA2.WP(38) })
	end)
	local total = function()
		local n = 0
		for _, c in pairs(produced) do n = n + c end
		return n
	end
	-- Easy keeps one attack team in the field at a time (MaxAttackTeams), and nothing kills it here. Normal keeps
	-- two: a one-Typhoon team (!SmallSubHunt) and a two-unit team fill both places with three units, so count at
	-- least one produced unit per team sent (the mission drops empty teams).
	local need = Difficulty == "easy" and 1 or 2
	for i = 1, 7 do
		RVTest.After(i * 60, function()
			local parts = { }
			for t, c in pairs(produced) do parts[#parts + 1] = t .. "=" .. c end
			RVTest.Log("minute " .. i .. ": teams " .. tostring(AITeamsSent) .. " (last " .. tostring(LastAITeam) .. "), units: " .. table.concat(parts, " "))
		end)
	end
	RVTest.WaitFor("AI teams built and sent", 400, function() return (AITeamsSent or 0) >= need and total() >= need end, function()
		local parts = { }
		for t, c in pairs(produced) do parts[#parts + 1] = t .. "=" .. c end
		RVTest.Pass(AITeamsSent .. " teams, units: " .. table.concat(parts, " "))
	end)
end
