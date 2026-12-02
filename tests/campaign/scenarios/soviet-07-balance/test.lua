-- Balance check for the Battle Lab defence (the fight the mission hinges on). The player is modelled as a
-- reacting defender: a base with power, a refinery, a War Factory, a radar and three Tesla Coils around the lab,
-- two Flak Cannons out on the Harriers' approach (they come in from the south edge, waypoints 15/17; two more
-- are added a minute after each of the first two Harrier raids), and an army of about 15000 credits (6 Rhinos, 2 Apocalypse
-- tanks, 3 Flak Tracks, 8 Flak Troopers, 6 Tesla Troopers) on top of the starting Conscripts and dogs. Idle
-- defenders attack any enemy within 16 cells of the lab; anti-air units (Flak Tracks, Flak Troopers) wait by the
-- forward Flak Cannons, go for aircraft first and otherwise only fight enemies near them or at the lab; the
-- tanks go for Prism Tanks (which outrange the base defences) first. Damaged buildings are repaired and lost
-- ones rebuilt one at a time. The economy is modelled as one Rhino and one Flak Trooper per minute of mission
-- time plus 300 credits a minute for repairs.
-- Every wave of this difficulty arrives at its original time; quiet stretches are fast-forwarded once a wave is
-- beaten (or after 150 s). The lab must survive every wave and the mission must be won.

Base = {
	{ "napowr", -6, -6 }, { "napowr", -3, -6 }, { "napowr", 0, -7 }, { "narefn", -10, -2 }, { "naweap", 6, 4 }, { "naradr", 5, -5 },
	{ "tesla", 5, 0 }, { "tesla", -4, -3 }, { "tesla", 1, 6 }, { "naflak", 3, 8 }, { "naflak", -1, 10 }
}
-- Where the anti-air units wait: on the line from the lab towards the Harriers' entry (waypoint 15).
AAPoint = CVec.New(1, 9)
Army = { "htnk", "htnk", "htnk", "htnk", "htnk", "htnk", "apoc", "apoc", "htk", "htk", "htk",
	"flakt", "flakt", "flakt", "flakt", "flakt", "flakt", "flakt", "flakt", "shk", "shk", "shk", "shk", "shk", "shk" }
WaveTimes = { 150, 250, 320, 400, 650, 670, 700, 850, 1150, 1300, 1600, 1670, 1800, 2000, 2050, 2100, 2160, 2450, 2550, 2700 }

Defenders = { }
Reinforced = 0

