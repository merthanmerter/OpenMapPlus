-- Files kept loaded so the map never waits on them, held as OpenMap's keep-warm holds its own (Extras.lua): drawn, a
-- pixel across, added as black at almost no alpha (a hidden texture lets its file go), set STEP a frame.
-- The minimap's smaller copies (OpenMap's MapMiniLOD, 152 files), while the map is open, as a map keeps its
-- coarse layers: a zoom out of the game's own tiles never waits on their files, the painted map showing through the gap.
-- The map window's own art, always. And while it's closed, the zones under the view it reopens on and round yours:
-- OpenMap keeps your zone's (mod.WarmAround, from login and on each new zone), but the view takes in your neighbours
-- too, or is another place's ("Always remember"), whose art came in a moment late.
local _, ns = ...
local OM = OpenMap
if not (OM and OM.MapMinimapLOD and OM.Media and OM.MapStitch and OM.MapStitch.SetView and OM.MapStitch.softIn) then return end
local mod = OM:GetModule("worldmap")
local S = OM.MapStitch

local STEP = 8
local AROUND = 0.5               -- how far round your zone its neighbours are taken in, of its size each side
local MOST = 500                 -- neighbours' files held at most

-- a frame of held files: Hold(list) sets its textures to them STEP a frame (and lets go of the rest)
local function Holder(parent)
	local frame = CreateFrame("Frame", nil, parent)
	frame:SetFrameStrata("BACKGROUND")
	frame:SetSize(1, 1)
	frame:SetPoint("BOTTOMLEFT", UIParent)
	local slots, files, done = {}, {}, 0
	frame:SetScript("OnUpdate", function(self)
		if InCombatLockdown() then return end              -- (as OpenMap's: not a few ms a frame in a fight)
		for i = done + 1, math.min(done + STEP, #files) do
			local t = slots[i]
			if not t then
				t = self:CreateTexture(nil, "BACKGROUND")
				t:SetAllPoints()
				t:SetAlpha(0.01)
				t:SetBlendMode("ADD")
				t:SetVertexColor(0, 0, 0)
				slots[i] = t
			end
			t:SetTexture(files[i])
		end
		done = math.min(done + STEP, #files)
		if done == #files then
			for i = #files + 1, #slots do slots[i]:SetTexture(nil) end
			self:SetScript("OnUpdate", nil)
		end
	end)
	local update = frame:GetScript("OnUpdate")
	return function(list)
		files, done = list, 0
		frame:SetScript("OnUpdate", update)
	end
end

-- So nothing coming in on a zoom out is waited for: OpenMap's hold on the close-up going out (the game's own tiles
-- left at the strength they had, up to 1.2 s: a hard-edged square of terrain over the painted map) is let go at once,
-- as OpenMap does itself on a wider reopening (S.SetView's last argument), and a copy's piece comes in at the strength
-- it's given, not faded in from nothing as a file just arriving is (the painted map showed through as the tiles went)
local setView, fadeIn = S.SetView, S.FadeIn
function S.SetView(u, v, hu, hv, zoom, steps) return setView(u, v, hu, hv, zoom, steps, true) end
function S.FadeIn(tex, target)
	local _, sub = tex:GetDrawLayer()
	local L = S.closeLayers
	if sub >= 0 or not L or tex:GetParent() ~= L.minimap then return fadeIn(tex, target) end   -- (copies: below 0)
	S.softIn.list[tex], tex.omTarget = nil, nil
	tex:SetAlpha(target or 1)
end

-- your zone (a cave's or a city's own map: the zone it's in), nil on a continent's or none
local function Zone()
	local info = C_Map.GetMapInfo(C_Map.GetBestMapForUnit("player") or 0)
	while info and info.mapType > Enum.UIMapType.Zone do info = C_Map.GetMapInfo(info.parentMapID) end
	return info and info.mapType == Enum.UIMapType.Zone and info.mapID or nil
end

-- a number neither infinite nor NaN (a zone with no real place on the world has such a rectangle, and broke the sort):
-- told by its text, as the client's comparisons let a NaN through
local function Real(x) return tostring(x):find("^[%d%.eE+-]+$") ~= nil end

local HoldAround = Holder(UIParent)
local aroundKey
-- (after OpenMap's own: the same moments, the map closed and built. A plain wrapper, not a secure hook: OpenMap hands
-- it to C_Timer.After, which refuses a hooked function)
local function WarmAround()
	if WorldMapFrame:IsShown() or mod.db.keepWarm == false or not S.IsBuilt() then return end
	local zone = Zone()
	-- the boxes taken in (world units: l, r, t, b): the view the map reopens on (OpenMap's "When reopening the map"),
	-- then round your zone
	local boxes = {}
	local u, v, zoom = mod.SavedView()
	if u then
		local hu, hv = mod.ViewHalfExtents(zoom)
		boxes[#boxes + 1] = { u - hu, u + hu, v - hv, v + hv }
	end
	local l, r, t, b
	if zone then l, r, t, b = S.Rect(zone) end
	if l then
		local mu, mv = (r - l) * AROUND, (b - t) * AROUND
		boxes[#boxes + 1] = { l - mu, r + mu, t - mv, b + mv }
	end
	local key = strjoin(" ", tostring(zone), tostring(u), tostring(v), tostring(zoom))
	if #boxes == 0 or key == aroundKey then return end
	aroundKey = key
	local zones = C_Map.GetMapChildrenInfo(S.WORLD, Enum.UIMapType.Zone, true) or {}
	local files, seen = {}, {}
	for _, box in ipairs(boxes) do
		-- (its zones from its middle out, yours left to OpenMap's own)
		local cu, cv, near = (box[1] + box[2]) / 2, (box[3] + box[4]) / 2, {}
		for _, info in ipairs(zones) do
			local zl, zr, zt, zb = S.Rect(info.mapID)
			local d = zl and ((zl + zr) / 2 - cu) ^ 2 + ((zt + zb) / 2 - cv) ^ 2
			if info.mapID ~= zone and d and Real(d) and zr > box[1] and zl < box[2] and zb > box[3] and zt < box[4] then
				near[#near + 1] = { d, info.mapID }
			end
		end
		table.sort(near, function(a, c) return a[1] < c[1] end)
		for _, n in ipairs(near) do
			for _, file in ipairs(S.WarmFiles(n[2], MOST)) do
				if #files < MOST and not seen[file] then
					seen[file] = true
					files[#files + 1] = file
				end
			end
		end
	end
	HoldAround(files)
end
local warmAround = mod.WarmAround
function mod.WarmAround(...)
	warmAround(...)
	WarmAround()
end

-- The map window's own art (its border, background, title bar, buttons, panels: all but the map in it), held from the
-- start: a hidden frame's files are let go, and each piece's came back a moment apart, the window drawn in pieces
local HoldWindow = Holder(UIParent)
local function WindowFiles(frame, skip, files, seen)
	if skip[frame] then return end
	for _, r in ipairs({ frame:GetRegions() }) do
		local file = r.GetTexture and r:GetTexture()
		if (type(file) == "number" or type(file) == "string") and not seen[file] then
			seen[file] = true
			files[#files + 1] = file
		end
	end
	for _, c in ipairs({ frame:GetChildren() }) do WindowFiles(c, skip, files, seen) end
end
local function HoldWindowFiles()
	local skip = { [WorldMapFrame.ScrollContainer] = true }   -- (the map: OpenMap's keep-warm, above)
	local root, pinRoot, chart = S.Roots()   -- (its art, icons, sea chart, wherever they're hung)
	for _, f in pairs({ root or false, pinRoot or false, chart or false }) do skip[f] = true end
	local files = {}
	WindowFiles(WorldMapFrame, skip, files, {})
	HoldWindow(files)
end

ns.OnMap(function()
	HoldWindowFiles()
	WorldMapFrame:HookScript("OnHide", HoldWindowFiles)   -- (and the pieces made as it was open)
	local files, path = {}, OM.Media.tex .. "MapMiniLOD\\"
	for cont, levels in pairs(OM.MapMinimapLOD) do
		for _, lv in ipairs(levels) do
			for _, key in ipairs(lv[2]) do
				files[#files + 1] = path .. cont .. "_" .. lv[1] .. "_" .. math.floor(key / 64) .. "_" .. key % 64
			end
		end
	end
	Holder(WorldMapFrame)(files)
end)
