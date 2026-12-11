-- Radar movie audio level vs a fullscreen movie (and a dialogue line). Runs without the mission script.
-- tests/campaign/audio/radar-volume.sh records it and checks the radar movie is not quieter than the
-- fullscreen one (it was ~4 dB quieter: mono audio panned at -3 dB, and no in-game boost).
-- "Mis_S2_SofiaSeizeRadar" "Mis_S1_SofiaCrushPentagon"
RVTest.Setup = function()
	USSR = Player.GetPlayer("Player") or Player.GetPlayers(function(p) return p.IsLocalPlayer end)[1]
	Utils.Do(Map.ActorsInWorld, function(a) if string.sub(a.Type, 1, 7) == "ra2amb." then a.Destroy() end end)
	local line = nil
	for k, v in pairs(RA2Data.Speech) do line = line or v end
	RVTest.Log("line " .. tostring(line))
	RVTest.After(6, function()
		RVTest.Log("section D")
		Dialogue.Play(line)
		RVTest.After(12, function()
			RVTest.Log("section V")
			Media.PlayMovieInRadar("s02_p02e.bik", function()
				RVTest.Log("movie done")
				RVTest.After(3, function()
					RVTest.Log("section F")
					Media.PlayMovieFullscreen("s02_f00e.bik", function() RVTest.Pass("done") end)
				end)
			end)
		end)
	end)
end
