--[[
	Shared helpers for rv integration scenarios (see tests/integration/README.md).
	A scenario's test.lua defines RVTest.Setup() and RVTest.OnTick(tick) and must call
	RVTest.Pass(msg) or RVTest.Fail(msg) exactly once. Results go to lua.log, where
	run.sh looks for them. An engine crash ends the run without a verdict.
]]

RVTest = { Tick = 0, Done = false }

function RVTest.Log(msg)
	print("RVTEST LOG t=" .. RVTest.Tick .. " " .. msg)
end

function RVTest.Pass(msg)
	if RVTest.Done then return end
	RVTest.Done = true
	print("RVTEST PASS t=" .. RVTest.Tick .. " " .. (msg or ""))
end

function RVTest.Fail(msg)
	if RVTest.Done then return end
	RVTest.Done = true
	print("RVTEST FAIL t=" .. RVTest.Tick .. " " .. (msg or ""))
end

-- Note: Lua returns a new wrapper object for the same actor on every call; use tostring(actor)
-- (which includes the actor id) as a table key when tracking actors across ticks.
function RVTest.ActorsOfType(type)
	return Utils.Where(Map.ActorsInWorld, function(a) return a.Type == type and not a.IsDead end)
end

WorldLoaded = function()
	RVTest.Human = Player.GetPlayer("Multi0")
	RVTest.Enemy = Player.GetPlayer("Enemy")
	RVTest.EnemyAI = Player.GetPlayer("EnemyAI") -- ModularBot "vengeful"; idle unless given units
	print("RVTEST START")
	if RVTest.Setup then RVTest.Setup() end
end

Tick = function()
	RVTest.Tick = RVTest.Tick + 1
	if not RVTest.Done and RVTest.OnTick then RVTest.OnTick(RVTest.Tick) end
end
