-- A search box in OpenMap's menu, by its tabs: every switch of every tab whose name has all the words typed is listed
-- under it, ticked as it is, and clicking one turns it on or off there. The switches are read from the menu itself
-- (each tab filled once as the box is clicked into), so whatever OpenMap or another addon adds is found too.
local OM = OpenMap:GetModule("worldmap")

local MOST = 14                  -- results listed at most
local ROW_H = 20

local menu, box, list
local index = {}                 -- { label, tab name, row (OpenMap's: { label, get, set, icon = }) }
local rows = {}

-- the menu's checklist: the frame in its scrolling body that keeps the rows' boxes
local function Checks()
	for _, f in ipairs({ menu:GetChildren() }) do
		local body = f.GetScrollChild and f:GetScrollChild()
		if body then
			for _, c in ipairs({ body:GetChildren() }) do if c.boxes then return c end end
		end
	end
end

-- every tab filled in turn, its shown rows kept, then the tab that was open again
local function BuildIndex()
	wipe(index)
	local was = OM.db.menuTab
	for _, tab in ipairs(menu.tabs) do
		OM.db.menuTab = tab.key
		OM:RefreshPanel()
		local checks = Checks()
		for _, it in ipairs(checks and checks.boxes or {}) do
			if it:IsShown() and it.row then
				index[#index + 1] = { it.row[1]:lower(), (tab.Text or tab):GetText(), it.row }
			end
		end
	end
	OM.db.menuTab = was
	OM:RefreshPanel()
end

local function Row(i)
	local r = rows[i]
	if r then return r end
	r = CreateFrame("Button", nil, list)
	r:SetHeight(ROW_H)
	r:SetPoint("TOPLEFT", 6, -6 - (i - 1) * ROW_H)
	r:SetPoint("RIGHT", -6, 0)
	r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	r.check = r:CreateTexture(nil, "ARTWORK")
	r.check:SetSize(18, 18)
	r.check:SetPoint("LEFT")
	r.label = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	r.label:SetPoint("LEFT", r.check, "RIGHT", 4, 0)
	r.tab = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	r.tab:SetPoint("RIGHT", -2, 0)
	r.label:SetPoint("RIGHT", r.tab, "LEFT", -6, 0)
	r.label:SetJustifyH("LEFT")
	r.label:SetWordWrap(false)
	r:SetScript("OnClick", function(self)
		local row = self.entry[3]
		row[3](not row[2]())
		OM:RefreshPanel()
		self.check:SetTexture(row[2]() and "Interface\\Buttons\\UI-CheckBox-Check" or "Interface\\Buttons\\UI-CheckBox-Up")
	end)
	rows[i] = r
	return r
end

local function Show()
	local words = {}
	for w in box:GetText():lower():gmatch("%S+") do words[#words + 1] = w end
	local n = 0
	if #words > 0 then
		for _, e in ipairs(index) do
			local all = true
			for _, w in ipairs(words) do all = all and e[1]:find(w, 1, true) ~= nil end
			if all and n < MOST then
				n = n + 1
				local r = Row(n)
				r.entry = e
				r.label:SetText(e[3][1])
				r.tab:SetText(e[2])
				r.check:SetTexture(e[3][2]() and "Interface\\Buttons\\UI-CheckBox-Check" or "Interface\\Buttons\\UI-CheckBox-Up")
				r:Show()
			end
		end
	end
	for i = n + 1, #rows do rows[i]:Hide() end
	list:SetHeight(n * ROW_H + 12)
	list:SetShown(#words > 0)
	list.none:SetShown(n == 0)
	if n == 0 then list:SetHeight(ROW_H + 12) end
end

local function Attach()
	menu = OpenMapMenu
	if box or not (menu and menu.tabs and menu.tabs[1]) then return end
	box = CreateFrame("EditBox", nil, menu, "SearchBoxTemplate")
	box:SetHeight(20)
	box:SetPoint("BOTTOMLEFT", menu.tabs[#menu.tabs], "BOTTOMRIGHT", 20, 6)   -- (the rest of the tabs' row)
	box:SetPoint("RIGHT", menu, "RIGHT", -24, 0)
	box.Instructions:SetText("Search settings")
	box:HookScript("OnEditFocusGained", BuildIndex)
	box:HookScript("OnTextChanged", Show)
	box:HookScript("OnHide", function() box:SetText("") end)
	list = CreateFrame("Frame", nil, box, "BackdropTemplate")
	list:SetFrameStrata("FULLSCREEN_DIALOG")
	list:SetPoint("TOPLEFT", box, "BOTTOMLEFT", -6, -2)
	list:SetPoint("TOPRIGHT", box, "BOTTOMRIGHT", 2, -2)
	list:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
		insets = { left = 3, right = 3, top = 3, bottom = 3 } })
	list:SetBackdropColor(0.06, 0.05, 0.04, 0.96)
	list:SetBackdropBorderColor(0.6, 0.5, 0.35)
	list.none = list:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	list.none:SetPoint("TOPLEFT", 10, -10)
	list.none:SetText("No setting has that name")
	list:Hide()
end

if OpenMapMenu then Attach() else hooksecurefunc(OM, "SetupPanel", Attach) end
