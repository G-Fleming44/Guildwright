-- Month view of the raid schedule. All times are the player's own local time.
local _, ns = ...

local UI, C = ns.UI, ns.UI.Color
local Raids = ns.Raids

local CELL_W, CELL_H, CHIPS = 115, 84, 2
local MONTHS = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" }
local DAYS = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" }

local Calendar = {}
ns.Calendar = Calendar

function Calendar.MonthName(month)
	return MONTHS[month]
end

-- Weekday names in display order.
function Calendar.Weekdays()
	local list = {}
	for index = 0, 6 do
		list[index + 1] = DAYS[(index + (ns.options.mondayFirst and 1 or 0)) % 7 + 1]
	end
	return list
end

-- 42 days covering the month: { year, month, day, inMonth, key }. Noon avoids clock-change gaps.
function Calendar.Grid(year, month)
	local first = date("*t", time({ year = year, month = month, day = 1, hour = 12 }))
	local lead = (first.wday - (ns.options.mondayFirst and 2 or 1)) % 7
	local cells = {}
	for index = 1, 42 do
		local day = date("*t", time({ year = year, month = month, day = index - lead, hour = 12 }))
		cells[index] = {
			year = day.year,
			month = day.month,
			day = day.day,
			inMonth = day.month == month,
			key = ("%04d%02d%02d"):format(day.year, day.month, day.day),
		}
	end
	return cells
end

function Calendar.Shift(year, month, by)
	local index = year * 12 + (month - 1) + by
	return math.floor(index / 12), index % 12 + 1
end

local shownYear, shownMonth

local function createChip(cell, index)
	local chip = CreateFrame("Button", nil, cell)
	chip:SetSize(CELL_W - 10, 28)
	chip:SetPoint("TOPLEFT", 4, -21 - (index - 1) * 30)
	UI.Fill(chip, C.raised)
	chip.bar = chip:CreateTexture(nil, "ARTWORK")
	chip.bar:SetPoint("TOPLEFT")
	chip.bar:SetPoint("BOTTOMLEFT")
	chip.bar:SetWidth(3)
	chip.text = UI.Text(chip, "small", C.text, CELL_W - 19)
	chip.text:SetPoint("TOPLEFT", 7, -2)
	chip.time = UI.Text(chip, "small", C.dim, CELL_W - 36)
	chip.time:SetPoint("BOTTOMLEFT", 7, 2)
	chip.dot = chip:CreateTexture(nil, "ARTWORK")
	chip.dot:SetSize(6, 6)
	chip.dot:SetPoint("BOTTOMRIGHT", -5, 5)
	local highlight = chip:CreateTexture(nil, "HIGHLIGHT")
	highlight:SetAllPoints()
	highlight:SetColorTexture(1, 1, 1, 0.08)
	chip:SetScript("OnClick", function(self)
		ns.OpenRaid(self.raid.id)
	end)
	UI.Tooltip(chip, function()
		return chip.raid.title
	end, function()
		local raid = chip.raid
		local count, mine = Raids.Count(raid.id), Raids.MySignup(raid.id)
		local answer = raid.state == "cancelled" and "Cancelled" or mine and Raids.STATUSES[mine.s] or "You haven't answered yet"
		return ("%s, %s\n%d of %d signed up\n%s"):format(date("%A %H:%M", raid.t), Raids.Instance(raid.inst).name, count.total, raid.size, answer)
	end)
	return chip
end

local function createCell(frame, index)
	local column, row = (index - 1) % 7, math.floor((index - 1) / 7)
	local cell = CreateFrame("Button", nil, frame)
	cell:SetSize(CELL_W - 2, CELL_H - 2)
	cell:SetPoint("TOPLEFT", column * CELL_W, -56 - row * CELL_H)
	cell.fill = UI.Fill(cell, C.panel)
	cell.border = UI.Border(cell, C.panel)
	cell.number = UI.Text(cell, "small", C.text, 30)
	cell.number:SetPoint("TOPLEFT", 6, -5)
	cell.more = UI.Text(cell, "small", C.dim, 60, "RIGHT")
	cell.more:SetPoint("TOPRIGHT", -6, -5)
	cell.chips = {}
	for chip = 1, CHIPS do
		cell.chips[chip] = createChip(cell, chip)
	end
	cell:SetScript("OnEnter", function(self)
		if ns.IsOfficer() and not self.past then
			self.border.SetColor(C.line)
			if self.moreText == "" then
				self.more:SetText("+ raid")
			end
		end
	end)
	cell:SetScript("OnLeave", function(self)
		self.border.SetColor(self.today and C.gold or C.panel)
		self.more:SetText(self.moreText)
	end)
	cell:SetScript("OnClick", function(self)
		local canCreate = ns.IsOfficer() and not self.past
		if #self.raids > CHIPS then
			-- More raids than fit in the cell: list them all.
			MenuUtil.CreateContextMenu(self, function(_, root)
				for _, raid in ipairs(self.raids) do
					root:CreateButton(date("%H:%M  ", raid.t) .. raid.title, function()
						ns.OpenRaid(raid.id)
					end)
				end
				if canCreate then
					root:CreateDivider()
					root:CreateButton("New raid", function()
						ns.NewRaid(self.info)
					end)
				end
			end)
		elseif canCreate then
			ns.NewRaid(self.info)
		end
	end)
	return cell
