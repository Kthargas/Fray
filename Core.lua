local ADDON, F = ...
local L = F.L
_G.Fray = F

F.version = C_AddOns and C_AddOns.GetAddOnMetadata(ADDON, "Version") or "1.2.0"
F.modules = {}
F.order = {}
F.movables = {}
F.unlocked = false

F.WHITE = "Interface\\Buttons\\WHITE8X8"
-- Fray's own files: the logo, the aggro shields and an invisible mask that rounds the right end of the
-- health and resource bars (Blizzard's own masks cannot be mirrored). Everything else is Blizzard art.
F.TEXROOT = "Interface\\AddOns\\Fray\\Textures\\"
F.BAR_MASK = F.TEXROOT .. "BarMask"
F.ICON = F.TEXROOT .. "Icon"
F.SHIELD_RIM = { 0.88, 0.70, 0.48 }   -- bronze tint of the shield frame
F.FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

-- Blizzard atlases: one candidate list per purpose, the first name the client knows is used.
F.ATLAS = {
	-- Blizzard's target frame (Dragonflight): frame, combat glow, type bar, bars
	tFrame = { "UI-HUD-UnitFrame-Target-PortraitOn" },
	tRareFrame = { "UI-HUD-UnitFrame-Target-Rare-PortraitOn" },
	tFlash = { "UI-HUD-UnitFrame-Target-PortraitOn-InCombat" },
	tType = { "UI-HUD-UnitFrame-Target-PortraitOn-Type" },
	tHealth = { "UI-HUD-UnitFrame-Target-PortraitOn-Bar-Health" },
	tMana = { "UI-HUD-UnitFrame-Target-PortraitOn-Bar-Mana" },
	tRage = { "UI-HUD-UnitFrame-Target-PortraitOn-Bar-Rage" },
	tEnergy = { "UI-HUD-UnitFrame-Target-PortraitOn-Bar-Energy" },
	tFocus = { "UI-HUD-UnitFrame-Target-PortraitOn-Bar-Focus" },
	tRunic = { "UI-HUD-UnitFrame-Target-PortraitOn-Bar-RunicPower" },
	tStar = { "UnitFrame-Target-PortraitOn-Boss-Rare-Star", "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Rare-Star" },
	-- small dragon icons of the nameplates (elite gold, rare elite silver)
	eliteGold = { "nameplates-icon-elite-gold", "Nameplates-Icon-Elite-Gold", "nameplates-icon-elite-boss" },
	eliteSilver = { "nameplates-icon-elite-silver", "Nameplates-Icon-Elite-Silver" },
	-- Blizzard's cast bar
	castFrame = { "UI-CastingBar-Frame" },
	castBack = { "UI-CastingBar-Background" },
	castFill = { "UI-CastingBar-Filling-Standard", "ui-castingbar-filling-standard" },
	castChannel = { "UI-CastingBar-Filling-Channel", "ui-castingbar-filling-channel" },
	castLocked = { "UI-CastingBar-Uninterruptable", "ui-castingbar-uninterruptable" },
	castInterrupted = { "UI-CastingBar-Interrupted", "ui-castingbar-interrupted" },
	castSpark = { "UI-CastingBar-Pip", "ui-castingbar-pip", "UI-CastingBar-Spark" },
}

function F.AtlasName(key)
	F.atlasCache = F.atlasCache or {}
	local c = F.atlasCache[key]
	if c ~= nil then return c or nil end
	local list = F.ATLAS[key]
	if list and C_Texture and C_Texture.GetAtlasInfo then
		for _, n in ipairs(list) do
			local ok, info = pcall(C_Texture.GetAtlasInfo, n)
			if ok and info then
				F.atlasCache[key] = n
				return n
			end
		end
	end
	F.atlasCache[key] = false
	return nil
end

-- Name and size of an atlas (nil if the client does not know it)
function F.AtlasInfo(key)
	local name = F.AtlasName(key)
	if not name then return nil end
	local ok, info = pcall(C_Texture.GetAtlasInfo, name)
	if ok and info then return name, info.width or 0, info.height or 0 end
end

-- Bar made of three parts of an atlas (left cap, stretched middle, right cap); capPx = cap width in the atlas
function F.AtlasThreeSlice(parent, key, layer, sub, capPx)
	local name, w, h = F.AtlasInfo(key)
	if not name then return nil end
	local cap = math.min(0.45, (capPx or 12) / math.max(w, 1))
	local t = { capFrac = cap, atlasW = w, atlasH = h }
	local function piece(l, r)
		local x = parent:CreateTexture(nil, layer, nil, sub or 0)
		x:SetAtlas(name, false)
		x:SetTexCoord(l, r, 0, 1)
		return x
	end
	t.L, t.M, t.R = piece(0, cap), piece(cap, 1 - cap), piece(1 - cap, 1)
	return t
end

-- Position relative to the parent's TOPLEFT (x to the right, y downwards)
function F.PlaceThreeSlice(t, parent, x, y, w, h)
	local capw = t.capFrac * t.atlasW * (h / math.max(t.atlasH, 1))
	t.L:ClearAllPoints(); t.L:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y); t.L:SetSize(capw, h)
	t.R:ClearAllPoints(); t.R:SetPoint("TOPLEFT", parent, "TOPLEFT", x + w - capw, -y); t.R:SetSize(capw, h)
	t.M:ClearAllPoints()
	t.M:SetPoint("TOPLEFT", t.L, "TOPRIGHT", 0, 0)
	t.M:SetPoint("BOTTOMRIGHT", t.R, "BOTTOMLEFT", 0, 0)
end