Spawn = function(type, offset)
	local a = Actor.Create(type, true, { Owner = USSR, Location = LabCell + offset })
	Defenders[#Defenders + 1] = a
	return a
end

-- The base's buildings; a lost one is rebuilt (one at a time, every 30 s) as a player would.
Buildings = { }
Build = function(type, offset)
	Buildings[#Buildings + 1] = { type = type, offset = offset, actor = Spawn(type, offset) }
end
Rebuilt = 0
Rebuild = function()
	if RVTest.Done or Lab.IsDead then return end
	for _, b in ipairs(Buildings) do
		if b.actor.IsDead then
			b.actor = Spawn(b.type, b.offset)
			Rebuilt = Rebuilt + 1
			break
		end
	end
	Trigger.AfterDelay(DateTime.Seconds(30), Rebuild)
end

-- One Rhino and one Flak Trooper (and 300 credits for repairs) per minute of mission time so far.
Reinforce = function()
	local due = math.floor(Elapsed() / 60)
	while Reinforced < due do
		Reinforced = Reinforced + 1
		Spawn("htnk", CVec.New(10, 0))
		Spawn("flakt", AAPoint)
		USSR.Cash = USSR.Cash + 300
	end
end

-- Damaged buildings get repaired (the lab first: the others only while there is money to spare).
Repair = function()
	if RVTest.Done or Lab.IsDead then return end
	Utils.Do(USSR.GetActors(), function(b)
		if b.IsDead or b.HasProperty("Move") or not b.HasProperty("StartBuildingRepairs") or b.Health >= b.MaxHealth then return end
		if tostring(b) == tostring(Lab) or USSR.Cash > 1000 then b.StartBuildingRepairs() end
	end)
	Trigger.AfterDelay(DateTime.Seconds(3), Repair)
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
		RVTest.Fail("lab lost (" .. tostring(LabLost) .. ") at " .. Elapsed() .. " s; buildings rebuilt " .. Rebuilt .. "; damage by " .. DamageText()
			.. "; Harriers shot down (killer@cells from the lab) " .. table.concat(HarrierKills, " "))
	end)
	Trigger.OnPlayerWon(USSR, function()
		RVTest.Pass("lab held: lowest health " .. MinHP .. "%, defenders left " .. #RA2.Alive(Defenders) .. " of " .. #Defenders
			.. ", teams " .. TeamsSent .. ", buildings rebuilt " .. Rebuilt .. "; damage by " .. DamageText() .. "; Harriers shot down (killer@cells from the lab) "
			.. table.concat(HarrierKills, " "))
	end)

	LabCell = Lab.Location -- (the lab may die mid-tick: everything else uses this)
	Utils.Do(Base, function(b) Build(b[1], CVec.New(b[2], b[3])) end)
	Rebuild()
	for i, t in ipairs(Army) do Spawn(t, CVec.New(6 + i % 5, -2 + math.floor(i / 5))) end
	Utils.Do(USSR.GetActors(), function(a)
		if a.HasProperty("Move") and a.HasProperty("Health") then Defenders[#Defenders + 1] = a end
	end)

	Trigger.OnDamaged(Lab, function(self, attacker, damage)
		if not damage or damage <= 0 then return end -- (repairs)
		local t = attacker and (attacker.Type .. "@" .. attacker.Owner.Name) or "?"
		DamageBy[t] = (DamageBy[t] or 0) + damage
		local hp = math.floor(self.Health * 100 / self.MaxHealth)
		if hp < MinHP then MinHP = hp end
	end)
	Repair()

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
-- Anti-air units (Flak Tracks, Flak Troopers) switch to aircraft coming at the lab, as a player watching the
-- Harrier strikes would.
AATypes = { htk = true, flakt = true }
AirEnemy = { orca = true, jumpjet = true }
OnAir = { }
HarrierWatched = { }
HarrierKills = { }
OnPrism = { }
VehicleTypes = { htnk = true, apoc = true }
Defend = function()
	if RVTest.Done or Lab.IsDead then return end
	local enemies = RA2.ActorsNear(LabCell, 16, function(a)
		return (a.Owner == America or a.Owner == SpyHouse) and a.HasProperty("Health") and a.IsInWorld
	end)
	-- Harriers (the lab's real threat) before Rocketeers; air units in a wider ring than ground ones.
	local air = Utils.Where(RA2.ActorsNear(LabCell, 22, function(a)
		return a.Owner == America and a.Type == "orca" and a.IsInWorld
	end), function(e) return not e.IsDead end)
	if #air == 0 then air = Utils.Where(enemies, function(e) return AirEnemy[e.Type] end) end
	if #air > 0 and Utils.Any(air, function(e) return e.Type == "orca" end) and DateTime.GameTime - (LastRaid or -10000) > DateTime.Seconds(120) then
		-- After each of the first two Harrier raids the player adds two Flak Cannons on the approach.
		LastRaid = DateTime.GameTime
		Raids = (Raids or 0) + 1
		local cells = ({ { CVec.New(-3, 7), CVec.New(4, 11) }, { CVec.New(-5, 11), CVec.New(1, 13) } })[Raids]
		if cells then
			Trigger.AfterDelay(DateTime.Seconds(60), function()
				if RVTest.Done or Lab.IsDead then return end
				Utils.Do(cells, function(c) Build("naflak", c) end)
				RVTest.Log("two more Flak Cannons on the Harriers' approach after raid " .. Raids)
			end)
		end
	end
	Utils.Do(air, function(e)
		if HarrierWatched[tostring(e)] or e.Type ~= "orca" then return end
		HarrierWatched[tostring(e)] = true
		Trigger.OnKilled(e, function(self, killer)
			local d = math.floor(math.sqrt((self.Location.X - LabCell.X) ^ 2 + (self.Location.Y - LabCell.Y) ^ 2))
			HarrierKills[#HarrierKills + 1] = (killer and killer.Type or "?") .. "@" .. d
		end)
	end)
	Utils.Do(RA2.Alive(Defenders), function(d)
		if not d.IsInWorld or not d.HasProperty("Attack") or not d.HasProperty("Move") then return end
		if AATypes[d.Type] and #air > 0 then
			local cur = OnAir[tostring(d)]
			if d.IsIdle or not cur or cur.IsDead then
				local best, bestDistance
				Utils.Do(air, function(e)
					if e.IsDead or not d.CanTarget(e) then return end
					local dist = math.abs(e.Location.X - d.Location.X) + math.abs(e.Location.Y - d.Location.Y)
					if not best or dist < bestDistance then best, bestDistance = e, dist end
				end)
				if best then
					d.Stop()
					d.Attack(best)
					OnAir[tostring(d)] = best
					return
				end
			else
				return
			end
		end
		OnAir[tostring(d)] = nil
		-- Prism Tanks outrange the base: a player sends the tanks at them first.
		if not AATypes[d.Type] and VehicleTypes[d.Type] then
			local prisms = Utils.Where(enemies, function(e) return e.Type == "sref" and not e.IsDead and d.CanTarget(e) end)
			local cur = OnPrism[tostring(d)]
			if #prisms > 0 and (d.IsIdle or not cur or cur.IsDead) then
				local best, bestDistance
				Utils.Do(prisms, function(e)
					local dist = math.abs(e.Location.X - d.Location.X) + math.abs(e.Location.Y - d.Location.Y)
					if not best or dist < bestDistance then best, bestDistance = e, dist end
				end)
				d.Stop()
				d.Attack(best)
				OnPrism[tostring(d)] = best
				return
			elseif #prisms > 0 then
				return
			end
			OnPrism[tostring(d)] = nil
		end
		if not d.IsIdle then return end
		if AATypes[d.Type] then
			-- Anti-air units only take on ground enemies close to them or at the lab itself, else wait at their post.
			local post = LabCell + AAPoint
			local near = Utils.Where(enemies, function(e)
				return not e.IsDead and d.CanTarget(e) and (math.abs(e.Location.X - d.Location.X) + math.abs(e.Location.Y - d.Location.Y) <= 6
					or math.abs(e.Location.X - LabCell.X) + math.abs(e.Location.Y - LabCell.Y) <= 5)
			end)
			if #near > 0 then
				d.Attack(near[1])
			elseif math.abs(d.Location.X - post.X) + math.abs(d.Location.Y - post.Y) > 3 then
				d.Move(post, 2)
			end
			return
		end
		local best, bestDistance
		Utils.Do(enemies, function(e)
			if e.IsDead or not d.CanTarget(e) then return end
			local dist = math.abs(e.Location.X - d.Location.X) + math.abs(e.Location.Y - d.Location.Y)
			if not best or dist < bestDistance then best, bestDistance = e, dist end
		end)
		if best then
			d.Attack(best)
		elseif math.abs(d.Location.X - LabCell.X) + math.abs(d.Location.Y - LabCell.Y) > 12 then
			d.Move(LabCell + CVec.New(3, 4), 4)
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
