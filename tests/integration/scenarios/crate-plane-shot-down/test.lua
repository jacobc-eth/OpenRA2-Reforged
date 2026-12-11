-- #131: crate delivery planes destroyed before dropping their crate (e.g. shot down).
-- The crate is created outside the world as the plane's cargo; it used to register in the actor map
-- anyway, so when the plane died the disposed crate was left behind and the next crate plane crashed
-- the pathfinder ("Attempted to get trait from destroyed object (crate ...)").
-- Ground units keep pathing so the hierarchical pathfinder (which listens for cell updates) exists.
local planesKilled = 0
local Target = 8
local movers = {}
local Waypoints = {}

function RVTest.Setup()
	-- RA2 maps are isometric: only cells from Map.RandomCell() are guaranteed to be on the map.
	for i = 1, 6 do
		Waypoints[i] = Map.RandomCell()
	end

	for i = 1, 4 do
		movers[i] = Actor.Create("mtnk", true, { Owner = RVTest.Human, Location = Waypoints[i] })
	end
end

function RVTest.OnTick(t)
	if t % 50 == 1 then
		for i, m in ipairs(movers) do
			if not m.IsDead then
				m.Move(Waypoints[((i + math.floor(t / 50)) % #Waypoints) + 1])
			end
		end
	end

	-- Let each plane live a few ticks so crates are created on separate ticks after earlier planes died.
	if t % 20 == 0 then
		for _, plane in ipairs(RVTest.ActorsOfType("pdplane.crate")) do
			-- Destroy() only queues RemoveSelf after the delivery flight; Stop() first so the plane is
			-- removed now, crate still aboard (disposed with it, never having been in the world).
			plane.Stop()
			plane.Destroy()
			planesKilled = planesKilled + 1
			RVTest.Log("destroyed crate plane #" .. planesKilled)
		end
	end

	if planesKilled >= Target and t >= 400 then
		RVTest.Pass(planesKilled .. " crate planes destroyed mid-delivery while units pathed; no crash")
	elseif t >= 3000 then
		RVTest.Fail("only " .. planesKilled .. " crate planes appeared in 3000 ticks (scenario did not exercise the bug)")
	end
end
