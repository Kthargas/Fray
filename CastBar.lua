local ADDON, F = ...
local L = F.L
local M = {}
F:RegisterModule("cast", M)

local bars = {}

-- Fill per cast type: Blizzard's casting bar atlases (standard, channel, not interruptible); a tint
-- of the standard fill where the client lacks one.
local KINDS = {
	standard = { atlas = "castFill", color = { 1, 0.7, 0 } },
	channel = { atlas = "castChannel", color = { 0.5, 0.82, 0.55 } },
	locked = { atlas = "castLocked", color = { 0.62, 0.6, 0.66 } },
	interrupted = { atlas = "castInterrupted", color = { 0.9, 0.12, 0.1 } },
}

-- After a cast the bar stays a moment and fades out like Blizzard's: interrupted casts turn red first.
local HOLD_DONE, HOLD_INTERRUPTED, FADE = 0.1, 0.6, 0.3

-- Interrupt of your class (the first one you know). Pet spells count too (warlock).
local KICKS = {
	WARRIOR = { 6552 }, ROGUE = { 1766 }, MAGE = { 2139 }, SHAMAN = { 57994, 8042 },
	DEATHKNIGHT = { 47528 }, PALADIN = { 96231, 31935 }, DRUID = { 106839, 80965, 78675 },
	HUNTER = { 147362, 187707, 34490 }, MONK = { 116705 }, DEMONHUNTER = { 183752 },
	PRIEST = { 15487 }, WARLOCK = { 119910, 19647, 132409 }, EVOKER = { 351338 },
}
local kickSpell

local function Known(id)
	if IsPlayerSpell and IsPlayerSpell(id) then return true end
	if IsSpellKnown and (IsSpellKnown(id) or IsSpellKnown(id, true)) then return true end
	return false
end

local function FindKick()
	kickSpell = nil
	local _, class = UnitClass("player")
	for _, id in ipairs(KICKS[class] or {}) do
		if Known(id) then kickSpell = id return end
	end
end

local function SpellIcon(id)
	if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(id) end
	return GetSpellTexture and GetSpellTexture(id)
end

-- Cooldown of the interrupt on the swipe; the client's duration object also works with secret times.
local function SetKickCooldown(cd, id)
	if C_Spell and C_Spell.GetSpellCooldownDuration and cd.SetCooldownFromDurationObject then
		local ok, duration = pcall(C_Spell.GetSpellCooldownDuration, id)
		if ok and duration then
			pcall(cd.SetCooldownFromDurationObject, cd, duration)
			return
		end
	end
	local start, dur
	if C_Spell and C_Spell.GetSpellCooldown then
		local info = C_Spell.GetSpellCooldown(id)
		if info then start, dur = info.startTime, info.duration end
	elseif GetSpellCooldown then
		start, dur = GetSpellCooldown(id)
	end
	if F.AllReadable(start, dur) and start and dur and dur > 1.5 then
		cd:SetCooldown(start, dur)
	elseif F.AllReadable(start, dur) then
		cd:Clear()
	end
end

F.KnownSpell, F.SpellIcon, F.SetSpellCooldown = Known, SpellIcon, SetKickCooldown

-- Interrupt help next to a cast bar: a gold frame lights up while the cast can be interrupted (also
-- when the client hides that as a secret value), and the icon of your interrupt shows its cooldown.
local function CreateKick(f, x0, h)
	local glow = f:CreateTexture(nil, "BACKGROUND", nil, -1)
	glow:SetPoint("TOPLEFT", f, "TOPLEFT", x0 - 3, 3)
	glow:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 3, -3)
	glow:SetColorTexture(1, 0.82, 0.1, 0.55)
	glow:Hide()
	f.kickGlow = glow
	local size = h + 4
	local k = CreateFrame("Frame", nil, f)
	k:SetSize(size, size)
	k:SetPoint("LEFT", f, "RIGHT", 4, 0)
	k.icon = k:CreateTexture(nil, "ARTWORK")
	k.icon:SetAllPoints()
	k.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	k.cd = CreateFrame("Cooldown", nil, k, "CooldownFrameTemplate")
	k.cd:SetAllPoints()
	if k.cd.SetHideCountdownNumbers then k.cd:SetHideCountdownNumbers(size < 22) end
	k:Hide()
	f.kick = k
end