local defaults = {
	scale = 1,
	scales = {},
	modules = { enemy = true, cast = true, alerts = true },
	pos = {},
	minimap = { hide = false, angle = 215 },
	grid = { enabled = true, size = 10 },
	enemy = { showAll = false, perCol = 6, threatOrange = 50, maxRows = 12, sort = "pull",
		plateWarn = true, showPercent = true, showPower = true, showMarker = true, showElite = true, showShield = true,
		tooltip = true, showDebuffs = true, showHeader = true, showCC = true, showTaunt = true },
	cast = { onlyHostile = false, hideGroup = true, target = true, focus = true, showIcon = true, showTime = true,
		kick = true, kickGlow = true },
	alerts = { sound = true, lowHealth = true, lowHealthPct = 25, gain = true, gainTank = false, loss = true,
		tankWarn = true, ccBreak = true, threatHigh = true, threatPct = 90, onlyInGroup = true, onlyInCombat = true, pause = 8,
		hold = 2.6, textSize = 24, showName = true, summary = false,
		soundGain = "raid", soundLoss = "alarm", soundThreat = "boss", soundLow = "alarm" },
}

local function Merge(dst, src)
	for k, v in pairs(src) do
		if type(v) == "table" then
			if type(dst[k]) ~= "table" then dst[k] = {} end
			Merge(dst[k], v)
		elseif dst[k] == nil then
			dst[k] = v
		end
	end
end

function F.Print(...)
	print("|cffffd100" .. L.TITLE .. ":|r", ...)
end

------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------
local handlers = {}
local eventFrame = CreateFrame("Frame")
eventFrame:SetScript("OnEvent", function(_, event, ...)
	local list = handlers[event]
	if list then
		for i = 1, #list do list[i](event, ...) end
	end
end)

-- Several handlers per event; unknown events (other client build) are ignored.
function F:On(event, fn)
	if not handlers[event] then
		handlers[event] = {}
		pcall(eventFrame.RegisterEvent, eventFrame, event)
	end
	table.insert(handlers[event], fn)
end

------------------------------------------------------------------------
-- Modules
------------------------------------------------------------------------
function F:RegisterModule(name, mod)
	mod.name = name
	self.modules[name] = mod
	table.insert(self.order, name)
end

function F:IsEnabled(name)
	return self.db and self.db.modules[name] and true or false
end

------------------------------------------------------------------------
-- Small UI helpers
------------------------------------------------------------------------
function F.CreateText(parent, size, justify, layer)
	local fs = parent:CreateFontString(nil, layer or "OVERLAY")
	fs:SetFont(F.FONT, size or 11, "")
	fs:SetShadowColor(0, 0, 0, 1)
	fs:SetShadowOffset(1, -1)
	fs:SetJustifyH(justify or "LEFT")
	if fs.SetWordWrap then fs:SetWordWrap(false) end
	return fs
end

-- Thin line border from plain colour (no texture file).
function F.CreateBorder(frame, size, layer)
	local b = {}
	local edges = {}
	for i = 1, 4 do
		local t = frame:CreateTexture(nil, layer or "OVERLAY")
		t:SetTexture(F.WHITE)
		edges[i] = t
	end
	local top, bottom, left, right = edges[1], edges[2], edges[3], edges[4]
	top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(size)
	bottom:SetPoint("BOTTOMLEFT"); bottom:SetPoint("BOTTOMRIGHT"); bottom:SetHeight(size)
	left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT"); left:SetWidth(size)
	right:SetPoint("TOPRIGHT"); right:SetPoint("BOTTOMRIGHT"); right:SetWidth(size)
	function b:SetColor(r, g, bl, a)
		for i = 1, 4 do edges[i]:SetVertexColor(r, g, bl, a or 1) end
	end
	function b:Show() for i = 1, 4 do edges[i]:Show() end end
	function b:Hide() for i = 1, 4 do edges[i]:Hide() end end
	b:Hide()
	return b
end

------------------------------------------------------------------------
-- Threat / enemies
------------------------------------------------------------------------
function F.InGroup()
	return IsInGroup() and true or false
end

local STATUS_PCT = { [0] = 20, [1] = 70, [2] = 95, [3] = 100 }

------------------------------------------------------------------------
-- Secret values (Forever / newer clients): many numbers (health, threat ...) are "secret" in combat.
-- They must not be compared, calculated with or formatted; they can only be passed to functions
-- that accept them (StatusBar:SetValue, FontString:SetFormattedText).
------------------------------------------------------------------------
function F.Readable(v)
	if v == nil or not canaccessvalue then return true end
	return canaccessvalue(v) and true or false
end

function F.AllReadable(...)
	for i = 1, select("#", ...) do
		if not F.Readable((select(i, ...))) then return false end
	end
	return true
end

-- Returns a boolean only if it is readable (otherwise false).
function F.Bool(v)
	return F.Readable(v) and v and true or false
end

F.HasCombatLog = CombatLogGetCurrentEventInfo ~= nil
F.SCALE100 = CurveConstants and CurveConstants.ScaleTo100

-- Is the unit targeting you? Returns true/false, and as a second value the client's secret answer when it
-- hides it: in dungeons and raids comparisons of compound tokens like "nameplate3target" are always secret.
-- A secret answer cannot be tested, only handed to widgets (SetAlphaFromBoolean ...).
function F.TargetsMe(unit)
	local tt = unit .. "target"
	local exists = UnitExists(tt)
	if F.Readable(exists) and not exists then return false end
	local same = UnitIsUnit(tt, "player")
	if F.Readable(same) then return same and true or false end
	return false, same
end

