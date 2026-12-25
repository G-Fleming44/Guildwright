-- Small widget toolkit so every page looks and behaves the same.
local _, ns = ...

local UI = {}
ns.UI = UI

UI.Color = {
	window = { 0.067, 0.075, 0.094, 0.98 },
	side = { 0.047, 0.053, 0.067, 1 },
	panel = { 0.102, 0.114, 0.141, 1 },
	raised = { 0.145, 0.161, 0.196, 1 },
	hover = { 0.200, 0.220, 0.267, 1 },
	line = { 0.212, 0.235, 0.286, 1 },
	text = { 0.90, 0.90, 0.87 },
	dim = { 0.60, 0.62, 0.67 },
	gold = { 0.85, 0.71, 0.36 },
	good = { 0.47, 0.76, 0.45 },
	warn = { 0.92, 0.67, 0.30 },
	bad = { 0.88, 0.40, 0.35 },
}
local C = UI.Color

local FONTS = {
	title = "GameFontNormalLarge",
	head = "GameFontNormal",
	body = "GameFontHighlight",
	small = "GameFontHighlightSmall",
}

UI.ROLE_ATLAS = {
	T = "groupfinder-icon-role-micro-tank",
	H = "groupfinder-icon-role-micro-heal",
	D = "groupfinder-icon-role-micro-dps",
}
UI.STATUS_COLOR = { ["in"] = C.good, maybe = C.warn, bench = C.dim, out = C.bad }

-- ---------------------------------------------------------------- basics

function UI.Fill(frame, color, layer)
	local texture = frame:CreateTexture(nil, layer or "BACKGROUND")
	texture:SetAllPoints()
	texture:SetColorTexture(unpack(color))
	return texture
end

function UI.Border(frame, color)
	local edges = {}
	for index = 1, 4 do
		local edge = frame:CreateTexture(nil, "BORDER")
		edge:SetColorTexture(unpack(color or C.line))
		edges[index] = edge
	end
	edges[1]:SetPoint("TOPLEFT")
	edges[1]:SetPoint("TOPRIGHT")
	edges[1]:SetHeight(1)
	edges[2]:SetPoint("BOTTOMLEFT")
	edges[2]:SetPoint("BOTTOMRIGHT")
	edges[2]:SetHeight(1)
	edges[3]:SetPoint("TOPLEFT")
	edges[3]:SetPoint("BOTTOMLEFT")
	edges[3]:SetWidth(1)
	edges[4]:SetPoint("TOPRIGHT")
	edges[4]:SetPoint("BOTTOMRIGHT")
	edges[4]:SetWidth(1)
	function edges.SetColor(newColor)
		for index = 1, 4 do
			edges[index]:SetColorTexture(unpack(newColor))
		end
	end
	return edges
end

function UI.Panel(parent, width, height)
	local panel = CreateFrame("Frame", nil, parent)
	panel:SetSize(width, height)
	UI.Fill(panel, C.panel)
	return panel
end

-- One line of text; give a width to cut it off with "...".
function UI.Text(parent, style, color, width, align)
	local text = parent:CreateFontString(nil, "OVERLAY", FONTS[style or "body"])
	text:SetTextColor(unpack(color or C.text))
	text:SetJustifyH(align or "LEFT")
	text:SetWordWrap(false)
	if width then
		text:SetWidth(width)
	end
	return text
end

function UI.Paragraph(parent, width, color, style)
	local text = UI.Text(parent, style or "small", color or C.dim, width)
	text:SetWordWrap(true)
	text:SetJustifyV("TOP")
	text:SetSpacing(2)
	return text
end

function UI.Tooltip(frame, title, body)
	frame:HookScript("OnEnter", function(self)
		local shownTitle = type(title) == "function" and title() or title
		if not shownTitle then
			return
		end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(shownTitle, 1, 1, 1)
		local shownBody = type(body) == "function" and body() or body
		if shownBody then
			GameTooltip:AddLine(shownBody, 0.8, 0.8, 0.8, true)
		end
		GameTooltip:Show()
	end)
	frame:HookScript("OnLeave", GameTooltip_Hide)
end

