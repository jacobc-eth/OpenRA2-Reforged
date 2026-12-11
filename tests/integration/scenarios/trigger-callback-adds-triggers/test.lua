-- Regression: "Collection was modified" in ActorMap.Tick (seen in the Allied 10 win path). Cell and
-- proximity trigger callbacks run while ActorMap enumerates its triggers; a callback that adds or removes
-- a trigger (common in mission scripts: arm the next trigger, drop this one) broke the enumeration.
function RVTest.Setup()
	Fired = { cell = 0, prox = 0, chained = 0 }
	local here = CPos.New(60, -24)
	Actor.Create("e1", true, { Owner = RVTest.Human, Location = here })
	local cellId
	cellId = Trigger.OnEnteredFootprint({ here, CPos.New(61, -24) }, function(a, id)
		Fired.cell = Fired.cell + 1
		Trigger.RemoveFootprintTrigger(id)
		Trigger.OnEnteredFootprint({ CPos.New(62, -24) }, function() end)
	end)
	Trigger.OnEnteredProximityTrigger(Map.CenterOfCell(here), WDist.FromCells(3), function(a, id)
		Fired.prox = Fired.prox + 1
		Trigger.RemoveProximityTrigger(id)
		Trigger.OnEnteredProximityTrigger(Map.CenterOfCell(here), WDist.FromCells(5), function(b, id2)
			Fired.chained = Fired.chained + 1
			Trigger.RemoveProximityTrigger(id2)
		end)
	end)
end

function RVTest.OnTick(t)
	if t == 40 then
		if Fired.cell == 1 and Fired.prox == 1 and Fired.chained == 1 then
			RVTest.Pass("trigger callbacks added and removed triggers without a crash")
		else
			RVTest.Fail(string.format("fired: cell %d, proximity %d, chained %d (each expected once)", Fired.cell, Fired.prox, Fired.chained))
		end
	end
end
