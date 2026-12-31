-- Bug reports go straight to GitHub. Addons cannot open a web page, so the player copies a link that is already filled in.
local ADDON, ns = ...

local window = CreateFrame("Frame", "EnlistCopyFrame", UIParent, "DefaultPanelTemplate")
window:Hide()
window:SetSize(420, 190)
window:SetPoint("CENTER", 0, 60)
window:SetFrameStrata("DIALOG")
window:EnableMouse(true)
table.insert(UISpecialFrames, "EnlistCopyFrame")
CreateFrame("Button", nil, window, "UIPanelCloseButtonDefaultAnchors"):SetScript("OnClick", function() window:Hide() end)

local hint = ns.Text(window, "GameFontHighlight")
hint:SetPoint("TOPLEFT", 18, -34)
hint:SetPoint("RIGHT", -18, 0)
local scroll = CreateFrame("ScrollFrame", nil, window, "InputScrollFrameTemplate")
scroll:SetPoint("TOPLEFT", 22, -92)
scroll:SetPoint("BOTTOMRIGHT", -24, 22)
scroll.CharCount:Hide()
local box = scroll.EditBox
box:SetWidth(368)
box:HookScript("OnTextChanged", function(self, byUser)
	if byUser then self:SetText(window.text) end
	self:HighlightText()
end)
box:HookScript("OnEditFocusGained", function(self) self:HighlightText() end)
box:SetScript("OnEscapePressed", function() window:Hide() end)
box:HookScript("OnKeyDown", function(_, key)
	if key == "C" and (IsControlKeyDown() or IsMetaKeyDown()) then C_Timer.After(0.2, function() window:Hide() end) end
end)

function ns.Copy(title, text, content)
	window.TitleContainer.TitleText:SetText(title)
	hint:SetText(text:format(IsMacClient() and "Cmd+C" or "Ctrl+C"))
	window.text = content
	window:Show()
	box:SetText(content)
	box:SetFocus()
	box:HighlightText()
end

local function LastError()
	local found
	for _, list in ipairs({ ScriptErrorsFrame and ScriptErrorsFrame.errorData or {}, BugGrabber and BugGrabber:GetDB() or {} }) do
		for _, entry in ipairs(list) do
			local message = entry.message
			if message and not issecretvalue(message) and message:find("AddOns/" .. ADDON .. "/", 1, true) then
				found = message:sub(1, 400)
			end
		end
	end
	return found or "none"
end

local function Encode(text)
	return (tostring(text):gsub("[^%w%-_%.]", function(char) return ("%%%02X"):format(char:byte()) end))
end

function ns.Report()
	local version, build, _, interface = GetBuildInfo()
	ns.Copy("Report a bug",
		"Press %s to copy this link, then paste it into your browser. It opens a form on GitHub with your versions and the last error filled in.",
		("https://github.com/stroexd/Enlist/issues/new?template=bug_report.yml&addon=%s&game=%s&error=%s"):format(
			Encode(C_AddOns.GetAddOnMetadata(ADDON, "Version")),
			Encode(("%s.%s, interface %d, %s"):format(version, build, interface, GetLocale())),
			Encode(LastError())))
end
