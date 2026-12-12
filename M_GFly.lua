--[[
M_GFly.lua - smooth flying pictures for Baldur's Gate II: Enhanced Edition.

Flying spell pictures and missiles (Magic Missile, Lightning Bolt, arrows, bolts and every other flyer the game
draws with CProjectileBAM::Render) jump from one game position to the next about 15 times a second. This file
draws each of them gliding between those positions, turned the way it moves.

The same is done for the other moving spell pictures:
  - the strike of Call Lightning (CProjectileSkyStrikeBAM), which moves like a flyer;
  - timed objects (CGameTemporal) that move, such as the parts of a Fireball's ring;
  - sparkles (CSparkleCluster): every spark glides between the points the game moves it to.
Beams (Agannazar's Scorcher, the beam of Call Lightning, CProjectileScorcher) are drawn by M_GBeam.lua.

Only the pictures move. The positions of flyers, of the strike and of timed objects are never changed. Two kinds of
values in the game's objects are changed for one drawing and given back within the same call of the drawing routine:
  - a flyer's shown direction and its picture's sequence;
  - a spark's position X, Y and Z.

Needs M_Glide.lua and follows its On/Off switch (EEex Options, tab "Glide"). Without M_Glide.lua, or while that
switch is Off, this file changes nothing: every picture it handles is drawn where the game draws it.

Built for: Baldur's Gate II: Enhanced Edition 2.7.3.0, with EEex, started through InfinityLoader. Without EEex
this file does nothing. On another game version it refuses to install; the error it raises names the reason.
After an error while the game runs, it stops and the game draws the pictures itself.

Install: copy this file into the game's override folder. Remove: delete it.
--]]

if GlideF_Installed then return end   -- already installed

local DEFAULT_MODE = "c"
local DEFAULT_OTHER_MODE = "on"

local REQUIRED = {
	{"EEex_ReadU8", EEex_ReadU8}, {"EEex_Read16", EEex_Read16}, {"EEex_ReadU16", EEex_ReadU16},
	{"EEex_WriteU16", EEex_WriteU16}, {"EEex_Read32", EEex_Read32}, {"EEex_Write32", EEex_Write32},
	{"EEex_ReadPtr", EEex_ReadPtr}, {"EEex_UDToPtr", EEex_UDToPtr},
	{"EEex_Utility_GetMicroseconds", EEex_Utility_GetMicroseconds},
	{"EEex_DisableCodeProtection", EEex_DisableCodeProtection},
	{"EEex_EnableCodeProtection", EEex_EnableCodeProtection},
	{"EEex_HookBeforeRestoreWithLabels", EEex_HookBeforeRestoreWithLabels},
	{"EEex_FlattenTable", EEex_FlattenTable}, {"EEex_GenLuaCall", EEex_GenLuaCall},
	{"EEex_HookIntegrityWatchdogRegister", EEex_HookIntegrityWatchdogRegister},
	{"EEex_Malloc", EEex_Malloc}, {"EEex_GetImageBase", EEex_GetImageBase},
	{"EEex_ClearAssemblyLabel", EEex_ClearAssemblyLabel},
	{"EEex_Sprite_GetInPortrait", EEex_Sprite_GetInPortrait},
}

local BUILT_FOR = "Flying pictures are drawn by the game alone. M_GFly.lua is built for BG2:EE 2.7.3.0 with EEex."

local function refuse(reason)
	error("[GlideF] not installed: " .. reason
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
local HOOK_FRAME = {name = "CGameArea::Render, first instructions", address = 0x140189360, bytes = {0x40, 0x55, 0x41, 0x56, 0x41, 0x57}}
local HOOK_DIRECTION = {name = "CProjectileBAM::Render after SetVidCell", address = 0x140234091, bytes = {0x49, 0x8B, 0x46, 0x18, 0x45, 0x8B, 0x4E, 0x14}}
local HOOK_POSITION = {name = "CProjectileBAM::Render after the position copy", address = 0x14023415B, bytes = {0x45, 0x39, 0xAE, 0xFC, 0x01, 0x00, 0x00}}
local HOOK_AFTER_DRAW = {name = "CProjectileBAM::Render, way out after drawing", address = 0x1402344DD, bytes = {0x4C, 0x8B, 0xBC, 0x24, 0xA0, 0x00, 0x00, 0x00}}
local HOOK_SKYSTRIKE = {name = "CProjectileSkyStrikeBAM::Render after the position copy", address = 0x140235394, bytes = {0x48, 0x8B, 0x5D, 0xC7, 0x48, 0x8B, 0x8F, 0xB8, 0x01, 0x00, 0x00}}
local HOOK_TEMPORAL = {name = "CGameTemporal::Render after the position copy", address = 0x14036CEAE, bytes = {0x4C, 0x8D, 0x4D, 0xEF, 0x8B, 0x55, 0x1B}}
local HOOK_SPARKLE_UPDATE = {name = "CSparkleCluster::AIUpdate, first instructions", address = 0x140222990, bytes = {0x40, 0x53, 0x55, 0x56, 0x57, 0x41, 0x56}}
local HOOK_SPARKLE_RENDER = {name = "CSparkleCluster::Render after its stack frame", address = 0x14022519C, bytes = {0x4C, 0x8B, 0x49, 0x18, 0x48, 0x8B, 0xD9}}
local HOOK_SPARK_BEFORE = {name = "CSparkleCluster::Render before a spark is drawn", address = 0x1402252C4, bytes = {0x89, 0x46, 0x08, 0x48, 0x8D, 0x54, 0x24, 0x30}}
local HOOK_SPARK_AFTER = {name = "CSparkleCluster::Render after a spark is drawn", address = 0x1402252E5, bytes = {0x89, 0x7E, 0x08, 0x48, 0x85, 0xDB}}
local CODE_CHECKS = {
	{name = "CProjectileBAM::Render after its first 8 bytes", address = 0x140233F28, length = 1526, sum = 2710541235},
	{name = "CGameArea::Render, start", address = 0x140189360, length = 51, sum = 1128831053},
	{name = "CProjectileBAM::SetVidCell", address = 0x140235DF0, length = 141, sum = 3795324705},
	{name = "CVidCell::SequenceSet", address = 0x140412380, length = 13, sum = 271024519},
	{name = "CGameSprite::GetDirection", address = 0x1403542C0, length = 395, sum = 4272119632},
	{name = "CProjectileBAM::AIUpdate, Time Stop check", address = 0x14022866D, length = 41, sum = 870666926},
	{name = "CProjectileBAM::AIUpdate, animated flyers' use of the life counter", address = 0x1402286B4, length = 82, sum = 981466034},
	{name = "CProjectileBAM::AIUpdate, bounce flag, arrival and homing", address = 0x140228B10, length = 210, sum = 2944351676},
	{name = "CProjectileBAM::AIUpdate, aim at the target", address = 0x140228CCB, length = 55, sum = 3075511550},
	{name = "CProjectileBAM::Move, step", address = 0x140232D80, length = 631, sum = 1284545913},
	{name = "CProjectileSkyStrikeBAM::Render after its first 5 bytes", address = 0x1402352F5, length = 944, sum = 1818975317},
	{name = "CGameTemporal::Render after its first 6 bytes", address = 0x14036CD86, length = 638, sum = 2374818699},
	{name = "CSparkleCluster::Render after its first 8 bytes", address = 0x140225198, length = 359, sum = 3328772596},
	{name = "CSparkleCluster::AIUpdate", address = 0x140222990, length = 929, sum = 2664378330},
	{name = "CParticle::Render", address = 0x140425BE0, length = 739, sum = 1678877522},
	{name = "CGameTemporal::AIUpdate", address = 0x140346330, length = 612, sum = 2818420231},
}
local DATA_CHECKS = {
	{name = "shift of the exact position (10)", address = 0x1405C0BB4, bytes = {0x0A}},
	{name = "CProjectileSkyStrikeBAM's AIUpdate (CProjectileBAM::AIUpdate)", address = 0x14059C730, bytes = {0x50, 0x86, 0x22, 0x40, 0x01, 0x00, 0x00, 0x00}},
	{name = "CProjectileSkyStrikeBAM's Move (CProjectileBAM::Move)", address = 0x14059C848, bytes = {0x80, 0x2D, 0x23, 0x40, 0x01, 0x00, 0x00, 0x00}},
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
	for _, site in ipairs({HOOK_FRAME, HOOK_DIRECTION, HOOK_POSITION, HOOK_AFTER_DRAW, HOOK_SKYSTRIKE, HOOK_TEMPORAL,
		HOOK_SPARKLE_UPDATE, HOOK_SPARKLE_RENDER, HOOK_SPARK_BEFORE, HOOK_SPARK_AFTER}) do
		if not bytesMatch(site.address, site.bytes) then return "the code at " .. site.name .. " is not as expected" end
	end
	for _, check in ipairs(CODE_CHECKS) do
		if checksum(check.address, check.length) ~= check.sum then return "the code of " .. check.name .. " is not as expected" end
	end
	for _, data in ipairs(DATA_CHECKS) do
		if not bytesMatch(data.address, data.bytes) then return "the game value " .. data.name .. " is not as expected" end
	end
	return nil
end

local problem = gameProblem()
if problem ~= nil then refuse(problem) end

-- Fields read from the game's objects
local OBJ_POS_X, OBJ_POS_Y, OBJ_POS_Z = 0xC, 0x10, 0x14     -- CGameObject: m_pos and the height above it
local OBJ_AREA, OBJ_ID = 0x18, 0x48                          -- CGameObject: area pointer, object id
local PRO_SPEED = 0x64                    -- word: length of one jump, in world units
local PRO_TARGET_X, PRO_TARGET_Y = 0xF8, 0xFC                -- the point the flyer flies to
local PRO_ARRIVE_NOW = 0x160              -- 0: the flyer arrives at its next update
local PRO_LIFE_FLAGS = 0x16C              -- byte; ENDLESS set: PRO_LIFE is not counted
local PRO_LIFE = 0x184                    -- word: jumps left; the update that finds it 0 ends the flight
local PRO_FLAGS = 0x188                   -- BOUNCES: the flyer bounces and has no point to arrive at;
                                          -- ANIMATED: PRO_LIFE is used for the picture, not for the flight
local PRO_VIDCELL = 0x1B8                 -- the picture (CVidCell)
local PRO_LIGHTING, PRO_SECOND_PICTURE = 0x200, 0x210  -- both 0: the height is taken off the drawn position
local PRO_NUM_DIRECTIONS, PRO_DIRECTION = 0x214, 0x216  -- words
local VIDCELL_SEQUENCE = 0x11A            -- word: the picture's sequence (one per drawn direction)
local CHITIN_GAME = 0x1090                -- CBaldurChitin: the game (CInfGame)
local GAME_TIME_STOP, GAME_TIME_STOP_CASTER = 0x9690, 0x9694
local LOCAL_X, LOCAL_Y = -0x31, -0x2D     -- CProjectileBAM::Render's copy of the drawn position, from rbp
local BOUNCES = 2
local ENDLESS = 0x80
local ANIMATED = 0x20000
local NO_TARGET = -1
local EXACT_UNITS = 1024                  -- the game's shift of 10 bits
local DIRECTIONS = 16
local HALF_TURN = 8                       -- directions above this one are drawn mirrored, with sequence 16 - d
local FIVE_SEQUENCES = 5                  -- a picture with 5 sequences folds once more, around QUARTER_TURN
local QUARTER_TURN = 4
local SIGN_32, RANGE_32 = 0x80000000, 0x100000000

-- The strike of Call Lightning (CProjectileSkyStrikeBAM): a CProjectileBAM flyer, drawn as a column of pictures
-- above its point.
local SKY = {
	LOCAL_X = -0x39, LOCAL_Y = -0x35,   -- Render's copy of the drawn point (y with the area's height offset), from rbp
	AREA_HEIGHT = 0x67C,                -- CGameArea: Render keeps the drawn y below this
}
-- Timed objects (CGameTemporal). AIUpdate adds VELOCITY to the exact position (+8C/+90, EXACT_UNITS) and sets
-- m_pos from it. Every step of a timed object glides in PART of a gap.
local TEMPORAL = {
	PART = 0.6,
	VELOCITY_X = 0x94, VELOCITY_Y = 0x98,
	LOCAL_X = -0x29, LOCAL_Y = -0x25,    -- Render's copy of the drawn point (y with the area's height offset), from rbp
}
-- Sparkles (CSparkleCluster). The hooks around CParticle::Render draw every spark at its position less LAG times its
-- velocity; LAG is written by this file into the first dword of sparkCell (as a 16.16 fraction, LAG_ONE = 1), the
-- three amounts taken off are kept in the next three dwords and given back after the spark is drawn.
local SPARK = {
	LAG_ONE = 65536,
	CELL_SIZE = 16,                      -- lag, then the amounts taken off X, Y, Z, one dword each
	DWORD = 4,
}

-- Timing
local START_GAP_US = 66667                -- two game ticks at 30 a second: the gap between jumps of a flyer
local MAX_GAP_US = 200000                 -- a longer wait between jumps is a stop, not a gap
local GAP_HISTORY = 2
local OUTLIER_FACTOR = 1.5                -- two gaps further apart than this are not averaged
local BEHIND_PART = 0.5                   -- a bouncing flyer: part of a gap the glide takes
local LAST_JUMP_US = 42000                -- the longest glide to a flight's last position
local LAST_FRAMES = 2
local LAST_MARGIN_US = 5000               -- the glide to a flight's last position ends this long before
                                          -- the flyer's earliest last draw, worked out from the game's update rate
local JUMP_UPDATES = 2                    -- game updates from a flyer's jump to its next (and from its last to removal)
local MIN_UPDATES, MAX_UPDATES = 1, 90    -- EEex's range of game updates a second (option EEex_UncapFPS_AISpeed)
local US_PER_SECOND = 1000000
local TELEPORT_JUMPS = 2                  -- a move longer than this many of the flyer's jumps is shown at once
local MAX_FRAME_US = 100000               -- a longer frame counts as this long (after loading or a menu)
local GONE_US = 150000                    -- a flyer not drawn for this long (game time) starts afresh
local FORGET_US = 3000000                 -- states of flyers not drawn for this long are dropped
local SWEEP_US = 1000000

local mode = DEFAULT_MODE
local otherMode = DEFAULT_OTHER_MODE
local stopped = true            -- until the offsets are checked, and after an error
local offsetsChecked = false
local sparkCell = nil     -- the sparkles' lag and the three amounts taken off a spark (allocated with the hooks)

local function readInt(address)
	local value = EEex_Read32(address)
	if value >= SIGN_32 then value = value - RANGE_32 end
	return value
end

local function round(value)
	return math.floor(value + 0.5)
end

-- Division cut toward zero, as the game's integer division does
local function truncDiv(a, b)
	local q = a / b
	if q >= 0 then return math.floor(q) end
	return math.ceil(q)
end

-- The game works out directions and jumps with up-down distances 4/3 of the screen's
local function worldY(y)
	return truncDiv(4 * y, 3)
end

-- CGameSprite::GetDirection: 0 down, 4 left, 8 up, 12 right, in 16 steps
local function gameDirection(fromX, fromY, toX, toY)
	if fromX == toX and fromY == toY then return 0 end
	local down = toY >= fromY
	local right = toX >= fromX
	local dy = down and toY - fromY or fromY - toY
	local dx = right and toX - fromX or fromX - toX
	local steep = dy * 27
	local step = 4
	if steep <= dx * 6 then step = 0
	elseif steep <= dx * 16 then step = 1
	elseif dy * 24 <= dx * 38 then step = 2
	elseif dy * 7 <= dx * 38 then step = 3 end
	if down then
		if right then return (12 + step) % DIRECTIONS end
		return 4 - step
	end
	if right then return 12 - step end
	return 4 + step
end

local function segmentDirection(fromX, fromY, toX, toY)
	return gameDirection(round(fromX), worldY(round(fromY)), round(toX), worldY(round(toY)))
end

-- CProjectileBAM::SetVidCell: the sequence that shows a direction
local function sequenceFor(direction, count)
	local sequence = direction
	if direction > HALF_TURN then sequence = DIRECTIONS - direction end
	if count == FIVE_SEQUENCES and sequence > QUARTER_TURN then sequence = HALF_TURN - sequence end
	return sequence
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

local states = {}        -- one per flyer, keyed by the object's address
local others = {}        -- one per timed object and sparkle group, keyed by the object's address
local pending = nil      -- the state of the flyer being drawn, from the direction hook to the after-draw hook

local function readPaused()
	return EngineGlobals.g_pBaldurChitin.m_pEngineWorld.m_bPaused ~= 0
end

local function readTimeStop()
	local chitin = EEex_UDToPtr(EngineGlobals.g_pBaldurChitin)
	local game = EEex_ReadPtr(chitin + CHITIN_GAME)
	if game == 0 then return 0, NO_TARGET end
	return readInt(game + GAME_TIME_STOP), readInt(game + GAME_TIME_STOP_CASTER)
end

local function setMode(wanted)
	mode = wanted
	states = {}
end

local function setOtherMode(wanted)
	otherMode = wanted
	others = {}
end

local function sweep(now)
	for pointer, s in pairs(states) do
		if now - s.seenAt > FORGET_US then states[pointer] = nil end
	end
	for pointer, s in pairs(others) do
		if now - s.seenAt > FORGET_US then others[pointer] = nil end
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
	local wantedOther = DEFAULT_OTHER_MODE
	if not glideOn() then wanted, wantedOther = "off", "off" end   -- M_Glide.lua missing or Off: where the game draws
	if wanted ~= mode then setMode(wanted) end
	if wantedOther ~= otherMode then setOtherMode(wantedOther) end
	if sweepStart == nil then
		sweepStart = now
	elseif now - sweepStart >= SWEEP_US then
		sweep(now)
		sweepStart = now
	end
end

-- Path of a picture: path[1] is where its glide starts; every later point is reached at its time "arrive",
-- leaving the point before it at its time "leave". Every point the game's flyer passed stays on the path.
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

-- Height: glides on its own from where it is drawn to the game's value
local function heightAt(s, t)
	if t >= s.zArrive then return s.zTo end
	if t <= s.zLeave then return s.zFrom end
	return s.zFrom + (t - s.zLeave) / (s.zArrive - s.zLeave) * (s.zTo - s.zFrom)
end

local function setHeight(s, t, z, deadline)
	s.zFrom, s.zTo, s.zLeave, s.zArrive = heightAt(s, t), z, t, deadline
end

local function restart(s, x, y, z)
	s.path = {{x = x, y = y}}
	s.zFrom, s.zTo, s.zLeave, s.zArrive = z, z, s.t, s.t
	s.realX, s.realY, s.realZ = x, y, z
	s.lastDirection = nil
end

local function newState(pointer, id, x, y, z)
	local s = {pointer = pointer, id = id, t = 0, seenRun = runClock, seenStop = stopClock, seenFrame = -1,
		seenAt = frameNow, gaps = {}, lastChange = nil}
	restart(s, x, y, z)
	return s
end

-- Mean of the last two gaps; when one is more than OUTLIER_FACTOR times the other, the shorter one.
local function glideDuration(gaps)
	if gaps[1] == nil then return START_GAP_US end
	if gaps[2] == nil then return gaps[1] end
	local short, long = math.min(gaps[1], gaps[2]), math.max(gaps[1], gaps[2])
	if long > short * OUTLIER_FACTOR then return short end
	return (short + long) / 2
end

-- How long the glide to a flight's last position takes: the gap, at most LAST_JUMP_US; with a readable update
-- rate also at most until LAST_FRAMES frames and LAST_MARGIN_US before the game removes the flyer, JUMP_UPDATES
-- updates after its last jump (0: the last position at once).
local function lastJumpDuration(gap)
	local duration = math.min(gap, LAST_JUMP_US)
	local ok, updates = pcall(function() return EEex_CChitin.TIMER_UPDATES_PER_SECOND end)
	if not ok or type(updates) ~= "number" or not (updates >= MIN_UPDATES and updates <= MAX_UPDATES) then return duration end
	local removal = JUMP_UPDATES * US_PER_SECOND / updates
	return math.max(0, math.min(duration, removal - LAST_FRAMES * frameUs - LAST_MARGIN_US))
end

local function bounces(pointer)
	return math.floor(EEex_ReadU8(pointer + PRO_FLAGS) / BOUNCES) % 2 == 1
end

local function hasFlag(value, flag)
	return math.floor((value % RANGE_32) / flag) % 2 == 1
end

-- Whether the game ends the flight at its next update, as CProjectileBAM::AIUpdate decides it: its life
-- counter is used up, or, for a flyer that does not bounce, its point is within one jump or PRO_ARRIVE_NOW is 0.
local function lastJump(pointer, x, y)
	if not hasFlag(EEex_ReadU8(pointer + PRO_LIFE_FLAGS), ENDLESS) and not hasFlag(readInt(pointer + PRO_FLAGS), ANIMATED)
		and EEex_Read16(pointer + PRO_LIFE) == 0 then
		return true
	end
	if bounces(pointer) then return false end
	local dx, dy = readInt(pointer + PRO_TARGET_X) - x, readInt(pointer + PRO_TARGET_Y) - y
	local reach = EEex_Read16(pointer + PRO_SPEED) + 1
	return dx * dx + dy * dy <= reach * reach or readInt(pointer + PRO_ARRIVE_NOW) == 0
end

local function teleported(pointer, fromX, fromY, x, y)
	local limit = TELEPORT_JUMPS * math.max(EEex_Read16(pointer + PRO_SPEED), 1)
	local dx, dy = x - fromX, worldY(y) - worldY(fromY)
	return dx * dx + dy * dy > limit * limit
end

-- The game's position changed to (x, y, z) at flyer time t.
local function onJump(s, pointer, x, y, z, t)
	local fromX, fromY = s.realX, s.realY
	if teleported(pointer, fromX, fromY, x, y) then
		restart(s, x, y, z)
		return
	end
	-- A gap during which the flyer was held (pause, Time Stop) is not kept.
	if s.lastChange ~= nil and not s.heldSinceJump then
		local gap = t - s.lastChange
		if gap > 0 and gap <= MAX_GAP_US then
			table.insert(s.gaps, 1, gap)
			s.gaps[GAP_HISTORY + 1] = nil
		end
	end
	s.lastChange = t
	s.heldSinceJump = false
	s.realX, s.realY = x, y
	local gap = glideDuration(s.gaps)
	local last = lastJump(pointer, x, y)
	local direction = segmentDirection(fromX, fromY, x, y)
	local duration = gap
	if bounces(pointer) then duration = BEHIND_PART * gap end
	if last then duration = lastJumpDuration(gap) end

	addToPath(s, t, x, y, direction, t + duration)
	setHeight(s, t, z, t + duration)
	s.realZ = z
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
		pcall(Infinity_DisplayString, "[GlideF] switched off: a creature's id, position or area is not where this file reads it. " .. BUILT_FOR)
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

-- Where a flyer (an object moved by CProjectileBAM::AIUpdate) is drawn in this frame. Returns nil in mode "off";
-- otherwise its state, the game's x, y, z, the drawn x, y, z, whether the picture is on its way along a path
-- segment.
local function flyerPoint(pointer)
	local x, y, z = readInt(pointer + OBJ_POS_X), readInt(pointer + OBJ_POS_Y), readInt(pointer + OBJ_POS_Z)
	local id = readInt(pointer + OBJ_ID)
	local s = states[pointer]
	if frameNow == nil or (s ~= nil and s.seenFrame == frameSerial) then
		beginFrame()
		if mode == "off" then return nil end
		s = states[pointer]
	end
	if s ~= nil and (s.id ~= id or runClock - s.seenRun > GONE_US) then s = nil end   -- another or a new flight
	if s == nil then
		s = newState(pointer, id, x, y, z)
		states[pointer] = s
	end
	-- The flyer's clock stands during Time Stop unless its id is the Time Stop caster's
	local t = advanceClock(s, id, true)

	if x ~= s.realX or y ~= s.realY then
		onJump(s, pointer, x, y, z, t)
	elseif z ~= s.realZ then
		setHeight(s, t, z, t + glideDuration(s.gaps))
		s.realZ = z
	end

	local drawX, drawY, moving = pathPoint(s, t)
	drawX, drawY = round(drawX), round(drawY)
	local drawZ = round(heightAt(s, t))
	return s, x, y, z, drawX, drawY, drawZ, moving
end

-- Direction hook: works out where the flyer is drawn in this frame and which way it faces. Runs after the game
-- has set the picture's sequence from its own direction and before the game measures the picture.
local function beforeDraw(pointer)
	pending = nil
	if stopped or mode == "off" then return end
	local s, x, y, z, drawX, drawY, drawZ, moving = flyerPoint(pointer)
	if s == nil then return end
	local direction = nil
	if moving then
		direction = s.path[2].direction
		s.lastDirection = direction
	elseif drawX ~= x or drawY ~= y then
		direction = s.lastDirection          -- waiting away from the game's position: keep the last direction
	end

	s.shiftX = drawX - x
	s.shiftY = drawY - y
	if readInt(pointer + PRO_LIGHTING) == 0 and readInt(pointer + PRO_SECOND_PICTURE) == 0 then
		s.shiftY = s.shiftY - (drawZ - z)    -- the game draws this picture z higher: glide the height too
	end
	s.savedDirection = nil
	pending = s

	local count = EEex_Read16(pointer + PRO_NUM_DIRECTIONS)
	if direction ~= nil and count > 1 then
		local shown = EEex_ReadU16(pointer + PRO_DIRECTION)
		local vidcell = EEex_ReadPtr(pointer + PRO_VIDCELL)
		if direction ~= shown and vidcell ~= 0 then
			s.savedDirection, s.savedSequence, s.savedVidcell = shown, EEex_ReadU16(vidcell + VIDCELL_SEQUENCE), vidcell
			EEex_WriteU16(pointer + PRO_DIRECTION, direction)
			EEex_WriteU16(vidcell + VIDCELL_SEQUENCE, sequenceFor(direction, count))
		end
	end
end

local function addToLocal(address, delta)
	if delta ~= 0 then EEex_Write32(address, readInt(address) + delta) end
end

-- Position hook: moves the drawing function's copy of the position to where the flyer is drawn.
local function atPosition(pointer, framePointer)
	local s = pending
	if s ~= nil and s.pointer == pointer then
		addToLocal(framePointer + LOCAL_X, s.shiftX)
		addToLocal(framePointer + LOCAL_Y, s.shiftY)
	end
end

-- After-draw hook: gives the game back its own direction and sequence.
local function afterDraw(pointer)
	local s = pending
	pending = nil
	if s == nil or s.pointer ~= pointer or s.savedDirection == nil then return end
	EEex_WriteU16(pointer + PRO_DIRECTION, s.savedDirection)
	EEex_WriteU16(s.savedVidcell + VIDCELL_SEQUENCE, s.savedSequence)
	s.savedDirection = nil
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

-- A point the game moves in steps (a timed object), drawn one step behind: at every step it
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

-- The state of a timed object or sparkle group, made afresh for a new or reused object. With checkFrame, a second
-- draw of the object in this frame starts a new frame. Returns the state.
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

-- Sky strike hook: the strike is a flyer; its column is drawn from the copy at framePointer + SKY.LOCAL_X/Y.
-- The height is not glided here.
local function skyStrikeDraw(pointer, framePointer)
	local localX, localY = framePointer + SKY.LOCAL_X, framePointer + SKY.LOCAL_Y
	local realX, realY = readInt(localX), readInt(localY)
	local drawX, drawY = realX, realY
	if not stopped and mode ~= "off" then
		local s, x, y, _, pointX, pointY = flyerPoint(pointer)
		if s ~= nil then
			drawX, drawY = realX + pointX - x, realY + pointY - y
			local height = readInt(EEex_ReadPtr(pointer + OBJ_AREA) + SKY.AREA_HEIGHT)
			if drawY >= height then drawY = height - 1 end   -- as Render keeps it
			addToLocal(localX, drawX - realX)
			addToLocal(localY, drawY - realY)
		end
	end
end

-- Timed object hook: the object is drawn from the copy at framePointer + TEMPORAL.LOCAL_X/Y.
local function temporalDraw(pointer, framePointer)
	local localX, localY = framePointer + TEMPORAL.LOCAL_X, framePointer + TEMPORAL.LOCAL_Y
	local realX, realY = readInt(localX), readInt(localY)
	local s = nil
	if not stopped and otherMode == "on" then s = otherState(pointer, true) end
	if s == nil or otherMode ~= "on" then        -- also when the frame started here switched the mode off
		return
	end
	local t, held = advanceClock(s, s.id, true)   -- frozen by Time Stop
	local x, y = readInt(pointer + OBJ_POS_X), readInt(pointer + OBJ_POS_Y)
	if s.track == nil then
		s.track = newTrack(x, y)
	else
		if held then s.track.heldSinceJump = true end
		if x ~= s.track.realX or y ~= s.track.realY then
			local vx, vy = readInt(pointer + TEMPORAL.VELOCITY_X), readInt(pointer + TEMPORAL.VELOCITY_Y)
			local limit = TELEPORT_JUMPS * math.max(math.sqrt(vx * vx + vy * vy) / EXACT_UNITS, 1)
			moveTrack(s.track, t, x, y, limit, TEMPORAL.PART)
		end
	end
	local pointX, pointY = pathPoint(s.track, t)
	local drawX, drawY = realX + round(pointX) - x, realY + round(pointY) - y
	addToLocal(localX, drawX - realX)
	addToLocal(localY, drawY - realY)
end

-- Sparkle group, start of its AIUpdate: its sparks move in this update.
local function sparkleUpdate(cluster)
	local s = others[cluster]
	if s ~= nil and s.updates ~= nil then s.updates = s.updates + 1 end
end

-- Sparkle group, once per frame before its sparks are drawn: works out its lag and writes it for the hook code.
-- The lag falls from 1 to 0 in one gap after each update of the group.
local function sparkleFrame(cluster)
	EEex_Write32(sparkCell, 0)
	local s, lag = nil, 0
	if not stopped then
		s = otherState(cluster, true)
		local t = advanceClock(s, s.id, false)
		if otherMode == "on" then
			if s.updates == nil then
				s.updates, s.counted = 0, 0
			elseif s.updates ~= s.counted then
				s.counted = s.updates
				recordChange(s, t)
			end
			if s.lastChange ~= nil then
				lag = math.max(0, math.min(1, 1 - (t - s.lastChange) / glideDuration(s.gaps)))
			end
		else
			s.updates = nil
		end
	end
	local lagValue = round(lag * SPARK.LAG_ONE)
	EEex_Write32(sparkCell, lagValue)
end

-- The routines the hooks call. Errors are caught here: the game then draws the flyers itself, and nothing
-- is written to the log.
function GlideF_Hook_Frame()
	if not offsetsChecked then pcall(checkOffsets) end
	if stopped then return end
	local ok = pcall(beginFrame)
	if not ok then fail() end
end

function GlideF_Hook_Direction(pointer)
	local ok = pcall(beforeDraw, pointer)
	if not ok then
		fail()
		pcall(afterDraw, pointer)
	end
end

function GlideF_Hook_Position(pointer, framePointer)
	local ok = pcall(atPosition, pointer, framePointer)
	if not ok then fail() end
end

function GlideF_Hook_AfterDraw(pointer)
	local ok = pcall(afterDraw, pointer)
	if not ok then fail() end
end

function GlideF_Hook_SkyStrike(pointer, framePointer)
	local ok = pcall(skyStrikeDraw, pointer, framePointer)
	if not ok then fail() end
end

function GlideF_Hook_Temporal(pointer, framePointer)
	local ok = pcall(temporalDraw, pointer, framePointer)
	if not ok then fail() end
end

function GlideF_Hook_SparkleUpdate(cluster)
	if stopped then return end
	local ok = pcall(sparkleUpdate, cluster)
	if not ok then fail() end
end

-- The hook code that called this writes a lag of 0 itself if the call fails.
function GlideF_Hook_SparkleRender(cluster)
	local ok = pcall(sparkleFrame, cluster)
	if not ok then
		fail()
		pcall(EEex_Write32, sparkCell, 0)
	end
end

-- The hooks. Each runs before the instructions it replaces. rcx, rdx, r8 and r9 are kept on the stack across the
-- Lua call; the two hooks on a function's first instructions use stack_mod 8. Shadow space 80 = 32 for four kept
-- registers + 48 for a Lua call with up to two arguments.

sparkCell = EEex_Malloc(SPARK.CELL_SIZE)
for offset = 0, SPARK.CELL_SIZE - SPARK.DWORD, SPARK.DWORD do EEex_Write32(sparkCell + offset, 0) end

EEex_DisableCodeProtection()

-- The hook statements below run inside one function called with pcall; code protection is switched on again
-- even when one of them raises an error, and that error is then raised again.
local hooked, hookFailure = pcall(function()

-- CGameArea::Render, first instructions: once per screen frame, before any flyer is drawn. Takes the frame's
-- clock reading.
EEex_HookBeforeRestoreWithLabels(HOOK_FRAME.address, 0, #HOOK_FRAME.bytes, #HOOK_FRAME.bytes, {
	{"stack_mod", 8},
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
		EEex_GenLuaCall("GlideF_Hook_Frame", {["args"] = {}}),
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

-- CProjectileBAM::Render, the way out every path after the direction hook takes; installed before the direction
-- hook.
EEex_HookBeforeRestoreWithLabels(HOOK_AFTER_DRAW.address, 0, #HOOK_AFTER_DRAW.bytes, #HOOK_AFTER_DRAW.bytes, {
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
		EEex_GenLuaCall("GlideF_Hook_AfterDraw", {
			["args"] = {
				function(rspOffset) return {"mov qword ptr ss:[rsp+#$(1)], r14 #ENDL", {rspOffset}} end,
			},
		}),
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

-- CProjectileBAM::Render, after the call of SetVidCell: r14 is the flyer.
EEex_HookBeforeRestoreWithLabels(HOOK_DIRECTION.address, 0, #HOOK_DIRECTION.bytes, #HOOK_DIRECTION.bytes, {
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
		EEex_GenLuaCall("GlideF_Hook_Direction", {
			["args"] = {
				function(rspOffset) return {"mov qword ptr ss:[rsp+#$(1)], r14 #ENDL", {rspOffset}} end,
			},
		}),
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

-- CProjectileBAM::Render, right after the position was copied to [rbp-31h] and [rbp-2Dh]. ecx (x) and edx (y)
-- are loaded again from that copy after the shift.
EEex_HookBeforeRestoreWithLabels(HOOK_POSITION.address, 0, #HOOK_POSITION.bytes, #HOOK_POSITION.bytes, {
	{"hook_integrity_watchdog_ignore_registers", {
		EEex_HookIntegrityWatchdogRegister.RAX, EEex_HookIntegrityWatchdogRegister.RCX,
		EEex_HookIntegrityWatchdogRegister.RDX, EEex_HookIntegrityWatchdogRegister.R10,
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
		EEex_GenLuaCall("GlideF_Hook_Position", {
			["args"] = {
				function(rspOffset) return {"mov qword ptr ss:[rsp+#$(1)], r14 #ENDL", {rspOffset}} end,
				function(rspOffset) return {"mov qword ptr ss:[rsp+#$(1)], rbp #ENDL", {rspOffset}} end,
			},
		}),
		{[[
			call_error:
			mov r9, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-32)]
			mov r8, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-24)]
			mov rdx, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-16)]
			mov rcx, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-8)]
			mov ecx, dword ptr ss:[rbp-0x31]
			mov edx, dword ptr ss:[rbp-0x2D]
			#DESTROY_SHADOW_SPACE
		]]},
	})
)

