-- Measures the two fights the mission hinges on, with the map's own statue/Tanya overrides on the Classic RA2 rules:
--  * how long the Dreadnoughts need to destroy the Statue of Liberty (the player's time limit): measured if it
--    falls within 300 s, otherwise extrapolated from the damage taken in 300 s
--  * whether Tanya can sink a Dreadnought on her own, and how fast.
-- Passes if the statue lasts at least 150 s and Tanya sinks a Dreadnought within 90 s.

local tanyaKill, statueDeath, startHP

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
	startHP = Statue.Health
	RVTest.Log("statue hp " .. Statue.Health .. "/" .. Statue.MaxHealth .. " tanya hp " .. Tanya.Health .. "/" .. Tanya.MaxHealth)
end

local function finish(seconds, how)
	local k = tanyaKill and (tanyaKill / 25) or -1
	local msg = string.format("statue %s %.0fs; Tanya sank a Dreadnought after %.0fs (tanya %s)", how, seconds, k,
		Tanya.IsDead and "dead" or "alive")
	if seconds >= 150 and k > 0 and k <= 90 then RVTest.Pass(msg) else RVTest.Fail(msg) end
end

RVTest.OnTick = function(t)
	if RVTest.Done then return end
	if t % 250 == 0 then
		RVTest.Log("statue " .. (Statue.IsDead and "dead" or Statue.Health) .. " tanya " .. (Tanya.IsDead and "dead" or Tanya.Health)
			.. " dreads " .. #RA2.Alive(Dreadnoughts))
	end
	if statueDeath then
		finish(statueDeath / 25, "destroyed after")
	elseif t >= 25 * 300 then
		local lost = startHP - Statue.Health
		local projected = lost > 0 and (startHP / lost * t / 25) or 100000
		finish(projected, string.format("lost %d of %d HP in %ds, projected destruction after", lost, startHP, t / 25))
	end
end
