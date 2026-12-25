-- Pop-up dialogs: confirm, paste, copy, award DKP, charge DKP.
local _, ns = ...

local UI, C = ns.UI, ns.UI.Color
local Dialogs = {}
ns.Dialogs = Dialogs

local count = 0
local function newDialog(width, height)
	count = count + 1
	local name = "GuildwrightDialog" .. count
	local dialog = CreateFrame("Frame", name, UIParent)
	dialog:SetSize(width, height)
	dialog:SetPoint("CENTER", 0, 60)
	dialog:SetFrameStrata("DIALOG")
	dialog:SetToplevel(true)
	dialog:EnableMouse(true)
	dialog:SetMovable(true)
	dialog:SetClampedToScreen(true)
	dialog:RegisterForDrag("LeftButton")
	dialog:SetScript("OnDragStart", dialog.StartMoving)
	dialog:SetScript("OnDragStop", dialog.StopMovingOrSizing)
	UI.Fill(dialog, C.window)
	UI.Border(dialog, C.gold)
	dialog.title = UI.Text(dialog, "title", C.gold, width - 40)
	dialog.title:SetPoint("TOPLEFT", 20, -18)
	dialog.cancel = UI.Button(dialog, "Cancel", 90, function()
		dialog:Hide()
	end)
	dialog.cancel:SetPoint("BOTTOMRIGHT", -20, 18)
	tinsert(UISpecialFrames, name) -- Escape closes it
	dialog:Hide()
	return dialog
end

-- ---------------------------------------------------------------- confirm

local confirm
function Dialogs.Confirm(title, text, label, onConfirm)
	if not confirm then
		confirm = newDialog(420, 170)
		confirm.text = UI.Paragraph(confirm, 380, C.text, "body")
		confirm.text:SetPoint("TOPLEFT", 20, -48)
		confirm.ok = UI.Button(confirm, "", 160, function()
			confirm:Hide()
			confirm.action()
		end, "danger")
		confirm.ok:SetPoint("RIGHT", confirm.cancel, "LEFT", -8, 0)
	end
	confirm.title:SetText(title)
	confirm.text:SetText(text)
	confirm.ok:SetLabel(label)
	confirm.action = onConfirm
	confirm:Show()
end

-- ---------------------------------------------------------------- paste and copy

local paste
-- check(text) returns a parsed value and a summary, or nil and a problem.
function Dialogs.Paste(options)
	if not paste then
		paste = newDialog(560, 400)
		paste.help = UI.Paragraph(paste, 520, C.text, "body")
		paste.help:SetPoint("TOPLEFT", 20, -48)
		paste.area = UI.TextArea(paste, 520, 180)
		paste.area:SetPoint("TOPLEFT", 20, -112)
		paste.status = UI.Paragraph(paste, 520, C.dim, "body")
		paste.status:SetPoint("TOPLEFT", 20, -302)
		paste.ok = UI.Button(paste, "", 160, function()
			if paste.parsed then
				paste:Hide()
				paste.options.onAccept(paste.parsed)
			end
		end, "primary")
		paste.ok:SetPoint("RIGHT", paste.cancel, "LEFT", -8, 0)
		paste.Check = function()
			local text = strtrim(paste.area.edit:GetText())
			if text == "" then
				paste.parsed = nil
				paste.status:SetText("")
			else
				local parsed, message = paste.options.check(text)
				paste.parsed = parsed
				paste.status:SetText(message)
				paste.status:SetTextColor(unpack(parsed and C.good or C.bad))
			end
			paste.ok:SetActive(paste.parsed ~= nil)
		end
		-- A paste arrives letter by letter, so wait for it to finish before reading it.
		paste.area.edit:SetScript("OnTextChanged", function()
			ns.Debounce("paste", 0.3, paste.Check)
		end)
	end
	paste.options = options
	paste.parsed = nil
	paste.title:SetText(options.title)
	paste.help:SetText(options.help)
	paste.ok:SetLabel(options.label)
	paste.area.edit:SetText("")
	paste.status:SetText("")
	paste.ok:SetActive(false)
	paste:Show()
	paste.area.edit:SetFocus()
end

local copy
function Dialogs.Copy(title, help, text)
	if not copy then
		copy = newDialog(560, 400)
		copy.help = UI.Paragraph(copy, 520, C.text, "body")
		copy.help:SetPoint("TOPLEFT", 20, -48)
		copy.area = UI.TextArea(copy, 520, 250)
		copy.area:SetPoint("TOPLEFT", 20, -78)
		copy.cancel:SetLabel("Close")
	end
	copy.title:SetText(title)
	copy.help:SetText(help)
	copy.area.edit:SetText(text)
	copy:Show()
	copy.area.edit:SetFocus()
	copy.area.edit:HighlightText()
end

-- ---------------------------------------------------------------- award DKP