-- Health bar: SetValue/SetMinMaxValues also accept secret values. smooth: the client glides the bar to the
-- new value (StatusBar interpolation, where the client has it).
local SMOOTH = Enum and Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.ExponentialEaseOut
function F.SetHealthBar(bar, unit, smooth)
	bar:SetMinMaxValues(0, UnitHealthMax(unit))
	if smooth and SMOOTH and pcall(bar.SetValue, bar, UnitHealth(unit), SMOOTH) then return end
	bar:SetValue(UnitHealth(unit))
end

-- Something worth watching: you or your group are in combat. Out of it the enemy list and the alerts
-- check far less often.
local busyAt, busyValue = 0, false
function F.Busy()
	local now = GetTime()
	if now - busyAt < 0.25 then return busyValue end
	busyAt = now
	busyValue = F.CheckBusy()
	return busyValue
end

function F.CheckBusy()
	if InCombatLockdown() or F.Bool(UnitAffectingCombat("player")) or F.Bool(UnitAffectingCombat("pet")) then return true end
	if F.db and F.db.enemy.showAll then return true end
	if IsInRaid() then
		for i = 1, GetNumGroupMembers() do
			if F.Bool(UnitAffectingCombat("raid" .. i)) then return true end
		end
	elseif IsInGroup() then
		for i = 1, 4 do
			if F.Bool(UnitAffectingCombat("party" .. i)) then return true end
		end
	end
	return false
end

-- Dungeons and raids: the client hides threat and whom an enemy targets.
function F.ThreatHidden()
	local inside, kind = IsInInstance()
	return inside and (kind == "party" or kind == "raid") or false
end

-- Crowd control on an enemy (polymorph, sap, trap, fear, stun ...): the client's own list of crowd
-- control effects, whoever cast them. Returns the aura when there is one, false when there is none, nil when
-- the client keeps it secret.
function F.CCAura(unit)
	if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return nil end
	local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, 1, "HARMFUL|CROWD_CONTROL")
	if not ok then return nil end
	local tested, present = pcall(function() return aura ~= nil end)
	if not tested or not F.Readable(present) then return nil end
	return present and aura or false
end

-- Health as percent text: UnitHealthPercent (may be secret) -> SetFormattedText; otherwise calculated.
function F.SetPercentText(fs, unit)
	if UnitHealthPercent and F.SCALE100 then
		fs:SetFormattedText("%.0f%%", UnitHealthPercent(unit, true, F.SCALE100))
		return
	end
	local cur, max = UnitHealth(unit), UnitHealthMax(unit)
	if F.AllReadable(cur, max) and type(cur) == "number" and type(max) == "number" and max > 0 then
		fs:SetText(string.format("%d%%", math.floor(cur / max * 100 + 0.5)))
	else
		fs:SetText("")
	end
end

