-- Regression: "Collection was modified; enumeration operation may not execute" in World.Tick
-- (effects.DoTimed), seen in the Allied 09 balance test. Reinforcements.Reinforce with an interval spawns
-- the later units from a SpawnActorEffect, which added them to the world inside its own Tick, i.e. while
-- World.Tick enumerated the effect list. Anything the new actor's added-to-world handlers do that adds an
-- effect (here a Lua OnAddedToWorld trigger that flashes the unit) then broke that enumeration.
function RVTest.Setup()
	Spawned = 0
	local units = Reinforcements.Reinforce(RVTest.Human, { "e1", "e1", "e1", "e1" },
		{ CPos.New(60, -24), CPos.New(62, -24) }, 5)
	Utils.Do(units, function(u)
		Trigger.OnAddedToWorld(u, function(a)
			Spawned = Spawned + 1
			a.Flash(HSLColor.White, 2, 2)
		end)
	end)
end

function RVTest.OnTick(t)
	if t == 60 then
		if Spawned < 3 then
			RVTest.Fail("only " .. Spawned .. " delayed reinforcements arrived")
		else
			RVTest.Pass(Spawned .. " delayed reinforcements arrived and flashed without a crash")
		end
	end
end
