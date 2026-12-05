--------------------------------------------------------------------------------
-- Places to explore (was the MapExplore addon): on the world map, the places of a zone's "Explore <zone>"
-- achievement this character has still to explore, each a thin outline of the ground that explores it. Faint until
-- the cursor is over one; then it fades in with its name and the zone's count (explored/all). A data
-- provider of the map's own, so it follows the map's zone, zoom and fading.
-- A zone's places show on whatever map holds it once the zone is in view and wide enough on screen:
-- its own map, a continent zoomed in on, or OpenMap's stitched view (whose map underneath stays the
-- continent until you're zoomed right in). Smaller, an unfinished zone shows its count at its middle.
-- Both fade with the zoom, one handing over to the other; they come and go at once, as every icon does.
-- These take the place of OpenMap's own: its menu's "Show places to explore" turns these on and off, and its
-- own drawing of them (mod.RefreshExplore, which every change calls) is this file's instead.
--------------------------------------------------------------------------------

local _, ns = ...
local ZONES = ns.EXPLORE
local OM = OpenMap:GetModule("worldmap")

local function Enabled() return OM.db and OM.db.explore or false end

local COLOR = { 1, 0.86, 0.55 }  -- pale gold
local IDLE = 0.2                 -- a place's alpha with the cursor elsewhere (1 under it)
local FADE = 0.2                 -- seconds the place under the cursor takes to light up or go back
local WIDTH, RING = 1.4, 16      -- the outline's width, an indoor place's ring radius: per 1000 across its zone
local MIN_PX = 300               -- a zone's places show once the zone is about this wide on screen
local COUNT_PX = 60              -- smaller, down to about this, its count shows instead
local CHECK = 0.2                -- seconds between looks at which zones are in view (zoom, pan)
local NEAR = 8                   -- px the game's piece may sit from ours (zones' newer art moves them 3 px at most)

local abs, min, max, cos, sin, pi = math.abs, math.min, math.max, math.cos, math.sin, math.pi

-- a zone's places, decoded on first use: { x, y = its piece's offsets, areas, cx, cy, loops = { { x, y, ... } } }
local B64 = {}
for i, byte in ipairs({ ("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"):byte(1, -1) }) do
	B64[byte] = i - 1
end
local function Decode(s, i)
	return (B64[s:byte(i)] * 64 + B64[s:byte(i + 1)]) / 4095 * 1.25 - 0.125
end