end

ns.AddPage({
	id = "calendar",
	label = "Calendar",
	title = "Raid calendar",
	create = function(frame)
		local function move(by)
			shownYear, shownMonth = Calendar.Shift(shownYear, shownMonth, by)
			ns.RefreshPage()
		end
		local now = date("*t")
		shownYear, shownMonth = now.year, now.month
		frame.back = UI.Button(frame, "<", 28, function()
			move(-1)
		end)
		frame.back:SetPoint("TOPLEFT")
		frame.month = UI.Text(frame, "title", C.text, 180, "CENTER")
		frame.month:SetPoint("LEFT", frame.back, "RIGHT", 6, 0)
		frame.forward = UI.Button(frame, ">", 28, function()
			move(1)
		end)
		frame.forward:SetPoint("LEFT", frame.month, "RIGHT", 6, 0)
		frame.today = UI.Button(frame, "Today", 70, function()
			local today = date("*t")
			shownYear, shownMonth = today.year, today.month
			ns.RefreshPage()
		end)
		frame.today:SetPoint("LEFT", frame.forward, "RIGHT", 8, 0)
		frame.new = UI.Button(frame, "New raid", 110, function()
			ns.NewRaid()
		end, "primary")
		frame.new:SetPoint("TOPRIGHT", -3, 0)
		frame.zone = UI.Text(frame, "small", C.dim, 200, "RIGHT")
		frame.zone:SetPoint("RIGHT", frame.new, "LEFT", -12, 0)
		frame.zone:SetText("Times are in your local time")
		frame.weekdays, frame.cells = {}, {}
		for index = 1, 7 do
			frame.weekdays[index] = UI.Text(frame, "small", C.dim, CELL_W - 10)
			frame.weekdays[index]:SetPoint("TOPLEFT", (index - 1) * CELL_W + 6, -38)
		end
		for index = 1, 42 do
			frame.cells[index] = createCell(frame, index)
		end
	end,
	refresh = function(frame)
		frame.month:SetText(("%s %d"):format(MONTHS[shownMonth], shownYear))
		frame.new:SetShown(ns.IsOfficer())
		for index, name in ipairs(Calendar.Weekdays()) do
			frame.weekdays[index]:SetText(name)
		end
		local byDay = {}
		for _, raid in ipairs(Raids.List()) do
			local key = date("%Y%m%d", raid.t)
			byDay[key] = byDay[key] or {}
			table.insert(byDay[key], raid)
		end
		local today = date("%Y%m%d")
		for index, info in ipairs(Calendar.Grid(shownYear, shownMonth)) do
			local cell = frame.cells[index]
			local raids = byDay[info.key] or {}
			cell.info, cell.raids = info, raids
			cell.today = info.key == today
			cell.past = info.key < today
			cell.number:SetText(info.day)
			cell.number:SetTextColor(unpack(cell.today and C.gold or info.inMonth and C.text or { 0.36, 0.38, 0.43 }))
			cell.fill:SetColorTexture(unpack(info.inMonth and C.panel or C.side))
			cell.border.SetColor(cell.today and C.gold or C.panel)
			cell.moreText = #raids > CHIPS and ("+%d more"):format(#raids - CHIPS) or ""
			cell.more:SetText(cell.moreText)
			for number, chip in ipairs(cell.chips) do
				local raid = raids[number]
				chip.raid = raid
				chip:SetShown(raid ~= nil)
				if raid then
					local cancelled = raid.state == "cancelled"
					chip.text:SetText(raid.title)
					chip.time:SetText(cancelled and "Cancelled" or date("%H:%M", raid.t))
					chip.text:SetTextColor(unpack((cancelled or cell.past) and C.dim or C.text))
					local color = Raids.Instance(raid.inst).color
					chip.bar:SetColorTexture(color[1], color[2], color[3], cancelled and 0.4 or 1)
					local mine = Raids.MySignup(raid.id)
					chip.dot:SetShown(mine ~= nil and not cancelled)
					if mine then
						chip.dot:SetColorTexture(unpack(UI.STATUS_COLOR[mine.s]))
					end
				end
			end
		end
	end,
})
