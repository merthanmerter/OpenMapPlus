-- The map shows the moment it opens: OpenMap's hold (its art and icons out of sight, up to 0.7 s, while the files load,
-- then faded in) is skipped, and pieces still loading come in as OpenMap's loader fades them. OpenMap's menu stays closed.
local _, ns = ...
local mod = OpenMap:GetModule("worldmap")

OpenMap.MapStitch.Gate = function() end

-- The map keeps the zone it opened on: OpenMap's "Load the zone in view" changed the map under you a moment after it
-- stopped moving, and the quest log, the breadcrumb and every addon's icons were rebuilt each time (a hitch). Turned
-- off once; it stays OpenMap's own switch.
ns.OnStart(function()
	OpenMapPlusDB = OpenMapPlusDB or {}
	if OpenMapPlusDB.steadyMap then return end
	OpenMapPlusDB.steadyMap = true
	mod.db.autoSwitch = false
end)

ns.OnMap(function()
	WorldMapFrame:HookScript("OnHide", function() mod.db.menuOpen = false end)
end)
