-- Regression: a unit ordered to enter/demolish/capture a building it cannot reach (walled in) retried its
-- approach forever and stood still, looking stuck (found with Tanya's C4 in Allied 08). It must give up.
function RVTest.Setup()
	local x, y = 60, -24
	Plant = Actor.Create("gapowr", true, { Owner = RVTest.Enemy, Location = CPos.New(x, y) })
	for i = x - 2, x + 3 do
		for j = y - 2, y + 3 do
			if i == x - 2 or i == x + 3 or j == y - 2 or j == y + 3 then
				Actor.Create("gawall", true, { Owner = Player.GetPlayer("Neutral"), Location = CPos.New(i, j) })
			end
		end
	end
	Tanya = Actor.Create("tany", true, { Owner = RVTest.Human, Location = CPos.New(x + 6, y) })
	Actor.Create("camera.10c0", true, { Owner = RVTest.Human, Location = CPos.New(x, y) })
end

function RVTest.OnTick(t)
	if t == 10 then
		Tanya.Demolish(Plant)
	elseif t > 60 and t % 25 == 0 then
		if Plant.IsDead then return RVTest.Fail("the walled-in plant was destroyed: walls didn't block") end
		if Tanya.IsIdle then return RVTest.Pass("gave up after " .. (t - 10) .. " ticks at " .. tostring(Tanya.Location)) end
	end
	if t == 1500 then RVTest.Fail("still trying after 1490 ticks (stuck)") end
end
