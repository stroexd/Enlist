-- The right-hand page: what the server says about a guild, next to what the guild says about itself.
local _, ns = ...

local page, INK, FADED, RED, GREEN = ns.window.page, ns.INK, ns.FADED, ns.RED, ns.GREEN
local LEFT, WIDTH, ROW = 26, 294, 16
local LEVELS = { { 1, 19 }, { 20, 39 }, { 40, 59 }, { 60, 99 } }

local scroll = CreateFrame("ScrollFrame", nil, page, "ScrollFrameTemplate")
scroll:SetPoint("TOPLEFT", LEFT, -18)
scroll:SetPoint("BOTTOMRIGHT", page, "BOTTOMLEFT", LEFT + WIDTH, 56)
scroll.ScrollBar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 5, -4)
scroll.ScrollBar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 5, 4)
scroll.ScrollBar:SetHideIfUnscrollable(true)
scroll:SetPanExtent(60)
local content = CreateFrame("Frame", nil, scroll)
content:SetWidth(WIDTH)
scroll:SetScrollChild(content)

local function Line(parent, font, color)
	local text = ns.Text(parent, font, color)
	text:SetWidth(WIDTH)
	return text
end

local function Block(heading)
	local block = CreateFrame("Frame", nil, content)
	block:SetWidth(WIDTH)
	local rule = block:CreateTexture(nil, "ARTWORK")
	rule:SetColorTexture(0.40, 0.26, 0.13, 0.55)
	rule:SetPoint("TOPLEFT")
	rule:SetSize(WIDTH, 1)
	block.heading = Line(block, "QuestFont_Large", RED)
	block.heading:SetPoint("TOPLEFT", 0, -8)
	block.heading:SetText(heading)
	return block
end

local title = Line(content, "QuestFont_Super_Huge")
title:SetWordWrap(false)
local headline = Line(content, "QuestFont_Large")
local detail = Line(content, "GameFontBlackSmall", FADED)
local help = Line(content, "QuestFont", INK)
help:SetSpacing(3)

