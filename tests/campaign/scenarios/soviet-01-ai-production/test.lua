-- The American AI really builds units from its Barracks ([Begin Production], Normal/Hard). RV gives each
-- factory its own queue: production ordered through the player's queue was accepted but never built.
local produced = 0
RVTest.Setup = function()
	if Difficulty == "easy" then
		-- The original only starts American production on Normal and Hard.
		Utils.Do(America.GetActorsByType("gapile"), function(f)
			Trigger.OnProduction(f, function() produced = produced + 1 end)
		end)
		RVTest.After(120, function()
			RVTest.Expect(produced == 0, "no production on Easy")
			RVTest.Pass("easy: no production")
		end)
		return
	end

	Utils.Do(America.GetActorsByType("gapile"), function(f)
		Trigger.OnProduction(f, function(p, unit) produced = produced + 1 end)
	end)
	RVTest.WaitFor("American Barracks produce units", 180, function() return produced >= 3 end, function()
		RVTest.Pass(produced .. " units produced")
	end)
end
