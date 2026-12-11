-- Plays the Soviet 07 trigger chain to victory, fast-forwarding the mission clock (ClockSkip) from one timed
-- trigger to the next: the wave timer, the propaganda truck's drive, warning, first conversion and destruction,
-- every Allied wave of this difficulty (chrono, paradropped and flying teams), the hints, the outpost guards, the
-- crates, the supply trucks and the traitors, and finally the win once the last wave is wiped out.
-- The test plays the defender by removing each wave once it has arrived (the fights are measured in
-- soviet-07-balance); the lab is invulnerable here (rules.yaml).

Expected = {
	easy = { "Sniper", "Spies 250", "Sniper/GI", "GI/Tank/Rkt", "IFVs", "Spies 650", "GI/Tanks/Prism", "Rocketeers 850",
		"Tank/Harrier/Rkt", "Spies 1150", "Rocketeers 1300", "GI/IFV/Solar", "GI/Harriers", "2Snipers", "Eng/Rkt/GI-IFV",
		"Spies 2050", "GI-IFV/Solar/Tanks", "Spies 2450", "Massive Last Attempt" },
	normal = { "MoreSpies", "Engineers", "GIs-Solar--M/H Only" },
	hard = { "MoreSpies", "Engineers", "GIs-Solar--M/H Only", "GI/Prism-DiffOnly", "Harriers/Prism-HardOnly" }
}
Skipped = { easy = { "MoreSpies", "Engineers", "GIs-Solar--M/H Only", "GI/Prism-DiffOnly", "Harriers/Prism-HardOnly" },
	normal = { "GI/Prism-DiffOnly", "Harriers/Prism-HardOnly" }, hard = { } }
Stops = { 150, 250, 320, 400, 650, 670, 700, 850, 1150, 1300, 1600, 1670, 1800, 2000, 2050, 2100, 2160, 2450, 2550 }

SkipTo = function(t)
	ClockSkip = math.max(ClockSkip or 0, t - math.floor(DateTime.GameTime / DateTime.Seconds(1)))
end

Enemies = function()
	return Utils.Where(Utils.Concat(America.GetActors(), SpyHouse.GetActors()), function(a)
		return not a.IsDead and a.IsInWorld and a.HasProperty("Health") and a.HasProperty("Move") and string.sub(a.Type, 1, 7) ~= "pdplane"
	end)
end

Wipe = function()
	local n = 0
	Utils.Do(Enemies(), function(a)
		-- The Prism Tanks stay until the player has attacked one ([Hint-Prism], see PrismWatch).
		if a.Type == "sref" and not PrismHinted then return end
		a.Kill()
		n = n + 1
	end)
	return n
end

