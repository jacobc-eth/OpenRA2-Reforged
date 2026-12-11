-- The Soviet bases really build units at their factories: the AI teams [AITriggerTypes] (TeamDelay per
-- difficulty, as in the game) and Einstein's assault squads come out of the Barracks and War Factories of the
-- bases that replace the fallen villages.
Schedule.Mirages = 2
Schedule.GiftGuard = 3
Schedule.PlayerStart = 3
Schedule.Invasion = 5
Schedule.SecondWave = 5
Schedule.Production = { 3, 4, 5 }
BaseBuildDelay = { easy = 4, normal = 4, hard = 4 }

RVTest.Setup = function()
	-- Keep the camera on a quiet corner: software rendering of the battles slows the run down a lot.
	RA2.Every(3, function() Camera.Position = RA2.WPos(45) end)
	local produced = { }
	local total = 0
	Trigger.OnAnyProduction(function(producer, unit)
		if not Utils.Any(SovietPlayers, function(p) return unit.Owner == p end) then return end
		total = total + 1
		produced[unit.Type] = (produced[unit.Type] or 0) + 1
	end)
	Trigger.OnPlayerLost(Allies, function() RVTest.Fail("player lost") end)
	-- The villages fall quickly here.
	RVTest.WaitFor("invasion", 120, function() return InvasionStarted end, function()
		RVTest.After(40, function()
			Utils.Do(Germans, function(g)
				Utils.Do(g.GetActors(), function(a)
					if not a.IsDead and a.HasProperty("Health") and not VillageProps[a.Type] then a.Kill() end
				end)
			end)
		end)
	end)
	RVTest.WaitFor("Soviet AI started", 300, function()
		return Utils.All(Armies, function(a) return a.AIStarted end)
	end, function()
		local want = 10
		RVTest.WaitFor(want .. " units built", 400, function() return total >= want end, function()
			local s = ""
			for t, n in pairs(produced) do s = s .. t .. "=" .. n .. " " end
			RVTest.Log("built: " .. s .. "teams " .. AITeamsSent)
			-- A team leaves every TeamDelay seconds (100 s on Easy), so the second may still be on its way; and a base
			-- builds one team at a time, for up to 240 s (CreateTeam's RA2.BuildTeam limit) when it picked a big one
			-- (Hard sent its first team at 157 s and was still building the next 92 s later).
			RVTest.WaitFor("two AI teams sent", 2 * TeamDelay[Difficulty] + 240 + 30, function() return AITeamsSent >= 2 end, function()
				RVTest.Pass(total .. " Soviet units built (" .. s .. "), " .. AITeamsSent .. " AI teams sent")
			end)
		end)
	end)
end