local award
-- options: raidID, keys (chosen members), target ("group", "raid" or "chosen"), amount, reason
function Dialogs.Award(options)
	if not ns.IsOfficer() or not ns.UsesDKP() then
		return
	end
	if not award then
		award = newDialog(460, 280)
		award.title:SetText("Award DKP")
		award.targets = UI.Dropdown(award, 420, function()
			return award.choices
		end, function()
			return award.target
		end, function(value)
			award.target = value
			award.Update()
		end)
		award.targets:SetPoint("TOPLEFT", 20, -68)
		UI.Label(award, "Who", award.targets)
		award.amount = UI.Input(award, 90, {
			max = 7,
			onChange = function()
				award.Update()
			end,
		})
		award.amount:SetPoint("TOPLEFT", 20, -122)
		UI.Label(award, "DKP each", award.amount)
		award.reason = UI.Input(award, 322, { max = 100, hint = "Shown in the DKP log" })
		award.reason:SetPoint("LEFT", award.amount, "RIGHT", 8, 0)
		UI.Label(award, "Reason", award.reason)
		award.presets = {}
		for index, preset in ipairs({ { "onTime", "On time" }, { "boss", "Boss kill" }, { "finish", "Raid finished" } }) do
			award.presets[index] = UI.Button(award, "", 134, function()
				award.amount:SetText(tostring(ns.Setting(preset[1]) or 0))
				award.reason:SetText(preset[2])
			end)
			award.presets[index]:SetPoint("TOPLEFT", 20 + (index - 1) * 143, -160)
			award.presets[index].preset = preset
		end
		award.note = UI.Paragraph(award, 420, C.dim)
		award.note:SetPoint("TOPLEFT", 20, -198)
		award.ok = UI.Button(award, "", 240, function()
			local choice = award.keys[award.target]
			local reason = strtrim(award.reason:GetText())
			if ns.DKP.Award(choice, tonumber(award.amount:GetText()), reason ~= "" and reason or "DKP award") then
				award:Hide()
			end
		end, "primary")
		award.ok:SetPoint("RIGHT", award.cancel, "LEFT", -8, 0)
		award.Update = function()
			local keys = award.keys[award.target] or {}
			local amount = ns.ToInt(award.amount:GetText())
			local valid = amount and amount ~= 0 and #keys > 0
			award.ok:SetActive(valid)
			if not valid then
				award.ok:SetLabel("Award DKP")
			elseif amount > 0 then
				award.ok:SetLabel(("Give %d DKP to %d players"):format(amount, #keys))
			else
				award.ok:SetLabel(("Take %d DKP from %d players"):format(-amount, #keys))
			end
			local strangers = (award.target == "group" or award.target == "bench") and award.strangers or 0
			award.note:SetText(strangers > 0 and ("%d players in the group aren't guild members and won't get DKP."):format(strangers)
				or "A negative number takes DKP away.")
		end
	end
	local group, strangers = ns.Roster.InGroup()
	award.strangers = strangers
	award.keys = { group = group, chosen = options.keys }
	award.choices = {}
	if options.keys then
		local label = #options.keys == 1 and ns.Roster.Name(options.keys[1]) or ("%d chosen members"):format(#options.keys)
		tinsert(award.choices, { "chosen", label })
	end
	tinsert(award.choices, { "group", ("Guild members in my group (%d)"):format(#group) })
	-- Many guilds pay the players they asked to wait outside.
	local running = not options.raidID and ns.Raids.Running()
	local bench = ns.Raids.Bench(options.raidID or (running and running.id))
	if #bench > 0 then
		local both, inGroup = {}, {}
		for _, key in ipairs(group) do
			both[#both + 1] = key
			inGroup[key] = true
		end
		for _, key in ipairs(bench) do
			if not inGroup[key] then
				both[#both + 1] = key
			end
		end
		award.keys.bench = both
		tinsert(award.choices, { "bench", ("My group and the bench (%d)"):format(#both) })
	end
	if options.raidID then
		local signed = {}
		for key, signup in pairs(ns.Raids.Signups(options.raidID)) do
			if not signup.x and signup.s == "in" then
				signed[#signed + 1] = key
			end
		end
		award.keys.raid = signed
		tinsert(award.choices, { "raid", ("Everyone signed up (%d)"):format(#signed) })
	end
	award.target = options.target or "group"
	for _, button in ipairs(award.presets) do
		button:SetLabel(("%s (%d)"):format(button.preset[2], ns.Setting(button.preset[1]) or 0))
	end
	award.amount:SetText(options.amount and tostring(options.amount) or "")
	award.reason:SetText(options.reason or "")
	award.targets:Refresh()
	award.Update()
	award:Show()
end

-- Shift-clicking an item anywhere puts it in the box while the box has focus.
local function acceptLinks(input)
	hooksecurefunc("HandleModifiedItemClick", function(link)
		if input:IsVisible() and input:HasFocus() and link and not ns.IsSecret(link) and IsModifiedClick("CHATLINK") then
			input:SetText(link)
		end
	end)
end

-- ---------------------------------------------------------------- charge for an item

local charge
function Dialogs.Charge(key)
	if not ns.IsOfficer() or not ns.UsesDKP() then
		return
	end
	if not charge then
		charge = newDialog(460, 205)
		charge.item = UI.Input(charge, 322, {
			max = 400,
			hint = "Shift-click an item, or type its name",
		})
		charge.item:SetPoint("TOPLEFT", 20, -76)
		UI.Label(charge, "Item", charge.item)
		charge.cost = UI.Input(charge, 90, {
			numeric = true,
			max = 7,
			onChange = function()
				charge.Update()
			end,
		})
		charge.cost:SetPoint("LEFT", charge.item, "RIGHT", 8, 0)
		UI.Label(charge, "DKP", charge.cost)
		charge.note = UI.Paragraph(charge, 420, C.text, "body")
		charge.note:SetPoint("TOPLEFT", 20, -120)
		charge.ok = UI.Button(charge, "", 200, function()
			local text = charge.item:GetText()
			local itemID = tonumber(text:match("item:(%d+)"))
			local name = text:match("%[(.-)%]") or ns.CleanText(text, 100)
			if ns.DKP.Spend(charge.key, tonumber(charge.cost:GetText()), itemID, name ~= "" and name or "Loot") then
				charge:Hide()
			end
		end, "primary")
		charge.ok:SetPoint("RIGHT", charge.cancel, "LEFT", -8, 0)
		charge.Update = function()
			local cost = ns.ToInt(charge.cost:GetText(), 1)
			local balance = ns.DKP.Balance(charge.key)
			charge.ok:SetActive(cost ~= nil)
			charge.ok:SetLabel(cost and ("Charge %d DKP"):format(cost) or "Charge DKP")
			charge.note:SetText(("Balance: %d%s"):format(balance, cost and (", %d after this"):format(balance - cost) or ""))
			charge.note:SetTextColor(unpack(cost and cost > balance and C.warn or C.text))
		end
		acceptLinks(charge.item)
	end
	charge.key = key
	charge.title:SetText("Charge " .. ns.Roster.Name(key))
	charge.item:SetText("")
	charge.cost:SetText("")
	charge.Update()
	charge:Show()
	charge.item:SetFocus()
end

-- ---------------------------------------------------------------- start bidding

local bidding
function Dialogs.StartBidding(link)
	if not ns.IsOfficer() or not ns.UsesDKP() then
		return
	end
	if not bidding then
		bidding = newDialog(460, 230)
		bidding.title:SetText("Start bidding")
		bidding.item = UI.Input(bidding, 420, {
			max = 400,
			hint = "Shift-click an item",
			onChange = function()
				bidding.Update()
			end,
		})
		bidding.item:SetPoint("TOPLEFT", 20, -68)
		UI.Label(bidding, "Item", bidding.item)
		acceptLinks(bidding.item)
		local function number(x, label)
			local input = UI.Input(bidding, 90, {
				numeric = true,
				max = 6,
				center = true,
				onChange = function()
					bidding.Update()
				end,
			})
			input:SetPoint("TOPLEFT", x, -122)
			UI.Label(bidding, label, input)
			return input
		end
		bidding.lowest = number(20, "Lowest bid")
		bidding.seconds = number(118, "Seconds")
		bidding.note = UI.Paragraph(bidding, 214, C.dim)
		bidding.note:SetPoint("TOPLEFT", 226, -122)
		bidding.ok = UI.Button(bidding, "Start bidding", 160, function()
			local started, problem = ns.Bidding.Start(bidding.item:GetText(), tonumber(bidding.lowest:GetText()), tonumber(bidding.seconds:GetText()))
			if started then
				bidding:Hide()
			else
				bidding.note:SetText(problem)
				bidding.note:SetTextColor(unpack(C.warn))
			end
		end, "primary")
		bidding.ok:SetPoint("RIGHT", bidding.cancel, "LEFT", -8, 0)
		bidding.Update = function()
			local seconds = ns.ToInt(bidding.seconds:GetText(), 10, 600)
			local ready = bidding.item:GetText():match("item:%d") and ns.ToInt(bidding.lowest:GetText(), 1) and seconds
			bidding.ok:SetActive(ready and true or false)
			bidding.note:SetTextColor(unpack(C.dim))
			bidding.note:SetText(not seconds and "Bidding can last 10 to 600 seconds."
				or IsInGroup() and "A late bid adds time, so nobody wins in the last second." or "You're not in a group, so only you will see this.")
		end
	end
	bidding.item:SetText(link or "")
	bidding.lowest:SetText(tostring(ns.Setting("minBid")))
	bidding.seconds:SetText(tostring(ns.Setting("bidTime")))
	bidding.Update()
	bidding:Show()
	bidding.item:SetFocus()
end

-- The guild can switch to soft reserves while a DKP dialog is open.
ns.On("CHANGED", function()
	if ns.UsesDKP() then
		return
	end
	if award then
		award:Hide()
	end
	if charge then
		charge:Hide()
	end
	if bidding then
		bidding:Hide()
	end
end)