-- A hook with a Lua call of up to two arguments; rcx, rdx, r8 and r9 are kept. args: GenLuaCall's argument
-- functions.
local function plainHook(site, labels, luaName, args, afterCall)
	EEex_HookBeforeRestoreWithLabels(site.address, 0, #site.bytes, #site.bytes, labels,
		EEex_FlattenTable({
			{[[
				#MAKE_SHADOW_SPACE(80)
				mov qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-8)], rcx
				mov qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-16)], rdx
				mov qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-24)], r8
				mov qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-32)], r9
			]]},
			EEex_GenLuaCall(luaName, {["args"] = args}),
			afterCall or {"call_error: #ENDL"},
			{[[
				mov r9, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-32)]
				mov r8, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-24)]
				mov rdx, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-16)]
				mov rcx, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-8)]
				#DESTROY_SHADOW_SPACE
			]]},
		})
	)
end
local IGNORE_RAX_R10_R11 = {"hook_integrity_watchdog_ignore_registers", {
	EEex_HookIntegrityWatchdogRegister.RAX, EEex_HookIntegrityWatchdogRegister.R10,
	EEex_HookIntegrityWatchdogRegister.R11,
}}
local function argRegister(register)
	return function(rspOffset) return {"mov qword ptr ss:[rsp+#$(1)], " .. register .. " #ENDL", {rspOffset}} end
