-- Cave entrances: the game's own cave mark (its map legend's) at each way into a cave or other underground place
-- OpenMap draws, at an icon's size; its tooltip names Blizzard's caves. Read from the game's files (CavesData.lua,
-- tools/caves.py). From OpenMap's travel icons' zoom, as the zone crossings; and on the minimap.
local _, ns = ...
local API = OpenMapAPI
local S = OpenMap.MapStitch

local FROM = 2.5                 -- OpenMap's zoom its flight masters and docks show from
local ATLAS = "CaveUnderground-Up"

local function Enabled() return not (OpenMapPlusDB and OpenMapPlusDB.hideCaves) end

-- an entrance on OpenMap's world (u, v): within the game's map of the zone it's in, as OpenMap places that zone's
-- art (its continent-wide reckoning, S.FromYards, is only near enough to tell the zone)
local function World(e)
	local u, v = S.FromYards(e[1], e[2], e[3])
	local zone = u and API.MapAt(u, v)
	if zone then
		local _, pos = C_Map.GetMapPosFromWorldPos(e[1], CreateVector2D(e[2], e[3]), zone)
		local zu, zv
		if pos then zu, zv = API.WorldFromMap(zone, pos:GetXY()) end
		if zu then return zu, zv end
	end
	return u, v
end

local pins = {}
local placed = false
local function Update(layer)
	if not (Enabled() and (layer.zoom or FROM) >= FROM) then
		if placed then for _, pin in ipairs(pins) do pin:Hide() end placed = false end
		return
	end
	if placed and not layer.moved then return end
	placed = true
	for _, pin in ipairs(pins) do
		local e = pin.cave
		if not layer.stitched then
			layer:Place(pin, e[1], e[2], e[3])
		else
			if pin.u == nil then pin.u, pin.v = World(e) pin.u = pin.u or false end
			layer:Put(pin, pin.u or nil, pin.v)
		end
	end
end

-- a cave mark `size` across under `parent`, its tooltip its cave's name
local function Make(parent, e, size)
	local a = C_Texture.GetAtlasInfo(ATLAS)   -- (its own shape in an icon's square)
	local k = size / math.max(a.width, a.height)
	local pin = CreateFrame("Frame", nil, parent)
	pin:SetSize(size, size)
	pin:SetMouseClickEnabled(false)
	pin:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(e[4] or MAP_LEGEND_CAVE or "Cave", 1, 0.82, 0)
		GameTooltip:Show()
	end)
	pin:SetScript("OnLeave", GameTooltip_Hide)
	local icon = pin:CreateTexture(nil, "ARTWORK")
	icon:SetAtlas(ATLAS)
	icon:SetSize(a.width * k, a.height * k)
	icon:SetPoint("CENTER")
	pin.cave = e
	return pin
end

ns.OnMap(function()
	local layer = ns.NewLayer("PIN_FRAME_LEVEL_VEHICLE_BELOW_GROUP_MEMBER", Update)
	for _, e in ipairs(ns.CAVES) do pins[#pins + 1] = Make(layer.holder, e, ns.ICON_SIZE) end
end)

ns.OnStart(function()
	for _, e in ipairs(ns.CAVES) do ns.MinimapIcon(Make(Minimap, e, ns.MINIMAP_ICON), Enabled, e[1], e[2], e[3]) end
end)

API.RegisterMenuToggle("OpenMapPlus", {
	id = "caves",
	label = "Cave entrances",
	icon = "Interface\\AddOns\\OpenMapPlus\\Icon",
	section = "OpenMapPlus",
	get = Enabled,
	set = function(on)
		OpenMapPlusDB = OpenMapPlusDB or {}
		OpenMapPlusDB.hideCaves = not on or nil
		ns.MinimapRefresh()
	end,
})
