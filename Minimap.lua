local ADDON, F = ...
local L = F.L
local M = {}
F:RegisterModule("minimap", M)

-- Minimap button in the classic Blizzard look (Kit, the same as Sundry's and Mundi's addon button):
-- left click = options, right click = unlock/lock frames, drag = move along the edge of the map.
-- Mundi (and other button collectors) can take it into their window.
M.ICON = F.ICON   -- Fray logo

function M:Init()
	self.button = F.Kit.MinimapButton({
		name = "FrayMinimapButton",
		icon = M.ICON,
		title = L.TITLE,
		defaultAngle = 215,
		db = function() return F.db.minimap end,
		lines = { L.TT_LEFT, L.TT_RIGHT, L.TT_DRAG },
		onClick = function(button)
			if button == "RightButton" then
				F:SetLocked(F.unlocked)
			else
				F.OpenOptions()
			end
		end,
	})
end

function M:Refresh()
	if self.button then self.button:Refresh() end
end

-- called by the loader with the module's enabled state; the button is controlled by its own option instead
function M:SetEnabled()
	self:Refresh()
end