-- notInt: the cast's "cannot be interrupted" flag, maybe secret; nil = no cast.
local function UpdateKick(f, notInt, demo)
	local co = F.db.cast
	local glow, k = f.kickGlow, f.kick
	if not glow then return end
	local casting = notInt ~= nil or demo
	if co.kickGlow ~= false and casting then
		if demo then
			glow:SetAlpha(demo == "locked" and 0 or 1)
		elseif F.Readable(notInt) then
			glow:SetAlpha(notInt and 0 or 1)
		elseif not pcall(glow.SetAlphaFromBoolean, glow, notInt, 0, 1) then
			glow:SetAlpha(0)
		end
		glow:Show()
	else
		glow:Hide()
	end
	local spell = kickSpell or (demo and 1766)
	if co.kick ~= false and casting and spell then
		k.icon:SetTexture(SpellIcon(spell) or "Interface\\Icons\\Ability_Kick")
		if not demo then SetKickCooldown(k.cd, spell) end
		k:Show()
	else
		k:Hide()
	end
end

-- Cast bar built from Blizzard's casting bar: background, fill, spark and frame; spell icon on the left.
local function CreateCastBar(key, unit, w, h, label, defX, defY)
	local f = CreateFrame("Frame", "FrayCast" .. key, UIParent)
	local iconSize = h + 4
	local x0 = iconSize + 4      -- the bar starts right of the icon
	f:SetSize(x0 + w, h + 4)
	f.unit = unit
	f.key = key

	f.icon = f:CreateTexture(nil, "ARTWORK")
	f.icon:SetSize(iconSize, iconSize)
	f.icon:SetPoint("LEFT", 0, 0)
	f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

	f.back = f:CreateTexture(nil, "BACKGROUND")
	local backName = F.AtlasName("castBack")
	if backName then f.back:SetAtlas(backName, false) else f.back:SetColorTexture(0.05, 0.04, 0.03, 0.9) end
	f.back:SetPoint("TOPLEFT", f, "TOPLEFT", x0 + 3, -3)
	f.back:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -3, 3)

	f.bar = CreateFrame("StatusBar", nil, f)
	f.bar:SetPoint("TOPLEFT", f, "TOPLEFT", x0 + 3, -3)
	f.bar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -3, 3)
	f.bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
	f.bar:SetMinMaxValues(0, 1)

	-- Spark at the leading edge of the fill (also works when the progress is a secret value)
	f.spark = f.bar:CreateTexture(nil, "OVERLAY")
	local sparkAtlas = F.AtlasName("castSpark")
	if sparkAtlas then
		f.spark:SetAtlas(sparkAtlas, false)
	else
		f.spark:SetColorTexture(1, 0.92, 0.6, 0.85)
	end
	f.spark:SetBlendMode("ADD")
	f.spark:SetSize(h * 1.1, h * 2.2)
	f.spark:SetPoint("CENTER", f.bar:GetStatusBarTexture(), "RIGHT", 0, 0)

	-- Blizzard's cast bar frame in its own frame above the bar (the bar is a child frame and would cover it)
	local border = CreateFrame("Frame", nil, f)
	border:SetAllPoints(f)
	border:SetFrameLevel(f.bar:GetFrameLevel() + 2)
	local art = F.AtlasThreeSlice(border, "castFrame", "OVERLAY", 1, 14)
	if art then
		F.PlaceThreeSlice(art, border, x0, 0, w, h + 4)
	else
		F.CreateBorder(f.bar, 1, "OVERLAY"):SetColor(0, 0, 0, 1)
	end

	f.over = CreateFrame("Frame", nil, f)
	f.over:SetAllPoints(f.bar)
	f.over:SetFrameLevel(border:GetFrameLevel() + 1)
	local fontSize = math.max(9, math.floor(h * 0.55))
	f.spell = F.CreateText(f.over, fontSize, "LEFT")
	f.spell:SetPoint("LEFT", 6, 0)
	f.spell:SetPoint("RIGHT", -40, 0)
	f.time = F.CreateText(f.over, fontSize, "RIGHT")
	f.time:SetPoint("RIGHT", -6, 0)

	CreateKick(f, x0, h)

	f:Hide()
	F:MakeMovable(f, "cast" .. key, label, defX, defY)
	bars[#bars + 1] = f
	return f
end

local function SetKind(f, kind)
	if f.kind == kind then return end
	f.kind = kind
	local k = KINDS[kind]
	local exact = F.AtlasName(k.atlas)
	local name = exact or F.AtlasName("castFill")
	if name then f.bar:GetStatusBarTexture():SetAtlas(name, false) end
	if exact then
		f.bar:SetStatusBarColor(1, 1, 1)
	else
		f.bar:SetStatusBarColor(k.color[1], k.color[2], k.color[3])
	end
end

-- Progress: the client's duration object (works with secret times), otherwise calculated from readable times.
local function SetProgress(f, unit, channel, startMS, endMS)
	if UnitCastingDuration and f.bar.SetTimerDuration and Enum and Enum.StatusBarTimerDirection then
		local duration
		if channel then duration = UnitChannelDuration(unit) else duration = UnitCastingDuration(unit) end
		if F.Readable(duration) and not duration then return false end
		f.bar:SetTimerDuration(duration, Enum.StatusBarInterpolation.Immediate,
			channel and Enum.StatusBarTimerDirection.RemainingTime or Enum.StatusBarTimerDirection.ElapsedTime)
		if duration.GetRemainingDuration then
			f.time:SetFormattedText("%.1f", duration:GetRemainingDuration())
		else
			f.time:SetText("")
		end
		return true
	end
	if F.AllReadable(startMS, endMS) and startMS and endMS and endMS > startMS then
		local now = GetTime() * 1000
		f.bar:SetMinMaxValues(0, endMS - startMS)
		f.bar:SetValue(channel and (endMS - now) or (now - startMS))
		f.time:SetText(string.format("%.1f", math.max(0, (endMS - now) / 1000)))
		return true
	end
	return false
end

-- Is the unit you, a party/raid member or one of their pets?
local function IsGroupUnit(unit)
	if F.Bool(UnitIsUnit(unit, "player")) then return true end
	if UnitPlayerOrPetInParty and F.Bool(UnitPlayerOrPetInParty(unit)) then return true end
	if UnitPlayerOrPetInRaid and F.Bool(UnitPlayerOrPetInRaid(unit)) then return true end
	if UnitInParty and F.Bool(UnitInParty(unit)) then return true end
	if UnitInRaid and F.Readable(UnitInRaid(unit)) and UnitInRaid(unit) then return true end
	return false
end

-- Test mode: the target casts Shadow Bolt, finished and interrupted in turn; the focus channels.
local DEMO_CASTS = {
	Target = { period = 8, icon = "Interface\\Icons\\Spell_Shadow_ShadowBolt", casts = {
		{ start = 0, len = 3 },                       -- finished
		{ start = 4, len = 3, interruptAt = 2 },      -- interrupted after 2 seconds
	} },
	Focus = { period = 7, icon = "Interface\\Icons\\Spell_Shadow_SiphonMana", channel = true, casts = {
		{ start = 0.5, len = 5 },
	} },
}

local function DemoCast(f, t)
	local co = F.db.cast
	local demo = DEMO_CASTS[f.key]
	if not demo then f:Hide() return end
	local p = t % demo.period
	f.icon:SetTexture(demo.icon)
	f.icon:SetShown(co.showIcon ~= false)
	f.time:SetShown(co.showTime ~= false)
	if f.bar.ClearTimerDuration then pcall(f.bar.ClearTimerDuration, f.bar) end
	for _, c in ipairs(demo.casts) do
		local e = p - c.start
		local stop = c.interruptAt or c.len
		if e >= 0 and e < stop then
			-- casting
			f:SetAlpha(1)
			SetKind(f, demo.channel and "channel" or "standard")
			f.bar:SetMinMaxValues(0, c.len)
			f.bar:SetValue(demo.channel and (c.len - e) or e)
			f.spell:SetText(demo.channel and L.DEMO_CHANNEL or L.DEMO_CAST)
			f.time:SetText(string.format("%.1f", c.len - e))
			UpdateKick(f, nil, "on")
			f:Show()
			return
		end
		local after = e - stop
		if e >= 0 and c.interruptAt and after < HOLD_INTERRUPTED + FADE then
			SetKind(f, "interrupted")
			f.bar:SetMinMaxValues(0, 1)
			f.bar:SetValue(1)
			f.spell:SetText(INTERRUPTED or L.INTERRUPTED)
			f.time:SetText("")
			f:SetAlpha(after < HOLD_INTERRUPTED and 1 or 1 - (after - HOLD_INTERRUPTED) / FADE)
			-- your interrupt went off: its icon starts the cooldown
			UpdateKick(f, nil, "locked")
			if f.kick then f.kick.cd:SetCooldown(GetTime() - after, 15) end
			f:Show()
			return
		elseif e >= 0 and not c.interruptAt and after < HOLD_DONE + FADE then
			f:SetAlpha(after < HOLD_DONE and 1 or 1 - (after - HOLD_DONE) / FADE)
			UpdateKick(f, nil)
			f:Show()
			return
		end
	end
	UpdateKick(f, nil)
	f:Hide()
	f:SetAlpha(1)
end

local function Poll(f)
	local unit = f.unit
	local co = F.db.cast
	if (f.key == "Target" and co.target == false) or (f.key == "Focus" and co.focus == false) then
		if not F.unlocked then f:Hide() return end
	end
	if F.unlocked then
		f:SetAlpha(1)
		f.ended = nil
		SetKind(f, "standard")
		f.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
		f.bar:SetMinMaxValues(0, 1)
		f.bar:SetValue(0.5)
		f.spell:SetText(L.SPELL_PLACEHOLDER)
		f.time:SetText("1.5")
		UpdateKick(f, nil)
		f:Show()
		return
	end
	local demoTime = F.DemoTime()
	if demoTime then
		f.demo = true
		return DemoCast(f, demoTime)
	elseif f.demo then
		f.demo = nil
		f.ended, f.interrupted = nil, nil
		f:Hide()
		f:SetAlpha(1)
	end
	if not F.Bool(UnitExists(unit)) or (co.onlyHostile and not F.Bool(UnitCanAttack("player", unit)))
		or (co.hideGroup ~= false and IsGroupUnit(unit)) then
		f:Hide()
		return
	end

	local channel = false
	local n = select("#", UnitCastingInfo(unit))
	local name, tex, startMS, endMS, notInt, _
	if n > 0 then
		name, _, tex, startMS, endMS, _, _, notInt = UnitCastingInfo(unit)
	else
		n = select("#", UnitChannelInfo(unit))
		if n > 0 then
			name, _, tex, startMS, endMS, _, notInt = UnitChannelInfo(unit)
			channel = true
		end
	end
	if n == 0 then
		UpdateKick(f, nil)
		if not f:IsShown() then return end
		if not f.ended then
			f.ended = GetTime()
			if f.interrupted and f.ended - f.interrupted < 0.5 then
				if f.bar.ClearTimerDuration then pcall(f.bar.ClearTimerDuration, f.bar) end
				SetKind(f, "interrupted")
				f.bar:SetMinMaxValues(0, 1)
				f.bar:SetValue(1)
				f.spell:SetText(INTERRUPTED or L.INTERRUPTED)
				f.time:SetText("")
				f.hold = HOLD_INTERRUPTED
			else
				f.hold = HOLD_DONE
			end
		end
		local t = GetTime() - f.ended - f.hold
		if t >= FADE then
			f:Hide()
			f:SetAlpha(1)
			f.ended, f.interrupted = nil, nil
		elseif t > 0 then
			f:SetAlpha(1 - t / FADE)
		end
		return
	end

	f.ended = nil
	f:SetAlpha(1)
	local locked = F.Readable(notInt) and notInt == true
	SetKind(f, locked and "locked" or (channel and "channel" or "standard"))
	if not SetProgress(f, unit, channel, startMS, endMS) then
		f:Hide()
		return
	end
	f.icon:SetTexture(tex)
	f.icon:SetShown(co.showIcon ~= false)
	f.time:SetShown(co.showTime ~= false)
	if name ~= nil then f.spell:SetFormattedText("%s", name) else f.spell:SetText("") end
	local flag = notInt
	if F.Readable(flag) and flag == nil then flag = false end
	UpdateKick(f, flag)
	f:Show()
end

function M:Init()
	FindKick()
	F:On("SPELLS_CHANGED", FindKick)
	F:On("UNIT_PET", FindKick)
	CreateCastBar("Target", "target", 300, 20, L.FRAME_TARGET, 0, 120)
	CreateCastBar("Focus", "focus", 220, 15, L.FRAME_FOCUS, 0, 85)

	local d = CreateFrame("Frame")
	d.t = 0
	d:SetScript("OnUpdate", function(self, dt)
		self.t = self.t + dt
		if self.t < 0.03 then return end
		self.t = 0
		for i = 1, #bars do Poll(bars[i]) end
	end)
	M.driver = d
	-- Remember interrupts; the bar shows them when the cast disappears.
	F:On("UNIT_SPELLCAST_INTERRUPTED", function(_, unit)
		for i = 1, #bars do
			if bars[i].unit == unit then bars[i].interrupted = GetTime() end
		end
	end)
end

function M:SetEnabled(on)
	M.driver:SetShown(on)
	if not on then
		for i = 1, #bars do bars[i]:Hide() end
	end
end
