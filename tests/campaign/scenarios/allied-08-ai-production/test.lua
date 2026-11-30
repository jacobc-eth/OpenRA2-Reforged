-- BadGuy2's AI (from 0:52) and BadGuy1's (once the player has a Construction Yard) really build their teams.
-- BadGuy2 has only a Barracks and the map makes dogs/Soviet Engineers unbuildable, so its only team is Attk
-- Infantry 4 (Normal/Hard, once the player has a Barracks); on Easy it builds nothing. No dog or Engineer may
-- ever be produced.
Schedule.BG2Production = 5
TeamInterval = { easy = 15, normal = 15, hard = 15 }
local produced = { BadGuy1 = 0, BadGuy2 = 0 }
local forbidden = 0
RVTest.Setup = function()
	Utils.Do({ BadGuy1, BadGuy2 }, function(p)
		Utils.Do(p.GetActorsByTypes({ "nahand", "naweap" }), function(f)
			Trigger.OnProduction(f, function(_, u)
				produced[p.InternalName] = produced[p.InternalName] + 1
				if u.Type == "dog" or u.Type == "engineer" or (p == BadGuy2 and u.Type ~= "e2") then
					forbidden = forbidden + 1
					RVTest.Log(p.InternalName .. " built " .. u.Type)
				end
			end)
		end)
	end)
	RVTest.After(3, function()
		Utils.Do({ { "gacnst", 96, -50 }, { "gapile", 101, -50 }, { "gaweap", 96, -54 }, { "gapowr", 101, -54 } }, function(b)
			Actor.Create(b[1], true, { Owner = Allies, Location = CPos.New(b[2], b[3]) })
		end)
	end)
	RVTest.After(240, function()
		RVTest.Log("produced: BadGuy1 " .. produced.BadGuy1 .. ", BadGuy2 " .. produced.BadGuy2)
		RVTest.Expect(BG1AIStarted, "BadGuy1's AI started with the Construction Yard")
		RVTest.Expect(forbidden == 0, "no unbuildable types produced (" .. forbidden .. ")")
		if Difficulty == "easy" then
			RVTest.Expect(produced.BadGuy2 == 0, "BadGuy2 builds nothing on Easy (" .. produced.BadGuy2 .. ")")
		else
			RVTest.Expect(produced.BadGuy2 >= 8, "BadGuy2 built Attk Infantry 4 (" .. produced.BadGuy2 .. ")")
		end
		RVTest.Expect(produced.BadGuy1 >= 5, "BadGuy1 built a team (" .. produced.BadGuy1 .. ")")
		RVTest.Pass("BadGuy1 " .. produced.BadGuy1 .. " units, BadGuy2 " .. produced.BadGuy2 .. " units")
	end)
end
