-- The third tab: one form for both sides, read by everybody who runs Enlist. Nothing here whispers anyone.
local _, ns = ...

local INK, FADED, RED, GREEN = ns.INK, ns.FADED, ns.RED, ns.GREEN
local MAX_BYTES, RESEND = 150, 12

local form = CreateFrame("Frame", nil, ns.window.board)
ns.form = form
form:Hide()
form:SetPoint("TOPLEFT", 4, -4)
form:SetPoint("BOTTOMRIGHT", -4, 4)
local sheet = form:CreateTexture(nil, "BACKGROUND")
sheet:SetTexture(ns.MEDIA .. "Page")
sheet:SetAllPoints()

local timer
local function Changed()
	local data = ns.db.notice
	data.hours = data.from and data.to and data.from .. "-" .. data.to or nil
	if data.isPinned then
		if timer then timer:Cancel() end
		timer = C_Timer.NewTimer(RESEND, function() if data.isPinned then ns.SetPinned(true) end end)
	end
	form:FillPreview()
end

local function Label(text, y)
	local label = ns.Text(form, "GameFontBlackMedium", INK)
	label:SetPoint("TOPLEFT", 36, y)
	label:SetText(text)
	return label
end

local checks = {}
local function Check(template, size, text, x, y, get, set)
	local check = CreateFrame("CheckButton", nil, form, template)
	check:SetSize(size, size)
	check:SetPoint("LEFT", form, "TOPLEFT", x, y - 7)
	check.label = ns.Text(check, "GameFontBlack", INK)
	check.label:SetPoint("LEFT", check, "RIGHT", 2, 0)
	check.label:SetText(text)
	check:SetHitRectInsets(0, -check.label:GetStringWidth() - 4, 0, 0)
	check:SetScript("OnClick", function()
		PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
		set()
		Changed()
	end)
	check.get = get
	checks[#checks + 1] = check
	return check
end

local function LetterChecks(field, list, x, y, step, perRow)
	for index, entry in ipairs(list) do
		local letter, column = entry[1], (index - 1) % perRow
		Check("UICheckButtonTemplate", 24, entry[2], x + column * step, y - math.floor((index - 1) / perRow) * 24, function()
			return ns.db.notice[field]:find(letter, 1, true)
		end, function()
			local value = ns.db.notice[field]
			ns.db.notice[field] = value:find(letter, 1, true) and value:gsub(letter, "") or value .. letter
		end)
	end
end

local function Dropdown(x, y, width, field, default, fill)
	local dropdown = CreateFrame("DropdownButton", nil, form, "WowStyle1DropdownTemplate")
	dropdown:SetPoint("LEFT", form, "TOPLEFT", x, y - 7)
	dropdown:SetWidth(width)
	ns.SetupMenu(dropdown, function(_, root)
		local function Choice(text, value)
			root:CreateRadio(text, function() return ns.db.notice[field] == value end, function()
				ns.db.notice[field] = value
				Changed()
			end)
		end
		Choice(default, nil)
		fill(Choice, root)
	end)
	return dropdown
end

local heading = ns.Text(form, "QuestFont_Huge", INK)
heading:SetPoint("TOPLEFT", 36, -26)
heading:SetText("Put up your own notice")
local intro = ns.Text(form, "GameFontBlackSmall", FADED)
intro:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -4)
intro:SetText("Other Enlist users find it on their board while you are online. Nobody gets whispered.")

local function Kind(kind) return function() return ns.db.notice.kind == kind end, function() ns.db.notice.kind = kind end end
local asPlayer = Check("UIRadioButtonTemplate", 18, "I am looking for a guild", 36, -76, Kind("player"))
local asGuild = Check("UIRadioButtonTemplate", 18, "My guild is looking for members", 236, -76, Kind("guild"))

Label("Language", -110)
Dropdown(112, -110, 130, "lang", "Any", function(Choice, root)
	root:SetScrollMode(300)
	for _, entry in ipairs(ns.LANGUAGES) do Choice(entry[2], entry[1]) end
end)
Label("Style", -110):SetPoint("TOPLEFT", 268, -110)
Dropdown(316, -110, 150, "style", "Any", function(Choice)
	for _, entry in ipairs(ns.STYLES) do Choice(entry[2], entry[1]) end
end)

Label("Focus", -146)
LetterChecks("focus", ns.FOCUS, 108, -146, 124, 3)

Label("Days", -204)
for day, name in ipairs(ns.DAYS) do
	Check("UICheckButtonTemplate", 24, name, 108 + (day - 1) * 57, -204, function()
		return ns.db.notice.days[day]
	end, function()
		ns.db.notice.days[day] = not ns.db.notice.days[day] or nil
	end)
end

local function Hours(Choice, root)
	root:SetScrollMode(300)
	for half = 0, 47 do
		local text = ("%02d:%02d"):format(half / 2, half % 2 * 30)
		Choice(text, text)
	end
end
Label("Hours", -238)
Dropdown(112, -238, 90, "from", "Any", Hours)
Label("to", -238):SetPoint("TOPLEFT", 212, -238)
Dropdown(234, -238, 90, "to", "Any", Hours)
local serverTime = ns.Text(form, "GameFontBlackSmall", FADED)
serverTime:SetPoint("TOPLEFT", 334, -239)
serverTime:SetText("server time")

local roleLabel = Label("Roles", -272)
LetterChecks("roles", ns.ROLES, 108, -272, 124, 3)

