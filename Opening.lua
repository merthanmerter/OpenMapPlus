-- The map shows the moment it opens: OpenMap's hold (its art and icons out of sight, up to 0.7 s, while the files load,
-- then faded in) is skipped, and pieces still loading come in as OpenMap's loader fades them. OpenMap's menu stays closed.
-- And it reopens on the map the game puts up (yours), as the game's map does: a view kept from before on another map
-- (the world's, a continent's) had OpenMap switch to that map after, every addon's icons and the quest log built again.
local _, ns = ...
local S = OpenMap.MapStitch
local mod = OpenMap:GetModule("worldmap")

local ENTER, LEAVE = 0.9, 0.7    -- (OpenMap's: a map is the view's from this share of its fit zoom; the one up till that)

S.Gate = function() end

-- the map OpenMap would put up for the view (u, v, zoom) with `current` up (its PickMap)
local function MapFor(u, v, zoom, current)
	local pick = S.WORLD
	for _, id in ipairs(S.ChainAt(u, v)) do
		local info = id ~= S.WORLD and C_Map.GetMapInfo(id)
		if info and (info.mapType == Enum.UIMapType.Continent or info.mapType == Enum.UIMapType.Zone)
			and S.Rect(id) and S.ArtSize(id) and S.Stitched(id, true)
			and zoom >= mod.FitZoom(id) * (id == current and LEAVE or ENTER) then
			pick = id
		end
	end
	return pick
end

-- (OpenMap's reopening view, for the map the game opened on: one of another map's is that map's whole, about the
-- same point when it's in it)
local SavedView = mod.SavedView
function mod.SavedView(mapID, onlySaved)
	local u, v, zoom = SavedView(mapID, onlySaved)
	if not (u and mapID and mod.db.autoSwitch) or MapFor(u, v, zoom, mapID) == mapID then return u, v, zoom end
	local fit = mod.FitZoom(mapID)
	if tContains(S.ChainAt(u, v), mapID) then return u, v, math.max(zoom, fit) end
	local l, r, t, b = S.Rect(mapID)
	if l then return (l + r) / 2, (t + b) / 2, fit end
	return u, v, zoom
end

ns.OnMap(function()
	WorldMapFrame:HookScript("OnHide", function() mod.db.menuOpen = false end)
end)

-- (an earlier build turned OpenMap's "Load the zone in view" off: given back once)
ns.OnStart(function()
	if OpenMapPlusDB and OpenMapPlusDB.steadyMap then
		OpenMapPlusDB.steadyMap = nil
		mod.db.autoSwitch = true
	end
end)
