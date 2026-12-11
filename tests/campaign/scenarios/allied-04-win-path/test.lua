-- Plays the Allied 04 trigger chain to victory: the fleet and landing craft, the MCV ashore, the Construction
-- Yard completing Objective 1, Objective 2 with its countdown, the transports, the Soviets selling their
-- lakeside base, garrisons, patrols, the AI, the police set piece, a tank attack on a garrison, the bridge the
-- Soviets repair, the Rocketeer and Destroyer reinforcements, the Sears Tower, the crate, then the Amplifier
-- falls to Grizzlies driving over the bridge and the mission is won. Player units are invulnerable here (rules.yaml) so the test checks logic.

Schedule.Objective1 = 10
Schedule.Objective2Delay = 8
Schedule.Transports = 12
Schedule.SellConYard = 30
Schedule.AIStart = 15
Schedule.Patrols = 40
Schedule.WinDelay = 25

RVTest.Setup = function()
	RVTest.Expect(Amplifier ~= nil and Amplifier.Type == "napsya", "Psychic Amplifier found")
	RVTest.Expect(#StartingDestroyers == 6, "six starting Destroyers (got " .. #StartingDestroyers .. ")")
	RVTest.Expect(RA2Data.Strings["mission:all04a"] ~= nil, "objective text exported from ra2.csf")
	RVTest.Expect(RA2Data.Speech["unit_eva_destroyer"] ~= nil, "EVA lines exported from eva.ini")
	RVTest.Expect(BridgeSectionsAtStart and BridgeSectionsAtStart >= 6, "bridge sections at the Amplifier bridge (got " .. tostring(BridgeSectionsAtStart) .. ")")
	RVTest.Expect(#RA2.Tagged("TriggeredByGroundAlt") == 3, "the three Shock Troopers of the park set piece")
	if RVTest.Done then return end

	Trigger.OnPlayerLost(Allies, function() RVTest.Fail("player lost") end)
	Trigger.OnPlayerWon(Allies, function()
		RVTest.Expect(AmplifierDown, "won by destroying the Amplifier")
		RVTest.Expect(Silo ~= nil, "the comrade house built its silo")
		RVTest.Pass("mission won")
	end)

	RVTest.WaitFor("landing craft with the MCV", 20, function() return MCV ~= nil and #LandingCraft == 4 end, function()
		RVTest.Expect(MCVTransport.PassengerCount == 1, "MCV aboard its landing craft")
		RVTest.Expect(LandingCraft[2].PassengerCount == 6, "a Grizzly and five GIs aboard (got " .. LandingCraft[2].PassengerCount .. ")")
		RVTest.WaitFor("destroyers on station", 60, function()
			return #RA2.ActorsNear(RA2.WP(17), 4, function(a) return a.Type == "dest" and a.Owner == Allies end) >= 3
		end, function() end)
		-- Bring the MCV ashore by the lakeside base and unload it.
		MCVTransport.Move(RA2.WP(50), 1)
		MCVTransport.UnloadPassengers()
		RVTest.WaitFor("MCV ashore [Hint-MCV]", 120, function() return MCVUnloaded end, BuildBase)
	end)

	RVTest.After(35, function()
		RVTest.Log("garrison squads: " .. tostring(GarrisonSquads))
		local garrisoned = Utils.Where(Russians.GetActors(), function(a) return string.sub(a.Type, 1, 2) == "ca" end)
		RVTest.Log("Soviet-garrisoned buildings: " .. #garrisoned)
		RVTest.Expect(GarrisonSquads >= 4, "garrison squads sent")
		RVTest.Expect(#garrisoned >= 2, "Conscripts garrisoned buildings (got " .. #garrisoned .. ")")
	end)
end

BuildBase = function()
	RVTest.Expect(Objective1 ~= nil, "Objective 1 given")
	Actor.Create("gacnst", true, { Owner = Allies, Location = RA2.WP(39) })
	RVTest.WaitFor("Construction Yard completes Objective 1", 10, function() return ConYardBuilt end, function()
		RVTest.WaitFor("Objective 2 and its countdown", 20, function() return TimerRunning end, function() end)
		RVTest.WaitFor("transports with tanks and GIs", 30, function() return TransportReinforcements ~= nil end, function()
			RVTest.Expect(#TransportReinforcements == 4, "four landing craft")
			RVTest.Expect((EnemySubsSent or 0) >= 1, "a sub hunts them")
		end)
		RVTest.WaitFor("Soviets sell the lakeside Construction Yard", 60, function() return LakesideYardSold end, function()
			RVTest.WaitFor("and its refinery", 10, function() return LakesideRefinerySold end, function() end)
		end)
		RVTest.WaitFor("Soviet AI started", 60, function() return AIStarted end, function()
			-- The AI's conditions want a player refinery/barracks.
			Actor.Create("garefn", true, { Owner = Allies, Location = RA2.WP(61) })
			Actor.Create("gapile", true, { Owner = Allies, Location = RA2.WP(38) })
			RVTest.WaitFor("an AI team attacks", 240, function() return (AITeamsSent or 0) >= 1 end, function()
				RVTest.Log("first AI team: " .. tostring(LastAITeam))
				AIChecked = true
			end)
		end)
		RVTest.WaitFor("patrols", 60, function() return Patrols ~= nil end, function()
			RVTest.Expect(#Patrols == 2 and #Patrols[1] == 6, "two patrols of six")
		end)
		RVTest.After(2, SetPieces)
	end)
end

SetPieces = function()
	-- [TriggeredByGround]: a GI west of the line.
	Actor.Create("e1", true, { Owner = Allies, Location = CPos.New(70, 30) })
	RVTest.WaitFor("police cars", 10, function() return CopsSent ~= nil and #CopsSent >= 1 end, function()
		RVTest.WaitFor("Shock Troopers come out for the cops", 90, function() return CopKillersSent end, function() end)
	end)

	-- [TankAttackGar4]: the player takes the Chicago brick building.
	local brick = RA2.Tagged("TankAttackGar4")[1]
	brick.Owner = Allies
	RVTest.WaitFor("Rhino sent at the garrison", 5, function() return TankAttacksSent >= 1 end, function() end)

	-- [MonkeyForce5] (Normal/Hard)
	if Difficulty ~= "easy" then
		RA2.Tagged("MonkeyForce5")[1].Owner = Allies
		RVTest.WaitFor("monkeys", 5, function() return Monkeys ~= nil and #Monkeys == 5 end, function() end)
	end

	-- [SearsCaptured], [Crate - WaterTreatment]
	RA2.Tagged("SearsCaptured")[1].Owner = Allies
	RVTest.WaitFor("Sears Tower reveals the map", 5, function() return MapRevealed end, function() end)
	RA2.Tagged("Crate - WaterTreatment")[1].Kill()
	RVTest.After(2, function()
		RVTest.Expect(#RA2.ActorsNear(RA2.WP(71), 1, function(a) return a.Type == "crate" end) == 1, "crate at wp71")
	end)

	-- [BringInRocketeers]: a Flak Cannon destroyed.
	RA2.Tagged("BringInRocketeers")[1].Kill()
	RVTest.WaitFor("ten Rocketeers", 5, function() return RocketeerReinforcements ~= nil end, function()
		RVTest.Expect(#RocketeerReinforcements == 10, "ten Rocketeers (got " .. #RocketeerReinforcements .. ")")
		RVTest.Expect(BridgeGuards ~= nil and #BridgeGuards == 5, "five Shock Troopers rush the bridge")
	end)

	-- [BringInDestroyers2]: the main Construction Yard destroyed.
	RA2.Tagged("BringInDestroyers2")[1].Kill()
	RVTest.WaitFor("four Destroyers", 5, function() return DestroyerReinforcements ~= nil end, function()
		RVTest.Expect(#DestroyerReinforcements == 4, "four Destroyers")
	end)

	RVTest.After(3, TestBridge)
end

TestBridge = function()
	local section = RA2.ActorsNear(BridgeCell, 0, RA2.IsBridgeSection)[1]
	RVTest.Expect(section ~= nil, "bridge section at the CheckBridge cell")
	if RVTest.Done then return end
	section.Kill()
	local track
	track = function()
		if RVTest.Done or (BridgeRepairs or 0) >= 1 then return end
		local e = BridgeEngineer
		RVTest.Log("bridge engineers sent " .. tostring(BridgeEngineersSent) .. ", current at " ..
			((e and not e.IsDead) and (e.Location.X .. "," .. e.Location.Y .. (e.IsIdle and " idle" or " moving")) or "-") ..
			", hut at " .. BridgeHut.Location.X .. "," .. BridgeHut.Location.Y)
		Trigger.AfterDelay(DateTime.Seconds(15), track)
	end
	track()
	RVTest.WaitFor("Soviet Engineer sent to the hut", 30, function() return (BridgeEngineersSent or 0) >= 1 end, function()
		RVTest.WaitFor("bridge repaired by the Soviets", 240, function() return (BridgeRepairs or 0) >= 1 end, function()
			RVTest.After(1, function()
				local intact = #RA2.ActorsNear(BridgeCell, 5, function(a) return RA2.IsBridgeSection(a) and a.Location.X == BridgeCell.X end)
				RVTest.Expect(intact == BridgeSectionsAtStart, "all sections back (" .. intact .. "/" .. BridgeSectionsAtStart .. ")")
				Finale()
			end)
		end)
	end)
end

Finale = function()
	RVTest.WaitFor("AI checked", 300, function() return AIChecked end, function()
		-- Objective 2 by real units: Grizzlies landed south of the bridge drive over it and shell the Amplifier,
		-- with the Rocketeers from [BringInRocketeers].
		local startHP = Amplifier.Health
		local tanks = Reinforcements.Reinforce(Allies, { "mtnk", "mtnk", "mtnk", "mtnk", "mtnk", "mtnk" }, { RA2.WP(80) }, 5)
		local attackers = Utils.Concat(tanks, RA2.Alive(RocketeerReinforcements or { }))
		local order
		order = function()
			if Amplifier.IsDead or RVTest.Done then return end
			Utils.Do(attackers, function(a) if not a.IsDead and a.IsIdle then a.Attack(Amplifier, true, true) end end)
			Trigger.AfterDelay(DateTime.Seconds(3), order)
		end
		order()
		RVTest.WaitFor("player units damage the Amplifier", 120, function() return Amplifier.IsDead or Amplifier.Health < startHP end, function()
			RVTest.WaitFor("player units destroy the Amplifier", 300, function() return Amplifier.IsDead end, function()
				RVTest.WaitFor("countdown stopped", 2, function() return not TimerRunning end, function() end)
				RVTest.After(Schedule.WinDelay + 15, function() RVTest.Fail("no victory after the Amplifier fell") end)
			end)
		end)
	end)
end
