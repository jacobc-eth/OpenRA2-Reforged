-- The Spy hunters ([AITriggerTypes] Hunt for Spies) really come out of the Engineers house's Barracks: the first team
-- at once, the second one TeamDelays later (133-233 s).
local produced = 0
RVTest.Setup = function()
	Utils.Do(SpyHunters.GetActorsByType("nahand"), function(f)
		Trigger.OnProduction(f, function(p, unit) produced = produced + 1 end)
	end)
	RVTest.WaitFor("hunter teams built and sent", 400, function() return (HunterTeams or 0) >= 2 and produced >= 4 end, function()
		RVTest.Pass(HunterTeams .. " hunter teams, " .. produced .. " units produced")
	end)
end
