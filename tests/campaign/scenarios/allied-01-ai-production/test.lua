-- Once the Soviets start production ([Disable Bridge Destroyed]) their Barracks really builds Conscripts.
local produced = 0
RVTest.Setup = function()
	Utils.Do(Soviets.GetActorsByType("nahand"), function(f)
		Trigger.OnProduction(f, function(p, unit) produced = produced + 1 end)
	end)
	RVTest.After(5, StartSovietProduction)
	RVTest.WaitFor("Soviet Barracks produce units", 180, function() return produced >= 3 end, function()
		RVTest.Pass(produced .. " units produced")
	end)
end
