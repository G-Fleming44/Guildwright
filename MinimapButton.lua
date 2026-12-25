-- Round button on the edge of the minimap: click to open the window, drag to move it around the map.
local _, ns = ...

local button

local function place()
	local angle = math.rad(ns.options.minimapAngle or 200)
	local radius = Minimap:GetWidth() / 2 + 6
	button:ClearAllPoints()
	button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function followCursor()
	local x, y = GetCursorPosition()
	local scale = Minimap:GetEffectiveScale()
	local centerX, centerY = Minimap:GetCenter()
	ns.options.minimapAngle = math.deg(math.atan2(y / scale - centerY, x / scale - centerX)) % 360
	place()
end

local function create()
	button = CreateFrame("Button", "GuildwrightMinimapButton", Minimap)
	button:SetSize(31, 31)
	button:SetFrameStrata("MEDIUM")
	button:SetFrameLevel(8)
	button:RegisterForClicks("LeftButtonUp")
	button:RegisterForDrag("LeftButton")

	local background = button:CreateTexture(nil, "BACKGROUND")
	background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	background:SetSize(24, 24)
	background:SetPoint("CENTER")
	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetTexture("Interface\\Icons\\INV_Shirt_GuildTabard_01")
	icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	icon:SetSize(18, 18)
	icon:SetPoint("CENTER")
	local border = button:CreateTexture(nil, "OVERLAY")
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	border:SetSize(50, 50)
	border:SetPoint("TOPLEFT")
	button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

	button:SetScript("OnClick", function()
		ns.ToggleWindow()
	end)
	button:SetScript("OnDragStart", function(self)
		GameTooltip:Hide()
		self:SetScript("OnUpdate", followCursor)
	end)
	button:SetScript("OnDragStop", function(self)
		self:SetScript("OnUpdate", nil)
	end)
	button:SetScript("OnHide", function(self)
		self:SetScript("OnUpdate", nil)
	end)
	button:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_LEFT")
		GameTooltip:SetText("Guildwright", 1, 1, 1)
		GameTooltip:AddLine("Click to open, drag to move", 0.8, 0.8, 0.8)
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", GameTooltip_Hide)
	-- Edit Mode can change the size of the map.
	Minimap:HookScript("OnSizeChanged", place)
	place()
end

function ns.ToggleMinimapButton()
	ns.options.hideMinimap = not ns.options.hideMinimap
	button:SetShown(not ns.options.hideMinimap)
	ns.Print(ns.options.hideMinimap and "Minimap button hidden. Type /guildwright minimap to bring it back." or "Minimap button shown.")
end

ns.RegisterEvent("PLAYER_LOGIN", function()
	create()
	button:SetShown(not ns.options.hideMinimap)
end)