local decoded = {}
local function Places(zoneID)
	local list = decoded[zoneID]
	if list then return list end
	list = {}
	for key, row in pairs(ZONES[zoneID]) do
		local _, _, x, y = strsplit(":", key)
		local place = { x = tonumber(x), y = tonumber(y), areas = row[1], cx = row[2], cy = row[3], loops = {} }
		for loop in (row[4] or ""):gmatch("%S+") do
			local pts = {}
			for i = 1, #loop - 3, 4 do
				pts[#pts + 1] = Decode(loop, i)
				pts[#pts + 1] = Decode(loop, i + 2)
			end
			place.loops[#place.loops + 1] = pts
		end
		list[#list + 1] = place
	end
	decoded[zoneID] = list
	return list
end

-- explored: the map draws its piece (at its place, give or take the newer art's few px), or the game
-- lists one of its areas as explored where its ground is
local function Explored(zoneID, place, textures)
	for _, info in ipairs(textures) do
		if abs(info.offsetX - place.x) <= NEAR and abs(info.offsetY - place.y) <= NEAR then return true end
	end
	local areas = C_MapExplorationInfo.GetExploredAreaIDsAtPosition(zoneID, CreateVector2D(place.cx, place.cy))
	for _, area in ipairs(areas or {}) do
		if tContains(place.areas, area) then return true end
	end
	return false
end

-- a zone's places still to explore, asked once and again only for the zone you're in as you explore (asking every
-- zone again each time the map opened was hundreds of the game's calls)
local unexplored = {}
local function Unexplored(zoneID)
	local list = unexplored[zoneID]
	if not list then
		list = {}
		local textures = C_MapExplorationInfo.GetExploredMapTextures(zoneID) or {}
		for _, place in ipairs(Places(zoneID)) do
			if not Explored(zoneID, place, textures) then list[#list + 1] = place end
		end
		unexplored[zoneID] = list
	end
	return list
end

local function Progress(zoneID)
	local all = #Places(zoneID)
	return all - #Unexplored(zoneID) .. "/" .. all
end

local map, overlay, texts, label
local provider = CreateFromMixins(MapCanvasDataProviderMixin)
local pieces, shown = {}, 0      -- a frame per place drawn, so each fades as one
local counts, counted = {}, 0    -- a zone's count at its middle: { text, x, y } (0..1 of the map)
local drawn = {}                 -- zoneID -> its Mode: how each zone shows now
local view = {}                  -- the part of the map in view (0..1) and the canvas scale
local placedScale                -- the canvas scale the texts were placed for

-- a zone's rectangle on a map, 0..1: { left, right, top, bottom }, false when it isn't on it
local rects = {}
local function Rect(mapID, zoneID)
	rects[mapID] = rects[mapID] or {}
	local r = rects[mapID][zoneID]
	if r == nil then
		local left, right, top, bottom = 0, 1, 0, 1
		if zoneID ~= mapID then left, right, top, bottom = C_Map.GetMapRectOnMap(zoneID, mapID) end
		r = left and right > left and bottom > top and { left, right, top, bottom } or false
		rects[mapID][zoneID] = r
	end
	return r
end

-- the canvas's scale in the map window, and the part of it in view (0..1): read on screen, so the same for the
-- game's canvas and OpenMap's own in a fight
local function CanvasScale()
	return overlay:GetEffectiveScale() / map.ScrollContainer:GetEffectiveScale()
end

local function ReadView()
	local sc, k = map.ScrollContainer, overlay:GetEffectiveScale()
	local s = sc:GetEffectiveScale()
	local left, top, w, h = overlay:GetLeft() * k, overlay:GetTop() * k, overlay:GetWidth() * k, overlay:GetHeight() * k
	view.scale = k / s
	view.left, view.right = (sc:GetLeft() * s - left) / w, (sc:GetRight() * s - left) / w
	view.top, view.bottom = (top - sc:GetTop() * s) / h, (top - sc:GetBottom() * s) / h
end

local function Smooth(x, a, b)
	local t = min(1, max(0, (x - a) / (b - a)))
	return t * t * (3 - 2 * t)
end

-- how much a zone's places and its count show, from how wide it is on screen: the count hands over to the places
local function Shares(px)
	local places = Smooth(px, MIN_PX * 0.8, MIN_PX * 1.25)
	return places, Smooth(px, COUNT_PX * 0.8, COUNT_PX) * (1 - places)
end

local function Share(r, w, scale) return Shares((r[2] - r[1]) * w * scale) end

-- how a zone shows on this map now (1 its places, 2 its count, 3 both, handing over; nil nothing), and its rectangle
local function Mode(mapID, zoneID, w)
	local r = Rect(mapID, zoneID)
	if not (r and r[2] > view.left and r[1] < view.right and r[4] > view.top and r[3] < view.bottom) then return end
	local places, count = Shares((r[2] - r[1]) * w * view.scale)
	local mode = (places > 0 and 1 or 0) + (count > 0 and 2 or 0)
	if mode > 0 then return mode, r end
end

-- a closed loop (0..1 of its zone, the zone at ox, oy and zw x zh on the canvas), a line an edge
local function Trace(piece, pts, ox, oy, zw, zh)
	local n = #pts
	for i = 1, n, 2 do
		local j = i + 2 > n and 1 or i + 2
		piece.used = piece.used + 1
		local line = piece.lines[piece.used]
		if not line then
			line = piece:CreateLine(nil, "OVERLAY")
			line:SetColorTexture(COLOR[1], COLOR[2], COLOR[3])
			piece.lines[piece.used] = line
		end
		line:SetStartPoint("TOPLEFT", piece, ox + pts[i] * zw, -(oy + pts[i + 1] * zh))
		line:SetEndPoint("TOPLEFT", piece, ox + pts[j] * zw, -(oy + pts[j + 1] * zh))
		line:Show()
	end
end

-- one screen pixel, on the canvas (thinner, a line breaks up: zoomed out), rounded up to steps a fifth apart: the
-- lines are set again at each step, not on every frame of a zoom
local STEP = math.log(1.2)
local function Pixel()
	local pixel = PixelUtil.GetPixelToUIUnitFactor() / overlay:GetEffectiveScale()
	return math.exp(math.ceil(math.log(pixel) / STEP) * STEP)
end

-- a place's lines at their width, but never under a pixel
local function Thicken(piece, pixel)
	local thickness = max(piece.width, pixel)
	if piece.thickness == thickness then return end
	piece.thickness = thickness
	for i = 1, piece.used do piece.lines[i]:SetThickness(thickness) end
end

local function Ring(place, zw, zh, radius)
	local pts, n = {}, 16
	for i = 1, n do
		local a = i / n * 2 * pi
		pts[#pts + 1] = place.cx + radius * cos(a) / zw
		pts[#pts + 1] = place.cy + radius * sin(a) / zh
	end
	return pts
end

local function Clear()
	for i = 1, shown do pieces[i]:Hide() end
	for i = 1, counted do counts[i].text:Hide() end
	shown, counted, placedScale = 0, 0, nil
	wipe(drawn)
	label.piece = nil
	label:SetAlpha(0)
end

local function DrawZone(zoneID, r, w, h, level)
	local ox, oy, zw, zh = r[1] * w, r[3] * h, (r[2] - r[1]) * w, (r[4] - r[3]) * h
	local unit = zw / 1000
	for _, place in ipairs(Unexplored(zoneID)) do
		shown = shown + 1
		local piece = pieces[shown]
		if not piece then
			piece = CreateFrame("Frame", nil, overlay)
			piece:SetAllPoints()
			piece.lines = {}
			pieces[shown] = piece
		end
		piece.zoneID, piece.place, piece.rect, piece.used, piece.fade = zoneID, place, r, 0, 0
		piece.width, piece.thickness = WIDTH * unit, nil
		piece.loops = #place.loops > 0 and place.loops or { Ring(place, zw, zh, RING * unit) }
		piece.left, piece.right, piece.top, piece.bottom = 1, 0, 1, 0
		for _, pts in ipairs(piece.loops) do
			Trace(piece, pts, ox, oy, zw, zh)
			for i = 1, #pts, 2 do
				piece.left, piece.right = min(piece.left, pts[i]), max(piece.right, pts[i])
				piece.top, piece.bottom = min(piece.top, pts[i + 1]), max(piece.bottom, pts[i + 1])
			end
		end
		for i = piece.used + 1, #piece.lines do piece.lines[i]:Hide() end
		Thicken(piece, Pixel())
		piece:SetFrameLevel(level + 1)
		piece.alpha = 0
		piece:SetAlpha(0)               -- (OnUpdate brings it in)
		piece:Show()
	end
end

local function Count(zoneID, r)
	if #Unexplored(zoneID) == 0 then return end
	counted = counted + 1
	local count = counts[counted]
	if not count then
		count = { text = texts:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall") }
		count.text:SetTextColor(COLOR[1], COLOR[2], COLOR[3])
		counts[counted] = count
	end
	count.zoneID, count.rect, count.alpha = zoneID, r, 0
	count.x, count.y = (r[1] + r[2]) / 2, (r[3] + r[4]) / 2
	count.text:SetText(Progress(zoneID))
	count.text:SetAlpha(0)
	count.text:Show()
end

-- the texts (counts, a place's name) on a frame of their own, at the map window's text size whatever the zoom
local function PlaceTexts(scale)
	placedScale = scale
	texts:SetScale(1 / scale)
	local w, h = overlay:GetSize()
	for i = 1, counted do
		local count = counts[i]
		count.text:SetPoint("CENTER", texts, "TOPLEFT", count.x * w * scale, -count.y * h * scale)
	end
end

local function Draw()
	Clear()
	local mapID = map:GetMapID()
	local w, h = overlay:GetSize()
	if not (mapID and overlay:IsVisible() and w > 0) then return end      -- (hidden: the map closed, or turned off)
	-- the map's layers, read each time: a map addon may add its own under ours later (on OpenMap's fight canvas:
	-- over its icons, as Layer.lua's)
	local own, _, ownLevel = OM.OwnCanvas()
	local level = own and ownLevel + 1
		or map:GetPinFrameLevelsManager():GetValidFrameLevel("PIN_FRAME_LEVEL_MAP_HIGHLIGHT")
	overlay:SetFrameLevel(level)
	texts:SetFrameLevel(level + 2)
	ReadView()
	for zoneID in pairs(ZONES) do
		local mode, r = Mode(mapID, zoneID, w)
		drawn[zoneID] = mode
		if mode == 1 or mode == 3 then DrawZone(zoneID, r, w, h, level) end
		if mode == 2 or mode == 3 then Count(zoneID, r) end
	end
end

-- whether a zone came into view, went out of it or changed how it shows (zoomed or panned) since the last drawing
local function ZonesChanged()
	local mapID = map:GetMapID()
	local w = overlay:GetWidth()
	if not mapID or w == 0 then return false end
	ReadView()
	for zoneID in pairs(ZONES) do
		if Mode(mapID, zoneID, w) ~= drawn[zoneID] then return true end
	end
	return false
end

-- whether a map point (0..1) is inside a place's outline (even-odd, so holes stay out)
local function Inside(piece, x, y)
	local r = piece.rect
	x, y = (x - r[1]) / (r[2] - r[1]), (y - r[3]) / (r[4] - r[3])
	if x < piece.left or x > piece.right or y < piece.top or y > piece.bottom then return false end
	local inside = false
	for _, pts in ipairs(piece.loops) do
		local n = #pts
		local jx, jy = pts[n - 1], pts[n]
		for i = 1, n, 2 do
			local ix, iy = pts[i], pts[i + 1]
			if (iy > y) ~= (jy > y) and x < (jx - ix) * (y - iy) / (jy - iy) + ix then inside = not inside end
			jx, jy = ix, iy
		end
	end
	return inside
end

-- the cursor on the map (0..1), when it's over the map's canvas or OpenMap's fight view (which takes the mouse then)
local function Cursor()
	if not (OM.OwnViewHover() or map:IsCanvasMouseFocusOrPinFocus()) then return end
	local x, y = GetCursorPosition()
	local k = overlay:GetEffectiveScale()
	return (x / k - overlay:GetLeft()) / overlay:GetWidth(), (overlay:GetTop() - y / k) / overlay:GetHeight()
end

-- the overlay on the canvas shown: the game's, or OpenMap's own in a fight (the game's is unseen then)
local function Follow()
	local own, _, _, strata = OM.OwnCanvas()
	local canvas = own or map:GetCanvas()
	if overlay:GetParent() == canvas then return end
	overlay:SetParent(canvas)
	overlay:SetAllPoints()
	overlay:SetFrameStrata(strata or canvas:GetFrameStrata())
	Draw()
end

-- the place under the cursor fades in, the others back out; its name and its zone's count show at its middle
local wait = 0
local function OnUpdate(_, elapsed)
	if not overlay:IsShown() then return end
	Follow()
	wait = wait - elapsed
	if wait <= 0 then
		wait = CHECK
		if ZonesChanged() then Draw() end
	end
	local scale = CanvasScale()
	if scale ~= placedScale then PlaceTexts(scale) end
	local w, h = overlay:GetSize()
	for i = 1, counted do
		local count = counts[i]
		local _, a = Share(count.rect, w, scale)
		if count.alpha ~= a then count.alpha = a count.text:SetAlpha(a) end
	end
	if shown == 0 then return end
	local pixel = Pixel()
	for i = 1, shown do Thicken(pieces[i], pixel) end
	local hovered
	local x, y = Cursor()
	if x then
		for i = 1, shown do
			if Inside(pieces[i], x, y) then hovered = pieces[i] break end
		end
	end
	if hovered and label.piece ~= hovered then
		label.piece = hovered
		label:SetText(C_Map.GetAreaInfo(hovered.place.areas[1]) .. "\n|cffbfbfbf" .. Progress(hovered.zoneID) .. "|r")
	end
	local step = elapsed / FADE
	for i = 1, shown do
		local piece = pieces[i]
		local goal = piece == hovered and 1 or 0
		if piece.fade ~= goal then
			piece.fade = goal > piece.fade and min(goal, piece.fade + step) or max(goal, piece.fade - step)
		end
		local a = (IDLE + (1 - IDLE) * piece.fade) * Share(piece.rect, w, scale)
		if piece.alpha ~= a then piece.alpha = a piece:SetAlpha(a) end
	end
	local piece = label.piece
	if piece then
		local r = piece.rect
		local x, y = (r[1] + piece.place.cx * (r[2] - r[1])) * w, (r[3] + piece.place.cy * (r[4] - r[3])) * h
		label:SetPoint("CENTER", texts, "TOPLEFT", x * scale, -y * scale)
		label:SetAlpha(piece.fade * Share(r, w, scale))
	end
end

function provider:RefreshAllData()
	overlay:SetShown(Enabled())     -- (off: nothing drawn, no OnUpdate)
	Draw()
end
provider.OnCanvasSizeChanged = Draw
provider.RemoveAllData = Clear
function provider:OnGlobalAlphaChanged()
	overlay:SetAlpha(map:GetGlobalAlpha())
end

ns.OnMap(function()
	map = WorldMapFrame
	overlay = CreateFrame("Frame", nil, map:GetCanvas())
	overlay:SetAllPoints()
	texts = CreateFrame("Frame", nil, overlay)
	texts:SetSize(1, 1)
	texts:SetPoint("TOPLEFT")
	label = texts:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	label:SetTextColor(COLOR[1], COLOR[2], COLOR[3])
	label:SetAlpha(0)
	-- (on the map, not the overlay: OpenMap's fight canvas hides as the fight ends, the overlay still on it)
	CreateFrame("Frame", nil, map):SetScript("OnUpdate", OnUpdate)
	-- exploring (a new place can come with only the zone change): drawn again at once if the map is open,
	-- else as it next opens (the map refreshes its providers on show)
	overlay:SetScript("OnEvent", function()
		local id = C_Map.GetBestMapForUnit("player")
		while id and not ZONES[id] do
			local info = C_Map.GetMapInfo(id)
			id = info and info.parentMapID
		end
		if id then
			unexplored[id] = nil
			Draw()
		end
	end)
	overlay:RegisterEvent("MAP_EXPLORATION_UPDATED")
	overlay:RegisterEvent("ZONE_CHANGED")
	overlay:RegisterEvent("ZONE_CHANGED_NEW_AREA")
	map:AddDataProvider(provider)
end)

-- (OpenMap calls it on every pan and zoom too: only the switch looked at)
function OM.RefreshExplore()
	if overlay and overlay:IsShown() ~= Enabled() then provider:RefreshAllData() end
end
