-- Once Cuba wakes up [BG2 AITrig & Prod Start] the Soviet base really builds its AI teams [AITriggerTypes] at
-- its Barracks, War Factory and naval yards (the player's start base qualifies for several of them).
Schedule.ControlOnline = 10
-- The AI's own pace is a team every 133-233 s; check the factories with a team every 20 s.
TeamDelay = { easy = 20, normal = 20, hard = 20 }
RVTest.Setup = function()
	-- Keep the camera on a quiet corner: software rendering of the battles slows the run down a lot.
	RA2.Every(3, function() Camera.Position = RA2.WPos(86) end)
	local produced = { }
	local total = 0
	Trigger.OnAnyProduction(function(producer, unit)
		if unit.Owner ~= Soviets then return end
		total = total + 1
		produced[unit.Type] = (produced[unit.Type] or 0) + 1
	end)
	RVTest.After(15, function()
		-- The player completes the Chronosphere (Objective 1): Cuba wakes up.
		local cell = RA2.WP(98)
		Actor.Create("gacsph", true, { Owner = Allies, Location = CPos.New(cell.X - 6, cell.Y + 6) })
	end)
	RVTest.WaitFor("Soviet production starts", 60, function() return SovietProduction end, function()
		-- "Create Team" recruits the base's idle units before building: remove the pre-placed ones (a scripted
		-- shortcut) so the teams have to come out of the factories.
		Utils.Do(Soviets.GetActors(), function(a)
			if not a.IsDead and a.HasProperty("Move") and not Assigned[tostring(a)] and a.Type ~= "harv" then a.Destroy() end
		end)
		local want = 8
		-- The Base Defense teams [Create BG Defense Teams] build their missing units too: wait for an AI team as well.
		RVTest.WaitFor(want .. " units built and an AI team sent", 400, function() return total >= want and AITeamsSent >= 1 end, function()
			local s = ""
			for t, n in pairs(produced) do s = s .. t .. "=" .. n .. " " end
			RVTest.Expect(AITeamsSent >= 1, "AI teams sent (" .. AITeamsSent .. ")")
			RVTest.Pass(total .. " Soviet units built (" .. s .. "), teams " .. AITeamsSent)
		end)
	end)
end
