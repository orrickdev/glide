--[[
M_GAura.lua - spell pictures on a creature glide with its body, for Baldur's Gate II: Enhanced Edition.

M_Glide.lua draws a walking creature gliding between the game's movement steps. The spell pictures that sit on
the creature (Shield, Stoneskin, Protection from Evil, fire after a burn and every other picture the game keeps
in the creature's own container of pictures), its mirror images, its covers (Sanctuary, the globes, Entangle,
Web, Grease) and its own effect pictures are drawn by the game at the creature's position in the game.
This file moves each of them by exactly the amount M_Glide.lua moves the body
in the same screen frame. Pictures that the game leaves where they were made (Stoneskin's falling stones, Melf's
Acid Arrow, Flame Strike) stay where the game draws them. Only the pictures move: the game's position values
are never changed.

Needs M_Glide.lua. Without it, or while its On/Off switch is off, this file changes nothing.

Built for: Baldur's Gate II: Enhanced Edition 2.7.3.0, with EEex, started through InfinityLoader. Without EEex
this file does nothing. On another game version it refuses to install; the error it raises names the reason.
After an error while the game runs, it stops and the game draws the pictures itself.

Install: copy this file into the game's override folder. Remove: delete it.
--]]

if GlideP_Installed then return end   -- already installed

local REQUIRED = {
	{"EEex_ReadU8", EEex_ReadU8}, {"EEex_Read32", EEex_Read32}, {"EEex_Write32", EEex_Write32},
	{"EEex_ReadPtr", EEex_ReadPtr}, {"EEex_UDToPtr", EEex_UDToPtr}, {"EEex_PtrToUD", EEex_PtrToUD},
	{"EEex_GameObject_Get", EEex_GameObject_Get}, {"EEex_Utility_GetMicroseconds", EEex_Utility_GetMicroseconds},
	{"EEex_DisableCodeProtection", EEex_DisableCodeProtection},
	{"EEex_EnableCodeProtection", EEex_EnableCodeProtection},
	{"EEex_HookBeforeRestoreWithLabels", EEex_HookBeforeRestoreWithLabels},
	{"EEex_HookAfterRestoreWithLabels", EEex_HookAfterRestoreWithLabels},
	{"EEex_FlattenTable", EEex_FlattenTable}, {"EEex_GenLuaCall", EEex_GenLuaCall},
	{"EEex_HookIntegrityWatchdogRegister", EEex_HookIntegrityWatchdogRegister},
	{"EEex_Malloc", EEex_Malloc}, {"EEex_GetImageBase", EEex_GetImageBase},
	{"EEex_ClearAssemblyLabel", EEex_ClearAssemblyLabel},
	{"EEex_Sprite_GetInPortrait", EEex_Sprite_GetInPortrait},
}

local BUILT_FOR = "Spell pictures on creatures are drawn by the game alone. M_GAura.lua is built for BG2:EE 2.7.3.0 with EEex."

