-- The map shows the moment it opens: OpenMap's hold (its art and icons out of sight, up to 0.7 s, while the files load,
-- then faded in) is skipped, and pieces still loading come in as OpenMap's loader fades them. OpenMap's menu stays closed.
-- And a view kept from before on another map than the game opens on (yours): the world's, a continent's, is on its own
-- map at once, not your zone's name and quests up till OpenMap's switch 0.6 s later.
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

-- (OpenMap's keep-warm: the files held while the map is closed, the game dropping the rest, so it opens with its art
-- in. At a session's first opening it held your zone's alone, and the view kept, wider or elsewhere, came in late:
-- the zones under that view, from its middle out, then yours)
local WarmFiles = S.WarmFiles
function S.WarmFiles(mapID, most)
	local files, seen = {}, {}
	local function Add(id)
		if seen[id] then return end
		seen[id] = true
		for _, file in ipairs(WarmFiles(id, most - #files)) do files[#files + 1] = file end
	end
	local u, v, zoom = mod.SavedView(mapID)
	if u then
		local hu, hv = mod.ViewHalfExtents(zoom)
		for ring = 0, 2 do
			for i = -ring, ring do
				for j = -ring, ring do
					if math.max(math.abs(i), math.abs(j)) == ring then
						local chain = S.ChainAt(u + i * hu / 2, v + j * hv / 2)
						Add(chain[#chain])
					end
				end
			end
		end
	end
	Add(mapID)
	return files
end

-- the map the view shows put up now, not by OpenMap's switch 0.6 s later
local function Follow()
	local map = WorldMapFrame
	if not map:IsShown() or InCombatLockdown() or not mod.db.autoSwitch or mod.Following() then return end
	local u, v, zoom = OpenMapAPI.GetView()
	if not u then return end
	local target = MapFor(u, v, zoom, map:GetMapID())
	if target ~= map:GetMapID() and pcall(map.SetMapID, map, target) then mod.ShowNow(u, v, zoom) end
end

-- (the view kept, "When reopening the map": put up as the map opens, or by OpenMap's ShowNow a frame after)
local openedAt = -1
hooksecurefunc(mod, "ShowNow", function() if GetTime() - openedAt < 0.5 then Follow() end end)

ns.OnMap(function()
	WorldMapFrame:HookScript("OnShow", function()
		openedAt = GetTime()
		Follow()
	end)
	WorldMapFrame:HookScript("OnHide", function() mod.db.menuOpen = false end)
end)

-- (an earlier build turned OpenMap's "Load the zone in view" off: given back once)
ns.OnStart(function()
	if OpenMapPlusDB and OpenMapPlusDB.steadyMap then
		OpenMapPlusDB.steadyMap = nil
		mod.db.autoSwitch = true
	end
end)
