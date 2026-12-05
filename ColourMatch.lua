-- OpenMap's colour matching off for good, and its setting gone from OpenMap's options and menu: it left some areas'
-- art faint. (OpenMap's own setting is left as it is: without OpenMapPlus it applies again)
local mod = OpenMap:GetModule("worldmap")
local S = OpenMap.MapStitch

local applyGrade = S.ApplyGrade
function S.ApplyGrade(_, ...) return applyGrade(0, ...) end

local options = mod.Options
function mod:Options(...)
	local opts = options(self, ...)
	opts.colorMatch = nil
	return opts
end