end

-- CProjectileSkyStrikeBAM::Render, after the drawn point was copied to [rbp-39h] and [rbp-35h] and kept below the
-- area's height: rdi is the strike. The first replaced instruction loads both values of the shifted copy into rbx.
plainHook(HOOK_SKYSTRIKE, {IGNORE_RAX_R10_R11}, "GlideF_Hook_SkyStrike", {argRegister("rdi"), argRegister("rbp")})

-- CGameTemporal::Render, after the drawn point was copied to [rbp-29h] and [rbp-25h] with the area's height offset:
-- rdi is the object.
plainHook(HOOK_TEMPORAL, {IGNORE_RAX_R10_R11}, "GlideF_Hook_Temporal", {argRegister("rdi"), argRegister("rbp")})

-- CSparkleCluster::AIUpdate, first instructions: rcx is the sparkle group.
plainHook(HOOK_SPARKLE_UPDATE, {{"stack_mod", 8}, IGNORE_RAX_R10_R11}, "GlideF_Hook_SparkleUpdate", {argRegister("rcx")})

-- CSparkleCluster::Render, the spark rsi was drawn: gives the spark back the three amounts. Installed first of
-- the three spark hooks.
EEex_HookBeforeRestoreWithLabels(HOOK_SPARK_AFTER.address, 0, #HOOK_SPARK_AFTER.bytes, #HOOK_SPARK_AFTER.bytes, {
	{"hook_integrity_watchdog_ignore_registers", {
		EEex_HookIntegrityWatchdogRegister.R10, EEex_HookIntegrityWatchdogRegister.R11,
	}}},
	{[[
		mov r10, #$(1) ]], {sparkCell}, [[ #ENDL
		mov r11d, dword ptr ds:[r10+4]
		add dword ptr ds:[rsi+0x18], r11d
		mov r11d, dword ptr ds:[r10+8]
		add dword ptr ds:[rsi+0x1C], r11d
		mov r11d, dword ptr ds:[r10+12]
		add dword ptr ds:[rsi+0x20], r11d
	]]}
)

