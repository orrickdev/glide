--[[
M_GBeam.lua - beams glide with the creatures they join, for Baldur's Gate II: Enhanced Edition.

Beams (Agannazar's Scorcher, the beam of Call Lightning, and the beam kind drawn by CProjectileScorcher) are drawn by
the game from the caster's and the target's positions in the game.
This file draws an end that belongs to a creature (the start to the caster, the end to the
target) on that creature's body where M_Glide.lua draws it, at the game's own offset of the end from the creature;
while the creature walks, at the offset it had while it stood; an end without a creature glides after the game's
points; the pictures lie between the two drawn ends. Only the pictures move: the game's position values are never
changed.

Needs M_Glide.lua and follows its On/Off switch (EEex Options, tab "Glide"). Without M_Glide.lua, or while that switch
is Off, this file changes nothing: beams are drawn where the game draws them. Removing this file turns the gliding of
beams off; M_GFly.lua and M_GAura.lua work without it.

Built for: Baldur's Gate II: Enhanced Edition 2.7.3.0, with EEex, started through InfinityLoader. Without EEex
this file does nothing. On another game version it refuses to install; the error it raises names the reason.
After an error while the game runs, it stops and the game draws the pictures itself.

Install: copy this file into the game's override folder. Remove: delete it.
--]]

if GlideB_Installed then return end   -- already installed

local DEFAULT_MODE = "on"

local REQUIRED = {
	{"EEex_ReadU8", EEex_ReadU8}, {"EEex_ReadU16", EEex_ReadU16}, {"EEex_Read32", EEex_Read32},
	{"EEex_Write32", EEex_Write32}, {"EEex_ReadPtr", EEex_ReadPtr}, {"EEex_UDToPtr", EEex_UDToPtr},
	{"EEex_GameObject_Get", EEex_GameObject_Get}, {"EEex_Utility_GetMicroseconds", EEex_Utility_GetMicroseconds},
	{"EEex_DisableCodeProtection", EEex_DisableCodeProtection},
	{"EEex_EnableCodeProtection", EEex_EnableCodeProtection},
	{"EEex_HookBeforeRestoreWithLabels", EEex_HookBeforeRestoreWithLabels},
	{"EEex_FlattenTable", EEex_FlattenTable}, {"EEex_GenLuaCall", EEex_GenLuaCall},
	{"EEex_HookIntegrityWatchdogRegister", EEex_HookIntegrityWatchdogRegister},
	{"EEex_Malloc", EEex_Malloc}, {"EEex_GetImageBase", EEex_GetImageBase},
	{"EEex_ClearAssemblyLabel", EEex_ClearAssemblyLabel},
	{"EEex_PtrToUD", EEex_PtrToUD}, {"EEex_Sprite_GetInPortrait", EEex_Sprite_GetInPortrait},
}

local BUILT_FOR = "Beams are drawn by the game alone. M_GBeam.lua is built for BG2:EE 2.7.3.0 with EEex."

local function refuse(reason)
	error("[GlideB] not installed: " .. reason
		.. ". " .. BUILT_FOR, 0)
end

local missing = nil
for _, required in ipairs(REQUIRED) do
	if required[2] == nil then missing = required[1]; break end
end
if missing ~= nil then
	if not EEex_Active then return end
	refuse("EEex function " .. missing .. " not found")
end

-- From Baldur.exe 2.7.3.0.
local HOOK_FRAME = {name = "CGameArea::Render where its ways to drawing the area meet", address = 0x1401893D2, bytes = {0x41, 0x0F, 0xB7, 0x86, 0xAC, 0x0F, 0x00, 0x00}}
local HOOK_NEWSCORCHER = {name = "CProjectileNewScorcher::Render, top of the loop over the beam's pictures", address = 0x140234677, bytes = {0x41, 0x8B, 0xC1, 0x4C, 0x8B, 0x6B, 0x18}}
local HOOK_SCORCHER = {name = "CProjectileScorcher::Render, top of the loop over the beam's pictures", address = 0x140234B77, bytes = {0x41, 0x8B, 0xC1, 0x4C, 0x8B, 0x6F, 0x18}}
local CODE_CHECKS = {
	{name = "CGameArea::Render after its first 6 bytes, up to the frame hook", address = 0x140189366, length = 108, sum = 1961081763},
	{name = "CGameArea::Render after the frame hook, up to 0x140189452", address = 0x1401893DA, length = 120, sum = 707445417},
	{name = "CProjectileNewScorcher::Render after its first 5 bytes", address = 0x140234525, length = 1271, sum = 2425705918},
	{name = "CProjectileScorcher::Render after its first 5 bytes", address = 0x140234A25, length = 1315, sum = 2381825012},
	{name = "CProjectileNewScorcher::AIUpdate", address = 0x1402298A0, length = 836, sum = 3980044019},
	{name = "CProjectileScorcher::AIUpdate", address = 0x140229BF0, length = 652, sum = 3221987324},
}

-- The game code above is checked byte for byte (hook sites) or by a checksum; on any difference: refuse.
local CHECK_BASE, CHECK_MODULUS = 257, 4294967291

local function bytesMatch(address, bytes)
	for i, byte in ipairs(bytes) do
		if EEex_ReadU8(address + i - 1) ~= byte then return false end
	end
	return true
end

local function checksum(address, length)
	local sum = 0
	for offset = 0, length - 1 do
		sum = (sum * CHECK_BASE + EEex_ReadU8(address + offset)) % CHECK_MODULUS
	end
	return sum
end

-- The game executable is identified by its header before any other byte of the game is read. Baldur.exe 2.7.3.0
-- is loaded at 0x140000000; only when EEex_GetImageBase gives that address are the header bytes below read there.
local IMAGE_BASE = 0x140000000
local IMAGE_HEADER = {
	{name = "DOS signature", offset = 0x0, bytes = {0x4D, 0x5A}},
	{name = "offset of the PE header", offset = 0x3C, bytes = {0x48, 0x01, 0x00, 0x00}},
	{name = "PE signature", offset = 0x148, bytes = {0x50, 0x45, 0x00, 0x00}},
	{name = "time stamp", offset = 0x150, bytes = {0x3D, 0xD7, 0x18, 0x6A}},
	{name = "size of image", offset = 0x198, bytes = {0x00, 0x20, 0x53, 0x03}},
}

local function buildProblem()
	local ok, base = pcall(EEex_GetImageBase)
	if not ok then return "EEex_GetImageBase failed" end
	if base ~= IMAGE_BASE then return "the game is not loaded at 0x140000000, as Baldur.exe 2.7.3.0 is" end
	for _, field in ipairs(IMAGE_HEADER) do
		if not bytesMatch(IMAGE_BASE + field.offset, field.bytes) then
			return "the " .. field.name .. " in the game executable's header is not that of Baldur.exe 2.7.3.0"
		end
	end
	return nil
end

local function gameProblem()
	local wrongBuild = buildProblem()
	if wrongBuild ~= nil then return wrongBuild end
	for _, site in ipairs({HOOK_FRAME, HOOK_NEWSCORCHER, HOOK_SCORCHER}) do
		if not bytesMatch(site.address, site.bytes) then return "the code at " .. site.name .. " is not as expected" end
	end
	for _, check in ipairs(CODE_CHECKS) do
		if checksum(check.address, check.length) ~= check.sum then return "the code of " .. check.name .. " is not as expected" end
	end
	return nil
end

local problem = gameProblem()
if problem ~= nil then refuse(problem) end

-- Fields read from the game's objects
local OBJ_POS_X, OBJ_POS_Y = 0xC, 0x10                      -- CGameObject: m_pos
local OBJ_AREA, OBJ_ID = 0x18, 0x48                          -- CGameObject: area pointer, object id
local PRO_SOURCE_ID = 0x68                -- id of the object the projectile comes from (a beam's caster)
local PRO_TARGET_ID = 0x6C                -- id of the creature the beam ends at, NO_TARGET if none
local PRO_TARGET_X, PRO_TARGET_Y = 0xF8, 0xFC                -- the beam's end point
local CHITIN_GAME = 0x1090                -- CBaldurChitin: the game (CInfGame)
local GAME_TIME_STOP, GAME_TIME_STOP_CASTER = 0x9690, 0x9694
local NO_TARGET = -1
local SIGN_32, RANGE_32 = 0x80000000, 0x100000000

-- Beams: CProjectileNewScorcher (Agannazar's Scorcher, kind 108; the beam of Call Lightning) and CProjectileScorcher
-- (kind 190). Render draws COUNT pictures, number i at m_pos + i / COUNT of the way to the target point, each from
-- its own copy at LOCAL_X, LOCAL_Y; the beam runs from its caster PRO_SOURCE_ID to its target PRO_TARGET_ID.
local BEAM = {
	COUNT = {newscorcher = 0x3B8, scorcher = 0x3B9},   -- byte: how many pictures the beam is drawn with
	-- life: AIUpdate removes the beam when it finds this 0 and otherwise counts it down first
	LIFE = {newscorcher = 0x184, scorcher = 0x3B8},
	LIFE_IS_WORD = {newscorcher = true, scorcher = false},
	LOCAL_X = -0x39, LOCAL_Y = -0x35,                   -- the Render functions' copy of the drawn point, from rbp
	TELEPORT_PX = 64,     -- an end that moves further at once is shown there at once
	SETTLE_US = 200000,   -- a creature whose position has not changed for this long (game time), with an update of the
	                      -- beam after its last move, stands: the end's offset from it is then the game's own
	MAX_HAND = 64,        -- an end further than this from its creature is not drawn on the creature
}
-- Drawn bodies (M_Glide.lua): this file wraps the global Glide_Hook_OnRender and keeps each body's shift for the
-- current screen frame. For a beam drawn before its creature's body, the shift is worked out on a scratch copy of
-- the two numbers and the body drawn later in the frame gets the same shift.
local BODY = {
	LOCAL_X = -0x70, LOCAL_Y = -0x6C,   -- CGameSprite::Render's copy of the drawn position (M_Glide.lua's LOCAL_X/Y)
	SCRATCH_BASE = 0x10000000,          -- the value both numbers of the scratch copy start from
	SCRATCH_SIZE = 8,
	DWORD = 4,
}

-- Timing
local START_GAP_US = 66667                -- two game ticks at 30 a second: the first guess of the gap between moves
local MAX_GAP_US = 200000                 -- a longer wait between moves is a stop, not a gap
local GAP_HISTORY = 2
local OUTLIER_FACTOR = 1.5                -- two gaps further apart than this are not averaged
local LAST_JUMP_US = 42000                -- the longest glide to a beam's last point
local LAST_PART = 0.5                     -- part of an update gap for the glide to a beam's last point (updateDeadline)
local LAST_FRAMES = 2
local MAX_FRAME_US = 100000               -- a longer frame counts as this long (after loading or a menu)
local GONE_US = 150000                    -- a beam not drawn for this long (game time) starts afresh
local FORGET_US = 3000000                 -- states not drawn for this long are dropped
local SWEEP_US = 1000000

local otherMode = "off"         -- the mode in use; the first screen frame sets it
local stopped = true            -- until the offsets are checked, and after an error
local offsetsChecked = false

local function readInt(address)
	local value = EEex_Read32(address)
	if value >= SIGN_32 then value = value - RANGE_32 end
	return value
end

local function round(value)
	return math.floor(value + 0.5)
end

-- Clocks. One clock reading per screen frame, taken by the frame hook. runClock stops while the game is
-- paused; stopClock also stops during Time Stop.
local frameNow = nil
local frameSerial = 0
local runClock, stopClock = 0, 0
local timeStop, timeStopCaster = 0, NO_TARGET
local framePaused = false
local frameUs = 0         -- length of the last frame
local sweepStart = nil

local others = {}        -- one per beam, keyed by the object's address
local bodies = {}        -- one per creature, keyed by object id: the shift its body is drawn with in the frame "frame"
local hands = {}         -- one per beam, keyed by the object's address: each end's creature and offset from it
local innerBody = nil    -- the body routine this file wrapped (M_Glide.lua's, or a routine that wraps it)
local wrappedBody        -- this file's routine put in its place
local bodyScratch = nil  -- the scratch copy for working out a body's shift before the body is drawn

local function readPaused()
	return EngineGlobals.g_pBaldurChitin.m_pEngineWorld.m_bPaused ~= 0
end

local function readTimeStop()
	local chitin = EEex_UDToPtr(EngineGlobals.g_pBaldurChitin)
	local game = EEex_ReadPtr(chitin + CHITIN_GAME)
	if game == 0 then return 0, NO_TARGET end
	return readInt(game + GAME_TIME_STOP), readInt(game + GAME_TIME_STOP_CASTER)
end

local function setOtherMode(wanted)
	otherMode = wanted
	others = {}
end

local function sweep(now)
	for pointer, s in pairs(others) do
		if now - s.seenAt > FORGET_US then others[pointer] = nil end
	end
	for id, rec in pairs(bodies) do
		if now - rec.seenAt > FORGET_US then bodies[id] = nil end
	end
	for pointer, h in pairs(hands) do
		if now - h.seenAt > FORGET_US then hands[pointer] = nil end
	end
end

-- M_Glide.lua's On/Off switch, looked up in every frame: Glide_Installed first, then Glide_IsEnabled.
local function glideOn()
	return Glide_Installed == true and type(Glide_IsEnabled) == "function" and Glide_IsEnabled() == true
end

local function beginFrame()
	local now = EEex_Utility_GetMicroseconds()
	local dt = 0
	if frameNow ~= nil then dt = math.min(math.max(now - frameNow, 0), MAX_FRAME_US) end
	frameNow = now
	frameUs = dt
	frameSerial = frameSerial + 1
	local readable, paused = pcall(readPaused)
	if not readable then paused = false end
	framePaused = paused
	local ok, value, caster = pcall(readTimeStop)
	if ok then timeStop, timeStopCaster = value, caster else timeStop, timeStopCaster = 0, NO_TARGET end
	if not paused then
		runClock = runClock + dt
		if timeStop == 0 then stopClock = stopClock + dt end
	end
	local wanted = DEFAULT_MODE
	if not glideOn() then wanted = "off" end            -- no M_Glide.lua, or its switch Off: where the game draws
	if wanted ~= otherMode then setOtherMode(wanted) end
	if sweepStart == nil then
		sweepStart = now
	elseif now - sweepStart >= SWEEP_US then
		sweep(now)
		sweepStart = now
	end
end

-- Path of a picture: path[1] is where its glide starts; every later point is reached at its time "arrive",
-- leaving the point before it at its time "leave". Every point the game gave stays on the path.
local function pathPoint(s, t)
	local path = s.path
	while path[2] ~= nil and path[2].arrive <= t do table.remove(path, 1) end
	local from, to = path[1], path[2]
	if to == nil or t <= to.leave then return from.x, from.y, false end
	local f = (t - to.leave) / (to.arrive - to.leave)
	return from.x + f * (to.x - from.x), from.y + f * (to.y - from.y), true
end

local function distance(a, b)
	local dx, dy = b.x - a.x, b.y - a.y
	return math.sqrt(dx * dx + dy * dy)
end

-- Add the game's new position (x, y) to the path. From where the picture is at time t, it then goes through
-- the rest of the path at one speed, arriving at deadline.
local function addToPath(s, t, x, y, direction, deadline)
	local fromX, fromY = pathPoint(s, t)
	local path = s.path
	path[1] = {x = fromX, y = fromY}
	path[#path + 1] = {x = x, y = y, direction = direction}
	local total = 0
	for i = 2, #path do total = total + distance(path[i - 1], path[i]) end
	local reached, leave = 0, t
	for i = 2, #path do
		reached = reached + distance(path[i - 1], path[i])
		local arrive = deadline
		if total > 0 then arrive = t + (deadline - t) * reached / total end
		path[i].leave, path[i].arrive = leave, arrive
		leave = arrive
	end
end

-- Mean of the last two gaps; when one is more than OUTLIER_FACTOR times the other, the shorter one.
local function glideDuration(gaps)
	if gaps[1] == nil then return START_GAP_US end
	if gaps[2] == nil then return gaps[1] end
	local short, long = math.min(gaps[1], gaps[2]), math.max(gaps[1], gaps[2])
	if long > short * OUTLIER_FACTOR then return short end
	return (short + long) / 2
end

local function fail()
	stopped = true
end

-- Run at the first frame hook after each game start that finds a party member with an area in the first portrait
-- place: whether the offsets OBJ_ID, OBJ_POS_X, OBJ_POS_Y and OBJ_AREA give what EEex gives by name. Only then
-- does the file start; if not, it says so.
local function offsetsMatch(sprite)
	local address, position = EEex_UDToPtr(sprite), sprite.m_pos
	return (readInt(address + OBJ_ID) - sprite.m_id) % RANGE_32 == 0
		and readInt(address + OBJ_POS_X) == position.x and readInt(address + OBJ_POS_Y) == position.y
		and EEex_ReadPtr(address + OBJ_AREA) == EEex_UDToPtr(sprite.m_pArea)
end

local function checkOffsets()
	local sprite = EEex_Sprite_GetInPortrait(0)
	if sprite == nil or sprite.m_pArea == nil then return end
	offsetsChecked = true
	local ok, same = pcall(offsetsMatch, sprite)
	if ok and same then
		stopped = false
	else
		pcall(Infinity_DisplayString, "[GlideB] switched off: a creature's id, position or area is not where this file reads it. " .. BUILT_FOR)
	end
end

-- Moves an object's own clock to this frame and returns it. With frozenByTimeStop, the clock stands during Time
-- Stop unless the object's id is the Time Stop caster's; it also stands while the game is paused. A gap in which
-- the clock stood is marked held.
local function advanceClock(s, id, frozenByTimeStop)
	local stops = frozenByTimeStop and not (timeStop ~= 0 and id == timeStopCaster)
	s.t = s.t + (stops and (stopClock - s.seenStop) or (runClock - s.seenRun))
	local held = framePaused or (stops and timeStop ~= 0)
	if held then s.heldSinceJump = true end
	s.seenRun, s.seenStop, s.seenFrame, s.seenAt = runClock, stopClock, frameSerial, frameNow
	return s.t, held
end

local function addToLocal(address, delta)
	if delta ~= 0 then EEex_Write32(address, readInt(address) + delta) end
end

-- A change of the game's position at time t: the gap since the last change is kept, unless the object was held
-- (pause, Time Stop) in it.
local function recordChange(holder, t)
	if holder.lastChange ~= nil and not holder.heldSinceJump then
		local gap = t - holder.lastChange
		if gap > 0 and gap <= MAX_GAP_US then
			table.insert(holder.gaps, 1, gap)
			holder.gaps[GAP_HISTORY + 1] = nil
		end
	end
	holder.lastChange, holder.heldSinceJump = t, false
end

-- A point the game moves in steps (an end of a beam), drawn one step behind: at every step it
-- glides from where it is drawn through the game's points.
local function newTrack(x, y)
	return {path = {{x = x, y = y}}, gaps = {}, lastChange = nil, heldSinceJump = false, realX = x, realY = y}
end

-- The game moved a track's point to (x, y) at time t. A move longer than limit is shown at once. lastPart: the
-- glide takes at most this part of a gap and at most LAST_JUMP_US.
local function moveTrack(track, t, x, y, limit, lastPart)
	recordChange(track, t)
	local dx, dy = x - track.realX, y - track.realY
	track.realX, track.realY = x, y
	if dx * dx + dy * dy > limit * limit then
		track.path = {{x = x, y = y}}
		return
	end
	local duration = glideDuration(track.gaps)
	if lastPart ~= nil then duration = math.min(duration * lastPart, LAST_JUMP_US) end
	addToPath(track, t, x, y, nil, t + duration)
end

-- The rest of the path is retimed from where the point is now to arrive at the game's point by deadline, if it
-- would arrive later.
local function finishBy(track, t, deadline)
	local path = track.path
	local last = path[#path]
	if last.arrive == nil or last.arrive <= deadline then return end
	local fromX, fromY = pathPoint(track, t)
	path = track.path
	path[1] = {x = fromX, y = fromY}
	local total = 0
	for i = 2, #path do total = total + distance(path[i - 1], path[i]) end
	local reached, leave = 0, t
	for i = 2, #path do
		reached = reached + distance(path[i - 1], path[i])
		local arrive = math.max(deadline, t)
		if total > 0 then arrive = t + (arrive - t) * reached / total end
		path[i].leave, path[i].arrive = leave, arrive
		leave = arrive
	end
end

-- The object's updates, seen through a value the game changes at every update (a life counter): their gap (held
-- gaps not kept) gives the deadline of the last glide (updateDeadline).
local function watchUpdates(s, t, held, mark)
	local ticker = s.ticker
	if ticker == nil then
		s.ticker = {gaps = {}, lastChange = nil, heldSinceJump = false, mark = mark}
		return
	end
	if held then ticker.heldSinceJump = true end
	if mark ~= ticker.mark then
		ticker.mark = mark
		recordChange(ticker, t)
	end
end

-- The end of the last glide: the latest update plus the larger of LAST_PART of an update gap and the gap less
-- LAST_FRAMES frames, at most LAST_JUMP_US.
local function updateDeadline(s, t)
	local ticker = s.ticker
	local gap = glideDuration(ticker.gaps)
	return (ticker.lastChange or t) + math.min(math.max(gap * LAST_PART, gap - LAST_FRAMES * frameUs), LAST_JUMP_US)
end

-- The state of a beam, made afresh for a new or reused object. With checkFrame, a second draw of the object in
-- this frame starts a new frame. Returns the state.
local function otherState(pointer, checkFrame)
	local id = readInt(pointer + OBJ_ID)
	local s = others[pointer]
	if frameNow == nil or (checkFrame and s ~= nil and s.seenFrame == frameSerial) then
		beginFrame()
		s = others[pointer]
	end
	if s ~= nil and (s.id ~= id or runClock - s.seenRun > GONE_US) then s = nil end
	if s ~= nil then return s end
	s = {pointer = pointer, id = id, t = 0, seenRun = runClock, seenStop = stopClock, seenFrame = -1, seenAt = frameNow,
		gaps = {}, lastChange = nil, heldSinceJump = false}
	others[pointer] = s
	return s
end

-- The body routine put in the place of Glide_Hook_OnRender (see BODY). In mode "off" and after a stop it only calls
-- the routine it wraps. Otherwise a body whose shift is known for this frame gets that shift; any other body is drawn
-- by the wrapped routine, and the shift it was given is kept for this frame.
local function bodyBefore(sprite, framePointer)
	-- local id = sprite.m_id
	local id = EEex_Read32(EEex_UDToPtr(sprite) + OBJ_ID)
	local rec = bodies[id]
	local x, y = framePointer + BODY.LOCAL_X, framePointer + BODY.LOCAL_Y
	if rec ~= nil and rec.frame == frameSerial then
		addToLocal(x, rec.dx)
		addToLocal(y, rec.dy)
		return true
	end
	return false, EEex_Read32(x), EEex_Read32(y), id
end

-- The position (rec.x, rec.y) is left out here and read by bodyNow when it is asked for.
local function bodyAfter(framePointer, beforeX, beforeY, id)
	local rec = bodies[id]
	if rec == nil then
		rec = {}
		bodies[id] = rec
	end
	rec.frame, rec.seenAt, rec.x = frameSerial, frameNow, nil
	rec.dx = EEex_Read32(framePointer + BODY.LOCAL_X) - beforeX
	rec.dy = EEex_Read32(framePointer + BODY.LOCAL_Y) - beforeY
end

wrappedBody = function(sprite, framePointer)
	local inner = innerBody
	if stopped or otherMode ~= "on" or frameNow == nil then return inner(sprite, framePointer) end
	local ok, applied, beforeX, beforeY, id = pcall(bodyBefore, sprite, framePointer)
	if not ok then
		fail()
		return inner(sprite, framePointer)
	end
	if applied then return end
	inner(sprite, framePointer)                -- the wrapped routine
	local okAfter = pcall(bodyAfter, framePointer, beforeX, beforeY, id)
	if not okAfter then fail() end
end

-- Puts wrappedBody in the place of Glide_Hook_OnRender, once.
local function tryWrap()
	if innerBody ~= nil or Glide_Installed ~= true then return end
	local routine = Glide_Hook_OnRender
	if type(routine) ~= "function" then return end
	innerBody = routine
	Glide_Hook_OnRender = wrappedBody
end

-- The address of creature id if it is a creature in the area at address area, else nil.
local function creatureAt(id, area)
	if id == NO_TARGET then return nil end
	local object = EEex_GameObject_Get(id)
	if object == nil or (CGameObjectType ~= nil and object.m_objectType ~= CGameObjectType.SPRITE) then return nil end
	local pointer = EEex_UDToPtr(object)
	if EEex_ReadPtr(pointer + OBJ_AREA) ~= area then return nil end
	return pointer
end

-- The record of creature id (at pointer) for this frame: rec.x, rec.y its position and rec.dx, rec.dy the shift its
-- body is drawn with. A body not drawn yet in this frame gets its shift now, from the wrapped routine on the scratch
-- copy. Without M_Glide.lua the body is drawn at the creature's position. nil if the shift cannot be had.
local function bodyNow(id, pointer)
	local rec = bodies[id]
	if rec == nil or rec.frame ~= frameSerial then
		if innerBody == nil then
			return {dx = 0, dy = 0, x = readInt(pointer + OBJ_POS_X), y = readInt(pointer + OBJ_POS_Y)}
		end
		EEex_Write32(bodyScratch, BODY.SCRATCH_BASE)
		EEex_Write32(bodyScratch + BODY.DWORD, BODY.SCRATCH_BASE)
		wrappedBody(EEex_PtrToUD(pointer, "CGameSprite"), bodyScratch - BODY.LOCAL_X)
		rec = bodies[id]
		if rec == nil or rec.frame ~= frameSerial then return nil end
	end
	if rec.x == nil then rec.x, rec.y = readInt(pointer + OBJ_POS_X), readInt(pointer + OBJ_POS_Y) end
	return rec
end

-- The beam's life counter; it goes down by one at every update of the beam.
local function beamLife(kind, pointer)
	if BEAM.LIFE_IS_WORD[kind] then return EEex_ReadU16(pointer + BEAM.LIFE[kind]) end
	return EEex_ReadU8(pointer + BEAM.LIFE[kind])
end

-- One end of a beam: its creature id and its offset from the creature. While the creature stands (BEAM.SETTLE_US)
-- the offset is the game's own; once it moves, the last offset that two updates in a row gave while it stood is
-- kept; at the beam's first frame, the game's.
local function learnEnd(h, key, id, gameX, gameY, area)
	local pointer = creatureAt(id, area)
	if pointer == nil then
		h[key] = nil
		return
	end
	local x, y = readInt(pointer + OBJ_POS_X), readInt(pointer + OBJ_POS_Y)
	local offX, offY = gameX - x, gameY - y
	local e = h[key]
	if e == nil or e.id ~= id then
		h[key] = {id = id, pointer = pointer, x = x, y = y, movedAt = runClock, offX = offX, offY = offY, keptX = offX,
			keptY = offY}
		return
	end
	e.pointer = pointer
	if x ~= e.x or y ~= e.y then
		e.x, e.y, e.movedAt = x, y, runClock
		e.offX, e.offY = e.keptX, e.keptY
	elseif runClock - e.movedAt >= BEAM.SETTLE_US and h.updatedAt > e.movedAt then
		e.offX, e.offY = offX, offY
		if h.updatedAt ~= e.sampledAt then
			if offX == e.sampleX and offY == e.sampleY then e.keptX, e.keptY = offX, offY end
			e.sampledAt, e.sampleX, e.sampleY = h.updatedAt, offX, offY
		end
	end
end

-- Once per frame for a beam, in both modes: its ends' creatures and offsets.
local function learnHands(kind, pointer)
	local id, life = readInt(pointer + OBJ_ID), beamLife(kind, pointer)
	local h = hands[pointer]
	if h == nil or h.id ~= id then
		h = {id = id, life = life, updatedAt = runClock}
		hands[pointer] = h
	elseif life ~= h.life then
		h.life, h.updatedAt = life, runClock
	end
	h.seenAt = frameNow
	local area = EEex_ReadPtr(pointer + OBJ_AREA)
	learnEnd(h, "start", readInt(pointer + PRO_SOURCE_ID), readInt(pointer + OBJ_POS_X), readInt(pointer + OBJ_POS_Y), area)
	learnEnd(h, "finish", readInt(pointer + PRO_TARGET_ID), readInt(pointer + PRO_TARGET_X), readInt(pointer + PRO_TARGET_Y),
		area)
	return h
end

-- Where an end is drawn in this frame: on its creature's drawn body plus the end's offset, or, for an end without a
-- creature, where its track glides. An end that leaves its creature glides from its last drawn point to the game's.
local function endPoint(track, e, t)
	if e ~= nil and e.offX * e.offX + e.offY * e.offY <= BEAM.MAX_HAND * BEAM.MAX_HAND then
		local rec = bodyNow(e.id, e.pointer)
		if rec ~= nil then
			track.tiedX, track.tiedY = rec.x + rec.dx + e.offX, rec.y + rec.dy + e.offY
			return track.tiedX, track.tiedY
		end
	end
	if track.tiedX ~= nil then
		track.path = {{x = track.tiedX, y = track.tiedY}}
		track.tiedX, track.tiedY = nil, nil
		addToPath(track, t, track.realX, track.realY, nil, t + glideDuration(track.gaps))
	end
	return pathPoint(track, t)
end

-- Once per frame for a beam: how far its two drawn ends are from the game's (start: m_pos, end: the target point).
local function beamFrame(kind, pointer, s, h)
	local t, held = advanceClock(s, s.id, true)   -- frozen by Time Stop
	local startX, startY = readInt(pointer + OBJ_POS_X), readInt(pointer + OBJ_POS_Y)
	local endX, endY = readInt(pointer + PRO_TARGET_X), readInt(pointer + PRO_TARGET_Y)
	if s.start == nil then
		s.start, s.finish = newTrack(startX, startY), newTrack(endX, endY)
	else
		if held then s.start.heldSinceJump, s.finish.heldSinceJump = true, true end
		if startX ~= s.start.realX or startY ~= s.start.realY then
			moveTrack(s.start, t, startX, startY, BEAM.TELEPORT_PX, nil)
		end
		if endX ~= s.finish.realX or endY ~= s.finish.realY then
			moveTrack(s.finish, t, endX, endY, BEAM.TELEPORT_PX, nil)
		end
	end
	local life = beamLife(kind, pointer)
	watchUpdates(s, t, held, life)                  -- the life counter goes down by one at every update
	if life == 0 then                               -- the next update removes the beam
		local deadline = updateDeadline(s, t)
		finishBy(s.start, t, deadline)
		finishBy(s.finish, t, deadline)
	end
	local drawStartX, drawStartY = endPoint(s.start, h.start, t)
	local drawEndX, drawEndY = endPoint(s.finish, h.finish, t)
	s.startDX, s.startDY = drawStartX - startX, drawStartY - startY
	s.endDX, s.endDY = drawEndX - endX, drawEndY - endY
end

-- Beam hooks: picture number index of the beam is about to be drawn at the copy at framePointer + BEAM.LOCAL_X/Y.
-- Picture i is moved by i / count of the way from the start's shift to the end's.
local function beamPart(kind, pointer, framePointer, index)
	local localX, localY = framePointer + BEAM.LOCAL_X, framePointer + BEAM.LOCAL_Y
	local realX, realY = readInt(localX), readInt(localY)
	local count = EEex_ReadU8(pointer + BEAM.COUNT[kind])
	if stopped then
		return
	end
	local s = others[pointer]
	if index == 0 or s == nil or s.seenFrame ~= frameSerial then
		s = otherState(pointer, true)
		tryWrap()
		local h = learnHands(kind, pointer)
		if otherMode == "on" then
			beamFrame(kind, pointer, s, h)
		else
			advanceClock(s, s.id, true)
			s.start = nil
		end
	end
	local drawX, drawY = realX, realY
	if otherMode == "on" and count > 0 then
		local part = index / count
		drawX = realX + round(s.startDX + part * (s.endDX - s.startDX))
		drawY = realY + round(s.startDY + part * (s.endDY - s.startDY))
		addToLocal(localX, drawX - realX)
		addToLocal(localY, drawY - realY)
	end
end

-- The routines the hooks call. Errors are caught here: the game then draws the beams itself, and nothing is
-- written to the log.
function GlideB_Hook_Frame()
	if not offsetsChecked then pcall(checkOffsets) end
	if stopped then return end
	local ok = pcall(beginFrame)
	if not ok then fail() end
end

function GlideB_Hook_NewScorcher(pointer, framePointer, index)
	local ok = pcall(beamPart, "newscorcher", pointer, framePointer, index)
	if not ok then fail() end
end

function GlideB_Hook_Scorcher(pointer, framePointer, index)
	local ok = pcall(beamPart, "scorcher", pointer, framePointer, index)
	if not ok then fail() end
end

-- The hooks. Each runs before the instructions it replaces; EEex then runs those instructions and returns to the game.
-- Shadow space 80 = 32 for four kept registers + 48 for a Lua call with up to two arguments; 104 = 48 for six kept
-- registers + 56 for a Lua call with three arguments.

bodyScratch = EEex_Malloc(BODY.SCRATCH_SIZE)

EEex_DisableCodeProtection()

-- The hook statements below run inside one function called with pcall; code protection is switched on again
-- even when one of them raises an error, and that error is then raised again.
local hooked, hookFailure = pcall(function()

-- CGameArea::Render, where its two ways to drawing the area meet: once per screen frame in which the area is drawn,
-- before any creature or beam of it is drawn. Takes the frame's clock reading. Kept: rcx, rdx, r8, r9.
-- Shadow space 80.
EEex_HookBeforeRestoreWithLabels(HOOK_FRAME.address, 0, #HOOK_FRAME.bytes, #HOOK_FRAME.bytes, {
	{"hook_integrity_watchdog_ignore_registers", {
		EEex_HookIntegrityWatchdogRegister.RAX, EEex_HookIntegrityWatchdogRegister.R10,
		EEex_HookIntegrityWatchdogRegister.R11,
	}}},
	EEex_FlattenTable({
		{[[
			#MAKE_SHADOW_SPACE(80)
			mov qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-8)], rcx
			mov qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-16)], rdx
			mov qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-24)], r8
			mov qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-32)], r9
		]]},
		EEex_GenLuaCall("GlideB_Hook_Frame", {["args"] = {}}),
		{[[
			call_error:
			mov r9, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-32)]
			mov r8, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-24)]
			mov rdx, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-16)]
			mov rcx, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-8)]
			#DESTROY_SHADOW_SPACE
		]]},
	})
)

