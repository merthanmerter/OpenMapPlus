-- The map shows the moment it opens: OpenMap's hold (its art and icons out of sight, up to 0.7 s, while the files load,
-- then faded in) is skipped, and pieces still loading come in as OpenMap's loader fades them. OpenMap's menu stays closed.
local _, ns = ...
local mod = OpenMap:GetModule("worldmap")

OpenMap.MapStitch.Gate = function() end

ns.OnMap(function()
	WorldMapFrame:HookScript("OnHide", function() mod.db.menuOpen = false end)
end)
