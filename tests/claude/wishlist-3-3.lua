-- The loot wishlist (3.3): stars in the Adventure Guide, on rolls and in the vault, the window, what counts as yours.

local H = dofile('tests/codex/lib/runtime.lua')

local world
local LINK = { [101] = '|cffa335ee|Hitem:101::|h[Voidscarred Helm]|h|r', [102] = '|cffa335ee|Hitem:102::|h[Eye of the Ritualist]|h|r', [103] = '|cffa335ee|Hitem:103::|h[Raid Ring]|h|r' }

local function Boot(features, flavor)
	local ns = H.boot(flavor)
	for key, value in pairs(features or {}) do ns.C.features[key] = value end
	world = { bag = {}, level = {}, vault = nil, loaded = {}, rows = nil }
	SlimARK_Wishlist, EncounterJournal, WeeklyRewardsFrame, GroupLootFrame1 = nil, nil, nil, nil
	UISpecialFrames = {}
	NUM_BAG_SLOTS = 4
	GetServerTime = function() world.time = (world.time or 0) + 1 return world.time end
	GetInventoryItemID = function() return nil end
	GetInventoryItemLink = function() return nil end
	C_Item = {
		GetItemInfoInstant = function(item) return type(item) == 'number' and item or tonumber(item:match('Hitem:(%d+)')) end,
		GetDetailedItemLevelInfo = function(link) return world.level[link] or 600 end,
	}
	C_Container = {
		GetContainerNumSlots = function(bag) return bag == 0 and 4 or 0 end,
		GetContainerItemID = function(_, slot) return world.bag[slot] end,
		GetContainerItemLink = function(_, slot) return LINK[world.bag[slot]] end,
	}
	C_ChallengeMode = { GetMapTable = function() return { 585, 503 } end,
		GetMapUIInfo = function(id) if id == 585 then return 'Voidscar Arena', 585, 1, 1, 1, 2900 end return 'Ara-Kara', 503, 1, 1, 1, 2660 end }
	C_EncounterJournal = { GetInstanceForGameMap = function(map) return map == 2900 and 1300 or 1271 end,
		GetLootInfo = function(id) return { name = 'x', icon = 5, slot = 'Head' } end }
	EJ_GetEncounterInfo = function() return 'Overseer Kaal' end
	EJ_GetInstanceInfo = function(id) return ({ [1300] = 'Voidscar Arena', [1271] = 'Ara-Kara', [1500] = 'The Raid' })[id] end
	C_WeeklyRewards = { GetItemHyperlink = function() return world.vault end }
	GetLootRollItemLink = function() return world.roll end
	C_AddOns.IsAddOnLoaded = function(name) return world.loaded[name] == true end
	ScrollUtil = { AddInitializedFrameCallback = function(_, fn) world.rows = fn end }
	GameTooltip = H.NewFrame('GameTooltip')
	GameTooltip.SetOwner, GameTooltip.AddLine, GameTooltip.SetHyperlink = function() end, function() end, function() end
	GroupLootFrame1 = H.NewFrame('Frame', 'GroupLootFrame1')
	GroupLootFrame1.Name, GroupLootFrame1.rollID = H.NewFrame('FontString'), 1
	H.load('RunSummary.lua')
	H.load('Wishlist.lua')
	H.fire('PLAYER_LOGIN')
	return ns
end

local function Journal(instance)
	EncounterJournal = H.NewFrame('Frame', 'EncounterJournal')
	EncounterJournal.instanceID = instance
	EncounterJournal.encounter = { info = { LootContainer = { ScrollBox = {} } } }
	H.fire('ADDON_LOADED', 'Blizzard_EncounterJournal')
end

local function Row(id)
	local row = H.NewFrame('Button')
	row.icon, row.armorType, row.itemID, row.link, row.encounterID = H.NewFrame('Texture'), H.NewFrame('FontString'), id, LINK[id], 7
	local n = #H.frames
	world.rows(nil, row)
	local star
	for i = n + 1, #H.frames do if H.frames[i]._kind == 'Button' then star = H.frames[i] end end
	return row, star
end
local function Atlas(star) return H.lastCall(star.icon or star, 'SetAtlas')[1] end
local function Click(b, mouse) b:GetScript('OnClick')(b, mouse or 'LeftButton') end

do
	local ns = Boot()
	Journal(1300)
	local row, star = Row(101)
	H.equal(Atlas(star), 'auctionhouse-icon-favorite-off', 'journal: an empty star at first')
	Click(star)
	H.check(ns.Wished(LINK[101]) and ns.Wished(101), 'journal: a click puts the item on the list')
	H.equal(Atlas(star), 'auctionhouse-icon-favorite', 'journal: the star is gold')
	local e = ns.CharDB.wishlist[101]
	H.check(e.place == 'Voidscar Arena' and e.instance == 1300 and e.boss == 'Overseer Kaal' and e.slot == 'Head', 'journal: dungeon, boss and slot are kept')
	-- The rows are reused for other items while scrolling.
	row.itemID = 102
	world.rows(nil, row)
	H.equal(Atlas(star), 'auctionhouse-icon-favorite-off', 'journal: a reused row shows its new item')
	row.itemID = 101
	Click(star)
	H.check(not ns.Wished(101) and next(ns.CharDB.wishlist) == nil, 'journal: a second click takes it off')
	local divider = H.NewFrame('Frame')
	H.check(pcall(world.rows, nil, divider), 'journal: a divider line is left alone')
	H.noErrors()
