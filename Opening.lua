-- The map opens at once and whole. OpenMap sets the files of the art in view a few dozen a
-- frame as it opens (its loader, each fading in), holds the map out of sight a while, then fades it in: a patchwork
-- whenever that ran past the hold. Here every file the view wants is set the moment it's wanted, and the map shows
-- the first frame all of them are read in (IsObjectLoaded), at once, no fade; at the
-- latest after MOST. Its files are mostly in already (OpenMap's keep-warm and Warm.lua): a frame or two.
-- Other addons' icons (on the game's canvas) wait with the art, not over a blank map. OpenMap's menu stays closed.
local _, ns = ...
local mod = OpenMap:GetModule("worldmap")
local S = OpenMap.MapStitch

local MOST = 0.5                 -- seconds the map waits for its files at most (a slow disk never leaves it blank)

-- each texture shown under `frame`, till `fn` says stop
local function Each(frame, fn)
	for _, r in ipairs({ frame:GetRegions() }) do
		if r:IsShown() and r:IsObjectType("Texture") and fn(r) then return true end
	end
	for _, c in ipairs({ frame:GetChildren() }) do
		if c:IsShown() and Each(c, fn) then return true end
	end
end

-- a file waiting in OpenMap's loader, set now at the strength its fade ends at (the loader passes it by then)
local function SetNow(t)
	if t.omQueued and t.omFile then
		t:SetTexture(t.omFile, nil, nil, "TRILINEAR")
		t.omFile = nil
		t:SetAlpha(1)
	end
end
local function Loading(t) return t:GetTexture() ~= nil and not t:IsObjectLoaded() end

local g = S.gate
-- (the game's canvas held with OpenMap's art and icons; in a fight OpenMap's own view keeps it hidden)
local alpha = g.Alpha
function g.Alpha(a)
	alpha(a)
	WorldMapFrame:GetCanvas():SetAlpha(mod.OwnViewOn() and 0 or a)
end

local hold = g.frame:GetScript("OnUpdate")
g.frame:SetScript("OnUpdate", function(self, ...)
	local root, ready = S.Root(), false
	if root and S.Culled() then
		Each(root, SetNow)
		-- (and the loader's queue run through: till then OpenMap keeps its plainer baked tiles over the art)
		ready = not Each(root, Loading) and select(4, S.ArtStats()) == 0
	end
	-- (OpenMap's hold let go this frame, its fades finished, or not at all yet)
	g.SETTLE, g.MIN = math.huge, math.huge
	g.MOST = (ready or GetTime() - g.at >= MOST) and 0 or math.huge
	hold(self, ...)
	if g.fadeAt == GetTime() then
		g.Alpha(1)
		self:Hide()
	end
end)

ns.OnMap(function()
	WorldMapFrame:HookScript("OnHide", function() mod.db.menuOpen = false end)
end)
