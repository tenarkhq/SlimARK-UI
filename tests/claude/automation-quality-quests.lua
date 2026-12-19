-- H3: cutscenes (audit F13), Group Finder roles (audit F17) and the auto quest details (audit
-- F16). Run from the repository root:
--   lua5.1 tests/claude/automation-quality-quests.lua
local H = dofile('tests/claude/lib/helpers.lua')

local world

local function Boot(features)
	local ns = H.setup()
	world = { stops = 0, finished = 0, roles = {}, setRoles = 0, accepted = 0, acknowledged = 0,
		trivial = false, autoAccept = false, shift = false, questID = 123 }
	_G.C_Map = { GetBestMapForUnit = function() return 2393 end }
	_G.GetSubZoneText = function() return 'Sunwell Plateau' end
	_G.GetZoneText = function() return 'Isle of Quel\'Danas' end
	_G.StopCinematic = function() world.stops = world.stops + 1 end
	_G.IsInCinematicScene = function() return false end
	_G.CanCancelScene = function() return false end
	_G.MovieFrame = H.NewFrame('Frame', 'MovieFrame', UIParent)
	function MovieFrame:FinishMovie() world.finished = world.finished + 1 end
	_G.GetLFGRoles = function() return false, true, true, true end
	_G.SetLFGRoles = function(leader, tank, healer, dps)
		world.setRoles = world.setRoles + 1
		world.roles = { leader, tank, healer, dps }
	end
	_G.IsShiftKeyDown = function() return world.shift end
	_G.QuestGetAutoAccept = function() return world.autoAccept end
	_G.AcknowledgeAutoAcceptQuest = function() world.acknowledged = world.acknowledged + 1 end
	_G.AcceptQuest = function() world.accepted = world.accepted + 1 end
	_G.GetQuestID = function() return world.questID end
	_G.C_QuestLog = { IsQuestTrivial = function(id) return id == world.questID and world.trivial end }
	_G.UnitExists = function() return false end
	H.load('Config.lua')
	for key, value in pairs(features or {}) do ns.C.features[key] = value end
	H.load('Core.lua')
	ns.SpecInfo = function() return 73, 'TANK' end
	H.load('Quality.lua')
	H.load('AutoQuest.lua')
	H.fire('ADDON_LOADED', 'SlimARK-UI')
	H.fire('PLAYER_LOGIN')
	return ns
end

------------------------------------------------------------------------
-- Cutscenes and movies seen before are skipped.
------------------------------------------------------------------------
do
	Boot()

	-- Movies have an ID: a seen movie is still skipped.
	MovieFrame:Show()
	H.fire('PLAY_MOVIE', 42)
	H.runTimers(0)
	H.fire('PLAY_MOVIE', 42)
	H.runTimers(0)
	H.equal(world.finished, 1, 'F13 a movie seen before is still skipped by its ID')
	H.fire('PLAY_MOVIE', 43)
	H.runTimers(0)
	H.equal(world.finished, 1, 'F13 a new movie plays')
end

do
	-- A cutscene seen before in the same place is skipped (on by default, as in 2.1.0).
	Boot({})
	H.fire('CINEMATIC_START', true)
	H.runTimers(0)
	H.fire('CINEMATIC_START', true)
	H.runTimers(0)
	H.equal(world.stops, 1, 'a cutscene seen before is skipped')
end

------------------------------------------------------------------------
-- F17: roles picked by hand stay when both role features are off.
------------------------------------------------------------------------
do
	Boot({ autoRoleCheck = false, oneClickSignup = false })
	H.equal(world.setRoles, 0, 'F17 both off: the login does not touch the roles')
	H.fire('PLAYER_SPECIALIZATION_CHANGED', 'player')
	H.equal(world.setRoles, 0, 'F17 both off: a spec change does not touch them either')

	Boot({ autoRoleCheck = true, oneClickSignup = false })
	H.equal(world.setRoles, 1, 'F17 role check on: the spec\'s role is set at login')
	H.check(world.roles[2] == true and world.roles[3] == false and world.roles[4] == false,
		'F17 role check on: tank spec gives tank only')

	Boot({ autoRoleCheck = false, oneClickSignup = true })
	H.equal(world.setRoles, 1, 'F17 one-click sign-up on: the spec\'s role is set at login')
end

