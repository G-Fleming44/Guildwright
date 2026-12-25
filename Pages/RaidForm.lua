-- Create or edit a raid. Shown in place of the raid's roster.
local _, ns = ...

local UI, C = ns.UI, ns.UI.Color
local Raids, Calendar = ns.Raids, ns.Calendar

local WIDTH = UI.PAGE_WIDTH - 240
local RIGHT = 282
local DAY = 34

local draft

local function startTime()
	return time({ year = draft.year, month = draft.month, day = draft.day, hour = draft.hour, min = draft.minute, sec = 0 })
end

local function createMonth(form)
	local block = CreateFrame("Frame", nil, form)
	block:SetSize(DAY * 7, 226)
	local function move(by)
		block.year, block.month = Calendar.Shift(block.year, block.month, by)
		block:Refresh()
	end
	local back = UI.Button(block, "<", 26, function()
		move(-1)
	end)
	back:SetPoint("TOPLEFT")
	local forward = UI.Button(block, ">", 26, function()
		move(1)
	end)
	forward:SetPoint("TOPRIGHT")
	local title = UI.Text(block, "body", C.text, 170, "CENTER")
	title:SetPoint("TOP", 0, -6)
	local names, days = {}, {}
	for index = 1, 7 do
		names[index] = UI.Text(block, "small", C.dim, DAY, "CENTER")
		names[index]:SetPoint("TOPLEFT", (index - 1) * DAY, -34)
	end
	for index = 1, 42 do
		local day = UI.Button(block, "", DAY - 2, function(self)
			draft.year, draft.month, draft.day = self.info.year, self.info.month, self.info.day
			block.year, block.month = draft.year, draft.month
			form.Update()
		end)
		day:SetHeight(26)
		day:SetPoint("TOPLEFT", ((index - 1) % 7) * DAY, -52 - math.floor((index - 1) / 7) * 29)
		days[index] = day
	end
	function block:Refresh()
		title:SetText(("%s %d"):format(Calendar.MonthName(self.month), self.year))
		for index, name in ipairs(Calendar.Weekdays()) do
			names[index]:SetText(name:sub(1, 2))
		end
		local today = date("%Y%m%d")
		for index, info in ipairs(Calendar.Grid(self.year, self.month)) do
			local day = days[index]
			day.info = info
			day:SetLabel(info.day)
			day:SetShown(info.inMonth)
			day:SetActive(info.key >= today)
			day:SetSelected(info.year == draft.year and info.month == draft.month and info.day == draft.day)
			day:SetStyle(day.selected and "primary" or "plain")
		end
	end
	return block
end

