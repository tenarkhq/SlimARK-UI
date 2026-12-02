-- 3.2.2: the Details skin under 12.1.7. Once Details writes a hidden player name into a row text, the
-- text's anchor reads back as secret values, and handing those on to SetPoint is an error (it broke
-- /slimark apply: "Details could not be applied"). Run from the repository root:
--   lua5.1 tests/claude/details-12-1-7.lua
local H = dofile('tests/codex/lib/runtime.lua')

local ns = H.boot('retail')
H.secret = {}
local function Secret(v)
	H.secret[v] = true
	return v
end

-- A row text like Details' own after a hidden name: GetPoint gives secrets, SetPoint refuses them.
local function RowText()
	local text = H.NewFrame('FontString', nil, UIParent)
	function text:GetPoint() return Secret('LEFT'), {}, Secret('LEFT_REL'), Secret(4.5), Secret(0.5) end
	local record = text.SetPoint
	function text:SetPoint(...)
		for i = 1, select('#', ...) do
			assert(not issecretvalue((select(i, ...))), 'SetPoint got a secret value')
		end
		return record(self, ...)
	end
	text.SetNonSpaceWrap = function() end
	text.SetMaxLines = function() end
	return text
end

local row = { statusbar = H.NewFrame('StatusBar', nil, UIParent), lineText1 = RowText(), lineText11 = RowText() }
local window = { barras = { row }, row_info = { show_percent = false }, automation = {} }
for _, name in ipairs({ 'SetBarSettings', 'SetBarTextSettings', 'SetBarRightTextSettings', 'SetSegmentType' }) do
	window[name] = function() end
end
_G.Details = {
	tabela_instancias = {},
	righttext_simple_formatting = {},
	gump = { CreateNewLine = function() end },
	GetProfile = function() return true end,
	GetCurrentProfileName = function() return 'SlimARK-UI' end,
	GetInstance = function(_, i) return i == 1 and window or nil end,
}
_G.hooksecurefunc = _G.hooksecurefunc or function() end
ns.ShowSetup = function() end
ns.CharDB.applied = ns.C.version
ns.CharDB.appliedVersion = ns.version
ns.C.blizz.look = 'slimark'

local errors = {}
_G.geterrorhandler = function() return function(err) errors[#errors + 1] = tostring(err) end end
H.load('Skins.lua')
H.fire('PLAYER_ENTERING_WORLD', true, false)
H.runTimers(3)

H.equal(#errors, 0, 'Details skin: no error with a secret row text anchor (' .. (errors[1] or '') .. ')')
for _, key in ipairs({ 'lineText1', 'lineText11' }) do
	local last = H.lastCall(row[key], 'SetPoint')
	H.check(last and last[1] == 'RIGHT' and last[2] == row.statusbar and last[3] == 'RIGHT',
		'Details skin: ' .. key .. ' gets its right edge beside the value columns')
	H.equal(#H.calls(row[key], 'ClearAllPoints'), 0, 'Details skin: ' .. key .. ' keeps Details\' own anchor')
end

H.done()
