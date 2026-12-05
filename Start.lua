-- OpenMapPlus works only with OpenMap running: without the addon it isn't loaded (the toc's Dependencies), and with
-- OpenMap turned off in its options ("Enable OpenMap") nothing of it is put on the game's map or minimap.
-- ns.OnStart(fn): fn runs once OpenMap has started (at login), if OpenMap is on; ns.OnMap(fn): then, once the game's
-- map is loaded too.
local _, ns = ...
local mod = OpenMap:GetModule("worldmap")

local starting, waiting = {}, {}
function ns.OnStart(fn) starting[#starting + 1] = fn end
function ns.OnMap(fn) waiting[#waiting + 1] = fn end

EventUtil.RegisterOnceFrameEventAndCallback("PLAYER_LOGIN", function()
	-- (the next frame: after OpenMap's own login, where it starts)
	C_Timer.After(0, function()
		if not mod.enabled then return end
		for _, fn in ipairs(starting) do fn() end
		EventUtil.ContinueOnAddOnLoaded("Blizzard_WorldMap", function()
			for _, fn in ipairs(waiting) do fn() end
		end)
	end)
end)