Label("In your own words", -304)
local words = CreateFrame("ScrollFrame", nil, form, "InputScrollFrameTemplate")
words:SetPoint("TOPLEFT", 41, -328)
words:SetSize(436, 42)
words.CharCount:Hide()
words.EditBox:SetFontObject("GameFontHighlight")
words.EditBox:SetWidth(430)
words.EditBox:SetMaxBytes(MAX_BYTES + 1)
words.EditBox:HookScript("OnTextChanged", function(self, byUser)
	if not byUser then return end
	ns.db.notice.text = ns.Clean(self:GetText())
	Changed()
end)
local left = ns.Text(form, "GameFontBlackSmall", FADED)
left:SetPoint("TOPRIGHT", words, "TOPRIGHT", 4, 20)

-- Buttons ------------------------------------------------------------------------------------------------------------

local function Sentence(notice)
	local line = table.concat(ns.Facts(notice, true), ". ")
	local roles = ns.Names(ns.ROLES, notice.roles):lower()
	local tag = notice.lang and "[" .. notice.lang .. "] " or ""
	if notice.kind == "guild" then
		if roles ~= "" then line = line .. (line ~= "" and ". " or "") .. "Needs " .. roles end
		tag = ("%s<%s> is recruiting. "):format(tag, notice.guild)
	else
		if roles ~= "" then line = line .. (line ~= "" and ". " or "") .. "Plays " .. roles end
		tag = ("%sLevel %d %s looking for a guild. "):format(tag, notice.level, UnitClass("player"))
	end
	if #tag + #line + #notice.text > 245 then line = "" end -- the chat box ends at 255
	return strtrim(tag .. line .. (line ~= "" and ". " or "") .. notice.text)
end
ns.Sentence = Sentence

local function DiscordPost(notice)
	local title = {}
	if notice.kind == "guild" then title[1] = "<" .. notice.guild .. ">"
	else title[1] = ("Level %d %s looking for a guild"):format(notice.level, UnitClass("player")) end
	title[2] = UnitFactionGroup("player")
	if notice.style then title[#title + 1] = ns.Names(ns.STYLES, notice.style) end
	local lines = { ("**%s%s**"):format(notice.lang and "[" .. notice.lang .. "] " or "", table.concat(title, " | ")) }
	local function Add(name, value) if value ~= "" then lines[#lines + 1] = name .. ": " .. value end end
	Add("Focus", ns.Names(ns.FOCUS, notice.focus))
	Add("Hours", ns.Hours(notice))
	Add(notice.kind == "guild" and "Looking for" or "Plays", ns.Names(ns.ROLES, notice.roles))
	if notice.text ~= "" then lines[#lines + 1] = notice.text end
	lines[#lines + 1] = "In game: " .. ns.me
	return table.concat(lines, "\n")
end
ns.DiscordPost = DiscordPost

local pin = ns.Button(form, "", 140, function() ns.SetPinned(not ns.db.notice.isPinned) end)
pin:SetPoint("BOTTOMLEFT", 34, 26)

-- Opens the chat box with the line in it. Sending it stays in the player's hands.
local say = ns.Button(form, "Say in chat", 110, function(self)
	MenuUtil.CreateContextMenu(self, function(_, root)
		root:CreateTitle("Fill the chat box for")
		local channels = { GetChannelList() }
		for i = 1, #channels, 3 do
			local id, name = GetChannelName(channels[i]) -- with the number of the copy, unlike the list itself
			if name and not name:find("^EnlistBoard") then
				root:CreateButton(id .. ". " .. name, function() ChatFrameUtil.OpenChat("/" .. id .. " " .. Sentence(ns.MyNotice())) end)
			end
		end
	end)
end)
say:SetPoint("LEFT", pin, "RIGHT", 6, 0)
local copy = ns.Button(form, "Copy for Discord", 130, function()
	ns.Copy("Copy for Discord", "Press %s to copy your notice, then paste it into the recruitment channel of your Discord server.", DiscordPost(ns.MyNotice()))
end)
copy:SetPoint("LEFT", say, "RIGHT", 6, 0)

function form:Refresh()
	local data, guild = ns.db.notice, GetGuildInfo("player")
	for _, check in ipairs(checks) do check:SetChecked(check.get() and true or false) end
	asGuild:SetEnabled(guild ~= nil)
	asGuild:SetAlpha(guild and 1 or 0.45)
	roleLabel:SetText(data.kind == "guild" and "Needed" or "I play")
	left:SetText(MAX_BYTES - #data.text .. " left")
	local ready = ns.MyNotice() ~= nil
	pin:SetText(data.isPinned and "Take it down" or "Pin to the board")
	pin:SetEnabled(ready)
	say:SetEnabled(ready)
	copy:SetEnabled(ready)
end

form:SetScript("OnShow", function(self)
	local data = ns.db.notice
	if data.kind == "guild" and not GetGuildInfo("player") then data.kind = "player" end
	words.EditBox:SetText(data.text)
end)

function form:FillPreview()
	self:Refresh()
	local notice, pinned, connected = ns.MyNotice(), ns.db.notice.isPinned, ns.IsConnected()
	ns.window.page:ShowNotice(notice, notice and notice.guild or ns.me,
		not pinned and "Not pinned yet" or connected and "On the board" or "Waiting for the board", pinned and connected and GREEN or RED,
		not pinned and "This is what others will see."
		or connected and "It stays up while you are online. Changes go out by themselves."
		or ns.db.share and "The shared channel is not joined yet. Your notice goes out as soon as it is."
		or "Exchanging notices is switched off in the settings (the gear), so nobody sees it.")
end
