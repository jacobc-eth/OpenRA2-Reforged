-- Plays the Allied 10 trigger chain to victory: Einstein's Mirage Tanks join the player, the Soviet invasion
-- hits the German villages, the fallen villages become Soviet bases (MCV, base nodes, harvester, AI teams),
-- the objectives are stated, Einstein's radio lines play as his assault squads arrive, the Apocalypse tanks are
-- sighted, the hints and the refinery's crate fire, and destroying the three Soviet armies wins.
-- Einstein's lab and the player's yard are invulnerable here (rules.yaml): the test checks logic, not combat.

Schedule.Mirages = 2
Schedule.CameraEinstein = 3
Schedule.GiftGuard = 5
Schedule.PlayerStart = 5
Schedule.Invasion = 10
Schedule.SecondWave = 5
Schedule.Production = { 3, 4, 5 }
Schedule.FiresaleEnable = 5
Schedule.EinsteinSquad1 = 120
Schedule.EinsteinSquad2 = 130
Schedule.EinsteinSquad3 = 140
Schedule.Apocalypse = 2000
TeamDelay = { easy = 8, normal = 8, hard = 8 }
BaseBuildDelay = { easy = 3, normal = 3, hard = 3 }

local function soviet(i) return Armies[i].Player end

local function killGermans()
	Utils.Do(Germans, function(g)
		Utils.Do(g.GetActors(), function(a)
			if not a.IsDead and a.HasProperty("Health") and not VillageProps[a.Type] then a.Kill() end
		end)
	end)
end

local function killSoviets()
	Utils.Do(SovietPlayers, function(p)
		Utils.Do(p.GetActors(), function(a)
			if not a.IsDead and a.HasProperty("Health") then a.Kill() end
		end)
	end)
end

