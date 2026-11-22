--[[
	Test harness for campaign missions (see tests/campaign/run.sh). Loaded after the mission's own
	scripts: it wraps the mission's WorldLoaded/Tick, then calls the test's RVTest.Setup() and
	RVTest.OnTick(t). A test must call RVTest.Pass(msg) or RVTest.Fail(msg) exactly once.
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

-- Runs fn after `seconds` of game time; a Lua error inside fails the test with its message.
function RVTest.After(seconds, fn)
	Trigger.AfterDelay(DateTime.Seconds(seconds), function()
		if RVTest.Done then return end
		local ok, err = pcall(fn)
		if not ok then RVTest.Fail("error: " .. tostring(err)) end
	end)
end

-- Polls cond() every half second; calls fn when true, fails after timeout seconds.
function RVTest.WaitFor(what, timeout, cond, fn)
	local waited = 0
	local poll
	poll = function()
		if RVTest.Done then return end
		local ok, res = pcall(cond)
		if not ok then return RVTest.Fail("error waiting for " .. what .. ": " .. tostring(res)) end
		if res then
			RVTest.Log("ok: " .. what .. " after " .. waited .. "s")
			local ok2, err = pcall(fn)
			if not ok2 then RVTest.Fail("error: " .. tostring(err)) end
			return
		end
		waited = waited + 0.5
		if waited > timeout then return RVTest.Fail("timed out waiting for " .. what) end
		Trigger.AfterDelay(DateTime.Seconds(1) / 2, poll)
	end
	poll()
end

-- Centres the camera on pos and asks run.sh to grab the screen (within ~2 s of wall time, so
-- keep the scene unchanged for a few seconds, e.g. with RV_TEST_SPEED=default).
function RVTest.Screenshot(name, pos)
	if pos then Camera.Position = pos end
	print("RVTEST SHOT " .. name)
end

function RVTest.Expect(cond, msg)
	if not cond then RVTest.Fail("expected: " .. msg) end
	return cond
end

-- Puts a player unit on a cell tag's first cell, as if the player walked in.
function RVTest.EnterCellTag(trigger, owner, type)
	local cells = RA2Data.CellTags[trigger]
	if not cells then error("no cell tag " .. trigger) end
	return Actor.Create(type or "e1", true, { Owner = owner, Location = cells[1] })
end

local missionWorldLoaded = WorldLoaded
local missionTick = Tick

WorldLoaded = function()
	if missionWorldLoaded then missionWorldLoaded() end
	print("RVTEST START")
	if RVTest.Setup then
		local ok, err = pcall(RVTest.Setup)
		if not ok then RVTest.Fail("error in Setup: " .. tostring(err)) end
	end
end

Tick = function()
	if missionTick then missionTick() end
	RVTest.Tick = RVTest.Tick + 1
	if not RVTest.Done and RVTest.OnTick then RVTest.OnTick(RVTest.Tick) end
end
