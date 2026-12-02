-- 3.2.3: quest lines in the gossip window. Blizzard writes them with NORMAL_QUEST_DISPLAY
-- ("|cff000000%s|r"), whose black color code wins over SetTextColor, so they stayed black on the dark
-- SlimARK window. Run from the repository root:
--   lua5.1 tests/claude/gossip-quest-lines.lua
local H = dofile('tests/codex/lib/runtime.lua')

local ns = H.boot('retail')
_G.NORMAL_QUEST_DISPLAY = '|cff000000%s|r'
_G.TRIVIAL_QUEST_DISPLAY = '|cff000000%s (low level)|r'
_G.IGNORED_QUEST_DISPLAY = '|cff000000%s (ignored)|r'

local acquired
_G.ScrollUtil = { AddAcquiredFrameCallback = function(_, fn) acquired = fn end }
H.load('BlizzSkin.lua')
H.load('BlizzWindows.lua')
local K = ns.BlizzSkin
K.Window, K.Strip, K.Hide = function() end, function() end, function() end

local gossip
for _, entry in ipairs(K.windows) do
	if entry.key == 'gossip' then gossip = entry end
end
H.check(gossip ~= nil, 'gossip skin registered')

local frame = H.NewFrame('Frame', 'GossipFrame', UIParent)
_G.GossipFrame = frame
frame.GreetingPanel = H.NewFrame('Frame', nil, frame)
frame.GreetingPanel.ScrollBox = H.NewFrame('Frame', nil, frame.GreetingPanel)
gossip.fn(frame)
H.check(acquired ~= nil, 'gossip rows are watched')

-- A quest button as Blizzard's GossipSharedQuestButtonMixin writes it.
local function QuestRow()
	local row = H.NewFrame('Button', nil, frame.GreetingPanel.ScrollBox)
	function row:SetFormattedText(fmt, ...) self:SetText(fmt:format(...)) end
	function row:GetFontString() return nil end
	function row:UpdateTitleForQuest(_, title, isIgnored, isTrivial)
		local fmt = isIgnored and IGNORED_QUEST_DISPLAY or isTrivial and TRIVIAL_QUEST_DISPLAY or NORMAL_QUEST_DISPLAY
		self:SetFormattedText(fmt, title)
	end
	return row
end

local light, soft = '|cffede8dd', '|cffbab5a8'
local row = QuestRow()
acquired(nil, row)
row:UpdateTitleForQuest(1, 'A Call to Battle', false, false)
H.equal(row:GetText(), light .. 'A Call to Battle|r', 'a quest line is light, not black')
row:UpdateTitleForQuest(2, 'Old Errand', false, true)
H.equal(row:GetText(), soft .. 'Old Errand (low level)|r', 'a low level quest is soft grey')
row:UpdateTitleForQuest(3, 'Skipped', true, false)
H.equal(row:GetText(), soft .. 'Skipped (ignored)|r', 'an ignored quest is soft grey')
row:UpdateTitleForQuest(4, 'The Very Best', false, false)
H.equal(row:GetText(), light .. 'The Very Best|r', 'a reused row turns light again')

-- A row whose title was written before it was watched turns light at once.
local early = QuestRow()
early:UpdateTitleForQuest(5, 'Week 1 of 3', false, false)
acquired(nil, early)
H.equal(early:GetText(), light .. 'Week 1 of 3|r', 'a title written before the hook turns light')

-- An option row (no quest) is left alone.
local option = H.NewFrame('Button', nil, frame.GreetingPanel.ScrollBox)
function option:GetFontString() return nil end
option:SetText('Tell me about this place.')
acquired(nil, option)
H.equal(option:GetText(), 'Tell me about this place.', 'an option line keeps its text')

H.done()
