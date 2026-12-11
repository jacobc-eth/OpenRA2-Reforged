-- The Allied houses really build their AI teams at their own factories once they wake up (moved up from
-- 4:00 for the test): BadGuy1's island base, BadGuy2 in the north and the Chronosphere base (BadGuy3).
-- On Normal/Hard a Nuclear Missile Silo makes the Chronosphere base build its Harrier/Rocketeer
-- "Nuke Breaker" team at once [Nuke Buster Jump Start] (on Easy only its AI trigger builds one, later).
Schedule.DefaultBG1 = 5
Schedule.BG2Startup = 10
Schedule.BG3Startup = 10

RVTest.Setup = function()
	local built = { }
	Trigger.OnAnyProduction(function(producer, produced)
		local key = produced.Owner.InternalName
		built[key] = (built[key] or 0) + 1
		built[produced.Type] = (built[produced.Type] or 0) + 1
	end)
	local count = function(name) return built[name] or 0 end
	local summary = function()
		return "BadGuy1 " .. count("BadGuy1") .. ", BadGuy2 " .. count("BadGuy2") .. ", BadGuy3 " .. count("BadGuy3")
			.. " (orca " .. count("orca") .. ", jumpjet " .. count("jumpjet") .. ", e1 " .. count("e1") .. ", mgtk " .. count("mgtk") .. ", fv " .. count("fv") .. ")"
	end

	RVTest.After(1, function()
		Actor.Create("namisl", true, { Owner = USSR, Location = RA2.WP(98) + CVec.New(-6, 6) })
	end)

	local waited = 0
	local poll
	poll = function()
		if RVTest.Done then return end
		if count("BadGuy1") >= 3 and count("BadGuy2") >= 3 and count("BadGuy3") >= 3 and (Difficulty == "easy" or count("orca") >= 2) then
			return RVTest.Pass("built: " .. summary() .. "; defence teams " .. DefenseTeamsBuilt .. ", attack teams " .. AITeamsBuilt)
		end
		waited = waited + 1
		if waited % 30 == 0 then RVTest.Log(waited .. "s: " .. summary() .. "; started AIs " .. tostring(StartedAI) .. ", Nuke Breaker sent " .. tostring(NukeBreakerSent)) end
		if waited >= 300 then
			return RVTest.Fail("not all three Allied bases producing after 300 s: " .. summary() .. "; started AIs " .. tostring(StartedAI))
		end
		Trigger.AfterDelay(DateTime.Seconds(1), poll)
	end
	poll()
end
