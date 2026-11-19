-- Measures the two fights the mission hinges on, at the shipped stats:
--  * how long the four Dreadnoughts need to destroy the Statue of Liberty (the player's time limit)
--  * whether Tanya can sink a Dreadnought on her own, and how fast.
-- Passes if the statue lasts at least 150 s and Tanya sinks a Dreadnought within 90 s.

local dreadStart, statueDeath, tanyaKill

RVTest.Setup = function()
	local target = Dreadnoughts[1]
	-- The player would have scouted the fleet by then.
	Actor.Create("camera.10c0", true, { Owner = Allies, Location = target.Location })
	Trigger.AfterDelay(2, function() Tanya.Attack(target, true, true) end)
	Trigger.OnKilled(target, function() tanyaKill = RVTest.Tick end)
	Trigger.OnKilled(Statue, function(self, killer) statueDeath = RVTest.Tick; RVTest.Log("statue killed by " .. (killer and killer.Type or "?")) end)
	local seen = { }
	Trigger.OnDamaged(Tanya, function(self, attacker, damage)
		local k = attacker and attacker.Type or "?"
		if not seen[k] then seen[k] = true; RVTest.Log("Tanya damaged by " .. k .. " (" .. damage .. ")") end
	end)
	RVTest.Log("statue hp " .. Statue.Health .. " tanya hp " .. Tanya.Health)
end

RVTest.OnTick = function(t)
	if t % 250 == 0 then
		RVTest.Log("statue " .. (Statue.IsDead and "dead" or Statue.Health) .. " tanya " .. (Tanya.IsDead and "dead" or Tanya.Health)
			.. " dreads " .. #RA2.Alive(Dreadnoughts))
	end
	if statueDeath and (tanyaKill or Tanya.IsDead or t > statueDeath + 100) then
		local s = statueDeath / 25
		local k = tanyaKill and (tanyaKill / 25) or -1
		local msg = string.format("statue destroyed after %.0fs; Tanya sank a Dreadnought after %.0fs (tanya %s)", s, k, Tanya.IsDead and "dead" or "alive")
		if s >= 150 and k > 0 and k <= 90 then RVTest.Pass(msg) else RVTest.Fail(msg) end
	end
	if t > 25 * 600 then RVTest.Fail("statue still standing after 600s; tanyaKill=" .. tostring(tanyaKill)) end
end
