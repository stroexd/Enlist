-- Everything the board knows about a guild comes from the server's own /who list, one question per click.
local _, ns = ...

local COOLDOWN, TIMEOUT, MAX_ROWS = 5.5, 4, 50
-- Asking for one letter leaves out everybody without a guild.
local LETTERS = { "e", "a", "o", "i", " ", "n", "r", "s", "t", "u", "о", "е" }

local CLASSES = { 1, 5, 8, 4, 3, 9, 2, 11, 7 }

-- Names stay in memory only. The saved file keeps numbers.
ns.rows = {}    -- guild key -> who rows of the last look
ns.near = {}    -- guild key -> player name -> row, seen around your level
ns.guildOf = {} -- player name -> guild name

local lastAsk, pending, turn = -COOLDOWN, nil, 0

function ns.WaitTime()
	return math.max(0, lastAsk + COOLDOWN - GetTime())
end

function ns.IsAsking()
	return pending ~= nil
end

-- Blizzard's list window opens itself on every answer, so it sits out ours.
local function MuteBlizzard(mute)
	local list = LFGWhoListFrame
	if not list then return end
	if not mute then
		list:RegisterEvent("WHO_LIST_UPDATE")
	elseif not list:IsVisible() then
		list:UnregisterEvent("WHO_LIST_UPDATE")
	end
end

local function Finish()
	pending = nil
	C_Timer.After(0, function()
		MuteBlizzard(false)
		if not (LFGWhoListFrame and LFGWhoListFrame:IsVisible()) then C_FriendList.SetWhoToUi(false) end
	end)
	ns.Refresh()
end

-- The server only listens during a click or key press, and drops a second question within five seconds.
local function Ask(request, query, filters)
	if ns.WaitTime() > 0 then return end
	lastAsk, pending = GetTime(), request
	request.selected = ns.window.selected
	ns.failed, ns.missed = nil, nil
	MuteBlizzard(true)
	C_FriendList.SetWhoToUi(true)
	C_FriendList.SendWho(query, Enum.SocialWhoOrigin.Social, filters)
	C_Timer.After(TIMEOUT, function()
		if pending == request then
			ns.failed = true
			Finish()
		end
	end)
	ns.Refresh()
	return true
end

function ns.LevelRange()
	local level, max = UnitLevel("player"), GetMaxPlayerLevel()
	return math.max(1, math.min(level, max) - 4), math.min(max, level + 4)
end

function ns.AskNearby()
	local low, high = ns.LevelRange()
	-- The first click shows the busiest guilds. One class at a time then spreads the 50 rows over far more of them.
	local filters
	if turn > 0 then
		local class = CLASSES[(turn - 1) % #CLASSES + 1]
		filters = { classIDs = {}, raceIDs = {}, uiMapIDs = {} } -- classIDs are the ones to leave out
		for _, other in ipairs(CLASSES) do
			if other ~= class then table.insert(filters.classIDs, other) end
		end
	end
	local letter = LETTERS[turn % #LETTERS + 1]
	local request = { near = true, fits = function(row) return row.level >= low and row.level <= high end }
	if Ask(request, ('g-"%s" %d-%d'):format(letter, low, high), filters) then
		turn = turn + 1
		return true
	end
end

function ns.AskGuild(name)
	return Ask({
		guild = name,
		fits = function(row) return name:find("[\128-\255]") or row.fullGuildName:lower():find(name:lower(), 1, true) end, -- lower() only knows a-z
	}, ('g-"%s"'):format(name))
end

function ns.AskPlayer(name)
	return Ask({ player = name, fits = function(row) return row.fullName == name end }, ('n-"%s"'):format(name))
end

local function Remember(guild, count)
	local looks = guild.looks or {}
	guild.looks = looks
	local last = looks[#looks]
	if last and time() - last.at < 1800 then table.remove(looks) end
	looks[#looks + 1] = { at = time(), count = count }
	if #looks > 10 then table.remove(looks, 1) end
end

ns.On("WHO_LIST_UPDATE", function()
	if not pending then return end
	local rows = {}
	for i = 1, C_FriendList.GetNumWhoResults() do rows[i] = C_FriendList.GetWhoInfo(i) end
	if rows[1] and not pending.fits(rows[1]) then return end -- somebody else's question

	local request = pending
	local mine = GetGuildInfo("player")
	local asked = {}
	for _, row in ipairs(rows) do
		local name = row.fullGuildName
		if name ~= "" then
			ns.guildOf[row.fullName] = name
			if name ~= mine then
				local guild = ns.Guild(name, true)
				guild.name, guild.seen = name, time()
				local notice = ns.db.loose[row.fullName]
				if notice then
					ns.db.loose[row.fullName] = nil
					if not guild.notice or notice.pinned then guild.notice = notice end
				end
				local key = name:lower()
				if request.near then
					ns.near[key] = ns.near[key] or {}
					ns.near[key][row.fullName] = row
					guild.near = CountTable(ns.near[key])
				end
				asked[key] = asked[key] or {}
				table.insert(asked[key], row)
			end
		end
	end

	local name = request.guild or request.player and ns.guildOf[request.player]
	local key = name and name:lower()
	if request.guild and not ns.db.guilds[key] and CountTable(asked) == 1 then key = next(asked) end -- part of a name was enough
	local guild = key and ns.db.guilds[key]
	if request.guild and guild then
		local own = asked[key] or {}
		ns.rows[key] = own
		guild.count, guild.countAt, guild.more = #own, time(), #rows >= MAX_ROWS or nil
		Remember(guild, #own)
	end
	if request.guild and #rows == 0 then ns.missed = key end
	if request.player and not name and ns.db.loose[request.player] then ns.db.loose[request.player].missed = true end

	-- A click on a card must not shuffle the board. Everything else brings new cards.
	local selected = request.selected
	local clicked = selected and (request.guild and request.guild == selected.name or request.player and request.player == selected.author)
	if not clicked then ns.window.stale = true end
	-- Turn to the guild behind the answer, unless the player has turned to another page meanwhile.
	if guild and ns.window.selected == selected then
		if clicked then
			selected.key, selected.name, selected.guild, selected.author = key, guild.name, guild, nil
		else
			ns.window.selected = { key = key, name = guild.name, guild = guild }
		end
	end
	Finish()
end)
