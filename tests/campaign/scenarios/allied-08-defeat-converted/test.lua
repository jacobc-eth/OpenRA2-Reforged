-- The Beacon left standing: the Engineers, then the GIs turn and hunt [Engineers Go Evil, GIs go Evil], then Tanya
-- turns at 0:00 and the mission is lost after her movie [Tanya Go Evil, _Loss (Tanya Movie Over)].
-- Shortened timers (the mission reads Schedule in WorldLoaded).
Schedule.EngineersEvil = 60
Schedule.GIsEvil = 75
Schedule.Timer = 70
Schedule.TanyaLoss = 30

RVTest.Setup = function()
	Trigger.OnPlayerWon(Allies, function() RVTest.Fail("player won") end)
	Trigger.OnPlayerLost(Allies, function()
		RVTest.Expect(TanyaConverted, "Tanya was converted")
		RVTest.Expect(Allies.IsObjectiveFailed(TanyaObjective), "the Tanya objective is the failed one")
		RVTest.Pass("mission lost after Tanya turned")
	end)
	RVTest.WaitFor("timer shows", 40, function() return TimerRunning end, function() end)
	-- (Owner changes take effect at the end of the tick.)
	RVTest.WaitFor("Engineers turn", 70, function() return EngineersEvil end, function()
		RVTest.After(1, function()
			RVTest.Expect(#Utils.Where(StartEngineers, function(u) return not u.IsDead and u.Owner == Evil end) >= 1, "the Engineers belong to Evil")
		end)
	end)
	RVTest.WaitFor("GIs turn", 85, function() return GIsEvil end, function()
		RVTest.After(1, function()
			RVTest.Expect(#Utils.Where(StartGIs, function(u) return not u.IsDead and u.Owner == Evil end) >= 1, "the GIs belong to Evil")
			RVTest.Expect(#Utils.Where(StartGIs, function(u) return not u.IsDead and not u.IsIdle end) >= 1, "the turned GIs hunt")
		end)
	end)
	RVTest.WaitFor("Tanya turns", 110, function() return TanyaConverted end, function()
		RVTest.After(1, function()
			RVTest.Expect(Tanya.IsDead or Tanya.Owner == Evil, "Tanya belongs to Evil")
			RVTest.Expect(not TimerRunning, "timer gone")
		end)
	end)
	RVTest.After(200, function() RVTest.Fail("no defeat after Tanya turned") end)
end
