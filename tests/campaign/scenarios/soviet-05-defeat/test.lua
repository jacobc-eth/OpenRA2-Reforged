-- [Player Loses] needs both: every comrade unit (Tesla Troopers, the Tesla Coil, the squads that join) gone
-- AND no Barracks. Losing only the Barracks must not end the mission; losing the comrades as well must.
RVTest.Setup = function()
	Trigger.OnPlayerWon(USSR, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(USSR, function()
		if not ComradesKilled then RVTest.Fail("lost with comrades still alive") return end
		RVTest.Pass("mission lost without comrades and Barracks")
	end)
	RVTest.After(10, function() Barracks.Kill() end)
	RVTest.After(25, function()
		ComradesKilled = true
		Utils.Do(USSR.GetActors(), function(a) if a.HasProperty("Health") and IsComrade(a) then a.Kill() end end)
	end)
	RVTest.After(45, function() RVTest.Fail("no defeat 20 s after losing comrades and Barracks") end)
end
