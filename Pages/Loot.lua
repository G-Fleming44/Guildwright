-- The loot log: who got which epic. Soft reserve guilds see it where DKP guilds have the DKP log.
local _, ns = ...

local UI, C = ns.UI, ns.UI.Color
local Loot, Roster = ns.Loot, ns.Roster

local filter -- member key, or nil for everyone

function ns.ShowLoot(key)
	filter = key
	ns.OpenPage("loot")
end

local function itemLink(entry)
	return entry.s or "item:" .. entry.i
end

local function entryMenu(row, entry)
	MenuUtil.CreateContextMenu(row, function(_, root)
		root:CreateTitle((UI.ItemName(entry.i)))
		local owner = root:CreateButton("This went to...")
		owner:SetScrollMode(400)
		local choices = {}
		for _, member in ipairs(Roster.list) do
			if member.key ~= entry.m then
				choices[#choices + 1] = member
			end
		end
		table.sort(choices, function(a, b)
			return a.name < b.name
		end)
		for _, member in ipairs(choices) do
			owner:CreateButton(member.name, function()
				Loot.Change(entry.id, member.key)
			end)
		end
		root:CreateButton("Remove from the log", function()
			ns.Dialogs.Confirm("Remove this item?", ("%s, %s. It disappears from the log for the whole guild."):format(UI.ItemName(entry.i), (Roster.Name(entry.m))),
				"Remove item", function()
					Loot.Change(entry.id, nil, true)
				end)
		end)
	end)
end

ns.AddPage({
	id = "loot",
	label = "Loot log",
	title = "Loot log",
	available = function()
		return not ns.UsesDKP()
	end,
	create = function(frame)
		frame.who = UI.Text(frame, "body", C.text, 230)
		frame.who:SetPoint("TOPLEFT", 0, -6)
		frame.all = UI.Button(frame, "Show everyone", 116, function()
			filter = nil
			ns.RefreshPage()
		end)
		frame.all:SetPoint("TOPLEFT", 236, 0)
		frame.export = UI.Button(frame, "Export", 74, function()
			ns.Dialogs.Copy("Export loot", "Press Ctrl+C to copy, then paste it into a spreadsheet.", Loot.Export())
		end)
		frame.export:SetPoint("TOPRIGHT")

		frame.table = UI.Table(frame, {
			width = UI.PAGE_WIDTH,
			height = UI.PAGE_HEIGHT - 36,
			empty = "No loot yet. Epic items are added by themselves while an officer with the addon is in one of your scheduled raids.",
			columns = {
				{
					title = "When",
					width = 120,
					draw = function(cell, entry)
						cell:SetText(date("%d %b %Y, %H:%M", entry.t))
						cell:SetTextColor(unpack(C.dim))
					end,
				},
				{
					title = "Item",
					width = 230,
					draw = function(cell, entry)
						local name, r, g, b = UI.ItemName(entry.i)
						cell:SetText(name)
						cell:SetTextColor(r, g, b)
					end,
				},
				{
					title = "Who",
					width = 160,
					draw = function(cell, entry)
						UI.Name(cell, Roster.Name(entry.m))
					end,
				},
				{
					title = "Reserved",
					width = 80,
					draw = function(cell, entry)
						cell:SetText(entry.sr and "Yes" or "")
						cell:SetTextColor(unpack(C.gold))
					end,
				},
				{
					title = "Raid",
					width = 196,
					draw = function(cell, entry)
						cell:SetText(entry.r)
						cell:SetTextColor(unpack(C.dim))
					end,
				},
			},
			onEnter = function(row, entry)
				GameTooltip:SetOwner(row, "ANCHOR_TOPLEFT")
				GameTooltip:SetHyperlink(itemLink(entry))
				if ns.IsOfficer() then
					GameTooltip:AddLine("Right-click to correct", 0.6, 0.62, 0.67)
				end
				GameTooltip:Show()
			end,
			onClick = function(entry, mouse, row)
				if mouse == "RightButton" and ns.IsOfficer() then
					entryMenu(row, entry)
				end
			end,
		})
		frame.table:SetPoint("BOTTOMLEFT")
	end,
	refresh = function(frame)
		local list = Loot.List(filter)
		if filter then
			frame.who:SetText(("%s: %d %s"):format(Roster.Name(filter), #list, #list == 1 and "item" or "items"))
		else
			frame.who:SetText("All members")
		end
		frame.all:SetShown(filter ~= nil)
		frame.table:SetData(list, true)
	end,
})
