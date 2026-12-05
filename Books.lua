-- The library books on the world map at every zoom (in place of the Books on map addon): yours still to find bright,
-- the ones you have dimmed; each one's tooltip says which of your party has it. Collected = in your bags or bank, or
-- handed in to the library. Party members' books come over Books on map's own addon messages, so members with
-- either addon are shown. Zoomed out past a continent (FROM) they go, as OpenMap's own icons do. On the minimap too.
local _, ns = ...
local BOOKS = ns.BOOKS

local FROM = 2.3                 -- OpenMap's zoom the books show from
local PREFIX = "BooksOnMapFE"    -- Books on map's party messages: "S<count>:<0/1 per book>[:version]", "R" asks for them
local SEND_DELAY = 1             -- seconds: changes in a row make one message
local SET_NAME = { [1] = "Starting set", [35] = "Level 35 set", [45] = "Level 45 set", [60] = "Level 60 set" }

local function Enabled() return not (OpenMapPlusDB and OpenMapPlusDB.hideBooks) end

-- yours: true per book collected
local done = {}
local function Count(has)
	local n = 0
	for i in ipairs(BOOKS) do if has(i) then n = n + 1 end end
	return n
end
local function Scan()
	local quest = C_QuestLog.IsQuestFlaggedCompleted
	for i, b in ipairs(BOOKS) do done[i] = quest(b.quest) or C_Item.GetItemCount(b.item, true) > 0 end
end

-- the party's: full name -> "0101..." (one per book)
local members = {}
local function Bits()
	local t = {}
	for i in ipairs(BOOKS) do t[i] = done[i] and "1" or "0" end
	return table.concat(t)
