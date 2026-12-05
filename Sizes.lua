-- Every icon on the map reads as one size, the innkeeper's (ns.ICON_SIZE), a fifth bigger (GROW). OpenMap sizes each of its own so its art
-- does (a dungeon's swirl is small in its box: 26), all but its flight masters, a size up and outlined in dark: held at
-- the innkeeper's, without the outline. Other addons' icons (Questie's, HereBeDragons') are fitted to it on screen,
-- one size at every zoom as OpenMap's are; OpenMapPlus's own are at it (Layer.lua).
local _, ns = ...
local mod = OpenMap:GetModule("worldmap")
local S = OpenMap.MapStitch

local GROW = 1.2                 -- every icon this much bigger than OpenMap's own size, its Icon size setting on top

-- (OpenMap's icons are at S.iconScale, and OpenMapPlus's and other addons' at it too: ns.IconScale)
local setIconScale = S.SetIconScale
function S.SetIconScale(k) setIconScale((tonumber(k) or 1) * GROW) end
ns.OnMap(function() S.SetIconScale(mod.db.iconScale) end)

-- OpenMap's fishing and pet trainers: the game's own emblems (in this client's atlases), as its other trainers', not a
-- square spell icon with its dark ground filling the whole box (its texture stays the fallback)
local EMBLEM = { prof_fishing = "Mobile-Fishing", petTrainer = "Mobile-Pets" }
for _, kind in ipairs(mod.TOWNSFOLK) do
	if EMBLEM[kind.key] then kind.look.atlas, kind.look.size = EMBLEM[kind.key], 20 end
end

-- (OpenMap sizes them again as they're learned: held at it all the same)
local RealSetSize = CreateFrame("Frame").SetSize
local function SetSize(pin) RealSetSize(pin, ns.ICON_SIZE, ns.ICON_SIZE) end

hooksecurefunc(mod, "BuildFlights", function()
	local set = S.PinSets().flight
	for _, pin in ipairs(set and set.pins or {}) do
		pin.SetSize = SetSize
		SetSize(pin)
		if pin.shadow then pin.shadow:Hide() end
	end
end)

-- another addon's icon frame (HereBeDragons' pin.icon) scaled so its width on screen is an icon's, again whenever its
-- addon resizes it (Questie does on each map, bigger on a zone's). Its pin keeps one size on screen (HereBeDragons'
-- grew a fifth as the map zoomed in), set now (the map would set it the next frame: a pin taken from its pool still
-- had the scale of the zoom it was last placed at)
local function Scale(icon, w)
	local pin = icon:GetParent()
	if pin and pin.icon == icon and w and w > 0 then
		icon:SetScale(ns.ICON_SIZE * ns.IconScale() / (w * pin:GetEffectiveScale()))
	end
end
local watched = setmetatable({}, { __mode = "k" })
local function Fit(_, pin)
	if issecurevariable(pin, "pinTemplate") then return end
	local icon = pin.icon
	if type(icon) ~= "table" or icon == pin or not (icon.SetScale and icon.GetWidth and icon.HookScript) then return end
	pin:SetScalingLimits(1, 1, 1)
	-- (not before the map has its zoom levels: a pin added while it has no map yet errors in Blizzard's scale; the map
	-- sets it as it places it then)
	local levels = WorldMapFrame.ScrollContainer.zoomLevels
	if levels and levels[1] then pin:ApplyCurrentScale() end
	Scale(icon, icon:GetWidth())
	if not watched[icon] then
		watched[icon] = true
		icon:HookScript("OnSizeChanged", Scale)
	end
end

ns.OnMap(function() hooksecurefunc(WorldMapFrame, "RegisterPin", Fit) end)