RVTest.Setup = function()
	-- Keep the camera on a quiet corner: software rendering of the battles slows the run down a lot.
	RA2.Every(3, function() Camera.Position = RA2.WPos(45) end)
	RVTest.Expect(Lab ~= nil and Lab.Type == "calab", "Einstein's lab found")
	RVTest.Expect(Refinery ~= nil and Refinery.Type == "garefn", "abandoned refinery found")
	RVTest.Expect(#RA2.Tagged("German1 Attacked") == 4, "German1's guards tagged")
	RVTest.Expect(RA2Data.Strings["mission:all10a1"] ~= nil, "Mirage hint exported from ra2.csf")
	RVTest.Expect(RA2Data.Speech["mis_a10_einstein1"] ~= nil, "Einstein's lines exported from eva.ini")
	RVTest.Expect(#Allies.GetActorsByType("gacnst") == 1 and #Allies.GetActorsByType("mtnk") == 4, "the player's base and tanks")
	if RVTest.Done then return end

	Trigger.OnPlayerLost(Allies, function() RVTest.Fail("player lost") end)
	Trigger.OnPlayerWon(Allies, function()
		RVTest.Expect(ObjectivesStated, "objectives stated")
		RVTest.Pass("mission won")
	end)

	RVTest.WaitFor("Mirage Tanks join the player", 90, function() return MiragesJoined end, function()
		RVTest.Expect(#Allies.GetActorsByType("mgtk") == 3, "three Mirage Tanks are the player's")
	end)
	RVTest.WaitFor("player start", 120, function() return PlayerStarted end, function() end)
	RVTest.WaitFor("Soviet invasion", 150, function() return InvasionStarted end, function()
		RVTest.After(8, function()
			Utils.Do(Armies, function(army)
				RVTest.Expect(#RA2.Alive(army.Invasion) >= 12, army.House .. " invades with Conscripts and tanks")
			end)
			-- Let the invaders reach the villages for a while, then make sure they fall.
			RVTest.WaitFor("a village is attacked", 120, function()
				return Utils.Any(Armies, function(army) return army.VillageAttacked end)
			end, function()
				RVTest.After(5, killGermans)
			end)
		end)
	end)

	RVTest.WaitFor("all villages fallen", 300, function() return VillagesFallen == 3 end, function()
		RVTest.WaitFor("objectives stated", 5, function() return ObjectivesStated end, function() end)
		RVTest.WaitFor("three Soviet yards deployed", 200, function()
			return Utils.All(Armies, function(army) return #army.Player.GetActorsByType("nacnst") > 0 end)
		end, function()
			RVTest.WaitFor("bases built and AI teams sent", 150, function()
				return Utils.All(Armies, function(army) return (army.NodesBuilt or 0) >= 6 end) and AITeamsSent >= 2
			end, function()
				RVTest.Expect(Utils.All(Armies, function(army) return army.ExtraHarvester ~= nil end), "extra harvesters summoned")
				if Difficulty ~= "easy" then
					RVTest.Expect(Utils.All(Armies, function(army) return army.BabySitters ~= nil end), "baby sitters guard the yards")
				end
				TestEinstein()
			end)
		end)
	end)
end

-- Einstein's assault squads, each followed by his radio line when it reaches its spot.
TestEinstein = function()
	local enter = function(trigger, owner)
		local cells = RA2Data.CellTags[trigger]
		Actor.Create("e2", true, { Owner = owner, Location = cells[#cells] })
	end
	RVTest.WaitFor("first Einstein squad", 150, function() return EinsteinSquadsSent >= 1 end, function()
		enter("Einstein Audio 1 Play", soviet(1))
		RVTest.WaitFor("Einstein line 1", 10, function() return EinsteinAudio[1] end, function()
			RVTest.WaitFor("second squad", 60, function() return EinsteinSquadsSent >= 2 end, function()
				enter("Einstein Audio 2 Play", soviet(3))
				RVTest.WaitFor("Einstein line 2", 10, function() return EinsteinAudio[2] end, function()
					RVTest.WaitFor("third squad", 60, function() return EinsteinSquadsSent >= 3 end, function()
						enter("Einstein Audio 3 Play", soviet(2))
						RVTest.WaitFor("Einstein line 3", 10, function() return EinsteinAudio[3] end, function()
							enter("Entered by BG3", soviet(1))
							RVTest.WaitFor("Einstein line 4", 10, function() return EinsteinAudio[4] end, TestHints)
						end)
					end)
				end)
			end)
		end)
	end)
end

TestHints = function()
	local cell = RA2.WP(98)
	Actor.Create("gatech", true, { Owner = Allies, Location = CPos.New(cell.X + 6, cell.Y + 8) })
	RVTest.WaitFor("Spy Satellite hint", 10, function() return SpySatHinted end, function()
		Allies.Cash = 0
		Allies.Resources = 0
		RVTest.WaitFor("Ore Purifier hint", 50, function() return PurifierHinted end, function()
			Actor.Create("gaspysat", true, { Owner = Allies, Location = CPos.New(cell.X - 8, cell.Y + 8) })
			RVTest.WaitFor("Apocalypse tanks", 10, function() return ApocalypseTeam ~= nil end, function()
				RVTest.Expect(#ApocalypseTeam == 3, "three Apocalypse tanks")
				local cells = RA2Data.CellTags["Apoc Sighted (timed)"]
				Actor.Create("e2", true, { Owner = soviet(2), Location = cells[1] })
				RVTest.WaitFor("Apocalypse sighted", 10, function() return ApocSighted end, function()
					Refinery.Owner = Allies
					RVTest.WaitFor("refinery reclaimed", 10, function() return RefineryReclaimed end, function()
						RVTest.After(1, function()
							RVTest.Expect(#RA2.ActorsNear(RA2.WP(63), 1, function(a) return a.Type == "crate.unit" end) == 1, "unit crate by the refinery")
							Finale()
						end)
					end)
				end)
			end)
		end)
	end)
end

Finale = function()
	RVTest.Log("Soviet teams sent: " .. AITeamsSent .. ", nodes " .. Armies[1].NodesBuilt .. "/" .. Armies[2].NodesBuilt .. "/" .. Armies[3].NodesBuilt)
	-- The bases the player must destroy are inside the playable area and real player tanks can hit them.
	local yards = { }
	Utils.Do(Armies, function(army)
		local yard = army.Player.GetActorsByType("nacnst")[1]
		RVTest.Expect(yard ~= nil, army.House .. " has a Construction Yard to destroy")
		if yard then
			local c = yard.Location
			yards[#yards + 1] = { Yard = yard, Health = yard.Health }
			local tanks = Reinforcements.Reinforce(Allies, { "mtnk", "mtnk", "mtnk", "mtnk" }, { CPos.New(c.X - 3, c.Y + 5) }, 5)
			Utils.Do(tanks, function(t) t.Attack(yard, true, true) end)
		end
	end)
	if RVTest.Done then return end
	RVTest.WaitFor("player tanks damage every Soviet yard", 60, function()
		return Utils.All(yards, function(y) return y.Yard.IsDead or y.Yard.Health < y.Health end)
	end, Sweep)
end

Sweep = function()
	local tries = 0
	local sweep
	sweep = function()
		if SovietsDestroyed then return end
		tries = tries + 1
		killSoviets()
		if tries < 30 then RVTest.After(3, sweep) end
	end
	sweep()
	RVTest.After(120, function() RVTest.Fail("no victory 120 s after the Soviets were destroyed") end)
end
