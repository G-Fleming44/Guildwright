-- Raid list, sign-up buttons and the roster with each player's DKP or soft reserves.
local _, ns = ...

local UI, C = ns.UI, ns.UI.Color
local Raids, Roster, DKP, SoftRes, Attendance = ns.Raids, ns.Roster, ns.DKP, ns.SoftRes, ns.Attendance

local LIST_W = 228
local DETAIL_W = UI.PAGE_WIDTH - LIST_W - 12 -- 568
local TABLE_H = 392

local selected -- raid id
local myRole = "D"
local page

function ns.OpenRaid(id)
	selected = id
	if page and page.form then
		page.form:Hide()
	end
	ns.OpenPage("raids")
end

-- ---------------------------------------------------------------- roster rows

-- One row per sign-up, and one per player who came without signing up. With soft reserves, also one per
-- reserve whose player did neither.
local function buildRows(raid)
	local rows, index = {}, not ns.UsesDKP() and SoftRes.Index(raid.id) or nil
	local used, present = {}, Attendance.Present(raid.id)
	for key, signup in pairs(Raids.Signups(raid.id)) do
		if not signup.x then
			local name, class = Roster.Name(key)
			if not Roster.byKey[key] and signup.n ~= "" then
				name, class = signup.n, signup.c
			end
			used[key] = true
			rows[#rows + 1] = {
				key = key,
				name = name,
				class = class,
				signup = signup,
				reserve = index and index.byMember[key] or nil,
				recorded = present ~= nil,
				there = Attendance.WasThere(raid.id, key),
			}
		end
	end
	for _, key in ipairs(present or {}) do
		if not used[key] then
			local name, class = Roster.Name(key)
			used[key] = true
			rows[#rows + 1] = { key = key, name = name, class = class, reserve = index and index.byMember[key] or nil, recorded = true, there = true }
		end
	end
	if index then
		for key, reserve in pairs(index.byMember) do
			if not used[key] then
				local name, class = Roster.Name(key)
				rows[#rows + 1] = { key = key, name = name, class = class, reserve = reserve }
			end
		end
		for _, reserve in ipairs(index.unmatched) do
			rows[#rows + 1] = { name = reserve.n, class = reserve.c, reserve = reserve, unmatched = true }
		end
	end
	return rows
end

local function rowMenu(row, item)
	if not ns.IsOfficer() or not selected then
		return
	end
	local raidID = selected
	MenuUtil.CreateContextMenu(row, function(_, root)
		root:CreateTitle(item.name)
		if item.unmatched then
			local link = root:CreateButton("This is...")
			link:SetScrollMode(400)
			local choices = {}
			for _, member in ipairs(Roster.list) do
				choices[#choices + 1] = member
			end
			table.sort(choices, function(a, b)
				return a.name < b.name
			end)
			for _, member in ipairs(choices) do
				link:CreateButton(member.name, function()
					SoftRes.Link(raidID, item.name, member.key)
				end)
			end
			return
		end
		for _, status in ipairs({ "in", "maybe", "bench", "out" }) do
			root:CreateRadio(Raids.STATUSES[status], function(value)
				return item.signup and item.signup.s == value or false
			end, function(value)
				Raids.SetMember(raidID, item.key, nil, value)
			end, status)
		end
		root:CreateDivider()
		for _, role in ipairs({ "T", "H", "D" }) do
			root:CreateRadio(Raids.ROLES[role], function(value)
				return item.signup and item.signup.r == value or false
			end, function(value)
				Raids.SetMember(raidID, item.key, value)
			end, role)
		end
		root:CreateDivider()
		if ns.UsesDKP() then
			root:CreateButton("Charge DKP for an item", function()
				ns.Dialogs.Charge(item.key)
			end)
			root:CreateButton("Award DKP", function()
				ns.Dialogs.Award({ raidID = raidID, keys = { item.key }, target = "chosen" })
			end)
		end
		local raid = Raids.Get(raidID)
		if raid and raid.t <= GetServerTime() then
			root:CreateButton(item.there and "Wasn't at the raid" or "Was at the raid", function()
				Attendance.Set(raidID, item.key, not item.there)
			end)
		end
		root:CreateButton("Whisper", function()
			ChatFrameUtil.SendTell(ns.TargetName(item.name))
		end)
		if item.signup then
			root:CreateButton("Remove from raid", function()
				Raids.SetMember(raidID, item.key, nil, nil, true)
			end)
		end
	end)
end

local function roleRank(item)
	if not item.signup then
		return 90
	end
	return Raids.STATUS_ORDER[item.signup.s] * 10 + Raids.ROLE_ORDER[item.signup.r]
end

local COMMON = {
	{
		title = "Role",
		width = 44,
		value = roleRank,
		create = function(row)
			local icon = row:CreateTexture(nil, "ARTWORK")
			icon:SetSize(16, 16)
			return icon
		end,
		draw = function(cell, item)
			cell:SetShown(item.signup ~= nil)
			if item.signup then
				cell:SetAtlas(UI.ROLE_ATLAS[item.signup.r])
				cell:SetDesaturated(item.signup.s ~= "in")
			end
		end,
	},
	{
		title = "Name",
		width = 140,
		value = function(item)
			return item.name
		end,
		draw = function(cell, item)
			UI.Name(cell, item.name, item.class)
		end,
	},
	{
		title = "Status",
		width = 96,
		value = roleRank,
		draw = function(cell, item)
			local status = item.signup and item.signup.s
			if item.there and status ~= "bench" then
				cell:SetText("Was there")
				cell:SetTextColor(unpack(C.good))
			elseif item.recorded and status == "in" then
				cell:SetText("Not there")
				cell:SetTextColor(unpack(C.bad))
			elseif item.signup then
				cell:SetText(Raids.STATUSES[item.signup.s])
				cell:SetTextColor(unpack(UI.STATUS_COLOR[item.signup.s]))
			else
				cell:SetText(item.unmatched and "Not in guild" or "No sign-up")
				cell:SetTextColor(unpack(C.dim))
			end
		end,
	},
}

local function dkpColumn(title, width, field)
	return {
		title = title,
		width = width,
		align = "RIGHT",
		descending = true,
		value = function(item)
			return DKP.Get(item.key)[field]
		end,
		draw = function(cell, item)
			local value = DKP.Get(item.key)[field]
			cell:SetText(value)
			cell:SetTextColor(unpack(field ~= "now" and C.dim or value < 0 and C.bad or C.gold))
		end,
	}
end

-- Reserved items: icon and name for up to two, icons only beyond that.
local RESERVE_W = DETAIL_W - 20 - 44 - 140 - 96
local reserveColumn = {
	title = "Soft reserves",
	width = RESERVE_W,
	value = function(item)
		return item.reserve and #item.reserve.i or 0
	end,
	descending = true,
	create = function(row, width)
		local cell = CreateFrame("Frame", nil, row)
		cell:SetSize(width, 20)
		cell.none = UI.Text(cell, "body", C.warn, width - 10)
		cell.none:SetPoint("LEFT")
		cell.items = {}
		for index = 1, 10 do
			local button = UI.ItemButton(cell, 20)
			button.name = UI.Text(button, "small", C.text, 108)
			button.name:SetPoint("LEFT", button, "RIGHT", 5, 0)
			cell.items[index] = button
		end
		return cell
	end,
	draw = function(cell, item)
		local ids = item.reserve and item.reserve.i or {}
		local wide = #ids <= 2
		cell.none:SetText(#ids == 0 and item.signup and item.signup.s ~= "out" and "Nothing reserved" or "")
		for index, button in ipairs(cell.items) do
			local id = ids[index]
			button:SetShown(id ~= nil)
			if id then
				button:SetItem(id)
				button:SetPoint("LEFT", (index - 1) * (wide and 140 or 25), 0)
				button.name:SetShown(wide)
				if wide then
					local name, r, g, b = UI.ItemName(id)
					button.name:SetText(name)
					button.name:SetTextColor(r, g, b)
				end
			end
		end
	end,
}

local function rosterTable(detail, columns)
	local all = { COMMON[1], COMMON[2], COMMON[3] }
	for _, column in ipairs(columns) do
		all[#all + 1] = column
	end
	local list = UI.Table(detail, {
		width = DETAIL_W,
		height = TABLE_H,
		columns = all,
		sort = 1,
		empty = "Nobody has signed up yet.",
		tie = function(a, b)
			if ns.UsesDKP() and a.key and b.key then
				local left, right = DKP.Balance(a.key), DKP.Balance(b.key)
				if left ~= right then
					return left > right
				end
			end
			return a.name < b.name
		end,
		onClick = function(item, mouse, row)
			if mouse == "RightButton" then
				rowMenu(row, item)
			end
		end,
		onEnter = function(row, item)
			local note = item.reserve and item.reserve.note or ""
			if note ~= "" or ns.IsOfficer() then
				GameTooltip:SetOwner(row, "ANCHOR_TOPLEFT")
				GameTooltip:SetText(item.name, ns.ClassColor(item.class))
				if note ~= "" then
					GameTooltip:AddLine("Reserve note: " .. note, 0.9, 0.9, 0.9, true)
				end
				if ns.IsOfficer() then
					GameTooltip:AddLine("Right-click to manage", 0.6, 0.62, 0.67)
				end
				GameTooltip:Show()
			end
		end,
	})
	list:SetPoint("TOPLEFT", 0, -144)
	return list
end

-- ---------------------------------------------------------------- officer actions

local function importReserves()
	local raid = Raids.Get(selected)
	if not raid then
		return
	end
	ns.Dialogs.Paste({
		title = "Import soft reserves",
		help = "On your softres.it raid page, use the Gargul export or the CSV export, copy all of it, and paste it here. "
			.. "Importing again replaces the earlier list for " .. raid.title .. ".",
		label = "Import reserves",
		check = function(text)
			local parsed, problem = SoftRes.Parse(text)
			if not parsed then
				return nil, problem
			end
			local items = 0
			for _, player in ipairs(parsed.p) do
				items = items + #player.i
			end
			local message = ("Found %d reserves from %d players%s."):format(items, #parsed.p, #parsed.h > 0 and (" and %d hard reserves"):format(#parsed.h) or "")
			if parsed.hidden then
				message = message .. " This list is hidden on softres.it, so only you will see it."
			end
			return parsed, message
		end,
		onAccept = function(parsed)
			SoftRes.Import(raid.id, parsed)
		end,
	})
end

local function addPlayer(button)
	local raidID = selected
	MenuUtil.CreateContextMenu(button, function(_, root)
		root:SetScrollMode(400)
		root:CreateTitle("Add a guild member")
		local signups, choices = Raids.Signups(raidID), {}
		for _, member in ipairs(Roster.list) do
			if not signups[member.key] or signups[member.key].x then
				choices[#choices + 1] = member
			end
		end
		table.sort(choices, function(a, b)
			if a.online ~= b.online then
				return a.online
			end
			return a.name < b.name
		end)
		for _, member in ipairs(choices) do
			local entry = root:CreateButton(member.name .. (member.online and "" or " (offline)"))
			for _, role in ipairs({ "T", "H", "D" }) do
				entry:CreateButton(Raids.ROLES[role], function()
					Raids.SetMember(raidID, member.key, role, "in")
				end)
			end
		end
	end)
end

local function announce()
	local raid = Raids.Get(selected)
	if not raid then
		return
	end
	local count = Raids.Count(raid.id)
	-- Everyone reads this in their own time zone, so say how long until it starts instead of a clock time.
	local hours = math.floor((raid.t - GetServerTime()) / 3600 + 0.5)
	local when = hours >= 48 and ("in %d days"):format(math.floor(hours / 24 + 0.5)) or hours >= 1 and ("in %d hours"):format(hours) or "now"
	C_ChatInfo.SendChatMessage(("%s starts %s, %d/%d signed up. Sign up with /guildwright raids%s"):format(
		raid.title, when, count.total, raid.size, raid.url ~= "" and " - reserves: " .. raid.url or ""), "GUILD")
end

local function changeState(state)
	Raids.Save({ id = selected, state = state })
end

local function cancelOrDelete()
	local raid = Raids.Get(selected)
	if not raid then
		return
	end
	if raid.state == "cancelled" then
		ns.Dialogs.Confirm("Delete this raid?", raid.title .. " and its sign-ups disappear for the whole guild." .. (ns.UsesDKP() and " DKP already awarded stays." or ""),
			"Delete raid", function()
				changeState("deleted")
			end)
	else
		ns.Dialogs.Confirm("Cancel this raid?", raid.title .. " stays on the calendar, marked as cancelled. You can reopen it later.",
			"Cancel raid", function()
				changeState("cancelled")
			end)
	end
end

-- ---------------------------------------------------------------- page

local function createDetail(frame)
	local detail = CreateFrame("Frame", nil, frame)
	detail:SetPoint("TOPLEFT", LIST_W + 12, 0)
	detail:SetSize(DETAIL_W, UI.PAGE_HEIGHT)

	detail.title = UI.Text(detail, "title", C.text, 400)
	detail.title:SetPoint("TOPLEFT", 0, -2)
	detail.state = UI.Text(detail, "body", C.dim, 150, "RIGHT")
	detail.state:SetPoint("TOPRIGHT", 0, -4)
	detail.info = UI.Text(detail, "body", C.text, DETAIL_W - 130)
	detail.info:SetPoint("TOPLEFT", 0, -26)
	detail.note = UI.Paragraph(detail, DETAIL_W)
	detail.note:SetPoint("TOPLEFT", 0, -48)
	detail.note:SetHeight(28)
	detail.link = UI.Button(detail, "Softres link", 110, function()
		local raid = Raids.Get(selected)
		if raid then
			ns.Dialogs.Copy("Reserve on softres.it", "Press Ctrl+C, then open the link in your browser.", raid.url)
		end
	end)
	detail.link:SetPoint("TOPRIGHT", 0, -22)

	-- Same corner as the softres.it link, which only soft reserve guilds see.
	detail.bidding = UI.Button(detail, "", 110, function()
		ns.OpenBidding()
	end)
	detail.bidding:SetPoint("TOPRIGHT", 0, -22)

	detail.roles = UI.Segments(detail, { { "T", "Tank" }, { "H", "Healer" }, { "D", "Damage" } }, 78, function()
		return myRole
	end, function(role)
		myRole = role
		local mine = Raids.MySignup(selected)
		if mine and mine.r ~= role then
			Raids.SignUp(selected, role, mine.s)
		end
	end)
	detail.roles:SetPoint("TOPLEFT", 0, -82)
	detail.answers = UI.Segments(detail, { { "in", "Sign up" }, { "maybe", "Tentative" }, { "out", "Can't come" } }, 98, function()
		local mine = selected and Raids.MySignup(selected)
		return mine and mine.s
	end, function(status)
		Raids.SignUp(selected, myRole, status)
	end)
	detail.answers:SetPoint("TOPRIGHT", 0, -82)

	detail.counts = UI.Text(detail, "body", C.text, 300)
	detail.counts:SetPoint("TOPLEFT", 0, -120)
	detail.loot = UI.Text(detail, "small", C.dim, 264, "RIGHT")
	detail.loot:SetPoint("TOPRIGHT", 0, -121)

	detail.dkpTable = rosterTable(detail, {
		dkpColumn("DKP", 88, "now"),
		dkpColumn("Earned", 88, "earned"),
		dkpColumn("Spent", 88, "spent"),
	})
	detail.reserveTable = rosterTable(detail, { reserveColumn })

	local bar = CreateFrame("Frame", nil, detail)
	bar:SetPoint("BOTTOMLEFT")
	bar:SetSize(DETAIL_W, 26)
	detail.bar = bar
	local x = 0
	local function add(name, label, width, onClick, style)
		bar[name] = UI.Button(bar, label, width, onClick, style)
		bar[name]:SetPoint("LEFT", x, 0)
		x = x + width + 5
	end
	add("loot", "", 120, function()
		if ns.UsesDKP() then
			ns.Dialogs.Award({ raidID = selected, amount = ns.Setting("onTime"), reason = "On time", target = IsInRaid() and "group" or "raid" })
		else
			importReserves()
		end
	end, "primary")
	add("invite", "Invite", 66, function()
		Raids.InviteAll(selected)
	end)
	add("add", "Add player", 84, addPlayer)
	add("announce", "Announce", 80, announce)
	add("edit", "Edit", 54, function()
		ns.EditRaid(selected)
	end)
	add("lock", "", 66, function()
		local raid = Raids.Get(selected)
		if raid then
			changeState(raid.state == "open" and "locked" or "open")
		end
	end)
	add("cancel", "", 66, cancelOrDelete, "danger")
	UI.Tooltip(bar.invite, "Invite everyone signed up", "Sends invites to online players and turns the party into a raid.")
	UI.Tooltip(bar.announce, "Post to guild chat", "Posts the raid, its start time and how many have signed up.")
	return detail
end

local function drawDetail(detail, raid)
	local officer, dkp = ns.IsOfficer(), ns.UsesDKP()
	detail.title:SetText(raid.title)
	local started = raid.t < GetServerTime()
	if raid.state == "cancelled" then
		detail.state:SetText("Cancelled")
		detail.state:SetTextColor(unpack(C.bad))
	elseif raid.state == "locked" then
		detail.state:SetText("Sign-ups closed")
		detail.state:SetTextColor(unpack(C.warn))
	else
		detail.state:SetText(started and "Started" or "Sign-ups open")
		detail.state:SetTextColor(unpack(started and C.dim or C.good))
	end
	detail.info:SetText(("%s, %s"):format(date("%a %d %b, %H:%M", raid.t), Raids.Instance(raid.inst).name))
	detail.note:SetText(raid.note ~= "" and raid.note or "Created by " .. raid.by)
	detail.link:SetShown(not dkp and raid.url ~= "")
	local running = ns.Bidding.View() ~= nil
	detail.bidding:SetShown(dkp and (officer or running))
	detail.bidding:SetLabel(running and "Show bidding" or "Start bidding")

	local mine = Raids.MySignup(raid.id)
	if mine then
		myRole = mine.r
	end
	detail.roles:Refresh()
	detail.answers:Refresh()
	for _, group in ipairs({ detail.roles, detail.answers }) do
		for _, button in ipairs(group.buttons) do
			button:SetActive(raid.state == "open")
		end
	end

	local count = Raids.Count(raid.id)
	local function part(have, want, label)
		local color = want and have < want and "ffebab4d" or "ffe6e6de"
		return ("|c%s%d%s|r %s"):format(color, have, want and "/" .. want or "", label)
	end
	detail.counts:SetText(part(count.T, raid.tanks, "tanks") .. "   " .. part(count.H, raid.healers, "healers") .. "   "
		.. part(count.D, nil, "damage") .. "   " .. part(count.total, raid.size, "total"))

	local rows = buildRows(raid)
	detail.dkpTable:SetShown(dkp)
	detail.reserveTable:SetShown(not dkp)
	if dkp then
		detail.loot:SetText("Loot by DKP")
		detail.dkpTable:SetData(rows)
	else
		local index = SoftRes.Index(raid.id)
		if index then
			local missing = #index.unmatched
			detail.loot:SetText(("Reserves imported %s%s"):format(ns.Ago(index.record.rev), missing > 0 and (", %d not matched"):format(missing) or ""))
		else
			detail.loot:SetText("No soft reserves imported yet")
		end
		detail.reserveTable:SetData(rows)
	end

	detail.bar:SetShown(officer)
	detail.bar.loot:SetLabel(dkp and "Award DKP" or "Import softres.it")
	detail.bar.lock:SetLabel(raid.state == "open" and "Lock" or "Reopen")
	detail.bar.cancel:SetLabel(raid.state == "cancelled" and "Delete" or "Cancel")
end

ns.On("BIDDING", function()
	ns.Debounce("biddingButton", 0.2, ns.RefreshPage)
end)

ns.AddPage({
	id = "raids",
	label = "Raids",
	title = "Raids",
	create = function(frame)
		page = frame
		frame.new = UI.Button(frame, "New raid", LIST_W, function()
			ns.NewRaid()
		end, "primary")
		frame.new:SetPoint("TOPLEFT")
		local function raidList(height)
			return UI.Table(frame, {
				width = LIST_W,
				height = height,
				rowHeight = 42,
				empty = function()
					return ns.IsOfficer() and "No raids yet. Create the first one." or "No raids yet."
				end,
				columns = {
					{
						title = "Upcoming first",
						width = LIST_W - 20,
						create = function(row, width)
							local cell = CreateFrame("Frame", nil, row)
							cell:SetSize(width, 42)
							cell.bar = cell:CreateTexture(nil, "ARTWORK")
							cell.bar:SetSize(3, 30)
							cell.bar:SetPoint("LEFT")
							cell.title = UI.Text(cell, "body", C.text, width - 24)
							cell.title:SetPoint("TOPLEFT", 10, -6)
							cell.date = UI.Text(cell, "small", C.dim, width - 14)
							cell.date:SetPoint("BOTTOMLEFT", 10, 6)
							cell.dot = cell:CreateTexture(nil, "ARTWORK")
							cell.dot:SetSize(6, 6)
							cell.dot:SetPoint("TOPRIGHT", -2, -10)
							return cell
						end,
						draw = function(cell, raid)
							local past = raid.t + 8 * 3600 < GetServerTime() or raid.state == "cancelled"
							cell.title:SetText(raid.title)
							cell.title:SetTextColor(unpack(past and C.dim or C.text))
							cell.date:SetText(raid.state == "cancelled" and "Cancelled" or ("%s   %d/%d"):format(date("%a %d %b, %H:%M", raid.t), Raids.Count(raid.id).total, raid.size))
							local color = Raids.Instance(raid.inst).color
							cell.bar:SetColorTexture(color[1], color[2], color[3], past and 0.4 or 1)
							local mine = Raids.MySignup(raid.id)
							cell.dot:SetShown(mine ~= nil)
							if mine then
								cell.dot:SetColorTexture(unpack(UI.STATUS_COLOR[mine.s]))
							end
						end,
					},
				},
				isMarked = function(raid)
					return raid.id == selected
				end,
				onClick = function(raid)
					ns.OpenRaid(raid.id)
				end,
			})
		end
		-- Officers have the "New raid" button above the list, members get the full height.
		frame.officerList = raidList(UI.PAGE_HEIGHT - 34)
		frame.officerList:SetPoint("BOTTOMLEFT")
		frame.memberList = raidList(UI.PAGE_HEIGHT)
		frame.memberList:SetPoint("BOTTOMLEFT")
		frame.detail = createDetail(frame)
		frame.hint = UI.Paragraph(frame, 300, C.dim, "body")
		frame.hint:SetPoint("CENTER", (LIST_W + 12) / 2, 0)
		frame.hint:SetJustifyH("CENTER")
	end,
	refresh = function(frame)
		local officer, now = ns.IsOfficer(), GetServerTime()
		local upcoming, past = {}, {}
		for _, raid in ipairs(Raids.List()) do
			if raid.t + 8 * 3600 >= now then
				upcoming[#upcoming + 1] = raid
			else
				table.insert(past, 1, raid)
			end
		end
		for _, raid in ipairs(past) do
			upcoming[#upcoming + 1] = raid
		end
		if not Raids.Get(selected) then
			selected = upcoming[1] and upcoming[1].id
		end
		frame.new:SetShown(officer)
		frame.officerList:SetShown(officer)
		frame.memberList:SetShown(not officer)
		local list = officer and frame.officerList or frame.memberList
		list:SetData(upcoming, true)

		local editing = frame.form ~= nil and frame.form:IsShown()
		local raid = Raids.Get(selected)
		frame.detail:SetShown(raid ~= nil and not editing)
		frame.hint:SetShown(raid == nil and not editing)
		frame.hint:SetText(officer and "Create a raid and your guild can sign up for it here." or "When an officer schedules a raid, you can sign up for it here.")
		if raid and not editing then
			drawDetail(frame.detail, raid)
		end
	end,
})

function ns.SelectRaid(id)
	selected = id
end

function ns.RaidsPage()
	return page
end
