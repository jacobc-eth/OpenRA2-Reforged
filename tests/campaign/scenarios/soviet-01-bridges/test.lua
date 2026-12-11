-- High bridges: the intact north bridge can be crossed; the bridge at the hut is broken at start and
-- blocks the crossing until its sections are restored (what the hut repair does); then tanks cross.

local function nearX(a, x) return math.abs(a.Location.X - x) <= 1 end

RVTest.Setup = function()
	Trigger.OnPlayerLost(USSR, function() RVTest.Fail("player lost") end)
	RVTest.After(2, function()
		RVTest.Expect(#RA2.BridgeSections(75, 1) == 0, "the hut bridge is broken at start")
		local dead = RA2.ActorsNear(RA2.WP(75), 1, function(a) return a.Type == "bridge1.dead" end)
		RVTest.Expect(#dead == 3, "three destroyed sections left as repairable placeholders (got " .. #dead .. ")")
		RVTest.Expect(#RA2.ActorsNear(CPos.New(68, 18), 4, function(a) return a.Type == "bridge2" end) == 8, "north bridge intact")
		if RVTest.Done then return end

		North = Actor.Create("htnk", true, { Owner = USSR, Location = CPos.New(68, 25) })
		North.Move(CPos.New(68, 11))
		East = Actor.Create("htnk", true, { Owner = USSR, Location = CPos.New(100, 37) })
		East.Move(CPos.New(90, 37))
		RVTest.WaitFor("tank crosses the intact north bridge", 40, function() return North.Location.Y <= 12 end, function() end)
		RVTest.After(25, function()
			RVTest.Expect(East.Location.X >= 98, "the broken bridge blocks the crossing (tank at " .. tostring(East.Location) .. ")")
			if RVTest.Done then return end
			-- Same as BridgePlaceholder.Repair (what the hut does): replace each dead section with a live one.
			Utils.Do(dead, function(d)
				local loc = d.Location
				d.Destroy()
				Actor.Create("bridge1", true, { Owner = d.Owner, Location = loc })
			end)
			RVTest.After(1, function()
				RVTest.Expect(#RA2.BridgeSections(75, 1) == 3, "sections restored")
				East.Move(CPos.New(90, 37))
				RVTest.WaitFor("tank crosses the repaired bridge", 40, function() return East.Location.X <= 91 end, function()
					RVTest.Pass("bridges block, repair and carry traffic")
				end)
			end)
		end)
	end)
end
