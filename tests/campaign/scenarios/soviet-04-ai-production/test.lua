-- Soviet 04: the Allied AI really builds its base nodes and its teams at its own factories
-- [BG1 Production Begin, AITriggerTypes]. The player owns what the AI triggers look for.

-- Base nodes and the pause between teams are shortened; units take their real build times.
NodeSeconds = function() return 3 end
TeamInterval = { easy = 30, normal = 30, hard = 30 }

RVTest.Setup = function()
	local produced = 0
	Trigger.OnAnyProduction(function(producer, unit)
		if unit.Owner == Allies then produced = produced + 1 end
	end)
	Trigger.OnPlayerLost(USSR, function() RVTest.Fail("player lost") end)

	USSR.GetActorsByType("smcv")[1].Deploy()
	Actor.Create("nahand", true, { Owner = USSR, Location = CPos.New(60, 44) })
	Actor.Create("naweap", true, { Owner = USSR, Location = CPos.New(58, 36) })
	Utils.Do({ 1, 2, 3, 4 }, function(i) Actor.Create("htnk", true, { Owner = USSR, Location = CPos.New(70 + i, 36) }) end)
	Actor.Create("v3", true, { Owner = USSR, Location = CPos.New(66, 34) })
	Utils.Do({ 1, 2, 3 }, function(i) Actor.Create("e2", true, { Owner = USSR, Location = CPos.New(64 + i, 42) }) end)

	Actor.Create("gacnst", true, { Owner = Allies, Location = CPos.New(117, -59) })

	local need = { easy = 8, normal = 10, hard = 12 }
	RVTest.WaitFor("Allied production", 900, function()
		return (NodesBuilt or 0) >= 12 and produced >= need[Difficulty] and (AITeamsSent or 0) >= 1 and (DefenseTeamsBuilt or 0) >= 1
	end, function()
		RVTest.Pass(string.format("%d base nodes, %d units built, %d attack teams (%s), %d defence teams",
			NodesBuilt, produced, AITeamsSent, table.concat(AITeamNames, "; "), DefenseTeamsBuilt))
	end)
end