-- ---------------------------------------------------------------- buttons

local BUTTON_COLORS = {
	plain = { C.raised, C.hover, C.text },
	primary = { { 0.55, 0.43, 0.17, 1 }, { 0.66, 0.52, 0.22, 1 }, { 1, 0.97, 0.88 } },
	danger = { C.raised, { 0.42, 0.17, 0.15, 1 }, C.bad },
}

function UI.Button(parent, label, width, onClick, style)
	local button = CreateFrame("Button", nil, parent)
	button:SetSize(width, 26)
	button.fill = UI.Fill(button, C.raised)
	button.border = UI.Border(button)
	button.label = UI.Text(button, "body", C.text, width - 10, "CENTER")
	button.label:SetPoint("CENTER")
	button.label:SetText(label)

	function button:Paint()
		local colors = BUTTON_COLORS[self.style]
		local active = self:IsEnabled()
		self.fill:SetColorTexture(unpack(active and (self.hovering and colors[2] or colors[1]) or C.panel))
		if active then
			self.label:SetTextColor(unpack(colors[3]))
		else
			self.label:SetTextColor(0.40, 0.42, 0.46)
		end
		self.border.SetColor(self.selected and C.gold or C.line)
	end
	function button:SetStyle(newStyle)
		self.style = newStyle or "plain"
		self:Paint()
	end
	function button:SetLabel(text)
		self.label:SetText(text)
	end
	function button:SetActive(active)
		self:SetEnabled(active and true or false)
		self:Paint()
	end
	function button:SetSelected(selected)
		self.selected = selected
		self:Paint()
	end
	button:SetScript("OnEnter", function(self)
		self.hovering = true
		self:Paint()
	end)
	button:SetScript("OnLeave", function(self)
		self.hovering = false
		self:Paint()
	end)
	button:SetScript("OnHide", function(self)
		self.hovering = false
		self:Paint()
	end)
	button:SetScript("OnClick", function(self, mouse)
		if onClick then
			onClick(self, mouse)
		end
	end)
	button:SetStyle(style)
	return button
end

