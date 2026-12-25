-- The window: sidebar on the left, one page at a time on the right.
local _, ns = ...

local UI, C = ns.UI, ns.UI.Color

local WIDTH, HEIGHT, SIDE = 1000, 640, 160
UI.PAGE_WIDTH = WIDTH - SIDE - 32 -- 808
UI.PAGE_HEIGHT = HEIGHT - 68 -- 572

ns.pages = {} -- [id] = { id, label, title, create(frame), refresh(frame) }
local order = {}

-- page.available is an optional function: the page is left out of the sidebar while it returns false.
local function isAvailable(page)
	return page.available == nil or page.available()
end

function ns.AddPage(page)
	ns.pages[page.id] = page
	order[#order + 1] = page
end

local window, current

local function refreshPage()
	if not window or not window:IsShown() then
		return
	end
	if not isAvailable(current) then
		current = order[1]
	end
	local dkp = ns.UsesDKP()
	window.balance:SetShown(dkp)
	window.role:SetPoint("BOTTOMLEFT", 18, dkp and 42 or 18)
	window.me:SetPoint("BOTTOMLEFT", 18, dkp and 58 or 34)
	window.guild:SetText(ns.guildName or "No guild")
	local me = ns.Roster.Me()
	if ns.guild and me then
		window.me:SetText(ns.FirstName(me.name))
		window.me:SetTextColor(ns.ClassColor(me.class))
		window.balance:SetText(("%d DKP"):format(ns.DKP.Balance(me.key)))
		window.role:SetText(ns.IsGuildMaster() and "Guild master" or ns.IsOfficer() and "Officer" or "Member")
	else
		window.me:SetText("")
		window.balance:SetText("")
		window.role:SetText("")
	end
	window.none:SetShown(ns.guild == nil)
	local position = 0
	for _, page in ipairs(order) do
		local available = isAvailable(page)
		page.button:SetShown(available)
		if available then
			page.button:SetPoint("TOPLEFT", 0, -64 - position * 36)
			position = position + 1
		end
		page.button:SetSelected(page == current)
		if page.frame then
			page.frame:SetShown(page == current and ns.guild ~= nil)
		end
	end
	window.title:SetText(current.title or current.label)
	if ns.guild then
		if not current.frame then
			local frame = CreateFrame("Frame", nil, window)
			frame:SetPoint("TOPLEFT", SIDE + 16, -52)
			frame:SetSize(UI.PAGE_WIDTH, UI.PAGE_HEIGHT)
			current.frame = frame
			current.create(frame)
		end
		current.refresh(current.frame)
	end
end
ns.RefreshPage = refreshPage

local function sideButton(page)
	local button = CreateFrame("Button", nil, window)
	button:SetSize(SIDE, 34)
	button.fill = UI.Fill(button, { 1, 1, 1, 0.05 })
	button.bar = button:CreateTexture(nil, "ARTWORK")
	button.bar:SetColorTexture(unpack(C.gold))
	button.bar:SetPoint("TOPLEFT")
	button.bar:SetPoint("BOTTOMLEFT")
	button.bar:SetWidth(3)
	button.label = UI.Text(button, "body", C.dim, SIDE - 30)
	button.label:SetPoint("LEFT", 18, 0)
	button.label:SetText(page.label)
	local highlight = button:CreateTexture(nil, "HIGHLIGHT")
	highlight:SetAllPoints()
	highlight:SetColorTexture(1, 1, 1, 0.04)
	function button:SetSelected(selected)
		self.fill:SetShown(selected)
		self.bar:SetShown(selected)
		self.label:SetTextColor(unpack(selected and C.text or C.dim))
	end
	button:SetScript("OnClick", function()
		ns.OpenPage(page.id)
	end)
	return button
end

-- ---------------------------------------------------------------- resizing

-- Dragging the corner enlarges or shrinks the whole window, so every page keeps its layout.
local SMALLEST, LARGEST = 0.6, 2

local function applyScale(scale, left, top)
	local fits = math.min(UIParent:GetWidth() / WIDTH, UIParent:GetHeight() / HEIGHT)
	scale = math.max(SMALLEST, math.min(scale, LARGEST, math.max(SMALLEST, fits)))
	window:SetScale(scale)
	if left then
		-- Offsets are measured in the window's own scale; divide so the top left corner stays put.
		window:ClearAllPoints()
		window:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left / scale, top / scale)
	end
	return scale
end

local function savePosition()
	local point, _, relativePoint, x, y = window:GetPoint(1)
	ns.options.position = { point, relativePoint, x, y }
end

