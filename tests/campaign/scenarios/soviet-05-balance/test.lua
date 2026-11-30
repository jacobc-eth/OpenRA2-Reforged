-- Balance check for the tower defence (Objective 2/3, the mission's scripted fight). The player's starting
-- force stands by the Paris Tower and a Tesla Trooper energizes it at once, so every Allied unit on the map
-- (25 GIs, 12 patrol GIs, 13 Grizzlies, 4 IFVs) hunts towards it after 10 s. The defenders engage enemies
-- within 14 cells of the tower (a player reacting). The tower must survive and the Allies must be beaten.

RVTest.Setup = function()
	Trigger.OnPlayerLost(USSR, function()
		RVTest.Fail(string.format("lost (tower dead: %s, min hp %d%%)", tostring(Tower.IsDead), MinHP or -1))
	end)
	Trigger.OnPlayerWon(USSR, function()
		RVTest.Pass(string.format("won: tower lowest health %d%%, Allies beaten %ds after energizing, defenders left %d of %d",
			MinHP, BeatenAfter or -1, #RA2.Alive(Defenders), DefenderCount))
	end)

	RVTest.After(2, function()
		Defenders = Utils.Where(USSR.GetActors(), function(a) return a.HasProperty("Move") and a.IsInWorld end)
		DefenderCount = #Defenders
		local i = 0
		Utils.Do(Defenders, function(a)
			i = i + 1
			-- The comrades start busy with their original Guard mission: Teleport only queues behind it.
			a.Stop()
			a.Teleport(RA2.WP(7) + CVec.New(2 + i % 4, math.floor(i / 4) % 4))
		end)
		-- Footprint triggers only see real movement: a trooper walks into the tower's ring.
		local trooper = USSR.GetActorsByType("shk")[1]
		trooper.Move(RA2.WP(7))
		MinHP = 100
		StartedAt = DateTime.GameTime
		local track
		track = function()
			if Tower.IsDead or RVTest.Done then return end
			local hp = math.floor(Tower.Health * 100 / Tower.MaxHealth)
			if hp < MinHP then MinHP = hp end
			if AlliesBeaten and not BeatenAfter then BeatenAfter = math.floor((DateTime.GameTime - StartedAt) / 25) end
			Trigger.AfterDelay(5, track)
		end
		track()
		Defend()
		local log
		log = function()
			if RVTest.Done or Tower.IsDead then return end
			RVTest.Log(string.format("tower %d%% (min %d%%), defenders %d, Allied units %d", math.floor(Tower.Health * 100 / Tower.MaxHealth),
				MinHP, #RA2.Alive(Defenders), #AlliedUnits()))
			Trigger.AfterDelay(DateTime.Seconds(30), log)
		end
		log()
	end)
	RVTest.After(900, function() RVTest.Fail("Allies not beaten after 15 minutes (" .. #AlliedUnits() .. " left)") end)
end

Defend = function()
	if RVTest.Done or Tower.IsDead then return end
	local enemies = RA2.ActorsNear(Tower.Location, 14, function(a)
		return a.Owner == Allies and a.HasProperty("Health") and a.HasProperty("Move")
	end)
	if #enemies > 0 then
		Utils.Do(RA2.Alive(Defenders), function(d)
			if not d.IsIdle or not d.HasProperty("Attack") then return end
			local target = Nearest(Utils.Where(enemies, function(e) return not e.IsDead and d.CanTarget(e) end), d.Location)
			if target then d.Attack(target) end
		end)
	end
	Trigger.AfterDelay(DateTime.Seconds(2), Defend)
end
