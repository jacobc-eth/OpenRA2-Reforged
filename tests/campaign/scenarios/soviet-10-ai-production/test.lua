-- The Allied bases really build their AI teams [AITriggerTypes]: start the beach base, the inland base and
-- the Weather Control base and count what their factories produce.
TeamInterval = { easy = 10, normal = 10, hard = 10 }

RVTest.Setup = function()
	local produced = { BadGuy1 = 0, BadGuy2 = 0, BadGuy3 = 0 }
	Utils.Do({ BG1, BG2, BG3 }, function(p)
		Utils.Do(p.GetActorsByTypes({ "gapile", "gaweap", "gayard", "gaairc" }), function(f)
			Trigger.OnProduction(f, function(factory, unit)
				produced[p.InternalName] = produced[p.InternalName] + 1
				RVTest.Log(p.InternalName .. " built " .. unit.Type .. " at " .. factory.Type)
			end)
		end)
	end)
	RVTest.After(5, function()
		StartBG1()
		StartBG2()
		StartBG3()
	end)
	RVTest.WaitFor("both bases produce", 240, function()
		return produced.BadGuy1 >= 6 and produced.BadGuy2 >= 3 and produced.BadGuy3 >= 3 and (AITeamsBuilt or 0) >= 6
	end, function()
		RVTest.Pass("beach base built " .. produced.BadGuy1 .. ", inland base " .. produced.BadGuy2 .. ", weather base " .. produced.BadGuy3 .. ", teams " .. AITeamsBuilt)
	end)
end
