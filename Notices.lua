-- Turns a recruitment line from chat into the same tidy notice an addon user would pin.
local _, ns = ...

ns.LANGUAGES = {
	{ "EN", "English" }, { "DE", "German" }, { "FR", "French" }, { "ES", "Spanish" }, { "IT", "Italian" },
	{ "PT", "Portuguese" }, { "RU", "Russian" }, { "PL", "Polish" }, { "NL", "Dutch" }, { "SV", "Swedish" },
	{ "DA", "Danish" }, { "NO", "Norwegian" }, { "FI", "Finnish" }, { "CS", "Czech" }, { "HU", "Hungarian" },
	{ "RO", "Romanian" }, { "GR", "Greek" }, { "TR", "Turkish" },
}
ns.FOCUS = {
	{ "L", "Leveling" }, { "D", "Dungeons" }, { "R", "Raiding" }, { "P", "PvP" }, { "S", "Social" }, { "X", "Roleplay" },
}
ns.STYLES = { { "1", "Casual" }, { "2", "Semi-hardcore" }, { "3", "Hardcore" } }
ns.ROLES = { { "T", "Tank" }, { "H", "Healer" }, { "D", "Damage" } }
ns.DAYS = { "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" }

local function Set(words)
	local set = {}
	for word in words:gmatch("%S+") do set[word] = true end
	return set
end

local GUILD = Set("guild guilds guilde gilde gildi gilda guilda gildia gildii gildię hermandad clan gille kilta céh гильдия гильдию гильдии ги")
local SEEK = Set("lf lfg looking search searching seeking need wanting suche suchen sucht cherche cherchons recherche busco busca buscamos cerco cerca procuro procurando szukam szuka szukamy söker søker søger zoek zoekt ищу ищем etsin hledám keresek")
local MEMBERS = Set("members member players player people raiders spieler mitglieder mitspieler leute joueurs joueur membres jugadores miembros giocatori membri jogadores membros graczy spelare spillere spelers игроков игроки людей pelaajia hráče tagokat")
local RECRUIT = { "recruit", "recrut", "rekrut", "reclut", "rekryt", "toborz", "рекрут", "набор", "набира", "приглаша" }
local OTHER_NEEDS = Set("run group bank chat charter signature signatures sigs")
local JUNK = { "wts", "wtb", "wtt", "boost", "selling", "vends", "verkaufe", "prodam" }

local WORDS = {
	EN = "the and we are our for looking new join you your all with who guild welcome players active",
	DE = "und wir sucht suchen die der für eine mit uns noch auch gilde spieler euch ist oder alle gemütlich neue",
	FR = "et nous vous guilde pour les des une recrute avec joueurs ambiance sur est tous toutes bienvenus cherche notre dans niveau",
	ES = "y para los las una con buscamos jugadores hermandad somos el nuestra recluta reclutando gente española español",
	IT = "per gilda giocatori siamo cerchiamo il italiana ita con nuovi della tutti recluta",
	PT = "para guilda jogadores somos procuramos uma com brasileira br recrutando todos",
	PL = "gildia szukamy graczy polska polsk oraz się na rekrutuje i",
	NL = "nederlandse wij zoekt voor een spelers onze gezellige en",
	SV = "svensk svenska och söker spelare vi alla",
	DA = "dansk danske og søger spillere vi",
	NO = "norsk norske og søker spillere vi",
	FI = "suomi suomalainen kilta etsii pelaajia ja",
	CS = "cz sk česká hledáme hráče a",
	HU = "magyar céh keresünk tagokat és",
	RO = "romana romaneasca breasla cautam si",
	TR = "türk lonca oyuncu ve arıyoruz",
}
local CODES = {
	EN = "EN ENG", DE = "DE GER", FR = "FR", ES = "ES ESP", IT = "IT ITA", PT = "PT BR", RU = "RU RUS", PL = "PL", NL = "NL",
	SV = "SE SWE", DA = "DK", NO = "NO NOR", FI = "FI FIN", CS = "CZ SK", HU = "HU HUN", RO = "RO", GR = "GR", TR = "TR",
}
for code, words in pairs(WORDS) do WORDS[code] = Set(words) end
for code, words in pairs(CODES) do CODES[code] = Set(words) end

local DAYS = {}
for day, words in ipairs({
	"monday mondays montag montags lundi lundis lunes lunedì lunedi maandag poniedziałek måndag mandag понедельник пн",
	"tuesday tuesdays tue tues dienstag dienstags mardi mardis martes martedì martedi terça dinsdag wtorek tisdag tirsdag вторник вт",
	"wednesday wednesdays wed weds mittwoch mittwochs mercredi mercredis miércoles miercoles mercoledì mercoledi quarta woensdag środa onsdag среда среду ср",
	"thursday thursdays thu thur thurs donnerstag donnerstags jeudi jeudis jueves giovedì giovedi quinta donderdag czwartek torsdag четверг чт",
	"friday fridays fri freitag freitags vendredi vendredis viernes venerdì venerdi sexta vrijdag piątek fredag пятница пятницу пт",
	"saturday saturdays sat samstag samstags samedi samedis sábado sabado sabato zaterdag sobota lördag lørdag суббота субботу сб",
	"sunday sundays sun sonntag sonntags dimanche dimanches domingo domenica zondag niedziela söndag søndag воскресенье вс",
}) do
	for word in words:gmatch("%S+") do DAYS[word] = day end
