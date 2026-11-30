-- [Prisoners 1/1b], [Cow 1/1b]: blowing up the barrels of the pens frees the prisoners and the cows, and the
-- barrels' blast ([OilExplosionWH] CellSpread=2 in the map) must not kill them (nobody is invulnerable here).
RVTest.Setup = function()
	local prisoners = RA2.Tagged("Prisoners 1b")
	local cows = RA2.Tagged("Cow 1b")
	RVTest.Expect(#prisoners == 5 and #cows == 3, "five prisoners and three cows tagged")
	if RVTest.Done then return end
	RVTest.After(5, function()
		RA2.Tagged("Prisoners 1")[1].Kill()
		RA2.Tagged("Cow 1")[1].Kill()
	end)
	RVTest.WaitFor("prisoners and cows freed", 30, function() return PrisonersFreed and CowsRescued end, function()
		RVTest.After(3, function()
			local p = #Utils.Where(prisoners, function(a) return not a.IsDead and a.Owner == Allies end)
			local c = #Utils.Where(cows, function(a) return not a.IsDead and a.Owner == Allies end)
			RVTest.Expect(p == 5, "all five prisoners survived the blast and joined (" .. p .. "/5)")
			RVTest.Expect(c == 3, "all three cows survived the blast and joined (" .. c .. "/3)")
			RVTest.Pass("prisoners " .. p .. "/5 and cows " .. c .. "/3 freed")
		end)
	end)
end
