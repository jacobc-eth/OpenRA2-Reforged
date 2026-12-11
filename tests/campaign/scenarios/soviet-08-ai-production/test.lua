-- Both of Vladimir's bases really build their AI teams at their factories ([Vlad2 Production] at 4:10,
-- [Vlad1 Production] at 5:00, [AITriggerTypes]), counted with Trigger.OnProduction.
local produced = { Vlad1 = 0, Vlad2 = 0 }
RVTest.Setup = function()
	-- A player base for the AI trigger conditions (barracks, war factory, power plants, refineries).
	local mcv = USSR.GetActorsByType("smcv")[1]
	local base = mcv.Location
	mcv.Destroy()
	Actor.Create("nacnst", true, { Owner = USSR, Location = base })
	Actor.Create("napowr", true, { Owner = USSR, Location = base + CVec.New(4, -4) })
	Actor.Create("napowr", true, { Owner = USSR, Location = base + CVec.New(7, -4) })
	Actor.Create("nahand", true, { Owner = USSR, Location = base + CVec.New(-4, -4) })
	Actor.Create("naweap", true, { Owner = USSR, Location = base + CVec.New(5, 2) })
	Actor.Create("narefn", true, { Owner = USSR, Location = base + CVec.New(-5, 3) })
	Actor.Create("narefn", true, { Owner = USSR, Location = base + CVec.New(-5, 8) })

	Utils.Do({ Vlad1, Vlad2 }, function(p)
		Utils.Do(p.GetActorsByTypes({ "nahand", "naweap" }), function(f)
			Trigger.OnProduction(f, function(factory, unit) produced[p.InternalName] = produced[p.InternalName] + 1 end)
		end)
	end)
	RVTest.After(3, function()
		ClockSkip = 240
		RVTest.WaitFor("both bases produce units", 400, function() return produced.Vlad1 >= 3 and produced.Vlad2 >= 3 end, function()
			RVTest.Pass("units produced: Vlad1 " .. produced.Vlad1 .. ", Vlad2 " .. produced.Vlad2 .. "; teams built " .. TeamsBuilt)
		end)
	end)
end