-- A row of buttons where one is chosen. options = { { value, label } , ... }
function UI.Segments(parent, options, width, get, set)
	local row = CreateFrame("Frame", nil, parent)
	row:SetSize(#options * (width + 4) - 4, 26)
	row.buttons = {}
	for index, option in ipairs(options) do
		local button = UI.Button(row, option[2], width, function()
			set(option[1])
			row:Refresh()
		end)
		button:SetPoint("LEFT", (index - 1) * (width + 4), 0)
		row.buttons[index] = button
	end
	function row:Refresh()
		local current = get()
		for index, option in ipairs(options) do
			self.buttons[index]:SetSelected(option[1] == current)
		end
	end
	return row
end

-- A button showing the current value that opens a list of values.
function UI.Dropdown(parent, width, getOptions, get, set)
	local button
	button = UI.Button(parent, "", width, function(self)
		MenuUtil.CreateContextMenu(self, function(_, root)
			for _, option in ipairs(getOptions()) do
				root:CreateRadio(option[2], function(value)
					return get() == value
				end, function(value)
					set(value)
					self:Refresh()
				end, option[1])
			end
		end)
	end)
	button.label:SetWidth(width - 30)
	button.label:ClearAllPoints()
	button.label:SetPoint("LEFT", 10, 0)
	button.label:SetJustifyH("LEFT")
	local arrow = button:CreateTexture(nil, "OVERLAY")
	arrow:SetAtlas("minimal-scrollbar-arrow-bottom")
	arrow:SetSize(11, 7)
	arrow:SetPoint("RIGHT", -8, 0)
	function button:Refresh()
		local current = get()
		for _, option in ipairs(getOptions()) do
			if option[1] == current then
				self:SetLabel(option[2])
				return
			end
		end
		self:SetLabel("Choose...")
	end
	return button
end

function UI.Check(parent, label, get, set, width)
	local check = CreateFrame("CheckButton", nil, parent)
	check:SetSize(width or 260, 22)
	local box = CreateFrame("Frame", nil, check)
	box:SetSize(16, 16)
	box:SetPoint("LEFT")
	UI.Fill(box, C.raised)
	UI.Border(box)
	local mark = box:CreateTexture(nil, "ARTWORK")
	mark:SetPoint("CENTER")
	mark:SetSize(8, 8)
	mark:SetColorTexture(unpack(C.gold))
	local text = UI.Text(check, "body", C.text, (width or 260) - 24)
	text:SetPoint("LEFT", 24, 0)
	text:SetText(label)
	function check:Refresh()
		local on = get() and true or false
		self:SetChecked(on)
		mark:SetShown(on)
		if self:IsEnabled() then
			text:SetTextColor(unpack(C.text))
		else
			text:SetTextColor(unpack(C.dim))
		end
	end
	check:SetScript("OnClick", function(self)
		set(not get())
		self:Refresh()
	end)
	return check
end

-- ---------------------------------------------------------------- text entry

function UI.Input(parent, width, options)
	options = options or {}
	local input = CreateFrame("EditBox", nil, parent)
	input:SetSize(width, 26)
	input:SetAutoFocus(false)
	input:SetFontObject(GameFontHighlight)
	input:SetTextInsets(8, 8, 0, 0)
	input:SetMaxLetters(options.max or 60)
	if options.numeric then
		input:SetNumeric(true)
	end
	if options.center then
		input:SetJustifyH("CENTER")
		input:SetTextInsets(2, 2, 0, 0)
	end
	UI.Fill(input, C.side)
	local border = UI.Border(input)
	local hint = UI.Text(input, "body", { 0.45, 0.47, 0.52 }, width - 16)
	hint:SetPoint("LEFT", 8, 0)
	hint:SetText(options.hint or "")
	local function refreshHint(self)
		hint:SetShown(self:GetText() == "" and not self:HasFocus())
	end
	input:SetScript("OnEditFocusGained", function(self)
		border.SetColor(C.gold)
		refreshHint(self)
	end)
	input:SetScript("OnEditFocusLost", function(self)
		border.SetColor(C.line)
		refreshHint(self)
		if options.onDone then
			options.onDone(self:GetText())
		end
	end)
	input:SetScript("OnTextChanged", function(self, byUser)
		refreshHint(self)
		if options.onChange then
			options.onChange(self:GetText(), byUser)
		end
	end)
	input:SetScript("OnEscapePressed", function(self)
		self:ClearFocus()
	end)
	input:SetScript("OnEnterPressed", function(self)
		self:ClearFocus()
		if options.onEnter then
			options.onEnter(self:GetText())
		end
	end)
	refreshHint(input)
	return input
end

function UI.Label(parent, text, anchor, offset)
	local label = UI.Text(parent, "small", C.dim)
	label:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, offset or 5)
	label:SetText(text)
	return label
end

-- Large box for pasting or copying text.
function UI.TextArea(parent, width, height)
	local holder = CreateFrame("Frame", nil, parent)
	holder:SetSize(width, height)
	UI.Fill(holder, C.side)
	UI.Border(holder)
	local scroll = CreateFrame("ScrollFrame", nil, holder)
	scroll:SetPoint("TOPLEFT", 8, -8)
	scroll:SetPoint("BOTTOMRIGHT", -8, 8)
	local edit = CreateFrame("EditBox", nil, scroll)
	edit:SetMultiLine(true)
	edit:SetAutoFocus(false)
	edit:SetFontObject(GameFontHighlightSmall)
	edit:SetWidth(width - 16)
	edit:SetMaxLetters(0)
	scroll:SetScrollChild(edit)
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		local limit = self:GetVerticalScrollRange()
		self:SetVerticalScroll(math.max(0, math.min(limit, self:GetVerticalScroll() - delta * 40)))
	end)
	edit:SetScript("OnEscapePressed", function(self)
		self:ClearFocus()
	end)
	holder:EnableMouse(true)
	holder:SetScript("OnMouseDown", function()
		edit:SetFocus()
	end)
	holder.edit = edit
	return holder
end

-- ---------------------------------------------------------------- tables

