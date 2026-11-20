-- Balance check for the beacon defence (the mission's key fight). After the opening harass waves, the
-- lab is captured with a mid-game army at the beacon (about what the starting credits, the ore and the
-- derricks buy by then): Yuri's reinforcements plus 16 Rhinos, 4 Flak Tracks, 6 Flak Troopers and 10
-- Conscripts, which engage any enemy that comes near the beacon (a player reacting), and a War Factory's
-- output of two more Rhinos every 30 seconds.
-- The beacon must survive the 5-minute timer (attack waves every minute, every Allied unit hunting, the
-- final rush) and the mission must be won.

Defence = { "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "htnk",
	"htnk", "htnk", "htnk", "htnk", "htk", "htk", "htk", "htk", "flakt", "flakt", "flakt", "flakt", "flakt", "flakt",
	"e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2" }

RVTest.Setup = function()
	Trigger.OnPlayerLost(USSR, function()
		local parts = { }
		for t, d in pairs(DamageBy or { }) do parts[#parts + 1] = t .. "=" .. d end
		RVTest.Fail("beacon lost (final rush " .. tostring(FinalRush) .. ", damage by " .. table.concat(parts, " ") .. ")")
	end)
	Trigger.OnPlayerWon(USSR, function()
		RVTest.Pass("beacon held: lowest health " .. MinHP .. "%, defenders left " .. #RA2.Alive(Defenders))
	end)

	-- Some base so the opening harass has targets, as in a real game.
	local base = RA2.WP(98)
	Actor.Create("napowr", true, { Owner = USSR, Location = base + CVec.New(4, -6) })
	Actor.Create("napowr", true, { Owner = USSR, Location = base + CVec.New(7, -6) })
	Actor.Create("nahand", true, { Owner = USSR, Location = base + CVec.New(4, -2) })

	RVTest.After(240, function()
		Defenders = { }
		for i, t in ipairs(Defence) do
			local a = Actor.Create(t, true, { Owner = USSR, Location = RA2.WP(28) + CVec.New(i % 6 - 3, math.floor(i / 6)) })
			Defenders[#Defenders + 1] = a
		end
		Lab.Owner = USSR
		RVTest.WaitFor("beacon", 30, function() return PsychicBeacon ~= nil end, function()
			MinHP = 100
			DamageBy = { }
			local lastHP = PsychicBeacon.Health
			Trigger.OnDamaged(PsychicBeacon, function(self, attacker)
				local t = attacker and (attacker.Type .. "@" .. attacker.Owner.Name) or "?"
				DamageBy[t] = (DamageBy[t] or 0) + (lastHP - self.Health)
				lastHP = self.Health
			end)
			local track
			track = function()
				if PsychicBeacon.IsDead then return end
				local hp = math.floor(PsychicBeacon.Health * 100 / PsychicBeacon.MaxHealth)
				if hp < MinHP then MinHP = hp end
				Trigger.AfterDelay(5, track)
			end
			track()
			Defend()
			RA2.Every(30, function()
				Utils.Do({ "htnk", "htnk" }, function(t)
					Defenders[#Defenders + 1] = Actor.Create(t, true, { Owner = USSR, Location = RA2.WP(28) + CVec.New(0, 3) })
				end)
			end, function() return RVTest.Done or PsychicBeacon.IsDead or BeaconDeployed end)
			RVTest.After(5, function() RVTest.Screenshot("start", PsychicBeacon.CenterPosition) end)
			local log
			log = function()
				if RVTest.Done or PsychicBeacon.IsDead then return end
				RVTest.Log(string.format("beacon %d%% (min %d%%), defenders %d, allies %d, timer %s", math.floor(PsychicBeacon.Health * 100 / PsychicBeacon.MaxHealth),
					MinHP, #RA2.Alive(Defenders), #Utils.Where(America.GetActors(), function(a) return a.HasProperty("Hunt") end), tostring(TimerRunning)))
				local parts = { }
				for t, d in pairs(DamageBy) do parts[#parts + 1] = t .. "=" .. d end
				RVTest.Log("damage by: " .. table.concat(parts, " ") .. "; AI teams " .. tostring(AITeamsBuilt) .. ", harass " .. tostring(HarassTeams) .. ", spawned " .. tostring(SpawnedTeams))
				Trigger.AfterDelay(DateTime.Seconds(20), log)
			end
			log()
		end)
	end)
end

-- Idle defenders attack the closest enemy within 14 cells of the beacon.
Defend = function()
	if RVTest.Done or PsychicBeacon.IsDead then return end
	local enemies = RA2.ActorsNear(PsychicBeacon.Location, 14, function(a)
		return a.Owner == America and a.HasProperty("Health") and a.HasProperty("Move")
	end)
	if #enemies > 0 then
		Utils.Do(USSR.GetActors(), function(d)
			if d.IsDead or not d.IsIdle or not d.HasProperty("Attack") or not d.HasProperty("Move") then return end
			local target = Closest(Utils.Where(enemies, function(e) return not e.IsDead and d.CanTarget(e) end), d.Location)
			if target then d.Attack(target) end
		end)
	end
	Trigger.AfterDelay(DateTime.Seconds(2), Defend)
end
