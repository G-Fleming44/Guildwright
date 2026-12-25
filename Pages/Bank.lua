-- Guild bank contents as of the last visit, readable from anywhere.
local _, ns = ...

local UI, C = ns.UI, ns.UI.Color
local Bank = ns.Bank

local SLOT, GAP = 44, 4
local selected, search = nil, ""

local function matches(item)
	if search == "" then
		return true
	end
	local name = C_Item.GetItemNameByID(item.id)
	return name ~= nil and name:lower():find(search, 1, true) ~= nil
end

ns.AddPage({
	id = "bank",
	label = "Guild bank",
	title = "Guild bank",
	create = function(frame)
		frame.tabs = {}
		for index = 1, 8 do
			local tab = UI.Button(frame, "", 97, function(self)
				selected = self.tab
				ns.RefreshPage()
			end)
			tab:SetPoint("TOPLEFT", (index - 1) * 101, 0)
			frame.tabs[index] = tab
		end
		frame.search = UI.Input(frame, 240, {
			hint = "Search all tabs",
			onChange = function(text, byUser)
				search = strtrim(text):lower()
				if byUser then
					ns.RefreshPage()
				end
			end,
		})
		frame.search:SetPoint("TOPLEFT", 0, -38)
		frame.money = UI.Text(frame, "body", C.text, 300, "RIGHT")
		frame.money:SetPoint("TOPRIGHT", -4, -44)

		local grid = CreateFrame("Frame", nil, frame)
		grid:SetPoint("TOPLEFT", 0, -76)
		grid:SetSize(Bank.COLUMNS * (SLOT + GAP) - GAP, Bank.SLOTS / Bank.COLUMNS * (SLOT + GAP) - GAP)
		frame.grid = grid
		frame.slots = {}
		-- The bank fills top to bottom, seven slots per column, like Blizzard's own window.
		local rowsPerColumn = Bank.SLOTS / Bank.COLUMNS
		for index = 1, Bank.SLOTS do
			local slot = UI.ItemButton(grid, SLOT)
			UI.Fill(slot, C.panel)
			local column, row = math.floor((index - 1) / rowsPerColumn), (index - 1) % rowsPerColumn
			slot:SetPoint("TOPLEFT", column * (SLOT + GAP), -row * (SLOT + GAP))
			frame.slots[index] = slot
		end
		frame.info = UI.Text(frame, "small", C.dim, 420)
		frame.info:SetPoint("TOPLEFT", 0, -424)
		frame.share = UI.Check(frame, "Share this tab with the whole guild", function()
			return selected and Bank.IsShared(selected)
		end, function(value)
			local tabs = {}
			for tab, shared in pairs(ns.Setting("bankTabs")) do
				tabs[tab] = shared
			end
			tabs[selected] = value or nil
			ns.Comm.SaveSetting("bankTabs", tabs)
			if value then
				Bank.ShareTabs()
			end
		end, 300)
		frame.share:SetPoint("TOPLEFT", 0, -446)
		frame.shareNote = UI.Paragraph(frame, 600)
		frame.shareNote:SetPoint("TOPLEFT", 24, -470)
		frame.shareNote:SetText("Members with the addon will see this tab's contents, even if their rank can't open it at the bank. "
			.. "It updates each time an officer visits the bank.")
		frame.none = UI.Paragraph(frame, 420, C.dim, "body")
		frame.none:SetPoint("CENTER", 0, 20)
		frame.none:SetJustifyH("CENTER")
	end,
	refresh = function(frame)
		local bank = ns.guild.bank
		local shown = {}
		for tab in pairs(bank and bank.tabs or {}) do
			shown[#shown + 1] = tab
		end
		table.sort(shown)
		local has = #shown > 0
		if has and not (selected and bank.tabs[selected]) then
			selected = shown[1]
		end
		for index, button in ipairs(frame.tabs) do
			local tab = shown[index]
			button.tab = tab
			button:SetShown(tab ~= nil)
			if tab then
				local found = 0
				if search ~= "" then
					for _, item in pairs(bank.tabs[tab].items) do
						found = found + (matches(item) and 1 or 0)
					end
				end
				button:SetLabel(bank.tabs[tab].name .. (found > 0 and (" (%d)"):format(found) or ""))
				button:SetSelected(tab == selected)
			end
		end
		for _, name in ipairs({ "search", "money", "grid", "info" }) do
			frame[name]:SetShown(has)
		end
		local officer = has and ns.IsOfficer()
		frame.share:SetShown(officer)
		frame.shareNote:SetShown(officer)
		frame.none:SetShown(not has)
		frame.none:SetText(ns.IsOfficer() and "Open the guild bank once and its contents will be saved here. You can then choose which tabs the guild sees."
			or "Nothing here yet. Open the guild bank to save what you can see, or ask an officer to share it.")
		if not has then
			return
		end
		local tab = bank.tabs[selected]
		for index, slot in ipairs(frame.slots) do
			local item = tab.items[index]
			if item then
				slot:SetItem(item.id, item.link, item.count)
				slot:SetAlpha(matches(item) and 1 or 0.2)
			else
				slot:SetItem(nil)
				slot:SetAlpha(1)
			end
		end
		frame.money:SetText(bank.money and GetMoneyString(bank.money, true) or "")
		frame.info:SetText(("Seen %s by %s"):format(ns.Ago(tab.t), tab.by))
		frame.share:Refresh()
	end,
})