-- options: width, height, rowHeight, columns, empty, onClick(item, mouse, row), onEnter(row, item),
--          sort (column index), descending, tie(a, b)
-- column:  title, width, align, value(item) for sorting, draw(cell, item, row), create(row, width),
--          descending (first click sorts high to low)
function UI.Table(parent, options)
	local rowHeight = options.rowHeight or 24
	local holder = CreateFrame("Frame", nil, parent)
	holder:SetSize(options.width, options.height)
	UI.Fill(holder, C.panel)

	local visible = math.floor((options.height - 26) / rowHeight)
	local data, offset = {}, 0
	local sortColumn, descending = options.sort, options.descending
	local headers, rows = {}, {}

	local headerLine = holder:CreateTexture(nil, "BORDER")
	headerLine:SetColorTexture(unpack(C.line))
	headerLine:SetPoint("TOPLEFT", 0, -25)
	headerLine:SetPoint("TOPRIGHT", 0, -25)
	headerLine:SetHeight(1)

	local empty = UI.Paragraph(holder, options.width - 80, C.dim, "body")
	empty:SetPoint("CENTER", 0, 0)
	empty:SetJustifyH("CENTER")

	local slider = CreateFrame("Slider", nil, holder)
	slider:SetOrientation("VERTICAL")
	slider:SetPoint("TOPRIGHT", -2, -28)
	slider:SetPoint("BOTTOMRIGHT", -2, 2)
	slider:SetWidth(6)
	slider:SetValueStep(1)
	slider:SetObeyStepOnDrag(true)
	local thumb = slider:CreateTexture(nil, "ARTWORK")
	thumb:SetColorTexture(unpack(C.line))
	thumb:SetSize(6, 40)
	slider:SetThumbTexture(thumb)

	local function refresh()
		local most = math.max(0, #data - visible)
		offset = math.max(0, math.min(offset, most))
		slider:SetMinMaxValues(0, most)
		slider:SetValue(offset)
		slider:SetShown(most > 0)
		empty:SetShown(#data == 0)
		empty:SetText(type(options.empty) == "function" and options.empty() or options.empty or "")
		for index, row in ipairs(rows) do
			local item = data[index + offset]
			row.item = item
			row:SetShown(item ~= nil)
			if item then
				row.stripe:SetShown((index + offset) % 2 == 0)
				row.mark:SetShown(options.isMarked ~= nil and options.isMarked(item) or false)
				for number, column in ipairs(options.columns) do
					column.draw(row.cells[number], item, row)
				end
			end
		end
	end

	local function sortData()
		local column = sortColumn and options.columns[sortColumn]
		if column and column.value then
			table.sort(data, function(a, b)
				local left, right = column.value(a), column.value(b)
				if left ~= right then
					if descending then
						return left > right
					end
					return left < right
				end
				return options.tie(a, b)
			end)
		end
		for index, header in ipairs(headers) do
			if index == sortColumn then
				header.text:SetTextColor(unpack(C.gold))
			else
				header.text:SetTextColor(unpack(C.dim))
			end
		end
	end

	local x = 10
	for index, column in ipairs(options.columns) do
		local header = CreateFrame("Button", nil, holder)
		header:SetSize(column.width, 25)
		header:SetPoint("TOPLEFT", x, 0)
		header.text = UI.Text(header, "small", C.dim, column.width - 6, column.align)
		header.text:SetPoint("LEFT")
		header.text:SetText(column.title or "")
		if column.value then
			header:SetScript("OnClick", function()
				if sortColumn == index then
					descending = not descending
				else
					sortColumn, descending = index, column.descending or false
				end
				sortData()
				refresh()
			end)
		end
		headers[index] = header
		x = x + column.width
	end

	for index = 1, visible do
		local row = CreateFrame("Button", nil, holder)
		row:SetSize(options.width - 10, rowHeight)
		row:SetPoint("TOPLEFT", 0, -26 - (index - 1) * rowHeight)
		row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		row.stripe = UI.Fill(row, { 1, 1, 1, 0.022 })
		row.mark = UI.Fill(row, { 0.85, 0.71, 0.36, 0.14 })
		local highlight = row:CreateTexture(nil, "HIGHLIGHT")
		highlight:SetAllPoints()
		highlight:SetColorTexture(1, 1, 1, 0.05)
		row.cells = {}
		local left = 10
		for number, column in ipairs(options.columns) do
			local cell
			if column.create then
				cell = column.create(row, column.width)
			else
				cell = UI.Text(row, "body", C.text, column.width - 6, column.align)
			end
			cell:SetPoint("LEFT", row, "LEFT", left, 0)
			row.cells[number] = cell
			left = left + column.width
		end
		row:SetScript("OnClick", function(self, mouse)
			if options.onClick and self.item then
				options.onClick(self.item, mouse, self)
			end
		end)
		row:SetScript("OnEnter", function(self)
			if options.onEnter and self.item then
				options.onEnter(self, self.item)
			end
		end)
		row:SetScript("OnLeave", GameTooltip_Hide)
		rows[index] = row
	end

	slider:SetScript("OnValueChanged", function(_, value)
		value = math.floor(value + 0.5)
		if value ~= offset then
			offset = value
			refresh()
		end
	end)
	holder:EnableMouseWheel(true)
	holder:SetScript("OnMouseWheel", function(_, delta)
		offset = offset - delta * 3
		refresh()
	end)

	function holder:SetData(newData, keepOrder)
		data = newData
		if not keepOrder then
			sortData()
		end
		refresh()
	end
	function holder:ScrollTo(index)
		offset = index - 1
		refresh()
	end
	holder.Refresh = refresh
	holder.rows = rows
	refresh()
	return holder
end

-- ---------------------------------------------------------------- items

-- Icon, coloured name and tooltip for an item ID (or full item string).
function UI.ItemButton(parent, size)
	local button = CreateFrame("Button", nil, parent)
	button:SetSize(size, size)
	button.icon = button:CreateTexture(nil, "ARTWORK")
	button.icon:SetPoint("TOPLEFT", 1, -1) -- leaves the quality border visible
	button.icon:SetPoint("BOTTOMRIGHT", -1, 1)
	button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	button.border = UI.Border(button, C.line)
	button.count = button:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
	button.count:SetPoint("BOTTOMRIGHT", -2, 2)
	function button:SetItem(id, link, count)
		self.id, self.link = id, link
		if not id then
			self.icon:SetTexture(nil)
			self.count:SetText("")
			self.border.SetColor(C.line)
			return
		end
		self.icon:SetTexture(C_Item.GetItemIconByID(id) or 134400)
		self.count:SetText(count and count > 1 and count or "")
		local quality = C_Item.GetItemQualityByID(link or id)
		if quality and quality > 1 then
			local r, g, b = C_Item.GetItemQualityColor(quality)
			self.border.SetColor({ r, g, b, 1 })
		else
			self.border.SetColor(C.line)
		end
		if not C_Item.IsItemDataCachedByID(id) then
			C_Item.RequestLoadItemDataByID(id)
		end
	end
	button:SetScript("OnEnter", function(self)
		if self.id then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetHyperlink(self.link or "item:" .. self.id)
			GameTooltip:Show()
		end
	end)
	button:SetScript("OnLeave", GameTooltip_Hide)
	button:SetScript("OnClick", function(self)
		if self.id then
			local link = select(2, C_Item.GetItemInfo(self.link or self.id))
			if link then
				HandleModifiedItemClick(link)
			end
		end
	end)
	return button
end

function UI.ItemName(id)
	local name = C_Item.GetItemNameByID(id)
	if not name then
		return ("Item %d"):format(id), 0.6, 0.6, 0.6
	end
	local quality = C_Item.GetItemQualityByID(id)
	if quality then
		local r, g, b = C_Item.GetItemQualityColor(quality)
		return name, r, g, b
	end
	return name, 0.9, 0.9, 0.9
end

-- Names, icons and quality arrive a moment after they are first asked for.
ns.RegisterEvent("ITEM_DATA_LOAD_RESULT", function()
	if ns.window and ns.window:IsShown() then
		ns.Debounce("items", 0.5, function()
			ns.Fire("REDRAW")
		end)
	end
end)

function UI.Name(cell, name, class)
	cell:SetText(name)
	cell:SetTextColor(ns.ClassColor(class))
end
