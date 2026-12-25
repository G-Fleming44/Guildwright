-- The bidding pop-up. Raiders see the item, the highest bid and a bid button; the auctioneer also
-- gets the list of bids and the buttons to end it and charge the winner.
local _, ns = ...

local UI, C = ns.UI, ns.UI.Color
local Bidding, Roster, DKP = ns.Bidding, ns.Roster, ns.DKP

local WIDTH, INNER = 360, 328
local SMALL, TALL, ROWS = 172, 340, 5

local panel
local hiddenFor -- id of the auction the player closed the window for

local function create()
	panel = CreateFrame("Frame", "GuildwrightBidWindow", UIParent)
	panel:SetSize(WIDTH, SMALL)
	local saved = ns.options.bidPosition
	if type(saved) == "table" then
		panel:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
	else
		panel:SetPoint("TOP", 0, -140)
	end
	panel:SetFrameStrata("HIGH")
	panel:SetToplevel(true)
	panel:SetClampedToScreen(true)
	panel:SetMovable(true)
	panel:EnableMouse(true)
	panel:RegisterForDrag("LeftButton")
	panel:SetScript("OnDragStart", panel.StartMoving)
	panel:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local point, _, relativePoint, x, y = self:GetPoint(1)
		ns.options.bidPosition = { point, relativePoint, x, y }
	end)
	UI.Fill(panel, C.window)
	UI.Border(panel, C.gold)

	local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", -4, -4)
	close:SetScript("OnClick", function()
		local view = Bidding.View()
		hiddenFor = view and view.id
		panel:Hide()
	end)

	panel.item = UI.ItemButton(panel, 36)
	panel.item:SetPoint("TOPLEFT", 16, -14)
	panel.name = UI.Text(panel, "body", C.text, 256)
	panel.name:SetPoint("TOPLEFT", 62, -16)
	panel.by = UI.Text(panel, "small", C.dim, 256)
	panel.by:SetPoint("TOPLEFT", 62, -34)

	local track = CreateFrame("Frame", nil, panel)
	track:SetSize(INNER, 5)
	track:SetPoint("TOPLEFT", 16, -60)
	UI.Fill(track, C.raised)
	panel.bar = track:CreateTexture(nil, "ARTWORK")
	panel.bar:SetPoint("TOPLEFT")
	panel.bar:SetPoint("BOTTOMLEFT")
	panel.bar:SetColorTexture(unpack(C.gold))
	panel.top = UI.Text(panel, "body", C.text, 266)
	panel.top:SetPoint("TOPLEFT", 16, -76)
	panel.time = UI.Text(panel, "body", C.dim, 60, "RIGHT")
	panel.time:SetPoint("TOPRIGHT", -16, -76)
	panel.note = UI.Text(panel, "small", C.dim, INNER)
	panel.note:SetPoint("TOPLEFT", 16, -98)

	panel.amount = UI.Input(panel, 72, {
		numeric = true,
		max = 7,
		center = true,
		onChange = function(_, byUser)
			if byUser then
				panel.typed = true
			end
			panel.Label()
		end,
		onEnter = function()
			panel.Send()
		end,
	})
	panel.amount:SetPoint("TOPLEFT", 16, -126)
	local x = 96
	panel.steps = {}
	for index, step in ipairs({ 5, 25 }) do
		local button = UI.Button(panel, "+" .. step, 46, function()
			panel.typed = true
			panel.amount:SetText(tostring((tonumber(panel.amount:GetText()) or 0) + step))
		end)
		button:SetPoint("TOPLEFT", x, -126)
		panel.steps[index] = button
		x = x + 52
	end
	panel.bid = UI.Button(panel, "", WIDTH - 16 - x - 2, function()
		panel.Send()
	end, "primary")
	panel.bid:SetPoint("TOPRIGHT", -16, -126)
	panel.Send = function()
		panel.typed = false
		Bidding.Bid(tonumber(panel.amount:GetText()))
	end
	panel.Label = function()
		local amount, me = ns.ToInt(panel.amount:GetText(), 1), Roster.Me()
		local view = Bidding.View()
		local possible = amount and me and view and view.state == "open" and amount >= Bidding.NextBid() and amount <= DKP.Balance(me.key)
		panel.bid:SetLabel(amount and ("Bid %d"):format(amount) or "Bid")
		panel.bid:SetActive(possible and true or false)
	end

	-- Auctioneer only
	local admin = CreateFrame("Frame", nil, panel)
	admin:SetPoint("TOPLEFT", 0, -SMALL + 6)
	admin:SetSize(WIDTH, TALL - SMALL - 6)
	panel.admin = admin
	admin.head = UI.Text(admin, "small", C.dim, INNER)
	admin.head:SetPoint("TOPLEFT", 16, 0)
	admin.rows = {}
	for index = 1, ROWS do
		local row = CreateFrame("Button", nil, admin)
		row:SetSize(INNER, 20)
		row:SetPoint("TOPLEFT", 16, -16 - (index - 1) * 20)
		row:RegisterForClicks("RightButtonUp")
		row.name = UI.Text(row, "body", C.text, 230)
		row.name:SetPoint("LEFT")
		row.amount = UI.Text(row, "body", C.gold, 80, "RIGHT")
		row.amount:SetPoint("RIGHT")
		row:SetScript("OnClick", function(self)
			local key = self.key
			MenuUtil.CreateContextMenu(self, function(_, root)
				root:CreateTitle((Roster.Name(key)))
				root:CreateButton("Remove this bid", function()
					Bidding.RemoveBid(key)
				end)
			end)
		end)
		UI.Tooltip(row, "Right-click to remove this bid")
		admin.rows[index] = row
	end
	admin.main = UI.Button(admin, "", 200, function()
		local view = Bidding.View()
		if view and view.state == "open" then
			Bidding.End()
		else
			Bidding.Confirm()
		end
	end, "primary")
	admin.main:SetPoint("BOTTOMLEFT", 16, 10)
	admin.cancel = UI.Button(admin, "", 120, function()
		Bidding.Cancel()
	end, "danger")
	admin.cancel:SetPoint("BOTTOMRIGHT", -16, 10)

	local since = 0
	panel:SetScript("OnUpdate", function(_, elapsed)
		since = since + elapsed
		if since >= 0.05 then
			since = 0
			panel.Clock()
		end
	end)
	panel.Clock = function()
		local view = Bidding.View()
		if not view then
			return
		end
		local left = view.state == "open" and math.max(0, view.ends - GetTime()) or 0
		panel.longest = math.max(panel.longest or 1, left)
		panel.bar:SetWidth(math.max(0.1, INNER * left / panel.longest))
		panel.bar:SetColorTexture(unpack(left <= 10 and C.warn or C.gold))
		panel.time:SetText(view.state == "open" and ("%d s"):format(math.ceil(left)) or "")
	end