end
-- Short forms double as everyday words, so they only count in their own language and in capitals.
local SHORT_DAYS = {
	EN = { Mon = 1 },
	DE = { Mo = 1, Di = 2, Mi = 3, Do = 4, Fr = 5, Sa = 6, So = 7, MO = 1, DI = 2, MI = 3, DO = 4, FR = 5, SA = 6, SO = 7 },
	FR = { Lun = 1, Mar = 2, Mer = 3, Jeu = 4, Ven = 5, Sam = 6, Dim = 7 },
	ES = { Lun = 1, Mar = 2, Mie = 3, Jue = 4, Vie = 5, Sab = 6, Dom = 7 },
}

local FOCUS = {
	L = { "level", "lvl", "montée de niveau", "leveo", "прокач" },
	D = { "dungeon", "donjon", "mazmorra", "masmorra", "instanz", "instance", "подзем", "dungi" },
	R = { "raid", "рейд", "progress", "onyxia", "hyjal" },
	P = { "pvp", "battleground", "warsong", "arathi", "пвп" },
	S = { "social", "chill", "friendly", "community", "convivial", "ambiance", "gemütlich", "amical", "amistos", "détend", "bonne humeur", "общени" },
	X = { "roleplay", "role play", "rollenspiel", "jeu de rôle", "roleo" },
}
local CASUAL = { "casual", "relax", "chill", "détend", "gemütlich", "entspannt", "tranquil", "laid back", "laid-back" }

local function HasAny(text, parts)
	for _, part in ipairs(parts) do
		if text:find(part, 1, true) then return true end
	end
end

function ns.Clean(text)
	text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]*:", ""):gsub("|r", "")
	text = text:gsub("|H.-|h(.-)|h", "%1"):gsub("|[TA].-|[ta]", ""):gsub("|K.-|k", "")
	text = text:gsub("{%a+%d?}", ""):gsub("|", "/"):gsub("%s+", " ")
	return strtrim(text)
end