-- CSparkleCluster::Render, the spark rsi is about to be drawn: takes lag times the velocity (+24h, +28h, +2Ch) off
-- its position X, Y, Z (+18h, +1Ch, +20h) and keeps the three amounts in the cell. No call, no stack use.
EEex_HookBeforeRestoreWithLabels(HOOK_SPARK_BEFORE.address, 0, #HOOK_SPARK_BEFORE.bytes, #HOOK_SPARK_BEFORE.bytes, {
	{"hook_integrity_watchdog_ignore_registers", {
		EEex_HookIntegrityWatchdogRegister.RCX, EEex_HookIntegrityWatchdogRegister.R10,
		EEex_HookIntegrityWatchdogRegister.R11,
	}}},
	{[[
		mov r10, #$(1) ]], {sparkCell}, [[ #ENDL
		mov r11d, dword ptr ds:[r10]
		movsxd rcx, dword ptr ds:[rsi+0x24]
		imul rcx, r11
		sar rcx, 16
		mov dword ptr ds:[r10+4], ecx
		sub dword ptr ds:[rsi+0x18], ecx
		movsxd rcx, dword ptr ds:[rsi+0x28]
		imul rcx, r11
		sar rcx, 16
		mov dword ptr ds:[r10+8], ecx
		sub dword ptr ds:[rsi+0x1C], ecx
		movsxd rcx, dword ptr ds:[rsi+0x2C]
		imul rcx, r11
		sar rcx, 16
		mov dword ptr ds:[r10+12], ecx
		sub dword ptr ds:[rsi+0x20], ecx
	]]}
)

-- CSparkleCluster::Render, after its pushes: rcx is the group. Runs for every group in every frame. If the Lua
-- call fails, the hook code writes a lag of 0 itself.
plainHook(HOOK_SPARKLE_RENDER, {IGNORE_RAX_R10_R11}, "GlideF_Hook_SparkleRender", {argRegister("rcx")}, {[[
	jmp registers_back
	call_error:
	mov r10, #$(1) ]], {sparkCell}, [[ #ENDL
	mov dword ptr ds:[r10], 0
	registers_back:
]]})

end)
if not hooked then
	-- Clears every hook label that a failed build of this file can leave defined.
	for _, label in ipairs({"stack_mod", "hook_integrity_watchdog_ignore_registers", "hook_address"}) do pcall(EEex_ClearAssemblyLabel, label) end
end
EEex_EnableCodeProtection()
if not hooked then error(hookFailure, 0) end

GlideF_Installed = true