end

local function draw(view)
	local me = Roster.Me()
	local balance = me and DKP.Balance(me.key) or 0
	local id = tonumber(view.item:match("item:(%d+)"))
	panel.item:SetItem(id, view.item)
	local name, r, g, b = UI.ItemName(id)
	panel.name:SetText(view.name and view.name ~= "" and view.name or name)
	panel.name:SetTextColor(r, g, b)
	panel.by:SetText(("Lowest bid %d, run by %s"):format(view.lowest, view.auctioneer))

	local leading = me and view.key == me.key
	local winner = view.key and Roster.Name(view.key)
	local ended = view.state ~= "open"
	if view.state == "cancelled" then
		panel.top:SetText("Bidding cancelled")
	elseif not view.key then
		panel.top:SetText(ended and "Nobody bid" or "No bids yet")
	else
		panel.top:SetText(("%s: %d by %s"):format(ended and "Won" or "Highest", view.amount, winner))
	end
	panel.top:SetTextColor(unpack(leading and C.good or C.text))
	local note, color = ("You have %d DKP"):format(balance), C.dim
	if view.note then
		note, color = view.note, C.warn
	elseif leading then
		note, color = ended and "You won!" or "You have the highest bid", C.good
	elseif view.mine and not ended then
		note, color = ("You've been outbid. You have %d DKP"):format(balance), C.warn
	end
	panel.note:SetText(note)
	panel.note:SetTextColor(unpack(color))

	-- Keep the box on the lowest useful bid until the player types their own number.
	local lowest = Bidding.NextBid()
	if not panel.typed or (tonumber(panel.amount:GetText()) or 0) < lowest then
		if not (panel.typed and panel.amount:HasFocus()) then
			panel.typed = false
			panel.amount:SetText(tostring(lowest))
		end
	end
	panel.amount:SetShown(not ended)
	panel.bid:SetShown(not ended)
	for _, button in ipairs(panel.steps) do
		button:SetShown(not ended)
	end
	panel.Label()

	local admin = panel.admin
	local own = Bidding.IsAuctioneer()
	admin:SetShown(own)
	panel:SetHeight(own and TALL or SMALL)
	if own then
		local bids = Bidding.Bids()
		admin.head:SetText(#bids == 0 and "Bids" or #bids == 1 and "1 bidder" or ("%d bidders"):format(#bids))
		for index, row in ipairs(admin.rows) do
			local bid = bids[index]
			row:SetShown(bid ~= nil)
			if bid then
				row.key = bid.key
				UI.Name(row.name, Roster.Name(bid.key))
				row.amount:SetText(bid.amount)
			end
		end
		if ended then
			admin.main:SetLabel(view.key and ("Charge %s %d"):format(ns.FirstName(winner), view.amount) or "Nobody to charge")
			admin.main:SetActive(view.key ~= nil)
			admin.cancel:SetLabel(view.key and "Don't charge" or "Close")
		else
			admin.main:SetLabel("End now")
			admin.main:SetActive(true)
			admin.cancel:SetLabel("Cancel")
		end
	end
	panel.Clock()
end

local function refresh()
	local view = Bidding.View()
	if not view or hiddenFor == view.id then
		if panel then
			panel:Hide()
		end
		return
	end
	if not panel then
		create()
	end
	if panel.id ~= view.id then
		panel.id, panel.typed, panel.longest = view.id, false, 1
	end
	draw(view)
	panel:Show()
end

ns.On("BIDDING", refresh)
ns.On("CHANGED", refresh)
ns.On("REDRAW", refresh)

-- Bring back a closed window, or let an officer start.
function ns.OpenBidding(link)
	if Bidding.View() then
		hiddenFor = nil
		refresh()
	elseif ns.IsOfficer() then
		ns.Dialogs.StartBidding(link)
	else
		ns.Print("Nobody is taking bids right now.")
	end
end