-- The two beam Render functions, top of the loop over the beam's pictures: objectRegister holds the beam, r12b the
-- picture's number, [rbp-39h] and [rbp-35h] the drawn point. Kept: rcx, rdx, r8, r9, r10, r11. Shadow space 104.
local function beamHook(site, objectRegister, luaName)
	EEex_HookBeforeRestoreWithLabels(site.address, 0, #site.bytes, #site.bytes, {
		{"hook_integrity_watchdog_ignore_registers", {
			EEex_HookIntegrityWatchdogRegister.RAX, EEex_HookIntegrityWatchdogRegister.R9,
		}}},
		EEex_FlattenTable({
			{[[
				#MAKE_SHADOW_SPACE(104)
				mov qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-8)], rcx
				mov qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-16)], rdx
				mov qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-24)], r8
				mov qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-32)], r9
				mov qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-40)], r10
				mov qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-48)], r11
			]]},
			EEex_GenLuaCall(luaName, {
				["args"] = {
					function(rspOffset) return {"mov qword ptr ss:[rsp+#$(1)], " .. objectRegister .. " #ENDL", {rspOffset}} end,
					function(rspOffset) return {"mov qword ptr ss:[rsp+#$(1)], rbp #ENDL", {rspOffset}} end,
					function(rspOffset) return {[[
						movzx eax, r12b #ENDL
						mov qword ptr ss:[rsp+#$(1)], rax #ENDL
					]], {rspOffset}} end,
				},
			}),
			{[[
				call_error:
				mov r11, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-48)]
				mov r10, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-40)]
				mov r9, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-32)]
				mov r8, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-24)]
				mov rdx, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-16)]
				mov rcx, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-8)]
				mov r9d, dword ptr ss:[rbp-0x35]
				#DESTROY_SHADOW_SPACE
			]]},
		})
	)
end
beamHook(HOOK_NEWSCORCHER, "rbx", "GlideB_Hook_NewScorcher")
beamHook(HOOK_SCORCHER, "rdi", "GlideB_Hook_Scorcher")

end)
if not hooked then
	-- Clears every hook label that a failed build of this file can leave defined.
	for _, label in ipairs({"hook_integrity_watchdog_ignore_registers", "hook_address"}) do pcall(EEex_ClearAssemblyLabel, label) end
end
EEex_EnableCodeProtection()
if not hooked then error(hookFailure, 0) end

GlideB_Installed = true

-- Takes M_Glide.lua's body routine now if it is there, else once the menus are loaded, else when a beam is drawn.
tryWrap()
if EEex_Menu_AddAfterMainFileLoadedListener ~= nil then EEex_Menu_AddAfterMainFileLoadedListener(tryWrap) end