end

do
	local ns = Boot()
	Journal(1300)
	local _, a = Row(101)
	local _, b = Row(102)
	Click(a) Click(b)
	EncounterJournal.instanceID = 1500
	local _, c = Row(103)
	Click(c)
	SlashCmdList.SLIMARK('wishlist')
	local w = SlimARK_Wishlist
	H.check(w and w:IsShown(), 'window: /slimark wishlist opens it')
	H.check(w.places[1].name:GetText() == 'Voidscar Arena' and w.places[1].count:GetText() == '2', 'window: the dungeon with the most items first')
	H.check(w.places[2].name:GetText() == 'The Raid' and w.places[3].name:GetText() == 'Ara-Kara' and w.places[3].count:GetText() == '0', 'window: other places, then the empty season dungeons')
	H.equal(w.items[1].name:GetText(), '|cffa335eeVoidscarred Helm|r', 'window: the items of the chosen dungeon')
	H.equal(w.items[1].sub:GetText(), 'Head · Overseer Kaal', 'window: slot and boss')
	H.equal(w.total:GetText(), '3 to get, 0 you have', 'window: totals')
	Click(w.places[2])
	H.check(w.items[1].name:GetText():find('Raid Ring', 1, true) and not w.items[2]:IsShown(), 'window: a click on a place shows its items')
	Click(w.items[1].star)
	H.check(not ns.Wished(103) and w.total:GetText() == '2 to get, 0 you have', 'window: the star takes an item off')
	SlashCmdList.SLIMARK('wishlist')
	H.check(not w:IsShown(), 'window: the command closes it too')
	H.noErrors()
end

do
	-- Yours: a higher item level than when it was put on the list.
	local ns = Boot()
	Journal(1300)
	world.bag[1], world.level[LINK[101]] = 101, 671
	local _, star = Row(101)
	Click(star)
	H.fire('BAG_UPDATE_DELAYED')
	H.runTimers(1)
	H.check(ns.Wished(101), 'yours: the lower one you had already does not count')
	world.level[LINK[101]] = 684
	H.combat = true
	H.fire('BAG_UPDATE_DELAYED')
	H.runTimers(1)
	H.check(ns.Wished(101), 'yours: nothing is looked up in combat')
	H.combat = false
	H.fire('BAG_UPDATE_DELAYED')
	H.fire('BAG_UPDATE_DELAYED')
	H.equal(#H.timers, 1, 'yours: a burst of bag events is one look')
	H.runTimers(1)
	H.check(not ns.Wished(101) and ns.CharDB.wishlist[101].got, 'yours: a better one takes it off the wishes')
	H.equal(Atlas(star), 'auctionhouse-icon-favorite-off', 'yours: the star goes out')
	H.fire('BAG_UPDATE_DELAYED')
	H.equal(#H.timers, 0, 'yours: no look without open wishes')
	Click(star)
	H.check(ns.Wished(101) and ns.CharDB.wishlist[101].had == 684, 'yours: it can be wished again')
	H.noErrors()
end

do
	-- Rolls and the vault.
	local ns = Boot()
	Journal(1300)
	local _, star = Row(101)
	Click(star)
	world.roll = LINK[102]
	local n = #H.frames
	GroupLootFrame1:GetScript('OnShow')(GroupLootFrame1)
	H.equal(#H.frames, n, 'roll: nothing is made for an item that is not on the list')
	world.roll = LINK[101]
	GroupLootFrame1:GetScript('OnShow')(GroupLootFrame1)
	local mark = H.frames[#H.frames]
	H.check(#H.frames == n + 1 and mark:IsShown(), 'roll: a star on a wished item')
	world.roll = LINK[102]
	GroupLootFrame1:GetScript('OnShow')(GroupLootFrame1)
	H.check(not mark:IsShown(), 'roll: the reused frame loses it')
	local hidden = {}
	H.secret = { [hidden] = true }
	world.roll = hidden
	H.check(pcall(GroupLootFrame1:GetScript('OnShow'), GroupLootFrame1), 'roll: a hidden link is left alone')
	H.secret = nil

	local item = H.NewFrame('Button')
	item.displayedItemDBID = 'id'
	item.SetDisplayedItem = function() end
	WeeklyRewardsFrame = H.NewFrame('Frame', 'WeeklyRewardsFrame')
	WeeklyRewardsFrame.Activities = { { ItemFrame = item }, {} }
	H.fire('ADDON_LOADED', 'Blizzard_WeeklyRewards')
	world.vault = LINK[101]
	item:SetDisplayedItem()
	local label
	for _, f in ipairs(H.frames) do if f._text == 'On your list' then label = f end end
	H.check(label and label:GetParent():IsShown(), 'vault: a wished reward is marked')
	world.vault = LINK[102]
	item:SetDisplayedItem()
	H.check(not label:GetParent():IsShown(), 'vault: another reward is not')
	H.noErrors()
end

do
	local ns = Boot({ wishlist = false })
	Journal(1300)
	H.check(world.rows == nil and GroupLootFrame1:GetScript('OnShow') == nil and not ns.Wished(101), 'off: nothing is hooked')
	ns.ToggleWishlist()
	H.check(SlimARK_Wishlist == nil, 'off: no window')
	H.noErrors()
	ns = Boot(nil, 'forever')
	Journal(1300)
	H.check(world.rows == nil, 'forever: nothing is hooked')
	H.noErrors()
end

H.done()
