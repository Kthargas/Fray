local ADDON, F = ...
local L = F.L

-- Fight summary window: the last fight as Fray saw it (length, enemies, deaths, aggro) plus the numbers of
-- the game's own damage meter (C_DamageMeter). The meter's numbers are secret in combat but readable once
-- the fight is over, so they are read right after it. A small Fray button sits at the damage meter's
-- header and opens the window.

local SESSION_CURRENT = Enum and Enum.DamageMeterSessionType and Enum.DamageMeterSessionType.Current or 1
local T = Enum and Enum.DamageMeterType or {}
-- Shown sections: meter type, label, "per second" type (nil = none), how many sources to list
local SECTIONS = {
	{ T.DamageDone or 0, L.SUM_DAMAGE, true },
	{ T.HealingDone or 2, L.SUM_HEALING, true },
	{ T.DamageTaken or 7, L.SUM_TAKEN, true },
	{ T.Interrupts or 5, L.SUM_INTERRUPTS },
	{ T.Dispels or 6, L.SUM_DISPELS },
	{ T.Deaths or 9, L.SUM_DEATHS },
}
local MAX_SOURCES = 5

local function Short(n)
	if type(n) ~= "number" then return "?" end
	if AbbreviateLargeNumbers then return AbbreviateLargeNumbers(math.floor(n + 0.5)) end
	return tostring(math.floor(n + 0.5))
end

-- One meter type of the current (= just ended) session; nil when the meter or its numbers are not readable.
local function ReadMeter(meterType)
	local D = C_DamageMeter
	if not (D and D.GetCombatSessionFromType) then return nil end
	local ok, session = pcall(D.GetCombatSessionFromType, SESSION_CURRENT, meterType)
	if not ok or type(session) ~= "table" or not F.Readable(session) then return nil end
	local total = session.totalAmount
	if not F.Readable(total) or type(total) ~= "number" then return nil end
	local result = { total = total, sources = {} }
	if type(session.combatSources) == "table" then
		for _, src in ipairs(session.combatSources) do
			local amount, name = src.totalAmount, src.name
			if F.AllReadable(amount, name) and type(amount) == "number" and amount > 0 then
				local aps = src.amountPerSecond
				result.sources[#result.sources + 1] = {
					name = name, amount = amount, class = src.classFilename, me = src.isLocalPlayer,
					aps = F.Readable(aps) and type(aps) == "number" and aps or nil,
				}
			end
		end
		table.sort(result.sources, function(a, b) return a.amount > b.amount end)
	end
	return result
end

local function ReadAll(fight)
	fight.meter = {}
	for _, sec in ipairs(SECTIONS) do fight.meter[sec[1]] = ReadMeter(sec[1]) end
	local D = C_DamageMeter
	if D and D.GetSessionDurationSeconds then
		local ok, secs = pcall(D.GetSessionDurationSeconds, SESSION_CURRENT)
		if ok and F.Readable(secs) and type(secs) == "number" and secs > 0 then fight.meterSecs = secs end
	end
end

------------------------------------------------------------------------
-- Window
------------------------------------------------------------------------
local win
local lines = {}

local function Line(i)
	local row = lines[i]
	if row then return row end
	row = CreateFrame("Frame", nil, win.content)
	row:SetHeight(16)
	row:SetPoint("LEFT", 0, 0)
	row:SetPoint("RIGHT", 0, 0)
	row.bar = row:CreateTexture(nil, "BACKGROUND")
	row.bar:SetTexture(F.WHITE)
	row.bar:SetPoint("TOPLEFT")
	row.bar:SetPoint("BOTTOMLEFT")
	row.left = F.CreateText(row, 12, "LEFT")
	row.left:SetPoint("LEFT", 4, 0)
	row.right = F.CreateText(row, 12, "RIGHT")
	row.right:SetPoint("RIGHT", -4, 0)
	lines[i] = row
	return row
end

local function Build()
	win = CreateFrame("Frame", "FraySummaryFrame", UIParent, "BasicFrameTemplateWithInset")
	win:SetSize(320, 420)
	win:SetPoint("CENTER", UIParent, "CENTER", 260, 40)
	win:SetFrameStrata("HIGH")
	win:SetMovable(true)
	win:SetClampedToScreen(true)
	win:EnableMouse(true)
	win:RegisterForDrag("LeftButton")
	win:SetScript("OnDragStart", win.StartMoving)
	win:SetScript("OnDragStop", win.StopMovingOrSizing)
	tinsert(UISpecialFrames, "FraySummaryFrame")
	win.title = win.TitleText or F.CreateText(win, 12, "CENTER")
	if not win.TitleText then win.title:SetPoint("TOP", 0, -5) end
	win.title:SetText(L.TITLE .. ": " .. L.SUM_TITLE)
	local content = CreateFrame("Frame", nil, win)
	content:SetPoint("TOPLEFT", 12, -32)
	content:SetPoint("BOTTOMRIGHT", -12, 10)
	win.content = content
end

