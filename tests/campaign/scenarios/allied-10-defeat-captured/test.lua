-- A Soviet Engineer taking Einstein's laboratory fails the mission [Loss Captured by BG1-3]: the AI's
-- Engineer teams capture it through the script (TeamCapture). Engineers are invulnerable here (rules.yaml) so
-- the lab's Pillboxes don't decide the test.
Schedule.Invasion = 10
RVTest.Setup = function()
	Trigger.OnPlayerWon(Allies, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(Allies, function()
		RVTest.Expect(LabCaptured, "the laboratory was captured")
		RVTest.Expect(Allies.IsObjectiveFailed(LabObjective), "the laboratory objective is the failed one")
		RVTest.Pass("mission lost when the Soviets captured the laboratory")
	end)
	RVTest.After(20, function()
		-- An Assault Team 13b of three Engineers, dropped next to the lab.
		local cell = RA2.WP(0)
		local engineers = { }
		for i = 1, 3 do
			engineers[i] = Actor.Create("engineer", true, { Owner = Armies[3].Player, Location = CPos.New(cell.X + i, cell.Y - 4) })
		end
		TeamCapture(engineers, { "calab", "Building" })
	end)
	RVTest.After(90, function() RVTest.Fail("no defeat 70 s after the Engineers were sent") end)
end
