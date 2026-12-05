-- A layer of icons on the world map at every zoom, on OpenMap's own icons' scale. On OpenMap's stitched map as OpenMap
-- keeps its own: each icon hangs from a hidden anchor at its world point in OpenMap's art, on a frame over the map's
-- view that never scales, so a zoom or pan re-places nothing (the game only moves them), in cells of the world shown
-- near the view only. On the game's own map: placed on its canvas through C_Map, again whenever the canvas changes.
local _, ns = ...
local API = OpenMapAPI
local S = OpenMap.MapStitch
local mod = OpenMap:GetModule("worldmap")

ns.ICON_SIZE = 16                -- every place icon's size: OpenMap's innkeeper's (Sizes.lua)

local CELL = 0.04                -- world share a cell of icons covers (OpenMap's pin cells')
local MARGIN = 0.35              -- view share past each side its cells still show (OpenMap's cull margin)
local OVER = {                   -- a layer's place among OpenMap's icon sets (theirs at 1 to 5), by its canvas level
	PIN_FRAME_LEVEL_VEHICLE_BELOW_GROUP_MEMBER = 3,
	PIN_FRAME_LEVEL_VEHICLE_ABOVE_GROUP_MEMBER = 5,
}

local root, W, H                 -- OpenMap's art frame and the world's size in its units (the anchors' frame)
local layers, box = {}, {}       -- every layer; the world box (u0, v0, u1, v1) its cells show in, none before a view

-- an icon's scale on screen: OpenMap's own icons' (their layer's, times its icon-size setting)
function ns.IconScale()
	local _, pinRoot = S.Roots()
	return (pinRoot or WorldMapFrame.ScrollContainer):GetEffectiveScale() * (S.iconScale or 1)
end

local Layer = {}
Layer.__index = Layer

-- `update(layer)` runs every frame the map shows; `level` is the canvas's pin level the icons go at
function ns.NewLayer(level, update)
	local map = WorldMapFrame
	local self = setmetatable({ map = map, levelName = level, cells = {} }, Layer)
	layers[#layers + 1] = self
	self.frame = CreateFrame("Frame", nil, map:GetCanvas())
	self.frame:SetAllPoints()
	self.holder = CreateFrame("Frame", nil, self.frame)
	self.holder:SetSize(1, 1)
	self.holder:SetPoint("TOPLEFT")
	-- (on the map, not the layer: the layer goes with OpenMap's canvas, hidden as its fight ends)
	CreateFrame("Frame", nil, map):SetScript("OnUpdate", function()
		self:Begin()
		update(self)
	end)
	return self
end

local function Here(cell)
	return not box[1] or cell.u0 + CELL > box[1] and cell.u0 < box[3] and cell.v0 + CELL > box[2] and cell.v0 < box[4]
end

-- the cells near OpenMap's view shown, the others hidden (laid out on no frame of a zoom or pan): on its every view
tinsert(S.viewHooks, function(u, v, hu, hv)
	local r = 1 + 2 * MARGIN
	box[1], box[2], box[3], box[4] = u - hu * r, v - hv * r, u + hu * r, v + hv * r
	for _, layer in ipairs(layers) do
		for _, cell in pairs(layer.cells) do
			local here = Here(cell)
			if cell.here ~= here then
				cell.here = here
				cell:SetShown(here)
			end
		end
	end
end)

-- on OpenMap's map: its icon frame at its icon scale
function Layer:OnWorld(pinRoot)
	local world = self.world
	if not world then
		root, W, H = S.Roots(), S.ArtSize(S.WORLD)
		world = CreateFrame("Frame", nil, pinRoot)
		world:SetAllPoints()
		world:SetFrameLevel(pinRoot:GetFrameLevel() + OVER[self.levelName])
		self.world = world
	end
	local k = S.iconScale or 1
	if world:GetScale() ~= k then world:SetScale(k) end
end

-- on the game's own map (or OpenMap's fight canvas): the layer on the canvas, its icons sized on screen
function Layer:OnCanvas()
	local frame = self.frame
	local own, _, level, strata = mod.OwnCanvas()
	local canvas = own or self.map:GetCanvas()
	if frame:GetParent() ~= canvas then
		frame:SetParent(canvas)
		frame:SetAllPoints()
		frame:SetFrameStrata(strata or canvas:GetFrameStrata())
	end
	-- (read every time: OpenMap adds its art's levels under this one when the map first opens)
	level = own and level + 1 or self.map:GetPinFrameLevelsManager():GetValidFrameLevel(self.levelName)
	if frame:GetFrameLevel() ~= level then frame:SetFrameLevel(level) end
	local scale = ns.IconScale() / frame:GetEffectiveScale()
	if scale ~= self.scale then self.holder:SetScale(scale) end
	local w, h = frame:GetSize()
	local mapID = self.map:GetMapID()
	self.moved = self.moved or scale ~= self.scale or w ~= self.w or h ~= self.h or mapID ~= self.mapID
		or canvas ~= self.canvas
	self.scale, self.w, self.h, self.mapID, self.canvas = scale, w, h, mapID, canvas
end

-- the view as it is this frame: `self.zoom` (OpenMap's, nil on the game's own map); `self.moved` when the icons must
-- be placed again (on OpenMap's map only as the layer comes onto it: a zoom or pan moves them by their anchors)
function Layer:Begin()
	local _, _, zoom = API.GetView()
	local _, pinRoot = S.Roots()
	local stitched = API.IsStitched() and S.IsBuilt() and pinRoot ~= nil
	self.moved = stitched ~= self.stitched
	self.zoom, self.stitched = zoom, stitched
	if stitched then self:OnWorld(pinRoot) else self:OnCanvas() end
end

-- the cell of OpenMap's map an icon at world (u, v) goes in
function Layer:Cell(u, v)
	local i, j = math.floor(u / CELL), math.floor(v / CELL)
	local key = i * 4096 + j
	local cell = self.cells[key]
	if not cell then
		cell = CreateFrame("Frame", nil, self.world)
		cell:SetAllPoints()
		cell.u0, cell.v0 = i * CELL, j * CELL
		cell.here = Here(cell)
		cell:SetShown(cell.here)
		self.cells[key] = cell
	end
	return cell
end

-- a world point (continent, yards) in the layer's space: OpenMap's world (u, v), else the canvas (0..1 of it, nil off
-- the map shown)
function Layer:Point(cont, x, y)
	if self.stitched then return S.FromYards(cont, x, y) end
	if not self.mapID then return end
	local _, pos = C_Map.GetMapPosFromWorldPos(cont, CreateVector2D(x, y), self.mapID)
	if not pos then return end
	local cx, cy = pos:GetXY()
	if cx >= 0 and cx <= 1 and cy >= 0 and cy <= 1 then return cx, cy end
end

-- a point of a game map (0..1) in the layer's space. On OpenMap's map through that map's own place on it, as OpenMap
-- places its own icons: a world position (above) is only as near as the continent's corners say, and on WoW Forever a
-- zone's crossing came out in the sea
function Layer:PointOnMap(mapID, x, y)
	if self.stitched then return API.WorldFromMap(mapID, x, y) end
	local cont, pos = C_Map.GetWorldPosFromMapPos(mapID, CreateVector2D(x, y))
	if pos then return self:Point(cont, pos:GetXY()) end
end

-- `pin` (made under self.holder) at a point of the layer's space, hidden for none
function Layer:Put(pin, x, y)
	if not x then
		pin:Hide()
		return
	end
	if self.stitched then
		if pin.au ~= x or pin.av ~= y then
			local a = pin.anchor
			if not a then
				a = root:CreateTexture(nil, "BACKGROUND")
				a:Hide()            -- (a shown one is laid out on every frame of a zoom)
				a:SetSize(0.01, 0.01)
				pin.anchor = a
			end
			a:SetPoint("TOPLEFT", root, "TOPLEFT", x * W, -y * H)
			pin.au, pin.av = x, y
			local cell = self:Cell(x, y)
			if pin:GetParent() ~= cell then
				pin:SetParent(cell)
				pin:ClearAllPoints()
				pin:SetPoint("CENTER", a, "TOPLEFT")
			end
		end
	else
		if pin:GetParent() ~= self.holder then
			pin:SetParent(self.holder)
			pin:ClearAllPoints()
			pin.au = nil
		end
		pin:SetPoint("CENTER", self.holder, "TOPLEFT", x * self.w / self.scale, -y * self.h / self.scale)
	end
	pin:Show()
end

-- `pin` at a world point, hidden when it isn't on the map
function Layer:Place(pin, cont, x, y) self:Put(pin, self:Point(cont, x, y)) end

-- `pin` at a point of a game map (0..1), hidden when it isn't on the map
function Layer:PlaceOnMap(pin, mapID, x, y) self:Put(pin, self:PointOnMap(mapID, x, y)) end
