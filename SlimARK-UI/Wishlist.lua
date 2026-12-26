local _, ns = ...
local C = ns.C
local feat = C.features

-- The loot wishlist (3.3). A star on every item of the Adventure Guide's loot page puts the item on
-- this character's list; the window (/slimark wishlist) counts the items by dungeon. The same star
-- then shows on a loot roll, on the Great Vault's rewards and on the loot of the run summary. An
-- item counts as yours once you have it at a higher item level than when you put it on the list.
-- Kept per character. Nothing is hooked or registered while it is off; the window is made on its
-- first use.

local W, SIDE, HEAD, FOOT, PAD, ROW, DROW = 760, 250, 36, 45, 12, 43, 32
local MIN_ROWS, MAX_ITEMS, MAX_PLACES = 5, 12, 14
local BG = { 0.071, 0.075, 0.09, 0.96 }
local STRIP = { 0.098, 0.102, 0.122, 1 }
local SIDE_BG = { 0.055, 0.059, 0.071, 1 }
local GOLD = { 0.95, 0.72, 0.29 }
local OK = { 0.49, 0.86, 0.54 }
local MUTED = { 0.6, 0.61, 0.65 }
local HAIR = { 0.15, 0.153, 0.176 }

local window, chosen, offset = nil, nil, 0
local placeOffset = 0
local journalStars, rollStars, vaultMarks = {}, {}, {}
local Refresh

local function Readable(v)
	return not issecretvalue(v) and v ~= nil
end

local function List()
	if not ns.CharDB then return {} end
	ns.CharDB.wishlist = ns.CharDB.wishlist or {}
	return ns.CharDB.wishlist
end

local function ItemID(item)
	if not Readable(item) then return nil end
	if type(item) == 'number' then return item end
	local id = C_Item.GetItemInfoInstant(item)
	return Readable(id) and id or nil
end

-- Whether an item (link or ID) is on the list and not yours yet.
function ns.Wished(item)
	if not feat.wishlist or ns.isForever then return false end
	local id = ItemID(item)
	local entry = id and List()[id]
	return entry ~= nil and not entry.got
end

function ns.WishStar(texture, on)
	texture:SetAtlas(on and 'auctionhouse-icon-favorite' or 'auctionhouse-icon-favorite-off')
end

------------------------------------------------------------------------
-- What you have.
------------------------------------------------------------------------
-- The best item level you have of each listed item, worn or in the bags.
local function Owned()
	local best = {}
	local function take(id, link)
		if not Readable(id) or not Readable(link) then return end
		local level = C_Item.GetDetailedItemLevelInfo(link)
		if Readable(level) and level > (best[id] or 0) then best[id] = level end
	end
	for slot = 1, 17 do take(GetInventoryItemID('player', slot), GetInventoryItemLink('player', slot)) end
	for bag = 0, NUM_BAG_SLOTS or 4 do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local id = C_Container.GetContainerItemID(bag, slot)
			if Readable(id) and List()[id] then take(id, C_Container.GetContainerItemLink(bag, slot)) end
		end
	end
	return best
end

local function Open()
	for _, entry in pairs(List()) do
		if not entry.got then return true end
	end
	return false
end

local function CheckOwned()
	if not Open() then return end
	local best = Owned()
	for id, entry in pairs(List()) do
		if not entry.got and (best[id] or 0) > (entry.had or 0) then entry.got = true end
	end
end

------------------------------------------------------------------------
-- Stars: the Adventure Guide, loot rolls, the Great Vault.
------------------------------------------------------------------------
local function RefreshJournal()
	for button, star in pairs(journalStars) do ns.WishStar(star.icon, ns.Wished(button.itemID)) end
end

local function Remove(id)
	List()[id] = nil
	RefreshJournal()
	Refresh()
end

-- A click on the star of a loot row of the Adventure Guide.
local function Toggle(button)
	local id = button.itemID
	if not id then return end
	local list = List()
	if ns.Wished(id) then return Remove(id) end
	local instance = EncounterJournal and EncounterJournal.instanceID
	local info = C_EncounterJournal.GetLootInfo(id)
	list[id] = {
		link = button.link, name = info and info.name, icon = info and info.icon, slot = info and info.slot,
		boss = button.encounterID and EJ_GetEncounterInfo(button.encounterID) or nil,
		instance = instance, place = instance and EJ_GetInstanceInfo(instance) or nil,
		added = GetServerTime and GetServerTime() or 0,
	}
	-- Owned looks into the bags for listed items only, so this comes after the entry.
	list[id].had = Owned()[id]
	RefreshJournal()
	Refresh()
