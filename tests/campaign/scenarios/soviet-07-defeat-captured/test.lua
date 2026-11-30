-- An Allied Engineer capturing the Battle Lab fails the mission [LabCaptured]. The Engineer is sent by the mission's
-- own capture logic (CaptureRun, as the Engineer teams use) and can't be shot here (rules.yaml).
RVTest.Setup = function()
	Trigger.OnPlayerWon(USSR, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(USSR, function()
		if LabLost ~= "MISSION:Sov07h" then return RVTest.Fail("lost, but not because the lab was captured: " .. tostring(LabLost)) end
		RVTest.Pass("mission lost after the Battle Lab was captured (now " .. Lab.Owner.Name .. ")")
	end)
	RVTest.After(10, function()
		Utils.Do(USSR.GetActorsByType("dog"), function(d) d.Destroy() end)
		local e = Actor.Create("engineer", true, { Owner = America, Location = Lab.Location + CVec.New(4, 4) })
		CaptureRun(e, { "Lab" })
	end)
	RVTest.After(90, function() RVTest.Fail("no defeat 80 s after sending the engineer (lab owner " .. Lab.Owner.Name .. ")") end)
end