RVTest.Setup = function()
	RVTest.Expect(Lab ~= nil and Lab.Type == "natech" and Lab.Owner == USSR, "player's Battle Lab found")
	RVTest.Expect(Truck ~= nil and Truck.Type == "propa", "propaganda truck found")
	RVTest.Expect(Outpost ~= nil and Outpost.Type == "caoutp", "tech outpost found")
	RVTest.Expect(Lab.MaxHealth == 112500, "lab strength from the map (" .. Lab.MaxHealth .. ")")
	RVTest.Expect(RA2Data.Strings["mission:sov07a"] ~= nil and RA2Data.Strings["mission:sov07l"] ~= nil, "objective and timer text exported")
	RVTest.Expect(RA2Data.Speech["mis_s7_sofiachrono1"] ~= nil, "Sofia's lines exported")
	RVTest.Expect(RA2Data.Ambients["_amb_windcold"] ~= nil, "ambients exported")
	if RVTest.Done then return end

	Trigger.OnPlayerLost(USSR, function() RVTest.Fail("player lost: " .. tostring(LabLost)) end)
	Trigger.OnPlayerWon(USSR, function()
		if not VictoryEnabled then return RVTest.Fail("won before the last wave") end
		RVTest.Pass("mission won after " .. TeamsSent .. " teams, " .. (Converted or 0) .. " villagers converted, "
			.. #(Traitors or { }) .. " traitors")
	end)

	-- Engineers and spies landing late must not take the lab while the test isn't watching.
	local sweep
	sweep = function()
		Utils.Do(Enemies(), function(a) if a.Type == "engineer" or a.Type == "spy" then a.Kill() end end)
		Trigger.AfterDelay(DateTime.Seconds(2), sweep)
	end
	sweep()

	-- [Hint-Prism]: a player Rhino attacks the first Prism Tank that shows up.
	local prismWatch
	prismWatch = function()
		if RVTest.Done then return end
		local prism = Utils.Where(America.GetActorsByType("sref"), function(a) return not a.IsDead and a.IsInWorld end)[1]
		if prism and not PrismTank then
			PrismTank = Actor.Create("htnk", true, { Owner = USSR, Location = prism.Location + CVec.New(3, 0) })
			PrismTank.Attack(prism)
		end
		if not PrismHinted then Trigger.AfterDelay(DateTime.Seconds(1), prismWatch) end
	end
	prismWatch()

	-- [Hint-Apocalypse]: a War Factory.
	Actor.Create("naweap", true, { Owner = USSR, Location = Lab.Location + CVec.New(-6, 5) })

	RVTest.After(16, function()
		RVTest.Expect(TimerEnd == 150, "wave timer counts down to 2:30 (" .. tostring(TimerEnd) .. ")")
		SkipTo(49)
		RVTest.WaitFor("propaganda truck reaches the village", 240, function() return TruckArrived end, function()
			SkipTo(Elapsed() + 101)
			RVTest.WaitFor("truck warning", 10, function() return TruckWarned end, function()
				SkipTo(Elapsed() + 350)
				RVTest.WaitFor("villagers converted", 10, function() return (Conversions or 0) >= 1 end, function()
					RVTest.Expect(Converted == 9, "nine villagers turned (" .. tostring(Converted) .. ")")
					RVTest.After(5, function()
						RVTest.Expect(#Utils.Where(America.GetActors(), function(a) return string.find(a.Type, ".armed", 1, true) ~= nil end) >= 1,
							"armed converts fight for the Allies")
						Truck.Kill()
						Wipe()
						RVTest.WaitFor("truck destroyed", 5, function() return TruckDestroyed end, Side)
					end)
				end)
			end)
		end)
	end)
end

-- Outpost, crates; then the waves.
Side = function()
	Outpost.Owner = USSR
	Utils.Do({ "HouseCrate1", "HouseCrate2", "Crate-Tent1", "Crate-Tent2" }, function(t)
		Utils.Do(RA2.Tagged(t), function(b) b.Kill() end)
	end)
	RVTest.WaitFor("outpost guards", 10, function() return OutpostGuards ~= nil and #OutpostGuards == 4 end, function()
		RVTest.Expect(CratesDropped == 4, "four crates dropped (" .. tostring(CratesDropped) .. ")")
		RVTest.Expect(ApocalypseHinted, "Apocalypse hint after the War Factory")
		NextStop(1)
	end)
end

NextStop = function(i)
	local t = Stops[i]
	if not t then return Finish() end
	SkipTo(t)
	RVTest.After(2, function()
		RVTest.Log("t=" .. Elapsed() .. ": teams sent " .. TeamsSent)
		if t == 700 then
			-- [Hint-Spies(Audio)]: a dog trained after the IFVs.
			Actor.Create("dog", true, { Owner = USSR, Location = Lab.Location + CVec.New(3, 3) })
		end
		if t == 1800 then
			RVTest.WaitFor("supply trucks", 30, function() return SupplyTrucks ~= nil and #SupplyTrucks == 3 end, function()
				local truck = SupplyTrucks[1]
				truck.Stop()
				truck.Teleport(RA2.WP(77))
				RVTest.WaitFor("traitors from the camp", 20, function() return Traitors ~= nil end, function()
					RVTest.Expect(#Traitors == 15, "15 traitors (" .. #Traitors .. ")")
					RVTest.After(20, function()
						Wipe()
						NextStop(i + 1)
					end)
				end)
			end)
			return
		end
		-- Let paradrops land and chrono teams wake up, then clear the field.
		RVTest.After(35, function()
			Wipe()
			NextStop(i + 1)
		end)
	end)
end

Finish = function()
	Utils.Do(Expected.easy, function(n) RVTest.Expect(Fired[n], "trigger fired: " .. n) end)
	if Difficulty ~= "easy" then
		Utils.Do(Expected[Difficulty], function(n) RVTest.Expect(Fired[n], "trigger fired: " .. n) end)
	end
	Utils.Do(Skipped[Difficulty], function(n) RVTest.Expect(not Fired[n], "trigger skipped on " .. Difficulty .. ": " .. n) end)
	RVTest.Expect(SpyHintShown, "spy movie hint")
	RVTest.Expect(DogHinted, "dog hint")
	RVTest.Expect(PrismHinted, "Prism Tank hint after the player attacked one")
	RVTest.Log("crates: " .. table.concat(CrateTypes or { }, " "))
	RVTest.Expect(VictoryEnabled, "victory check enabled")
	if RVTest.Done then return end
	local sweep
	sweep = function()
		if RVTest.Done then return end
		Wipe()
		Trigger.AfterDelay(DateTime.Seconds(3), sweep)
	end
	sweep()
	RVTest.After(90, function() RVTest.Fail("no victory 90 s after the last wave (" .. #AlliedUnitsLeft() .. " Allied units left)") end)
end