-- Every run of letters, digits and non-ASCII bytes.
local function Tokens(text)
	local tokens = {}
	for token in text:gmatch("[%w\128-\255]+") do tokens[#tokens + 1] = token end
	return tokens
end

local function Language(text, tokens)
	if text:find("[\208\209]") then return "RU" end
	if text:find("[\206\207][\128-\191]") then return "GR" end
	local best, bestScore
	for code, words in pairs(WORDS) do
		local score = 0
		for _, token in ipairs(tokens) do
			if words[token:lower()] then score = score + 1 end
			if CODES[code][token] then score = score + 3 end
		end
		if score > 0 and (not best or score > bestScore or score == bestScore and code == "EN") then
			best, bestScore = code, score
		end
	end
	return best
end

local function Hour(hour, minute, pm)
	hour = tonumber(hour)
	if pm and hour < 12 then hour = hour + 12 end
	return hour <= 24 and format("%02d:%02d", hour % 24, tonumber(minute) or 0)
end

local function Hours(text)
	text = text:lower():gsub("\226\128[\147\148]", "-"):gsub("(%d)%s*uhr", "%1")
	text = text:gsub("(%d)h(%d%d)", "%1:%2"):gsub("(%d)h%f[^%w]", "%1:00")
	local h1, m1, h2, m2, tail = text:match("(%d%d?)[:%.](%d%d)%s*[%-to~àbisa]+%s*(%d%d?)[:%.](%d%d)%s*(%a*)")
	if not h1 then
		h1, h2, tail = text:match("%f[%d](%d%d?)%s*[%-~]%s*(%d%d?)%f[%D]%s*(%a*)")
		-- "20-23" is a time, "10-20" next to "levels" is not.
		if h1 and not (tail == "pm" or tail == "st" or tonumber(h1) >= 17 and tonumber(h2) <= 24) then h1 = nil end
	end
	if not h1 then return end
	local from, to = Hour(h1, m1, tail == "pm"), Hour(h2, m2, tail == "pm")
	if from and to and from ~= to then return from .. "-" .. to end
end

local function GuildName(text)
	local function Fits(name)
		name = name and strtrim(name)
		return name and #name >= 2 and strlenutf8(name) <= 24 and name:find("[%a\128-\255]") and name
	end
	local name = Fits(text:match("<+%s*([^<>]+)%s*>+")) or Fits(text:match("«%s*(.-)%s*»")) or Fits(text:match("„(.-)[“”\"]"))
		or Fits(text:match("\"([^\"]+)\"")) or Fits(text:match("“(.-)”"))
	if name then return name, true end
	for inside in text:gmatch("%[([^%[%]]+)%]") do
		local word = strtrim(inside)
		local isCode = #word <= 3 or word:upper() == word and #word <= 4
		if not isCode and Fits(word) then return word, true end
	end
	-- "Les raids en claquettes recrute !" names itself before the verb.
	local before = text:match("^(.-)%s+[Ii]s%s+[Rr]ecruit") or text:match("^(.-)%s+[Rr]ecrut") or text:match("^(.-)%s+[Rr]ekrut")
		or text:match("^(.-)%s+[Rr]eclut") or text:match("^(.-)%s+[Ss]ucht%s")
	if before and not before:find("[%.!%?:,]") then
		-- "Die Gilde Nachtwache", "Polska gildia Husaria": the name follows the word.
		for first, rest in before:gmatch("(%S+)%s*()") do
			if GUILD[first:lower()] then before = before:sub(rest) break end
		end
		return Fits(before), false
	end
end

-- "guild" when a guild looks for players, "player" when a player looks for a guild.
local function Kind(low, tokens)
	if HasAny(low, JUNK) then return end
	local named = low:find("<[^<>]+>")
	if low:find("any%s[%a%s]*guilds?%s[%a%s]*recruit") then return "player" end
	local guild, seek, members
	for i, token in ipairs(tokens) do
		local word = token:lower()
		if GUILD[word] then
			local after = tokens[i + 1] and tokens[i + 1]:lower()
			if OTHER_NEEDS[after] then return end
			guild = true
			for back = 1, 8 do
				local before = tokens[i - back]
				if before and SEEK[before:lower()] and not MEMBERS[after] then
					return not HasAny(low, RECRUIT) and "player" or "guild"
				end
			end
		end
		seek = seek or SEEK[word] or word == "lfm"
		members = members or MEMBERS[word]
	end
	if HasAny(low, RECRUIT) or seek and (named or guild and members) then return "guild" end
end

function ns.Parse(raw)
	local text = ns.Clean(raw)
	local low, tokens = text:lower(), Tokens(text)
	local kind = Kind(low, tokens)
	if not kind then return end

	local notice = { kind = kind, text = text, lang = Language(text, tokens), days = {}, hours = Hours(text) }
	if kind == "guild" then notice.guild, notice.sure = GuildName(text) end

	if kind == "player" then
		notice.level = tonumber(low:match("lvl%s*(%d%d?)") or low:match("level%s*(%d%d?)"))
		low = low:gsub("le?ve?l%s*%d+", "")
	end
	local focus = ""
	for _, entry in ipairs(ns.FOCUS) do
		if HasAny(low, FOCUS[entry[1]]) then focus = focus .. entry[1] end
	end
	local short = SHORT_DAYS[notice.lang]
	if low:find("%f[%a]mon[/,+&]") then notice.days[1] = true end
	for _, token in ipairs(tokens) do
		local day = DAYS[token:lower()] or short and short[token]
		if day then notice.days[day] = true end
		if token:lower() == "rp" and not focus:find("X") then focus = focus .. "X" end
	end
	notice.focus = focus
	notice.style = low:find("semi", 1, true) and "2" or HasAny(low, CASUAL) and "1" or low:find("hardcore", 1, true) and "3" or nil
	return notice
end

-- A guild looks for you, or the other way round. Pinned notices outrank what somebody shouted in chat.
function ns.Keep(notice, author)
	notice.by, notice.at = author, time()
	if notice.kind == "player" then
		local old = ns.db.players[author]
		if not (old and old.pinned and not notice.pinned) then ns.db.players[author] = notice end
	else
		local name = ns.guildOf[author] or notice.sure and notice.guild
		if not name then
			-- Waits under its author until the server tells us the guild.
			ns.db.loose[author] = notice
		elseif not ns.IsMine(name) then
			local guild = ns.Guild(name, true)
			if not (guild.notice and guild.notice.pinned and not notice.pinned) then guild.notice = notice end
			guild.seen = time()
		end
	end
	ns.Refresh()
end

-- "LookingForGroup 39": the number tells which of the many copies it is.
function ns.ChannelName(id)
	local _, name, copy = GetChannelName(id)
	return name and ((copy or 0) > 0 and name .. " " .. copy or name)
end

local function Heard(text, author, _, _, _, _, zoneChannel, id, channel, _, _, guid)
	if issecretvalue(text) or issecretvalue(author) then return end
	-- Zone channels only: a private channel may reach players of another ruleset.
	local server = zoneChannel ~= 0 and ns.ServerOf(guid)
	if server then ns.db.servers[server] = true end
	if not ns.db.listen or author == ns.me or C_FriendList.IsIgnored(author) then return end
	local notice = ns.Parse(text)
	if not notice then return end
	notice.channel = ns.ChannelName(id) or channel
	if guid and guid ~= "" then notice.class = select(2, GetPlayerInfoByGUID(guid)) end
	ns.Keep(notice, author)
	if server then ns.PassOn(notice) end
end
ns.On("CHAT_MSG_CHANNEL", Heard)
