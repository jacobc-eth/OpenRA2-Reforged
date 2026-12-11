--[[
   Copyright (c) The OpenRA Developers and Contributors
   This file is part of OpenRA, which is free software. It is made
   available to you under the terms of the GNU General Public License
   as published by the Free Software Foundation, either version 3 of
   the License, or (at your option) any later version. For more
   information, see COPYING.
]]

-- Red Alert 2, Allied mission 10: "Operation: Mirage" (the Black Forest, Germany).
-- A Lua re-implementation of the original map triggers (ALL10S.MAP). Map, briefing, text and speech are
-- converted from the player's own game files at startup; see ra2-campaign.lua and campaign/ra2/missions.yaml.
--
-- Flow (original trigger names in brackets):
--  1. Battlefield control is established [_0 Lock Input, Reveal Allies]. Einstein sends three Mirage Tanks
--     from his laboratory (radar movie) [_1 Spawn Mirages, _2 Move Camera to Einstein, _3 Move Camera to F];
--     once they stop, the Mirage hint appears and they join the player [Einsteins Gift (team script),
--     _4 Enable Player Start, _5 Player Start].
--  2. Two minutes later three Soviet armies invade the German villages in the north [_6 Begin Sov Invasion,
--     _7 Second Wave]. A village under attack calls its guards [German1-3 Attacked]; its ammunition goes up and
--     Soviet reinforcements roll in [German1-3 Explode]. A fallen village becomes a Soviet base: an MCV deploys
--     there, the invaders regroup and push south [German1-3 KIA, BG1-3 Invaders Reform].
--  3. Each Soviet base builds itself from the original's base nodes, starts production and its AI teams
--     [BG1-3 Production Enable/Start, Kill BG1-3 Local Guy, BG1-3 Babysitters Spawn (Normal/Hard),
--     BG1-3 Summon Harvester, [AITriggerTypes] by difficulty]; without factories it sells off and attacks
--     [BG1-3 Firesale Enabler/Firesale/All to Hunt].
--  4. Assault squads go for Einstein's laboratory, and Einstein can't stay off the radio
--     [Einstein Asslt Sqd 1-3 Go, Einstein Audio 1-4 Play/Enable, Entered by BG1-3]. Apocalypse tanks are sighted
--     after 15 minutes, or as soon as a Spy Satellite is up [Apocalypse Created (timed/SpySat), Apoc Sighted].
--  5. The objectives are stated once all three villages have fallen [Objective Statements]; destroying all
--     three Soviet armies wins [Win, _Win (Game Over)].
--  Losing the laboratory (destroyed or captured) or everything fails the mission [Loss Einstein KIA,
--  Loss Captured by BG1-3, Loss Player KIA, _Loss (Game Over)].
--  Also: [Einstein Under Attk], [Build SpySat Audio Play], [Enable/Build Purifier Audio Play], [Does Purifier
--  Exist], [Reclaimed Refinery], [Crate at BM], [Play Cold Wind Sounds].
--  Never fire in the original (their tags are attached to nothing), so not ported: [Polar Bears Enable I/II]
--  and the chain they start ([Polar Bears], [Polar Bear Woman (Car)], [Bear Crate Spawn 1-7]);
--  [Chrono Power Off] (no building attached).
--  Dead in the original, so not ported: the AI triggers of Assault Team 10, 11, 12, 13a, 13b, 14 and 15 (their
--  condition "the house owns more than one Barracks" never holds: each base's node list has one Barracks).
--  Engine effects with no Lua equivalent: Lock/Unlock input, "Make side cheer", "Make enemy" (the houses are
--  enemies from the start already).

-- Seconds for the timed triggers. Tests shorten these before WorldLoaded reads them.
Schedule = {
	Mirages = 5, CameraEinstein = 6, GiftGuard = 20, GiftTimeout = 60, PlayerStart = 25, Invasion = 120, SecondWave = 20,
	KillLocalGuy = 240, Production = { 12, 15, 15 }, FiresaleEnable = 30,
	EinsteinSquad1 = 600, EinsteinSquad2 = 900, EinsteinSquad3 = 1200, Apocalypse = 900
}

-- [General] TeamDelays=1500,750,500 (frames between AI teams), and how many teams each base keeps in the field.
TeamDelay = { easy = 100, normal = 50, hard = 33 }
MaxAttackTeams = { easy = 1, normal = 2, hard = 3 }
MaxDefenseTeams = 2
-- Seconds between two base-node buildings of a Soviet base (the original AI builds at its normal speed).
BaseBuildDelay = { easy = 40, normal = 30, hard = 20 }
-- The AI builds its teams at RA2's pace ([General] BuildSpeed=.7: 0.7 minutes per 1000 credits at one factory):
-- Conscripts to Desolators average about 8 s, Rhinos, V3s and Terror Drones about 30 s, ships about 40 s.
RA2.BuildSeconds = { Infantry = 8, Vehicle = 30, Ship = 40, Aircraft = 30 }
-- [General] CampaignMoneyDeltaEasy/Hard (rules.ini: 50/-50, i.e. +-5000 on the player's 10000).
MoneyDelta = { easy = 5000, normal = 0, hard = -5000 }

-- Original labels used by this mission (the importer exports exactly the quoted names it finds):
-- "MISSION:ALL01q" "MISSION:All10a1" "MISSION:All10a2" "MISSION:All10a3" "MISSION:All10b1" "MISSION:All10c"
-- "MISSION:All10d1" "MISSION:All10d2" "MISSION:All10e" "EVA_CriticalStrucureLost" "Mis_A10_Einstein1"
-- "Mis_A10_Einstein2" "Mis_A10_Einstein3" "Mis_A10_Einstein4" "Mis_A10_EvaSpySat" "Mis_A10_EvaOrePurifier"
-- "Unit_Eva_Apocalypse" "_Amb_WindCold"

-- The three Soviet armies. Entry/Village/Guard/Harvest are waypoints; Nodes are the original base nodes.
E2Squad = { "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2" }
Armies = {
	{
		House = "BadGuy1", German = "Germany1", Entry = 8, Village = 1, Guard = 11, Harvest = 28, Explosions = { },
		Invasion2 = { "htnk", "htnk", "v3", "v3" },
		Invasion3 = { Units = { "htk", "htk", "htnk", "htnk" }, Via = 14 },
		-- BG1 Invasion 1a/2a/3a
		Reform = {
			{ Types = E2Squad, Steps = { { "Patrol", 17 }, { "Patrol", 18 }, { "Attack", { "Infantry", "Any" } } } },
			{ Types = { "htnk", "htnk", "v3", "v3" }, Steps = { { "Patrol", 14 }, { "Wait", 30 },
				{ "Attack", { "gapowr", "Power", "Vehicle", "Any" } } } },
			{ Types = { "htk", "htk", "htnk", "htnk" }, Steps = { { "Patrol", 19 }, { "Attack", { "gapowr", "Power", "Any" } } } }
		},
		Nodes = {
			{ "napowr", 82, -35 }, { "napowr", 92, -35 }, { "narefn", 92, -51 }, { "nahand", 82, -44 }, { "nalasr", 97, -31 },
			{ "nalasr", 90, -31 }, { "nalasr", 86, -31 }, { "nalasr", 79, -31 }, { "naweap", 76, -39 }, { "naradr", 93, -44 },
			{ "napowr", 84, -48 }, { "napowr", 90, -48 }, { "tesla", 96, -41 }, { "tesla", 80, -42 }, { "naflak", 88, -35 },
			{ "naflak", 94, -46 }, { "naflak", 82, -46 }, { "natech", 87, -53 }, { "nanrct", 75, -47 }, { "narefn", 73, -35 },
			{ "tesla", 71, -37 }, { "tesla", 92, -54 }, { "naflak", 76, -42 }, { "naflak", 89, -56 }, { "naflak", 99, -36 }
		}
	},
	{
		House = "BadGuy2", German = "Germany2", Entry = 9, Village = 2, Guard = 12, Harvest = 29, Explosions = { },
		Invasion2 = { "htnk", "htnk", "htnk", "htnk" },
		Invasion3 = { Units = { "v3", "v3", "htk", "htk" }, Via = 15 },
		Reform = {
			{ Types = E2Squad, Steps = { { "Patrol", 15 }, { "Wait", 20 }, { "Patrol", 18 }, { "Attack", { "Infantry", "Defense", "Any" } } } },
			{ Types = { "htnk", "htnk", "htnk", "htnk" }, Steps = { { "Patrol", 15 }, { "Wait", 120 },
				{ "Attack", { "gapile", "Vehicle", "Building", "Any" } } } },
			{ Types = { "v3", "v3", "htk", "htk" }, Steps = { { "Patrol", 20 }, { "Wait", 120 }, { "Patrol", 18 },
				{ "Attack", { "Power", "Harvester", "Any" } } } }
		},
		Nodes = {
			{ "napowr", 109, -57 }, { "napowr", 109, -60 }, { "nahand", 113, -55 }, { "narefn", 125, -62 }, { "narefn", 103, -60 },
			{ "naweap", 111, -64 }, { "nalasr", 129, -57 }, { "nalasr", 104, -56 }, { "nalasr", 108, -52 }, { "nalasr", 125, -53 },
			{ "naradr", 121, -65 }, { "tesla", 118, -50 }, { "napowr", 105, -63 }, { "napowr", 105, -66 }, { "tesla", 108, -59 },
			{ "tesla", 127, -58 }, { "natech", 116, -69 }, { "nanrct", 109, -73 }, { "naflak", 119, -52 }, { "naflak", 107, -56 },
			{ "naflak", 123, -59 }, { "naflak", 120, -72 }, { "naflak", 109, -68 }, { "tesla", 116, -73 }
		}
	},
	{
		House = "BadGuy3", German = "Germany3", Entry = 10, Village = 3, Guard = 13, Harvest = 29, Explosions = { 26, 25 },
		Invasion2 = { "htnk", "htnk", "v3", "v3" },
		Invasion3 = { Units = { "htk", "htk", "htnk", "htnk" }, Via = 16 },
		Reform = {
			{ Types = E2Squad, Steps = { { "Patrol", 21 }, { "Patrol", 22 }, { "Attack", { "Harvester", "Vehicle", "Any" } } } },
			{ Types = { "htnk", "htnk", "v3", "v3" }, Steps = { { "Move", 13 }, { "Patrol", 16 }, { "Wait", 60 }, { "Patrol", 22 },
				{ "Attack", { "Factory", "Any" } } } },
			{ Types = { "htk", "htk", "htnk", "htnk" }, Steps = { { "Patrol", 23 }, { "Wait", 30 }, { "Attack", { "Vehicle", "Any" } } } }
		},
		Nodes = {
			{ "napowr", 158, -22 }, { "napowr", 162, -22 }, { "narefn", 156, -32 }, { "narefn", 147, -21 }, { "nahand", 148, -31 },
			{ "naweap", 140, -31 }, { "napowr", 158, -25 }, { "naradr", 147, -25 }, { "tesla", 155, -17 }, { "nalasr", 137, -35 },
			{ "nalasr", 137, -26 }, { "nalasr", 144, -18 }, { "nalasr", 155, -14 }, { "nalasr", 163, -15 }, { "nalasr", 168, -22 },
			{ "napowr", 140, -35 }, { "natech", 163, -32 }, { "nanrct", 142, -42 }, { "naflak", 165, -25 }, { "naflak", 155, -19 },
			{ "naflak", 147, -27 }, { "tesla", 156, -37 }, { "tesla", 145, -36 }, { "tesla", 142, -23 }, { "tesla", 166, -19 },
			{ "tesla", 173, -23 }
		}
	}
}

-- German village props that don't count for "destroyed" (rules.ini Insignificant=yes; they go up with the village).
VillageProps = { ammocrat = true, cagefgl = true, gagate_a = true }
-- The map makes the barrels ([CAMISC01] [CAMISC02]) and Technicians ([CTECH]) Insignificant=no: they count.
Barrels = { camisc01 = true, camisc02 = true }
SovietVehicles = { htnk = true, v3 = true, htk = true, dron = true, apoc = true, harv = true, smcv = true }

-- [Einstein Asslt Sqd 1-3]: the scripts of Einstein Assualt Squad 1-3.
EinsteinSquadSteps = {
	{ { "Patrol", 42 }, { "Attack", { "calab", "Any" } } },
	{ { "Patrol", 41 }, { "Attack", { "calab", "Vehicle", "Any" } } },
	{ { "Patrol", 16 }, { "Patrol", 43 }, { "Attack", { "calab", "Building", "Any" } } }
}

WorldLoaded = function()
	Allies = Player.GetPlayer("Player")
	Einstein = Player.GetPlayer("Einstein")
	Neutral = Player.GetPlayer("Neutral")

	RA2.InitPlayer(Allies)
	Difficulty = Difficulty or "normal"
	Allies.Cash = Allies.Cash + MoneyDelta[Difficulty]
	-- Normal/Hard: switches on the difficulty's structure damage modifier (rules.yaml ^All10Defence).
	if Difficulty ~= "easy" then
		Utils.Do({ Allies, Player.GetPlayer("Einstein") }, function(p)
			Actor.Create("all10.difficulty." .. Difficulty, true, { Owner = p, Location = RA2.WP(98) })
		end)
	end

	Lab = RA2.Tagged("Loss Captured by BG3")[1]
	SovietPlayers = { }
	Germans = { }
	Utils.Do(Armies, function(army)
		army.Player = Player.GetPlayer(army.House)
		army.GermanPlayer = Player.GetPlayer(army.German)
		SovietPlayers[#SovietPlayers + 1] = army.Player
		Germans[#Germans + 1] = army.GermanPlayer
	end)
	AlliedSide = { Allies, Einstein, Germans[1], Germans[2], Germans[3] }
	Assigned = { }
	AITeamsSent = 0

	RA2.FocusCamera(RA2.WPos(98))

	SetupObjectives()
	SetupIntro()
	SetupGermans()
	SetupSoviets()
	SetupAITeams()
	SetupEinsteinSquads()
	SetupApocalypse()
	SetupHints()
	SetupAmbience()
	SetupFailure()
end

-- Objective 1: defend the laboratory, Objective 2: destroy the Soviet invaders (both in the briefing; stated
-- in-game by [Objective Statements]).
SetupObjectives = function()
	LabObjective = Allies.AddPrimaryObjective(RA2.Text("MISSION:All10d1") .. " " .. RA2.Text("MISSION:All10d2"))
	InvadersObjective = Allies.AddPrimaryObjective(RA2.Text("MISSION:All10e"))
end

-- [_0 Lock Input], [Reveal Allies], [_1 Spawn Mirages], [_2 Move Camera to Einstein], [_3 Move Camera to F]
SetupIntro = function()
	RA2.Speech("EVA_EstablishBattlefieldControl")
	RA2.Reveal(0)
	VillageCameras = { }
	Utils.Do({ 1, 2, 3 }, function(n) VillageCameras[n] = RA2.Reveal(n) end)

	Trigger.AfterDelay(DateTime.Seconds(Schedule.Mirages), SpawnMirages)
	Trigger.AfterDelay(DateTime.Seconds(Schedule.CameraEinstein), function()
		Camera.Position = RA2.WPos(4)
		RA2.Ping(4)
	end)
	RA2.OnCellTag("_3 Move Camera to F", function()
		if not GiftArrived then Camera.Position = RA2.WPos(5) end
	end, function(a) return a.Owner == Einstein end)
end

-- Einsteins Gift: three Mirage Tanks drive from the lab to waypoint F, stop (setting "Einsteins Gift FLG"),
-- guard for 20 s and change to the player's side.
SpawnMirages = function()
	RA2.RadarMovie("a10_p01e.bik")
	Mirages = Reinforcements.Reinforce(Einstein, { "mgtk", "mgtk", "mgtk" }, { RA2.WP(4) }, 10)
	Utils.Do(Mirages, function(m)
		m.Move(RA2.WP(7), 2)
		m.Move(RA2.WP(5), 2)
	end)
	local waited = 0
	local check
	check = function()
		waited = waited + 1
		local moving = Utils.Any(RA2.Alive(Mirages), function(m) return not m.IsIdle end)
		if moving and waited < Schedule.GiftTimeout then
			Trigger.AfterDelay(DateTime.Seconds(1), check)
			return
		end
		GiftArrived = true
		EnablePlayerStart()
		Trigger.AfterDelay(DateTime.Seconds(Schedule.GiftGuard), function()
			RA2.ChangeOwner(Mirages, Allies)
			MiragesJoined = true
		end)
	end
	Trigger.AfterDelay(DateTime.Seconds(2), check)
end

-- [_4 Enable Player Start], [_5 Player Start], [_6 Begin Sov Invasion], [_7 Second Wave]
EnablePlayerStart = function()
	RA2.Message("MISSION:All10a1")
	RA2.Message("MISSION:All10a2")
	RA2.Message("MISSION:All10a3")
	Trigger.AfterDelay(DateTime.Seconds(Schedule.PlayerStart), function()
		PlayerStarted = true
		-- "Destroy Team": the Mirages are the player's from here on, whatever happened to their script.
		RA2.ChangeOwner(Mirages or { }, Allies)
		RA2.Message("MISSION:ALL01q")
		RA2.Speech("EVA_BattlefieldControlOnline")
		Trigger.AfterDelay(DateTime.Seconds(Schedule.Invasion), BeginInvasion)
	end)
end

BeginInvasion = function()
	InvasionStarted = true
	RA2.Message("MISSION:All10b1", HSLColor.Red)
	-- BG1-3 Invasion 2: tanks for the village defences, then anything.
	Utils.Do(Armies, function(army)
		local tanks = Arrive(army.Player, army.Invasion2, army.Entry, army.Village)
		army.Invasion = tanks
		RunScript(tanks, { { "Patrol", army.Village }, { "Attack", { "Defense", "Any" } } })
	end)
	-- BG1-3 Invasion 1: twelve Conscripts occupy the village, then move on and guard.
	Trigger.AfterDelay(DateTime.Seconds(Schedule.SecondWave), function()
		Utils.Do(Armies, function(army)
			local infantry = Arrive(army.Player, E2Squad, army.Entry, army.Village)
			Utils.Do(infantry, function(u) army.Invasion[#army.Invasion + 1] = u end)
			RunScript(infantry, { { "Patrol", army.Village }, { "Wait", 30 }, { "Patrol", army.Guard }, { "Guard" } })
		end)
	end)
end

-- Units arriving at a team's origin waypoint `wp` and heading for waypoint `toward`. The origins lie on or
-- beyond the map edge, where vehicles get stuck, so they enter a quarter of the way in.
Arrive = function(owner, types, wp, toward)
	local edge = Map.ClosestEdgeCell(RA2.WP(wp))
	local dest = RA2.WP(toward)
	local start = CPos.New(edge.X + math.floor((dest.X - edge.X) / 4), edge.Y + math.floor((dest.Y - edge.Y) / 4))
	return Reinforcements.Reinforce(owner, types, { start, dest }, 10)
end

-- [German1-3 Attacked], [German1-3 Explode], [German1-3 KIA], [BG1-3 Invaders Reform], [Objective Statements]
SetupGermans = function()
	VillagesFallen = 0
	Utils.Do(Armies, function(army)
		local i = army.Village
		local attacked = false
		Utils.Do(RA2.Tagged("German" .. i .. " Attacked"), function(a)
			Trigger.OnDamaged(a, function(self, attacker)
				if attacked or not attacker or attacker.IsDead or attacker.Owner == army.GermanPlayer then return end
				attacked = true
				army.VillageAttacked = true
				GermanGuards(army)
				RA2.Ping(i, HSLColor.Red)
				if i == 2 then Explosion(31) end
				-- "Random delay": the ammunition goes up within a few seconds.
				local delay = Utils.RandomInteger(1, i == 1 and 6 or 8)
				Trigger.AfterDelay(DateTime.Seconds(delay), function() VillageExplodes(army) end)
			end)
		end)

		local watch
		watch = function()
			if VillageDestroyed(army) then
				GermanKIA(army)
				return
			end
			Trigger.AfterDelay(DateTime.Seconds(2), watch)
		end
		watch()
	end)
end

-- German Guards: the villagers panic, the GIs and Tank Destroyers fight back.
GermanGuards = function(army)
	local fighters = { }
	Utils.Do(army.GermanPlayer.GetActors(), function(a)
		if a.IsDead or not a.HasProperty("Move") then return end
		if a.Type == "e1" or a.Type == "tnkd" then
			fighters[#fighters + 1] = a
		elseif a.HasProperty("Panic") then
			a.Panic()
		elseif a.HasProperty("Scatter") then
			a.Scatter()
		end
	end)
	TeamAttack(fighters, { "Infantry", "Vehicle" }, SovietPlayers, true)
end

VillageExplodes = function(army)
	Utils.Do(RA2.Tagged("German" .. army.Village .. " Explode"), function(b)
		if not b.IsDead then b.Kill() end
	end)
	Utils.Do(army.Explosions, Explosion)
	-- BG1-3 Invasion 3
	local units = Arrive(army.Player, army.Invasion3.Units, army.Entry, army.Invasion3.Via)
	army.Invasion = army.Invasion or { }
	Utils.Do(units, function(u) army.Invasion[#army.Invasion + 1] = u end)
	RunScript(units, { { "Patrol", army.Invasion3.Via }, { "Guard" } })
end

-- "Do Explosion At".
Explosion = function(wp)
	local e = Actor.Create("all10.explosion", true, { Owner = Neutral, Location = RA2.WP(wp) })
	Trigger.AfterDelay(1, function() if not e.IsDead then e.Kill() end end)
end

-- "Destroyed, All" for a German house: everything but the crates, flag and gate (Insignificant). The barrels and
-- the fleeing Engineers and Technicians count too, but once the guards and pillboxes are gone the invaders get half
-- a minute for them (RV's units don't go after scattered barrels and panicking civilians on their own).
VillageDestroyed = function(army)
	local alive = Utils.Where(army.GermanPlayer.GetActors(), function(a)
		return not a.IsDead and a.HasProperty("Health") and not VillageProps[a.Type]
	end)
	local core = Utils.Where(alive, function(a) return a.Type ~= "engineer" and a.Type ~= "ctech" and not Barrels[a.Type] end)
	if #core > 0 then
		army.CoreGoneAt = nil
		return false
	end
	if #alive == 0 then return true end
	army.CoreGoneAt = army.CoreGoneAt or DateTime.GameTime
	return DateTime.GameTime - army.CoreGoneAt > DateTime.Seconds(30)
end

GermanKIA = function(army)
	army.VillageFallen = true
	VillagesFallen = VillagesFallen + 1
	-- What is left of the village goes up with it.
	Utils.Do(army.GermanPlayer.GetActors(), function(a)
		if not a.IsDead and (VillageProps[a.Type] or Barrels[a.Type]) and a.HasProperty("Health") then a.Kill() end
	end)
	-- "Reshroud Map At": the village no longer belongs to an ally.
	local camera = VillageCameras[army.Village]
	if camera and not camera.IsDead then camera.Destroy() end

	-- BG MCV: drives to the village and deploys.
	army.MCV = Arrive(army.Player, { "smcv" }, army.Entry, army.Village)[1]
	DeployMCV(army, army.MCV, 0)

	-- BG Invaders Reform: two seconds later the invaders regroup into new teams.
	Trigger.AfterDelay(DateTime.Seconds(2), function()
		local pool = Utils.Where(RA2.Alive(army.Invasion or { }), function(u) return u.IsInWorld end)
		Utils.Do(army.Reform, function(team)
			local units = TakeFromPool(pool, team.Types)
			if #units > 0 then
				Utils.Do(units, function(u) u.Stop() end)
				RunScript(units, team.Steps)
			end
		end)
		army.Reformed = true
	end)

	if VillagesFallen == 3 then
		RA2.Message("MISSION:All10d1")
		RA2.Message("MISSION:All10d2")
		RA2.Message("MISSION:All10e")
		RA2.Speech("EVA_NewObjectiveReceived")
		ObjectivesStated = true
	end
end

TakeFromPool = function(pool, types)
	local taken = { }
	Utils.Do(types, function(t)
		for i, u in ipairs(pool) do
			if u.Type == t and not u.IsDead then
				taken[#taken + 1] = u
				table.remove(pool, i)
				return
			end
		end
	end)
	return taken
end

-- BG MCV script (3,n + 9,0): move to the village and deploy. A blocked spot is retried next to it; as a last
-- resort the yard is set up where the MCV stands.
DeployMCV = function(army, mcv, attempt)
	if mcv.IsDead then return end
	if not mcv.IsInWorld then
		-- Just created (or still arriving): try again in a moment.
		Trigger.AfterDelay(DateTime.Seconds(1), function() DeployMCV(army, mcv, attempt) end)
		return
	end
	local target = RA2.WP(army.Village)
	local offsets = { { 0, 0 }, { 2, 2 }, { -2, 2 }, { 2, -2 }, { -2, -2 }, { 4, 0 }, { 0, 4 } }
	local o = offsets[attempt + 1]
	if not o then
		local cell = mcv.Location
		mcv.Destroy()
		Actor.Create("nacnst", true, { Owner = army.Player, Location = cell })
		return
	end
	mcv.Stop()
	mcv.Move(CPos.New(target.X + o[1], target.Y + o[2]), 1)
	mcv.Deploy()
	Trigger.AfterDelay(DateTime.Seconds(attempt == 0 and 45 or 15), function()
		if not mcv.IsDead and mcv.IsInWorld then DeployMCV(army, mcv, attempt + 1) end
	end)
end

-- [BG1-3 Production Enable/Start], [Kill BG1-3 Local Guy], [BG1-3 Babysitters Spawn], [BG1-3 Summon Harvester],
-- [BG1-3 Firesale Enabler/Firesale/All to Hunt], [Win]
SetupSoviets = function()
	Utils.Do(Armies, function(army)
		-- [Kill BG Local Guy] (4:00) and [BG Production Start] both remove the house's placeholder Conscript (it
		-- keeps the house alive until its army arrives) and enable [BG Firesale Enabler].
		local localGuy = RA2.Tagged("Kill BG" .. army.Village .. " Local Guy")[1]
		local killLocalGuy = function()
			if localGuy and not localGuy.IsDead then localGuy.Kill() end
			EnableFiresale(army)
		end
		Trigger.AfterDelay(DateTime.Seconds(Schedule.KillLocalGuy), killLocalGuy)

		RA2.OnOwned({ "nacnst" }, function()
			army.Conyard = army.Player.GetActorsByType("nacnst")[1]
			if Difficulty ~= "easy" then
				-- BG Baby Sitters: guard the new yard.
				army.BabySitters = Arrive(army.Player, { "flakt", "flakt", "flakt", "flakt", "e2", "e2", "e2", "e2", "e2", "shk", "shk", "dog", "dog" }, army.Entry, army.Village)
				RunScript(army.BabySitters, { { "GuardBase" } }, army)
			end
			Trigger.AfterDelay(DateTime.Seconds(Schedule.Production[army.Village]), function()
				army.ProductionStarted = true
				killLocalGuy()
				StartBaseBuilding(army)
				StartAI(army)
			end)
		end, army.Player)

		RA2.OnOwned({ "narefn" }, function()
			local harv = Arrive(army.Player, { "harv" }, army.Entry, army.Harvest)[1]
			army.ExtraHarvester = harv
			harv.Move(RA2.WP(army.Harvest), 3)
			harv.CallFunc(function() if not harv.IsDead then harv.FindResources() end end)
		end, army.Player)
	end)

	-- [Win]: all three Soviet houses destroyed, then [_Win (Game Over)] 5 s later.
	local watch
	watch = function()
		if Lost then return end
		if InvasionStarted and Utils.All(Armies, function(army) return ArmyDestroyed(army) end) then
			SovietsDestroyed = true
			Trigger.AfterDelay(DateTime.Seconds(5), function()
				if Lost then return end
				Allies.MarkCompletedObjective(LabObjective)
				Allies.MarkCompletedObjective(InvadersObjective)
			end)
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), watch)
	end
	watch()
end

ArmyDestroyed = function(army)
	return not Utils.Any(army.Player.GetActors(), function(a)
		return not a.IsDead and a.HasProperty("Health") and string.sub(a.Type, -5) ~= ".husk"
	end)
end

-- "Production Begins": the house builds its base nodes one by one (and rebuilds lost ones) while its
-- Construction Yard stands.
StartBaseBuilding = function(army)
	army.NodeActors = { }
	army.NodeSkips = { }
	army.NodesBuilt = 0
	local step
	step = function()
		Trigger.AfterDelay(DateTime.Seconds(BaseBuildDelay[Difficulty]), step)
		if #army.Player.GetActorsByType("nacnst") == 0 then return end
		for i, node in ipairs(army.Nodes) do
			local existing = army.NodeActors[i]
			if (not existing or existing.IsDead) and (army.NodeSkips[i] or 0) < 3 then
				local cell = CPos.New(node[2], node[3])
				if NodeFree(cell) then
					army.NodeActors[i] = Actor.Create(node[1], true, { Owner = army.Player, Location = cell })
					army.NodesBuilt = army.NodesBuilt + 1
					return
				end
				army.NodeSkips[i] = (army.NodeSkips[i] or 0) + 1
			end
		end
	end
	step()
end

-- No other building on the node's cell (units are pushed aside by the construction).
NodeFree = function(cell)
	return #RA2.ActorsNear(cell, 0, function(a)
		return not a.HasProperty("Move") and a.HasProperty("Health") and not VillageProps[a.Type]
	end) == 0
end

-- [BG Firesale Enabler] (30 s), [BG Firesale] (once: "No factories left"), [BG All to Hunt] (5 s later).
EnableFiresale = function(army)
	if army.FiresaleEnabled then return end
	army.FiresaleEnabled = true
	Trigger.AfterDelay(DateTime.Seconds(Schedule.FiresaleEnable), function() WatchFiresale(army) end)
end

-- "No factories left": the house has had a Construction Yard, Barracks or War Factory and now has none (an MCV on
-- its way counts as the yard). Reading: the chain is the base's end-of-life sell-off; [Kill BG Local Guy] at 4:00
-- only arms it in case the base comes late. Selling off and sending the whole army hunting while it is still
-- taking its village (the literal "no factory yet" reading) wrecked the player's base by minute 7 in the balance
-- test, a collapse no original playthrough shows.
WatchFiresale = function(army)
	local hadFactory = false
	local check
	check = function()
		local factories = #army.Player.GetActorsByTypes({ "nacnst", "nahand", "naweap", "smcv" })
		hadFactory = hadFactory or #army.Player.GetActorsByTypes({ "nacnst", "nahand", "naweap" }) > 0
		if factories > 0 or not hadFactory then
			Trigger.AfterDelay(DateTime.Seconds(3), check)
			return
		end
		army.FireSale = true
		Utils.Do(army.Player.GetActors(), function(a)
			if not a.IsDead and a.HasProperty("Sell") then a.Sell() end
		end)
		Trigger.AfterDelay(DateTime.Seconds(5), function()
			Utils.Do(army.Player.GetActors(), function(a)
				if not a.IsDead and a.HasProperty("Hunt") then
					a.Stop()
					a.Hunt()
					IdleHunt(a)
				end
			end)
		end)
	end
	check()
end

-- Target classes of the original team scripts ("Attack" quarry types); other names are actor types
-- ("Attack enemy structure").
Quarry = {
	Any = function(a) return true end,
	Building = function(a) return not a.HasProperty("Move") end,
	Harvester = function(a) return a.Type == "cmin" or a.Type == "harv" end,
	Infantry = function(a) return a.HasProperty("Move") and Utils.Any({ "e1", "engineer", "jumpjet", "ghost", "spy", "tany", "dog", "ctech", "snipe", "ccomand", "ptroop", "e2", "shk", "flakt", "deso" }, function(t) return t == a.Type end) end,
	Vehicle = function(a) return a.HasProperty("Move") and not Quarry.Infantry(a) end,
	Factory = function(a) return Utils.Any({ "gapile", "gaweap", "gaairc", "gacnst" }, function(t) return t == a.Type end) end,
	Defense = function(a) return Utils.Any({ "gapill", "nasam", "atesla", "gagap", "gawall" }, function(t) return t == a.Type end) end,
	Power = function(a) return a.Type == "gapowr" end
}

QuarryFilter = function(q)
	return Quarry[q] or function(a) return a.Type == q end
end

-- What the teams can target: everything the given players own but scenery.
Targets = function(players, filter)
	local result = { }
	Utils.Do(players, function(p)
		Utils.Do(p.GetActors(), function(a)
			if not a.IsDead and a.IsInWorld and a.HasProperty("Health") and not VillageProps[a.Type]
				and (string.sub(a.Type, 1, 2) ~= "ca" or a.Type == "calab" or Barrels[a.Type]) and filter(a) then
				result[#result + 1] = a
			end
		end)
	end)
	return result
end

Nearest = function(actors, cell)
	local best, bestDistance
	Utils.Do(actors, function(a)
		if a.IsDead or not a.IsInWorld then return end
		local d = math.abs(a.Location.X - cell.X) + math.abs(a.Location.Y - cell.Y)
		if not best or d < bestDistance then best, bestDistance = a, d end
	end)
	return best
end

-- A team works through its quarry list like the original scripts: attack-move on the closest target of the
-- first class that exists, then the next, and finally hunt.
TeamAttack = function(units, quarries, enemies, keepPosition)
	enemies = enemies or AlliedSide
	local lastSeen = { }
	local step
	step = function()
		local alive = Utils.Where(RA2.Alive(units), function(u) return u.IsInWorld end)
		if #alive == 0 then return end
		local target
		for _, q in ipairs(quarries) do
			target = Nearest(Targets(enemies, QuarryFilter(q)), alive[1].Location)
			if target then break end
		end
		if not target then
			if not keepPosition then Utils.Do(alive, IdleHunt) end
			return
		end
		Utils.Do(alive, function(u)
			if not u.IsIdle then return end
			local key = tostring(u)
			local dx, dy = u.Location.X - target.Location.X, u.Location.Y - target.Location.Y
			if math.abs(dx) + math.abs(dy) <= 6 and u.HasProperty("Attack") then
				u.Attack(target, true, true)
			elseif lastSeen[key] and lastSeen[key].X == u.Location.X and lastSeen[key].Y == u.Location.Y and u.HasProperty("Hunt") then
				-- No path to that spot: let the unit find its own way.
				u.Hunt()
			elseif u.HasProperty("AttackMove") then
				local clamp = function(v) return math.max(-3, math.min(3, v)) end
				u.AttackMove(CPos.New(target.Location.X + clamp(dx), target.Location.Y + clamp(dy)), 2)
			end
			lastSeen[key] = u.Location
		end)
		Trigger.AfterDelay(DateTime.Seconds(4), step)
	end
	step()
end

-- Cells around a building's footprint (Location is its top corner; up to 4x4 cells), nearest to `from` first.
-- A move order onto the building's own cells finds no path, so units are sent to one of these.
ApproachCells = function(building, from)
	local l = building.Location
	local cells = { }
	for x = l.X - 1, l.X + 4 do
		for y = l.Y - 1, l.Y + 4 do
			if (x == l.X - 1 or x == l.X + 4 or y == l.Y - 1 or y == l.Y + 4) and Map.TerrainType(CPos.New(x, y)) ~= "Water" then
				cells[#cells + 1] = CPos.New(x, y)
			end
		end
	end
	table.sort(cells, function(a, b)
		return math.abs(a.X - from.X) + math.abs(a.Y - from.Y) < math.abs(b.X - from.X) + math.abs(b.Y - from.Y)
	end)
	return cells
end

-- Moves a unit next to a building, trying the next approach cell whenever it stops short.
MoveNextTo = function(u, building, attempt)
	local cells = ApproachCells(building, u.Location)
	if #cells == 0 then return end
	u.Move(cells[(attempt or 0) % #cells + 1], 1)
end

-- Engineers take over the first target building they reach (Lua can't issue the capture order: the building
-- changes hands when an Engineer reaches it); the rest of the team attacks.
TeamCapture = function(units, quarries)
	local engineers = Utils.Where(units, function(u) return u.Type == "engineer" end)
	local escort = Utils.Where(units, function(u) return u.Type ~= "engineer" end)
	if #escort > 0 then TeamAttack(escort, quarries) end
	Utils.Do(engineers, function(e)
		local target
		local attempt = 0
		local step
		step = function()
			if e.IsDead then return end
			if not target or target.IsDead or target.Owner == e.Owner then
				target = nil
				for _, q in ipairs(quarries) do
					local f = QuarryFilter(q)
					target = Nearest(Targets({ Allies, Einstein }, function(a) return Quarry.Building(a) and f(a) end), e.Location)
					if target then break end
				end
				if not target then
					e.Stop()
					IdleHunt(e)
					return
				end
				e.Stop()
				attempt = 0
				MoveNextTo(e, target, attempt)
			end
			-- Next to the building: at most 2 cells from its footprint (Location is the top corner; up to 4x4).
			local l, c = target.Location, e.Location
			local dx = math.max(l.X - c.X, c.X - (l.X + 3), 0)
			local dy = math.max(l.Y - c.Y, c.Y - (l.Y + 3), 0)
			if math.max(dx, dy) <= 2 then
				target.Owner = e.Owner
				Captures = (Captures or 0) + 1
				e.Destroy()
				return
			end
			if e.IsIdle then
				attempt = attempt + 1
				MoveNextTo(e, target, attempt)
			end
			Trigger.AfterDelay(DateTime.Seconds(1), step)
		end
		step()
	end)
end

-- Runs an original team script: { "Patrol", wp } (attack-move there), { "Move", wp }, { "Wait", s },
-- { "Attack", quarries }, { "Capture", quarries } (Engineers), { "Guard" } (area guard where they are),
-- { "GuardBase" }, { "Hunt" }.
RunScript = function(units, steps, army)
	units = RA2.Alive(units)
	Utils.Do(units, function(u) Assigned[tostring(u)] = true end)
	local i = 0
	local nextStep
	nextStep = function()
		i = i + 1
		local alive = RA2.Alive(units)
		if #alive == 0 then return end
		local s = steps[i]
		if not s then return end
		local kind = s[1]
		if kind == "Patrol" or kind == "Move" then
			Utils.Do(alive, function(u)
				if not u.IsInWorld then return end
				if kind == "Patrol" and u.HasProperty("AttackMove") then u.AttackMove(RA2.WP(s[2]), 3) else u.Move(RA2.WP(s[2]), 3) end
			end)
			WaitIdle(alive, 150, nextStep)
		elseif kind == "Wait" then
			Trigger.AfterDelay(DateTime.Seconds(s[2]), nextStep)
		elseif kind == "Attack" then
			TeamAttack(alive, s[2])
		elseif kind == "Capture" then
			TeamCapture(alive, s[2])
		elseif kind == "Guard" then
			Utils.Do(alive, function(u) if u.IsInWorld and u.HasProperty("AttackMove") then u.AttackMove(u.Location, 2) end end)
		elseif kind == "GuardBase" then
			local yard = army and Utils.Where(army.Player.GetActorsByType("nacnst"), function(y) return not y.IsDead end)[1]
			local cell = yard and yard.Location or (army and RA2.WP(army.Village)) or alive[1].Location
			Utils.Do(alive, function(u) if u.IsInWorld and u.HasProperty("AttackMove") then u.AttackMove(cell, 4) end end)
		elseif kind == "Hunt" then
			Utils.Do(alive, function(u)
				if u.HasProperty("Hunt") then u.Hunt() end
				IdleHunt(u)
			end)
		end
	end
	nextStep()
end

WaitIdle = function(units, timeout, fn)
	local waited = 0
	local check
	check = function()
		waited = waited + 2
		local busy = Utils.Any(RA2.Alive(units), function(u) return u.IsInWorld and not u.IsIdle end)
		if busy and waited < timeout then
			Trigger.AfterDelay(DateTime.Seconds(2), check)
			return
		end
		fn()
	end
	Trigger.AfterDelay(DateTime.Seconds(2), check)
end

FactoryFor = function(type)
	return SovietVehicles[type] and "naweap" or "nahand"
end

-- "Create Team": recruits the house's idle, unassigned units of the team's types; the AI builds the rest if it
-- has the factory for them.
CreateTeam = function(owner, types, onReady)
	local free = Utils.Where(owner.GetActors(), function(a)
		return not a.IsDead and a.IsInWorld and a.HasProperty("Move") and a.IsIdle and not Assigned[tostring(a)]
	end)
	local units = TakeFromPool(free, types)
	local have = { }
	Utils.Do(units, function(u)
		have[u.Type] = (have[u.Type] or 0) + 1
		Assigned[tostring(u)] = true
	end)
	local missing = { }
	Utils.Do(types, function(t)
		if (have[t] or 0) > 0 then have[t] = have[t] - 1 else missing[#missing + 1] = t end
	end)
	local buildable = Utils.Where(missing, function(t) return #owner.GetActorsByType(FactoryFor(t)) > 0 end)
	if #buildable == 0 then
		onReady(units)
		return
	end
	RA2.BuildTeam(owner, buildable, FactoryFor, function(built)
		Utils.Do(built, function(u) units[#units + 1] = u end)
		onReady(RA2.Alive(units))
	end, 240)
end

-- [AITriggerTypes]: the teams every Soviet base may build. Cond(army) is the original condition: "enemy owns"
-- counts the player's actors, "owner owns" the base's own house. Diff = enabled on Easy/Normal/Hard.
SetupAITeams = function()
	local playerOwns = function(t, n) return function() return #Allies.GetActorsByType(t) >= n end end
	local playerOwnsMore = function(t, n) return function() return #Allies.GetActorsByType(t) > n end end
	local selfOwns = function(t, n) return function(army) return #army.Player.GetActorsByType(t) >= n end end
	local all = { easy = true, normal = true, hard = true }
	local normalHard = { normal = true, hard = true }
	local hardOnly = { hard = true }
	local guard = { { "GuardBase" } }

	AITeams = {
		{ Name = "Spy Defenders", Units = { "dog", "dog", "dog", "dog", "dog", "dog", "dog", "dog" }, Weight = 70, Diff = all,
			Cond = playerOwns("spy", 1), Steps = guard, Defense = true, Max = 2 },
		{ Name = "Armor Defenders", Units = { "shk", "shk", "shk", "shk", "htnk", "dron", "dron" }, Weight = 50, Diff = all,
			Cond = playerOwns("gaweap", 1), Steps = guard, Defense = true, Max = 1 },
		{ Name = "Infantry Defenders", Units = { "e2", "e2", "e2", "e2", "deso", "shk", "flakt", "flakt" }, Weight = 50, Diff = all,
			Cond = playerOwns("gapile", 1), Steps = guard, Defense = true, Max = 1 },
		{ Name = "Rocketeer Defenders", Units = { "htk", "flakt", "flakt", "flakt" }, Weight = 50, Diff = all,
			Cond = playerOwns("jumpjet", 2), Steps = guard, Defense = true, Max = 1 },
		{ Name = "Harrier Defenders", Units = { "apoc", "htk", "htk" }, Weight = 50, Diff = all,
			Cond = playerOwns("orca", 1), Steps = guard, Defense = true, Max = 1 },
		{ Name = "Solar Refractor Defenders", Units = { "v3", "v3", "dron", "dron", "dron" }, Weight = 60, Diff = all,
			Cond = playerOwns("sref", 2), Steps = guard, Defense = true, Max = 1 },
		{ Name = "Hard Ass Defenders", Units = { "apoc", "apoc", "v3", "dron", "dron" }, Weight = 60, Diff = normalHard,
			Cond = selfOwns("natech", 1), Steps = guard, Defense = true, Max = 1 },
		{ Name = "Scout Team 1", Units = { "e2", "e2", "e2", "e2" }, Weight = 50, Diff = all,
			Cond = playerOwns("gacnst", 2), Steps = { { "Hunt" } }, Max = 4 },
		{ Name = "Assault Team 01", Units = { "e2", "e2", "e2", "e2", "e2", "dog", "dog", "shk", "flakt", "flakt" }, Weight = 50, Diff = all,
			Cond = selfOwns("tesla", 1), Steps = { { "Attack", { "Infantry", "Any" } } }, Max = 8 },
		{ Name = "Assault Team 02", Units = { "shk", "shk", "shk", "dron", "dron", "dron" }, Weight = 50, Diff = normalHard,
			Cond = function() return playerOwns("garefn", 2)() or playerOwns("cmin", 2)() end,
			Steps = { { "Attack", { "Harvester", "Vehicle", "Any" } } }, Max = 6 },
		{ Name = "Assault Team 03", Units = { "htnk", "htnk", "htnk", "v3", "v3", "htk" }, Weight = 50, Diff = normalHard,
			Cond = playerOwns("atesla", 3), Steps = { { "Patrol", 18 }, { "Attack", { "Defense", "Power", "Any" } } }, Max = 6 },
		{ Name = "Assault Team 04", Units = { "shk", "shk", "shk", "dron", "dron", "htk" }, Weight = 50, Diff = normalHard,
			Cond = playerOwns("gaweap", 2), Steps = { { "Attack", { "Vehicle", "Infantry", "Any" } } }, Max = 4 },
		{ Name = "Assault Team 05", Units = { "htk", "htnk", "htnk", "htnk", "htnk" }, Weight = 50, Diff = all,
			Cond = playerOwns("gatech", 1), Steps = { { "Attack", { "gaweap", "Factory", "Building", "Any" } } }, Max = 4 },
		{ Name = "Assault Team 06", Units = { "v3", "v3", "dron", "dron", "htk", "htk" }, Weight = 50, Diff = normalHard,
			Cond = playerOwns("gacnst", 1), Steps = { { "Attack", { "gacnst", "Power", "Building", "Any" } } }, Max = 5 },
		{ Name = "Assault Team 07", Units = { "apoc", "apoc", "deso", "deso", "deso" }, Weight = 50, Diff = normalHard,
			Cond = playerOwns("gaspysat", 1), Steps = { { "Patrol", 50 }, { "Attack", { "calab", "garefn", "Defense", "Vehicle", "Building", "Any" } } }, Max = 3 },
		{ Name = "Assault Team 08", Units = { "apoc", "apoc", "v3", "htk" }, Weight = 50, Diff = hardOnly,
			Cond = playerOwns("gaspysat", 1), Steps = { { "Attack", { "gacnst", "calab", "Defense", "Building", "Any" } } }, Max = 4 },
		{ Name = "Assault Team 09", Units = { "apoc", "apoc", "apoc", "apoc", "htnk", "htnk" }, Weight = 50, Diff = hardOnly,
			Cond = playerOwns("gaspysat", 1), Steps = { { "Patrol", 22 }, { "Attack", { "atesla", "Defense", "Vehicle", "Any" } } }, Max = 3 },
		{ Name = "Einstein Assualt Squad 1", Units = { "e2", "e2", "e2", "e2", "e2", "e2" }, Weight = 60, Diff = all,
			Cond = playerOwns("gaspysat", 1), Steps = EinsteinSquadSteps[1], Max = 3 },
		{ Name = "Einstein Assualt Squad 2", Units = { "htnk", "htnk", "htnk" }, Weight = 60, Diff = normalHard,
			Cond = selfOwns("narefn", 2), Steps = EinsteinSquadSteps[2], Max = 3 },
		{ Name = "Einstein Assualt Squad 3", Units = { "v3", "v3", "htnk", "htk" }, Weight = 60, Diff = normalHard,
			Cond = selfOwns("nalasr", 3), Steps = EinsteinSquadSteps[3], Max = 3 },
		{ Name = "Assault Team 16", Units = { "dron", "dron", "htnk", "htnk", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2" }, Weight = 50,
			Diff = all, Cond = playerOwnsMore("garefn", 2), Steps = { { "Attack", { "garefn", "Harvester", "Any" } } }, Max = 4 },
		{ Name = "Assault Team 17", Units = { "e2", "e2", "e2", "e2", "e2", "e2", "e2", "e2", "shk", "shk", "htnk", "htnk", "htnk", "htnk", "dron", "dron" },
			Weight = 50, Diff = all, Cond = playerOwns("mgtk", 3), Steps = { { "Attack", { "Vehicle", "Infantry", "Factory", "Any" } } }, Max = 3 },
		{ Name = "Assault Team 18", Units = { "htnk", "htnk", "htnk", "htnk", "htnk", "dron", "dron", "dron" }, Weight = 50, Diff = normalHard,
			Cond = playerOwnsMore("sref", 4), Steps = { { "Attack", { "Vehicle", "Harvester", "Factory", "Any" } } }, Max = 3 },
		{ Name = "Assault Engineers", Units = { "engineer", "engineer", "engineer", "engineer", "engineer", "htk" }, Weight = 40, Diff = normalHard,
			Cond = playerOwnsMore("gacnst", 1), Steps = { { "Capture", { "gacnst", "Factory", "Building" } } }, Max = 2 }
	}
end

-- "AI triggers begin": every TeamDelay seconds the base picks one of the eligible teams (weighted like the
-- original), recruits or builds it and sends it off. Each base keeps a few teams in the field at once.
StartAI = function(army)
	army.AIStarted = true
	army.Teams = { }
	local busy = false
	local live = function(filter)
		army.Teams = Utils.Where(army.Teams, function(t) return #RA2.Alive(t.Units) > 0 end)
		return #Utils.Where(army.Teams, filter)
	end
	local launch = function(team, done)
		CreateTeam(army.Player, team.Units, function(units)
			if done then done() end
			if #units == 0 then return end
			army.Teams[#army.Teams + 1] = { Name = team.Name, Units = units, Defense = team.Defense }
			AITeamsSent = AITeamsSent + 1
			RunScript(units, team.Steps, army)
		end)
	end
	local tick
	tick = function()
		Trigger.AfterDelay(DateTime.Seconds(TeamDelay[Difficulty]), tick)
		if busy or #army.Player.GetActorsByTypes({ "nahand", "naweap" }) == 0 then return end
		local defenses = live(function(t) return t.Defense end)
		local attacks = live(function(t) return not t.Defense end)
		local eligible = Utils.Where(AITeams, function(t)
			if not t.Diff[Difficulty] or not t.Cond(army) then return false end
			if live(function(l) return l.Name == t.Name end) >= t.Max then return false end
			if t.Defense then return defenses < MaxDefenseTeams end
			return attacks < MaxAttackTeams[Difficulty]
		end)
		local total = 0
		Utils.Do(eligible, function(t) total = total + t.Weight end)
		if total == 0 then return end
		local roll = Utils.RandomInteger(0, total)
		local team
		for _, t in ipairs(eligible) do
			roll = roll - t.Weight
			if roll < 0 then
				team = t
				break
			end
		end
		team = team or eligible[#eligible]
		busy = true
		launch(team, function() busy = false end)
	end
	Trigger.AfterDelay(DateTime.Seconds(5), tick)
end

-- [Einstein Asslt Sqd 1-3 Go], [Einstein Audio 1-3 Play], [Einstein Audio 4 Enable], [Entered by BG1-3]
SetupEinsteinSquads = function()
	EinsteinAudio = { }
	EinsteinSquadsSent = 0
	local squads = {
		{ Army = 1, Units = { "e2", "e2", "e2", "e2", "e2", "e2" }, Tag = "Einstein Audio 1 Play", Speech = "Mis_A10_Einstein1", Reveal = 42 },
		{ Army = 3, Units = { "htnk", "htnk", "htnk" }, Tag = "Einstein Audio 2 Play", Speech = "Mis_A10_Einstein2", Reveal = 41 },
		{ Army = 2, Units = { "v3", "v3", "htnk", "htk" }, Tag = "Einstein Audio 3 Play", Speech = "Mis_A10_Einstein3", Reveal = 43 }
	}
	local times = { Schedule.EinsteinSquad1, Schedule.EinsteinSquad2, Schedule.EinsteinSquad3 }

	local launch
	launch = function(i)
		local squad = squads[i]
		local army = Armies[squad.Army]
		EinsteinSquadsSent = i
		CreateTeam(army.Player, squad.Units, function(units)
			if #units > 0 then RunScript(units, EinsteinSquadSteps[i], army) end
		end)
		RA2.OnCellTag(squad.Tag, function()
			EinsteinAudio[i] = true
			RA2.Speech(squad.Speech)
			RA2.Reveal(squad.Reveal)
			RA2.Ping(squad.Reveal, HSLColor.Red)
			-- (Engine: adding a cell trigger while one fires crashes ActorMap.Tick, "Collection was modified".)
			if EinsteinAudio[2] and EinsteinAudio[3] then Trigger.AfterDelay(1, EnableEnteredByAudio) end
			-- The next squad needs this one's audio and its own time.
			if squads[i + 1] then
				local wait = math.max(0, times[i + 1] - math.floor(DateTime.GameTime / DateTime.Seconds(1)))
				Trigger.AfterDelay(math.max(1, DateTime.Seconds(wait)), function() launch(i + 1) end)
			end
		end, function(a) return a.Owner == army.Player end)
	end
	Trigger.AfterDelay(DateTime.Seconds(Schedule.EinsteinSquad1), function() launch(1) end)
end

EnableEnteredByAudio = function()
	if EnteredByEnabled then return end
	EnteredByEnabled = true
	RA2.OnCellTag("Entered by BG3", function()
		EinsteinAudio[4] = true
		RA2.Speech("Mis_A10_Einstein4")
		RA2.Ping(5, HSLColor.Red)
		RA2.Reveal(5)
	end, function(a) return Utils.Any(SovietPlayers, function(p) return a.Owner == p end) end)
end

-- [Apocalypse Created (timed)], [Apocalypse Created (SpySat)], [Apoc Sighted (timed)], [Apoc Sighted (SpySat)]
SetupApocalypse = function()
	Trigger.AfterDelay(DateTime.Seconds(Schedule.Apocalypse), function() ApocalypseSighting(false) end)
	RA2.OnOwned({ "gaspysat" }, function() ApocalypseSighting(true) end)
end

-- First Apocalypse Sighting: three Apocalypse tanks of BadGuy2 roll in from the north.
ApocalypseSighting = function(spySat)
	if ApocalypseTeam then return end
	local owner = Armies[2].Player
	ApocalypseTeam = Arrive(owner, { "apoc", "apoc", "apoc" }, 9, 27)
	RunScript(ApocalypseTeam, { { "Move", 27 }, { "Patrol", 15 },
		{ "Attack", { "atesla", "Defense", "gapowr", "Power", "Vehicle", "Any" } } })
	RA2.OnCellTag("Apoc Sighted (timed)", function()
		ApocSighted = true
		Camera.Position = RA2.WPos(27)
		RA2.Flash(RA2.Alive(ApocalypseTeam))
		if spySat then
			RA2.RadarMovie("a10_p02e.bik")
			RA2.Reveal(27)
		else
			RA2.Ping(27, HSLColor.Red)
			RA2.Speech("Unit_Eva_Apocalypse")
		end
	end, function(a) return a.Owner == owner end)
end

-- [Einstein Under Attk], [Build SpySat Audio Play], [Enable Purifier Audio], [Build Purifier Audio Play],
-- [Does Purifier Exist], [Reclaimed Refinery], [Crate at BM]
SetupHints = function()
	local warned = false
	Utils.Do(RA2.Tagged("Einstein Under Attk"), function(a)
		Trigger.OnDamaged(a, function(self, attacker)
			if warned or not attacker or attacker.IsDead or attacker.Owner == Einstein then return end
			warned = true
			RA2.Message("MISSION:All10c", HSLColor.Red)
		end)
	end)

	RA2.OnOwned({ "gatech" }, function()
		RA2.Speech("Mis_A10_EvaSpySat")
		SpySatHinted = true
		Trigger.AfterDelay(DateTime.Seconds(30), function()
			local check
			check = function()
				if #Allies.GetActorsByType("gaorep") > 0 then return end
				if Allies.Cash + Allies.Resources < 2000 then
					RA2.Speech("Mis_A10_EvaOrePurifier")
					PurifierHinted = true
					return
				end
				Trigger.AfterDelay(DateTime.Seconds(3), check)
			end
			check()
		end)
	end)

	-- The abandoned refinery: whoever of the player's units takes it (an Engineer) also finds a unit crate
	-- (the map's [CrateRules] UnitCrateType=CMIN: a Chrono Miner).
	Refinery = RA2.Tagged("Reclaimed Refinery")[1]
	local watchRefinery
	watchRefinery = function()
		if not Refinery or Refinery.IsDead then return end
		if Refinery.Owner ~= Allies then
			Trigger.AfterDelay(DateTime.Seconds(2), watchRefinery)
			return
		end
		RefineryReclaimed = true
		Actor.Create("crate.unit", true, { Owner = Neutral, Location = RA2.WP(63) })
		RA2.Sound("Bonus")
		RA2.Ping(63, HSLColor.Green)
	end
	watchRefinery()

	Actor.Create("crate", true, { Owner = Neutral, Location = RA2.WP(64) })
end

-- [Play Cold Wind Sounds]
SetupAmbience = function()
	Utils.Do({ 17, 45, 46, 47, 48, 98, 49 }, function(n) RA2.Ambient("_Amb_WindCold", n) end)
end

-- [Loss Einstein KIA], [Loss Captured by BG1-3], [Loss Player KIA], [_Loss (Game Over)]
SetupFailure = function()
	local lose = function()
		if Lost or SovietsDestroyed then return end
		Lost = true
		Trigger.AfterDelay(DateTime.Seconds(5), function()
			Allies.MarkFailedObjective(LabObjective)
		end)
	end
	local labLost = function()
		if Lost or SovietsDestroyed then return end
		Camera.Position = RA2.WPos(0)
		RA2.Speech("EVA_CriticalStrucureLost")
		lose()
	end

	Trigger.OnKilled(Lab, labLost)
	local watchLab
	watchLab = function()
		if Lab.IsDead or Lost then return end
		if Utils.Any(SovietPlayers, function(p) return Lab.Owner == p end) then
			LabCaptured = true
			labLost()
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(1), watchLab)
	end
	watchLab()

	local watchPlayer
	watchPlayer = function()
		if Lost then return end
		local alive = Utils.Where(Allies.GetActors(), function(a)
			return a.HasProperty("Health") and not a.IsDead and a.Type ~= "pdplane"
		end)
		if #alive == 0 then
			lose()
			return
		end
		Trigger.AfterDelay(DateTime.Seconds(2), watchPlayer)
	end
	watchPlayer()
end
