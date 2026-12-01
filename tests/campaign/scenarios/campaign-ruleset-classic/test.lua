-- The RA2 campaign runs on the locked Classic RA2 ruleset: the player has its prerequisites and an RV-only
-- unit is hidden (classic.hidden), while the Classic YR rules are not active for the player's side.
RVTest.Setup = function()
	RVTest.After(1, function()
		local p = Player.GetPlayer("Player")
		if not p.HasPrerequisites({ "ruleset.classic" }) then return RVTest.Fail("ruleset.classic missing") end
		if not p.HasPrerequisites({ "classic.hidden" }) then return RVTest.Fail("classic.hidden missing") end
		if p.HasPrerequisites({ "classic.yr-rules" }) then return RVTest.Fail("classic.yr-rules active") end
		RVTest.Pass("campaign runs Classic RA2")
	end)
end
