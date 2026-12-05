-- Questie's own townsfolk icons (it shows innkeepers, mailboxes and flight masters by default) left off OpenMap's
-- stitched map for the kinds OpenMap draws there itself: else the two sat side by side, OpenMap's declutter moving
-- its own beside Questie's.
local _, ns = ...
local OM = OpenMap:GetModule("worldmap")

local KINDS = { Innkeeper = "innkeeper", Mailbox = "mailbox", Repair = "repair", Banker = "banker",
	Auctioneer = "auctioneer", ["Stable Master"] = "stable", ["Class Trainer"] = "classTrainer", ["Spirit Healer"] = "spirit" }

local function Doubled(icon)
	local kind = icon.isManualIcon and icon.manualType
	if kind == "Flight Master" then return OM.db.flight end
	return KINDS[kind] and OM.db.townsfolk[KINDS[kind]] or false
end

-- Questie's copy of the pins library: its own module (Questie 12.8 and later), else its HereBeDragons copy
local function Provider()
	local libs = OM.OwnPinLibs and OM.OwnPinLibs() or {}
	local pins = libs[OM.QUESTIE_MODULE] or libs["HereBeDragonsQuestie-Pins-2.0"]
	return pins and pins.worldmapProvider
end

-- wrapped over OpenMap's own HandlePin once it's there (openmapPins), again if anything put another in its place
local ours
local function Wrap()
	local provider = Provider()
	if not (provider and provider.openmapPins) or provider.HandlePin == ours then return end
	local handle = provider.HandlePin
	ours = function(self, icon, ...)
		if OM.IsStitched() and Doubled(icon) then return end
		return handle(self, icon, ...)
	end
	provider.HandlePin = ours
	if WorldMapFrame:IsShown() then provider:RefreshAllData() end   -- (those placed already: again, without)
end

-- a kind turned on or off in OpenMap: Questie's icons placed again, the map open (it places them as it opens)
local shownKey
hooksecurefunc(OM, "RefreshTownsfolk", function()
	local key = tostring(OM.db.flight)
	for _, kind in pairs(KINDS) do key = key .. tostring(OM.db.townsfolk[kind]) end
	if key == shownKey then return end
	local first = shownKey == nil
	shownKey = key
	local provider = Provider()
	if not first and provider and provider:GetMap() and WorldMapFrame:IsShown() then provider:RefreshAllData() end
end)

ns.OnMap(function()
	-- (OpenMap sets its own up a moment after the map opens)
	WorldMapFrame:HookScript("OnShow", function() Wrap() C_Timer.After(1, Wrap) end)
end)
