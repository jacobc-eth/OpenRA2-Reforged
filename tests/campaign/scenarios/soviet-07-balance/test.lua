-- Balance check for the Battle Lab defence (the fight the mission hinges on). The player is modelled as a
-- reacting defender: a base with power, a refinery, a War Factory, a radar, three Tesla Coils and two Flak Cannons
-- around the lab, and an army of about 15000 credits (6 Rhinos, 2 Apocalypse tanks, 3 Flak Tracks, 8 Flak
-- Troopers, 6 Tesla Troopers) on top of the starting Conscripts and dogs. Idle defenders attack any enemy within
-- 16 cells of the lab. The economy is modelled as one Rhino and one Flak Trooper per minute of mission time.
-- Every wave of this difficulty arrives at its original time; quiet stretches are fast-forwarded once a wave is
-- beaten (or after 150 s). The lab must survive every wave and the mission must be won.

Base = {
	{ "napowr", -6, -6 }, { "napowr", -3, -6 }, { "napowr", 0, -7 }, { "narefn", -10, -2 }, { "naweap", 6, 4 }, { "naradr", 5, -5 },
	{ "tesla", 5, 0 }, { "tesla", -4, -3 }, { "tesla", 1, 6 }, { "naflak", -5, -1 }, { "naflak", 3, -3 }
}
Army = { "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "apoc", "apoc", "htk", "htk", "htk",
	"flakt", "flakt", "flakt", "flakt", "flakt", "flakt", "flakt", "flakt", "shk", "shk", "shk", "shk", "shk", "shk" }
WaveTimes = { 150, 250, 320, 400, 650, 670, 700, 850, 1150, 1300, 1600, 1670, 1800, 2000, 2050, 2100, 2160, 2450, 2550, 2700 }

Defenders = { }
Reinforced = 0

Spawn = function(type, offset)
	local a = Actor.Create(type, true, { Owner = USSR, Location = Lab.Location + offset })
	Defenders[#Defenders + 1] = a
	return a
end

-- One Rhino and one Flak Trooper per minute of mission time so far.
Reinforce = function()
	local due = math.floor(Elapsed() / 60)
	while Reinforced < due do
		Reinforced = Reinforced + 1
		Spawn("htnk", CVec.New(10, 0))
		Spawn("flakt", CVec.New(10, 1))
	end
end

SkipTo = function(t)
	ClockSkip = math.max(ClockSkip or 0, t - math.floor(DateTime.GameTime / DateTime.Seconds(1)))
end

EnemiesLeft = function()
	return Utils.Where(Utils.Concat(America.GetActors(), SpyHouse.GetActors()), function(a)
		-- (Spies with nothing left to infiltrate idle where they landed: they don't hold a wave up.)
		return not a.IsDead and a.HasProperty("Health") and a.HasProperty("Move") and string.sub(a.Type, 1, 7) ~= "pdplane" and a.Type ~= "spy"
	end)
end

RVTest.Setup = function()
	MinHP = 100
	DamageBy = { }
	Trigger.OnPlayerLost(USSR, function()
		RVTest.Fail("lab lost (" .. tostring(LabLost) .. ") at " .. Elapsed() .. " s; damage by " .. DamageText())
	end)
	Trigger.OnPlayerWon(USSR, function()
		RVTest.Pass("lab held: lowest health " .. MinHP .. "%, defenders left " .. #RA2.Alive(Defenders) .. " of " .. #Defenders
			.. ", teams " .. TeamsSent .. "; damage by " .. DamageText())
	end)

	Utils.Do(Base, function(b) Spawn(b[1], CVec.New(b[2], b[3])) end)
	for i, t in ipairs(Army) do Spawn(t, CVec.New(6 + i % 5, -2 + math.floor(i / 5))) end
	Utils.Do(USSR.GetActors(), function(a)
		if a.HasProperty("Move") and a.HasProperty("Health") then Defenders[#Defenders + 1] = a end
	end)

	local lastHP = Lab.Health
	Trigger.OnDamaged(Lab, function(self, attacker)
		local t = attacker and (attacker.Type .. "@" .. attacker.Owner.Name) or "?"
		DamageBy[t] = (DamageBy[t] or 0) + (lastHP - self.Health)
		lastHP = self.Health
		local hp = math.floor(self.Health * 100 / self.MaxHealth)
		if hp < MinHP then MinHP = hp end
	end)

	Defend()
	Log()
	NextWave(1)
end

DamageText = function()
	local parts = { }
	for t, d in pairs(DamageBy) do parts[#parts + 1] = t .. "=" .. d end
	return table.concat(parts, " ")
end

NextWave = function(i)
	local t = WaveTimes[i]
	if not t then
		RVTest.After(300, function() RVTest.Fail("no victory 5 minutes after the last wave (" .. #AlliedUnitsLeft() .. " Allied units left)") end)
		return
	end
	SkipTo(t)
	Reinforce()
	local waited = 0
	local check
	check = function()
		if RVTest.Done then return end
		waited = waited + 5
		Reinforce()
		if (waited >= 30 and #EnemiesLeft() == 0) or waited >= 150 then
			NextWave(i + 1)
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(5), check)
	end
	Trigger.AfterDelay(DateTime.Seconds(5), check)
end

-- Idle defenders attack the closest enemy within 16 cells of the lab; with nothing around they return to it.
Defend = function()
	if RVTest.Done or Lab.IsDead then return end
	local enemies = RA2.ActorsNear(Lab.Location, 16, function(a)
		return (a.Owner == America or a.Owner == SpyHouse) and a.HasProperty("Health") and a.IsInWorld
	end)
	Utils.Do(RA2.Alive(Defenders), function(d)
		if not d.IsInWorld or not d.IsIdle or not d.HasProperty("Attack") or not d.HasProperty("Move") then return end
		local best, bestDistance
		Utils.Do(enemies, function(e)
			if e.IsDead or not d.CanTarget(e) then return end
			local dist = math.abs(e.Location.X - d.Location.X) + math.abs(e.Location.Y - d.Location.Y)
			if not best or dist < bestDistance then best, bestDistance = e, dist end
		end)
		if best then
			d.Attack(best)
		elseif math.abs(d.Location.X - Lab.Location.X) + math.abs(d.Location.Y - Lab.Location.Y) > 12 then
			d.Move(Lab.Location + CVec.New(3, 4), 4)
		end
	end)
	Trigger.AfterDelay(DateTime.Seconds(2), Defend)
end

Log = function()
	if RVTest.Done then return end
	RVTest.Log(string.format("t=%d lab %d%% (min %d%%), defenders %d/%d, enemies %d, teams %d", Elapsed(),
		math.floor(Lab.Health * 100 / Lab.MaxHealth), MinHP, #RA2.Alive(Defenders), #Defenders, #EnemiesLeft(), TeamsSent))
	Trigger.AfterDelay(DateTime.Seconds(20), Log)
end
