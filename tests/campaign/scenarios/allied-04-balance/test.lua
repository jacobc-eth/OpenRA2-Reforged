-- Objective 1's fight: the six starting Destroyers (with the Rocketeers the difficulty gives) take on the two
-- Grand Cannons on the piers, as the player would, and must win it, losing at most half of the Destroyers.
RVTest.Setup = function()
	Trigger.OnPlayerLost(Allies, function() RVTest.Fail("player lost") end)
	local cannons = Russians.GetActorsByType("gtgcan")
	RVTest.Expect(#cannons == 2, "two Grand Cannons")
	local startHP = cannons[1].Health
	local engage
	engage = function()
		if RVTest.Done then return end
		local target = nil
		for _, c in ipairs(cannons) do if not c.IsDead then target = c break end end
		if not target then return end
		Utils.Do(Allies.GetActorsByTypes({ "dest", "jumpjet" }), function(d)
			if not d.IsDead and d.IsIdle then d.Attack(target) end
		end)
		Trigger.AfterDelay(DateTime.Seconds(3), engage)
	end
	RVTest.After(25, engage)
	for t = 1, 8 do
		RVTest.After(25 + t * 15, function()
			local hp = { }
			for _, c in ipairs(cannons) do hp[#hp + 1] = c.IsDead and "dead" or tostring(c.Health) end
			RVTest.Log((t * 15) .. "s: destroyers " .. #Allies.GetActorsByType("dest") .. "/6, cannons " .. table.concat(hp, ", ") .. " (of " .. startHP .. ")")
		end)
	end
	RVTest.WaitFor("both Grand Cannons destroyed", 240, function()
		return cannons[1].IsDead and cannons[2].IsDead
	end, function()
		local left = #Allies.GetActorsByType("dest")
		RVTest.Expect(left >= 3, "at least three Destroyers survive (" .. left .. "/6)")
		RVTest.Pass("shore defences cleared, " .. left .. "/6 Destroyers left")
	end)
end
