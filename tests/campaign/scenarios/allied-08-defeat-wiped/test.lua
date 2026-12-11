-- Losing everything once the reinforcements are in fails the mission [_Loss (player KIA) enabled], [_Loss (Player
-- KIA)], [_Loss Game Over]. The Beacon is handed over by script (shortcut), the landing craft arrive, then every
-- player actor is destroyed.
RVTest.Setup = function()
	Trigger.OnPlayerWon(Allies, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(Allies, function()
		RVTest.Expect(SovietObjective ~= nil and Allies.IsObjectiveFailed(SovietObjective), "objective 2 is the failed one")
		RVTest.Pass("mission lost when everything was destroyed")
	end)
	RVTest.WaitFor("Tanya lands", 50, function() return Tanya.IsInWorld end, function()
		PsychicBeacon.Owner = Allies
	end)
	RVTest.WaitFor("reinforcements arrive", 150, function() return ReinforcementsArrived end, function()
		RVTest.After(15, function()
			-- Tanya's own death is its own loss [_Loss (Tanya KIA)] and always comes first in play; remove her
			-- without a kill so this checks the "everything gone" condition itself.
			Tanya.Destroy()
			RVTest.Log("killing " .. #Allies.GetActors() .. " player actors")
			RA2.Every(1, function()
				Utils.Do(Allies.GetActors(), function(a)
					if not a.IsDead and a.HasProperty("Health") and a.Type ~= "pdplane.reinforcements" then a.Kill() end
				end)
			end, function() return RVTest.Done end)
		end)
	end)
	RVTest.After(300, function() RVTest.Fail("no defeat after losing everything") end)
end
