-- Once the landing is over and the player has taken command, losing every unit and building fails the
-- mission [Player Has Arrived, _Loss (Player Only)]. The Pentagon falling no longer matters by then.
RVTest.Setup = function()
	Trigger.OnPlayerWon(Allies, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(Allies, function()
		RVTest.Expect(PlayerWiped and not PentagonLost, "lost through being wiped out")
		RVTest.Expect(SovietObjective ~= nil and Allies.IsObjectiveFailed(SovietObjective), "objective 2 is the failed one")
		RVTest.Pass("mission lost when the player was wiped out")
	end)
	RVTest.WaitFor("player takes command", 150, function() return CommandTaken end, function()
		RVTest.After(3, function()
			Utils.Do(Pentagon, function(a) if not a.IsDead then a.Kill() end end)
			RVTest.After(5, function()
				RVTest.Expect(not MissionLost, "the Pentagon falling after the handover is not a defeat")
				Utils.Do(Allies.GetActors(), function(a)
					if a.HasProperty("Health") and not a.IsDead then a.Kill() end
				end)
				RVTest.After(25, function() RVTest.Fail("no defeat 25 s after losing everything") end)
			end)
		end)
	end)
end
