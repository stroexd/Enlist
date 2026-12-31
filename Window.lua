local ADDON, ns = ...

local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"
local INK, FADED, RED, GREEN = { 0.15, 0.09, 0.04 }, { 0.30, 0.20, 0.10 }, { 0.52, 0.10, 0.06 }, { 0.12, 0.34, 0.10 }
ns.MEDIA, ns.INK, ns.FADED, ns.RED, ns.GREEN = MEDIA, INK, FADED, RED, GREEN

function ns.Text(parent, font, color)
	local text = parent:CreateFontString(nil, "ARTWORK", font)
	text:SetJustifyH("LEFT")
	if color then text:SetTextColor(unpack(color)) end
	return text
end

function ns.Button(parent, label, width, onClick)
	local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	button:SetSize(width, 24)
	button:SetText(label)
	button:SetScript("OnClick", onClick)
	return button
end

-- A menu asks for its current choice right away, so it has to wait for the saved settings.
function ns.SetupMenu(dropdown, fill)
	ns.On("PLAYER_LOGIN", function() dropdown:SetupMenu(fill) end)
end

function ns.Ago(at)
	local seconds = time() - at
	if seconds < 90 then return "just now" end
	if seconds < 3600 then return ("%d min ago"):format(seconds / 60) end
	if seconds < 86400 then return ("%d h ago"):format(seconds / 3600) end
	local days = math.floor(seconds / 86400)
	return days == 1 and "yesterday" or days .. " days ago"
end

