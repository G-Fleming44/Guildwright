-- Soft reserves from softres.it.
--
-- Two exports work: the "Gargul" export (base64 of zlib-compressed JSON) and the CSV export.
-- Reserves are kept per raid: { rev, by, id, url, p = { { n, c, i = { itemIDs }, note, plus } },
--                               h = { { id, who } }, link = { [reserved name] = member key } }
local _, ns = ...

local SoftRes = {}
ns.SoftRes = SoftRes

local function newPlayer(name, class, note, plus)
	return {
		n = ns.CleanText(name, 40),
		c = type(class) == "string" and class:upper():gsub("[^%u]", "") or nil,
		note = ns.CleanText(note, 100),
		plus = ns.ToInt(plus, 0, 1000) or 0,
		i = {},
	}
end

-- One CSV line, honouring quoted fields ("Drake Talon Cleaver, the good one").
local function splitCSV(line)
	local fields, field, quoted, index = {}, {}, false, 1
	while index <= #line do
		local char = line:sub(index, index)
		if quoted then
			if char == '"' then
				if line:sub(index + 1, index + 1) == '"' then
					field[#field + 1] = '"'
					index = index + 1
				else
					quoted = false
				end
			else
				field[#field + 1] = char
			end
		elseif char == '"' then
			quoted = true
		elseif char == "," then
			fields[#fields + 1] = table.concat(field)
			field = {}
		else
			field[#field + 1] = char
		end
		index = index + 1
	end
	fields[#fields + 1] = table.concat(field)
	return fields
end
SoftRes.SplitCSV = splitCSV

local function parseCSV(text)
	local columns
	local players, order = {}, {}
	for line in text:gmatch("[^\r\n]+") do
		local fields = splitCSV(line)
		if not columns then
			columns = {}
			for index, header in ipairs(fields) do
				columns[header:lower():gsub("[^%a]", "")] = index
			end
			columns.itemid = columns.itemid or columns.id
			columns.name = columns.name or columns.player or columns.raidername
			if not columns.itemid or not columns.name then
				return nil, "This CSV has no ItemId and Name columns. Export it again from softres.it with all columns ticked."
			end
		else
			local itemID, name = ns.ToInt(fields[columns.itemid], 1), strtrim(fields[columns.name] or "")
			if itemID and name ~= "" then
				local player = players[name:lower()]
				if not player then
					player = newPlayer(name, fields[columns.class or 0], fields[columns.note or 0], fields[columns.plus or 0])
					players[name:lower()] = player
					order[#order + 1] = player
				end
				player.i[#player.i + 1] = itemID
			end
		end
	end
	return { p = order, h = {} }
end

local function parseExport(text)
	local ok, decoded = pcall(function()
		local packed = C_EncodingUtil.DecodeBase64((text:gsub("%s", "")))
		local json = packed and C_EncodingUtil.DecompressString(packed, Enum.CompressionMethod.Zlib)
		return json and C_EncodingUtil.DeserializeJSON(json)
	end)
	if not ok or type(decoded) ~= "table" or type(decoded.softreserves) ~= "table" then
		return nil, "That isn't a softres.it export. Use the Gargul or CSV export button on your raid page and paste all of it."
	end
	local result = { p = {}, h = {} }
	local meta = type(decoded.metadata) == "table" and decoded.metadata or {}
	result.id = meta.id ~= nil and ns.CleanText(tostring(meta.id), 20) or nil
	result.hidden = meta.hidden and true or nil
	for _, entry in pairs(decoded.softreserves) do
		if type(entry) == "table" and type(entry.name) == "string" and type(entry.items) == "table" then
			local player = newPlayer(entry.name, entry.class, entry.note, entry.plusOnes)
			for _, item in ipairs(entry.items) do
				local itemID = ns.ToInt(type(item) == "table" and item.id or item, 1)
				if itemID then
					player.i[#player.i + 1] = itemID
				end
			end
			if player.n ~= "" and #player.i > 0 then
				result.p[#result.p + 1] = player
			end
		end
	end
	for _, entry in pairs(type(decoded.hardreserves) == "table" and decoded.hardreserves or {}) do
		local itemID = type(entry) == "table" and ns.ToInt(entry.id, 1)
		if itemID then
			result.h[#result.h + 1] = { id = itemID, who = type(entry["for"]) == "string" and ns.CleanText(entry["for"], 40) or "" }
		end
	end
	return result
end

-- Returns the reserves, or nil and a message for the player.
function SoftRes.Parse(text)
	text = strtrim(text or "")
	if text == "" then
		return nil, "Paste the export first."
	end
	if text:match("^https?://") or text:match("^softres%.it") then
		return nil, "That's the link to the raid page. Addons can't open websites, so paste the page's export instead."
	end
	local result, problem
	if text:find(",", 1, true) then
		result, problem = parseCSV(text)
	else
		result, problem = parseExport(text)
	end
	if not result then
		return nil, problem
	end
	if #result.p == 0 and #result.h == 0 then
		return nil, "The export is fine, but nobody has reserved anything yet."
	end
	return result
end

function SoftRes.Validate(record)
	if type(record) ~= "table" or type(record.p) ~= "table" then
		return nil
	end
	local rev = ns.ToInt(record.rev, 1)
	if not rev or rev > GetServerTime() + 3600 then
		return nil
	end
	local clean = { rev = rev, by = ns.CleanText(record.by, 40), id = record.id and ns.CleanText(record.id, 20) or nil, p = {}, h = {}, link = {} }
	for index, player in ipairs(record.p) do
		if index <= 200 and type(player) == "table" and type(player.i) == "table" then
			local copy = newPlayer(player.n, player.c, player.note, player.plus)
			for _, itemID in ipairs(player.i) do
				copy.i[#copy.i + 1] = ns.ToInt(itemID, 1)
			end
			clean.p[#clean.p + 1] = copy
		end
	end
	for _, hard in ipairs(type(record.h) == "table" and record.h or {}) do
		local itemID = type(hard) == "table" and ns.ToInt(hard.id, 1)
		if itemID then
			clean.h[#clean.h + 1] = { id = itemID, who = ns.CleanText(hard.who, 40) }
		end
	end
	for name, key in pairs(type(record.link) == "table" and record.link or {}) do
		if type(name) == "string" and type(key) == "string" then
			clean.link[name] = key
		end
	end
	return clean
end

local indexes = {}

function SoftRes.Merge(raidID, record)
	record = SoftRes.Validate(record)
	if not record or not ns.guild.raids[raidID] then
		return false
	end
	local mine = ns.guild.reserves[raidID]
	if mine and mine.rev >= record.rev then
		return false
	end
	ns.guild.reserves[raidID] = record
	indexes = {}
	return true
end

local function save(raidID, record)
	local old = ns.guild.reserves[raidID]
	record.rev = math.max(GetServerTime(), (old and old.rev or 0) + 1)
	record.by = ns.playerName
	local hidden = record.hidden
	record = SoftRes.Validate(record)
	record.hidden = hidden
	ns.guild.reserves[raidID] = record
	indexes = {}
	if not hidden then
		ns.Comm.Share({ reserves = { [raidID] = record } })
	end
	ns.Changed()
end

function SoftRes.Import(raidID, parsed)
	if not ns.IsOfficer() or not ns.Raids.Get(raidID) then
		return false
	end
	local old = ns.guild.reserves[raidID]
	parsed.link = old and old.link or {}
	save(raidID, parsed)
	return true
end

-- Tie a reserve whose name doesn't match anyone to a member by hand.
function SoftRes.Link(raidID, reservedName, key)
	local record = ns.guild.reserves[raidID]
	if record and ns.IsOfficer() then
		record.link[reservedName:lower()] = key
		save(raidID, record)
	end
end

-- Reserves often carry only a first name. Try, in order: a manual link, the full name,
-- a first name that is unique among sign-ups, a first name that is unique in the guild.
local function resolve(raidID, record, name)
	local lower = (ns.CleanName(name) or name):lower()
	local linked = record.link[name:lower()]
	if linked then
		return linked
	end
	local exact = ns.Roster.byName[lower]
	if exact then
		return exact.key
	end
	if not lower:find(" ") then
		local found, several
		for key, signup in pairs(ns.Raids.Signups(raidID)) do
			if not signup.x and ns.FirstName(signup.n):lower() == lower then
				several = found ~= nil
				found = key
			end
		end
		if found and not several then
			return found
		end
		local member = not several and ns.Roster.byFirst[lower]
		return member and member.key or nil
	end
end

-- { byMember = { [key] = reserve }, unmatched = { reserves }, byItem = { [itemID] = { names } } }
function SoftRes.Index(raidID)
	local record = ns.guild and ns.guild.reserves[raidID]
	if not record then
		return nil
	end
	if indexes[raidID] then
		return indexes[raidID]
	end
	local index = { byMember = {}, unmatched = {}, byItem = {}, record = record }
	for _, player in ipairs(record.p) do
		local key = resolve(raidID, record, player.n)
		local name, class = player.n, player.c
		if key and not index.byMember[key] then
			index.byMember[key] = player
			name, class = ns.Roster.Name(key)
		else
			index.unmatched[#index.unmatched + 1] = player
		end
		for _, itemID in ipairs(player.i) do
			index.byItem[itemID] = index.byItem[itemID] or {}
			table.insert(index.byItem[itemID], { name = name, class = class })
		end
	end
	for _, hard in ipairs(record.h) do
		index.byItem[hard.id] = index.byItem[hard.id] or {}
		index.byItem[hard.id].hard = hard.who ~= "" and hard.who or "the guild"
	end
	indexes[raidID] = index
	return index
end

ns.On("CHANGED", function()
	indexes = {}
end)

-- "Reserved by" lines on item tooltips while the guild uses soft reserves.
local function addReserveLines(tooltip, data)
	if not ns.guild or ns.UsesDKP() or not ns.options.reserveTooltips or not tooltip.AddLine then
		return
	end
	local itemID = data and data.id
	if not itemID or ns.IsSecret(itemID) then
		return
	end
	local raid = ns.Raids.Current()
	local index = raid and SoftRes.Index(raid.id)
	local reserved = index and index.byItem[itemID]
	if not reserved then
		return
	end
	tooltip:AddLine(" ")
	if reserved.hard then
		tooltip:AddLine("Hard reserved for " .. reserved.hard, 1, 0.4, 0.3)
	end
	if #reserved > 0 then
		tooltip:AddLine(("Soft reserved by %d (%s)"):format(#reserved, raid.title), 0.85, 0.71, 0.36)
		for _, player in ipairs(reserved) do
			tooltip:AddLine("  " .. player.name, ns.ClassColor(player.class))
		end
	end
end

ns.RegisterEvent("PLAYER_LOGIN", function()
	TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, addReserveLines)
end)
