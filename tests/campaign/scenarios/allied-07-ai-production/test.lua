-- The Soviet base really builds its AI teams at its own factories once its MCV has deployed on Niihau
-- [Niihau Captured, BG1 Production Start]. (The outpost is wiped out at once to get there sooner.)
local produced = 0
local watched = { }

local function watchFactories()
	Utils.Do(BadGuy1.GetActorsByTypes({ "nahand", "naweap", "nayard" }), function(f)
		if watched[tostring(f)] then return end
		watched[tostring(f)] = true
		Trigger.OnProduction(f, function() produced = produced + 1 end)
	end)
	Trigger.AfterDelay(DateTime.Seconds(1), watchFactories)
end

RVTest.Setup = function()
	watchFactories()
	RVTest.After(5, function()
		Utils.Do(Niihau.GetActors(), function(a) if a.HasProperty("Health") and not a.IsDead then a.Kill() end end)
	end)
	RVTest.WaitFor("the Soviet base is founded", 200, function() return BaseStarted end, function()
		RVTest.WaitFor("the base produces units", 600, function() return produced >= 4 end, function()
			RVTest.Pass(produced .. " units produced; base nodes " .. BaseBuilt .. "; teams: " .. table.concat(AITeamLog or { }, ", "))
		end)
	end)
end