local function createForm(page)
	local form = CreateFrame("Frame", nil, page)
	page.form = form
	form:SetPoint("TOPLEFT", 240, 0)
	form:SetSize(WIDTH, UI.PAGE_HEIGHT)

	form.heading = UI.Text(form, "title", C.text, WIDTH)
	form.heading:SetPoint("TOPLEFT", 0, -2)

	form.instance = UI.Dropdown(form, 270, function()
		local options = {}
		for _, instance in ipairs(Raids.INSTANCES) do
			options[#options + 1] = { instance.id, instance.id == "custom" and instance.name or ("%s (%d players)"):format(instance.name, instance.size) }
		end
		return options
	end, function()
		return draft.inst
	end, function(id)
		local before, after = Raids.Instance(draft.inst), Raids.Instance(id)
		draft.inst = id
		if form.name:GetText() == "" or form.name:GetText() == before.name then
			form.name:SetText(after.id == "custom" and "" or after.name)
		end
		form.size:SetText(tostring(after.size))
		form.tanks:SetText(tostring(after.tanks))
		form.healers:SetText(tostring(after.healers))
	end)
	form.instance:SetPoint("TOPLEFT", 0, -56)
	UI.Label(form, "Raid", form.instance)
	form.name = UI.Input(form, WIDTH - RIGHT, { max = 60 })
	form.name:SetPoint("TOPLEFT", RIGHT, -56)
	UI.Label(form, "Name on the calendar", form.name)

	form.month = createMonth(form)
	form.month:SetPoint("TOPLEFT", 0, -118)
	UI.Label(form, "Date", form.month)

	local function number(x, y, width, label, low, high)
		local input = UI.Input(form, width, {
			numeric = true,
			max = 2,
			center = true,
			onChange = function()
				form.Update(true)
			end,
		})
		input:SetPoint("TOPLEFT", x, y)
		if label then
			UI.Label(form, label, input)
		end
		input.low, input.high = low, high
		return input
	end
	form.hour = number(RIGHT, -118, 52, "Start (your local time)", 0, 23)
	form.minute = number(RIGHT + 64, -118, 52, nil, 0, 59)
	local colon = UI.Text(form, "body", C.text)
	colon:SetPoint("LEFT", form.hour, "RIGHT", 4, 0)
	colon:SetText(":")
	form.when = UI.Text(form, "small", C.gold, WIDTH - RIGHT - 128)
	form.when:SetPoint("LEFT", form.minute, "RIGHT", 12, 0)

	form.size = number(RIGHT, -180, 86, "Raid size", 1, 40)
	form.tanks = number(RIGHT + 96, -180, 86, "Tanks", 0, 40)
	form.healers = number(RIGHT + 192, -180, 86, "Healers", 0, 40)

	form.url = UI.Input(form, WIDTH - RIGHT, { max = 80, hint = "https://softres.it/raid/..." })
	form.url:SetPoint("TOPLEFT", RIGHT, -242)
	UI.Label(form, "Softres.it link (optional)", form.url)

	form.note = UI.Input(form, WIDTH, { max = 200, hint = "Where to meet, consumables, who can join" })
	form.note:SetPoint("TOPLEFT", 0, -380)
	UI.Label(form, "Note (optional)", form.note)

	form.save = UI.Button(form, "", 150, function()
		local raid = Raids.Save({
			id = draft.id,
			inst = draft.inst,
			title = form.name:GetText(),
			t = startTime(),
			size = tonumber(form.size:GetText()),
			tanks = tonumber(form.tanks:GetText()),
			healers = tonumber(form.healers:GetText()),
			url = strtrim(form.url:GetText()),
			note = form.note:GetText(),
		})
		if raid then
			form:Hide()
			ns.OpenRaid(raid.id)
		end
	end, "primary")
	form.save:SetPoint("TOPLEFT", 0, -426)
	form.discard = UI.Button(form, "Discard", 90, function()
		form:Hide()
		ns.RefreshPage()
	end)
	form.discard:SetPoint("LEFT", form.save, "RIGHT", 8, 0)
	form.problem = UI.Text(form, "body", C.warn, WIDTH - 270)
	form.problem:SetPoint("LEFT", form.discard, "RIGHT", 12, 0)

	form.Update = function(fromTyping)
		local valid = true
		for _, input in ipairs({ form.hour, form.minute, form.size, form.tanks, form.healers }) do
			local value = tonumber(input:GetText())
			if not value or value < input.low or value > input.high then
				valid = false
			end
		end
		draft.hour = tonumber(form.hour:GetText()) or 0
		draft.minute = tonumber(form.minute:GetText()) or 0
		if not fromTyping then
			form.month:Refresh()
		end
		local problem
		if not valid then
			problem = "Check the time and raid size."
		elseif startTime() < GetServerTime() and not draft.id then
			problem = "This start time has already passed."
		end
		form.when:SetText(valid and date("%A %d %B", startTime()) or "")
		form.problem:SetText(problem or "")
		form.save:SetActive(problem == nil)
	end
	return form
end

local function open(values, heading, button)
	ns.OpenPage("raids")
	local page = ns.RaidsPage()
	if not page then
		return
	end
	local form = page.form or createForm(page)
	-- Filling in the boxes fires their typing handlers, which read the time back into the draft.
	local hour, minute = values.hour, values.minute
	draft = values
	form.month.year, form.month.month = draft.year, draft.month
	form.heading:SetText(heading)
	form.save:SetLabel(button)
	form.name:SetText(draft.title)
	form.size:SetText(tostring(draft.size))
	form.tanks:SetText(tostring(draft.tanks))
	form.healers:SetText(tostring(draft.healers))
	form.url:SetText(draft.url)
	form.note:SetText(draft.note)
	form.hour:SetText(("%02d"):format(hour))
	form.minute:SetText(("%02d"):format(minute))
	form.instance:Refresh()
	form.Update()
	form:Show()
	ns.RefreshPage()
end

-- day is an optional { year, month, day } from the calendar.
function ns.NewRaid(day)
	if not ns.IsOfficer() then
		return
	end
	local today = date("*t")
	day = day or date("*t", time({ year = today.year, month = today.month, day = today.day + 1, hour = 12 }))
	local instance = Raids.INSTANCES[1]
	open({
		inst = instance.id,
		title = instance.name,
		year = day.year,
		month = day.month,
		day = day.day,
		hour = 20,
		minute = 0,
		size = instance.size,
		tanks = instance.tanks,
		healers = instance.healers,
		url = "",
		note = "",
	}, "New raid", "Create raid")
end

function ns.EditRaid(id)
	local raid = Raids.Get(id)
	if not raid or not ns.IsOfficer() then
		return
	end
	local start = date("*t", raid.t)
	open({
		id = raid.id,
		inst = raid.inst,
		title = raid.title,
		year = start.year,
		month = start.month,
		day = start.day,
		hour = start.hour,
		minute = start.min,
		size = raid.size,
		tanks = raid.tanks,
		healers = raid.healers,
		url = raid.url,
		note = raid.note,
	}, "Edit " .. raid.title, "Save changes")
end
