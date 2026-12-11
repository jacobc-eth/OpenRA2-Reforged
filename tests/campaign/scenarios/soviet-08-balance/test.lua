-- Balance check for Soviet 08's two fights. The player is modelled as reacting: the starting army plus a base built
-- by the test (Construction Yard, four power plants, barracks, refinery, War Factory, radar, three Tesla Coils, two
-- Sentry Guns, a Flak Cannon) and an economy of one Rhino and one Conscript per minute and an Apocalypse tank every
-- two minutes; idle units attack enemies within 18 cells of the Construction Yard, and up to four tanks drive out
-- to V3 Launchers shelling the base from further away. Like a player, it repairs damaged buildings and rebuilds
-- lost power plants and defences one at a time from its credits (RA2 build times: cost / 1000 x 42 s), so the
-- AI's V3 raids on the power plants don't leave the Tesla Coils dark.
--  1. Hold: the paratrooper drops, the scouts and both AI bases' teams until 15:00 (a third of the original's par
--     time on Normal); the Construction Yard must stand.
--  2. Assault: at 15:00 an army of about 30000 credits (8 Apocalypse tanks, 8 Rhinos, 6 V3 Launchers, 6 Desolators)
--     and the base defence's tanks but six moves up to Vladimir's northern base with three Engineers; three minutes
--     later about 10000 credits of reinforcements follow (4 Apocalypse tanks, 4 Rhinos), and the tanks of the economy keep joining. From the rally
--     point by the northern base the V3s first shell its Construction Yard (which rebuilds the base) and factories
--     (spotted for them), as a player would (moving on from a target not destroyed within 90 s); the army then
--     regroups there (until the reinforcements are in, at most 150 s) and pushes to the White House together,
--     holding there while an Engineer goes in (the others wait at the rally point).
--     The White House must be taken (mission won) within 15 minutes, i.e. by 30:00 (the original's Hard par time).

Base = { { "napowr", 4, -4 }, { "napowr", 7, -4 }, { "napowr", 10, -4 }, { "napowr", 13, -4 }, { "nahand", -4, -4 },
	{ "narefn", -6, 3 }, { "naweap", 5, 2 }, { "naradr", 10, 1 }, { "tesla", -2, -8 }, { "tesla", 8, -8 }, { "tesla", -8, -2 },
	{ "nalasr", 2, -9 }, { "nalasr", -7, 6 }, { "naflak", 0, 6 } }
Assault = { "apoc", "apoc", "apoc", "apoc", "apoc", "apoc", "apoc", "apoc", "htnk", "htnk", "htnk", "htnk", "htnk", "htnk",
	"htnk", "htnk", "v3", "v3", "v3", "v3", "v3", "v3", "deso", "deso", "deso", "deso", "deso", "deso" }
SecondWave = { "apoc", "apoc", "apoc", "apoc", "htnk", "htnk", "htnk", "htnk" }
AssaultAt = 900
-- Tanks of the base defence that stay home when the assault sets out.
HomeGuard = 6
-- From the player's base up through Vladimir's northern base to the White House.
Route = { 33, 31, 28, 15, 21 }
-- Where the army regroups after the siege of the northern base, before the push to the White House.
RallyPoint = 28

Defenders = { }
Reinforced = 0

RVTest.Setup = function()
	Trigger.OnPlayerLost(USSR, function() RVTest.Fail("player lost everything at " .. Elapsed() .. " s") end)
	Trigger.OnPlayerWon(USSR, function()
		RVTest.Pass(string.format("White House taken %d s into the assault; assault force left %d/%d, defenders left %d/%d, AI teams %d",
			Elapsed() - AssaultAt, #RA2.Alive(AssaultForce or { }), #(AssaultForce or { }), #RA2.Alive(Defenders), #Defenders, TeamsBuilt))
	end)

	local mcv = USSR.GetActorsByType("smcv")[1]
	Home = mcv.Location
	mcv.Destroy()
	ConYard = Actor.Create("nacnst", true, { Owner = USSR, Location = Home })
	BaseSlots = { }
	Utils.Do(Base, function(b)
		local cell = Home + CVec.New(b[2], b[3])
		BaseSlots[#BaseSlots + 1] = { type = b[1], cell = cell, actor = Actor.Create(b[1], true, { Owner = USSR, Location = cell }) }
	end)
	Utils.Do(USSR.GetActors(), function(a)
		if a.HasProperty("Move") and a.HasProperty("Health") then Defenders[#Defenders + 1] = a end
	end)
	Trigger.OnKilled(ConYard, function(self, killer)
		if not AssaultStarted then
			RVTest.Fail("Construction Yard lost at " .. Elapsed() .. " s to " .. (killer and (killer.Type .. "@" .. killer.Owner.InternalName) or "?")
				.. "; defenders lost " .. LossSummary() .. "; buildings lost " .. BuildingLosses() .. "; rebuilt " .. BaseRebuilt .. ", AI teams " .. BuiltSummary())
		end
	end)
	Utils.Do(BaseSlots, function(s) WatchBuilding(s.actor) end)
	BaseRebuilt = 0
	Utils.Do(Defenders, WatchDefender)
	MaintainBase()

	Defend()
	Log()
	local economy
	economy = function()
		if RVTest.Done then return end
		Reinforced = Reinforced + 1
		local types = Reinforced % 2 == 0 and { "htnk", "e2", "apoc" } or { "htnk", "e2" }
		Utils.Do(types, function(t)
			local u = Actor.Create(t, true, { Owner = USSR, Location = Home + CVec.New(6, 6) })
			if AssaultStarted and t ~= "e2" then
				-- During the assault the new tanks follow the army.
				AssaultForce[#AssaultForce + 1] = u
				Trigger.AfterDelay(1, function() SendAssault({ u }) end)
			else
				Defenders[#Defenders + 1] = u
				WatchDefender(u)
			end
		end)
		Trigger.AfterDelay(DateTime.Seconds(60), economy)
	end
	Trigger.AfterDelay(DateTime.Seconds(60), economy)

	RVTest.After(AssaultAt, StartAssault)
end

-- Who kills the base's units and buildings, for tuning.
DefenderLosses, BuildingKills = { }, { }
KillerName = function(killer)
	return killer and (killer.Type .. "@" .. killer.Owner.InternalName) or "?"
end
WatchDefender = function(u)
	Trigger.OnKilled(u, function(self, killer)
		if AssaultStarted then return end
		local k = self.Type .. "<" .. KillerName(killer)
		DefenderLosses[k] = (DefenderLosses[k] or 0) + 1
	end)
end
WatchBuilding = function(b)
	Trigger.OnKilled(b, function(self, killer)
		local k = self.Type .. "<" .. KillerName(killer)
		BuildingKills[k] = (BuildingKills[k] or 0) + 1
	end)
end
Summary = function(t)
	local parts = { }
	for k, n in pairs(t) do parts[#parts + 1] = k .. "=" .. n end
	table.sort(parts)
	return table.concat(parts, " ")
end
LossSummary = function() return Summary(DefenderLosses) end
BuildingLosses = function() return Summary(BuildingKills) end
BuiltSummary = function() return Summary(BuiltByName or { }) end

-- The player's upkeep of the base: repair what is damaged and rebuild one lost power plant or defence at a time
-- (power plants first), paid from the credits, after RA2's build time for it (cost / 1000 x 42 s).
RebuildOrder = { napowr = 1, tesla = 2, nalasr = 3, naflak = 4 }
MaintainBase = function()
	if RVTest.Done or ConYard.IsDead or AssaultStarted then return end
	Trigger.AfterDelay(DateTime.Seconds(2), MaintainBase)
	Utils.Do(USSR.GetActors(), function(a)
		if not a.IsDead and a.HasProperty("StartBuildingRepairs") and a.Health < a.MaxHealth then a.StartBuildingRepairs() end
	end)
	if Rebuilding then return end
	local slot
	Utils.Do(BaseSlots, function(s)
		if RebuildOrder[s.type] and (not s.actor or s.actor.IsDead) and (not slot or RebuildOrder[s.type] < RebuildOrder[slot.type]) then slot = s end
	end)
	if not slot then return end
	local cost = Actor.Cost(slot.type)
	if USSR.Cash < cost then return end
	USSR.Cash = USSR.Cash - cost
	Rebuilding = true
	Trigger.AfterDelay(DateTime.Seconds(math.floor(cost * 42 / 1000)), function()
		Rebuilding = false
		if RVTest.Done or ConYard.IsDead then return end
		slot.actor = Actor.Create(slot.type, true, { Owner = USSR, Location = slot.cell })
		WatchBuilding(slot.actor)
		BaseRebuilt = BaseRebuilt + 1
	end)
end

-- Idle defenders attack the closest enemy within 18 cells of the base; with nothing around they return to it.
Defend = function()
	if RVTest.Done then return end
	local enemies = RA2.ActorsNear(Home, 18, function(a)
		return (a.Owner == Vlad1 or a.Owner == Vlad2) and a.HasProperty("Health") and a.HasProperty("Move") and a.IsInWorld
	end)
	-- V3 Launchers shelling the base from beyond that (their rockets reach 18 cells from the launcher and took
	-- out the power plants one after another): up to four idle tanks drive out to them.
	local v3s = RA2.ActorsNear(Home, 32, function(a)
		return (a.Owner == Vlad1 or a.Owner == Vlad2) and a.Type == "v3" and a.IsInWorld
			and math.abs(a.Location.X - Home.X) + math.abs(a.Location.Y - Home.Y) > 18
	end)
	local hunters = 0
	V3Hunters = V3Hunters or { }
	Utils.Do(RA2.Alive(Defenders), function(d)
		if V3Hunters[tostring(d)] and not d.IsIdle then hunters = hunters + 1 end
	end)
	Utils.Do(RA2.Alive(Defenders), function(d)
		if #v3s == 0 or hunters >= 4 or not d.IsInWorld or not d.IsIdle or (d.Type ~= "htnk" and d.Type ~= "apoc") then return end
		local v = v3s[(hunters % #v3s) + 1]
		hunters = hunters + 1
		V3Hunters[tostring(d)] = true
		d.AttackMove(v.Location, 2)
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
		elseif math.abs(d.Location.X - Home.X) + math.abs(d.Location.Y - Home.Y) > 14 then
			d.Move(Home + CVec.New(3, 5), 4)
		end
	end)
	Trigger.AfterDelay(DateTime.Seconds(2), Defend)
end

SendAssault = function(units)
	local toWH = function(c) return math.abs(c.X - WhiteHouse.Location.X) + math.abs(c.Y - WhiteHouse.Location.Y) end
	local rally = RA2.WP(RallyPoint)
	Utils.Do(units, function(u)
		if u.IsDead then return end
		-- (Re-sent units skip the route points they have already passed; until the push they stop at the
		-- rally point by Vladimir's northern base.)
		local d = toWH(u.Location)
		Utils.Do(Route, function(n)
			local w = toWH(RA2.WP(n))
			if w < d - 2 and (Phase == "push" or w >= toWH(rally)) then u.AttackMove(RA2.WP(n), 3) end
		end)
		if Phase ~= "push" then
			u.AttackMove(rally, 4)
			return
		end
		-- Then hold next to the White House for the Engineer (a player keeps the army there, not hunting).
		u.AttackMove(WhiteHouse.Location + CVec.New(2, 6), 4)
	end)
end

-- Like a player would: once the army reaches Vladimir's northern base, its heavy guns take out the Construction
-- Yard (which rebuilds the base) and the factories, then everyone carries on to the White House.
SiegeTargets = { "Structure1029694", "Structure1029832", "Structure1029831" }
SiegeSkipped = { }
SiegeConYard = function()
	if RVTest.Done then return end
	local target
	for _, name in ipairs(SiegeTargets) do
		local b = Map.NamedActor(name)
		if b and not b.IsDead and b.Owner == Vlad2 and not SiegeSkipped[name] then
			target = b
			break
		end
	end
	-- (Lua hands out a new wrapper per call for the same actor: compare by name.)
	local key = target and tostring(target) or nil
	if key ~= SiegeKey then
		if SiegeKey then
			RVTest.Log("Vladimir's " .. SiegeType .. " destroyed at " .. Elapsed() .. " s")
			SiegeOrdered = { }
			-- Carry on along the route; the guns turn on the next target once it's within reach.
			if not target then StartRegroup() end
			SendAssault(RA2.Alive(AssaultForce))
		end
		SiegeKey, SiegeType = key, target and target.Type
		SiegeSince = nil
		SiegeSpotted = nil
	end
	if not target then
		StartRegroup()
		return
	end
	-- A target the army can't get at within 90 s of arriving (out of sight behind the base, no path): a player
	-- moves on.
	if SiegeSince and DateTime.GameTime - SiegeSince > DateTime.Seconds(90) then
		for _, name in ipairs(SiegeTargets) do
			local b = Map.NamedActor(name)
			if b and tostring(b) == key then SiegeSkipped[name] = true end
		end
		RVTest.Log("gave up on Vladimir's " .. SiegeType .. " at " .. Elapsed() .. " s")
		SiegeKey = nil
		SiegeOrdered = { }
		SiegeSpotted = nil
		SendAssault(RA2.Alive(AssaultForce))
		Trigger.AfterDelay(DateTime.Seconds(5), SiegeConYard)
		return
	end
	-- (Near the target, or arrived at the rally point by the base: the guns go for it from there.)
	local rally = RA2.WP(RallyPoint)
	local near = Utils.Any(RA2.Alive(AssaultForce), function(u)
		return math.abs(u.Location.X - target.Location.X) + math.abs(u.Location.Y - target.Location.Y) <= 14
			or math.abs(u.Location.X - rally.X) + math.abs(u.Location.Y - rally.Y) <= 6
	end)
	if near then
		SiegeSince = SiegeSince or DateTime.GameTime
		SiegeOrdered = SiegeOrdered or { }
		-- A player gets the target in sight (a scout, the radar) and shells it with the V3s from the rally
		-- point; the tanks stay with the army.
		if not SiegeSpotted then
			SiegeSpotted = true
			local cam = Actor.Create("camera.6c0", true, { Owner = USSR, Location = target.Location })
			Trigger.AfterDelay(DateTime.Seconds(90), function() if not cam.IsDead then cam.Destroy() end end)
		end
		Utils.Do(RA2.Alive(AssaultForce), function(u)
			local key = tostring(u)
			if u.Type == "v3" and (not SiegeOrdered[key] or u.IsIdle) and u.CanTarget(target) then
				SiegeOrdered[key] = true
				u.Stop()
				u.Attack(target)
			end
		end)
	end

	Trigger.AfterDelay(DateTime.Seconds(5), SiegeConYard)
end

-- After the siege the army regroups at the rally point (the second wave and the economy's tanks catch up), then
-- pushes to the White House together: when most of it is there (or after 150 s).
StartRegroup = function()
	if Phase ~= "siege" then return end
	Phase = "regroup"
	local since = DateTime.GameTime
	RVTest.Log("siege over at " .. Elapsed() .. " s: regrouping at waypoint " .. RallyPoint)
	local watch
	watch = function()
		if RVTest.Done or Phase ~= "regroup" then return end
		local army = RA2.Alive(AssaultForce)
		local rally = RA2.WP(RallyPoint)
		local there = #Utils.Where(army, function(u) return math.abs(u.Location.X - rally.X) + math.abs(u.Location.Y - rally.Y) <= 10 end)
		local waited = DateTime.GameTime - since
		if (SecondWaveSent and waited >= DateTime.Seconds(30) and there >= 0.7 * #army) or waited >= DateTime.Seconds(150) then
			Phase = "push"
			RVTest.Log(string.format("push to the White House at %d s with %d units (%d at the rally point)", Elapsed(), #army, there))
			SendAssault(army)
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(5), watch)
	end
	watch()
end

StartAssault = function()
	Phase = "siege"
	AssaultStarted = true
	RVTest.Log("assault starts: defenders " .. #RA2.Alive(Defenders) .. "/" .. #Defenders .. ", AI teams built " .. TeamsBuilt)
	AssaultForce = { }
	for i, t in ipairs(Assault) do
		AssaultForce[#AssaultForce + 1] = Actor.Create(t, true, { Owner = USSR, Location = Home + CVec.New(i % 6 - 2, 8 + math.floor(i / 6)) })
	end
	-- The tanks that held the base go too, but for HomeGuard of them (the healthiest leave): a player doesn't
	-- leave a tank army idle at home while the assault is on.
	local tanks = Utils.Where(RA2.Alive(Defenders), function(d) return d.IsInWorld and (d.Type == "htnk" or d.Type == "apoc") end)
	table.sort(tanks, function(a, b) return a.Health * b.MaxHealth > b.Health * a.MaxHealth end)
	local joining = { }
	for i = 1, #tanks - HomeGuard do
		joining[tostring(tanks[i])] = true
		tanks[i].Stop()
		AssaultForce[#AssaultForce + 1] = tanks[i]
	end
	Defenders = Utils.Where(Defenders, function(d) return not joining[tostring(d)] end)
	RVTest.Log("base tanks joining the assault: " .. math.max(0, #tanks - HomeGuard) .. " of " .. #tanks)
	-- Three Engineers go with the army (a lone replacement walking up from the base past Vladimir's troops never
	-- made it).
	Engineers = { }
	for i = -1, 1 do Engineers[#Engineers + 1] = Actor.Create("engineer", true, { Owner = USSR, Location = Home + CVec.New(i, 12) }) end
	Engineer = Engineers[1]
	local send = SendAssault
	Trigger.AfterDelay(1, function()
		send(AssaultForce)
		Utils.Do(Engineers, function(e) e.Move(RA2.WP(33), 2) end)
		SiegeConYard()
	end)
	RVTest.After(180, function()
		local wave = { }
		for i, t in ipairs(SecondWave) do
			local u = Actor.Create(t, true, { Owner = USSR, Location = Home + CVec.New(i % 4 - 2, 8 + math.floor(i / 4)) })
			wave[#wave + 1] = u
			AssaultForce[#AssaultForce + 1] = u
		end
		SecondWaveSent = true
		Trigger.AfterDelay(1, function() send(wave) end)
	end)

	-- The Engineers stay out of the fighting: they wait behind the army at waypoint 31 (on the road the army has
	-- cleared, short of the siege at the rally point), move up to the rally point once the army pushes on, and
	-- one at a time goes in to capture the White House once the army is there. (Following the army into the
	-- siege got all three shot; if all are lost, a new one comes from the base.)
	local follow
	follow = function()
		if RVTest.Done then return end
		local alive = RA2.Alive(Engineers)
		if #alive == 0 then
			Engineers = { Actor.Create("engineer", true, { Owner = USSR, Location = Home + CVec.New(0, 12) }) }
			EngineersUsed = (EngineersUsed or 3) + 1
			alive = Engineers
		end
		Engineer = alive[1]
		local army = RA2.Alive(AssaultForce)
		local near = Utils.Any(army, function(u) return math.abs(u.Location.X - WhiteHouse.Location.X) + math.abs(u.Location.Y - WhiteHouse.Location.Y) <= 10 end)
		local rally = RA2.WP(RallyPoint)
		Utils.Do(alive, function(e)
			if near and tostring(e) == tostring(Engineer) then
				if e.IsIdle or CaptureBy ~= tostring(e) then
					CaptureBy = tostring(e)
					e.Stop()
					e.Capture(WhiteHouse)
				end
			elseif not e.IsIdle then
				return
			else
				local wait = (Phase == "push" or near) and rally or RA2.WP(31)
				if math.abs(e.Location.X - wait.X) + math.abs(e.Location.Y - wait.Y) > 4 then
					-- (Along the road: home -> 33 -> 31 -> rally.)
					if e.Location.Y > RA2.WP(33).Y + 4 then e.Move(RA2.WP(33), 3) end
					e.Move(wait, 3)
				end
			end
		end)
		Trigger.AfterDelay(DateTime.Seconds(3), follow)
	end
	follow()
	RVTest.After(900, function()
		RVTest.Fail("White House not taken 15 minutes into the assault (army left " .. #RA2.Alive(AssaultForce) .. ")")
	end)
end

Log = function()
	if RVTest.Done then return end
	RVTest.Log(string.format("credits Vlad1 %d Vlad2 %d, spent Vlad1 %d Vlad2 %d", Vlad1.Cash + Vlad1.Resources, Vlad2.Cash + Vlad2.Resources,
		(Spent or { })["Vlad1"] or 0, (Spent or { })["Vlad2"] or 0))
	local army = RA2.Alive(AssaultForce or { })
	if #army > 0 then
		local x, y = 0, 0
		Utils.Do(army, function(u) x = x + u.Location.X y = y + u.Location.Y end)
		RVTest.Log(string.format("assault centre %d,%d (White House %d,%d), engineer %s", math.floor(x / #army), math.floor(y / #army),
			WhiteHouse.Location.X, WhiteHouse.Location.Y, Engineer and not Engineer.IsDead and tostring(Engineer.Location) or "dead"))
	end
	if not AssaultStarted then
		RVTest.Log(string.format("power %s (%d/%d), cash %d, rebuilt %d; defenders lost %s; buildings lost %s; teams %s", USSR.PowerState,
			USSR.PowerDrained, USSR.PowerProvided, USSR.Cash, BaseRebuilt or 0, LossSummary(), BuildingLosses(), BuiltSummary()))
	end
	RVTest.Log(string.format("t=%d defenders %d/%d, assault %d/%d, conyard %s, enemies Vlad1 %d Vlad2 %d, AI teams %d", Elapsed(),
		#RA2.Alive(Defenders), #Defenders, #RA2.Alive(AssaultForce or { }), #(AssaultForce or { }), tostring(not ConYard.IsDead),
		#Utils.Where(Vlad1.GetActors(), function(a) return a.HasProperty("Move") and not a.IsDead end),
		#Utils.Where(Vlad2.GetActors(), function(a) return a.HasProperty("Move") and not a.IsDead end), TeamsBuilt))
	Trigger.AfterDelay(DateTime.Seconds(30), Log)
end
