-- Zone crossings: an arrow where each road or path leaves a zone, turned the way it leads, in the game's own gold
-- waypoint arrow at an icon's size. Its tooltip names where it goes with that zone's levels as OpenMap's zone label
-- shows them; a click shows that zone. From OpenMap's travel icons' zoom (its flight masters' and docks').
-- The crossings are UnrealWorld's (ExitsData.lua).
local _, ns = ...
local API = OpenMapAPI
local OM = OpenMap
local mod = OM:GetModule("worldmap")

local FROM = 2.5                 -- OpenMap's zoom its flight masters and docks show from
local ARROW = "Navigation-Tracked-Arrow"   -- (pointing up)

local function Enabled() return not (OpenMapPlusDB and OpenMapPlusDB.hideExits) end

local function Tip(pin)
	local e = pin.exit
	local info = C_Map.GetMapInfo(e[4])
	local name = e[6] or info and info.name or UNKNOWN
	local lv = OM.MapLevels and OM.MapLevels[e[4]]
	if lv and lv[1] and lv[2] then   -- (as OpenMap's own zone label: "Zone (lo-hi)")
		local code, range = mod.LevelColor(lv[1], lv[2])
		name = ("%s %s(%s)|r"):format(name, code, range)
	end
	GameTooltip:SetText(name, 1, 0.82, 0)
	if e[5] then GameTooltip:AddLine(e[5], 0.9, 0.9, 0.9, true) end
	GameTooltip:Show()
end

-- the zone it leads to: centred on the stitched map at the zoom it's at, else the game's map of it
local function Go(pin)
	local to = pin.exit[4]
	local u, v = API.WorldFromMap(to, 0.5, 0.5)
	if not (u and API.ShowWorld(u, v)) then WorldMapFrame:SetMapID(to) end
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
	for _, pin in ipairs(pins) do layer:PlaceOnMap(pin, pin.map, pin.exit[1], pin.exit[2]) end
end

-- an arrow `size` across under `parent`, for the crossing `e` out of the zone `from`
local function Make(parent, from, e, size)
	local a = C_Texture.GetAtlasInfo(ARROW)   -- (its own shape in an icon's square)
	local k = size / math.max(a.width, a.height)
	local pin = CreateFrame("Frame", nil, parent)
	pin:SetSize(size, size)
	pin:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_RIGHT") Tip(self) end)
	pin:SetScript("OnLeave", GameTooltip_Hide)
	if parent == Minimap or e[4] == from or not C_Map.GetMapInfo(e[4]) then
		pin:SetMouseClickEnabled(false)   -- (a path within the zone, or a place without a map: nowhere to show)
	else
		pin:SetScript("OnMouseUp", function(self, button) if button == "LeftButton" then Go(self) end end)
	end
	pin.icon = pin:CreateTexture(nil, "ARTWORK")
	pin.icon:SetAtlas(ARROW)
	pin.icon:SetSize(a.width * k, a.height * k)
	pin.icon:SetPoint("CENTER")
	pin.icon:SetRotation(e[3])
	pin.exit, pin.map = e, from
	return pin
end

ns.OnMap(function()
	local layer = ns.NewLayer("PIN_FRAME_LEVEL_VEHICLE_BELOW_GROUP_MEMBER", Update)
	for from, exits in pairs(ns.EXITS) do
		for _, e in ipairs(exits) do pins[#pins + 1] = Make(layer.holder, from, e, ns.ICON_SIZE) end
	end
end)

-- on the minimap; turned with it when it turns with you
local function Turn(pin, facing) pin.icon:SetRotation(pin.exit[3] - facing) end
ns.OnStart(function()
	for from, exits in pairs(ns.EXITS) do
		for _, e in ipairs(exits) do
			local pin = Make(Minimap, from, e, ns.MINIMAP_ICON)
			pin.Turn = Turn
			ns.MinimapIconOnMap(pin, Enabled, from, e[1], e[2])
		end
	end
end)

API.RegisterMenuToggle("OpenMapPlus", {
	id = "exits",
	label = "Zone crossings",
	icon = "Interface\\AddOns\\OpenMapPlus\\Icon",
	section = "OpenMapPlus",
	get = Enabled,
	set = function(on)
		OpenMapPlusDB = OpenMapPlusDB or {}
		OpenMapPlusDB.hideExits = not on or nil
		ns.MinimapRefresh()
	end,
})
