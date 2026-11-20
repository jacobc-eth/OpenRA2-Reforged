-- The mission's intended solution still works with RV's stats: Tanya, coming out of the river east of the
-- Academy, can destroy both flak cannons with C4 and survive; then the eight Rocketeers can destroy a sentry
-- gun at the Academy gate without losing half of their number.

RVTest.Setup = function()
	Trigger.OnPlayerLost(Allies, function() RVTest.Fail("player lost") end)
	local flak = Nod.GetActorsByType("naflak")
	local hitBy = { }
	Trigger.OnDamaged(Tanya, function(self, attacker, damage)
		local k = attacker and (attacker.Type .. "@" .. attacker.Owner.InternalName) or "?"
		hitBy[k] = (hitBy[k] or 0) + damage
	end)
	DamageLog = function()
		for k, v in pairs(hitBy) do RVTest.Log("Tanya damaged by " .. k .. ": " .. v) end
	end
	RVTest.After(1, function()
		Tanya.Teleport(RA2.WP(74))
		-- The player scouts first: Tanya can't target what she can't see.
		Utils.Do(flak, function(f) Actor.Create("camera.6c0", true, { Owner = Allies, Location = f.Location }) end)
		Actor.Create("camera.6c0", true, { Owner = Allies, Location = CPos.New(78, -10) })
		Trigger.AfterDelay(25, function()
			-- Like a player would, she shoots the Conscript guarding the flak first.
			local guard = Map.NamedActor("Infantry0")
			if guard and not guard.IsDead then Tanya.Attack(guard) end
			Utils.Do(flak, function(f) Tanya.Demolish(f) end)
		end)
		RA2.Every(10, function() RVTest.Log("Tanya at " .. Tanya.Location.X .. "," .. Tanya.Location.Y .. " hp " .. Tanya.Health .. " flak alive " .. #RA2.Alive(flak)) end, function() return Tanya.IsDead or RVTest.Done end)
		local start = RVTest.Tick
		RVTest.WaitFor("Tanya destroyed both flak cannons", 120, function()
			return #RA2.Alive(flak) == 0
		end, function()
			RVTest.Log("flak down in " .. (RVTest.Tick - start) / 25 .. "s, Tanya health " .. (Tanya.IsDead and 0 or Tanya.Health))
			DamageLog()
			RVTest.Expect(not Tanya.IsDead and Tanya.Health * 2 > Tanya.MaxHealth, "Tanya survived with more than half her health")
			Rocketeers()
		end)
	end)
end

Rocketeers = function()
	local gun = RA2.Tagged("Confed Base Pentrated")[1]
	local jets = { }
	for i = 1, 8 do
		jets[i] = Actor.Create("jumpjet", true, { Owner = Allies, Location = CPos.New(88 + (i % 4), 6 + math.floor(i / 4)) })
	end
	Actor.Create("camera.6c0", true, { Owner = Allies, Location = gun.Location })
	local start = RVTest.Tick
	Trigger.AfterDelay(25, function() Utils.Do(jets, function(j) j.Attack(gun) end) end)
	RVTest.WaitFor("Rocketeers destroyed the sentry gun", 90, function() return gun.IsDead end, function()
		local alive = #RA2.Alive(jets)
		RVTest.Log("sentry gun down in " .. (RVTest.Tick - start) / 25 .. "s with " .. alive .. "/8 Rocketeers left")
		RVTest.Expect(alive >= 5, "at most three Rocketeers lost")
		RVTest.Pass("Tanya took the flak, " .. alive .. "/8 Rocketeers survived the sentry gun")
	end)
end
