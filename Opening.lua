-- The map shows the moment it opens: OpenMap's hold (its art and icons out of sight, up to 0.7 s, while the files load,
-- then faded in) is skipped, and pieces still loading come in as OpenMap's loader fades them. OpenMap's menu stays closed.
-- And a view kept from before on another map than the game opens on (yours): the world's, a continent's, is on its own
-- map at once, not your zone's name and quests up till OpenMap's switch 0.6 s later.
local _, ns = ...
local S = OpenMap.MapStitch
local mod = OpenMap:GetModule("worldmap")

local LEAVE = 0.7    -- (OpenMap's: the map up stays the view's down to this share of its fit zoom)

S.Gate = function() end

-- the map a reopened view (u, v, zoom) was on (OpenMap's PickMap, as if each map were the one up: the game's map
-- isn't the one it was left on. With a new map's stricter share, a view left on its zone opened on the continent)
local function MapFor(u, v, zoom)
	local pick = S.WORLD
	for _, id in ipairs(S.ChainAt(u, v)) do
		local info = id ~= S.WORLD and C_Map.GetMapInfo(id)
		if info and (info.mapType == Enum.UIMapType.Continent or info.mapType == Enum.UIMapType.Zone)
			and S.Rect(id) and S.ArtSize(id) and S.Stitched(id, true) and zoom >= mod.FitZoom(id) * LEAVE then
			pick = id
		end
	end
	return pick
end

-- the view a switch of ours is for, while the new map's icons are placed: as OpenMap's own switch has it (mod.PinView).
-- Read from the canvas then, it was the new map whole (Blizzard's reset), and every addon's icons were placed for that,
-- then flew to their places
local switchView
local PinView = mod.PinView
function mod.PinView()
	if not switchView then return PinView() end
	local hu, hv = mod.ViewHalfExtents(switchView[3])
	return switchView[1], switchView[2], hu, hv
end

-- the map the view shows put up now, not by OpenMap's switch 0.6 s later
local function Follow()
	local map = WorldMapFrame
	if not map:IsShown() or InCombatLockdown() or not mod.db.autoSwitch or mod.Following() then return end
	local u, v, zoom = OpenMapAPI.GetView()
	if not u then return end
	local target = MapFor(u, v, zoom)
	if target == map:GetMapID() then return end
	switchView = { u, v, zoom }
	local ok = pcall(map.SetMapID, map, target)
	if ok then mod.ShowNow(u, v, zoom) end
	switchView = nil
end

-- (the view kept, "When reopening the map": put up as the map opens, or by OpenMap's ShowNow a frame after)
local openedAt = -1
hooksecurefunc(mod, "ShowNow", function() if GetTime() - openedAt < 0.5 then Follow() end end)

-- (OpenMap's view reset as the map opens on another map than the one it was left on, the world's say: the game's map
-- whole, its art loaded for nothing, then the view kept a frame later. The view kept at once, its own map put up
-- with it as the map opens, Follow)
local opening = true
local ReturnView = mod.ReturnView or function() end
function mod.ReturnView(mapID)
	local u, v, zoom = ReturnView(mapID)
	if u or not opening then return u, v, zoom end
	return mod.SavedView(mapID, true)
end

ns.OnMap(function()
	WorldMapFrame:HookScript("OnShow", function()
		opening = false
		openedAt = GetTime()
		Follow()
	end)
	WorldMapFrame:HookScript("OnHide", function()
		opening = true
		mod.db.menuOpen = false
	end)
end)

-- (an earlier build turned OpenMap's "Load the zone in view" off: given back once)
ns.OnStart(function()
	if OpenMapPlusDB and OpenMapPlusDB.steadyMap then
		OpenMapPlusDB.steadyMap = nil
		mod.db.autoSwitch = true
	end
end)