-- Returns: tanking (bool), status (0-3, nil = unknown), pct (0-100, nil = unknown), known (bool: the threat
-- numbers were readable), hidden (the client's secret "enemy is on you" answer, only when neither threat nor
-- the enemy's target could be read - e.g. in dungeons; usable for display only).
-- Every value is checked on its own: the client may hide the numbers but still show the threat state.
-- The client hides the threat numbers for nameplateN tokens but gives them out for the same mob as
-- "target", "focus" or "mouseover" (checked in game, 2026-12). Use such a token when it is the same unit.
local DIRECT_TOKENS = { "target", "focus", "mouseover" }
local function ThreatToken(unit)
	if not (type(unit) == "string" and unit:match("^nameplate")) then return unit end
	for _, token in ipairs(DIRECT_TOKENS) do
		local ok, same = pcall(UnitIsUnit, unit, token)
		if ok and F.Readable(same) and same then return token end
	end
	return unit
end

function F.GetThreat(unit)
	local tanking, status, pct, hidden
	local numbersHidden = false
	if UnitDetailedThreatSituation then
		local t, s, p = UnitDetailedThreatSituation("player", ThreatToken(unit))
		if F.Readable(t) then tanking = t else hidden = t end
		if F.Readable(s) then status = s end
		if F.Readable(p) then pct = p else numbersHidden = true end
		if not F.Readable(s) then numbersHidden = true end
	end
	if status == nil and UnitThreatSituation then
		local s = UnitThreatSituation("player", unit)
		if F.Readable(s) then status = s else numbersHidden = true end
	end
	if type(status) ~= "number" then status = nil end
	if type(pct) ~= "number" then pct = nil end
	-- status 2/3: you are the enemy's current target
	if status ~= nil and (tanking == nil or not F.Readable(tanking)) then tanking = status >= 2 end
	if status == nil then
		local me, secret = F.TargetsMe(unit)
		if me then
			tanking, status = true, 3
		elseif secret ~= nil then
			hidden = secret
		end
	end
	if tanking ~= nil then hidden = nil end
	local known = pct ~= nil or not numbersHidden
	if status and not pct then pct = STATUS_PCT[status] end
	if tanking then pct = 100 end
	return tanking and true or false, status, pct, known, hidden
end

local function IsFriendlyGroupUnit(tt)
	if not F.Bool(UnitExists(tt)) or not F.Bool(UnitIsFriend("player", tt)) then return false end
	-- only you, your group/raid and their companions - no foreign players
	if F.Bool(UnitIsUnit(tt, "player")) or F.Bool(UnitInParty(tt)) or F.Bool(UnitInRaid(tt))
		or F.Bool(UnitIsUnit(tt, "pet")) then
		return true
	end
	for i = 1, 4 do
		if F.Bool(UnitIsUnit(tt, "partypet" .. i)) then return true end
	end
	return false
end

-- Combat log tracking (only where a combat log exists): whoever last exchanged damage/spells
-- with us/the group counts as in combat for 20 s - regardless of whether it is a target or gives threat.
F.recent = {}
local RECENT_SECS = 20
if F.HasCombatLog then
	F:On("COMBAT_LOG_EVENT_UNFILTERED", function()
		local _, sub, _, sGUID, _, sFlags, _, dGUID, _, dFlags = CombatLogGetCurrentEventInfo()
		if not sGUID or not dGUID or not sub then return end
		if sub == "UNIT_DIED" or sub == "PARTY_KILL" or sub == "UNIT_DESTROYED" then
			F.recent[dGUID] = nil
			local fight = F.fight
			if sub == "UNIT_DIED" and fight and fight.seen[dGUID] and not fight.dead[dGUID] then
				fight.dead[dGUID] = true
				fight.killed = fight.killed + 1
			end
			return
		end
		if sub:find("^ENVIRONMENTAL") then return end
		sFlags, dFlags = sFlags or 0, dFlags or 0
		if bit.band(sFlags, 7) > 0 and bit.band(dFlags, 0x40) > 0 then
			F.recent[dGUID] = GetTime()
		elseif bit.band(dFlags, 7) > 0 and bit.band(sFlags, 0x40) > 0 then
			F.recent[sGUID] = GetTime()
		end
	end)
end

-- guid -> true once the enemy was seen fighting us/our group; stays while it is in combat
F.tagged = {}
F:On("PLAYER_REGEN_ENABLED", function() wipe(F.tagged) end)

-- Fight summary (optional): one chat line after combat with its length, the enemies on the list, how
-- many of them died (where the client has a combat log) and how often you lost or gained aggro.
function F.NoteEnemy(guid)
	local fight = F.fight
	if not fight or guid == nil or not F.Readable(guid) or fight.seen[guid] then return end
	fight.seen[guid] = true
	fight.count = fight.count + 1
end

function F.NoteAlert(title)
	local fight = F.fight
	if not fight then return end
	if title == L.ALERT_LOST then fight.lost = fight.lost + 1 end
	if title == L.ALERT_AGGRO then fight.gained = fight.gained + 1 end
end

F:On("PLAYER_REGEN_DISABLED", function()
	F.fight = { start = GetTime(), seen = {}, dead = {}, count = 0, killed = 0, lost = 0, gained = 0 }
end)
F:On("PLAYER_REGEN_ENABLED", function()
	local fight = F.fight
	F.fight = nil
	if not (fight and F.db and F.db.alerts.summary) then return end
	local secs = GetTime() - fight.start
	if secs < 5 or fight.count == 0 then return end
	local parts = { L.SUMMARY_TIME:format(math.floor(secs / 60), math.floor(secs % 60)) }
	if F.HasCombatLog then
		parts[#parts + 1] = L.SUMMARY_ENEMIES_KILLED:format(fight.count, fight.killed)
	else
		parts[#parts + 1] = L.SUMMARY_ENEMIES:format(fight.count)
	end
	if fight.gained > 0 then parts[#parts + 1] = L.SUMMARY_GAINED:format(fight.gained) end
	if fight.lost > 0 then parts[#parts + 1] = L.SUMMARY_LOST:format(fight.lost) end
	F.Print(L.SUMMARY .. " " .. table.concat(parts, ", "))
end)

-- An enemy fighting us or our group (or all hostile ones if showAll).
function F.IsEngaged(unit, strict)
	if not F.Bool(UnitExists(unit)) then return false end
	local dead = UnitIsDeadOrGhost(unit)
	if F.Readable(dead) and dead then return false end
	if not F.Bool(UnitCanAttack("player", unit)) then return false end
	if F.db.enemy.showAll and not strict then return true end
	local guid = UnitGUID(unit)
	local gk = F.Readable(guid) and guid or nil
	local t = gk and F.recent[gk]
	if t then
		if GetTime() - t < RECENT_SECS then
			F.tagged[gk] = true
			return true
		end
		F.recent[gk] = nil
	end
	if not F.Bool(UnitAffectingCombat(unit)) then
		if gk then F.tagged[gk] = nil end
		return false
	end
	local _, status = F.GetThreat(unit)
	if status ~= nil or IsFriendlyGroupUnit(unit .. "target") then
		if gk then F.tagged[gk] = true end
		return true
	end
	-- Was fighting us before and is still in combat: keep it, e.g. when a stranger outside the group
	-- attacks an enemy that is tagged by us.
	return gk ~= nil and F.tagged[gk] == true
end

-- Enemies that may have no nameplate: target, focus, boss frames and the targets of the group or raid.
local EXTRA_PARTY, EXTRA_RAID = { "target", "focus" }, { "target", "focus" }
for i = 1, 5 do
	EXTRA_PARTY[#EXTRA_PARTY + 1] = "boss" .. i
	EXTRA_RAID[#EXTRA_RAID + 1] = "boss" .. i
end
for i = 1, 4 do EXTRA_PARTY[#EXTRA_PARTY + 1] = "party" .. i .. "target" end
for i = 1, 40 do EXTRA_RAID[#EXTRA_RAID + 1] = "raid" .. i .. "target" end

function F.ExtraUnits()
	return IsInRaid() and EXTRA_RAID or EXTRA_PARTY
end

function F.EnumerateEnemies()
	local list, seen = {}, {}
	local function add(unit)
		if unit and F.IsEngaged(unit) then
			local guid = UnitGUID(unit)
			if not F.Readable(guid) then guid = nil end
			if not guid or not seen[guid] then
				if guid then seen[guid] = true end
				list[#list + 1] = unit
			end
		end
	end
	-- Query unit tokens directly (C_NamePlate.GetNamePlates does not return usable data on every client).
	for i = 1, 40 do add("nameplate" .. i) end
	for _, unit in ipairs(F.ExtraUnits()) do add(unit) end
	return list
end

------------------------------------------------------------------------
-- Movable frames
------------------------------------------------------------------------
-- Scale: overall factor times the factor of the single frame. Positions are stored in UIParent units
-- (centre of the frame), so the centre stays in place when scaling.
function F.GetScale(key)
	local s = (F.db.scale or 1) * ((F.db.scales and F.db.scales[key]) or 1)
	return math.max(0.4, math.min(2.5, s))
end

local function Place(frame, m)
	local p = F.db.pos[m.key]
	local x = p and p.x or m.defX
	local y = p and p.y or m.defY
	local s = F.GetScale(m.key)
	frame:SetScale(s)
	frame:ClearAllPoints()
	frame:SetPoint("CENTER", UIParent, "CENTER", x / s, y / s)
end

------------------------------------------------------------------------
-- Profiles and role
------------------------------------------------------------------------
F.SHARED = "Default"

function F.CharKey()
	-- GetRealmName is ready at load time (UnitFullName may not be yet), so keys stay the same every session.
	return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
end

-- Make another profile the live settings at once (no reload): the modules read F.db when they draw.
function F.ActivateProfile(name)
	local db = F.root.profiles[name]
	Merge(db, defaults)
	db.frameStyle = nil
	F.db = db
	if F.unlocked then F:SetLocked(true) end
	for _, mname in ipairs(F.order) do
		local m = F.modules[mname]
		if m.SetEnabled then
			local ok, err = pcall(m.SetEnabled, m, F:IsEnabled(mname))
			if not ok then geterrorhandler()(err) end
		end
	end
	if F.modules.enemy and F.modules.enemy.ApplyLayout then F.modules.enemy:ApplyLayout() end
	F.ApplyScale()
	if F.modules.options and F.modules.options.Refresh then F.modules.options:Refresh() end
end

-- Shapeshift forms that mean tanking (classic-style specs): bear, dire bear, defensive stance.
local TANK_FORMS = { [5] = true, [8] = true, [18] = true }

-- Tank mode: chosen per character, or detected from the group role, the specialisation or a tank form.
function F.IsTank()
	local role = F.char and F.char.role or "AUTO"
	if role == "TANK" then return true end
	if role == "DPS" then return false end
	if UnitGroupRolesAssigned and UnitGroupRolesAssigned("player") == "TANK" then return true end
	if GetSpecialization and GetSpecializationRole then
		local spec = GetSpecialization()
		if spec and GetSpecializationRole(spec) == "TANK" then return true end
	end
	local form = GetShapeshiftFormID and GetShapeshiftFormID()
	return form and TANK_FORMS[form] or false
end

-- Delete all settings; the defaults apply again on the next load
function F.ResetAll()
	if InCombatLockdown() then F.Print(L.NOT_IN_COMBAT) return end
	for k in pairs(F.db) do F.db[k] = nil end
	ReloadUI()
end

function F.ApplyScale()
	if InCombatLockdown() then F.Print(L.NOT_IN_COMBAT) return end
	for _, m in ipairs(F.movables) do
		Place(m.frame, m)
		local ov = m.overlay
		if ov and ov:IsShown() then
			local s = F.GetScale(m.key)
			ov:SetSize(math.max(m.frame:GetWidth() * s, 40), math.max(m.frame:GetHeight() * s, 24))
			local cx, cy = ov:GetCenter()
			if cx and cy then ov:UpdateCoords(cx - UIParent:GetWidth() / 2, cy - UIParent:GetHeight() / 2) end
		end
	end
end

function F:MakeMovable(frame, key, label, defX, defY)
	local m = { frame = frame, key = key, label = label, defX = defX, defY = defY }
	table.insert(self.movables, m)
	if not InCombatLockdown() then Place(frame, m) end
	return m
end

local function CreateOverlay(m)
	local ov = CreateFrame("Frame", nil, UIParent)
	ov:SetFrameStrata("FULLSCREEN_DIALOG")
	ov:SetClampedToScreen(true)
	ov:SetMovable(true)
	ov:EnableMouse(true)
	ov:RegisterForDrag("LeftButton")
	local t = ov:CreateTexture(nil, "BACKGROUND")
	t:SetAllPoints()
	t:SetTexture(F.WHITE)
	t:SetVertexColor(0.2, 0.6, 1, 0.4)
	local fs = F.CreateText(ov, 12, "CENTER")
	fs:SetPoint("CENTER", 0, 7)
	fs:SetText(m.label)
	-- Coordinates: top left corner, origin bottom left (X to the right, Y upwards)
	local cs = F.CreateText(ov, 11, "CENTER")
	cs:SetPoint("CENTER", 0, -7)
	cs:SetTextColor(1, 0.82, 0.35)
	function ov:UpdateCoords(x, y)
		local w, h = self:GetSize()
		local left = UIParent:GetWidth() / 2 + x - w / 2
		local top = UIParent:GetHeight() / 2 + y + h / 2
		cs:SetText(string.format("X %d   Y %d", math.floor(left + 0.5), math.floor(top + 0.5)))
	end
	ov:SetScript("OnDragStart", function(self)
		local cx, cy = GetCursorPosition()
		local es = UIParent:GetEffectiveScale()
		local ux, uy = UIParent:GetCenter()
		local fx, fy = self:GetCenter()
		self.drag = { cx = cx / es, cy = cy / es, x = fx - ux, y = fy - uy }
		self.curX, self.curY = self.drag.x, self.drag.y
	end)
	ov:SetScript("OnUpdate", function(self)
		local d = self.drag
		if not d then return end
		local cx, cy = GetCursorPosition()
		local es = UIParent:GetEffectiveScale()
		local x = d.x + (cx / es - d.cx)
		local y = d.y + (cy / es - d.cy)
		local g = F.db.grid
		if g.enabled and not IsAltKeyDown() then
			-- snap the top left corner to the grid (hold Alt = move freely)
			local w, h = self:GetSize()
			local size = g.size
			local left = math.floor((x - w / 2) / size + 0.5) * size
			local top = math.floor((y + h / 2) / size + 0.5) * size
			x, y = left + w / 2, top - h / 2
		end
		self.curX, self.curY = x, y
		self:ClearAllPoints()
		self:SetPoint("CENTER", UIParent, "CENTER", x, y)
		self:UpdateCoords(x, y)
	end)
	ov:SetScript("OnDragStop", function(self)
		if not self.drag then return end
		F.db.pos[m.key] = { x = self.curX, y = self.curY }
		self.drag = nil
		if not InCombatLockdown() then Place(m.frame, m) end
	end)
	ov:Hide()
	m.overlay = ov
end

-- Grid while moving: thin lines every g.size, centre lines golden.
local gridFrame, gridLines = nil, {}

function F:UpdateGrid()
	local want = F.unlocked and F.db.grid.enabled
	if not want then
		if gridFrame then gridFrame:Hide() end
		return
	end
	if not gridFrame then
		gridFrame = CreateFrame("Frame", nil, UIParent)
		gridFrame:SetAllPoints(UIParent)
		gridFrame:SetFrameStrata("FULLSCREEN")
	end
	local size = math.max(8, F.db.grid.size)
	local W, H = UIParent:GetWidth(), UIParent:GetHeight()
	local used = 0
	local function line(vertical, k)
		used = used + 1
		local t = gridLines[used]
		if not t then
			t = gridFrame:CreateTexture(nil, "BACKGROUND")
			t:SetTexture(F.WHITE)
			gridLines[used] = t
		end
		t:ClearAllPoints()
		if vertical then
			t:SetSize(1, H)
			t:SetPoint("CENTER", UIParent, "CENTER", k * size, 0)
		else
			t:SetSize(W, 1)
			t:SetPoint("CENTER", UIParent, "CENTER", 0, k * size)
		end
		if k == 0 then t:SetVertexColor(1, 0.82, 0.35, 0.45) else t:SetVertexColor(1, 1, 1, 0.1) end
		t:Show()
	end
	for k = -math.floor(W / 2 / size), math.floor(W / 2 / size) do line(true, k) end
	for k = -math.floor(H / 2 / size), math.floor(H / 2 / size) do line(false, k) end
	for i = used + 1, #gridLines do gridLines[i]:Hide() end
	gridFrame:Show()
end

-- Small window while the frames are unlocked (like Mundi's layout editor): grid, test fight, reset and
-- the button that locks the frames again, so nobody has to type /fray lock.
local function EditDialog()
	if F.editDialog then return F.editDialog end
	local f = F.Kit.Window("EditMode", L.EDIT_TITLE, 350, 236)
	f:ClearAllPoints()
	f:SetPoint("TOP", UIParent, "TOP", 0, -120)
	-- in front of everything: the grid (FULLSCREEN) and the blue boxes (FULLSCREEN_DIALOG)
	f:SetFrameStrata("FULLSCREEN_DIALOG")
	f:SetFrameLevel(500)
	local area = f.Inset
	local text = area:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	text:SetPoint("TOPLEFT", 12, -10)
	text:SetPoint("TOPRIGHT", -12, -10)
	text:SetJustifyH("LEFT")
	text:SetText(L.EDIT_TEXT)

	local grid = CreateFrame("CheckButton", nil, area, "UICheckButtonTemplate")
	grid:SetSize(26, 26)
	grid:SetPoint("TOPLEFT", text, "BOTTOMLEFT", -4, -8)
	local gridLabel = grid.Text or grid:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	gridLabel:ClearAllPoints()
	gridLabel:SetPoint("LEFT", grid, "RIGHT", 2, 0)
	gridLabel:SetText(L.EDIT_GRID)
	grid:SetScript("OnClick", function(self)
		F.db.grid.enabled = self:GetChecked() and true or false
		F:UpdateGrid()
	end)
	f.grid = grid

	local test = F.Kit.Button(area, L.EDIT_TEST, 140)
	test:SetPoint("TOPLEFT", grid, "BOTTOMLEFT", 4, -6)
	test:SetScript("OnClick", function() F.StartTest(nil, true) end)
	local reset = F.Kit.Button(area, L.EDIT_RESET, 170)
	reset:SetPoint("LEFT", test, "RIGHT", 6, 0)
	reset:SetScript("OnClick", function()
		F:ResetPositions()
		F:SetLocked(false)
	end)

	local done = F.Kit.Button(f, L.EDIT_DONE, 140)
	done:SetPoint("BOTTOMRIGHT", -6, 4)
	done:SetScript("OnClick", function() F:SetLocked(true) end)
	local options = F.Kit.Button(f, L.EDIT_OPTIONS, 110)
	options:SetPoint("RIGHT", done, "LEFT", -4, 0)
	options:SetScript("OnClick", function()
		F:SetLocked(true)
		F.OpenOptions()
	end)
	if ButtonFrameTemplate_ShowButtonBar then ButtonFrameTemplate_ShowButtonBar(f) end
	-- closing the window (X or Esc) locks the frames too
	f:HookScript("OnHide", function()
		if F.unlocked and not F.locking then F:SetLocked(true) end
	end)
	F.editDialog = f
	return f
end

function F:SetLocked(locked)
	if not locked and InCombatLockdown() then
		F.Print(L.NOT_IN_COMBAT)
		return
	end
	F.unlocked = not locked
	for _, m in ipairs(F.movables) do
		if not m.overlay then CreateOverlay(m) end
		local ov = m.overlay
		if F.unlocked then
			local p = F.db.pos[m.key]
			local sc = F.GetScale(m.key)
				ov:SetSize(math.max(m.frame:GetWidth() * sc, 40), math.max(m.frame:GetHeight() * sc, 24))
			ov:ClearAllPoints()
			ov:SetPoint("CENTER", UIParent, "CENTER", p and p.x or m.defX, p and p.y or m.defY)
			ov:UpdateCoords(p and p.x or m.defX, p and p.y or m.defY)
			ov:Show()
		else
			ov.drag = nil
			ov:Hide()
		end
	end
	F:UpdateGrid()
	local dialog = EditDialog()
	if F.unlocked then
		dialog.grid:SetChecked(F.db.grid.enabled and true or false)
		dialog:Show()
	else
		F.locking = true
		dialog:Hide()
		F.locking = nil
		F.Print(L.LOCKED)
	end
end

function F:ResetPositions()
	if InCombatLockdown() then F.Print(L.NOT_IN_COMBAT) return end
	wipe(F.db.pos)
	for _, m in ipairs(F.movables) do Place(m.frame, m) end
	F.Print(L.POSITIONS_RESET)
end

F:On("PLAYER_REGEN_DISABLED", function()
	if F.unlocked then
		for _, m in ipairs(F.movables) do
			if m.overlay then m.overlay:Hide() end
		end
		F.unlocked = false
		F:UpdateGrid()
		if F.editDialog then
			F.locking = true
			F.editDialog:Hide()
			F.locking = nil
		end
		F.Print(L.COMBAT_LOCKED)
	end
end)

------------------------------------------------------------------------
-- Start
------------------------------------------------------------------------
local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function(_, event, arg1)
	if event == "ADDON_LOADED" and arg1 == ADDON then
		local fresh = FRAYDB == nil
		FRAYDB = FRAYDB or {}
		local root = FRAYDB
		-- 1.3.0: settings live in profiles. Everything saved so far becomes the shared profile.
		if type(root.profiles) ~= "table" then
			local old = {}
			for k, v in pairs(root) do old[k] = v; root[k] = nil end
			root.profiles = { [F.SHARED] = old }
		end
		root.chars = root.chars or {}
		local shared = root.profiles[F.SHARED] or {}
		root.profiles[F.SHARED] = shared
		-- Per character: the role and the profile it uses.
		local key = F.CharKey()
		local char = root.chars[key] or {}
		root.chars[key] = char
		if char.role == nil then
			-- The old account-wide tank switch goes to the first character that logs in, the others detect it.
			char.role = shared.tank and "TANK" or "AUTO"
			shared.tank = nil
		end
		-- 1.4.0: profiles have names; "own settings for this character" becomes a profile named after it.
		if char.own and type(root.profiles[key]) ~= "table" then root.profiles[key] = CopyTable(shared) end
		local name = F.Kit.ProfileFor(root, char, key, F.SHARED)
		local db = root.profiles[name]
		Merge(db, defaults)
		-- one-time: the new default sort order is pull order
		if not db.sortMigrated then db.sortMigrated = true; db.enemy.sort = "pull" end
		-- 1.2.0: Blizzard art only, the frame colour option is gone.
		db.frameStyle = nil
		F.root, F.char, F.db = root, char, db
		F.Kit.Setup({
			title = L.TITLE, icon = F.ICON, root = root, char = char, charKey = key, shared = F.SHARED,
			version = F.version, fresh = fresh, news = L.NEWS, welcome = F.WelcomePages,
			activate = F.ActivateProfile,
			-- left of the middle, so the test enemies and cast bars of the preview stay visible
			welcomePoint = { "RIGHT", UIParent, "CENTER", -180, 0 },
		})
	elseif event == "PLAYER_LOGIN" then
		for _, name in ipairs(F.order) do
			local m = F.modules[name]
			local ok, err = pcall(function()
				if m.Init then m:Init() end
				if m.SetEnabled then m:SetEnabled(F:IsEnabled(name)) end
			end)
			if not ok then geterrorhandler()(err) end
		end
		F.ready = true
		F.Kit.Start()
	end
end)


------------------------------------------------------------------------
-- Test mode: a short fight with placeholder enemies that shows everything Fray does. The enemy list,
-- the cast bars and the alerts follow the same timeline (F.DemoTime), which repeats every DEMO_LOOP
-- seconds: health drops, an enemy dies and the rows below move up, a new one joins, threat changes,
-- the target casts (finished and interrupted) and the focus channels.
------------------------------------------------------------------------
F.DEMO_LOOP = 30
local DEMO_ALERTS = {
	{ 0.3, function(a) a:Alert(L.ALERT_AGGRO, "%s", "red", "soundGain", L.DEMO_BOAR) end },
	{ 12, function(a) a:Alert(L.ALERT_LOST, "%s  >  %s", "orange", "soundLoss", L.DEMO_DOG, L.DEMO_HEALER) end },
	{ 20, function(a) a:Alert(L.ALERT_HIGH, "%s  (%d%%)", "orange", "soundThreat", L.DEMO_WOLF, 92) end },
}

-- seconds into the test fight, nil when no test is running
function F.DemoTime()
	if F.demoUntil and GetTime() < F.demoUntil then
		return (GetTime() - F.demoStart) % F.DEMO_LOOP
	end
end

local function WakeList()
	local enemy = F.modules.enemy
	if enemy then enemy.wake = true end
end

-- While the test fight runs, a small name above each part says what it is (enemy list, target cast
-- bar ...). Only parts that are showing get one.
local labels = {}
local labelDriver
local function UpdateLabels()
	local on = F.DemoTime() ~= nil and not F.unlocked
	for _, m in ipairs(F.movables) do
		local fs = labels[m.key]
		if on and not fs then
			fs = UIParent:CreateFontString(nil, "OVERLAY")
			fs:SetFont(F.FONT, 10, "OUTLINE")
			fs:SetTextColor(1, 0.82, 0)
			fs:SetText(m.label)
			labels[m.key] = fs
		end
		if fs then
			local show = on and m.frame:IsVisible() and m.frame:GetAlpha() > 0.05
			if show then
				fs:ClearAllPoints()
				-- the enemy list has its heading above it
				fs:SetPoint("BOTTOMLEFT", m.frame, "TOPLEFT", 2, m.key == "enemy" and 22 or 2)
			end
			fs:SetShown(show and true or false)
		end
	end
	if not on and labelDriver then labelDriver:Hide() end
end

local function ShowLabels()
	if not labelDriver then
		labelDriver = CreateFrame("Frame")
		local t = 0
		labelDriver:SetScript("OnUpdate", function(_, dt)
			t = t + dt
			if t < 0.1 then return end
			t = 0
			UpdateLabels()
		end)
	end
	labelDriver:Show()
end

-- secs: how long (default one round); quiet: no chat line and no alerts (preview of the welcome window)
function F.StartTest(secs, quiet)
	F.demoStart = GetTime()
	F.demoUntil = GetTime() + (secs or F.DEMO_LOOP)
	WakeList()
	ShowLabels()
	if F.demoTicker then F.demoTicker:Cancel() end
	F.demoTicker = nil
	local alerts = F.modules.alerts
	if not quiet and alerts and alerts.Alert and F:IsEnabled("alerts") then
		local last = -1
		F.demoTicker = C_Timer.NewTicker(0.1, function(ticker)
			local t = F.DemoTime()
			if not t then
				ticker:Cancel()
				F.demoTicker = nil
				return
			end
			if t < last then last = -1 end   -- next round
			for _, e in ipairs(DEMO_ALERTS) do
				if last < e[1] and t >= e[1] then e[2](alerts) end
			end
			last = t
		end)
	end
	if not quiet then F.Print(L.TEST_STARTED:format(F.DEMO_LOOP)) end
end

function F.StopTest()
	F.demoUntil = nil
	UpdateLabels()
	if F.demoTicker then F.demoTicker:Cancel() end
	F.demoTicker = nil
	WakeList()
end

function F.OpenOptions()
	local o = F.modules.options
	if o and o.Open then o:Open() end
end

------------------------------------------------------------------------
-- Slash commands (same layout as Mundi: no argument opens the options, "help" lists the rest)
------------------------------------------------------------------------
local COMMANDS = {
	{ "", L.CMD_OPTIONS },
	{ "unlock | lock", L.CMD_UNLOCK },
	{ "test", L.CMD_TEST },
	{ "plates", L.CMD_PLATES },
	{ "profiles", L.CMD_PROFILES },
	{ "setup", L.CMD_SETUP },
	{ "reset", L.CMD_RESET },
}

local function Help()
	F.Print(L.HELP_TITLE)
	for _, c in ipairs(COMMANDS) do
		print(("  |cffffd100/fray%s|r - %s"):format(c[1] ~= "" and " " .. c[1] or "", c[2]))
	end
end

SLASH_FRAY1 = "/fray"
SlashCmdList.FRAY = function(msg)
	if not F.db then return end
	local cmd = strtrim(msg or ""):match("^(%S*)")
	cmd = (cmd or ""):lower()
	if cmd == "" or cmd == "options" or cmd == "config" then
		F.OpenOptions()
	elseif cmd == "unlock" then
		F:SetLocked(false)
	elseif cmd == "lock" then
		F:SetLocked(true)
	elseif cmd == "test" then
		F.StartTest()
	elseif cmd == "plates" then
		if InCombatLockdown() then F.Print(L.NOT_IN_COMBAT) return end
		SetCVar("nameplateShowEnemies", 1)
		pcall(SetCVar, "nameplateMaxDistance", 60)   -- enemies stay listed until they are this far away
		F.Print(L.PLATES_ON)
	elseif cmd == "profiles" or cmd == "profile" then
		F.Kit.ShowManager()
	elseif cmd == "setup" or cmd == "welcome" then
		F.Kit.ShowWelcome()
	elseif cmd == "news" then
		F.Kit.ShowNews()
	elseif cmd == "reset" then
		StaticPopup_Show("FRAY_RESET_ALL")
	else
		Help()
	end
end

-- Addon compartment entry (## AddonCompartmentFunc in the TOC), like Mundi's
function Fray_OnAddonCompartmentClick(addonName, mouseButton)
	if mouseButton == "RightButton" then
		F:SetLocked(F.unlocked)
	else
		F.OpenOptions()
	end
end

function Fray_OnAddonCompartmentEnter(addonName, menuButton)
	GameTooltip:SetOwner(menuButton, "ANCHOR_LEFT")
	GameTooltip_SetTitle(GameTooltip, L.TITLE)
	GameTooltip:AddLine(L.TT_LEFT, 1, 1, 1)
	GameTooltip:AddLine(L.TT_RIGHT, 1, 1, 1)
	GameTooltip:Show()
end

function Fray_OnAddonCompartmentLeave()
	GameTooltip:Hide()
end