-- Classes, levels and places of everybody online
local now = CreateFrame("Frame", nil, content)
now:SetSize(WIDTH, 26 + #LEVELS * ROW)
now.classes, now.levels, now.places = {}, {}, {}
for i = 1, #CLASS_SORT_ORDER do
	local icon = now:CreateTexture(nil, "ARTWORK")
	icon:SetSize(18, 18)
	icon:SetPoint("TOPLEFT", (i - 1) * 33, 0)
	local count = ns.Text(now, "GameFontBlackSmall", INK)
	count:SetPoint("LEFT", icon, "RIGHT", 2, 0)
	now.classes[i] = { icon = icon, count = count }
end
for i, range in ipairs(LEVELS) do
	local y = -26 - (i - 1) * ROW
	local label = ns.Text(now, "GameFontBlackSmall", FADED)
	label:SetPoint("TOPLEFT", 0, y)
	label:SetText(range[1] == 60 and "60" or range[1] .. "-" .. range[2])
	local strip = now:CreateTexture(nil, "ARTWORK")
	strip:SetPoint("LEFT", label, "LEFT", 38, 0)
	strip:SetHeight(9)
	local count = ns.Text(now, "GameFontBlackSmall", INK)
	count:SetPoint("LEFT", strip, "RIGHT", 4, 0)
	now.levels[i] = { strip = strip, count = count }
	local place = ns.Text(now, "GameFontBlackSmall", INK)
	place:SetPoint("TOPLEFT", 148, y)
	place:SetWidth(WIDTH - 148)
	place:SetWordWrap(false)
	now.places[i] = place
end

local notice = Block("Notice")
notice.facts = Line(notice, "GameFontBlackSmall", INK)
notice.facts:SetPoint("TOPLEFT", notice.heading, "BOTTOMLEFT", 0, -5)
notice.facts:SetSpacing(3)
notice.body = Line(notice, "QuestFont", INK)
notice.body:SetPoint("TOPLEFT", notice.facts, "BOTTOMLEFT", 0, -7)
notice.source = Line(notice, "GameFontBlackSmall", FADED)
notice.source:SetPoint("TOPLEFT", notice.body, "BOTTOMLEFT", 0, -6)
notice.discord = ns.Button(notice, "Copy Discord link", 130, function()
	ns.Copy("Discord link", "Press %s to copy the link from this notice, then paste it into your browser or Discord.", notice.link)
end)
notice.discord:SetPoint("TOPLEFT", notice.source, "BOTTOMLEFT", -2, -6)

local met = Block("You grouped with")
met.names = Line(met, "GameFontBlackSmall", INK)
met.names:SetPoint("TOPLEFT", met.heading, "BOTTOMLEFT", 0, -5)
met.names:SetSpacing(3)

local looks = Block("Your earlier looks")
looks:SetHeight(98)
looks.bars = {}
for i = 1, 10 do
	local strip = looks:CreateTexture(nil, "ARTWORK")
	strip:SetColorTexture(0.45, 0.28, 0.13, 0.85)
	strip:SetWidth(18)
	strip:SetPoint("BOTTOMLEFT", (i - 1) * 29 + 4, 26)
	local count = ns.Text(looks, "GameFontBlackSmall", INK)
	count:SetPoint("BOTTOM", strip, "TOP", 0, 1)
	local day = ns.Text(looks, "GameFontBlackSmall", FADED)
	day:SetPoint("TOP", strip, "BOTTOM", 0, -2)
	day:SetJustifyH("CENTER")
	looks.bars[i] = { strip = strip, count = count, day = day }
end

local roster = Block("")
roster.lines = {}
local function RosterLine(i)
	local line = CreateFrame("Button", nil, roster)
	line:SetSize(WIDTH, ROW)
	line:SetPoint("TOPLEFT", 0, -30 - (i - 1) * ROW)
	line.icon = line:CreateTexture(nil, "ARTWORK")
	line.icon:SetSize(14, 14)
	line.icon:SetPoint("LEFT")
	line.level = ns.Text(line, "GameFontBlackSmall", INK)
	line.level:SetPoint("LEFT", 20, 0)
	line.name = ns.Text(line, "GameFontBlackSmall", INK)
	line.name:SetPoint("LEFT", 40, 0)
	line.name:SetWidth(126)
	line.name:SetWordWrap(false)
	line.area = ns.Text(line, "GameFontBlackSmall", FADED)
	line.area:SetPoint("LEFT", 170, 0)
	line.area:SetPoint("RIGHT")
	line.area:SetWordWrap(false)
	local shine = line:CreateTexture(nil, "HIGHLIGHT")
	shine:SetAllPoints()
	shine:SetColorTexture(0.45, 0.28, 0.13, 0.18)
	line:SetScript("OnClick", function() ChatFrameUtil.SendTell(line.name:GetText()) end)
	line:SetScript("OnEnter", function()
		GameTooltip:SetOwner(line, "ANCHOR_RIGHT")
		GameTooltip:SetText("Click to whisper " .. line.name:GetText(), 1, 1, 1)
		GameTooltip:Show()
	end)
	line:SetScript("OnLeave", GameTooltip_Hide)
	roster.lines[i] = line
	return line
end

-- Everything on the page from top to bottom, each with the gap above it
local ORDER = {
	{ title, 4 }, { headline, 6 }, { detail, 4 }, { help, 12 }, { now, 10 },
	{ notice, 14 }, { met, 14 }, { looks, 14 }, { roster, 14 },
}

local function Only(...)
	for _, item in ipairs(ORDER) do item[1]:Hide() end
	for i = 1, select("#", ...) do select(i, ...):Show() end
end

local function Layout()
	local y = 0
	for _, item in ipairs(ORDER) do
		local part = item[1]
		if part:IsShown() then
			y = y + item[2]
			part:SetPoint("TOPLEFT", 0, -y)
			y = y + (part.GetStringHeight and part:GetStringHeight() or part:GetHeight())
		end
	end
	content:SetHeight(y + 4)
end

local function SetTop(name, line, color, note)
	for _, font in ipairs({ "QuestFont_Super_Huge", "QuestFont_Huge", "QuestFont_Large" }) do
		title:SetFontObject(font)
		title:SetTextColor(unpack(INK))
		title:SetText(name)
		if title:GetUnboundedStringWidth() <= WIDTH then break end
	end
	headline:SetText(line)
	headline:SetTextColor(unpack(color or FADED))
	detail:SetText(note)
end

local function FillNow(rows)
	local byClass, byArea, byLevel, areas = {}, {}, { 0, 0, 0, 0 }, {}
	for _, row in pairs(rows) do
		byClass[row.filename] = (byClass[row.filename] or 0) + 1
		byArea[row.area] = (byArea[row.area] or 0) + 1
		for i, range in ipairs(LEVELS) do
			if row.level >= range[1] and row.level <= range[2] then byLevel[i] = byLevel[i] + 1 end
		end
	end

	local slot = 0
	for _, class in ipairs(CLASS_SORT_ORDER) do
		if byClass[class] then
			slot = slot + 1
			now.classes[slot].icon:SetAtlas(GetClassAtlas(class))
			now.classes[slot].count:SetText(byClass[class])
		end
	end
	for i, class in ipairs(now.classes) do
		class.icon:SetShown(i <= slot)
		class.count:SetShown(i <= slot)
	end

	local most, level = math.max(1, unpack(byLevel)), UnitLevel("player")
	for i, part in ipairs(now.levels) do
		local own = level >= LEVELS[i][1] and level <= LEVELS[i][2]
		part.strip:SetWidth(math.max(1, byLevel[i] / most * 72))
		part.strip:SetColorTexture(own and 0.12 or 0.45, own and 0.40 or 0.28, own and 0.12 or 0.13, 0.85)
		part.count:SetText(byLevel[i])
	end

	for area, count in pairs(byArea) do areas[#areas + 1] = { area = area, count = count } end
	table.sort(areas, function(a, b)
		if a.count ~= b.count then return a.count > b.count end
		return a.area < b.area
	end)
	for i, place in ipairs(now.places) do
		place:SetText(areas[i] and areas[i].count .. "  " .. areas[i].area or "")
	end
end

local function FillNotice(data, claimed)
	local facts, roles = ns.Facts(data), ns.Names(ns.ROLES, data.roles)
	if roles ~= "" then facts[#facts + 1] = (data.kind == "player" and "Plays " or "Looking for ") .. roles:lower() end
	notice.facts:SetText(table.concat(facts, "\n"))
	notice.body:SetText(data.text)
	notice.source:SetText((data.pinned and ("Pinned by %s, %s"):format(data.by, ns.Ago(data.at))
		or ("%s in %s, %s%s"):format(data.by, data.channel or "chat", ns.Ago(data.at), data.via and ". Passed on by " .. data.via or ""))
		.. (claimed and (". The server has not listed %s in this guild yet."):format(data.by) or ""))
	local code = data.text:match("discord%.gg/([%w%-]+)") or data.text:match("discord%.com/invite/([%w%-]+)")
	notice.link = code and "https://discord.gg/" .. code
	notice.discord:SetShown(code ~= nil)
	notice:SetHeight(44 + notice.facts:GetStringHeight() + notice.body:GetStringHeight()
		+ notice.source:GetStringHeight() + (code and 30 or 0))
end

local function FillMet(people)
	local lines = {}
	for name, memory in pairs(people) do
		lines[#lines + 1] = name .. (memory.where and " in " .. memory.where or "") .. ", " .. ns.Ago(memory.at)
	end
	met.names:SetText(table.concat(lines, "\n"))
	met:SetHeight(32 + met.names:GetStringHeight())
end

local function FillLooks(history)
	local most = 1
	for _, look in ipairs(history) do most = math.max(most, look.count) end
	for i, bar in ipairs(looks.bars) do
		local look = history[i]
		bar.strip:SetShown(look ~= nil)
		bar.count:SetText(look and look.count or "")
		bar.day:SetText(look and date("%a\n%Hh", look.at) or "")
		if look then bar.strip:SetHeight(math.max(1, look.count / most * 28)) end
	end
end

local function FillRoster(heading, people)
	local rows = {}
	for _, row in pairs(people) do rows[#rows + 1] = row end
	table.sort(rows, function(a, b)
		if a.level ~= b.level then return a.level > b.level end
		return a.fullName < b.fullName
	end)
	roster.heading:SetText(heading)
	for i, row in ipairs(rows) do
		local line = roster.lines[i] or RosterLine(i)
		line.icon:SetAtlas(GetClassAtlas(row.filename))
		line.level:SetText(row.level)
		line.name:SetText(row.fullName)
		line.area:SetText(row.area)
		line:Show()
	end
	for i = #rows + 1, #roster.lines do roster.lines[i]:Hide() end
	roster:SetHeight(30 + #rows * ROW)
end

local function ShowGuild(entry)
	local guild, rows, near = entry.guild, ns.rows[entry.key], ns.near[entry.key]
	Only(title, headline, detail)
	if ns.IsAsking() and not rows then
		SetTop(guild.name, "Asking the server ...", FADED, "")
	elseif rows and #rows == 0 then
		SetTop(guild.name, "Nobody online", RED, "Try again at the hours you usually play.")
	elseif rows then
		local close = 0
		for _, row in ipairs(rows) do
			if math.abs(row.level - UnitLevel("player")) <= 5 then close = close + 1 end
		end
		SetTop(guild.name, ("%d%s online right now"):format(#rows, guild.more and "+" or ""), GREEN,
			("%s near your level. Looked %s."):format(close == 0 and "Nobody" or close, ns.Ago(guild.countAt)))
	elseif guild.countAt then
		SetTop(guild.name, ("%d online %s"):format(guild.count, ns.Ago(guild.countAt)), FADED, "Look again to see who is online now.")
	else
		SetTop(guild.name, "Not looked inside yet", FADED, "Look inside to see who is online.")
	end

	local people = rows or near
	if people and next(people) then
		FillNow(people)
		FillRoster(rows and "Who is online" or "Seen near your level", people)
		now:Show()
		roster:Show()
	end
	local data = ns.NoticeOf(entry)
	if data then
		FillNotice(data, data ~= guild.notice)
		notice:Show()
	end
	if guild.met then
		FillMet(guild.met)
		met:Show()
	end
	if guild.looks and #guild.looks > 1 then
		FillLooks(guild.looks)
		looks:Show()
	end
	Layout()
end

function page:ShowNotice(data, name, line, color, note)
	Only(title, headline, detail)
	SetTop(name, line, color, note)
	if data then
		FillNotice(data)
		notice:Show()
	end
	Layout()
end

local function ShowHelp(heading, text)
	Only(title, help)
	SetTop(heading)
	help:SetText(text)
	Layout()
end

function page:Fill(entry, view)
	if entry ~= self.entry or view ~= self.view then scroll:SetVerticalScroll(0) end
	self.entry, self.view = entry, view
	if view == "form" then
		ns.form:FillPreview()
	elseif not entry and view == "players" then
		ShowHelp("Looking for a guild", "Players who search for a guild, in chat or with a notice of their own.\n\nPick one to read more. If they sound like a good match, whisper them.")
	elseif not entry then
		ShowHelp("Look before you join", "Every guild promises to be active. This board lets you check.\n\nAsk for guilds near your level, then click one to see how many members are online right now, their classes and levels, and what they are doing.\n\nA red seal marks guilds with a notice. Your own notice goes on the third tab.")
	elseif entry.guild then
		ShowGuild(entry)
	elseif entry.player then
		local data = entry.notice
		local class = data.class and LOCALIZED_CLASS_NAMES_MALE[data.class] or ""
		self:ShowNotice(data, entry.name, strtrim((data.level and "Level " .. data.level .. " " or "") .. class), FADED, "Is looking for a guild.")
	else
		local data = entry.notice
		self:ShowNotice(data, entry.name, data.pinned and "Pinned notice" or "Notice from chat", FADED,
			(data.guild and ns.missed == data.guild:lower() and "Nobody from that guild is online right now."
			or data.guild and "Look inside to see whether %s is really in this guild."
			or data.missed and "The server knows no guild for %s, who may be offline by now."
			or "Find out which guild %s is in, then look inside."):format(entry.author))
	end
end

-- Buttons ------------------------------------------------------------------------------------------------------------

local function Author(entry)
	local data = ns.NoticeOf(entry)
	return data and data.by
end

local function Toggle(field)
	local guild = ns.window.selected.guild
	guild[field] = not guild[field] or nil
	if field == "hidden" then ns.window.news = true end
	ns.window:Update()
end

local look = ns.Button(page, "", 88, function() ns.Look(ns.window.selected) end)
local whisper = ns.Button(page, "", 106, function() ChatFrameUtil.SendTell(Author(ns.window.selected)) end)
local save = ns.Button(page, "", 56, function() Toggle("saved") end)
local hide = ns.Button(page, "", 56, function() Toggle("hidden") end)

function page:UpdateButtons(wait)
	local entry = ns.window.view ~= "form" and ns.window.selected or nil
	local guild = entry and entry.guild
	look:SetShown(entry and not entry.player)
	whisper:SetShown(entry and Author(entry) ~= nil)
	save:SetShown(guild ~= nil)
	hide:SetShown(guild ~= nil)
	if not entry then return end
	look:SetEnabled(wait == 0)
	look:SetText(wait > 0 and ("Wait %d s"):format(wait) or not guild and not entry.notice.guild and "Find guild" or guild and guild.countAt and "Look again" or "Look inside")
	whisper:SetText(entry.player and "Whisper" or "Whisper author")
	if guild then
		save:SetText(guild.saved and "Unsave" or "Save")
		hide:SetText(guild.hidden and "Unhide" or "Hide")
	end
	local x = LEFT - 4
	for _, button in ipairs({ look, whisper, save, hide }) do
		if button:IsShown() then
			button:SetPoint("BOTTOMLEFT", x, 24)
			x = x + button:GetWidth() + 2
		end
	end
end
