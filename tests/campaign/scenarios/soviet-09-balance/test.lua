-- The fight the mission hinges on: getting a Psi-Corps Trooper in range of the President inside the Prism
-- Tower ring by the Alamo.
-- 1. With the base powered, a lone Yuri ordered at the President is stopped before he takes him.
-- 2. The way the original sets it up (one-shot SEALs ring the President, the hints point at turning
--    America's soldiers and sabotaging the power): a turned British Sniper with the captured barracks' GIs
--    thins out the SEALs from beyond the Prism Towers' reach, disguised Spies black out the base (the second
--    one 18 s after the first), then three Yuris move up behind the GIs and take the President. He must be
--    taken unhurt within 75 s of the blackout.
Spawn = function(type, cell, owner)
	return Actor.Create(type, true, { Owner = owner or Latin, Location = cell })
end

RVTest.Setup = function()
	Trigger.OnPlayerLost(Latin, function()
		RVTest.Fail("player lost (President hurt: " .. tostring(PresHurt) .. ", Psi-Corps lost: " .. tostring(PsiCorpsLost) .. ")")
	end)
	Trigger.OnPlayerWon(Latin, function()
		if not Phase2 then return RVTest.Fail("the powered defence let a lone Yuri take the President") end
		RVTest.Pass("President taken " .. (DateTime.GameTime - Phase2) / 25 .. "s after the sabotage; Yuris lost: " .. tostring(YurisLost or 0))
	end)

	RVTest.WaitFor("President arrives", 60, function() return President ~= nil end, function()
		RVTest.After(25, PoweredDefence)
	end)
end

PoweredDefence = function()
	local lone = Spawn("yuri", CPos.New(57, 7))
	lone.Attack(President, true, true)
	local started = DateTime.GameTime
	Trigger.OnKilled(lone, function()
		RVTest.Log("lone Yuri killed after " .. (DateTime.GameTime - started) / 25 .. "s")
	end)
	RVTest.After(40, function()
		RVTest.Log("lone Yuri alive: " .. tostring(not lone.IsDead) .. ", President captured: " .. tostring(PresCaptured or false))
		if not lone.IsDead then lone.Kill() end
		SniperCover()
	end)
end

SEALs = function()
	return #Utils.Where(Utils.Concat(America.GetActorsByType("ghost"), SecretService.GetActorsByType("ghost")), function(a) return not a.IsDead end)
end

SniperCover = function()
	RVTest.Log("SEALs left: " .. SEALs())
	Sniper = Spawn("snipe", CPos.New(53, 6))
	Escort = { }
	for i = 1, 6 do Escort[i] = Spawn("e1", CPos.New(55, 3 + i)) end
	RVTest.After(50, function()
		RVTest.Log("after 50s of sniping: SEALs left " .. SEALs() .. ", sniper alive " .. tostring(not Sniper.IsDead) ..
			", GIs alive " .. #RA2.Alive(Escort))
		Sabotage()
	end)
end

Sabotage = function()
	local plants = America.GetActorsByType("gapowr")
	local sabotaged = false
	Utils.Do(plants, function(p)
		Trigger.OnInfiltrated(p, function(self, infiltrator)
			RVTest.Log("power plant at " .. self.Location.X .. "," .. self.Location.Y .. " infiltrated by " .. infiltrator.Type)
			if sabotaged then return end
			sabotaged = true
			Phase2 = DateTime.GameTime
			Strike()
		end)
	end)
	local sendSpy = function(p)
		local spy = Spawn("spy", CPos.New(p.Location.X - 1, p.Location.Y - 1))
		-- The player disguises them as American GIs first.
		spy.DisguiseAsType("e1", America)
		spy.Infiltrate(p)
		Trigger.OnKilled(spy, function(self, killer)
			RVTest.Log("spy killed at " .. self.Location.X .. "," .. self.Location.Y .. " by " .. (killer and killer.Type or "?"))
		end)
	end
	sendSpy(plants[1])
	RVTest.After(18, function() sendSpy(plants[2]) end)
	RVTest.After(40, function()
		if not sabotaged then RVTest.Fail("no power plant infiltrated within 40s") end
	end)
end

Strike = function()
	local yuris = { Spawn("yuri", CPos.New(55, 6)), Spawn("yuri", CPos.New(55, 8)), Spawn("yuri", CPos.New(54, 7)) }
	YurisLost = 0
	Utils.Do(yuris, function(y)
		Trigger.OnKilled(y, function(self, killer)
			YurisLost = YurisLost + 1
			RVTest.Log("Yuri killed by " .. (killer and (killer.Type .. " of " .. killer.Owner.InternalName) or "?"))
		end)
		y.AttackMove(CPos.New(61, 7), 1)
	end)
	Utils.Do(RA2.Alive(Escort), function(u) u.AttackMove(CPos.New(63, 6), 2) end)
	RVTest.After(8, function()
		Utils.Do(yuris, function(y)
			if not y.IsDead then y.Attack(President, true, true) end
		end)
	end)
	RVTest.After(75, function()
		RVTest.Fail("President not taken 75s after the sabotage (Yuris lost " .. YurisLost .. ", SEALs left " .. SEALs() .. ")")
	end)
end
