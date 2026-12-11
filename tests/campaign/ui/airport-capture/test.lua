-- UI check (driven by xclick): an Engineer ordered into the Soviet 01 airport captures it.
-- The airport yard uses RA2 tunnel-floor tiles that the mod's tileset marks impassable; the importer must
-- restore their original terrain (TerrainOverride) or the engineer can never reach the building.
RVTest.Setup = function()
	RVTest.After(3, function()
		Eng = Actor.Create("engineer", true, { Owner = USSR, Location = Airport.Location + CVec.New(3, 0) })
		Actor.Create("camera.6c0", true, { Owner = USSR, Location = Airport.Location })
		Camera.Position = Eng.CenterPosition
		RVTest.Log("READY-SELECT")
		RVTest.After(8, function()
			Camera.Position = Airport.CenterPosition
			RVTest.Log("READY-ORDER")
			RVTest.WaitFor("airport captured by the engineer", 40, function() return Airport.Owner == USSR end, function()
				RVTest.Pass("engineer captured the airport")
			end)
		end)
	end)
end
