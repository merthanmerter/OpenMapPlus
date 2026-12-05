-- The map shows the moment it opens: OpenMap's hold (its art and icons out of sight, up to 0.7 s, while the files load,
-- then faded in) is skipped, and pieces still loading come in as OpenMap's loader fades them. OpenMap's menu stays closed.
-- And it opens on the map its view shows: the game puts up your zone, OpenMap the view kept from before (the world's,
-- a continent's), and its switch to that map came 0.6 s later, your zone's name and quests showing till then.
local _, ns = ...
local API = OpenMapAPI
local S = OpenMap.MapStitch
local mod = OpenMap:GetModule("worldmap")

local ENTER, LEAVE = 0.9, 0.7    -- (OpenMap's: a map is the view's from this share of its fit zoom; the one up till that)

OpenMap.MapStitch.Gate = function() end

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

ns.OnMap(function()
	local map = WorldMapFrame
	map:HookScript("OnShow", function()
		if InCombatLockdown() or not mod.db.autoSwitch or mod.Following() then return end
		local u, v, zoom = API.GetView()
		if not u then return end
		local target = MapFor(u, v, zoom, map:GetMapID())
		if target ~= map:GetMapID() and pcall(map.SetMapID, map, target) then mod.ShowNow(u, v, zoom) end
	end)
	map:HookScript("OnHide", function() mod.db.menuOpen = false end)
end)

-- (an earlier build turned OpenMap's "Load the zone in view" off: given back once)
ns.OnStart(function()
	if OpenMapPlusDB and OpenMapPlusDB.steadyMap then
		OpenMapPlusDB.steadyMap = nil
		mod.db.autoSwitch = true
	end
end)
