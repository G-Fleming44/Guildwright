-- Guild member list with everyone's DKP.
local _, ns = ...

local UI, C = ns.UI, ns.UI.Color
local Roster, DKP, Attendance = ns.Roster, ns.DKP, ns.Attendance

local search, onlineOnly = "", false
local chosen = {}

local function chosenKeys()
	local keys = {}
	for key in pairs(chosen) do
		if Roster.byKey[key] then
			keys[#keys + 1] = key
		end
	end
	return keys
end

local function canContact(member)
	return member.online and member.key ~= ns.playerGUID
end

local function memberMenu(row, member)
	local dkp = ns.UsesDKP()
	MenuUtil.CreateContextMenu(row, function(_, root)
		root:CreateTitle(member.name)
		if dkp then
			root:CreateButton("DKP history", function()
				ns.ShowHistory(member.key)
			end)
		else
			root:CreateButton("Loot history", function()
				ns.ShowLoot(member.key)
			end)
		end
		if canContact(member) then
			root:CreateButton("Whisper", function()
				ChatFrameUtil.SendTell(ns.TargetName(member.name))
			end)
			root:CreateButton("Invite to group", function()
				C_PartyInfo.InviteUnit(ns.TargetName(member.name))
			end)
		end
		if dkp and ns.IsOfficer() then
			root:CreateDivider()
			root:CreateButton("Award DKP", function()
				ns.Dialogs.Award({ keys = { member.key }, target = "chosen" })
			end)
			root:CreateButton("Charge DKP for an item", function()
				ns.Dialogs.Charge(member.key)
			end)
		end
	end)
end

local function lastSeen(member)
	if member.online then
		return member.zone ~= "" and member.zone or "Online"
	end
	local hours = member.offlineHours
	if hours < 1 then
		return "Less than an hour ago"
	elseif hours < 48 then
		return ("%d hours ago"):format(hours)
	end
	return ("%d days ago"):format(math.floor(hours / 24))
end

local function plain(title, width, field, color)
	return {
		title = title,
		width = width,
		value = function(member)
			return member[field]
		end,
		draw = function(cell, member)
			cell:SetText(member[field])
			cell:SetTextColor(unpack(member.online and color or C.dim))
		end,
	}
end

local function points(title, width, field)
	return {
		title = title,
		width = width,
		align = "RIGHT",
		descending = true,
		value = function(member)
			return DKP.Get(member.key)[field]
		end,
		draw = function(cell, member)
			local value = DKP.Get(member.key)[field]
			cell:SetText(value)
			cell:SetTextColor(unpack(field ~= "now" and C.dim or value < 0 and C.bad or C.gold))
		end,
	}
end

local NOTE_WIDTH, POINTS_WIDTH = 98, 180

local raidsColumn = {
	title = "Raids",
	width = 50,
	align = "RIGHT",
	descending = true,
	value = function(member)
		return (Attendance.Get(member.key))
	end,
	draw = function(cell, member)
		local attended, nights = Attendance.Get(member.key)
		cell:SetText(nights > 0 and ("%d/%d"):format(attended, nights) or "")
		cell:SetTextColor(unpack(member.online and C.text or C.dim))
	end,
}

local function memberTable(frame, dkp)
	local columns = {
		{
			title = "Name",
			width = 160,
			value = function(member)
				return member.name
			end,
			draw = function(cell, member)
				UI.Name(cell, member.name, member.class)
				cell:SetAlpha(member.online and 1 or 0.55)
			end,
		},
		plain("Level", 46, "level", C.text),
		plain("Rank", 106, "rank", C.text),
		{
			title = "Zone or last seen",
			width = 148,
			value = function(member)
				return member.online and -1 or member.offlineHours
			end,
			draw = function(cell, member)
				cell:SetText(lastSeen(member))
				cell:SetTextColor(unpack(member.online and C.good or C.dim))
			end,
		},
		plain("Note", dkp and NOTE_WIDTH or NOTE_WIDTH + POINTS_WIDTH, "note", C.dim),
		raidsColumn,
	}
	if dkp then
		tinsert(columns, points("DKP", 62, "now"))
		tinsert(columns, points("Earned", 62, "earned"))
		tinsert(columns, points("Spent", 56, "spent"))
	end
	local list = UI.Table(frame, {
		width = UI.PAGE_WIDTH,
		height = UI.PAGE_HEIGHT - 36,
		empty = "No members match.",
		sort = 1,
		columns = columns,
		tie = function(a, b)
			return a.name < b.name
		end,
		isMarked = function(member)
			return dkp and chosen[member.key] == true
		end,
		onClick = function(member, mouse, row)
			if mouse == "RightButton" then
				memberMenu(row, member)
			elseif not dkp then
				return -- members are only chosen to award DKP
			elseif ns.IsOfficer() then
				chosen[member.key] = not chosen[member.key] or nil
				ns.RefreshPage()
			else
				ns.ShowHistory(member.key)
			end
		end,
		onEnter = function(row, member)
			GameTooltip:SetOwner(row, "ANCHOR_TOPLEFT")
			GameTooltip:SetText(member.name, ns.ClassColor(member.class))
			if member.note ~= "" then
				GameTooltip:AddLine(member.note, 0.9, 0.9, 0.9, true)
			end
			local professions = ns.Professions.Text(member.key)
			if professions ~= "" then
				GameTooltip:AddLine(professions, 0.9, 0.9, 0.9, true)
			end
			local attended, nights = Attendance.Get(member.key)
			if nights > 0 then
				GameTooltip:AddLine(("Came to %d of %d raid nights in the last %d days"):format(attended, nights, Attendance.DAYS), 0.8, 0.8, 0.8, true)
			end
			local hint
			if dkp then
				hint = ns.IsOfficer() and "Click to choose, right-click for more" or "Click for DKP history, right-click for more"
			else
				hint = canContact(member) and "Right-click for loot, whisper or invite" or "Right-click for loot history"
			end
			if hint then
				GameTooltip:AddLine(hint, 0.6, 0.62, 0.67)
			end
			GameTooltip:Show()
		end,
	})
	list:SetPoint("BOTTOMLEFT")
	return list
end

ns.AddPage({
	id = "members",
	label = "Members",
	title = "Members",
	create = function(frame)
		frame.search = UI.Input(frame, 220, {
			hint = "Search name, note or profession",
			onChange = function(text, byUser)
				search = text:lower()
				if byUser then
					ns.RefreshPage()
				end
			end,
		})
		frame.search:SetPoint("TOPLEFT")
		frame.online = UI.Check(frame, "Online only", function()
			return onlineOnly
		end, function(value)
			onlineOnly = value
			ns.RefreshPage()
		end, 120)
		frame.online:SetPoint("LEFT", frame.search, "RIGHT", 14, 0)
		frame.count = UI.Text(frame, "small", C.dim, 160)
		frame.count:SetPoint("LEFT", frame.online, "RIGHT", 6, 0)
		frame.award = UI.Button(frame, "", 170, function()
			local keys = chosenKeys()
			ns.Dialogs.Award({ keys = #keys > 0 and keys or nil, target = #keys > 0 and "chosen" or "group" })
		end, "primary")
		frame.award:SetPoint("TOPRIGHT")
		frame.clear = UI.Button(frame, "Clear", 60, function()
			wipe(chosen)
			ns.RefreshPage()
		end)
		frame.clear:SetPoint("RIGHT", frame.award, "LEFT", -6, 0)

		frame.dkpTable = memberTable(frame, true)
		frame.plainTable = memberTable(frame, false)
	end,
	refresh = function(frame)
		local list, online = {}, 0
		for _, member in ipairs(Roster.list) do
			online = online + (member.online and 1 or 0)
			local text = (member.name .. " " .. member.rank .. " " .. member.note .. " " .. ns.Professions.Text(member.key)):lower()
			if (not onlineOnly or member.online) and (search == "" or text:find(search, 1, true)) then
				list[#list + 1] = member
			end
		end
		frame.online:Refresh()
		frame.count:SetText(("%d members, %d online"):format(#Roster.list, online))
		local officer, count = ns.IsOfficer(), #chosenKeys()
		local dkp = ns.UsesDKP()
		frame.award:SetShown(officer and dkp)
		frame.award:SetLabel(count > 0 and ("Award DKP to %d chosen"):format(count) or "Award DKP")
		frame.clear:SetShown(officer and dkp and count > 0)
		frame.dkpTable:SetShown(dkp)
		frame.plainTable:SetShown(not dkp)
		local shown = dkp and frame.dkpTable or frame.plainTable
		shown:SetData(list)
	end,
})