local function createGrip()
	local grip = CreateFrame("Button", nil, window)
	grip:SetSize(16, 16)
	grip:SetPoint("BOTTOMRIGHT", -1, 1)
	grip:SetFrameLevel(window:GetFrameLevel() + 20)
	grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")

	local left, top, extraX, extraY
	local function cursor()
		local x, y = GetCursorPosition()
		local scale = UIParent:GetEffectiveScale()
		return x / scale, y / scale
	end
	local function resize()
		local x, y = cursor()
		local width, height = x - left + extraX, top - y + extraY
		ns.options.scale = applyScale(math.max(width / WIDTH, height / HEIGHT), left, top)
	end
	local function stop(self)
		if left then
			left = nil
			self:SetScript("OnUpdate", nil)
			savePosition()
		end
	end
	grip:SetScript("OnMouseDown", function(self, mouse)
		if mouse ~= "LeftButton" then
			return
		end
		local scale = window:GetScale()
		left, top = window:GetLeft() * scale, window:GetTop() * scale
		local x, y = cursor()
		-- Distance from the cursor to the exact corner, so the window doesn't jump on the first pixel.
		extraX, extraY = left + WIDTH * scale - x, y - (top - HEIGHT * scale)
		self:SetScript("OnUpdate", resize)
	end)
	grip:SetScript("OnMouseUp", function(self, mouse)
		if mouse == "RightButton" and not left then
			local scale = window:GetScale()
			ns.options.scale = applyScale(1, window:GetLeft() * scale, window:GetTop() * scale)
			savePosition()
		else
			stop(self)
		end
	end)
	grip:SetScript("OnHide", stop)
	UI.Tooltip(grip, "Resize", "Drag to resize, right-click for the normal size.")
	return grip
end

local function createWindow()
	window = CreateFrame("Frame", "GuildStewardWindow", UIParent)
	ns.window = window
	window:SetSize(WIDTH, HEIGHT)
	local saved = ns.options.position
	if type(saved) == "table" then
		window:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
	else
		window:SetPoint("CENTER")
	end
	window:SetFrameStrata("HIGH")
	window:SetToplevel(true)
	window:SetClampedToScreen(true)
	window:SetMovable(true)
	window:EnableMouse(true)
	window:RegisterForDrag("LeftButton")
	window:SetScript("OnDragStart", window.StartMoving)
	window:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		savePosition()
	end)
	applyScale(tonumber(ns.options.scale) or 1)
	window.grip = createGrip()
	UI.Fill(window, C.window)

	local side = CreateFrame("Frame", nil, window)
	side:SetPoint("TOPLEFT")
	side:SetPoint("BOTTOMLEFT")
	side:SetWidth(SIDE)
	UI.Fill(side, C.side)
	UI.Border(side)
	UI.Border(window)

	window.guild = UI.Text(side, "head", C.gold, SIDE - 30)
	window.guild:SetPoint("TOPLEFT", 18, -22)
	window.balance = UI.Text(side, "title", C.text, SIDE - 30)
	window.balance:SetPoint("BOTTOMLEFT", 18, 18)
	window.role = UI.Text(side, "small", C.dim, SIDE - 30)
	window.role:SetPoint("BOTTOMLEFT", 18, 42)
	window.me = UI.Text(side, "body", C.text, SIDE - 30)
	window.me:SetPoint("BOTTOMLEFT", 18, 58)

	window.title = UI.Text(window, "title", C.text, 400)
	window.title:SetPoint("TOPLEFT", SIDE + 16, -20)
	local close = CreateFrame("Button", nil, window, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -6, -6)

	window.none = UI.Paragraph(window, 400, C.dim, "body")
	window.none:SetPoint("CENTER", SIDE / 2, 0)
	window.none:SetJustifyH("CENTER")
	window.none:SetText("This character isn't in a guild. Join one and its calendar and raids will show up here.")

	for _, page in ipairs(order) do
		page.button = sideButton(page)
	end
	current = order[1]
	tinsert(UISpecialFrames, "GuildStewardWindow")
	window:Hide()
	window:SetScript("OnShow", function()
		if IsInGuild() then
			C_GuildInfo.GuildRoster()
		end
		refreshPage()
	end)
end

function ns.ToggleWindow()
	if not window then
		createWindow()
	end
	window:SetShown(not window:IsShown())
end

function ns.OpenPage(id)
	local page = ns.pages[id]
	if not page or not isAvailable(page) then
		return false
	end
	if not window then
		createWindow()
	end
	current = page
	if window:IsShown() then
		refreshPage()
	else
		window:Show()
	end
	return true
end

ns.On("CHANGED", refreshPage)
ns.On("REDRAW", refreshPage)
