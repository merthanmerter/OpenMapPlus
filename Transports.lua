-- Boats and zeppelins on the world map and the minimap where they are now, with when they dock and sail.
-- Timetable in Data.lua (MIT). On OpenMap's map each sails
-- on its route's line (Routes.lua), at the point of it nearest where the timetable has it, and over a crossing
-- between the continents along the line's arc.
local _, ns = ...
local API = OpenMapAPI
local S = OpenMap.MapStitch
local SHIPS = ns.SHIPS

local WRAP = 2 ^ 32 / 1000       -- the transports' clock: server milliseconds, wrapping at 2^32
local GLIDE = 10                 -- seconds either side of a crossing between continents (a loading screen aboard): the
                                 --  vessel sails the gap on the map in that time instead of jumping it
local CONT = { [0] = 1415, [1] = 1414 }   -- the continents' maps: Eastern Kingdoms, Kalimdor
local LOOK = { ship = "Ships_CargoShip-Map", zeppelin = "vehicle-air-horde" }   -- OpenMap's dock icons
local KIND = { ship = "Boat", zeppelin = "Zeppelin" }
local ROUTE_KIND = { ship = "boat", zeppelin = "zeppelin" }
local MATCH = 0.01               -- how near its docks a route must pass to be a vessel's (world units, a dock's mean)
local VESSEL_OF = { boat = "ship", airship = "ship", zeppelin = "zeppelin" }   -- (an OpenMap dock's kind: its vessels')
local LEAVING, COMING = { 0.55, 1, 0.55 }, { 0.78, 0.78, 0.78 }   -- (UnrealWorld's: docked green, sailing grey)

local floor, min, max, abs = math.floor, math.min, math.max, math.abs

-- where a vessel is `tm` seconds into its model loop: continent, u, v
local function Position(r, tm)
	local k = min(r.n - 1, floor(tm / r.step))
	local t0, t1 = k * r.step, min((k + 1) * r.step, r.model)
	local s1, s2 = k + 1, (k + 1) % r.n + 1
	local sm, su, sv, j = r.sm, r.su, r.sv, r.cut[k]
	local m, u1, v1, u2, v2, f
	if j and tm < j.jt then
		m, u1, v1, u2, v2 = sm[s1], su[s1], sv[s1], j.a[2], j.a[3]
		f = j.jt > t0 and (tm - t0) / (j.jt - t0) or 1
	elseif j then
		m, u1, v1, u2, v2 = j.b[1], j.b[2], j.b[3], su[s2], sv[s2]
		f = t1 > j.jt and (tm - j.jt) / (t1 - j.jt) or 0
	else
		m, u1, v1, u2, v2 = sm[s1], su[s1], sv[s1], su[s2], sv[s2]
		if sm[s2] ~= m then u2, v2 = u1, v1 end
		f = t1 > t0 and (tm - t0) / (t1 - t0) or 0
	end
	return m, u1 + (u2 - u1) * f, v1 + (v2 - v1) * f
end

for _, r in ipairs(SHIPS) do
	r.n, r.toModel, r.cut = #r.sm, r.model / r.period, {}
	for _, s in ipairs(r.stops) do s.stay = (s.depart - s.arrive) % r.period end
	for _, j in ipairs(r.jumps) do
		j.jt = j.tm > 0 and j.tm or r.model
		r.cut[max(0, math.ceil(j.jt / r.step) - 1)] = j
	end
	-- (each crossing's ends, once the jumps are cut in)
	for _, j in ipairs(r.jumps) do
		j.from = { Position(r, (j.jt - GLIDE) % r.model) }
		j.to = { Position(r, (j.jt + GLIDE) % r.model) }
	end
end

-- server time with GetTime's fraction: the offset is taken as the server's second ticks over
local offset, lastServer
local function Now()
	local t, s = GetTime(), GetServerTime()
	if lastServer and s ~= lastServer then offset = s - t end
	lastServer = s
	offset = offset or s - t + 0.5
	return t + offset
end

local function Loop(r, now) return (now % WRAP) % r.period end

-- how far along `route` a place of the timetable's is (continent, u, v)
local function Along(route, m, u, v)
	local wu, wv = S.FromYards(m, -v, -u)
	if wu then return (ns.Along(route, wu, wv)) end
end

-- the route a vessel sails: the one of its kind passing nearest its docks; false for none
local function RouteOf(r)
	if r.route == nil then
		local routes = ns.Routes()
		if not routes then return end
		local best, most = false, MATCH * #r.stops
		for _, route in ipairs(routes) do
			if route.kind == ROUTE_KIND[r.kind] then
				local d = 0
				for _, s in ipairs(r.stops) do
					local wu, wv = S.FromYards(s.m, -s.v, -s.u)
					d = d + (wu and select(2, ns.Along(route, wu, wv)) or math.huge)
				end
				if d < most then best, most = route, d end
			end
		end
		r.route = best
	end
	return r.route
end

-- the crossing a vessel is in the middle of `tm` seconds into its model loop, and how far across it is (0..1)
local function Crossing(r, tm)
	for _, j in ipairs(r.jumps) do
		local d = (tm - j.jt + r.model / 2) % r.model - r.model / 2
		if abs(d) < GLIDE then return j, (d + GLIDE) / (2 * GLIDE) end
	end
end

-- the stop it's docked at and the seconds till it leaves, else the next stop and the seconds till it's there
local function Status(r, t)
	local coming, wait
	for _, s in ipairs(r.stops) do
		local into = (t - s.arrive) % r.period
		if into <= s.stay then return s, s.stay - into, true end
		local left = r.period - into
		if not wait or left < wait then coming, wait = s, left end
	end
	return coming, wait, false
end

local function StopName(s)
	if s.name == nil then
		local mapID = CONT[s.m]
		local _, pos = C_Map.GetMapPosFromWorldPos(s.m, CreateVector2D(-s.v, -s.u), mapID)
		local info = pos and C_Map.GetMapInfoAtPosition(mapID, pos:GetXY())
		s.name = info and info.mapID ~= mapID and info.name or false
	end
	return s.name or UNKNOWN
end

local function Clock(sec)
	sec = floor(sec + 0.5)
	return ("%d:%02d"):format(floor(sec / 60), sec % 60)
end

local function Tip(pin)
	local r = pin.ship
	local stop, wait, docked = Status(r, Loop(r, Now()))
	local names = {}
	for i, s in ipairs(r.stops) do names[i] = StopName(s) end
	GameTooltip:SetText(KIND[r.kind])
	GameTooltip:AddLine(table.concat(names, " - "), 1, 1, 1)
	if docked then
		GameTooltip:AddLine(("Leaves %s in %s"):format(StopName(stop), Clock(wait)), 0.55, 1, 0.55)
	else
		GameTooltip:AddLine(("Arrives at %s in %s"):format(StopName(stop), Clock(wait)), 1, 0.92, 0.7)
	end
	GameTooltip:AddLine(("Round trip %s"):format(Clock(r.period)), 0.6, 0.6, 0.6)
	GameTooltip:Show()
end

local function Enabled() return not (OpenMapPlusDB and OpenMapPlusDB.hideVessels) end

local pins = {}

local function Update(layer)
	local on = Enabled()
	local now = Now()
	for i, r in ipairs(SHIPS) do
		local pin = pins[i]
		if not on then
			pin:Hide()
		else
			local tm = Loop(r, now) * r.toModel
			local j, f = Crossing(r, tm)
			local route, s = layer.stitched and RouteOf(r)
			if route then
				if j then
					j.s0 = j.s0 or Along(route, unpack(j.from))
					j.s1 = j.s1 or Along(route, unpack(j.to))
					s = j.s0 and j.s1 and j.s0 + (j.s1 - j.s0) * f
				else
					s = Along(route, Position(r, tm))
				end
			end
			if s then
				layer:Put(pin, ns.RouteAt(route, s))
			elseif j then
				local x1, y1 = layer:Point(j.from[1], -j.from[3], -j.from[2])
				local x2, y2 = layer:Point(j.to[1], -j.to[3], -j.to[2])
				layer:Put(pin, x1 and x2 and x1 + (x2 - x1) * f, y1 and y2 and y1 + (y2 - y1) * f)
			else
				local m, u, v = Position(r, tm)
				layer:Place(pin, m, -v, -u)
			end
		end
	end
end

-- the tooltip, its times counted down each second while it's up
local tipSecond
local function Tick(pin)
	local now = floor(Now())
	if now ~= tipSecond then tipSecond = now Tip(pin) end
end
local function OnEnter(pin)
	GameTooltip:SetOwner(pin, "ANCHOR_RIGHT")
	tipSecond = nil
	Tick(pin)
	pin:SetScript("OnUpdate", Tick)
end
local function OnLeave(pin)
	pin:SetScript("OnUpdate", nil)
	GameTooltip:Hide()
end

-- vessel `r`'s icon `size` across under `parent`
local function Make(parent, r, size)
	local pin = CreateFrame("Frame", nil, parent)
	pin:SetSize(size, size)
	pin:SetMouseMotionEnabled(true)
	pin:SetMouseClickEnabled(false)
	pin:SetScript("OnEnter", OnEnter)
	pin:SetScript("OnLeave", OnLeave)
	local icon = pin:CreateTexture(nil, "ARTWORK")
	icon:SetAllPoints()
	icon:SetAtlas(LOOK[r.kind])
	pin.ship = r
	return pin
end

-- vessel `r`'s stop at the world point (u, v), if it has one
local function StopAt(r, u, v)
	for i, s in ipairs(r.stops) do
		local wu, wv = S.FromYards(s.m, -s.v, -s.u)
		if wu and abs(wu - u) + abs(wv - v) < MATCH then return i end
	end
end

-- OpenMap's dock icons: the vessels calling at one (sailing to its other end, where it has one), each with its stop
-- there and the stop it sails on to
local calls = setmetatable({}, { __mode = "k" })
local function CallsAt(dock)
	local c = calls[dock]
	if c and c.u == dock.u and c.v == dock.v then return c end
	c = { u = dock.u, v = dock.v }
	for _, r in ipairs(SHIPS) do
		local i = r.kind == VESSEL_OF[dock.kind] and StopAt(r, dock.u, dock.v)
		if i and (not dock.to or StopAt(r, dock.to[1], dock.to[2])) then
			c[#c + 1] = { r, r.stops[i], r.stops[i % #r.stops + 1] }
		end
	end
	calls[dock] = c
	return c
end

-- a dock's tooltip: OpenMap's, then when each vessel calling there leaves it or comes in
local function DockTip(dock)
	dock:GetScript("OnEnter")(dock)
	local now = Now()
	for _, call in ipairs(CallsAt(dock)) do
		local r, s, nextStop = call[1], call[2], call[3]
		local into = (Loop(r, now) - s.arrive) % r.period
		local docked = into <= s.stay
		local c = docked and LEAVING or COMING
		GameTooltip:AddDoubleLine(StopName(nextStop),
			(docked and "Leaves in %s" or "Arrives in %s"):format(Clock(docked and s.stay - into or r.period - into)),
			1, 1, 1, c[1], c[2], c[3])
	end
	GameTooltip:Show()
end

local function IsDock(frame) return frame and VESSEL_OF[frame.kind] and frame.u and true end

-- the vessel whose route a hovered frame shows: a dock's first, or a vessel's own while it's docked (over its dock)
local function RouteVessel(frame)
	if IsDock(frame) then
		local call = CallsAt(frame)[1]
		return call and call[1]
	end
	local r = frame and frame.ship
	if r and select(3, Status(r, Loop(r, Now()))) then return r end
end

-- the dock or vessel under the cursor: that route, and a dock's times counted down each second
local hovered, dockSecond
local function Docks()
	local focus = GetMouseFoci()[1]
	if focus and focus:IsForbidden() then focus = nil end
	if focus ~= hovered then
		hovered, dockSecond = focus, nil
		local r = RouteVessel(focus)
		ns.ShowRoute(r and RouteOf(r))
	end
	if not (IsDock(hovered) and CallsAt(hovered)[1]) then return end
	local second = floor(Now())
	if second ~= dockSecond then dockSecond = second DockTip(hovered) end
end

ns.OnMap(function()
	local layer = ns.NewLayer("PIN_FRAME_LEVEL_VEHICLE_ABOVE_GROUP_MEMBER", function(layer)
		Docks()
		Update(layer)
	end)
	for i, r in ipairs(SHIPS) do pins[i] = Make(layer.holder, r, ns.ICON_SIZE) end
end)

-- on the minimap: where the timetable has it now (continent, yards north, west)
ns.OnStart(function()
	for _, r in ipairs(SHIPS) do
		ns.MinimapMover(Make(Minimap, r, ns.MINIMAP_ICON), Enabled, function()
			local m, u, v = Position(r, Loop(r, Now()) * r.toModel)
			return m, -v, -u
		end)
	end
end)

API.RegisterMenuToggle("OpenMapPlus", {
	id = "vessels",
	label = "Live boats and zeppelins",
	icon = "Interface\\AddOns\\OpenMapPlus\\Icon",
	section = "OpenMapPlus",
	get = Enabled,
	set = function(on)
		OpenMapPlusDB = OpenMapPlusDB or {}
		OpenMapPlusDB.hideVessels = not on or nil
	end,
})