local function refuse(reason)
	error("[GlideP] not installed: " .. reason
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
local HOOK_FRAME = {name = "CGameArea::Render before its first list of objects", address = 0x1401894EF, bytes = {0x49, 0x8B, 0x9E, 0xE0, 0x0C, 0x00, 0x00}}
local HOOK_VIDCELL = {name = "CVEFVidCell::Render after the drawn point was copied", address = 0x140254D4E, bytes = {0xF6, 0x46, 0x78, 0x04, 0x89, 0x7D, 0xD3}}
local HOOK_MIRROR = {name = "CGameSprite::RenderMirrorImage after the image's point is complete", address = 0x14036F6FE, bytes = {0x41, 0x2B, 0x57, 0x04, 0x48, 0x8B, 0x8B, 0x40, 0x3C, 0x00, 0x00}}
local HOOK_COVER = {name = "CGameSprite::RenderSpriteCover after the creature's position was read", address = 0x140370C54, bytes = {0x8B, 0xD6, 0x2B, 0x55, 0xB7}}
local HOOK_EFFECT = {name = "CGameSprite::RenderSpriteEffect, first way, after the height offset", address = 0x140370F05, bytes = {0x8B, 0x93, 0x48, 0x3F, 0x00, 0x00}}
local HOOK_GRID = {name = "CGameSprite::RenderSpriteEffect, second way, after the height offset", address = 0x1403711F8, bytes = {0x44, 0x8B, 0x06, 0x48, 0x8D, 0xBB, 0x5C, 0x3F, 0x00, 0x00}}
local HOOK_GRID_AFTER = {name = "CGameSprite::RenderSpriteEffect, second way, after its loop", address = 0x1403714DD, bytes = {0x44, 0x8B, 0x43, 0x10, 0x48, 0x81, 0xC1, 0xC8, 0x05, 0x00, 0x00}}
local CODE_CHECKS = {
	{name = "CGameArea::Render from the view position to the end of its lists of objects", address = 0x140189452, length = 697, sum = 721105797},
	{name = "CVEFVidCell::Render after its first 7 bytes", address = 0x140254B07, length = 1640, sum = 3880622132},
	{name = "CGameSprite::RenderMirrorImage after its first 5 bytes, up to 0x14036F6FE", address = 0x14036F695, length = 105, sum = 1867392468},
	{name = "CGameSprite::RenderMirrorImage from 0x14036F6FE", address = 0x14036F6FE, length = 675, sum = 4035025713},
	{name = "CGameSprite::RenderSpriteCover after its first 5 bytes", address = 0x140370BE5, length = 564, sum = 36994566},
	{name = "CGameSprite::RenderSpriteEffect after its first 6 bytes", address = 0x140370E26, length = 1984, sum = 3222137978},
	{name = "CVisualEffect::AIUpdate after its first 8 bytes: target, own container, list of pictures", address = 0x140257EA8, length = 654, sum = 366413903},
	{name = "CGameSprite::AddVVC", address = 0x14034A2E0, length = 1056, sum = 393956182},
	{name = "CObList::AddTail", address = 0x1404075C0, length = 78, sum = 3936270471},
}
local DATA_CHECKS = {
	{name = "CVEFVidCell's Render (CVEFVidCell::Render)", address = 0x14059EB58, bytes = {0x00, 0x4B, 0x25, 0x40, 0x01, 0x00, 0x00, 0x00}},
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

local HOOK_SITES = {HOOK_FRAME, HOOK_VIDCELL, HOOK_MIRROR, HOOK_COVER, HOOK_EFFECT, HOOK_GRID, HOOK_GRID_AFTER}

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
	for _, site in ipairs(HOOK_SITES) do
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
local OBJ_POS_X, OBJ_POS_Y, OBJ_ID = 0xC, 0x10, 0x48        -- CGameObject: m_pos, object id
local SPRITE_MAIN_CONTAINER = 0x4F0C                        -- CGameSprite: id of its own container of pictures
local CONTAINER_TARGET = 0x2D0                              -- CVisualEffect: id of the creature it follows
local CONTAINER_LIST_HEAD = 0x228                           -- CVisualEffect: first node of its list of pictures
local NODE_NEXT, NODE_DATA = 0x0, 0x10                      -- list node: next node, the picture's object id
local NO_CONTAINER = -1
local MAX_CHILDREN = 256                                    -- a list is followed at most this far
-- Where the hooked functions keep the point they draw at, from their frame pointer (rbp)
local BODY_LOCAL_X, BODY_LOCAL_Y = -0x70, -0x6C            -- CGameSprite::Render (M_Glide.lua's LOCAL_X, LOCAL_Y)

-- The cell shared with the hook code: the frame number, and the shift each hook adds after its Lua call
local CELL = {FRAME = 0, VIDCELL = 8, MIRROR = 16, COVER = 24, EFFECT = 32, GRID = 40, GRID_POINT = 48, SIZE = 56}
local DWORD = 4
local SCRATCH_SIZE = 8
local SCRATCH_BASE = 0x10000000   -- the value both numbers of the scratch copy start from
local SIGN_32, RANGE_32 = 0x80000000, 0x100000000
local US_PER_SECOND = 1000000
local SWEEP_US = US_PER_SECOND
local FORGET_US = 3 * US_PER_SECOND


local stopped = true            -- until the offsets are checked, and after an error
local offsetsChecked = false
local cell = nil          -- allocated with the hooks
local scratch = nil       -- a copy of the body's two numbers for working out the shift before the body is drawn
local innerBody = nil     -- M_Glide.lua's body routine (or whatever Glide_Hook_OnRender was) when it was wrapped
local wrappedBody         -- this file's routine put in its place

-- One record per creature, keyed by its object id: the body's shift (dx, dy) in the frame "frame", bodyDone, the
-- creature's own container (complete: read in this frame) and seenAt; also made while the body is drawn.
local records = {}
-- One entry per picture object, keyed by its address: its id, the creature and container it belongs to (nil if
-- none), the value of "version" when it was last looked for, and the frame it was last drawn in.
local pictures = {}
local version = 0         -- grows whenever a creature's record is made or its own container changes
local frameKey = 0        -- this file's frame number: grows at each frame counted by the frame hook (and at a miss)
local lastCounted = nil   -- the frame hook's count when frameKey last grew
local frameAt = nil       -- the clock reading of the frame's start, for forgetting old records
local sweepStart = nil
local sprites, containers = {}, {}   -- objects looked up in this frame: id -> address, or false if none
local lookupFrame = nil

local function readInt(address)
	local value = EEex_Read32(address)
	if value >= SIGN_32 then value = value - RANGE_32 end
	return value
end

local function fail()
	stopped = true
end

-- Run at the first picture-hook call after each game start that finds a party member in the first portrait
-- place: whether the offsets OBJ_ID, OBJ_POS_X and OBJ_POS_Y give what EEex gives by name. Only then does the
-- file start; if not, it says so.
local function offsetsMatch(sprite)
	local address, position = EEex_UDToPtr(sprite), sprite.m_pos
	return (readInt(address + OBJ_ID) - sprite.m_id) % RANGE_32 == 0
		and readInt(address + OBJ_POS_X) == position.x and readInt(address + OBJ_POS_Y) == position.y
end

local function checkOffsets()
	local sprite = EEex_Sprite_GetInPortrait(0)
	if sprite == nil then return end
	offsetsChecked = true
	local ok, same = pcall(offsetsMatch, sprite)
	if ok and same then
		stopped = false
	else
		pcall(Infinity_DisplayString, "[GlideP] switched off: a creature's id or position is not where this file reads it. " .. BUILT_FOR)
	end
end

local function sweep(now)
	for id, rec in pairs(records) do
		if now - rec.seenAt > FORGET_US then records[id] = nil end
	end
	for pointer, pic in pairs(pictures) do
		if now - pic.seenAt > FORGET_US then pictures[pointer] = nil end
	end
end

-- Puts this file's routine in the place of M_Glide.lua's body routine (the global Glide_Hook_OnRender), once.
local function tryWrap()
	if innerBody ~= nil or Glide_Installed ~= true then return end
	local routine = Glide_Hook_OnRender
	if type(routine) ~= "function" then return end
	innerBody = routine
	Glide_Hook_OnRender = wrappedBody
end

local function newFrame()
	frameKey = frameKey + 1
	frameAt = EEex_Utility_GetMicroseconds()
	tryWrap()
	if sweepStart == nil then
		sweepStart = frameAt
	elseif frameAt - sweepStart >= SWEEP_US then
		sweep(frameAt)
		sweepStart = frameAt
	end
end

-- The frame number of this draw. The frame hook counts every screen frame in the cell; a draw that finds a new
-- count starts this file's next frame.
local function currentFrame()
	local counted = EEex_Read32(cell + CELL.FRAME)
	if counted ~= lastCounted then
		lastCounted = counted
		newFrame()
	end
	return frameKey
end

-- Something was drawn twice in one frame: the frame hook did not run. Start the next frame here.
local function frameMissed()
	newFrame()
	return frameKey
end

local function glideOn()
	return Glide_Installed == true and type(Glide_IsEnabled) == "function" and Glide_IsEnabled() == true
end

local function record(id)
	local rec = records[id]
	if rec == nil then
		rec = {frame = -1, dx = 0, dy = 0, bodyDone = false, complete = false, container = NO_CONTAINER, seenAt = frameAt}
		records[id] = rec
		version = version + 1
	end
	return rec
end

local function setContainer(rec, container)
	if rec.container ~= container then
		rec.container = container
		version = version + 1
	end
end

local function lookups()
	if lookupFrame ~= frameKey then sprites, containers, lookupFrame = {}, {}, frameKey end
end

-- The address of creature id, looked up at most once per frame; nil if it does not exist or is not a creature.
local function spriteAddress(id)
	lookups()
	local known = sprites[id]
	if known == nil then
		known = false
		local object = EEex_GameObject_Get(id)
		if object ~= nil and (CGameObjectType == nil or object.m_objectType == CGameObjectType.SPRITE) then
			known = EEex_UDToPtr(object)
		end
		sprites[id] = known
	end
	return known or nil
end

-- The address of container id, looked up at most once per frame; nil if it does not exist.
local function containerAddress(id)
	lookups()
	local known = containers[id]
	if known == nil then
		known = false
		local object = EEex_GameObject_Get(id)
		if object ~= nil then known = EEex_UDToPtr(object) end
		containers[id] = known
	end
	return known or nil
end

-- The record of creature id for this frame (nil if the creature cannot be read). A body not drawn yet in this frame
-- gets its shift now from M_Glide.lua's routine on a scratch copy, and the body hook later in the frame reuses it.
-- pointer: the creature, if known.
local function bodyNow(id, pointer)
	local rec = records[id]
	if rec ~= nil and rec.frame == frameKey then
		if rec.complete then return rec end
		if pointer == nil then pointer = spriteAddress(id) end
		if pointer == nil then return nil end
		setContainer(rec, readInt(pointer + SPRITE_MAIN_CONTAINER))
		rec.complete = true
		return rec
	end
	if innerBody == nil then return nil end
	if pointer == nil then
		pointer = spriteAddress(id)
		if pointer == nil then return nil end
	end
	local sprite = EEex_PtrToUD(pointer, "CGameSprite")
	local dx, dy = 0, 0
	if glideOn() then
		EEex_Write32(scratch, SCRATCH_BASE)
		EEex_Write32(scratch + DWORD, SCRATCH_BASE)
		innerBody(sprite, scratch - BODY_LOCAL_X)    -- the routine adds the shift to framePointer + LOCAL_X, LOCAL_Y
		dx, dy = readInt(scratch) - SCRATCH_BASE, readInt(scratch + DWORD) - SCRATCH_BASE
	end
	rec = record(id)
	rec.frame, rec.dx, rec.dy, rec.bodyDone, rec.complete, rec.seenAt = frameKey, dx, dy, false, true, frameAt
	setContainer(rec, readInt(pointer + SPRITE_MAIN_CONTAINER))
	return rec
end

-- The body hook. Called by M_Glide.lua's hook in CGameSprite::Render for every creature drawn, in the place of
-- M_Glide.lua's routine, with the same arguments.
local function bodyBefore(sprite, framePointer)
	local frame = currentFrame()
	-- local id = sprite.m_id
	local id = EEex_Read32(EEex_UDToPtr(sprite) + OBJ_ID)
	local rec = records[id]
	if rec ~= nil and rec.frame == frame then
		if rec.bodyDone then
			frameMissed()                      -- the body drawn twice in one frame
		else
			-- worked out earlier in this frame for a picture drawn before the body: the body gets the same shift
			local x, y = framePointer + BODY_LOCAL_X, framePointer + BODY_LOCAL_Y
			local realX, realY = readInt(x), readInt(y)
			EEex_Write32(x, realX + rec.dx)
			EEex_Write32(y, realY + rec.dy)
			rec.bodyDone = true
			return true
		end
	end
	return false, EEex_Read32(framePointer + BODY_LOCAL_X), EEex_Read32(framePointer + BODY_LOCAL_Y), id
end

local function bodyAfter(framePointer, beforeX, beforeY, id)
	local rec = records[id] or record(id)
	rec.frame, rec.bodyDone, rec.complete, rec.seenAt = frameKey, true, false, frameAt
	rec.dx, rec.dy = EEex_Read32(framePointer + BODY_LOCAL_X) - beforeX, EEex_Read32(framePointer + BODY_LOCAL_Y) - beforeY
end

wrappedBody = function(sprite, framePointer)
	local inner = innerBody
	if stopped or not glideOn() then return inner(sprite, framePointer) end
	local ok, applied, beforeX, beforeY, id = pcall(bodyBefore, sprite, framePointer)
	if not ok then
		fail()
		return inner(sprite, framePointer)
	end
	if applied then return end
	inner(sprite, framePointer)               -- M_Glide.lua's own routine
	local okAfter = pcall(bodyAfter, framePointer, beforeX, beforeY, id)
	if not okAfter then fail() end
end

-- Whether container (an address) is creature id's own container and lists picture pictureId.
local function lists(container, containerId, creatureId, pictureId)
	if readInt(container + OBJ_ID) ~= containerId or readInt(container + CONTAINER_TARGET) ~= creatureId then return false end
	local node, steps = EEex_ReadPtr(container + CONTAINER_LIST_HEAD), 0
	while node ~= 0 and steps < MAX_CHILDREN do
		if readInt(node + NODE_DATA) == pictureId then return true end
		node = EEex_ReadPtr(node + NODE_NEXT)
		steps = steps + 1
	end
	return false
end

-- Looks for the creature whose own container lists the picture, among the creatures this file has seen, reading
-- each creature's container now.
local function findOwner(pic)
	pic.version = version
	pic.creature, pic.container = nil, nil
	for id in pairs(records) do
		local sprite = spriteAddress(id)
		if sprite ~= nil then
			local containerId = readInt(sprite + SPRITE_MAIN_CONTAINER)
			if containerId ~= NO_CONTAINER then
				local container = containerAddress(containerId)
				if container ~= nil and lists(container, containerId, id, pic.id) then
					pic.creature, pic.container = id, containerId
					return
				end
			end
		end
	end
end

local function writeShift(slot, dx, dy)
	EEex_Write32(cell + slot, dx)
	EEex_Write32(cell + slot + DWORD, dy)
end

-- Picture hook (CVEFVidCell::Render): the picture at pointer is about to be drawn at the copy at [rbp-41h],
-- [rbp-3Dh]. Writes the shift the hook code adds.
local function vidcellDraw(pointer, framePointer)
	if not glideOn() then return end
	local id = readInt(pointer + OBJ_ID)
	if stopped then
		return
	end
	local frame = currentFrame()
	local pic = pictures[pointer]
	if pic == nil or pic.id ~= id then                    -- a new picture, or the address reused by another one
		pic = {id = id, creature = nil, container = nil, version = -1, frame = -1}
		pictures[pointer] = pic
	end
	if pic.frame == frame then
		frame = frameMissed()
	end
	pic.frame, pic.seenAt = frame, frameAt
	local dx, dy, rec = 0, 0, nil
	if innerBody ~= nil then
		if pic.creature == nil and pic.version ~= version then findOwner(pic) end
		if pic.creature ~= nil then
			rec = bodyNow(pic.creature, nil)
			if rec ~= nil and rec.container ~= pic.container then   -- the creature's own container changed
				findOwner(pic)
				rec = nil
				if pic.creature ~= nil then rec = bodyNow(pic.creature, nil) end
			end
		end
	end
	if rec ~= nil then dx, dy = rec.dx, rec.dy end
	writeShift(CELL.VIDCELL, dx, dy)
end

-- The creature's own pictures, drawn by its own drawing functions from its position: the same shift as its body.
local function ownDraw(slot, creature)
	if not glideOn() then return end
	local id = readInt(creature + OBJ_ID)
	local dx, dy, rec = 0, 0, nil
	if not stopped then
		currentFrame()
		if innerBody ~= nil then rec = bodyNow(id, creature) end
		if rec ~= nil then dx, dy = rec.dx, rec.dy end
	end
	writeShift(slot, dx, dy)
end

local function mirrorDraw(creature, framePointer)
	ownDraw(CELL.MIRROR, creature)
end

local function coverDraw(creature, framePointer)
	ownDraw(CELL.COVER, creature)
end

local function effectDraw(creature, framePointer)
	ownDraw(CELL.EFFECT, creature)
end

local function gridDraw(creature)
	ownDraw(CELL.GRID, creature)
end

-- The routines the hooks call. An error stops the file; nothing is written to the log. The hook code sets the
-- shift to 0 before each call.
function GlideP_Hook_VidCell(pointer, framePointer)
	if not offsetsChecked then pcall(checkOffsets) end
	if stopped then return end
	local ok = pcall(vidcellDraw, pointer, framePointer)
	if not ok then
		fail()
		pcall(writeShift, CELL.VIDCELL, 0, 0)
	end
end

function GlideP_Hook_Mirror(creature, framePointer)
	if not offsetsChecked then pcall(checkOffsets) end
	if stopped then return end
	local ok = pcall(mirrorDraw, creature, framePointer)
	if not ok then
		fail()
		pcall(writeShift, CELL.MIRROR, 0, 0)
	end
end

function GlideP_Hook_Cover(creature, framePointer)
	if not offsetsChecked then pcall(checkOffsets) end
	if stopped then return end
	local ok = pcall(coverDraw, creature, framePointer)
	if not ok then
		fail()
		pcall(writeShift, CELL.COVER, 0, 0)
	end
end

function GlideP_Hook_Effect(creature, framePointer)
	if not offsetsChecked then pcall(checkOffsets) end
	if stopped then return end
	local ok = pcall(effectDraw, creature, framePointer)
	if not ok then
		fail()
		pcall(writeShift, CELL.EFFECT, 0, 0)
	end
end

function GlideP_Hook_EffectGrid(creature)
	if not offsetsChecked then pcall(checkOffsets) end
	if stopped then return end
	local ok = pcall(gridDraw, creature)
	if not ok then
		fail()
		pcall(writeShift, CELL.GRID, 0, 0)
	end
end

-- The hooks. The registers listed at each hook are kept in the shadow space across the Lua call. Shadow space =
-- 8 per kept register + 32 for EEex_GenLuaCall's own use + 8 per Lua argument.
local SHADOW_FOR_CALL = 32
local REGISTER_SIZE = 8

local function ignoring(names)
	local list = {}
	for _, name in ipairs(names) do
		local register = EEex_HookIntegrityWatchdogRegister[name]
		if register ~= nil then list[#list + 1] = register end
	end
	return {{"hook_integrity_watchdog_ignore_registers", list}}
end

local function argRegister(register)
	return function(rspOffset) return {"mov qword ptr ss:[rsp+#$(1)], " .. register .. " #ENDL", {rspOffset}} end
end

-- A hook that calls luaName with the registers named in args. kept: the volatile registers saved around the
-- call. before, after: hook code run before the call (after the saves) and after the registers are back.
local function luaHook(site, ignore, kept, luaName, args, before, after)
	local saves, restores = {}, {}
	for index, register in ipairs(kept) do
		local slot = "#SHADOW_SPACE_BOTTOM(-" .. (index * REGISTER_SIZE) .. ")"
		saves[#saves + 1] = "mov qword ptr ss:[rsp+" .. slot .. "], " .. register .. "\n"
		table.insert(restores, 1, "mov " .. register .. ", qword ptr ss:[rsp+" .. slot .. "]\n")
	end
	local shadow = #kept * REGISTER_SIZE + SHADOW_FOR_CALL + #args * REGISTER_SIZE
	EEex_HookBeforeRestoreWithLabels(site.address, 0, #site.bytes, #site.bytes, ignoring(ignore),
		EEex_FlattenTable({
			{"#MAKE_SHADOW_SPACE(" .. shadow .. ")\n" .. table.concat(saves)},
			before,
			EEex_GenLuaCall(luaName, {["args"] = args}),
			{"call_error:\n" .. table.concat(restores)},
			after,
			{"#DESTROY_SHADOW_SPACE\n"},
		})
	)
end

-- Hook code: r10 := the cell; the shift at slot set to 0
local function zeroShift(slot)
	return {"mov r10, #$(1) ", {cell}, " #ENDL\nmov qword ptr ds:[r10+" .. slot .. "], 0\n"}
end

cell = EEex_Malloc(CELL.SIZE)
for offset = 0, CELL.SIZE - DWORD, DWORD do EEex_Write32(cell + offset, 0) end
scratch = EEex_Malloc(SCRATCH_SIZE)
lastCounted = EEex_Read32(cell + CELL.FRAME)

EEex_DisableCodeProtection()

-- The hook statements below run inside one function called with pcall; code protection is switched on again
-- even when one of them raises an error, and that error is then raised again.
local hooked, hookFailure = pcall(function()

-- CGameArea::Render, before its first list of objects is drawn: counts the screen frame in the cell. No Lua call,
-- no stack use.
EEex_HookBeforeRestoreWithLabels(HOOK_FRAME.address, 0, #HOOK_FRAME.bytes, #HOOK_FRAME.bytes, ignoring({"RAX", "RCX"}),
	{"mov rax, #$(1) ", {cell}, [[ #ENDL
		mov ecx, dword ptr ds:[rax]
		inc ecx
		mov dword ptr ds:[rax], ecx
	]]}
)

-- CVEFVidCell::Render, right after the drawn point was copied: rsi is the picture, edx and [rbp-41h] its x, ecx
-- its y. Kept: rcx, rdx, r8, r9, r11. The hook stores ecx to [rbp-3Dh], then adds the shift to edx and ecx and
-- stores both.
luaHook(HOOK_VIDCELL, {"RAX", "RCX", "RDX", "R10"}, {"rcx", "rdx", "r8", "r9", "r11"}, "GlideP_Hook_VidCell",
	{argRegister("rsi"), argRegister("rbp")},
	EEex_FlattenTable({{"mov dword ptr ss:[rbp-0x3D], ecx\n"}, zeroShift(CELL.VIDCELL)}),
	{"mov r10, #$(1) ", {cell}, " #ENDL\n" ..
		"add edx, dword ptr ds:[r10+" .. CELL.VIDCELL .. "]\n" ..
		"add ecx, dword ptr ds:[r10+" .. (CELL.VIDCELL + DWORD) .. "]\n" ..
		"mov dword ptr ss:[rbp-0x41], edx\n" ..
		"mov dword ptr ss:[rbp-0x3D], ecx\n"}
)

-- CGameSprite::RenderMirrorImage, after the image's point [rbp-11h], [rbp-0Dh] is complete: rbx is the creature.
-- Kept: rcx, rdx, r8, r9. The hook adds the shift to the point.
luaHook(HOOK_MIRROR, {"RAX", "R10", "R11"}, {"rcx", "rdx", "r8", "r9"}, "GlideP_Hook_Mirror",
	{argRegister("rbx"), argRegister("rbp")},
	zeroShift(CELL.MIRROR),
	{"mov r10, #$(1) ", {cell}, " #ENDL\n" ..
		"mov r11d, dword ptr ds:[r10+" .. CELL.MIRROR .. "]\n" ..
		"add dword ptr ss:[rbp-0x11], r11d\n" ..
		"mov r11d, dword ptr ds:[r10+" .. (CELL.MIRROR + DWORD) .. "]\n" ..
		"add dword ptr ss:[rbp-0xD], r11d\n"}
)

-- CGameSprite::RenderSpriteCover, right after the creature's position was read into esi (x) and r14d (y): rdi is
-- the creature. Kept: rax, rcx, rdx, r8, r9. The hook adds the shift to esi and r14d.
luaHook(HOOK_COVER, {"RSI", "R10", "R11", "R14"}, {"rax", "rcx", "rdx", "r8", "r9"}, "GlideP_Hook_Cover",
	{argRegister("rdi"), argRegister("rbp")},
	zeroShift(CELL.COVER),
	{"mov r10, #$(1) ", {cell}, " #ENDL\n" ..
		"add esi, dword ptr ds:[r10+" .. CELL.COVER .. "]\n" ..
		"add r14d, dword ptr ds:[r10+" .. (CELL.COVER + DWORD) .. "]\n"}
)

-- CGameSprite::RenderSpriteEffect, first way, right after the height offset came back in eax: rbx is the creature,
-- [rbp-31h] the drawn x. Kept: rax, rcx, rdx, r8, r9. The hook adds the shift to [rbp-31h] and eax.
luaHook(HOOK_EFFECT, {"RAX", "R10", "R11"}, {"rax", "rcx", "rdx", "r8", "r9"}, "GlideP_Hook_Effect",
	{argRegister("rbx"), argRegister("rbp")},
	zeroShift(CELL.EFFECT),
	{"mov r10, #$(1) ", {cell}, " #ENDL\n" ..
		"mov r11d, dword ptr ds:[r10+" .. CELL.EFFECT .. "]\n" ..
		"add dword ptr ss:[rbp-0x31], r11d\n" ..
		"add eax, dword ptr ds:[r10+" .. (CELL.EFFECT + DWORD) .. "]\n"}
)

-- CGameSprite::RenderSpriteEffect, second way (the effect's grid), right after the height offset came back in eax:
-- rbx is the creature, rsi points at its position. Kept: rax, rcx, rdx, r8, r9. The hook writes the shifted
-- point into the cell, points rsi at it and adds the y shift to eax.
luaHook(HOOK_GRID, {"RAX", "RSI", "R10", "R11"}, {"rax", "rcx", "rdx", "r8", "r9"}, "GlideP_Hook_EffectGrid",
	{argRegister("rbx")},
	zeroShift(CELL.GRID),
	{"mov r10, #$(1) ", {cell}, " #ENDL\n" ..
		"mov r11d, dword ptr ds:[rbx+0xC]\n" ..
		"add r11d, dword ptr ds:[r10+" .. CELL.GRID .. "]\n" ..
		"mov dword ptr ds:[r10+" .. CELL.GRID_POINT .. "], r11d\n" ..
		"mov r11d, dword ptr ds:[rbx+0x10]\n" ..
		"add r11d, dword ptr ds:[r10+" .. (CELL.GRID + DWORD) .. "]\n" ..
		"mov dword ptr ds:[r10+" .. (CELL.GRID_POINT + DWORD) .. "], r11d\n" ..
		"lea rsi, qword ptr ds:[r10+" .. CELL.GRID_POINT .. "]\n" ..
		"add eax, dword ptr ds:[r10+" .. (CELL.GRID + DWORD) .. "]\n"}
)

-- CGameSprite::RenderSpriteEffect, second way, after its loop: points rsi at the shifted point HOOK_GRID wrote and
-- adds the y shift to r8d. No Lua call, no stack use.
EEex_HookAfterRestoreWithLabels(HOOK_GRID_AFTER.address, 0, #HOOK_GRID_AFTER.bytes, #HOOK_GRID_AFTER.bytes,
	ignoring({"RSI", "R8", "R10"}),
	{"mov r10, #$(1) ", {cell}, " #ENDL\n" ..
		"lea rsi, qword ptr ds:[r10+" .. CELL.GRID_POINT .. "]\n" ..
		"add r8d, dword ptr ds:[r10+" .. (CELL.GRID + DWORD) .. "]\n"}
)

end)
if not hooked then
	-- Clears every hook label that a failed build of this file can leave defined.
	for _, label in ipairs({"hook_integrity_watchdog_ignore_registers", "hook_address", "return"}) do pcall(EEex_ClearAssemblyLabel, label) end
end
EEex_EnableCodeProtection()
if not hooked then error(hookFailure, 0) end

GlideP_Installed = true

-- Takes M_Glide.lua's body routine now if it is there, else once the menus are loaded, else at the first screen
-- frame.
tryWrap()
if EEex_Menu_AddAfterMainFileLoadedListener ~= nil then EEex_Menu_AddAfterMainFileLoadedListener(tryWrap) end
