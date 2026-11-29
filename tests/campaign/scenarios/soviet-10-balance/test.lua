-- The fight the opening hinges on: the landing on the defended beach ("well defended, but the only place to
-- land"). The MCV must get ashore and deploy, and the beachhead must survive the first harassment waves
-- (Normal/Hard, brought forward here) with a reacting player: the Rhinos and Conscripts engage whatever
-- comes near, and the base gets two Sentry Guns.
Schedule.Harass1 = 60
Schedule.Harass2 = 30
Schedule.Harass3 = 30

RVTest.Setup = function()
	Trigger.OnPlayerLost(USSR, function() RVTest.Fail("player lost") end)
	local lost = { }
	-- Hits the player's units and buildings take from each Allied house: proof the attack teams engage.
	Hits = { }
	local watched = { }
	RA2.Every(2, function()
		Utils.Do(USSR.GetActors(), function(a)
			local key = tostring(a)
			if watched[key] or a.IsDead or not a.HasProperty("Health") then return end
			watched[key] = true
			Trigger.OnDamaged(a, function(self, attacker)
				if attacker and not attacker.IsDead and attacker.Owner ~= USSR then
					local k = attacker.Owner.InternalName
					Hits[k] = (Hits[k] or 0) + 1
				end
			end)
		end)
	end)
	RVTest.WaitFor("MCV ashore", 90, function()
		local mcv = USSR.GetActorsByType("smcv")[1]
		return mcv ~= nil and mcv.IsInWorld and mcv.IsIdle
	end, function()
		local mcv = USSR.GetActorsByType("smcv")[1]
		RVTest.Log("MCV ashore at " .. mcv.Location.X .. "," .. mcv.Location.Y .. "; landing party " .. #LandingParty ..
			", alive " .. #RA2.Alive(LandingParty))
		Utils.Do(RA2.Alive(LandingParty), function(u)
			Trigger.OnKilled(u, function(self, killer)
				lost[#lost + 1] = self.Type .. (killer and (" by " .. killer.Type .. " of " .. killer.Owner.InternalName) or "")
			end)
		end)
		-- The player drives it up from the waterline to the old Soviet outpost and deploys.
		local spots = { RA2.WP(3), RA2.WP(0), RA2.WP(30), CPos.New(158, 88) }
		local try
		try = function(i)
			if #USSR.GetActorsByType("nacnst") > 0 or mcv.IsDead or i > #spots then return end
			mcv.Stop()
			mcv.Move(spots[i], 1)
			mcv.Deploy()
			Trigger.AfterDelay(DateTime.Seconds(25), function() try(i + 1) end)
		end
		try(1)
		RVTest.WaitFor("Construction Yard", 110, function() return #USSR.GetActorsByType("nacnst") > 0 end, function()
			local cy = USSR.GetActorsByType("nacnst")[1]
			Trigger.OnKilled(cy, function(self, killer)
				RVTest.Fail("Construction Yard destroyed by " .. (killer and (killer.Type .. " of " .. killer.Owner.InternalName) or "?"))
			end)
			Utils.Do({ -3, 3 }, function(dx)
				Actor.Create("nalasr", true, { Owner = USSR, Location = CPos.New(cy.Location.X + dx, cy.Location.Y + 3) })
			end)
			React(cy)
			local after = Difficulty == "easy" and 120 or 240
			RVTest.After(after, function()
				RVTest.Log("losses: " .. #lost .. " (" .. table.concat(lost, ", ") .. "), harass teams " .. tostring(HarassTeams or 0))
				local survivors = #RA2.Alive(LandingParty)
				local hits = { }
				for k, n in pairs(Hits) do hits[#hits + 1] = k .. " " .. n end
				local hitText = #hits > 0 and table.concat(hits, ", ") or "none"
				if Difficulty ~= "easy" and (HarassTeams or 0) < 3 then return RVTest.Fail("harassment waves did not come") end
				if Difficulty ~= "easy" and (Hits.BadGuy1 or 0) + (Hits.BadGuy2 or 0) == 0 then
					return RVTest.Fail("the harassment teams never attacked the beachhead (hits: " .. hitText .. ")")
				end
				RVTest.Pass("beachhead held " .. after .. "s with the Construction Yard; landing party survivors " .. survivors ..
					", losses " .. #lost .. ", hits taken: " .. hitText)
			end)
		end)
	end)
end

-- Idle combat units attack-move on any enemy within 12 cells of the base.
React = function(cy)
	RA2.Every(3, function()
		if cy.IsDead then return end
		local enemies = RA2.ActorsNear(cy.Location, 12, function(a)
			return a.HasProperty("Health") and (a.Owner == BG1 or a.Owner == BG2 or a.Owner == BG3)
		end)
		if #enemies == 0 then return end
		Utils.Do(USSR.GetActorsByTypes({ "htnk", "e2" }), function(u)
			if not u.IsDead and u.IsIdle then u.AttackMove(enemies[1].Location, 2) end
		end)
	end)
end