end
local function Channel() return IsInRaid() and "RAID" or IsInGroup() and "PARTY" or nil end
local sendSoon, askToo
local function Send(ask)
	askToo = askToo or ask
	if sendSoon or not Channel() then return end
	sendSoon = true
	C_Timer.After(SEND_DELAY, function()
		sendSoon = false
		local channel = Channel()
		if not channel then return end
		C_ChatInfo.SendAddonMessage(PREFIX, ("S%d:%s"):format(#BOOKS, Bits()), channel)
		if askToo then C_ChatInfo.SendAddonMessage(PREFIX, "R", channel) end
		askToo = nil
	end)
end
-- (WoW Forever's names are two words, the second given as the realm: "Name Surname")
local function FullName(unit)
	local name, second = UnitName(unit)
	return name and second and second ~= "" and name .. " " .. second or name
end
local function Prune()
	local here = {}
	local unit = IsInRaid() and "raid" or "party"
	for i = 1, IsInRaid() and GetNumGroupMembers() or GetNumSubgroupMembers() do
		local name = FullName(unit .. i)
		if name then here[name] = true end
	end
	for name in pairs(members) do if not here[name] then members[name] = nil end end
end

local function Tip(pin)
	local b, i = pin.book, pin.index
	GameTooltip:SetText(b.name, 1, 0.82, 0)
	GameTooltip:AddLine(pin.place, 1, 1, 1, true)
	GameTooltip:AddLine(SET_NAME[b.set] or "", 0.6, 0.6, 0.6)
	GameTooltip:AddDoubleLine("You", done[i] and "collected" or "missing", 1, 1, 1, done[i] and 0.1 or 1, done[i] and 1 or 0.3,
		done[i] and 0.1 or 0.3)
	local names = {}
	for name in pairs(members) do names[#names + 1] = name end
	table.sort(names)
	for _, name in ipairs(names) do
		local has = members[name]:sub(i, i) == "1"
		GameTooltip:AddDoubleLine(name, has and "collected" or "missing", 1, 1, 1, has and 0.1 or 1, has and 1 or 0.3, has and 0.1 or 0.3)
	end
	GameTooltip:AddLine(" ")
	GameTooltip:AddDoubleLine("Library books", ("%d/%d"):format(Count(function(k) return done[k] end), #BOOKS), 0.4, 0.8, 1, 1, 1, 1)
	for _, name in ipairs(names) do
		local bits = members[name]
		GameTooltip:AddDoubleLine(name, ("%d/%d"):format(Count(function(k) return bits:sub(k, k) == "1" end), #BOOKS),
			0.8, 0.8, 0.8, 0.8, 0.8, 0.8)
	end
	GameTooltip:Show()
end

local pins = {}
local placed = false
local function Look(pin)
	local have = done[pin.index]
	pin.icon:SetDesaturated(have)
	pin.icon:SetAlpha(have and 0.45 or 1)
end
local function Update(layer)
	if not (Enabled() and (layer.zoom or FROM) >= FROM) then
		if placed then for _, pin in ipairs(pins) do pin:Hide() end placed = false end
		return
	end
	if placed and not layer.moved then return end   -- (the canvas as it was: the books where they were)
	placed = true
	for _, pin in ipairs(pins) do layer:PlaceOnMap(pin, pin.loc[1], pin.loc[2] / 100, pin.loc[3] / 100) end
end
local mini = {}                  -- (the minimap's)
local sentBits
local function Refresh()
	Scan()
	for _, pin in ipairs(pins) do Look(pin) end
	for _, pin in ipairs(mini) do Look(pin) end
	local bits = Bits()
	if bits ~= sentBits then sentBits = bits Send() end   -- (the party told of a change only, not each bag update)
end

-- book `i`'s icon `size` across under `parent`, for its place `loc`
local function Make(parent, i, loc, size)
	local b = BOOKS[i]
	local pin = CreateFrame("Frame", nil, parent)
	pin:SetSize(size, size)
	pin:SetMouseClickEnabled(false)
	pin:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_RIGHT") Tip(self) end)
	pin:SetScript("OnLeave", GameTooltip_Hide)
	pin.icon = pin:CreateTexture(nil, "ARTWORK")
	pin.icon:SetAllPoints()
	pin.icon:SetTexture("Interface\\Icons\\" .. b.icon)
	pin.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	pin.book, pin.index, pin.place, pin.loc = b, i, loc[4], loc
	Look(pin)
	return pin
end

ns.OnMap(function()
	local layer = ns.NewLayer("PIN_FRAME_LEVEL_VEHICLE_BELOW_GROUP_MEMBER", Update)
	for i, b in ipairs(BOOKS) do
		for _, loc in ipairs(b.locs) do pins[#pins + 1] = Make(layer.holder, i, loc, ns.ICON_SIZE) end
	end
	Refresh()
end)

ns.OnStart(function()
	for i, b in ipairs(BOOKS) do
		for _, loc in ipairs(b.locs) do
			local pin = Make(Minimap, i, loc, ns.MINIMAP_ICON)
			ns.MinimapIconOnMap(pin, Enabled, loc[1], loc[2] / 100, loc[3] / 100)
			mini[#mini + 1] = pin
		end
	end
	Refresh()
end)

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:RegisterEvent("QUEST_TURNED_IN")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:RegisterEvent("CHAT_MSG_ADDON")
events:SetScript("OnEvent", function(_, event, prefix, msg, _, sender)
	if event == "CHAT_MSG_ADDON" then
		if prefix ~= PREFIX then return end
		local name = sender:gsub("%-[^%-]*$", "")
		if name == FullName("player") then return end
		if msg == "R" then return Send() end
		local n, bits = msg:match("^S(%d+):([01]+)")
		if tonumber(n) == #BOOKS and #bits == #BOOKS then members[name] = bits end
	elseif event == "GROUP_ROSTER_UPDATE" then
		Prune()
		Send(true)
	else
		if event == "PLAYER_ENTERING_WORLD" then C_ChatInfo.RegisterAddonMessagePrefix(PREFIX) Send(true) end
		Refresh()
	end
end)

OpenMapAPI.RegisterMenuToggle("OpenMapPlus", {
	id = "books",
	label = "Library books",
	icon = "Interface\\Icons\\INV_Misc_Book_09",
	section = "OpenMapPlus",
	get = Enabled,
	set = function(on)
		OpenMapPlusDB = OpenMapPlusDB or {}
		OpenMapPlusDB.hideBooks = not on or nil
		ns.MinimapRefresh()
	end,
})
