-- Harness smoke test: the map loads, scripts run, the simulation advances, actors can be created.
function RVTest.Setup()
	Actor.Create("e1", true, { Owner = RVTest.Human, Location = CPos.New(35, 60) })
end

function RVTest.OnTick(t)
	if t == 50 then
		local gi = RVTest.ActorsOfType("e1")
		if #gi == 1 then
			RVTest.Pass("simulation ran 50 ticks, scripted actor present")
		else
			RVTest.Fail("expected 1 scripted GI, found " .. #gi)
		end
	end
end
