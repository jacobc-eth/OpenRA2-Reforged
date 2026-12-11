-- [Prisoners 1/1b], [Cow 1/1b]: blowing up the barrels of the pens frees the prisoners and the cows, and the
-- barrels' blast ([OilExplosionWH] CellSpread=2 in the map) must not kill them (nobody is invulnerable here).
-- A Tanya of the player's shoots the barrels (on Normal/Hard she is the player's only gun), which shows her pistols
-- can blow them under the Classic RA2 ruleset.
RVTest.Setup = function()
	local prisoners = RA2.Tagged("Prisoners 1b")
	local cows = RA2.Tagged("Cow 1b")
	RVTest.Expect(#prisoners == 5 and #cows == 3, "five prisoners and three cows tagged")
	if RVTest.Done then return end
	Utils.Do(Utils.Concat(prisoners, cows), function(a)
		Trigger.OnKilled(a, function(_, killer)
			RVTest.Log(a.Type .. " killed by " .. (killer and (killer.Type .. " of " .. killer.Owner.InternalName) or "?"))
		end)
	end)
	local shoot = function(barrel)
		local c = barrel.Location
		local t = Actor.Create("tany", true, { Owner = Allies, Location = CPos.New(c.X + 4, c.Y) })
		local fire
		fire = function()
			if RVTest.Done or t.IsDead or barrel.IsDead then return end
			if t.IsIdle then t.Attack(barrel, true, true) end
			Trigger.AfterDelay(DateTime.Seconds(1), fire)
		end
		fire()
	end
	RVTest.After(5, function()
		shoot(RA2.Tagged("Prisoners 1")[1])
		shoot(RA2.Tagged("Cow 1")[1])
	end)
	RVTest.WaitFor("prisoners and cows freed", 40, function() return PrisonersFreed and CowsRescued end, function()
		RVTest.After(3, function()
			local p = #Utils.Where(prisoners, function(a) return not a.IsDead and a.Owner == Allies end)
			local c = #Utils.Where(cows, function(a) return not a.IsDead and a.Owner == Allies end)
			RVTest.Expect(p == 5, "all five prisoners survived the blast and joined (" .. p .. "/5)")
			RVTest.Expect(c == 3, "all three cows survived the blast and joined (" .. c .. "/3)")
			RVTest.Pass("Tanya shot the pens open: prisoners " .. p .. "/5 and cows " .. c .. "/3 freed")
		end)
	end)
end