local function Names(list, letters)
	local names = {}
	for _, entry in ipairs(list) do
		if letters and letters:find(entry[1], 1, true) then names[#names + 1] = entry[2] end
	end
	return table.concat(names, ", ")
end
ns.Names = Names

function ns.Hours(notice)
	local days = {}
	for day = 1, 7 do
		if notice.days[day] then days[#days + 1] = ns.DAYS[day] end
	end
	return strtrim(table.concat(days, ", ") .. " " .. (notice.hours or ""))
end

-- { "French · Semi-hardcore", "Raiding, Dungeons", "Wed, Sun 21:00-23:30" }
function ns.Facts(notice, withoutLanguage)
	local language, style = withoutLanguage and "" or Names(ns.LANGUAGES, notice.lang), Names(ns.STYLES, notice.style)
	local facts = {}
	for _, fact in ipairs({
		language .. (language ~= "" and style ~= "" and " · " or "") .. style,
		Names(ns.FOCUS, notice.focus),
		ns.Hours(notice),
	}) do
		if fact ~= "" then facts[#facts + 1] = fact end
	end
	return facts
end

-- What the board shows -----------------------------------------------------------------------------------------------

local function Matches(notice, filter)
	if filter.lang and not (notice and notice.lang == filter.lang) then return end
	if filter.focus and not (notice and notice.focus:find(filter.focus, 1, true)) then return end
	return true
end

local function Rank(guild, key, notice)
	local rank = 0
	if notice then rank = rank + (guild.notice and guild.notice.pinned and 40 or 25) end
	if guild.met then rank = rank + 30 end
	if ns.near[key] then rank = rank + 5 + 2 * CountTable(ns.near[key]) end
	if guild.count then rank = rank + math.min(guild.count, 50) / 10 end
	return rank - math.min(time() - guild.seen, 864000) / 86400
end

local function Ignored(notice)
	return C_FriendList.IsIgnored(notice.by) or notice.via and C_FriendList.IsIgnored(notice.via)
end

local function Reachable(notice)
	-- A pinned request repeats every five minutes for as long as its author is online.
	if Ignored(notice) or notice.pinned and notice.kind == "player" and time() - notice.at > 1200 then return end
	return not notice.server or notice.server == "" or ns.db.servers[notice.server]
end

-- Notices that name a guild while the server has not listed their author in it yet, the newest one for each guild.
local function Claims()
	local claims = {}
	for _, notice in pairs(ns.db.loose) do
		local key = notice.guild and Reachable(notice) and notice.guild:lower()
		if key and not (claims[key] and claims[key].at > notice.at) then claims[key] = notice end
	end
	return claims
end

-- What hangs on a card: the guild's own notice, or else a claim.
function ns.NoticeOf(entry)
	return entry.guild and (entry.guild.notice or Claims()[entry.key]) or entry.notice
end

local function Collect(view, search)
	local filter, list = ns.db.filter, {}
	if view == "players" then
		for author, notice in pairs(ns.db.players) do
			if Matches(notice, filter) and Reachable(notice) and author:lower():find(search, 1, true) then
				list[#list + 1] = { player = author, name = author, notice = notice, rank = notice.at }
			end
		end
	else
		local mine, claims = GetGuildInfo("player"), Claims()
		for key, guild in pairs(ns.db.guilds) do
			if guild.notice and Ignored(guild.notice) then guild.notice = nil end
			local notice = guild.notice or claims[key]
			local show = filter.show == "all" and not guild.hidden or filter.show == "notice" and notice and not guild.hidden
				or filter.show == "met" and guild.met or filter.show == "saved" and guild.saved or filter.show == "hidden" and guild.hidden
			if show and guild.name ~= mine and Matches(notice, filter) and key:find(search, 1, true) then
				list[#list + 1] = { key = key, name = guild.name, guild = guild, rank = Rank(guild, key, notice) }
			end
		end
		if filter.show == "all" or filter.show == "notice" then
			for author, notice in pairs(ns.db.loose) do
				local name = notice.guild or "Notice by " .. author
				local key = name:lower()
				local shown = notice.guild and (ns.db.guilds[key] or claims[key] ~= notice)
				if not shown and Matches(notice, filter) and Reachable(notice) and key:find(search, 1, true) then
					list[#list + 1] = { author = author, name = name, notice = notice, rank = notice.pinned and 38 or 20 }
				end
			end
		end
	end
	table.sort(list, function(a, b)
		if a.rank ~= b.rank then return a.rank > b.rank end
		return a.name < b.name
	end)
	return list
end

-- Cards --------------------------------------------------------------------------------------------------------------

local CARD_WIDTH, CARD_HEIGHT = 246, 104

local function CardStatus(entry)
	local guild = entry.guild
	if not guild then
		local level, ago = entry.notice.level, ns.Ago(entry.notice.at)
		if entry.player then return level and ("Level %d, %s"):format(level, ago) or ago, FADED end
		return (entry.notice.pinned and "Pinned " or "In chat ") .. ago, FADED
	end
	if guild.countAt and time() - guild.countAt < 3600 then
		if guild.count == 0 then return "Nobody online, looked " .. ns.Ago(guild.countAt), RED end
		return ("%d%s online"):format(guild.count, guild.more and "+" or ""), GREEN
	end
	local near = ns.near[entry.key]
	if near then
		local count = CountTable(near)
		return count == 1 and "1 player near your level" or count .. " players near your level", GREEN
	end
	return "Last seen " .. ns.Ago(guild.seen), FADED
end

local function CardClasses(entry)
	local classes = {}
	for _, row in pairs(entry.key and (ns.rows[entry.key] or ns.near[entry.key]) or {}) do
		classes[#classes + 1] = row.filename
	end
	table.sort(classes)
	return classes
end

local Card = {}

function Card:Create()
	Mixin(self, Card)
	self:SetSize(CARD_WIDTH, CARD_HEIGHT)
	self.paper = self:CreateTexture(nil, "BACKGROUND")
	self.paper:SetSize(256, 128)
	self.paper:SetPoint("TOPLEFT", -6, 12)
	self.paper:SetTexture(MEDIA .. "Cards")
	self.glow = self:CreateTexture(nil, "BORDER")
	self.glow:SetAllPoints(self.paper)
	self.glow:SetTexture(MEDIA .. "Cards")
	self.glow:SetBlendMode("ADD")
	self.title = ns.Text(self, "QuestFont_Large", INK)
	self.title:SetPoint("TOPLEFT", 12, -14)
	self.title:SetPoint("RIGHT", -30, 0)
	self.title:SetWordWrap(false)
	self.status = ns.Text(self, "GameFontBlackSmall")
	self.status:SetPoint("TOPLEFT", self.title, "BOTTOMLEFT", 0, -3)
	self.facts = ns.Text(self, "GameFontBlackSmall", INK)
	self.facts:SetPoint("TOPLEFT", self.status, "BOTTOMLEFT", 0, -5)
	self.facts:SetPoint("RIGHT", -14, 0)
	self.facts:SetMaxLines(3)
	self.facts:SetSpacing(2)
	self.seal = self:CreateTexture(nil, "ARTWORK")
	self.seal:SetSize(28, 28)
	self.seal:SetPoint("TOPRIGHT", -8, -8)
	self.icons = {}
	for i = 1, 11 do
		local icon = self:CreateTexture(nil, "ARTWORK")
		icon:SetSize(16, 16)
		icon:SetPoint("BOTTOMLEFT", 12 + (i - 1) * 19, 14)
		self.icons[i] = icon
	end
	self:SetScript("OnClick", self.Click)
	self:SetScript("OnEnter", function() self.hover = true self:Refresh() end)
	self:SetScript("OnLeave", function() self.hover = nil self:Refresh() end)
end

function Card:Refresh()
	local entry = self.entry
	local guild = entry.guild
	local notice = ns.NoticeOf(entry)
	self.title:SetText(entry.name)
	local status, color = CardStatus(entry)
	self.status:SetText(status)
	self.status:SetTextColor(unpack(color))
	self.seal:SetShown(notice ~= nil)
	if entry.player and notice.class then
		self.seal:SetAtlas(GetClassAtlas(notice.class))
	else
		self.seal:SetTexture(MEDIA .. "Seal")
		self.seal:SetTexCoord(0, 1, 0, 1)
	end

	local text = ""
	if notice then
		text = table.concat(ns.Facts(notice), "\n")
		if text == "" then text = notice.text end
	elseif guild and guild.met then
		text = "You grouped with " .. next(guild.met)
	end
	self.facts:SetText(text)
	local classes = text == "" and CardClasses(entry) or {}
	for i, icon in ipairs(self.icons) do
		icon:SetShown(classes[i] ~= nil)
		if classes[i] then icon:SetAtlas(GetClassAtlas(classes[i])) end
	end
	local selected = ns.window.selected
	self.glow:SetAlpha(selected and selected.name == entry.name and 0.30 or self.hover and 0.14 or 0)
end

function Card:Click()
	PlaySound(SOUNDKIT.IG_ABILITY_PAGE_TURN)
	ns.Select(self.entry)
	if not self.entry.player then ns.Look(self.entry) end
end

-- One click on a card is also the click the server needs.
function ns.Look(entry)
	if entry.author and not entry.notice.guild then return ns.AskPlayer(entry.author) end
	return ns.AskGuild(entry.name)
end

function ns.Select(entry)
	ns.window.selected = entry
	ns.window:Update()
end

local function InitCard(card, entry, index)
	if not card.paper then Card.Create(card) end
	card.entry = entry
	local cell = (entry.name:byte(1) + #entry.name * 3 + entry.name:byte(-1)) % 8
	local left, top = cell % 2 / 2, math.floor(cell / 2) / 4
	card.paper:SetTexCoord(left, left + 0.5, top, top + 0.25)
	card.glow:SetTexCoord(left, left + 0.5, top, top + 0.25)
	card:Refresh()
end

-- The window ---------------------------------------------------------------------------------------------------------

local window = CreateFrame("Frame", "EnlistFrame", UIParent, "PortraitFrameTemplate")
ns.window = window
window:Hide()
window:SetSize(900, 566)
window:SetPoint("CENTER")
window:SetToplevel(true)
window:EnableMouse(true)
window:SetMovable(true)
window:SetClampedToScreen(true)
window:SetTitle("Enlist")
window.CloseButton:SetScript("OnClick", function() window:Hide() end) -- the template's own way is refused in combat
window:SetPortraitTextureRaw(MEDIA .. "Icon")
local round = window.PortraitContainer:CreateMaskTexture()
round:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
round:SetAllPoints(window.PortraitContainer.portrait)
window.PortraitContainer.portrait:AddMaskTexture(round)
table.insert(UISpecialFrames, "EnlistFrame")

window.TitleContainer:EnableMouse(true)
window.TitleContainer:RegisterForDrag("LeftButton")
window.TitleContainer:SetScript("OnDragStart", function() window:StartMoving() end)
window.TitleContainer:SetScript("OnDragStop", function()
	window:StopMovingOrSizing()
	local point, _, relative, x, y = window:GetPoint()
	ns.db.position = { point, relative, x, y }
end)

local search = CreateFrame("EditBox", nil, window, "SearchBoxTemplate")
search:SetSize(196, 22)
search:SetPoint("TOPLEFT", 76, -33)
search.Instructions:SetText("Guild name")
search:HookScript("OnTextChanged", function() window.stale = true ns.Refresh() end)
search:SetScript("OnEnterPressed", function(self)
	local name = strtrim(self:GetText())
	if window.view == "guilds" and name ~= "" and not ns.AskGuild(name) then return end
	self:ClearFocus()
end)

local nearby = ns.Button(window, "", 200, function() ns.AskNearby() end)
nearby:SetPoint("LEFT", search, "RIGHT", 12, 0)
nearby:SetScript("OnEnter", function(self)
	GameTooltip:SetOwner(self, "ANCHOR_TOP")
	GameTooltip:SetText("Ask the server")
	GameTooltip:AddLine(("Shows guilds with members online between level %d and %d. Every click finds more."):format(ns.LevelRange()), 1, 1, 1, true)
	GameTooltip:Show()
end)
nearby:SetScript("OnLeave", GameTooltip_Hide)

local filter = CreateFrame("DropdownButton", nil, window, "WowStyle1FilterDropdownTemplate")
filter:SetPoint("LEFT", nearby, "RIGHT", 14, 0)
ns.SetupMenu(filter, function(_, root)
	local function Choice(menu, field, text, value)
		menu:CreateRadio(text, function() return ns.db.filter[field] == value end, function()
			ns.db.filter[field] = value
			window.stale = true
			ns.Refresh()
		end)
	end
	if window.view ~= "players" then
		root:CreateTitle("Show")
		Choice(root, "show", "All guilds", "all")
		Choice(root, "show", "Guilds with a notice", "notice")
		Choice(root, "show", "Guilds I grouped with", "met")
		Choice(root, "show", "Saved guilds", "saved")
		Choice(root, "show", "Hidden guilds", "hidden")
		root:CreateDivider()
	end
	local languages = root:CreateButton("Language")
	Choice(languages, "lang", "Any", nil)
	for _, entry in ipairs(ns.LANGUAGES) do Choice(languages, "lang", entry[2], entry[1]) end
	local focus = root:CreateButton("Focus")
	Choice(focus, "focus", "Any", nil)
	for _, entry in ipairs(ns.FOCUS) do Choice(focus, "focus", entry[2], entry[1]) end
end)
filter:SetIsDefaultCallback(function()
	return ns.db.filter.show == "all" and not ns.db.filter.lang and not ns.db.filter.focus
end)
filter:SetDefaultCallback(function()
	ns.db.filter = { show = "all" }
	window.stale = true
	ns.Refresh()
end)

local gear = CreateFrame("Button", nil, window)
gear:SetSize(18, 18)
gear:SetPoint("TOPRIGHT", -14, -35)
gear:SetNormalAtlas("questlog-icon-setting")
gear:SetHighlightAtlas("questlog-icon-setting", "ADD")
gear:SetScript("OnClick", function(self)
	MenuUtil.CreateContextMenu(self, function(_, root)
		root:CreateTitle("Settings")
		root:CreateCheckbox("Collect notices from chat channels", function() return ns.db.listen end, function() ns.db.listen = not ns.db.listen end)
		root:CreateCheckbox("Exchange notices with other Enlist users", function() return ns.db.share end, function() ns.SetSharing(not ns.db.share) end)
	end)
end)
local report = CreateFrame("Button", nil, window)
report:SetPoint("RIGHT", gear, "LEFT", -12, 0)
report:SetNormalFontObject("GameFontNormalSmall")
report:SetHighlightFontObject("GameFontHighlightSmall")
report:SetText("Report a bug")
report:SetSize(report:GetTextWidth(), 18)
report:SetScript("OnClick", function() ns.Report() end)

local board = CreateFrame("Frame", nil, window, "InsetFrameTemplate")
board:SetPoint("TOPLEFT", 6, -64)
board:SetPoint("BOTTOMLEFT", 6, 28)
board:SetWidth(536)
window.board = board
local wood = board:CreateTexture(nil, "BACKGROUND", nil, 1)
wood:SetTexture(MEDIA .. "Board", "REPEAT", "REPEAT")
wood:SetHorizTile(true)
wood:SetVertTile(true)
wood:SetPoint("TOPLEFT", 3, -3)
wood:SetPoint("BOTTOMRIGHT", -3, 3)

local box = CreateFrame("Frame", nil, board, "WowScrollBoxList")
box:SetPoint("TOPLEFT", 4, -4)
box:SetPoint("BOTTOMRIGHT", -20, 4)
local bar = CreateFrame("EventFrame", nil, board, "MinimalScrollBar")
bar:SetPoint("TOPLEFT", box, "TOPRIGHT", 4, -4)
bar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 4, 4)
bar:SetHideIfUnscrollable(true)
local view = CreateScrollBoxListGridView(2, 12, 6, 6, 4, 8, 8)
view:SetElementSize(CARD_WIDTH, CARD_HEIGHT)
view:SetElementInitializer("Button", InitCard)
ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, view)

local empty = ns.Text(board, "GameFontHighlight")
empty:SetPoint("CENTER", 0, 20)
empty:SetWidth(340)
empty:SetJustifyH("CENTER")

local page = CreateFrame("Frame", nil, window)
page:SetPoint("TOPLEFT", board, "TOPRIGHT", 2, 0)
page:SetPoint("BOTTOMRIGHT", -6, 28)
page.wood = page:CreateTexture(nil, "BACKGROUND", nil, 1)
page.wood:SetTexture(MEDIA .. "Board", "REPEAT", "REPEAT")
page.wood:SetHorizTile(true)
page.wood:SetVertTile(true)
page.wood:SetAllPoints()
page.paper = page:CreateTexture(nil, "BORDER")
page.paper:SetTexture(MEDIA .. "Page")
page.paper:SetPoint("TOPLEFT", 0, 2)
page.paper:SetPoint("BOTTOMRIGHT", 2, -4)
window.page = page

local status = ns.Text(window, "GameFontHighlightSmall")
status:SetPoint("BOTTOMLEFT", 14, 10)

-- The three tabs on the right edge -----------------------------------------------------------------------------------

local tabs = {}
for index, info in ipairs({
	{ "guilds", "Guilds", "Interface\\Icons\\INV_Shirt_GuildTabard_01" },
	{ "players", "Players looking for a guild", "Interface\\Icons\\INV_Misc_GroupLooking" },
	{ "form", "Your notice", "Interface\\Icons\\INV_Scroll_03" },
}) do
	local tab = CreateFrame("Frame", nil, window, "LargeSideTabButtonTemplate")
	tab.view, tab.tooltipText = info[1], info[2]
	tab.Icon:SetTexture(info[3])
	tab:SetFillToInterior(true, 34)
	tab:SetPoint("TOPLEFT", window, "TOPRIGHT", 0, -64 - (index - 1) * (tab:GetHeight() + 6))
	tab:SetCustomOnMouseUpHandler(function(_, button, inside)
		if button == "LeftButton" and inside then ns.Open(tab.view) end
	end)
	tabs[index] = tab
end

function ns.Open(view)
	window.view, window.selected, window.stale = view, nil, true
	search:SetText("")
	search.Instructions:SetText(view == "players" and "Player name" or "Guild name")
	window:Update()
end

local function UpdateButton()
	local wait = math.ceil(ns.WaitTime())
	nearby:SetEnabled(wait == 0)
	nearby:SetText(wait == 0 and "Guilds near my level" or ("Ask again in %d s"):format(wait))
	if page.UpdateButtons then page:UpdateButtons(wait) end
end

function window:Update()
	if not self:IsVisible() then return end
	local onBoard = self.view ~= "form"
	for _, tab in ipairs(tabs) do tab:SetChecked(tab.view == self.view) end
	for _, part in ipairs({ search, filter, box }) do part:SetShown(onBoard) end
	if not onBoard then bar:Hide() end
	nearby:SetShown(self.view == "guilds")
	ns.form:SetShown(not onBoard)

	if onBoard and (self.stale or self.news and not board:IsMouseOver()) then
		local keep = not self.stale
		self.stale, self.news = nil, nil
		local list = Collect(self.view, search:GetText():lower())
		self.shown = #list
		box:SetDataProvider(CreateDataProvider(list), keep)
	elseif onBoard then
		box:ForEachFrame(Card.Refresh)
	end
	empty:SetShown(onBoard and self.shown == 0)
	local f, typed = ns.db.filter, strtrim(search:GetText()):lower()
	if f.lang or f.focus or self.view == "guilds" and f.show ~= "all" then
		empty:SetText("Nothing matches your filter. Language and focus are only known from notices.")
	elseif self.view == "players" then
		empty:SetText(typed ~= "" and "Nobody with that name is looking for a guild."
			or "Nobody is looking for a guild right now. Requests from chat and from other Enlist users show up here.")
	elseif ns.IsAsking() then
		empty:SetText("Asking the server ...")
	elseif typed ~= "" and typed == (GetGuildInfo("player") or ""):lower() then
		empty:SetText("That is your own guild. The board only shows the others.")
	elseif ns.missed and ns.missed == typed then
		empty:SetText("Nobody from a guild with that name is online right now.")
	elseif typed ~= "" then
		empty:SetText("Not on your board yet. Press Enter to ask the server for this guild. It answers one question every five seconds.")
	else
		empty:SetText("Nothing here yet. Ask the server for guilds near your level, or type a name and press Enter.")
	end

	if ns.failed then
		status:SetText("The server did not answer. Try again in a moment.")
	elseif not onBoard then
		status:SetText("")
	elseif self.view == "players" then
		status:SetText(self.shown == 1 and "1 player" or self.shown .. " players")
	else
		status:SetText(self.shown == 1 and "1 guild" or self.shown .. " guilds")
	end
	filter:ValidateResetState()
	page:Show()
	page:Fill(self.selected, self.view)
	UpdateButton()
end

window:SetScript("OnShow", function(self)
	PlaySound(SOUNDKIT.IG_QUEST_LOG_OPEN)
	local position = ns.db.position
	if position and not self.placed then
		self:ClearAllPoints()
		self:SetPoint(position[1], UIParent, position[2], position[3], position[4])
	end
	self.placed = true
	self.view, self.stale = self.view or "guilds", true
	-- Opening the window is a click too, so the board never starts empty.
	if self.view == "guilds" and not next(ns.near) then ns.AskNearby() end
	ns.CallNotices()
	self:Update()
	self.ticker = C_Timer.NewTicker(0.25, function()
		if self.news and self.view ~= "form" and not board:IsMouseOver() then self:Update() else UpdateButton() end
	end)
end)
window:SetScript("OnHide", function(self)
	PlaySound(SOUNDKIT.IG_QUEST_LOG_CLOSE)
	self.ticker:Cancel()
end)