local function Fill()
	local fight = F.lastFight
	local n = 0
	local y = 0
	local width = win.content:GetWidth()
	local function Add(left, right, r, g, b, frac, br, bg, bb)
		n = n + 1
		local row = Line(n)
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", win.content, "TOPLEFT", 0, -y)
		row:SetPoint("TOPRIGHT", win.content, "TOPRIGHT", 0, -y)
		row.left:SetText(left or "")
		row.right:SetText(right or "")
		row.left:SetTextColor(r or 1, g or 1, b or 1)
		row.right:SetTextColor(r or 1, g or 1, b or 1)
		if frac and frac > 0 then
			row.bar:SetWidth(math.max(1, width * math.min(1, frac)))
			row.bar:SetVertexColor(br or 0.5, bg or 0.5, bb or 0.5, 0.45)
			row.bar:Show()
		else
			row.bar:Hide()
		end
		row:Show()
		y = y + 17
	end
	local function Gap() y = y + 6 end

	if not fight then
		Add(L.SUM_NONE, nil, 0.8, 0.8, 0.8)
	else
		local secs = fight.meterSecs or fight.secs or 0
		Add(L.SUM_LENGTH, L.SUMMARY_TIME:format(math.floor(secs / 60), math.floor(secs % 60)), 1, 0.82, 0)
		if fight.count > 0 then
			Add(L.SUM_ENEMIES, fight.killed > 0 and L.SUM_ENEMIES_KILLED:format(fight.count, fight.killed) or tostring(fight.count))
		end
		if fight.gained > 0 or fight.lost > 0 then
			Add(L.SUM_AGGRO, L.SUM_AGGRO_VALUE:format(fight.gained, fight.lost))
		end
		local any = false
		for _, sec in ipairs(SECTIONS) do
			local m = fight.meter and fight.meter[sec[1]]
			if m and m.total > 0 then
				any = true
				Gap()
				local head = Short(m.total)
				if sec[3] and secs > 0 then head = head .. "  (" .. Short(m.total / secs) .. L.SUM_PER_SEC .. ")" end
				Add(sec[2], head, 1, 0.82, 0)
				local top = m.sources[1] and m.sources[1].amount or 1
				for i = 1, math.min(#m.sources, MAX_SOURCES) do
					local s = m.sources[i]
					local c = s.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[s.class]
					local right = Short(s.amount)
					if sec[3] and s.aps then right = right .. "  (" .. Short(s.aps) .. ")" end
					local name = s.me and ("> " .. s.name) or s.name
					Add("  " .. name, right, 1, 1, 1, s.amount / top, c and c.r, c and c.g, c and c.b)
				end
			end
		end
		if not any then
			Gap()
			Add(C_DamageMeter and L.SUM_NO_METER or L.SUM_NO_METER_API, nil, 0.7, 0.7, 0.7)
		end
	end
	for i = n + 1, #lines do lines[i]:Hide() end
	win:SetHeight(math.max(120, y + 46))
end

function F.ToggleSummary()
	if not win then Build() end
	if win:IsShown() then
		win:Hide()
	else
		Fill()
		win:Show()
	end
end

-- After each fight: read the meter (readable again now) and refresh an open window.
function F.OnFightEnded(fight)
	C_Timer.After(0.3, function()
		if InCombatLockdown() then return end
		ReadAll(fight)
		if win and win:IsShown() and F.lastFight == fight then Fill() end
	end)
end

------------------------------------------------------------------------
-- Button at the damage meter's header
------------------------------------------------------------------------
local button

local function MeterWindow()
	local dm = _G.DamageMeter
	if dm and dm.GetPrimarySessionWindow then
		local ok, w = pcall(dm.GetPrimarySessionWindow, dm)
		if ok and w then return w end
	end
	return _G.DamageMeterSessionWindow1
end

local function UpdateButton()
	if not button then return end
	local w = button.meter
	button:SetShown(F.db and F.db.alerts.meterButton ~= false and w and w:IsVisible() or false)
end
F.UpdateMeterButton = UpdateButton

-- Our own frame (parent UIParent), only anchored to the meter and following its visibility through hooks,
-- so nothing of Blizzard's damage meter is changed.
local function AttachButton()
	if button then return true end
	local w = MeterWindow()
	if not w then return false end
	button = CreateFrame("Button", "FrayMeterButton", UIParent)
	button.meter = w
	button:SetSize(20, 20)
	button:SetPoint("RIGHT", w.Header or w, "LEFT", -2, w.Header and -4 or 0)
	button:SetFrameStrata(w:GetFrameStrata())
	button:SetFrameLevel(w:GetFrameLevel() + 5)
	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetAllPoints()
	icon:SetTexture(F.TEXROOT .. "Icon")
	button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	button:SetScript("OnClick", F.ToggleSummary)
	button:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip_SetTitle(GameTooltip, L.SUM_TITLE)
		GameTooltip:AddLine(L.SUM_BUTTON_TT, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", GameTooltip_Hide)
	w:HookScript("OnShow", UpdateButton)
	w:HookScript("OnHide", UpdateButton)
	-- the meter's parent decides (hidden out of a group etc.)
	local parent = w:GetParent()
	if parent and parent ~= UIParent then
		parent:HookScript("OnShow", UpdateButton)
		parent:HookScript("OnHide", UpdateButton)
	end
	UpdateButton()
	return true
end

local tries = 0
local function TryAttach()
	if AttachButton() or tries >= 10 then return end
	tries = tries + 1
	C_Timer.After(2, TryAttach)
end
F:On("PLAYER_ENTERING_WORLD", function() TryAttach() end)
F:On("ADDON_LOADED", function(_, name) if name == "Blizzard_DamageMeter" then TryAttach() end end)
