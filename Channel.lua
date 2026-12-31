-- Notices travel through a hidden addon channel to everybody who runs Enlist: the pinned ones and those heard in chat.
local _, ns = ...

local PREFIX, VERSION, CHANNEL = "Enlist", "1", "EnlistBoard"
local REPEAT, QUIET = 300, 120
local MAX_BYTES, PASS_GAP, PASS_AGAIN = 255, 15, 900
local SENT = Enum.SendAddonMessageResult.Success

local channelName = CHANNEL
local lastPin, lastCall, lastPass = 0, 0, -PASS_GAP
local lastFrom, known, heard = {}, {}, {}
local login = GetTime()

local function Keys(list)
	local keys = {}
	for _, entry in ipairs(list) do keys[entry[1]] = true end
	return keys
end
local LANGUAGE, FOCUS, STYLE, ROLE = Keys(ns.LANGUAGES), Keys(ns.FOCUS), Keys(ns.STYLES), Keys(ns.ROLES)

local function Only(letters, allowed)
	return (letters:gsub(".", function(letter) return allowed[letter] and letter or "" end))
end

-- The logged kind is the one Blizzard wants for words written by players, so abuse can be reported.
local function Send(message)
	local id = GetChannelName(channelName)
	return id > 0 and C_ChatInfo.SendAddonMessageLogged(PREFIX, message, "CHANNEL", id) == SENT
end

function ns.Encode(notice)
	local days = ""
	for day = 1, 7 do
		if notice.days[day] then days = days .. day end
	end
	local isGuild = notice.kind == "guild"
	return table.concat({
		isGuild and "G" or "P", VERSION, ns.server or "", (ns.faction or ""):sub(1, 1), notice.lang or "", notice.focus,
		notice.style or "", days, notice.hours or "", notice.roles or "",
		isGuild and notice.guild or notice.class or "", isGuild and "" or notice.level or "", (notice.text:gsub(";", ",")),
	}, ";")
end

function ns.Decode(message)
	local kind, version, server, faction, lang, focus, style, days, hours, roles, name, level, text = strsplit(";", message, 13)
	if not text or version ~= VERSION or not (kind == "G" or kind == "P") then return end
	if faction ~= ns.faction:sub(1, 1) then return end
	local notice = {
		kind = kind == "G" and "guild" or "player",
		pinned = true,
		server = server,
		lang = LANGUAGE[lang] and lang or nil,
		focus = Only(focus, FOCUS),
		style = STYLE[style] and style or nil,
		days = {},
		hours = hours:match("^%d%d:%d%d%-%d%d:%d%d$"),
		roles = Only(roles, ROLE),
		text = ns.Clean(text),
	}
	for day in days:gmatch("[1-7]") do notice.days[tonumber(day)] = true end
	if notice.kind == "guild" then
		notice.guild, notice.sure = ns.Clean(name), true
		if notice.guild == "" or strlenutf8(notice.guild) > 24 then return end
	else
		notice.class = RAID_CLASS_COLORS[name] and name or nil
		notice.level = Clamp(tonumber(level:match("^%d+$")) or 1, 1, GetMaxPlayerLevel())
	end
	return notice
end

-- What others would see right now, or nil while there is nothing to pin.
function ns.MyNotice()
	local form = ns.db.notice
	local notice = CopyTable(form)
	notice.by, notice.at, notice.pinned = ns.me, time(), true
	if form.kind == "guild" then
		notice.guild, notice.sure = GetGuildInfo("player"), true
		if not notice.guild then return end
	else
		notice.class, notice.level = select(2, UnitClass("player")), UnitLevel("player")
	end
	return notice
end

local function Standing()
	return IsInGuild() and "member" or "free"
end

local function Pin()
	local pinned = ns.db.notice.isPinned
	if not pinned then return end
	if pinned ~= Standing() then return ns.SetPinned(false) end -- joined or left a guild since
	local notice = ns.MyNotice()
	if notice and Send(ns.Encode(notice)) then lastPin = GetTime() end
end

function ns.SetPinned(pinned)
	ns.db.notice.isPinned = pinned and Standing() or nil
	if pinned then Pin() else Send("X;" .. VERSION) end
	ns.Refresh()
end

