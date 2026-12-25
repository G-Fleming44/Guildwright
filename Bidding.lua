-- Live DKP bidding on one item at a time.
--
-- The officer who starts it is the auctioneer: their addon checks every bid against their copy of the
-- DKP ledger and tells the group the highest bid. Everyone else only sends bids and shows what the
-- auctioneer reports. DKP is charged when the auctioneer confirms the winner, never by itself.
--
-- Group messages, fields separated by ";":
--   S id left lowest amount key count item    state of the bidding (key and amount empty without bids)
--   B id amount                               a bid from the sender
--   N id key reason amount                    a bid was refused
--   E id result amount key                    over: "sold", "none" or "cancelled"
local _, ns = ...

local Bidding = {}
ns.Bidding = Bidding

local PREFIX = "GuildwrightBid"
local EXTEND = 10 -- a bid in the last seconds leaves at least this much time to answer it
local HEARTBEAT = 8 -- repeats the state for anyone who reloaded or joined late

local Roster = ns.Roster

local auction -- what this player is auctioneer of: { id, item, link, name, lowest, ends, bids, state }
local view -- what everyone sees: { id, item, lowest, ends, amount, key, count, auctioneer, state, mine, note, own }

function Bidding.View()
	return view
end

function Bidding.IsAuctioneer()
	return auction ~= nil
end

local function changed()
	ns.Fire("BIDDING")
end

-- ---------------------------------------------------------------- sending

local queue, stateDue = {}, false
local tokens, lastRefill = 6, 0

local function channel()
	return IsInRaid() and "RAID" or IsInGroup() and "PARTY" or nil
end

