-- Manual UI check (driven by xclick from outside): an Engineer ordered into the bridge hut repairs the
-- broken high bridge.
RVTest.Setup = function()
	local hut = RA2.Tagged("Disable Bridge Audio")[1]
	RVTest.After(3, function()
		Eng = Actor.Create("engineer", true, { Owner = USSR, Location = hut.Location + CVec.New(2, 0) })
		Actor.Create("camera.6c0", true, { Owner = USSR, Location = hut.Location })
		Camera.Position = Eng.CenterPosition
		RVTest.Log("READY-SELECT")
		RVTest.After(8, function()
			Camera.Position = hut.CenterPosition
			RVTest.Log("READY-ORDER")
			RVTest.WaitFor("bridge repaired by the engineer", 40, function() return #RA2.BridgeSections(75, 1) >= 3 end, function()
				RVTest.Pass("engineer repaired the bridge via the hut")
			end)
		end)
	end)
end
