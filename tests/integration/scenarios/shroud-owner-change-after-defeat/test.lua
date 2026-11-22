-- Regression: multiplayer crash "Attempting to add duplicate shroud source" (Stardusk, 2026-11-20).
-- The crash: a Yuri Initiate (whose RevealsShroud also covers Neutral and Enemy players) was mind
-- controlled by an enemy, so its reveal source for the original owner was added. The original owner was
-- then defeated and became a spectator, which Player.RelationshipWith treats as an ally, so the owner
-- change to Creeps (mind control released) skipped removing that source and then added it again.
-- rules.yaml gives the test's GI such a RevealsShroud.
-- The defeat ends this test game about a second later, so the owner changes happen right away.
function RVTest.Setup()
	Plant = Actor.Create("e1", true, { Owner = RVTest.Human, Location = CPos.New(60, -24) })
end

function RVTest.OnTick(t)
	if t == 2 then
		Objective = RVTest.EnemyAI.AddPrimaryObjective("lose")
		RVTest.EnemyAI.MarkFailedObjective(Objective)
	elseif t == 4 then
		if not RVTest.EnemyAI.IsObjectiveFailed(Objective) then
			return RVTest.Fail("EnemyAI was not defeated")
		end
		if not RVTest.Human.IsAlliedWith(RVTest.EnemyAI) then
			return RVTest.Fail("the defeated player is not a spectator (the map must be a skirmish map)")
		end
		Plant.Owner = Player.GetPlayer("Creeps")
	elseif t == 6 then
		Plant.Owner = RVTest.Human
	elseif t == 8 then
		Plant.Owner = Player.GetPlayer("Neutral")
	elseif t == 12 then
		RVTest.Pass("unit changed owner three times after a player was defeated")
	end
end