local function stateMessage()
	local top = Bidding.Top()
	local item = auction.item
	local function build()
		return table.concat({ "S", auction.id, math.max(0, math.ceil(auction.ends - GetTime())), auction.lowest,
			top and top.amount or "", top and top.key or "", #Bidding.Bids(), item }, ";")
	end
	local text = build()
	if #text > 255 then
		item = item:match("^item:%d+")
		text = build()
	end
	return text
end

local function pump()
	local now = GetTime()
	tokens = math.min(6, tokens + (now - lastRefill) / 1.1)
	lastRefill = now
	local target = channel()
	if not target then
		wipe(queue)
		stateDue = false
		return
	end
	while tokens >= 1 and (queue[1] or stateDue) and not C_ChatInfo.InChatMessagingLockdown() do
		-- Only the newest state matters, so a burst of bids costs one message, not one each.
		local text = queue[1] or stateMessage()
		tokens = tokens - 1
		local result = C_ChatInfo.SendAddonMessage(PREFIX, text, target)
		local codes = Enum.SendAddonMessageResult
		if result == codes.AddonMessageThrottle or result == codes.ChannelThrottle or result == codes.AddOnMessageLockdown then
			tokens = -1
			return
		end
		if queue[1] then
			table.remove(queue, 1)
		else
			stateDue = false
		end
	end
end

local function send(...)
	queue[#queue + 1] = table.concat({ ... }, ";")
	pump()
end

local function say(text)
	local target = channel()
	if target and not C_ChatInfo.InChatMessagingLockdown() then
		if #text > 255 then
			text = text:gsub("|c.-(%[.-%])|h|r", "%1") -- item links can be too long for one chat line
		end
		C_ChatInfo.SendChatMessage(text:sub(1, 255), target)
	end
end

local function whisper(name, text)
	if not C_ChatInfo.InChatMessagingLockdown() then
		C_ChatInfo.SendChatMessage(text, "WHISPER", nil, ns.TargetName(name))
	end
end

-- ---------------------------------------------------------------- auctioneer

-- Each bidder's highest bid, best first.
function Bidding.Bids()
	local list = {}
	for key, bid in pairs(auction and auction.bids or {}) do
		list[#list + 1] = { key = key, amount = bid.amount, order = bid.order }
	end
	table.sort(list, function(a, b)
		if a.amount ~= b.amount then
			return a.amount > b.amount
		end
		return a.order < b.order
	end)
	return list
end

function Bidding.Top()
	return Bidding.Bids()[1]
end

local function publish()
	local top = Bidding.Top()
	view = view and view.id == auction.id and view or { id = auction.id, own = true, auctioneer = ns.playerName }
	view.item, view.link, view.name = auction.item, auction.link, auction.name
	view.lowest, view.ends, view.state = auction.lowest, auction.ends, auction.state
	view.amount, view.key, view.count = top and top.amount, top and top.key, #Bidding.Bids()
	local me = Roster.Me()
	view.mine = me and auction.bids[me.key] and auction.bids[me.key].amount
	-- Survives a reload of the auctioneer's interface.
	auction.serverEnds = GetServerTime() + (auction.ends - GetTime())
	ns.guild.auction = auction
	stateDue = auction.state == "open"
	pump()
	changed()
end

-- link is a full item link. Returns true, or false and what is wrong.
function Bidding.Start(link, lowest, seconds)
	if not ns.guild or not ns.UsesDKP() or not ns.IsOfficer() then
		return false, "Only officers can start bidding."
	end
	if auction or (view and view.state == "open") then
		return false, "Finish the current bidding first."
	end
	if C_ChatInfo.InChatMessagingLockdown() then
		return false, "Addons can't talk during a boss fight. Try again after it."
	end
	local item = type(link) == "string" and link:match("(item:%d[%-%d:]*)")
	if not item then
		return false, "Shift-click the item first."
	end
	lowest, seconds = ns.ToInt(lowest, 1, 1000000), ns.ToInt(seconds, 10, 600)
	if not lowest or not seconds then
		return false, "Check the lowest bid and the time."
	end
	auction = {
		id = ns.NewID(),
		item = item:gsub(":+$", ""),
		link = link,
		name = ns.CleanText(link:match("%[(.-)%]") or "", 100),
		lowest = lowest,
		ends = GetTime() + seconds,
		bids = {},
		order = 0,
		state = "open",
	}
	view = nil
	publish()
	say(("Bidding on %s: lowest bid %d DKP, %d seconds. Bid in Guildwright or whisper me a number."):format(link, lowest, seconds))
	return true
end

local REASONS = {
	low = "Too low: bid more than %d.",
	poor = "You only have %d DKP.",
	closed = "The bidding is over.",
}

-- Returns nil when the bid counts, or a reason code and its number.
local function take(key, amount)
	if not auction or auction.state ~= "open" or GetTime() > auction.ends then
		return "closed", 0
	end
	local top = Bidding.Top()
	if not amount or amount < auction.lowest or (top and amount <= top.amount) then
		return "low", top and top.amount or auction.lowest - 1
	end
	local balance = ns.DKP.Balance(key)
	if amount > balance then
		return "poor", balance
	end
	if top and top.key ~= key and auction.bids[top.key].whispered then
		whisper((Roster.Name(top.key)), ("You've been outbid: %d DKP. Whisper me a higher number to bid again."):format(amount))
	end
	auction.order = auction.order + 1
	auction.bids[key] = { amount = amount, order = auction.order }
	auction.ends = math.max(auction.ends, GetTime() + EXTEND)
	return nil
end

-- The winner changed their mind, or somebody mistyped.
function Bidding.RemoveBid(key)
	if auction and auction.bids[key] then
		auction.bids[key] = nil
		if auction.state == "ended" then
			local top = Bidding.Top()
			send("E", auction.id, top and "sold" or "none", top and top.amount or "", top and top.key or "")
		end
		publish()
	end
end

function Bidding.End()
	if not auction or auction.state ~= "open" then
		return
	end
	auction.state = "ended"
	local top = Bidding.Top()
	send("E", auction.id, top and "sold" or "none", top and top.amount or "", top and top.key or "")
	publish()
end

local function finish()
	auction, stateDue = nil, false
	if ns.guild then
		ns.guild.auction = nil
	end
	view = nil
	changed()
end

function Bidding.Cancel()
	if auction then
		send("E", auction.id, "cancelled", "", "")
		finish()
	end
end

-- Charge the winner and tell the group.
function Bidding.Confirm()
	local top = auction and auction.state == "ended" and Bidding.Top()
	if not top then
		return false
	end
	local entry = ns.DKP.Spend(top.key, top.amount, tonumber(auction.item:match("item:(%d+)")), auction.name ~= "" and auction.name or "Loot")
	if not entry then
		return false
	end
	say(("%s goes to %s for %d DKP."):format(auction.link, (Roster.Name(top.key)), top.amount))
	finish()
	return true
end

-- ---------------------------------------------------------------- bidder

-- The lowest number that would currently be accepted.
function Bidding.NextBid()
	return view and math.max(view.lowest, (view.amount or 0) + 1) or 0
end

function Bidding.Bid(amount)
	amount = ns.ToInt(amount, 1, 10000000)
	local me = Roster.Me()
	if not view or view.state ~= "open" or not me or not amount then
		return
	end
	if auction then
		local reason, number = take(me.key, amount)
		view.note = reason and REASONS[reason]:format(number) or nil
		publish()
		return
	end
	if amount < Bidding.NextBid() then
		view.note = REASONS.low:format(Bidding.NextBid() - 1)
	elseif C_ChatInfo.InChatMessagingLockdown() then
		view.note = "Addons can't send bids during a boss fight."
	else
		view.note = "Sending your bid..."
		send("B", view.id, amount)
	end
	changed()
end

-- ---------------------------------------------------------------- receiving

local function onState(sender, id, left, lowest, amount, key, count, item)
	left, lowest, amount = ns.ToInt(left, 0, 3600), ns.ToInt(lowest, 0), ns.ToInt(amount, 1)
	if not id or not left or not lowest or auction then
		return
	end
	if view and view.id ~= id and view.state == "open" and view.auctioneer ~= sender.name then
		return -- two officers at once: the first one keeps the window
	end
	if not view or view.id ~= id then
		view = { id = id, auctioneer = sender.name }
	elseif view.auctioneer ~= sender.name then
		return
	end
	local me = Roster.Me()
	view.item = item and item:match("^item:%d[%-%d:]*$") or view.item
	if not view.item then
		view = nil
		return
	end
	local wasMine = me and view.key == me.key
	view.lowest, view.amount, view.key, view.count = lowest, amount, amount and key or nil, ns.ToInt(count, 0) or 0
	view.ends, view.state, view.quiet = GetTime() + left, "open", nil
	if me and view.key == me.key then
		view.mine, view.note = amount, nil
	elseif wasMine or (view.mine and amount and view.note == "Sending your bid...") then
		view.note = nil
	end
	changed()
end

local function onEnd(sender, id, result, amount, key)
	if auction or not view or view.id ~= id or view.auctioneer ~= sender.name then
		return
	end
	if result == "sold" then
		view.amount, view.key = ns.ToInt(amount, 1), key
		view.state = view.amount and key and "sold" or "none"
	else
		view.state = result == "cancelled" and "cancelled" or "none"
	end
	view.note, view.ends = nil, GetTime()
	local ended = view
	C_Timer.After(15, function()
		if view == ended and view.state ~= "open" then
			view = nil
			changed()
		end
	end)
	changed()
end

ns.RegisterEvent("CHAT_MSG_ADDON", function(prefix, text, target, senderName)
	if ns.IsSecret(prefix) or prefix ~= PREFIX or ns.IsSecret(text) or ns.IsSecret(senderName) then
		return
	end
	if (target ~= "RAID" and target ~= "PARTY") or not ns.guild or not ns.UsesDKP() then
		return
	end
	local sender = Roster.FindInGroup(senderName)
	if not sender or sender == Roster.Me() then
		return
	end
	local kind, id, a, b, c, d, e, f = strsplit(";", text)
	if kind == "B" then
		if auction and auction.id == id then
			local reason, number = take(sender.key, ns.ToInt(a, 1, 10000000))
			if reason then
				send("N", id, sender.key, reason, number)
			else
				publish()
			end
		end
	elseif kind == "N" then
		local me = Roster.Me()
		if view and not auction and view.id == id and view.auctioneer == sender.name and me and a == me.key and REASONS[b] then
			view.note = REASONS[b]:format(ns.ToInt(c, 0) or 0)
			changed()
		end
	elseif Roster.IsOfficerRank(sender.rankIndex) then
		if kind == "S" then
			onState(sender, id, a, b, c, d, e, f)
		elseif kind == "E" then
			onEnd(sender, id, a, b, c)
		end
	end
end)

-- Raiders without the addon can whisper the auctioneer "50" or "bid 50".
ns.RegisterEvent("CHAT_MSG_WHISPER", function(text, senderName, ...)
	if not auction or ns.IsSecret(text) or ns.IsSecret(senderName) then
		return
	end
	local amount = ns.ToInt(text:lower():match("^%s*bid%s+(%d+)%s*$") or text:match("^%s*(%d+)%s*$"), 1, 10000000)
	if not amount then
		return
	end
	local member = Roster.FindInGroup(senderName)
	if not member then
		return
	end
	local reason, number = take(member.key, amount)
	if reason then
		whisper(member.name, REASONS[reason]:format(number))
	else
		auction.bids[member.key].whispered = true
		whisper(member.name, ("You have the highest bid: %d DKP."):format(amount))
		publish()
	end
end)

-- ---------------------------------------------------------------- clock

local lastTick, lastState = nil, 0

local function tick()
	local now = GetTime()
	local passed = now - (lastTick or now)
	lastTick = now
	if auction and auction.state == "open" then
		if C_ChatInfo.InChatMessagingLockdown() then
			auction.ends = auction.ends + passed -- nobody can bid now, so stop the clock
			view.ends = auction.ends
		elseif now >= auction.ends then
			Bidding.End()
		elseif now - lastState > HEARTBEAT then
			lastState = now
			stateDue = true
		end
	elseif view and not view.own and view.state == "open" and now > view.ends + 30 and not C_ChatInfo.InChatMessagingLockdown() then
		view = nil -- the auctioneer left or logged out
		changed()
	end
	if queue[1] or stateDue then
		pump()
	end
end

ns.RegisterEvent("PLAYER_LOGIN", function()
	C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
	C_Timer.NewTicker(0.25, tick)
end)

-- Pick up an auction that was running when the auctioneer reloaded.
ns.On("ROSTER_READY", function()
	local saved = ns.guild.auction
	ns.guild.auction = nil
	if type(saved) ~= "table" or not ns.UsesDKP() or not ns.IsOfficer() or type(saved.bids) ~= "table" or not tonumber(saved.serverEnds) then
		return
	end
	local left = saved.serverEnds - GetServerTime()
	if left < -600 then
		return
	end
	auction = saved
	auction.ends = GetTime() + (saved.state == "open" and math.max(left, EXTEND) or 0)
	publish()
end)

ns.On("GUILD_SELECTED", function()
	auction, view, stateDue = nil, nil, false
	changed()
end)

ns.RegisterEvent("GROUP_LEFT", function()
	if view and not auction then
		view = nil
		changed()
	end
end)

ns.On("CHANGED", function()
	if (auction or view) and not ns.UsesDKP() then
		if auction then
			Bidding.Cancel()
		end
		view = nil
		changed()
	end
end)
