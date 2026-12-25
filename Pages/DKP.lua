-- The DKP log: every award, charge, decay and import, with undo for officers.
local _, ns = ...

local UI, C = ns.UI, ns.UI.Color
local DKP, Roster = ns.DKP, ns.Roster

local filter -- member key, or nil for everyone

function ns.ShowHistory(key)
	if not ns.UsesDKP() then
		return
	end
	filter = key
	ns.OpenPage("dkp")
end

local function signed(amount)
	return amount > 0 and "+" .. amount or tostring(amount)
end

local function affected(entry)
	local names = {}
	if entry.m then
		for _, key in ipairs(entry.m) do
			names[#names + 1] = (Roster.Name(key))
		end
	else
		for key, amount in pairs(entry.d) do
			names[#names + 1] = Roster.Name(key) .. " " .. signed(amount)
		end
	end
	table.sort(names)
	return names
end

local function confirmDecay()
	local percent = ns.Setting("decay") or 0
	if percent <= 0 then
		ns.Print("Set a decay percentage in Settings first.")
		return
	end
	ns.Dialogs.Confirm(("Decay everyone's DKP by %d%%?"):format(percent), "Every positive balance shrinks by this much. You can undo it from the log.",
		"Apply decay", function()
			if not DKP.Decay(percent) then
				ns.Print("Nobody has DKP to decay.")
			end
		end)
end

local function importBalances()
	ns.Dialogs.Paste({
		title = "Import DKP",
		help = "Paste one member per line as Name, DKP. This is what most DKP addons and spreadsheets export. "
			.. "Each listed member is set to that balance; everyone else stays as they are.",
		label = "Import balances",
		check = function(text)
			local changes, matched, unknown = DKP.ParseImport(text)
			if matched == 0 then
				return nil, "No guild members found in this text."
			end
			local count = 0
			for _ in pairs(changes) do
				count = count + 1
			end
			local message = ("%d members found, %d balances will change."):format(matched, count)
			if #unknown > 0 then
				local names = table.concat(unknown, ", ", 1, math.min(5, #unknown))
				message = ("%s Not in the guild: %s%s."):format(message, names, #unknown > 5 and (" and %d more"):format(#unknown - 5) or "")
			end
			if count == 0 then
				return nil, message
			end
			return changes, message
		end,
		onAccept = function(changes)
			DKP.Import(changes)
		end,
	})
end

ns.AddPage({
	id = "dkp",
	label = "DKP log",
	title = "DKP log",
	available = ns.UsesDKP,
	create = function(frame)
		frame.who = UI.Text(frame, "body", C.text, 230)
		frame.who:SetPoint("TOPLEFT", 0, -6)
		frame.all = UI.Button(frame, "Show everyone", 116, function()
			filter = nil
			ns.RefreshPage()
		end)
		frame.all:SetPoint("TOPLEFT", 236, 0)
		frame.export = UI.Button(frame, "Export", 74, function()
			ns.Dialogs.Copy("Export DKP", "Press Ctrl+C to copy, then paste it into a spreadsheet.", DKP.Export())
		end)
		frame.export:SetPoint("TOPRIGHT")
		frame.import = UI.Button(frame, "Import", 74, importBalances)
		frame.import:SetPoint("RIGHT", frame.export, "LEFT", -6, 0)
		frame.decay = UI.Button(frame, "", 100, confirmDecay)
		frame.decay:SetPoint("RIGHT", frame.import, "LEFT", -6, 0)
		frame.award = UI.Button(frame, "Award DKP", 110, function()
			ns.Dialogs.Award({ keys = filter and { filter } or nil, target = filter and "chosen" or "group" })
		end, "primary")
		frame.award:SetPoint("RIGHT", frame.decay, "LEFT", -6, 0)

		frame.table = UI.Table(frame, {
			width = UI.PAGE_WIDTH,
			height = UI.PAGE_HEIGHT - 36,
			empty = "No DKP has been awarded yet.",
			columns = {
				{
					title = "When",
					width = 120,
					draw = function(cell, item)
						cell:SetText(date("%d %b %Y, %H:%M", item.entry.t))
						cell:SetTextColor(unpack(C.dim))
					end,
				},
				{
					title = "Change",
					width = 80,
					align = "RIGHT",
					draw = function(cell, item)
						local amount = item.amount
						cell:SetText(amount and signed(amount) or "varies")
						cell:SetTextColor(unpack(item.voided and C.dim or not amount and C.text or amount < 0 and C.bad or C.good))
					end,
				},
				{ title = "", width = 16, draw = function() end },
				{
					title = "Who",
					width = 170,
					draw = function(cell, item)
						local entry = item.entry
						if filter then
							UI.Name(cell, Roster.Name(filter))
						elseif item.count == 1 then
							UI.Name(cell, Roster.Name(entry.m and entry.m[1] or next(entry.d)))
						else
							cell:SetText(("%d players"):format(item.count))
							cell:SetTextColor(unpack(C.text))
						end
					end,
				},
				{
					title = "Reason",
					width = 270,
					draw = function(cell, item)
						local entry = item.entry
						if entry.item and not item.voided then
							local _, r, g, b = UI.ItemName(entry.item)
							cell:SetText(entry.r)
							cell:SetTextColor(r, g, b)
							return
						end
						cell:SetText((item.voided and "Undone: " or "") .. entry.r)
						cell:SetTextColor(unpack(item.voided and C.dim or C.text))
					end,
				},
				{
					title = "Officer",
					width = 130,
					draw = function(cell, item)
						cell:SetText(item.entry.by)
						cell:SetTextColor(unpack(C.dim))
					end,
				},
			},
			onEnter = function(row, item)
				local entry = item.entry
				if entry.item then
					GameTooltip:SetOwner(row, "ANCHOR_TOPLEFT")
					GameTooltip:SetHyperlink("item:" .. entry.item)
					GameTooltip:Show()
					return
				end
				GameTooltip:SetOwner(row, "ANCHOR_TOPLEFT")
				GameTooltip:SetText(entry.r ~= "" and entry.r or "DKP", 1, 1, 1)
				GameTooltip:AddLine(table.concat(affected(entry), ", "), 0.8, 0.8, 0.8, true)
				if ns.IsOfficer() and not item.voided then
					GameTooltip:AddLine("Right-click to undo", 0.6, 0.62, 0.67)
				end
				GameTooltip:Show()
			end,
			onClick = function(item, mouse, row)
				if mouse ~= "RightButton" or not ns.IsOfficer() or item.voided then
					return
				end
				MenuUtil.CreateContextMenu(row, function(_, root)
					root:CreateTitle(item.entry.r)
					root:CreateButton("Undo this entry", function()
						ns.Dialogs.Confirm("Undo this entry?", ("%s, %d players. Their balances go back to what they would be without it."):format(item.entry.r, item.count),
							"Undo entry", function()
								DKP.Undo(item.id)
							end)
					end)
				end)
			end,
		})
		frame.table:SetPoint("BOTTOMLEFT")
	end,
	refresh = function(frame)
		if filter then
			frame.who:SetText(("%s: %d DKP"):format(Roster.Name(filter), DKP.Balance(filter)))
		else
			frame.who:SetText("All members")
		end
		frame.all:SetShown(filter ~= nil)
		local officer = ns.IsOfficer()
		for _, name in ipairs({ "award", "decay", "import" }) do
			frame[name]:SetShown(officer)
		end
		frame.decay:SetLabel(("Decay %d%%"):format(ns.Setting("decay") or 0))
		frame.table:SetData(DKP.History(filter), true)
	end,
})
