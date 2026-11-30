-- The three computer houses really build their AI teams at their own factories: BadGuy1 and Yuri (BadGuy3)
-- from the start, BadGuy2 once its production begins (moved up from 4:40 for the test), and the first
-- attack team takes the field.
Schedule.Bad2Production = 20

RVTest.Setup = function()
	local built = { }
	Trigger.OnAnyProduction(function(producer, produced)
		local o = produced.Owner.InternalName
		built[o] = (built[o] or 0) + 1
	end)
	local count = function(name) return built[name] or 0 end

	RVTest.WaitFor("defence teams from BadGuy1, BadGuy2 and Yuri", 200, function()
		return count("BadGuy1") >= 3 and count("BadGuy2") >= 3 and count("BadGuy3") >= 3
	end, function()
		RVTest.Log("built: BadGuy1 " .. count("BadGuy1") .. ", BadGuy2 " .. count("BadGuy2") .. ", BadGuy3 " .. count("BadGuy3"))
		RVTest.Expect(#YuriHouse.GetActorsByType("yuri") >= 3, "Yuri's guard of Psychic Commandos/Yuris")
		RVTest.WaitFor("first attack team", 240, function() return (AITeamsBuilt or 0) >= 1 end, function()
			RVTest.Pass("built: BadGuy1 " .. count("BadGuy1") .. ", BadGuy2 " .. count("BadGuy2") .. ", BadGuy3 " .. count("BadGuy3")
				.. "; defence teams " .. DefenseTeamsBuilt .. ", attack teams " .. AITeamsBuilt)
		end)
	end)
end
