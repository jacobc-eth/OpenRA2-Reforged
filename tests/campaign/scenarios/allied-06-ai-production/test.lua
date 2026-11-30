-- Both Soviet bases really build their AI teams at their own Barracks / War Factory once their AI is running
-- ([BG1 Production Start (Sees BG1)], [Prism Fodder 2 Go]).
local produced = { BadGuy1 = 0, BadGuy2 = 0 }

RVTest.Setup = function()
	Utils.Do({ BadGuy1, BadGuy2 }, function(p)
		Utils.Do(p.GetActorsByTypes({ "nahand", "naweap" }), function(f)
			Trigger.OnProduction(f, function(_, unit)
				produced[unit.Owner.InternalName] = produced[unit.Owner.InternalName] + 1
			end)
		end)
	end)

	RVTest.After(5, function()
		-- A GI by the northern base's refinery wakes it up; the southern one is started as after the handover.
		local refinery = Map.NamedActor("Structure1033147")
		Actor.Create("e1", true, { Owner = Allies, Location = CPos.New(refinery.Location.X + 4, refinery.Location.Y + 3) })
		StartAI(BadGuy2)
	end)
	for i = 1, 8 do
		RVTest.After(i * 30, function()
			RVTest.Log(i * 30 .. "s: produced BadGuy1 " .. produced.BadGuy1 .. ", BadGuy2 " .. produced.BadGuy2 .. "; AI started "
				.. tostring(AIStarted and AIStarted.BadGuy1) .. "/" .. tostring(AIStarted and AIStarted.BadGuy2) .. "; teams " .. table.concat(AITeamLog or { }, ", "))
		end)
	end
	RVTest.WaitFor("both bases produce units", 240, function() return produced.BadGuy1 >= 3 and produced.BadGuy2 >= 3 end, function()
		RVTest.Pass("BadGuy1 built " .. produced.BadGuy1 .. ", BadGuy2 " .. produced.BadGuy2 .. " units; teams: "
			.. table.concat(AITeamLog or { }, ", "))
	end)
end
