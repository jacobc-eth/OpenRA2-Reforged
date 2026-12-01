-- Balance check for the beacon defence (the mission's key fight). After the opening harass waves, the
-- lab is captured with a mid-game army at the beacon (about what the starting credits, the ore and the
-- derricks buy by then): Yuri's reinforcements plus 16 Rhinos, 4 Flak Tracks, 6 Flak Troopers and 10
-- Conscripts, which engage any enemy that comes near the beacon (a player reacting), and a War Factory's
-- output of two more Rhinos every 30 seconds.
-- The opening is played like a player would: the MCV deploys at once, the Barracks trains a base guard
-- (6 Conscripts, 2 Flak Troopers) and the starting credits buy a Tesla Coil and a Flak Cannon for the base
-- (the Americans' AI teams come every 25 s on Hard, the Rocketeer harass at 3:20; a base with no defence for
-- 4 minutes was wiped out on Hard in about half the runs).
-- Once the beacon is the player's, it extends the build area like any structure: the War Factory's first two
-- minutes (eight Rhinos, 7200) go into four Tesla Coils and two Flak Cannons next to it (7400) instead, the
-- original's way to hold the beacon, plus Power Plants whenever power runs short; then the Rhinos follow.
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

	-- What the player loses in the opening, and to what.
	OpeningLosses = { }
	Utils.Do(USSR.GetActors(), function(a)
		if a.HasProperty("Health") then TallyLoss(a) end
	end)

	-- The MCV deploys where it landed (fallback: a Construction Yard in its place if the spot is too cramped).
	Trigger.AfterDelay(DateTime.Seconds(1), function()
		if MCV and not MCV.IsDead then MCV.Deploy() end
		Trigger.AfterDelay(DateTime.Seconds(10), function()
			if #USSR.GetActorsByType("nacnst") > 0 then return end
			RVTest.Log("MCV could not deploy: Construction Yard placed instead")
			local cell = MCV.Location
			MCV.Destroy()
			TallyLoss(Actor.Create("nacnst", true, { Owner = USSR, Location = cell }))
		end)
	end)
	-- The Barracks' first output guards the base: six Conscripts and two Flak Troopers (1200), engaging enemies
	-- that come within 10 cells of the Construction Yard.
	BaseGuard = { }
	for i = 1, 8 do
		Trigger.AfterDelay(DateTime.Seconds(20 + 5 * i), function()
			local hand = USSR.GetActorsByType("nahand")[1]
			if not hand then return end
			local g = Actor.Create(i % 4 == 0 and "flakt" or "e2", true, { Owner = USSR, Location = hand.Location + CVec.New(1, 3) })
			TallyLoss(g)
			BaseGuard[#BaseGuard + 1] = g
		end)
	end
	GuardBase()
	-- Base defence from the starting credits (Tesla Coil 1500, Flak Cannon 700).
	Utils.Do({ { 45, "tesla" }, { 70, "naflak" } }, function(b)
		Trigger.AfterDelay(DateTime.Seconds(b[1]), function()
			local yard = USSR.GetActorsByType("nacnst")[1]
			PlaceDefence(b[2], yard and yard.Location or base, 3, 6)
		end)
	end)
	local opening
	opening = function()
		if RVTest.Done or DamageBy then return end
		local parts = { }
		for k, v in pairs(OpeningLosses) do parts[#parts + 1] = k .. "=" .. v end
		RVTest.Log("opening: player actors " .. #Utils.Where(USSR.GetActors(), function(a) return a.HasProperty("Health") end)
			.. ", American units " .. #Utils.Where(America.GetActors(), function(a) return a.HasProperty("Hunt") end)
			.. ", AI teams " .. tostring(AITeamsBuilt) .. ", harass " .. tostring(HarassTeams) .. "; lost " .. table.concat(parts, " "))
		Trigger.AfterDelay(DateTime.Seconds(20), opening)
	end
	opening()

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
			BeaconStart = DateTime.GameTime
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
			-- The War Factory's first two minutes go into defences next to the beacon, one every 20 s, with a
			-- Power Plant (next to the beacon if there is room) whenever the next one would be short of power.
			-- The Americans hunt the base too: power plants lost there are replaced the same way.
			RA2.Every(10, function() EnsurePower(0) end, function() return RVTest.Done or PsychicBeacon.IsDead or BeaconDeployed end)
			for i, t in ipairs({ "naflak", "tesla", "tesla", "naflak", "tesla", "tesla" }) do
				Trigger.AfterDelay(DateTime.Seconds(20 * i), function()
					if RVTest.Done or PsychicBeacon.IsDead or BeaconDeployed then return end
					EnsurePower(t == "tesla" and 75 or 30)
					PlaceDefence(t, PsychicBeacon.Location, 2, 4)
				end)
			end
			RA2.Every(30, function()
				if DateTime.GameTime < BeaconStart + DateTime.Seconds(120) then return end
				Utils.Do({ "htnk", "htnk" }, function(t)
					Defenders[#Defenders + 1] = Actor.Create(t, true, { Owner = USSR, Location = RA2.WP(28) + CVec.New(0, 3) })
				end)
			end, function() return RVTest.Done or PsychicBeacon.IsDead or BeaconDeployed end)
			RVTest.After(5, function() RVTest.Screenshot("start", PsychicBeacon.CenterPosition) end)
			local log
			log = function()
				if RVTest.Done or PsychicBeacon.IsDead then return end
				local parts = { }
				for k, v in pairs(OpeningLosses) do parts[#parts + 1] = k .. "=" .. v end
				RVTest.Log("player losses: " .. table.concat(parts, " ") .. "; defences " .. #Utils.Where(USSR.GetActors(), function(a)
					return not a.IsDead and (a.Type == "tesla" or a.Type == "naflak") end) .. ", power " .. USSR.PowerState
					.. " (" .. USSR.PowerProvided .. "/" .. USSR.PowerDrained .. ", plants built " .. tostring(PowerPlants) .. ")")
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
			if Utils.Any(BaseGuard, function(g) return g == d end) then return end
			local target = Closest(Utils.Where(enemies, function(e) return not e.IsDead and d.CanTarget(e) end), d.Location)
			if target then d.Attack(target) end
		end)
	end
	Trigger.AfterDelay(DateTime.Seconds(2), Defend)
end

TallyLoss = function(a)
	Trigger.OnKilled(a, function(self, killer)
		local k = self.Type .. "<" .. (killer and killer.Type or "?")
		OpeningLosses[k] = (OpeningLosses[k] or 0) + 1
	end)
end

BuildTerrain = { Clear = true, Road = true, Rough = true, DirtRoad = true }
-- Footprints (cells across) of the structures near the build sites; anything else static counts as 4x4.
Footprint = { napsyb = 2, naradr = 2, nahand = 2, napowr = 3, nacnst = 4, tesla = 1, naflak = 1 }

-- A defence on the free buildable cell closest to the centre, between minRange and maxRange cells away (the
-- player's build area reaches 3 cells beyond a structure). Cells covered by a structure, prop or tree are
-- skipped, as are cells right next to the player's own structures.
PlaceDefence = function(type, centre, minRange, maxRange)
	local statics = RA2.ActorsNear(centre, maxRange + 4, function(a) return a.HasProperty("Health") and not a.HasProperty("Move") end)
	local own = Footprint[type] or 1
	local free = function(cell)
		for x = 0, own - 1 do
			for y = 0, own - 1 do
				if not BuildTerrain[Map.TerrainType(cell + CVec.New(x, y))] then return false end
			end
		end
		for _, a in ipairs(statics) do
			local l, size = a.Location, Footprint[a.Type] or 4
			local gap = a.Owner == USSR and 1 or 0
			if cell.X + own > l.X - gap and cell.X < l.X + size + gap and cell.Y + own > l.Y - gap and cell.Y < l.Y + size + gap then return false end
		end
		return true
	end
	local best, bestD
	for dx = -maxRange, maxRange do
		for dy = -maxRange, maxRange do
			local d = math.abs(dx) + math.abs(dy)
			if math.max(math.abs(dx), math.abs(dy)) >= minRange and (not best or d < bestD) then
				local cell = centre + CVec.New(dx, dy)
				if free(cell) then best, bestD = cell, d end
			end
		end
	end
	if not best then
		RVTest.Log("no room for a " .. type .. " near " .. tostring(centre))
		return
	end
	local a = Actor.Create(type, true, { Owner = USSR, Location = best })
	TallyLoss(a)
	RVTest.Log(type .. " built at " .. tostring(best))
	return a
end

-- Idle base guards attack the closest enemy within 10 cells of the Construction Yard (or the Barracks).
GuardBase = function()
	if RVTest.Done then return end
	local home = USSR.GetActorsByType("nacnst")[1] or USSR.GetActorsByType("nahand")[1]
	if home then
		local enemies = RA2.ActorsNear(home.Location, 10, function(a)
			return a.Owner == America and a.HasProperty("Health") and a.HasProperty("Move")
		end)
		Utils.Do(RA2.Alive(BaseGuard), function(g)
			if not g.IsIdle then return end
			local target = Closest(Utils.Where(enemies, function(e) return not e.IsDead and g.CanTarget(e) end), g.Location)
			if target then g.Attack(target) end
		end)
	end
	Trigger.AfterDelay(DateTime.Seconds(2), GuardBase)
end

-- Coils and Flak Cannons only fire with enough power: build a Power Plant when the surplus would drop below
-- need (one at a time; RV's plants give less power when damaged).
EnsurePower = function(need)
	if USSR.PowerProvided - USSR.PowerDrained >= need then return end
	if PowerPlantBuilt and DateTime.GameTime < PowerPlantBuilt + DateTime.Seconds(10) then return end
	if (PowerPlants or 0) >= 6 then return end
	PowerPlantBuilt = DateTime.GameTime
	PowerPlants = (PowerPlants or 0) + 1
	if PsychicBeacon and not PsychicBeacon.IsDead and PlaceDefence("napowr", PsychicBeacon.Location, 3, 6) then return end
	local yard = USSR.GetActorsByType("nacnst")[1] or USSR.GetActorsByType("nahand")[1]
	if yard then PlaceDefence("napowr", yard.Location, 3, 9) end
end
