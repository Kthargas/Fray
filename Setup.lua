local ADDON, F = ...
local L = F.L

-- Presets (Actions page and welcome window) and the pages of the welcome window.

local ICONS = {
	AUTO = "Interface\\Icons\\INV_Misc_QuestionMark",
	TANK = "Interface\\Icons\\INV_Shield_06",
	DPS = "Interface\\Icons\\INV_Sword_04",
	HEAL = "Interface\\Icons\\Spell_Holy_FlashHeal",
	STANDARD = "Interface\\Icons\\INV_Misc_Note_01",
	COMPACT = "Interface\\Icons\\INV_Misc_Bag_10",
	LARGE = "Interface\\Icons\\INV_Misc_Spyglass_03",
}

-- Each preset only touches what it is about; everything else stays as it is.
F.PRESETS = {
	{ key = "standard", label = L.PRESET_STANDARD, desc = L.PRESET_STANDARD_TT, icon = ICONS.STANDARD, layout = true,
		apply = function(db)
			db.scales.enemy = 1
			local e = db.enemy
			e.perCol, e.maxRows, e.showPower, e.showDebuffs, e.showElite, e.showHeader = 6, 12, true, true, true, true
		end },
	{ key = "compact", label = L.PRESET_COMPACT, desc = L.PRESET_COMPACT_TT, icon = ICONS.COMPACT, layout = true,
		apply = function(db)
			db.scales.enemy = 0.8
			local e = db.enemy
			e.perCol, e.maxRows, e.showPower, e.showDebuffs, e.showHeader = 9, 9, false, false, true
		end },
	{ key = "large", label = L.PRESET_LARGE, desc = L.PRESET_LARGE_TT, icon = ICONS.LARGE, layout = true,
		apply = function(db)
			db.scales.enemy = 1.25
			local e = db.enemy
			e.perCol, e.maxRows, e.showPower, e.showDebuffs, e.showElite, e.showHeader = 6, 12, true, true, true, true
		end },
	{ key = "tank", label = L.PRESET_TANK, desc = L.PRESET_TANK_TT, icon = ICONS.TANK,
		apply = function(db)
			F.char.role = "TANK"
			db.enemy.sort = "threat"
			local a = db.alerts
			a.loss, a.tankWarn, a.gain, a.threatHigh = true, true, false, false
		end },
	{ key = "healer", label = L.PRESET_HEALER, desc = L.PRESET_HEALER_TT, icon = ICONS.HEAL,
		apply = function(db)
			F.char.role = "DPS"
			db.enemy.sort = "pull"
			db.enemy.maxRows = math.min(db.enemy.maxRows or 12, 6)
			db.enemy.showDebuffs = false
			local a = db.alerts
			a.gain, a.threatHigh, a.loss = true, true, false
		end },
	{ key = "damage", label = L.PRESET_DAMAGE, desc = L.PRESET_DAMAGE_TT, icon = ICONS.DPS,
		apply = function(db)
			F.char.role = "DPS"
			db.enemy.sort = "pull"
			db.enemy.showDebuffs = true
			local a = db.alerts
			a.gain, a.threatHigh, a.loss = true, true, false
		end },
}

local function Find(key)
	for _, p in ipairs(F.PRESETS) do
		if p.key == key then return p end
	end
end

function F.ApplyPreset(key)
	local p = Find(key)
	if not p then return end
	if InCombatLockdown() then F.Print(L.NOT_IN_COMBAT) return end
	p.apply(F.db)
	if p.layout then F.db.preset = key end
	local enemy = F.modules.enemy
	if enemy and enemy.ApplyLayout then enemy:ApplyLayout() end
	F.ApplyScale()
	if F.modules.options and F.modules.options.Refresh then F.modules.options:Refresh() end
	F.Print(L.PRESET_APPLIED:format(p.label))
end

-- Welcome window (Kit): role, look, nameplates and position.
function F.WelcomePages()
	local function Role(key, label, icon, desc)
		return { label = label, desc = desc, icon = icon,
			get = function() return (F.char.role or "AUTO") == key end,
			click = function() F.char.role = key end }
	end
	local looks = {}
	for _, p in ipairs(F.PRESETS) do
		if p.layout then
			looks[#looks + 1] = { label = p.label, desc = p.desc, icon = p.icon,
				get = function() return (F.db.preset or "standard") == p.key end,
				click = function() F.ApplyPreset(p.key) end }
		end
	end
	return {
		{ title = L.WELCOME_ROLE, text = L.WELCOME_ROLE_TEXT, items = {
			Role("AUTO", L.ROLE_AUTO, ICONS.AUTO, L.WELCOME_AUTO_TT),
			Role("TANK", L.ROLE_TANK, ICONS.TANK, L.WELCOME_TANK_TT),
			Role("DPS", L.ROLE_DPS, ICONS.DPS, L.WELCOME_DPS_TT),
		} },
		-- while this page is open the test fight runs, so every choice shows up on the enemy list at once
		{ title = L.WELCOME_LAYOUT, text = L.WELCOME_LAYOUT_TEXT, items = looks,
			preview = function(on)
				if on then F.StartTest(3600, true) else F.StopTest() end
			end },
		{ title = L.WELCOME_FINISH, text = L.WELCOME_FINISH_TEXT, items = {
			{ label = L.WELCOME_PLATES, desc = L.WELCOME_PLATES_TT, icon = "Interface\\Icons\\Ability_Hunter_SniperShot",
				get = function() return GetCVar("nameplateShowEnemies") == "1" end,
				click = function()
					if InCombatLockdown() then F.Print(L.NOT_IN_COMBAT) return end
					SetCVar("nameplateShowEnemies", GetCVar("nameplateShowEnemies") == "1" and 0 or 1)
				end },
			{ label = L.WELCOME_MINIMAP, desc = L.WELCOME_MINIMAP_TT, icon = F.ICON,
				get = function() return not F.db.minimap.hide end,
				click = function()
					F.db.minimap.hide = not F.db.minimap.hide
					F.modules.minimap:Refresh()
				end },
			{ label = L.WELCOME_TEST, desc = L.WELCOME_TEST_TT, icon = "Interface\\Icons\\INV_Misc_PocketWatch_01",
				click = function() F.StartTest() end },
			{ label = L.WELCOME_MOVE, desc = L.WELCOME_MOVE_TT, icon = "Interface\\Icons\\Ability_Rogue_Sprint",
				click = function()
					if F.Kit.welcome then F.Kit.welcome:Hide() end
					F:SetLocked(false)
				end },
		} },
	}
end