-- LookingForGroup and Trade come in dozens of numbered copies and everybody hears only one of each.
-- So whoever hears a notice passes it on, unless somebody else was faster.
function ns.PassOn(notice)
	heard[notice.by] = GetTime()
	C_Timer.After(5 + math.random() * 55, function()
		local now, author = GetTime(), notice.by
		if not ns.db.share or now - lastPass < PASS_GAP or now - (known[author] or -PASS_AGAIN) < PASS_AGAIN then return end
		local head = table.concat({
			"C", VERSION, ns.server or "", (ns.faction or ""):sub(1, 1), author, notice.class or "", notice.channel, "",
		}, ";")
		local text = notice.text:gsub(";", ",")
		if #head + #text > MAX_BYTES then
			text = text:sub(1, MAX_BYTES - #head):gsub("[\192-\255]?[\128-\191]*$", "") -- no half letters
		end
		if Send(head .. text) then known[author], lastPass = now, now end
	end)
end

local function PassedOn(message, sender)
	local _, version, server, faction, author, class, channel, text = strsplit(";", message, 8)
	if not text or version ~= VERSION or faction ~= ns.faction:sub(1, 1) then return end
	author, channel = ns.Clean(author), ns.Clean(channel)
	if author == "" or strlenutf8(author) > 40 or strlenutf8(channel) > 40 then return end
	known[author] = GetTime()
	if GetTime() - (heard[author] or -PASS_AGAIN) < PASS_AGAIN then return end -- the player's own chat had the whole line
	local notice = ns.db.listen and author ~= ns.me and not C_FriendList.IsIgnored(author) and ns.Parse(text)
	if not notice then return end
	notice.server, notice.channel, notice.via = server, channel, sender
	notice.class = RAID_CLASS_COLORS[class] and class or nil
	ns.Keep(notice, author)
end

-- Asks everybody to repeat their notice. One call serves the whole channel.
function ns.CallNotices()
	if ns.db.share and GetTime() - lastCall > 600 and Send("?;" .. VERSION) then lastCall = GetTime() end
end

local function Received(prefix, message, _, sender)
	if prefix ~= PREFIX or issecretvalue(message) or issecretvalue(sender) then return end
	sender = sender:gsub("%-[^%-]*%d[^%-]*$", "") -- "First Surname-CAMWOW EU4 Realm 7"
	if sender == ns.me then return end
	if message:sub(1, 1) == "?" then
		lastCall = GetTime()
		if ns.db.notice.isPinned and GetTime() - lastPin > QUIET then
			lastPin = GetTime()
			C_Timer.After(math.random() * 20, Pin)
		end
		return
	end
	local passed, down = message:sub(1, 1) == "C", message:sub(1, 1) == "X"
	local key = passed and "C" .. sender or sender
	if C_FriendList.IsIgnored(sender) or not down and GetTime() - (lastFrom[key] or -10) < 10 then return end
	lastFrom[key] = GetTime()
	if passed then return PassedOn(message, sender) end
	known[sender] = GetTime()
	if down then
		ns.db.players[sender], ns.db.loose[sender] = nil, nil
		for _, guild in pairs(ns.db.guilds) do
			if guild.notice and guild.notice.pinned and guild.notice.by == sender then guild.notice = nil end
		end
		return ns.Refresh(true)
	end
	local notice = ns.Decode(message)
	if notice then ns.Keep(notice, sender) end
end
ns.On("CHAT_MSG_ADDON_LOGGED", Received)

ns.On("CHANNEL_PASSWORD_REQUEST", function(name)
	if name == channelName then StaticPopup_Hide("CHAT_CHANNEL_PASSWORD") end
end)

local function IsOurs(_, _, ...)
	return select(9, ...) == channelName
end

local function Join(try)
	if not ns.db.share or GetChannelName(channelName) > 0 then return end
	-- General and Trade come first, or they lose their usual numbers. Not everybody has them, though.
	if GetChannelName(1) == 0 and GetTime() - login < 120 then return C_Timer.After(10, function() Join(try) end) end
	JoinTemporaryChannel(channelName)
	C_Timer.After(5, function()
		if GetChannelName(channelName) > 0 then
			Pin()
			ns.Refresh()
		elseif try < 3 then
			channelName = CHANNEL .. try + 1
			Join(try + 1)
		end
	end)
end

function ns.IsConnected()
	return ns.db.share and GetChannelName(channelName) > 0
end

function ns.SetSharing(share)
	ns.db.share = share
	if share then return Join(1) end
	Send("X;" .. VERSION)
	LeaveChannelByName(channelName)
	ns.Refresh()
end

ns.On("PLAYER_LOGIN", function()
	C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
	ChatFrameUtil.AddMessageEventFilter("CHAT_MSG_CHANNEL_NOTICE", IsOurs)
	C_Timer.After(25, function() Join(1) end)
	C_Timer.NewTicker(REPEAT, Pin)
end)