------------------------------------------------------------------------
-- 3.2.6: a click on a premade listing signs up with the spec's role. 12.1.7 takes the sign-up only
-- while the click is unused, and refreshing the list (a selection does that) uses it up.
------------------------------------------------------------------------
do
	local hardware, applied, blocked, status, dialog, panel
	local function Finder(features)
		hardware, applied, blocked, status = false, {}, 0, {}
		_G.LFG_LIST_SELECT_A_SEARCH_RESULT = 'select one'
		panel = H.NewFrame('Frame', nil, UIParent)
		panel.SignUpButton = H.NewFrame('Button', nil, panel)
		panel.SignUpButton.IsEnabled = function() return panel.selectedResult ~= nil and not panel.full end
		panel.SignUpButton.tooltip = 'select one'
		_G.LFGListFrame = { SearchPanel = panel }
		_G.LFGListSearchEntry_Update = function() end
		_G.LFGListSearchPanelUtil_CanSelectResult = function(id) return not status[id] end
		_G.LFGListSearchEntry_OnClick = function(entry)
			if LFGListSearchPanelUtil_CanSelectResult(entry.resultID) then
				panel.selectedResult = entry.resultID
				hardware = false
			end
		end
		dialog = H.NewFrame('Frame', 'LFGListApplicationDialog', UIParent)
		dialog:Hide()
		dialog.SignUpButton = H.NewFrame('Button', nil, dialog)
		dialog.SignUpButton.IsEnabled = function() return true end
		dialog.SignUpButton.Click = function()
			if hardware then
				hardware = false
				status[dialog.resultID] = 'applied'
				applied[#applied + 1] = dialog.resultID .. ':' .. dialog.ticked
			else
				blocked = blocked + 1
			end
			dialog:Hide()
		end
		_G.LFGListApplicationDialog_UpdateRoles = function(d)
			local r = world.roles
			d.ticked = (r[2] and 'T' or '') .. (r[3] and 'H' or '') .. (r[4] and 'D' or '')
		end
		_G.LFGListApplicationDialog_Show = function(d, id)
			d.resultID = id
			LFGListApplicationDialog_UpdateRoles(d)
			d:Show()
			local onShow = d:GetScript('OnShow')
			if onShow then onShow(d) end
		end
		local ns = Boot(features)
		ns.SpecInfo = function() return 70, 'DAMAGER' end
		-- The stored roles drifted after the login sync.
		world.roles = { false, true, false, false }
		_G.GetLFGRoles = function() return unpack(world.roles, 1, 4) end
		return ns
	end
	local function Listing(id)
		local entry = H.NewFrame('Button', nil, panel)
		entry.resultID = id
		LFGListSearchEntry_Update(entry)
		LFGListSearchEntry_Update(entry)
		return entry
	end
	local function Click(entry, button)
		hardware = true
		local pre = entry:GetScript('PreClick')
		if pre then pre(entry, button or 'LeftButton') end
		if button ~= 'RightButton' then LFGListSearchEntry_OnClick(entry) end
		hardware = false
	end

	local ns = Finder({ autoRoleCheck = false, oneClickSignup = true })
	local first = Listing(5)
	Click(first, 'RightButton')
	H.equal(#applied, 0, 'premade: a right click does not sign up')
	Click(first)
	H.equal(table.concat(applied, ','), '5:D', 'premade: the first click signs up once, as damage')
	H.equal(world.roles[1], false, 'premade: the leader flag stays as it was')
	Click(first)
	H.equal(#applied, 1, 'premade: a listing you applied to is not applied to again')
	panel.selectedResult = 5
	Click(Listing(6))
	H.equal(applied[2], '6:D', 'premade: another listing signs up with one selected before')
	H.equal(blocked, 0, 'premade: nothing was blocked')
	panel.full = true
	Click(Listing(7))
	H.equal(#applied, 2, 'premade: no sign-up while Blizzard\'s own button is off')
	panel.full = nil
	ns.GroupFinderRestricted = function() return true end
	Click(Listing(8))
	H.equal(#applied, 2, 'premade: nothing in a running key')

	-- Blizzard's own Sign Up button under the list: the window is confirmed too.
	Finder({ autoRoleCheck = false, oneClickSignup = true })
	hardware = true
	LFGListApplicationDialog_Show(dialog, 9)
	H.equal(table.concat(applied, ','), '9:D', 'premade: the window opened by Blizzard\'s button is confirmed with the spec role')

	Finder({ autoRoleCheck = true, oneClickSignup = false })
	Click(Listing(5))
	LFGListApplicationDialog_Show(dialog, 5)
	H.check(#applied == 0 and blocked == 0 and dialog:IsShown(), 'premade: setting off, the window is left to you')
end

------------------------------------------------------------------------
-- F16: a grey quest whose details open directly is not accepted.
------------------------------------------------------------------------
do
	Boot()
	world.trivial = true
	H.fire('QUEST_DETAIL')
	H.equal(world.accepted, 0, 'a grey quest opened directly is not accepted')

	world.trivial = false
	H.fire('QUEST_DETAIL')
	H.equal(world.accepted, 1, 'a normal quest opened directly is accepted')

	-- The game accepted it already: only acknowledged, grey or not.
	world.trivial, world.autoAccept = true, true
	H.fire('QUEST_DETAIL')
	H.check(world.acknowledged == 1 and world.accepted == 1, 'an auto-accepted quest is only acknowledged')

	-- Shift pauses everything.
	world.trivial, world.autoAccept, world.shift = false, false, true
	H.fire('QUEST_DETAIL')
	H.equal(world.accepted, 1, 'Shift still pauses it')
end

H.done()