end

local function StarButton(parent, size)
	local b = CreateFrame('Button', nil, parent)
	b:SetSize(size + 8, size + 8)
	b.icon = b:CreateTexture(nil, 'OVERLAY')
	b.icon:SetSize(size, size)
	b.icon:SetPoint('CENTER')
	b:SetScript('OnLeave', function() GameTooltip:Hide() end)
	return b
end

local function MarkJournalRow(_, button)
	-- The dividers of the same list have no icon.
	if not button or not button.icon or not button.armorType then return end
	local star = journalStars[button]
	if not star then
		star = StarButton(button, 18)
		star:SetPoint('TOPRIGHT', -6, -2)
		star:RegisterForClicks('LeftButtonUp', 'RightButtonUp')
		star:SetScript('OnClick', function(_, mouse)
			if mouse == 'RightButton' then ns.ToggleWishlist() else Toggle(button) end
		end)
		star:SetScript('OnEnter', function(self)
			GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
			GameTooltip:SetText(ns.Wished(button.itemID) and 'On your wishlist' or 'Put on your wishlist')
			GameTooltip:AddLine('Right click: open the wishlist', MUTED[1], MUTED[2], MUTED[3])
			GameTooltip:Show()
		end)
		journalStars[button] = star
	end
	ns.WishStar(star.icon, ns.Wished(button.itemID))
end

local journalOwner = {}
local function HookJournal()
	local box = EncounterJournal and EncounterJournal.encounter and EncounterJournal.encounter.info
		and EncounterJournal.encounter.info.LootContainer and EncounterJournal.encounter.info.LootContainer.ScrollBox
	if not box or not ScrollUtil or not ScrollUtil.AddInitializedFrameCallback then return end
	ScrollUtil.AddInitializedFrameCallback(box, MarkJournalRow, journalOwner, true)
end

local function MarkRoll(frame)
	local link = frame.rollID and GetLootRollItemLink(frame.rollID)
	local wished = ns.Wished(link)
	local star = rollStars[frame]
	if wished and not star then
		star = frame:CreateTexture(nil, 'OVERLAY', nil, 7)
		star:SetSize(18, 18)
		ns.WishStar(star, true)
		rollStars[frame] = star
	end
	if not star then return end
	star:SetShown(wished)
	if wished then
		star:ClearAllPoints()
		if frame.Name then
			star:SetPoint('LEFT', frame.Name, 'LEFT', math.min(frame.Name:GetUnboundedStringWidth() + 6, math.max(0, frame.Name:GetWidth() - 18)), 0)
		else
			star:SetPoint('TOPRIGHT', -4, -4)
		end
	end
end

local function MarkVault(item)
	local link = item.displayedItemDBID and C_WeeklyRewards.GetItemHyperlink(item.displayedItemDBID)
	local wished = ns.Wished(link)
	local mark = vaultMarks[item]
	if wished and not mark then
		mark = CreateFrame('Frame', nil, item)
		mark:SetAllPoints()
		local px = ns.Px()
		for _, side in ipairs({ 'TOP', 'BOTTOM', 'LEFT', 'RIGHT' }) do
			local line = mark:CreateTexture(nil, 'OVERLAY')
			line:SetColorTexture(GOLD[1], GOLD[2], GOLD[3])
			if side == 'TOP' or side == 'BOTTOM' then
				line:SetPoint(side .. 'LEFT')
				line:SetPoint(side .. 'RIGHT')
				line:SetHeight(2 * px)
			else
				line:SetPoint('TOP' .. side)
				line:SetPoint('BOTTOM' .. side)
				line:SetWidth(2 * px)
			end
		end
		local star = mark:CreateTexture(nil, 'OVERLAY', nil, 7)
		star:SetSize(18, 18)
		star:SetPoint('CENTER', mark, 'TOPRIGHT', -4, -4)
		ns.WishStar(star, true)
		local text = ns.Text(mark, 13, 'CENTER')
		text:SetPoint('BOTTOM', mark, 'TOP', 0, 3)
		text:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
		text:SetText('On your list')
		vaultMarks[item] = mark
	end
	if mark then mark:SetShown(wished) end
end

local vaultHooked = {}
local function HookVault()
	for _, activity in ipairs(WeeklyRewardsFrame and WeeklyRewardsFrame.Activities or {}) do
		local item = activity.ItemFrame
		if item and item.SetDisplayedItem and not vaultHooked[item] then
			vaultHooked[item] = true
			hooksecurefunc(item, 'SetDisplayedItem', MarkVault)
			if item.displayedItemDBID then MarkVault(item) end
		end
	end
end

