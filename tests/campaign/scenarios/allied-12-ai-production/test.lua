-- Allied 12: the Soviet main base really builds its AI teams [Begin Prod: Bad Guy 1, AITriggerTypes] and
-- uses its superweapons. A small invulnerable Allied base gives the teams something to go for.

Schedule.Nuke = 60
-- The pause between teams is shortened; units take their real build times.
TeamInterval = { easy = 20, normal = 20, hard = 20 }

RVTest.Setup = function()
	local produced = 0
	Utils.Do(Soviets.GetActorsByTypes({ "nahand", "naweap" }), function(f)
		Trigger.OnProduction(f, function() produced = produced + 1 end)
	end)
	Trigger.OnPlayerLost(Allies, function() RVTest.Fail("player lost") end)

	local base = CPos.New(64, 20)
	Actor.Create("gacnst", true, { Owner = Allies, Location = base })
	Actor.Create("gaweap", true, { Owner = Allies, Location = CPos.New(base.X + 5, base.Y) })
	Actor.Create("gapile", true, { Owner = Allies, Location = CPos.New(base.X, base.Y + 5) })
	BeginSovietProduction()

	RVTest.WaitFor("nuclear missile launched", 120, function() return NukesLaunched >= 1 end, function() end)
	RVTest.After(5, function()
		local apoc = Utils.Where(Soviets.GetActorsByType("apoc"), function(a) return not a.IsDead end)[1]
		NextIronCurtain = 0
		IronCurtainTeam({ apoc })
		RVTest.Expect(IronCurtains == 1, "Iron Curtain on a team")
	end)
	local need = { easy = 6, normal = 8, hard = 10 }
	RVTest.WaitFor("Soviet production", 900, function()
		return produced >= need[Difficulty] and (AITeamsSent or 0) >= 1 and (DefenseTeamsBuilt or 0) >= 1
	end, function()
		RVTest.Pass(string.format("%d units built, %d attack teams (%s), %d defence teams, %d nukes",
			produced, AITeamsSent, table.concat(AITeamNames, "; "), DefenseTeamsBuilt, NukesLaunched))
	end)
end
