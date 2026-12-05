-- The map opens whole, at once. OpenMap holds its art out of sight as the map opens until nothing new has been
-- wanted for a moment (its SETTLE), then fades it in, while its loader sets the files a few dozen a frame, each
-- fading in. Here every file the view wants is set the moment it's wanted, OpenMap's hold also waits till all
-- those shown are read in (IsObjectLoaded; never past its MOST), and the map shows without the fade. Other addons'
-- icons (on the game's canvas) wait with the art, not over a blank map. OpenMap's menu stays closed.
local _, ns = ...
local mod = OpenMap:GetModule("worldmap")
local S = OpenMap.MapStitch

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

local SETTLE = g.SETTLE
local hold = g.frame:GetScript("OnUpdate")
g.frame:SetScript("OnUpdate", function(self, ...)
	local root, loading = S.Root(), false
	if root then
		Each(root, SetNow)
		loading = Each(root, Loading)
	end
	g.SETTLE = loading and math.huge or SETTLE
	hold(self, ...)
	if g.fadeAt == GetTime() then             -- (let go this frame: in at once, not faded)
		g.Alpha(1)
		self:Hide()
	end
end)

ns.OnMap(function()
	WorldMapFrame:HookScript("OnHide", function() mod.db.menuOpen = false end)
end)