------------------------------------------------------------------------
-- The window.
------------------------------------------------------------------------
local function Fill(frame, color, layer, sub)
	local t = frame:CreateTexture(nil, layer or 'BACKGROUND', nil, sub)
	t:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
	return t
end

local function Muted(fs)
	fs:SetTextColor(MUTED[1], MUTED[2], MUTED[3])
	return fs
end

local function FlatButton(parent, label, w, h)
	local b = CreateFrame('Button', nil, parent)
	b:SetSize(w, h)
	Fill(b, { 0.165, 0.169, 0.192 }):SetAllPoints()
	ns.Outline(b)
	local hl = Fill(b, { 1, 1, 1, 0.1 }, 'HIGHLIGHT')
	hl:SetAllPoints()
	b.text = ns.Text(b, 14, 'CENTER')
	b.text:SetPoint('CENTER')
	b.text:SetText(label)
	return b
end

-- The dungeons of the season, and every other place an item on the list is from: most items first.
local function Places()
	local list, byID = {}, {}
	local function place(id, name)
		id = id or 0
		if not byID[id] then
			byID[id] = { id = id, name = name or 'Other', open = 0, all = 0 }
			list[#list + 1] = byID[id]
		end
		return byID[id]
	end
	for _, map in ipairs(C_ChallengeMode.GetMapTable and C_ChallengeMode.GetMapTable() or {}) do
		local name, _, _, _, _, mapID = C_ChallengeMode.GetMapUIInfo(map)
		local id = mapID and C_EncounterJournal.GetInstanceForGameMap(mapID)
		if id and name then place(id, name) end
	end
	for _, entry in pairs(List()) do
		local p = place(entry.instance, entry.place)
		p.all = p.all + 1
		if not entry.got then p.open = p.open + 1 end
	end
	table.sort(list, function(a, b)
		if a.open ~= b.open then return a.open > b.open end
		if a.all ~= b.all then return a.all > b.all end
		return a.name < b.name
	end)
	return list, byID
end

local function Items(instance)
	local list = {}
	for id, entry in pairs(List()) do
		if (entry.instance or 0) == instance then list[#list + 1] = { id = id, entry = entry } end
	end
	table.sort(list, function(a, b)
		if (a.entry.got or false) ~= (b.entry.got or false) then return not a.entry.got end
		if (a.entry.added or 0) ~= (b.entry.added or 0) then return (a.entry.added or 0) < (b.entry.added or 0) end
		return a.id < b.id
	end)
	return list
end

local function OpenJournal()
	if InCombatLockdown() then
		ns.Print('The Adventure Guide opens after the fight.')
		return
	end
	if not EncounterJournal then C_AddOns.LoadAddOn('Blizzard_EncounterJournal') end
	if not EncounterJournal then return end
	if chosen and chosen ~= 0 and EncounterJournal_OpenJournal then
		EncounterJournal_OpenJournal(nil, chosen)
	else
		ShowUIPanel(EncounterJournal)
	end
end

local function PlaceRow(i)
	local row = CreateFrame('Button', nil, window)
	row:SetSize(SIDE - 1, DROW)
	row:SetPoint('TOPLEFT', 0, -HEAD - 32 - (i - 1) * DROW)
	row.sel = Fill(row, { 0.114, 0.118, 0.141 }, 'BACKGROUND', 2)
	row.sel:SetAllPoints()
	row.mark = Fill(row, GOLD, 'ARTWORK')
	row.mark:SetPoint('TOPLEFT')
	row.mark:SetPoint('BOTTOMLEFT')
	row.mark:SetWidth(2)
	Fill(row, { 1, 1, 1, 0.05 }, 'HIGHLIGHT'):SetAllPoints()
	row.name = ns.Text(row, 15)
	row.name:SetPoint('LEFT', PAD, 0)
	row.name:SetPoint('RIGHT', -40, 0)
	row.count = ns.Text(row, 15, 'RIGHT')
	row.count:SetPoint('RIGHT', -PAD, 0)
	row:SetScript('OnClick', function(self)
		chosen, offset = self.id, 0
		Refresh()
	end)
	return row
end

local function ItemRow(i)
	local row = CreateFrame('Button', nil, window)
	row:SetSize(W - SIDE - 2 * PAD, ROW)
	row:SetPoint('TOPLEFT', SIDE + PAD, -HEAD - 32 - (i - 1) * ROW)
	row.icon = row:CreateTexture(nil, 'ARTWORK')
	row.icon:SetSize(30, 30)
	row.icon:SetPoint('LEFT', 1, 0)
	row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	row.name = ns.Text(row, 15)
	row.name:SetPoint('TOPLEFT', 42, -5)
	row.name:SetPoint('RIGHT', -120, 0)
	row.sub = Muted(ns.Text(row, 13))
	row.sub:SetPoint('TOPLEFT', 42, -23)
	row.sub:SetPoint('RIGHT', -120, 0)
	row.state = Muted(ns.Text(row, 13, 'RIGHT'))
	row.state:SetPoint('RIGHT', -32, 0)
	local line = Fill(row, HAIR, 'ARTWORK')
	line:SetPoint('BOTTOMLEFT')
	line:SetPoint('BOTTOMRIGHT')
	line:SetHeight(1)
	row.star = StarButton(row, 18)
	row.star:SetPoint('RIGHT', 0, 0)
	row.star:SetScript('OnClick', function() Remove(row.id) end)
	row.star:SetScript('OnEnter', function(self)
		GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
		GameTooltip:SetText('Take off the list')
		GameTooltip:Show()
	end)
	row:SetScript('OnEnter', function(self)
		if not self.link then return end
		GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
		GameTooltip:SetHyperlink(self.link)
		GameTooltip:Show()
	end)
	row:SetScript('OnLeave', function() GameTooltip:Hide() end)
	return row
end

local function Build()
	window = CreateFrame('Frame', 'SlimARK_Wishlist', UIParent)
	window:SetFrameStrata('DIALOG')
	window:SetToplevel(true)
	window:SetSize(W, 300)
	window:EnableMouse(true)
	window:Hide()
	Fill(window, BG):SetAllPoints()
	ns.Outline(window)
	local strip = Fill(window, STRIP, 'BORDER')
	strip:SetPoint('TOPLEFT')
	strip:SetPoint('TOPRIGHT')
	strip:SetHeight(HEAD)
	local gold = Fill(window, GOLD, 'ARTWORK')
	gold:SetPoint('TOPLEFT')
	gold:SetPoint('TOPRIGHT')
	gold:SetHeight(2)
	local side = Fill(window, SIDE_BG, 'BACKGROUND', 1)
	side:SetPoint('TOPLEFT', 0, -HEAD)
	side:SetPoint('BOTTOMLEFT', 0, FOOT)
	side:SetWidth(SIDE)
	window.sideArea = side
	local foot = Fill(window, { 0, 0, 0 }, 'ARTWORK')
	foot:SetPoint('BOTTOMLEFT', 0, FOOT)
	foot:SetPoint('BOTTOMRIGHT', 0, FOOT)
	foot:SetHeight(1)
	table.insert(UISpecialFrames, 'SlimARK_Wishlist')
	ns.Register(window, C.wishlist.x, C.wishlist.y, { key = 'wishlist', w = W, h = 300 })

	local title = ns.Text(window, 17)
	title:SetPoint('TOPLEFT', PAD, -11)
	title:SetText('Loot wishlist')
	local close = FlatButton(window, 'x', 20, 20)
	close:SetPoint('TOPRIGHT', -8, -8)
	close:SetScript('OnClick', function() window:Hide() end)
	local head = Muted(ns.Text(window, 12))
	head:SetPoint('TOPLEFT', PAD, -HEAD - 11)
	head:SetText('DUNGEON')
	window.place = Muted(ns.Text(window, 12))
	window.place:SetPoint('TOPLEFT', SIDE + PAD, -HEAD - 11)
	window.places, window.items = {}, {}
	window.empty = Muted(ns.Text(window, 14))
	window.empty:SetPoint('TOPLEFT', SIDE + PAD, -HEAD - 42)
	window.empty:SetText('Nothing here yet. Click the star of an item in the Adventure Guide.')
	window.total = Muted(ns.Text(window, 13))
	window.total:SetPoint('BOTTOMLEFT', PAD, 16)
	local find = FlatButton(window, 'Find items in the Adventure Guide', 250, 26)
	find:SetPoint('BOTTOMRIGHT', -PAD, 10)
	find:SetScript('OnClick', OpenJournal)
	window:EnableMouseWheel(true)
	window:SetScript('OnMouseWheel', function(_, delta)
		-- Over the dungeons they scroll, elsewhere the items.
		if window.sideArea:IsMouseOver() then placeOffset = placeOffset - delta else offset = offset - delta end
		Refresh()
	end)
end

function Refresh()
	if not window or not window:IsShown() then return end
	local places, byID = Places()
	if not chosen or not byID[chosen] then chosen = places[1] and places[1].id end
	placeOffset = math.max(0, math.min(placeOffset, #places - MAX_PLACES))
	for i = 1, math.max(#window.places, math.min(#places, MAX_PLACES)) do
		local p = i <= MAX_PLACES and places[i + placeOffset]
		local row = window.places[i]
		if p and not row then
			row = PlaceRow(i)
			window.places[i] = row
		end
		if row then row:SetShown(p and true or false) end
		if p then
			row.id = p.id
			row.name:SetText(p.name)
			row.count:SetText(tostring(p.open))
			row.sel:SetShown(p.id == chosen)
			row.mark:SetShown(p.id == chosen)
			local c = p.open > 0 and { 1, 1, 1 } or MUTED
			row.name:SetTextColor(c[1], c[2], c[3])
			c = p.open > 0 and GOLD or MUTED
			row.count:SetTextColor(c[1], c[2], c[3])
		end
	end

	local items = chosen and Items(chosen) or {}
	offset = math.max(0, math.min(offset, #items - MAX_ITEMS))
	window.place:SetText(chosen and byID[chosen].name:upper() or '')
	window.empty:SetShown(#items == 0)
	for i = 1, math.max(#window.items, math.min(#items, MAX_ITEMS)) do
		local item = i <= MAX_ITEMS and items[i + offset]
		local row = window.items[i]
		if item and not row then
			row = ItemRow(i)
			window.items[i] = row
		end
		if row then row:SetShown(item and true or false) end
		if item then
			local e = item.entry
			row.id, row.link = item.id, e.link
			row.icon:SetTexture(e.icon or 134400)
			-- The name in its quality color, without the link part.
			local name = e.link and e.link:gsub('|H.-|h%[?(.-)%]?|h', '%1')
			row.name:SetText(name or e.name or ('Item ' .. item.id))
			local sub = e.slot or ''
			if e.boss then sub = sub ~= '' and (sub .. ' · ' .. e.boss) or e.boss end
			row.sub:SetText(sub)
			row:SetAlpha(e.got and 0.55 or 1)
			if e.got then
				row.state:SetText('you have it')
				row.state:SetTextColor(OK[1], OK[2], OK[3])
			else
				local worn = ns.WornItemLevel and ns.WornItemLevel(item.id)
				row.state:SetText(worn and worn > 0 and ('worn ' .. worn) or '')
				row.state:SetTextColor(MUTED[1], MUTED[2], MUTED[3])
			end
			ns.WishStar(row.star.icon, not e.got)
		end
	end

	local open, got = 0, 0
	for _, entry in pairs(List()) do
		if entry.got then got = got + 1 else open = open + 1 end
	end
	window.total:SetText(('%d to get, %d you have'):format(open, got))
	local h = math.max(math.min(#places, MAX_PLACES) * DROW, math.min(#items, MAX_ITEMS) * ROW, MIN_ROWS * DROW)
	window:SetHeight(HEAD + 32 + h + 10 + FOOT)
end

function ns.ToggleWishlist()
	if ns.isForever then return end
	if not feat.wishlist then
		ns.Print('The loot wishlist is switched off in /slimark.')
		return
	end
	if not window then Build() end
	if window:IsShown() then
		window:Hide()
		return
	end
	CheckOwned()
	chosen, offset, placeOffset = nil, 0, 0
	window:Show()
	Refresh()
end

ns.On('PLAYER_LOGIN', function()
	if ns.isForever or not feat.wishlist or not C_EncounterJournal then return end
	for i = 1, 4 do
		local frame = _G['GroupLootFrame' .. i]
		-- After the loot column's own styling, which places the name.
		if frame then frame:HookScript('OnShow', MarkRoll) end
	end
	local waiting = { Blizzard_EncounterJournal = HookJournal, Blizzard_WeeklyRewards = function()
		HookVault()
		-- The vault can get more slots when it opens.
		if WeeklyRewardsFrame then WeeklyRewardsFrame:HookScript('OnShow', HookVault) end
	end }
	for addon, hook in pairs(waiting) do
		if C_AddOns.IsAddOnLoaded(addon) then
			hook()
			waiting[addon] = nil
		end
	end
	if next(waiting) then
		ns.On('ADDON_LOADED', function(_, name)
			local hook = waiting[name]
			if hook then
				waiting[name] = nil
				hook()
			end
		end)
	end
	-- New items: one look a moment after the bags settle, out of combat, only with open wishes.
	local queued = false
	ns.On('BAG_UPDATE_DELAYED', function()
		if queued or not Open() then return end
		queued = true
		C_Timer.After(1, function()
			queued = false
			if InCombatLockdown() then return end
			CheckOwned()
			RefreshJournal()
			Refresh()
		end)
	end)
end)
