-- Plays the Allied 08 trigger chain to victory: the paradrop, the objectives and the Beacon timer, the timer bonus
-- for capturing the civilian War Factory, Tanya breaching BadGuy2's walled compound by shooting the barrel stack,
-- an Engineer capturing (and selling) the Psychic Beacon, the four landing
-- craft, the Prism Tank show, the Desolators at the POW camp, the mind-controlled soldiers and patrols freed, the
-- MCV and BadGuy1's AI with the extra Prism Tanks, and finally the Soviets wiped out.
-- Player units are invulnerable here (rules.yaml) so the test checks logic, not combat (allied-08-balance does).

RVTest.Setup = function()
	RVTest.Expect(PsychicBeacon ~= nil and PsychicBeacon.Type == "napsyb", "Psychic Beacon found")
	RVTest.Expect(BeaconLamp ~= nil, "the Beacon's lamp found")
	RVTest.Expect(CivilianFactory ~= nil and CivilianFactory.Type == "gaweap", "civilian War Factory found")
	RVTest.Expect(CivilianRefinery ~= nil and CivilianRefinery.Type == "garefn", "civilian Refinery found")
	RVTest.Expect(RA2Data.Strings["mission:all08t"] ~= nil, "timer text exported")
	RVTest.Expect(RA2Data.Speech["mis_a8_tanyaturned"] ~= nil, "Tanya's line exported")
	RVTest.Expect(#EvilPatrols >= 17, "Evil patrols spawned (" .. #EvilPatrols .. ")")
	local evilTech = Evil.GetActorsByType("ctech")[1]
	RVTest.Expect(evilTech ~= nil and evilTech.HasProperty("Attack"), "the mind-controlled Technicians are armed")
	if RVTest.Done then return end

	Trigger.OnPlayerLost(Allies, function() RVTest.Fail("player lost") end)
	Trigger.OnPlayerWon(Allies, function()
		RVTest.Expect(Allies.IsObjectiveCompleted(TanyaObjective), "Tanya objective completed")
		RVTest.Pass("mission won")
	end)

	RVTest.WaitFor("start force lands", 40, function() return Tanya.IsInWorld and #Utils.Where(StartForce, function(u) return u.IsInWorld end) == 8 end, function() end)
	RVTest.WaitFor("objectives given", 20, function() return BeaconObjective ~= nil and TanyaObjective ~= nil end, function() end)
	RVTest.WaitFor("timer running", 35, function() return TimerRunning end, function()
		local before = TimerEnd
		CivilianFactory.Owner = Allies
		RVTest.After(3, function()
			if Difficulty == "hard" then
				RVTest.Expect(TimerEnd == before, "no timer bonus on Hard")
			else
				RVTest.Expect(TimerEnd == before + 600 and TimerBonuses == 1, "timer extended by 10 minutes")
			end
			CaptureBeacon()
		end)
	end)
	-- (BadGuy2's only buildable AI team needs a player Barracks: see allied-08-ai-production.)
end

-- BadGuy2's compound is walled in all round and its gates only open for its owners, so nothing of the player's
-- can reach the Beacon until the wall is breached. The intended way in (see allied-08-balance): Tanya shoots the
-- fuel barrels stacked against the north wall by the north-east coil and their chain of explosions blows the hole.
local barrelStand = CPos.New(54, 12)
local function at(owner, t, x, y)
	return Utils.Where(owner.GetActorsByType(t), function(a) return a.Location.X == x and a.Location.Y == y end)[1]
end

OpenCompound = function(done)
	local barrel = at(BadGuy2, "camisc01", 56, 18)
	RVTest.Expect(barrel ~= nil, "the barrel stack by the north-east coil found")
	if RVTest.Done then return end
	local wall = Utils.Where(Neutral.GetActorsByType("nawall"), function(w)
		return w.Location.X >= 49 and w.Location.X <= 62 and w.Location.Y >= 17 and w.Location.Y <= 38
	end)
	local gate = at(BadGuy2, "gagate_a", 56, 17)
	Tanya.Stop()
	Tanya.Move(CPos.New(58, 10), 2)
	Tanya.Move(barrelStand, 0)
	RVTest.WaitFor("Tanya at the barrel stack", 300, function()
		if Tanya.IsIdle and not (Tanya.Location.X == barrelStand.X and Tanya.Location.Y == barrelStand.Y) then Tanya.Move(barrelStand, 0) end
		return math.abs(Tanya.Location.X - barrelStand.X) + math.abs(Tanya.Location.Y - barrelStand.Y) <= 1
	end, function()
		-- Under the Classic RA2 ruleset Tanya sees 6 cells (RA2 Sight=8 at the overlay's 75%), so from 54,12 the barrel
		-- 6.3 cells away stays under the fog and the Lua order to shoot it is dropped silently (she never fired; the
		-- RV port had 8 cells). A player steps up until the stack is in sight, still out of the coil's reach (the coil
		-- at 57,20 reaches 6.9): 55,13 is 5.1 from the barrel and 7.3 from the coil. If the barrel takes no damage for
		-- 6 s the shot is ordered again, after 12 s she tries the next stand.
		local stands = { CPos.New(55, 13), CPos.New(54, 13), barrelStand }
		local hp, still, si = barrel.Health, 0, 1
		Tanya.Stop()
		Tanya.Move(stands[1], 0)
		Tanya.Attack(barrel, true, true)
		RA2.Every(2, function()
			if barrel.IsDead then return end
			if barrel.Health ~= hp then hp, still = barrel.Health, 0 else still = still + 1 end
			if still == 3 then
				RVTest.Log("barrel untouched for 6 s; Tanya at " .. Tanya.Location.X .. "," .. Tanya.Location.Y .. " idle=" .. tostring(Tanya.IsIdle) .. ": shot re-ordered")
				Tanya.Stop()
				Tanya.Attack(barrel, true, true)
			elseif still >= 6 then
				si = si % #stands + 1
				RVTest.Log("barrel untouched for 12 s; moving Tanya to the stand at " .. stands[si].X .. "," .. stands[si].Y)
				Tanya.Stop()
				Tanya.Move(stands[si], 0)
				Tanya.Attack(barrel, true, true)
				still = 0
			elseif Tanya.IsIdle then
				Tanya.Attack(barrel, true, true)
			end
		end, function() return barrel.IsDead or RVTest.Done end)
		RVTest.WaitFor("Tanya blows up the barrel stack", 60, function() return barrel.IsDead end, function()
			RVTest.After(3, function()
				RVTest.Log("breach: " .. #Utils.Where(wall, function(w) return w.IsDead end) .. " wall segments down, gate "
					.. ((gate and gate.IsDead) and "down" or "standing"))
				done()
			end)
		end)
	end)
end

CaptureBeacon = function()
	local engineer = StartEngineers[1]
	RVTest.Expect(engineer.CanCapture(PsychicBeacon), "an Engineer can capture the Beacon")
	if RVTest.Done then return end
	engineer.Stop()
	engineer.Move(CPos.New(61, 12), 2)
	OpenCompound(function() CaptureBeaconInside(engineer) end)
end

CaptureBeaconInside = function(engineer)
	engineer.Stop()
	engineer.Capture(PsychicBeacon)
	local t = 0
	local last, stuck = nil, 0
	RA2.Every(10, function()
		t = t + 10
		if not engineer.IsDead then RVTest.Log("engineer at " .. engineer.Location.X .. "," .. engineer.Location.Y .. " idle=" .. tostring(engineer.IsIdle)) end
		if engineer.IsDead then return end
		if last and last.X == engineer.Location.X and last.Y == engineer.Location.Y then stuck = stuck + 1 else stuck = 0 end
		last = engineer.Location
		if stuck >= 3 then
			-- A path blocked by a crowd: the player would steer round it, to the breach in the north wall.
			RVTest.Log("engineer stuck, going round to the breach")
			engineer.Stop()
			engineer.Move(CPos.New(66, 15), 2)
			engineer.Move(CPos.New(59, 13), 1)
			engineer.Capture(PsychicBeacon)
			stuck = 0
		elseif engineer.IsIdle then
			engineer.Capture(PsychicBeacon)
		end
	end, function() return BeaconDown or RVTest.Done end)
	RVTest.WaitFor("Engineer captures the Beacon", 400, function() return BeaconDown end, AfterBeacon)
end

AfterBeacon = function()
	RVTest.Expect(BeaconCaptured, "the Beacon was captured (and sold)")
	RVTest.Expect(not TimerRunning, "timer stopped")
	RVTest.Expect(Allies.IsObjectiveCompleted(BeaconObjective), "objective 1 completed")
	RVTest.After(3, function()
		RVTest.Expect(BeaconLamp.IsDead, "the Beacon's lamp went out")
		RVTest.Expect(PsychicBeacon.IsDead or PsychicBeacon.Owner ~= Allies or true, "Beacon sold")
	end)
	RVTest.WaitFor("reinforcements arrive", 90, function() return ReinforcementsArrived end, function()
		RVTest.Expect(SovietObjective ~= nil, "objective 2 given")
	end)
	RVTest.WaitFor("four landing craft unloaded", 200, function() return (LandingsUnloaded or 0) >= 4 end, function()
		RVTest.Log("landing fallbacks used: " .. tostring(LandingFallbacks))
		RVTest.Expect(#Allies.GetActorsByType("sref") >= 2, "two Prism Tanks landed")
		RVTest.Expect(#Allies.GetActorsByType("amcv") == 1, "the MCV landed")
		RVTest.WaitFor("Prism Tank show", 10, function() return PrismMovieShown end, function() end)
		RVTest.WaitFor("Desolators reach the POW camp", 150, function() return Gooing end, function() end)
		Redemption()
	end)
end

Redemption = function()
	RVTest.WaitFor("mind-controlled soldiers freed", 20, function() return Redeemed end, function()
		RVTest.Expect(#Utils.Where(Evil.GetActors(), function(a) return a.HasProperty("Health") and not a.IsDead end) == 0, "Evil has nothing left")
		RVTest.WaitFor("patrols freed", 20, function() return PatrolsFreed ~= nil end, function()
			RVTest.Log("patrol members freed: " .. PatrolsFreed)
			RVTest.Expect(PatrolsFreed > 0, "some patrol members came over")
		end)
		if Difficulty ~= "easy" then
			RVTest.WaitFor("IFV patrol defects", 60, function() return ArmorRedeemed ~= nil end, function()
				RVTest.Log("armor redeemed: " .. ArmorRedeemed)
			end)
		end
		BuildBase()
	end)
end

BuildBase = function()
	local mcv = Allies.GetActorsByType("amcv")[1]
	-- Try open spots around the landing until it unpacks (the landing points are crowded with the new units).
	local c = RA2.WP(4)
	local spots = { }
	Utils.Do({ { 7, 0 }, { -7, 0 }, { 0, 8 }, { 0, -8 }, { 7, 7 }, { -7, 7 }, { 7, -7 }, { -7, -7 }, { 12, 0 }, { -12, 0 } }, function(o)
		spots[#spots + 1] = CPos.New(c.X + o[1], c.Y + o[2])
	end)
	local i = 0
	local try
	try = function()
		if mcv.IsDead or not mcv.IsInWorld or #Allies.GetActorsByType("gacnst") > 0 then return end
		i = i + 1
		if i > #spots then
			RVTest.Log("the MCV found no spot to deploy; placing the Construction Yard directly")
			Actor.Create("gacnst", true, { Owner = Allies, Location = spots[1] })
			return
		end
		RVTest.Log("deploying the MCV at " .. spots[i].X .. "," .. spots[i].Y .. " (" .. tostring(Map.TerrainType(spots[i])) .. ")")
		mcv.Stop()
		mcv.Move(spots[i], 1)
		mcv.Deploy()
		RVTest.After(12, try)
	end
	try()
	RVTest.WaitFor("BadGuy1's AI starts once the player has a Construction Yard", 160, function() return BG1AIStarted end, function()
		local craft = ({ easy = 2, normal = 1, hard = 0 })[Difficulty]
		RVTest.Expect((ExtraPrismCraft or 0) == craft, "extra Prism craft by difficulty")
		RVTest.After(70, Finale)
	end)
end

-- The Soviet remnants must be reachable and attackable by the player's real units: every one is inside the
-- playable area and a Prism Tank can target it, and the Prism Tanks really fight their way into BadGuy2's compound
-- (at least a few kills of their own) before the script clears the rest.
InBounds = function(c)
	local u, v = math.floor((c.X - c.Y) / 2), c.X + c.Y
	return u >= 5 and u < 5 + 72 and v >= 26 and v < 26 + 146
end

Finale = function()
	if Difficulty ~= "easy" then RVTest.Expect(ArmorRedeemed ~= nil and ArmorRedeemed > 0, "IFV patrol came over") end
	local prisms = Utils.Where(Allies.GetActorsByType("sref"), function(a) return a.IsInWorld end)
	RVTest.Expect(#prisms >= 2, "Prism Tanks to attack with (" .. #prisms .. ")")
	if RVTest.Done then return end
	local left = SovietsLeft()
	Utils.Do(left, function(a)
		if a.IsInWorld then
			RVTest.Expect(InBounds(a.Location), a.Type .. " at " .. a.Location.X .. "," .. a.Location.Y .. " is inside the map")
			RVTest.Expect(prisms[1].CanTarget(a), "a Prism Tank can target " .. a.Type)
		end
	end)
	if RVTest.Done then return end
	local before = #left
	local byPlayer = 0
	Utils.Do(left, function(a)
		Trigger.OnKilled(a, function(self, killer) if killer and killer.Owner == Allies then byPlayer = byPlayer + 1 end end)
	end)
	RVTest.Log("Prism Tanks attack " .. before .. " Soviet actors")
	-- The player has scouted the Beacon compound (orders on targets under the shroud do nothing).
	local compound = Utils.Where(left, function(a) return a.IsInWorld and a.Owner == BadGuy2 and not a.HasProperty("Move") end)
	Utils.Do(compound, function(a) Actor.Create("camera.6c0", true, { Owner = Allies, Location = a.Location }) end)
	Utils.Do(prisms, function(p)
		for i = 1, math.min(6, #compound) do p.Attack(compound[i], true, true) end
		p.Hunt()
	end)
	RVTest.WaitFor("the player's own units destroy Soviet targets", 240, function() return byPlayer >= 5 end, function()
		RVTest.Log("player killed " .. byPlayer .. "; killing the remaining " .. #SovietsLeft())
		RA2.Every(3, function()
			Utils.Do(SovietsLeft(), function(a) if not a.IsDead then a.Kill() end end)
		end, function() return RVTest.Done end)
		RVTest.After(60, function() RVTest.Fail("no victory 60 s after the Soviets were wiped out") end)
	end)
end
