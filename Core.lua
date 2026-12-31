local ADDON, ns = ...

local DAY = 86400

local defaults = {
	guilds = {},
	loose = {},
	players = {},
	servers = {},
	filter = { show = "all" },
	notice = { kind = "player", focus = "", roles = "", days = {}, text = "" },
	listen = true,
	share = true,
}

local handlers = {}
local frame = CreateFrame("Frame")

function ns.On(event, handler)
	if not handlers[event] then
		handlers[event] = {}
		frame:RegisterEvent(event)
	end
	table.insert(handlers[event], handler)
end

frame:SetScript("OnEvent", function(_, event, ...)
	for _, handler in ipairs(handlers[event]) do
		securecallfunction(handler, ...)
	end
end)

function ns.Print(text)
	print("|cffe5b567Enlist:|r " .. text)
end

local waiting
function ns.Refresh(news)
	if news and ns.window then ns.window.news = true end
	if waiting or not (ns.window and ns.window:IsVisible()) then return end
	waiting = true
	C_Timer.After(0, function()
		waiting = false
		ns.window:Update()
	end)
end

function ns.Guild(name, create)
	local key = name:lower()
	local guild = ns.db.guilds[key]
	if not guild and create then
		guild = { name = name, seen = time() }
		ns.db.guilds[key] = guild
	end
	return guild
end

function ns.IsMine(guildName)
	return guildName == GetGuildInfo("player")
end

-- "Player-6945-0BCA1D3D": players met in the same world share our ruleset, whatever their server number.
function ns.ServerOf(guid)
	return guid and guid:match("^Player%-(%d+)%-")
end

local function Prune()
	local now = time()
	for key, guild in pairs(ns.db.guilds) do
		if guild.notice and now - guild.notice.at > 3 * DAY then guild.notice = nil end
		if not (guild.saved or guild.hidden or guild.met) and now - guild.seen > 14 * DAY then
			ns.db.guilds[key] = nil
		end
	end
	for _, notices in ipairs({ ns.db.players, ns.db.loose }) do
		for author, notice in pairs(notices) do
			if now - notice.at > 3 * DAY then notices[author] = nil end
		end
	end
end

ns.On("ADDON_LOADED", function(name)
	if name ~= ADDON then return end
	EnlistDB = EnlistDB or {}
	ns.db = EnlistDB
	for key, value in pairs(defaults) do
		if ns.db[key] == nil then ns.db[key] = value end
	end
	Prune()
end)

ns.On("PLAYER_LOGIN", function()
	ns.me = GetUnitName("player")
	ns.server = ns.ServerOf(UnitGUID("player"))
	ns.faction = UnitFactionGroup("player")
	if ns.server then ns.db.servers[ns.server] = true end
end)

-- People you shared a group with are the best reason to look at a guild.
local function RememberGroup()
	if IsInRaid() then return end
	for i = 1, GetNumSubgroupMembers() do
		local unit = "party" .. i
		local guildName, name = GetGuildInfo(unit), GetUnitName(unit)
		if guildName and name and not issecretvalue(guildName) and not issecretvalue(name) and not ns.IsMine(guildName) then
			local guild = ns.Guild(guildName, true)
			guild.met = guild.met or {}
			guild.met[name] = {
				at = time(),
				class = select(2, UnitClass(unit)),
				where = IsInInstance() and GetInstanceInfo() or guild.met[name] and guild.met[name].where,
			}
			ns.guildOf[name] = guildName
		end
	end
end
ns.On("GROUP_ROSTER_UPDATE", function() C_Timer.After(2, RememberGroup) end)
ns.On("PLAYER_ENTERING_WORLD", function() C_Timer.After(5, RememberGroup) end)

function Enlist_Toggle()
	ns.window:SetShown(not ns.window:IsShown())
end

SLASH_ENLIST1 = "/enlist"
SlashCmdList.ENLIST = function(text)
	if strtrim(text):lower() == "bug" then ns.Report() else Enlist_Toggle() end
end

-- The game explains guilds to a player without one, but offers no way to find any.
local function AddFinderButton()
	local panel = CommunitiesFrame.GuildFinderFrame.DisabledFrame
	local button = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	button:SetSize(140, 24)
	button:SetPoint("BOTTOM", 0, 58)
	button:SetText("Find a guild")
	button:SetScript("OnClick", function()
		ns.window:Show() -- asks the server, which closing the other window would use up the click for
		if not InCombatLockdown() then HideUIPanel(CommunitiesFrame) end
	end)
end
EventUtil.ContinueOnAddOnLoaded("Blizzard_Communities", AddFinderButton)
