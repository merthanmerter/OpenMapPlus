-- Boat and zeppelin routes as thin dashed lines in place of OpenMap's dots, faint until the cursor comes near one, and
-- the ways the live vessels sail along them (Transports.lua). The ways are OpenMap's own (its Routes.lua's Way, MIT):
-- the game's sailings, dock to dock, a crossing between two continents' maps bridged by a bowed arc. Shown by
-- OpenMap's own switches: its routes', and the boats' and zeppelins' each.
local _, ns = ...
local OM = OpenMap
local S = OM.MapStitch
local mod = OM:GetModule("worldmap")

local WIDTH = 1.5                -- px on screen
local QUIET, LIT = 0.3, 0.85     -- a route's strength at rest, and with the cursor near it
local DASH = "Interface\\AddOns\\OpenMapPlus\\Dash"   -- a dash and its gap, repeated along the line
local PERIOD = 10                -- px on screen a dash and its gap take
local HOVER_PX = 8               -- how near the cursor must come (OpenMap's)
local BLUE, RED = { 0.20, 0.42, 0.88 }, { 0.72, 0.13, 0.10 }   -- (OpenMap's: the Alliance's boats blue, the rest red)
local NEUTRAL = { ["Booty Bay - Ratchet"] = true, ["Steamwheedle Port - Powderfuse Port"] = true }
local OPTION = { boat = "boats", zeppelin = "zeppelins" }   -- the kinds drawn, by their switch
local ASPECT = 1.5               -- (OpenMap's: a world unit down is this much of one across)

-- a sailing's way as world points { u, v }; none if a piece's continent can't be placed
local function Way(sail)
	local way = {}
	for _, piece in ipairs(sail[3]) do
		local cont, pts = piece[1], piece[2]
		local first = #way + 1
		for k = 1, #pts - 1, 2 do
			local u, v = S.FromYards(cont, pts[k], pts[k + 1])
			if u then way[#way + 1] = { u, v } end
		end
		if #way < first then return {} end
		if first > 1 then
			local p0, p2 = way[first - 1], way[first]
			local du, dv = p2[1] - p0[1], p2[2] - p0[2]
			local len = math.sqrt(du * du + (dv * ASPECT) ^ 2)
			if len > 0 then
				local side = ((p0[2] + p2[2]) / 2 < 0.5) and -1 or 1
				local nu, nv = -dv * ASPECT / len, du / len / ASPECT
				if nv * side < 0 then nu, nv = -nu, -nv end
				local cu, cv = (p0[1] + p2[1]) / 2 + nu * 0.12 * len, (p0[2] + p2[2]) / 2 + nv * 0.12 * len
				for k = 23, 1, -1 do
					local t = k / 24
					table.insert(way, first, { (1 - t) ^ 2 * p0[1] + 2 * (1 - t) * t * cu + t * t * p2[1],
						(1 - t) ^ 2 * p0[2] + 2 * (1 - t) * t * cv + t * t * p2[2] })
				end
			end
		end
	end
	return way
end

-- the routes once OpenMap's map is built: { kind, alliance, u = {}, v = {}, s = {} (the way so far) }
local routes
function ns.Routes()
	if routes or not S.IsBuilt() then return routes end
	routes = {}
	for _, sail in ipairs(OM.MapPlaces and OM.MapPlaces.sailings or {}) do
		local way = OPTION[sail[1]] and Way(sail) or {}
		if #way > 1 then
			local r = { kind = sail[1], alliance = sail[1] == "boat" and not NEUTRAL[sail[2]], u = {}, v = {}, s = { 0 } }
			for i, p in ipairs(way) do
				r.u[i], r.v[i] = p[1], p[2]
				if i > 1 then r.s[i] = r.s[i - 1] + math.sqrt((p[1] - r.u[i - 1]) ^ 2 + ((p[2] - r.v[i - 1]) * ASPECT) ^ 2) end
			end
			routes[#routes + 1] = r
		end
	end
	return routes
end

-- how far along `r` its point nearest the world point (u, v) is, and how far off that is
function ns.Along(r, u, v)
	local best, most = 0, math.huge
	v = v * ASPECT
	for i = 1, #r.u - 1 do
		local au, av = r.u[i], r.v[i] * ASPECT
		local du, dv = r.u[i + 1] - au, r.v[i + 1] * ASPECT - av
		local len2 = du * du + dv * dv
		local t = len2 > 0 and math.max(0, math.min(1, ((u - au) * du + (v - av) * dv) / len2)) or 0
		local d = (au + du * t - u) ^ 2 + (av + dv * t - v) ^ 2
		if d < most then best, most = r.s[i] + (r.s[i + 1] - r.s[i]) * t, d end
	end
	return best, math.sqrt(most)
end

-- the world point `s` along `r`
function ns.RouteAt(r, s)
	local n = #r.s
	s = math.max(0, math.min(s, r.s[n]))
	local i = 1
	while i < n - 1 and r.s[i + 1] < s do i = i + 1 end
	local seg = r.s[i + 1] - r.s[i]
	local t = seg > 0 and (s - r.s[i]) / seg or 0
	return r.u[i] + (r.u[i + 1] - r.u[i]) * t, r.v[i] + (r.v[i + 1] - r.v[i]) * t
end

-- the dashes PERIOD px apart on screen, laid again once a zoom has changed that by a twentieth: each line's dashes
-- go on from where the line before it left off (`d`, its way so far in art px)
local laidFor
local function Dashes(frame)
	local k = S.Roots():GetEffectiveScale() / frame:GetEffectiveScale()
	if laidFor and math.abs(k / laidFor - 1) < 0.05 then return end
	laidFor = k
	k = k / PERIOD
	for _, r in ipairs(routes) do
		for i, line in ipairs(r.lines) do
			-- (from the dash it starts in: the way so far, in texture repeats, went out of the client's range)
			local a = r.d[i] * k
			local from = a - math.floor(a)
			line:SetTexCoord(from, from + r.d[i + 1] * k - a, 0, 1)
		end
	end
end

local function Strength(r, a)
	for _, line in ipairs(r.lines) do line:SetAlpha(a) end
end

-- the shown route nearest the cursor, within HOVER_PX (OpenMap's Hover)
local function Near()
	local u, v, pu, pv = mod.CursorWorld()
	if not (u and pu and (WorldMapFrame:IsCanvasMouseFocusOrPinFocus() or mod.OwnViewHover() or mod.PadCursor())) then return end
	local best, bestD = nil, HOVER_PX
	for _, r in ipairs(routes) do
		for k = 1, r.lines[1]:IsShown() and #r.u - 1 or 0 do
			local ax, ay = (r.u[k] - u) / pu, (r.v[k] - v) / pv
			local dx, dy = (r.u[k + 1] - u) / pu - ax, (r.v[k + 1] - v) / pv - ay
			local len2 = dx * dx + dy * dy
			local t = len2 > 0 and math.max(0, math.min(1, -(ax * dx + ay * dy) / len2)) or 0
			local d = math.sqrt((ax + dx * t) ^ 2 + (ay + dy * t) ^ 2)
			if d < bestD then best, bestD = r, d end
		end
	end
	return best
end

local lit
local function Light(r)
	if r == lit then return end
	if lit then Strength(lit, QUIET) end
	if r then Strength(r, LIT) end
	lit = r
end

-- (OpenMap's route builder and switch, from its art's build and its Refresh: ours, in lines)
function S.BuildRoutes()
	local set = S.PinSet("routes", 0, 0)
	set.on = false
	set.build = function(s)                 -- (the first time routes are shown)
		local W, H = S.ArtSize(S.WORLD)
		for _, r in ipairs(ns.Routes() or {}) do
			local pts, first = {}, #s.lines + 1
			r.d = { 0 }
			for i = 1, #r.u do
				pts[#pts + 1] = r.u[i]
				pts[#pts + 1] = r.v[i]
				if i > 1 then r.d[i] = r.d[i - 1] + math.sqrt(((r.u[i] - r.u[i - 1]) * W) ^ 2 + ((r.v[i] - r.v[i - 1]) * H) ^ 2) end
			end
			local c = r.alliance and BLUE or RED
			S.AddPath(s, pts, WIDTH, c[1], c[2], c[3], 1)
			r.lines = { unpack(s.lines, first) }
			for _, line in ipairs(r.lines) do line:SetTexture(DASH, "REPEAT", "CLAMP") end
			Strength(r, QUIET)
		end
		local wait = 0
		s.frame:SetScript("OnUpdate", function(frame, elapsed)
			Dashes(frame)
			wait = wait - elapsed
			if wait > 0 then return end
			wait = 0.05
			Light(Near())
		end)
		s.frame:SetScript("OnHide", function() Light(nil) end)
		Dashes(s.frame)
		S.RefreshRoutes()
	end
end

function S.RefreshRoutes()
	for _, r in ipairs(routes or {}) do
		local on = mod.db[OPTION[r.kind]] ~= false
		for _, line in ipairs(r.lines or {}) do line:SetShown(on) end
	end
end
