-- The map opening: OpenMap holds its art and icons out of sight while the files load, then fades them in. Here other
-- addons' icons (on the game's canvas) wait with them, not over a blank map, and the map shows at once when OpenMap
-- lets go, not faded in. OpenMap's menu stays closed.
local _, ns = ...
local mod = OpenMap:GetModule("worldmap")
local S = OpenMap.MapStitch

local g = S.gate
-- (in a fight OpenMap's own view keeps the game's canvas hidden)
local alpha = g.Alpha
function g.Alpha(a)
	alpha(a)
	WorldMapFrame:GetCanvas():SetAlpha(mod.OwnViewOn() and 0 or a)
end

local hold = g.frame:GetScript("OnUpdate")
g.frame:SetScript("OnUpdate", function(self, ...)
	hold(self, ...)
	if g.fadeAt == GetTime() then             -- (let go this frame)
		g.Alpha(1)
		self:Hide()
	end
end)

ns.OnMap(function()
	WorldMapFrame:HookScript("OnHide", function() mod.db.menuOpen = false end)
end)
