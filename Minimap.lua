-- The icons on the minimap too: each at its world position round yours (UnitPosition), at the minimap's reach
-- (C_Minimap.GetViewRadius), turned with it when it turns with you (the game's Rotate Minimap), hidden past its edge,
-- with its feature off, and where the game gives no position (in a dungeon).
local _, ns = ...

ns.MINIMAP_ICON = 14             -- an icon's size on the minimap: the game's own tracking icons'

local fixed, moving = {}, {}     -- continent -> its icons; the icons that move (pin.where)
local view = {}                  -- the last frame's: x, y, continent, facing, reach, width (changed: all placed again)

-- (its pictures drawn where they are, not snapped to whole pixels: as you move, a snapped one stepped a pixel against
-- the minimap's ground, which moves smoothly, and the icons shook)
local function Add(pin, enabled)
	pin.enabled = enabled
	pin:Hide()
	for _, region in ipairs({ pin:GetRegions() }) do
		if region:IsObjectType("Texture") then
			region:SetSnapToPixelGrid(false)
			region:SetTexelSnappingBias(0)
		end
	end
end

-- `pin` (a child of Minimap) at a world point (continent, yards north, west) while enabled() says so
function ns.MinimapIcon(pin, enabled, cont, x, y)
	Add(pin, enabled)
	pin.x, pin.y = x, y
	fixed[cont] = fixed[cont] or {}
	table.insert(fixed[cont], pin)
end

-- at a point of a game map (0..1)
function ns.MinimapIconOnMap(pin, enabled, mapID, mx, my)
	local cont, pos = C_Map.GetWorldPosFromMapPos(mapID, CreateVector2D(mx, my))
	if pos then ns.MinimapIcon(pin, enabled, cont, pos:GetXY()) end
end

-- one that moves: where() gives its continent, x, y each frame
function ns.MinimapMover(pin, enabled, where)
	Add(pin, enabled)
	pin.where = where
	moving[#moving + 1] = pin
end

-- a feature switched on or off: placed again
function ns.MinimapRefresh() wipe(view) end

local function HideAll(list) for _, pin in ipairs(list or moving) do pin:Hide() end end

local function Update()
	local x0, y0, _, cont = UnitPosition("player")
	local facing = C_CVar.GetCVarBool("rotateMinimap") and GetPlayerFacing() or 0
	local reach, width = C_Minimap.GetViewRadius(), Minimap:GetWidth()
	if not (x0 and facing and reach and reach > 0) then
		if view.cont then HideAll(fixed[view.cont]) HideAll() wipe(view) end
		return
	end
	local changed = x0 ~= view.x or y0 ~= view.y or cont ~= view.cont or facing ~= view.facing or reach ~= view.reach
		or width ~= view.width
	if not changed and not moving[1] then return end
	if cont ~= view.cont and view.cont then HideAll(fixed[view.cont]) end
	if facing ~= view.facing then
		for _, list in pairs(fixed) do for _, pin in ipairs(list) do if pin.Turn then pin:Turn(facing) end end end
	end
	view.x, view.y, view.cont, view.facing, view.reach, view.width = x0, y0, cont, facing, reach, width
	local k, cs, sn = width / 2 / reach, math.cos(facing), math.sin(facing)
	local edge = width / 2 - ns.MINIMAP_ICON / 2
	local square = GetMinimapShape and GetMinimapShape() == "SQUARE"
	local function Place(pin, c, x, y)
		local on = c == cont and pin.enabled()
		if on then
			local dx, dy = (y0 - y) * k, (x - x0) * k          -- (east, north)
			dx, dy = dx * cs + dy * sn, dy * cs - dx * sn       -- (turned with the minimap: your facing up)
			if square then on = math.max(math.abs(dx), math.abs(dy)) <= edge else on = dx * dx + dy * dy <= edge * edge end
			if on then pin:SetPoint("CENTER", Minimap, "CENTER", dx, dy) end
		end
		pin:SetShown(on)
	end
	if changed then for _, pin in ipairs(fixed[cont] or {}) do Place(pin, cont, pin.x, pin.y) end end
	for _, pin in ipairs(moving) do Place(pin, pin.where()) end
end

ns.OnStart(function() CreateFrame("Frame", nil, Minimap):SetScript("OnUpdate", Update) end)
