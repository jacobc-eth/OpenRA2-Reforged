-- Allied 12 balance: the three elite SEALs (the player's whole force at the start) land in the Tesla-coil
-- compound and must destroy its reactor through the sixteen Conscripts guarding it [ParaSEALS, Generators
-- Destroyed]. A reacting player: one SEAL goes for the reactor with C4 while the others shoot the Conscripts
-- that come close; the prisoners are left alone.
-- Pass: the reactor falls within 120 s of the landing with at least one SEAL alive, and the chronoshifted IFVs
-- then hold against what is left of the compound for 60 s.

RVTest.Setup = function()
	Trigger.OnPlayerLost(Allies, function() RVTest.Fail("player lost (all SEALs died before the reactor fell)") end)
	RVTest.WaitFor("SEALs on the ground", 90, function() return #Allies.GetActorsByType("ghost") == 3 end, function()
		local seals = Allies.GetActorsByType("ghost")
		Utils.Do(seals, function(s)
			Trigger.OnDamaged(s, function(self, attacker, damage)
				RVTest.Log("SEAL hit for " .. tostring(damage) .. " by " .. (attacker and (attacker.Type .. "/" .. attacker.Owner.InternalName) or "?"))
			end)
			Trigger.OnKilled(s, function() RVTest.Log("SEAL killed at " .. s.Location.X .. "," .. s.Location.Y) end)
		end)
		local reactor = CoilGuard.GetActorsByType("napowr")[1]
		local start = DateTime.GameTime
		seals[1].Attack(reactor, true, true)
		local react
		react = function()
			if ReactorDown then return end
			Utils.Do(RA2.Alive(seals), function(s)
				if s == seals[1] and not s.IsIdle then return end
				local foes = RA2.ActorsNear(s.Location, 6, function(a) return a.Owner == CoilGuard and a.Type == "e2" end)
				if #foes > 0 and s.IsIdle then s.Attack(foes[1]) elseif s.IsIdle then s.Attack(reactor, true, true) end
			end)
			Trigger.AfterDelay(DateTime.Seconds(1), react)
		end
		react()
		RVTest.WaitFor("reactor destroyed", 120, function() return ReactorDown end, function()
			local alive = #RA2.Alive(seals)
			local conscripts = #CoilGuard.GetActorsByType("e2")
			RVTest.Log(string.format("reactor down after %d s, SEALs alive %d, Conscripts left %d",
				(DateTime.GameTime - start) / 25, alive, conscripts))
			RVTest.Expect(alive >= 1, "a SEAL survives")
			RVTest.WaitFor("chronoshifted IFVs", 60, function() return ChronoUnits["IFVs"] ~= nil end, function()
				Utils.Do(ChronoUnits["IFVs"], function(v) v.Hunt() end)
				RVTest.After(60, function()
					local ifvs = #RA2.Alive(ChronoUnits["IFVs"])
					RVTest.Log(string.format("IFVs alive after 60 s: %d, Conscripts left %d", ifvs, #CoilGuard.GetActorsByType("e2")))
					RVTest.Expect(ifvs >= 4, "at least half of the IFVs survive the compound")
					RVTest.Pass("SEAL raid and IFV landing hold")
				end)
			end)
		end)
	end)
end
