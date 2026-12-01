-- Ruleset dropdown (classic-ra2): the prerequisites it grants an America player, and a GI's first M60 hit on
-- another GI (Classic: 20 x 100 = 2000 against None armour, the official RA2 mod's value; RV: 1500).
function Start()
	if RVTest.Human.HasPrerequisites({ "ruleset.classic" }) ~= true then return RVTest.Fail("ruleset.classic should be true") end
	if RVTest.Human.HasPrerequisites({ "classic.hidden" }) ~= true then return RVTest.Fail("classic.hidden should be true") end
	if RVTest.Human.HasPrerequisites({ "classic.hidden.ra2" }) ~= true then return RVTest.Fail("classic.hidden.ra2 should be true") end
	if RVTest.Human.HasPrerequisites({ "classic.yr-rules" }) ~= false then return RVTest.Fail("classic.yr-rules should be false") end
	Target = Actor.Create("e1", true, { Owner = RVTest.Enemy, Location = CPos.New(60, -24) })
	Shooter = Actor.Create("e1", true, { Owner = RVTest.Human, Location = CPos.New(62, -24) })
	local start = Target.Health
	Trigger.OnDamaged(Target, function()
		if Done then return end
		Done = true
		local dealt = start - Target.Health
		if dealt == 2000 then RVTest.Pass("prerequisites ok, first hit 2000") else RVTest.Fail("first hit " .. dealt .. ", expected 2000") end
	end)
	Shooter.Attack(Target, true, true)
end

function RVTest.OnTick(t)
	if t == 10 then Start() end
	if t == 400 then RVTest.Fail("no hit within 400 ticks") end
end
