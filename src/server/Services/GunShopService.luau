--!strict
-- Dead Reckoning Arms, Slackwater's gun shop (a part tagged Tags.GunCounter): guns for dirty cash, each
-- from a rank up, and finishes for them, which are only looks. What a gun does is in Shared/Weapons, its
-- price and rank in Config.Market.Items; it's kept with the rest of the black-market gear. The client
-- shows it all in the showroom (DealerController's "guns").
--
-- Behind the shop is a range (Tags.RangeArea, RangeLane, RangeTarget) where any gun can be tried on loan,
-- whatever the player's rank. Nobody outside hears what's fired in there, nobody in it can be hurt, and a
-- loan's gone the moment they step off it.
--
-- A rank only carries so many guns at once (Config.GunShop.Carry, Shared/GunCarry). The rest are put
-- away, and swapped here or from the phone's Market, though not in the middle of a fight.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local GunCarry = require(ReplicatedStorage.Shared.GunCarry)
local GunFinishes = require(ReplicatedStorage.Shared.GunFinishes)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Unlocks = require(ReplicatedStorage.Shared.Unlocks)
local Weapons = require(ReplicatedStorage.Shared.Weapons)
local Analytics = require(script.Parent.Parent.Analytics)
local GearTools = require(script.Parent.Parent.Combat.GearTools)
local Items = require(script.Parent.Parent.Market.Items)
local CombatService = require(script.Parent.CombatService)
local EconomyService = require(script.Parent.EconomyService)
local HeatService = require(script.Parent.HeatService)
local PlayerDataService = require(script.Parent.PlayerDataService)
local ProgressionService = require(script.Parent.ProgressionService)
local PvpService = require(script.Parent.PvpService)

local CFG = Config.GunShop
local TAGS = Config.Tags

local GunShopService = {}

export type GunView = { id: string, name: string, blurb: string, price: number, owned: boolean, needsRank: string?, rank: string?, carried: boolean, finish: string }
export type GunShopView = {
	guns: { GunView },
	finishes: { [string]: boolean },
	dirty: number,
	-- how many guns they have on them, and how many their rank carries
	carrying: number,
	limit: number,
	-- whether there's a range to try them on
	range: boolean,
}

local last: { [Player]: number } = {}
-- the gun each player has on loan, or theirs that was put away (its id)
local loans: { [Player]: string } = {}
-- when each player last shot at something or was hurt
local foughtAt: { [Player]: number } = {}
type Target = { taken: number, down: boolean, home: CFrame }
local targets: { [Model]: Target } = setmetatable({}, { __mode = "k" }) :: any

local gunOfItem: { [string]: string } = {}
for _, weapon in Weapons.List do
	if weapon.Kind == "gun" and weapon.Item then
		gunOfItem[weapon.Item] = weapon.Id
	end
end

local PISTOL_BLURB = "Everybody starts with one. It does the job."

local function isAt(player: Player): boolean
	local character = player.Character
	local at = character and character:GetPivot().Position
	for _, counter in CollectionService:GetTagged(TAGS.GunCounter) do
		if at and counter:IsA("BasePart") and (counter.Position - at).Magnitude <= CFG.Reach then
			return true
		end
	end
	return false
end

local function rankName(id: string): string
	for _, rank in Config.Progression.Ranks do
		if rank.Id == id then
			return rank.Name
		end
	end
	return id
end

local function owns(player: Player, weapon: Weapons.Def): boolean
	local data = PlayerDataService.get(player)
	return weapon.Item == nil or (data ~= nil and (data.inventory[weapon.Item] or 0) > 0)
end

-- A gun by its id, if it's one they sell or everyone has.
local function gunNamed(id: unknown): Weapons.Def?
	local weapon = Weapons.get(id)
	return if weapon and weapon.Kind == "gun" then weapon else nil
end

-- The guns the player has on them.
function GunShopService.carriedBy(player: Player): { string }
	local data = PlayerDataService.get(player)
	if not data then
		return { "Pistol" }
	end
	return GunCarry.of(data.guns.carried, GunCarry.owned(data.inventory), Unlocks.guns(ProgressionService.rank(player).Id))
end

-- What stops them doing business, if anything does.
local function refused(player: Player, wait: number?): string?
	if player:GetAttribute("Jailed") then
		return "Not from a jail cell"
	elseif not PlayerDataService.get(player) then
		return "Still loading your save"
	end
	local attention = player:GetAttribute("PoliceAttention")
	if HeatService.isWanted(player) or (typeof(attention) == "string" and attention ~= "") then
		return "Not with the police on you"
	end
	local now = os.clock()
	if now - (last[player] or -math.huge) < (wait or CFG.Cooldown) then
		return "Slow down"
	end
	last[player] = now
	return nil
end

function GunShopService.finishOf(player: Player, weaponId: string): string?
	local data = PlayerDataService.get(player)
	return if data then data.guns.worn[weaponId] else nil
end

function GunShopService.view(player: Player): GunShopView
	local data = PlayerDataService.get(player)
	local guns: { GunView } = {}
	local carried = GunShopService.carriedBy(player)
	for _, weapon in Weapons.List do
		local item = Items.get(weapon.Item)
		if weapon.Kind == "gun" then
			table.insert(guns, {
				id = weapon.Id,
				name = weapon.Name,
				blurb = if item then item.blurb else PISTOL_BLURB,
				price = if item then item.price else 0,
				owned = owns(player, weapon),
				needsRank = if item and item.rank and not ProgressionService.hasRank(player, item.rank) then rankName(item.rank) else nil,
				rank = item and item.rank,
				carried = table.find(carried, weapon.Id) ~= nil,
				finish = GunShopService.finishOf(player, weapon.Id) or "stock",
			})
		end
	end
	-- (cheapest first)
	table.sort(guns, function(a, b)
		return a.price < b.price
	end)
	local finishes = { stock = true }
	for id in if data then data.guns.finishes else {} do
		finishes[id] = true
	end
	return { guns = guns, finishes = finishes, dirty = EconomyService.balance(player, "dirty"), carrying = #carried, limit = Unlocks.guns(ProgressionService.rank(player).Id), range = #CollectionService:GetTagged(TAGS.RangeLane) > 0 }
end

-- Buys a gun. `price` is what the player was shown.
function GunShopService.buy(player: Player, id: unknown, price: unknown): (boolean, string?)
	local weapon = gunNamed(id)
	local item = weapon and Items.get(weapon.Item)
	if not weapon or not item then
		return false, "Not for sale"
	end
	if owns(player, weapon) then
		return false, "You already have one"
	end
	local data = PlayerDataService.get(player)
	-- (ordered on the phone before they moved here, and still waiting)
	for _, order in if data then data.orders else {} do
		if order.item == item.id then
			return false, `Yours is waiting at {order.vendor}`
		end
	end
	if item.rank and not ProgressionService.hasRank(player, item.rank) then
		return false, `They only sell that to a {rankName(item.rank)}`
	end
	if price ~= item.price then
		return false, "The price has changed. Check it again."
	end
	local why = refused(player)
	if why then
		return false, why
	end
	if not EconomyService.spend(player, "dirty", item.price, "guns") then
		return false, "Not enough dirty cash"
	end
	-- (it goes on them if there's room, or in place of the pistol everybody has. If not it's put away, and
	-- what they carry stays as it was)
	local mine = data :: PlayerDataService.Data
	local carried = GunShopService.carriedBy(player)
	mine.inventory[item.id] = 1
	if #carried < Unlocks.guns(ProgressionService.rank(player).Id) then
		table.insert(carried, weapon.Id)
	elseif table.find(carried, "Pistol") then
		carried[table.find(carried, "Pistol") :: number] = weapon.Id
	end
	mine.guns.carried = carried
	CombatService.refreshGear(player)
	Analytics.event(player, "GunBought", item.price, { weapon.Id })
	return true, nil
end

-- Takes one of their guns along, or puts it away.
function GunShopService.carry(player: Player, id: unknown, on: unknown): (boolean, string?)
	local weapon = gunNamed(id)
	local data = PlayerDataService.get(player)
	if not weapon or not data then
		return false, "Bad request"
	elseif not owns(player, weapon) then
		return false, "Buy the gun first"
	elseif player:GetAttribute("Arena") then
		return false, "Not in the arena"
	elseif os.clock() - (foughtAt[player] or -math.huge) < CFG.FightSeconds then
		return false, "Not in the middle of a fight"
	end
	local carried = GunShopService.carriedBy(player)
	local at = table.find(carried, weapon.Id)
	if (at ~= nil) == (on == true) then
		return true, nil
	end
	local rank = ProgressionService.rank(player)
	local limit = Unlocks.guns(rank.Id)
	if not at and #carried >= limit then
		return false, `A {rank.Name} carries {limit} {if limit == 1 then "gun" else "guns"}. Put one away first.`
	end
	-- (one put away and another taken along is one quick thing)
	local why = refused(player, 0.1)
	if why then
		return false, why
	end
	if at then
		table.remove(carried, at)
	else
		table.insert(carried, weapon.Id)
	end
	data.guns.carried = carried
	CombatService.refreshGear(player)
	return true, nil
end

-- Puts a finish on a gun they own, buying it first if it isn't theirs yet (at the `price` shown).
function GunShopService.setFinish(player: Player, id: unknown, finishId: unknown, price: unknown): (boolean, string?)
	local weapon, finish = gunNamed(id), GunFinishes.get(finishId)
	if not weapon or not finish then
		return false, "Bad request"
	end
	if not owns(player, weapon) then
		return false, "Buy the gun first"
	end
	local why = refused(player)
	if why then
		return false, why
	end
	local guns = (PlayerDataService.get(player) :: PlayerDataService.Data).guns
	if finish.price > 0 and not guns.finishes[finish.id] then
		if price ~= finish.price then
			return false, "The price has changed. Check it again."
		end
		if not EconomyService.spend(player, "dirty", finish.price, "guns") then
			return false, "Not enough dirty cash"
		end
		guns.finishes[finish.id] = true
		Analytics.event(player, "FinishBought", finish.price, { finish.id })
	end
	guns.worn[weapon.Id] = if finish.id ~= "stock" then finish.id else nil
	CombatService.refreshGear(player)
	return true, nil
end

---------------------------------------------------------------------------------------------------
-- The range
---------------------------------------------------------------------------------------------------

local function onRange(position: Vector3): boolean
	for _, area in CollectionService:GetTagged(TAGS.RangeArea) do
		if area:IsA("BasePart") then
			local at, half = area.CFrame:PointToObjectSpace(position), area.Size / 2
			if math.abs(at.X) <= half.X and math.abs(at.Y) <= half.Y and math.abs(at.Z) <= half.Z then
				return true
			end
		end
	end
	return false
end

-- The lane with the most room round it.
local function freeLane(): BasePart?
	local best: BasePart?, most = nil, -1
	for _, lane in CollectionService:GetTagged(TAGS.RangeLane) do
		if lane:IsA("BasePart") and lane:IsDescendantOf(workspace) then
			local room = math.huge
			for _, other in Players:GetPlayers() do
				if other.Character then
					room = math.min(room, (other.Character:GetPivot().Position - lane.Position).Magnitude)
				end
			end
			if room > most then
				best, most = lane, room
			end
		end
	end
	return best
end

local function returnLoan(player: Player)
	if loans[player] then
		loans[player] = nil
		CombatService.refreshGear(player)
	end
end

-- Keeps up with who's on the range.
local function checkRange(player: Player)
	local character = player.Character
	local inside = character ~= nil and onRange(character:GetPivot().Position)
	if inside ~= (player:GetAttribute("Range") == true) then
		player:SetAttribute("Range", if inside then true else nil)
	end
	if not inside then
		returnLoan(player)
	end
end

-- Takes the player out to a lane with a gun in their hand: theirs, or one on loan.
function GunShopService.try(player: Player, id: unknown): (boolean, string?)
	local weapon = gunNamed(id)
	if not weapon then
		return false, "Bad request"
	end
	local lane = freeLane()
	if not lane then
		return false, "The range is closed"
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not character or not humanoid or humanoid.Health <= 0 or humanoid.SeatPart or not backpack then
		return false, "Not right now"
	end
	local why = refused(player)
	if why then
		return false, why
	end
	character:PivotTo(lane.CFrame * CFrame.new(0, 3.2, 0))
	player:SetAttribute("Range", true)
	loans[player] = if table.find(GunShopService.carriedBy(player), weapon.Id) then nil else weapon.Id
	humanoid:UnequipTools()
	CombatService.refreshGear(player)
	local tool = backpack:FindFirstChild(weapon.Id)
	if tool and tool:IsA("Tool") then
		humanoid:EquipTool(tool)
	end
	Analytics.event(player, "GunTried", 1, { weapon.Id })
	return true, nil
end

-- how far up a target its round plate starts, which counts as the head (art/blender/arms.py)
local HEAD_FROM = 5.1

-- A shot on the range that hit `instance` at `at`: the target it's part of, whether that was enough to
-- put it down for a while, and whether it was to the head, which does `headTimes` the damage.
local function hitTarget(_player: Player, instance: BasePart, damage: number, at: Vector3, headTimes: number): (Model?, boolean, boolean)
	local model = instance:FindFirstAncestorOfClass("Model")
	if not model or not CollectionService:HasTag(model, TAGS.RangeTarget) then
		return nil, false, false
	end
	local target = targets[model]
	if not target then
		target = { taken = 0, down = false, home = model:GetPivot() }
		targets[model] = target
	end
	if target.down then
		return nil, false, false
	end
	local head = target.home:PointToObjectSpace(at).Y >= HEAD_FROM
	target.taken += if head then damage * headTimes else damage
	if target.taken < CFG.TargetHealth then
		return model, false, head
	end
	target.down = true
	task.spawn(function()
		local function swing(from: number, to: number, steps: number)
			for i = 1, steps do
				model:PivotTo(target.home * CFrame.Angles(math.rad(from + (to - from) * i / steps), 0, 0))
				task.wait()
			end
		end
		-- (over backward, away from whoever shot it)
		swing(0, 86, 7)
		task.wait(CFG.DownSeconds)
		swing(86, 0, 12)
		model:PivotTo(target.home)
		target.taken, target.down = 0, false
	end)
	return model, true, head
end

---------------------------------------------------------------------------------------------------

-- The guns on show, where the client's showroom gets its cars: blown up to fill the turntable, and held
-- a little over it.
local function stockShowroom()
	local folder = ReplicatedStorage:WaitForChild("Showroom")
	for _, weapon in Weapons.List do
		if weapon.Kind ~= "gun" then
			continue
		end
		local tool = GearTools.build(weapon)
		local model = Instance.new("Model")
		model.Name = `Gun_{weapon.Id}`
		for _, source in tool:GetChildren() do
			if source:IsA("BasePart") and source.Transparency < 1 then
				local p = source:Clone()
				p:ClearAllChildren()
				p.Name = string.gsub(p.Name, "^Mesh", "")
				p.Anchored = true
				p.CastShadow = true
				p.Parent = model
			end
		end
		tool:Destroy()
		model.WorldPivot = CFrame.identity
		local size = (select(2, model:GetBoundingBox()) :: any) :: Vector3
		model:ScaleTo((8 + size.Z) / size.Z)
		local middle, full = model:GetBoundingBox()
		local up = full.Y / 2 + 1.4
		model.WorldPivot = CFrame.new(middle.Position - Vector3.new(0, up, 0))
		model:SetAttribute("Extents", full)
		model:SetAttribute("Aim", up)
		model:SetAttribute("Facing", 90)
		model.Parent = folder
	end
end

-- What a target has taken since it last got up (tests).
function GunShopService.debugTaken(model: Model): number
	local target = targets[model]
	return if target then target.taken else 0
end

function GunShopService.init()
	stockShowroom()
	local function atCounter(run: (Player, ...unknown) -> (boolean, string?)): (Player, ...unknown) -> (boolean, string?)
		return function(player: Player, ...: unknown)
			if not isAt(player) then
				return false, `That's done at {CFG.Name}`
			end
			return run(player, ...)
		end
	end
	Remotes.func("GetGuns").OnServerInvoke = GunShopService.view
	Remotes.func("BuyGun").OnServerInvoke = atCounter(GunShopService.buy :: any)
	Remotes.func("SetFinish").OnServerInvoke = atCounter(GunShopService.setFinish :: any)
	Remotes.func("CarryGun").OnServerInvoke = GunShopService.carry
	Remotes.func("TryGun").OnServerInvoke = atCounter(GunShopService.try :: any)

	CombatService.setFinishOf(GunShopService.finishOf)
	CombatService.setCarried(function(player, weaponId)
		return player:GetAttribute("Arena") ~= nil or loans[player] == weaponId or table.find(GunShopService.carriedBy(player), weaponId) ~= nil
	end)
	CombatService.onShot(function(player)
		if not player:GetAttribute("Range") then
			foughtAt[player] = os.clock()
		end
	end)
	local function onPlayer(player: Player)
		local function onCharacter(character: Model)
			local humanoid = character:WaitForChild("Humanoid", 20) :: Humanoid?
			local health = if humanoid then humanoid.Health else 0
			if humanoid then
				humanoid.HealthChanged:Connect(function(now)
					if now < health - 0.5 then
						foughtAt[player] = os.clock()
					end
					health = now
				end)
			end
		end
		player.CharacterAdded:Connect(onCharacter)
		if player.Character then
			task.spawn(onCharacter, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	CombatService.setRange(hitTarget)
	PvpService.addGround({
		allow = function(attacker, victim)
			return if attacker:GetAttribute("Range") or victim:GetAttribute("Range") then false else nil
		end,
		count = function(player, item)
			-- (the arena hands out its own, and those aren't up to them)
			local weapon = gunOfItem[item]
			if not weapon or player:GetAttribute("Arena") then
				return nil
			elseif loans[player] == weapon then
				return 1
			end
			return if table.find(GunShopService.carriedBy(player), weapon) then nil else 0
		end,
	})
	PlayerDataService.onLeft(function(player)
		last[player], loans[player], foughtAt[player] = nil, nil, nil
	end)
	task.spawn(function()
		while true do
			task.wait(0.4)
			for _, player in Players:GetPlayers() do
				checkRange(player)
			end
		end
	end)
end

function GunShopService.debugReset(player: Player)
	last[player], foughtAt[player] = nil, nil
end

function GunShopService.debugIsAt(player: Player): boolean
	return isAt(player)
end

function GunShopService.debugHit(player: Player, instance: BasePart, damage: number): (Model?, boolean)
	return hitTarget(player, instance, damage)
end

return GunShopService
