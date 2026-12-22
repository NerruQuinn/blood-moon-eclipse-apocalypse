--[[
	BloodMoonServer
	Authority for Blood Moon: Eclipse Apocalypse. Clients may only ask to cast; the server decides
	whether the cast starts, who is targeted, where the strike lands and who takes damage.

	Messages to clients through CastBloodMoon (first argument is the action):
	  Begin     { Id, UserId, Character, Base, Focus, Seed }
	  Lock      { Id, Position }     the place of the strike is final from here on
	  Interrupt { Id }
	  Rejected  { Remaining }        only to the player who asked
	  Cooldown  { Duration }         only to the caster

	Other server scripts can interrupt a cast before it is locked by setting the attribute
	"BloodMoonInterrupt" to true on the caster's character.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local BloodMoonSystem = ReplicatedStorage:WaitForChild("BloodMoonSystem")
local Config = require(BloodMoonSystem.Modules.Config)
local castRemote: RemoteEvent = BloodMoonSystem.Remotes.CastBloodMoon

local effectsFolder = Workspace:FindFirstChild("BloodMoonEffects")
if not effectsFolder then
	effectsFolder = Instance.new("Folder")
	effectsFolder.Name = "BloodMoonEffects"
	effectsFolder.Parent = Workspace
end

type Cast = {
	Id: string,
	Player: Player,
	Character: Model,
	Humanoid: Humanoid,
	Root: BasePart,
	Direction: Vector3,
	Time: number,
	State: string, -- "Channeling", "Locked", "Aftermath"
	Movement: { [string]: any }?,
	Target: Model?,
	Focus: Vector3, -- ground position of the strike
	Connections: { RBXScriptConnection },
}

local casts: { [Player]: Cast } = {}
local cooldownEnds: { [Player]: number } = {}
local lastRequest: { [Player]: number } = {}
local nextId = 0
local heartbeat: RBXScriptConnection?

--------------------------------------------------------------------------------
-- Movement lock
--------------------------------------------------------------------------------

local LOCKED = { WalkSpeed = 0, JumpPower = 0, JumpHeight = 0, AutoRotate = false }

local function lockMovement(cast: Cast)
	local saved = {}
	for property, value in LOCKED do
		saved[property] = (cast.Humanoid :: any)[property]
		;(cast.Humanoid :: any)[property] = value
	end
	cast.Movement = saved
end

local function unlockMovement(cast: Cast)
	if not cast.Movement then
		return
	end
	for property, value in cast.Movement do
		(cast.Humanoid :: any)[property] = value
	end
	cast.Movement = nil
end

--------------------------------------------------------------------------------
-- Cast life cycle
--------------------------------------------------------------------------------

local function setCooldown(player: Player, duration: number)
	cooldownEnds[player] = os.clock() + duration
	castRemote:FireClient(player, "Cooldown", { Duration = duration })
end

local function finish(cast: Cast)
	unlockMovement(cast)
	for _, connection in cast.Connections do
		connection:Disconnect()
	end
	table.clear(cast.Connections)
	cast.Character:SetAttribute("BloodMoonCasting", nil)
	if casts[cast.Player] == cast then
		casts[cast.Player] = nil
	end
	if next(casts) == nil and heartbeat then
		heartbeat:Disconnect()
		heartbeat = nil
	end
end

-- The caster holds the eclipse until it is locked onto its place; up to then it can be broken.
local function interrupt(cast: Cast)
	if cast.State ~= "Channeling" then
		return
	end
	castRemote:FireAllClients("Interrupt", { Id = cast.Id })
	finish(cast)
	if cast.Player.Parent then
		setCooldown(cast.Player, math.min(Config.Ability.InterruptCooldown, Config.GetCooldown()))
	end
end

--------------------------------------------------------------------------------
-- Targeting and damage
--------------------------------------------------------------------------------

local function canDamage(cast: Cast, target: Model): boolean
	if target == cast.Character then
		return false
	end
	local victim = Players:GetPlayerFromCharacter(target)
	if victim and not Config.Damage.FriendlyFire then
		local sameTeam = victim.Team ~= nil and victim.Team == cast.Player.Team and not victim.Neutral
		return not sameTeam
	end
	return true
end

-- The living character closest to the caster's line of sight.
local function findTarget(cast: Cast): Model?
	local settings = Config.Strike
	local origin = cast.Root.Position
	local best, bestScore = nil, math.huge
	for _, humanoid in Workspace:QueryDescendants("Humanoid") do
		local model = humanoid.Parent
		local root = humanoid.RootPart
		if root and model and model:IsA("Model") and humanoid.Health > 0 and canDamage(cast, model) then
			local offset = root.Position - origin
			local flat = Vector3.new(offset.X, 0, offset.Z)
			local distance = flat.Magnitude
			if distance > 4 and offset.Magnitude <= settings.MaxDistance then
				local angle = math.deg(cast.Direction:Angle(flat))
				local score = distance * (1 + angle / 20)
				if angle <= settings.AimAngle and score < bestScore then
					best, bestScore = model, score
				end
			end
		end
	end
	return best
end

-- Ground under `position`. Characters stand on the ground, they are not the ground.
local function groundBelow(cast: Cast, position: Vector3): Vector3
	local ignore: { Instance } = { cast.Character, effectsFolder }
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	for _ = 1, 8 do
		params.FilterDescendantsInstances = ignore
		local result = Workspace:Raycast(position + Vector3.yAxis * 6, Vector3.yAxis * -120, params)
		if not result then
			break
		end
		local model = result.Instance:FindFirstAncestorOfClass("Model")
		if model and model:FindFirstChildOfClass("Humanoid") then
			table.insert(ignore, model)
		else
			return result.Position
		end
	end
	return Vector3.new(position.X, cast.Root.Position.Y - 3, position.Z)
end

-- Where the strike lands at this moment: on the target, but not too close and not too far away.
local function aim(cast: Cast): Vector3
	local settings = Config.Strike
	local origin = cast.Root.Position
	local target = cast.Target
	local humanoid = target and target:FindFirstChildOfClass("Humanoid")
	local root = humanoid and humanoid.RootPart
	local place = origin + cast.Direction * settings.DefaultDistance
	if root and root:IsDescendantOf(Workspace) then
		place = root.Position
	end
	local flat = Vector3.new(place.X - origin.X, 0, place.Z - origin.Z)
	local way = if flat.Magnitude > 1 then flat.Unit else cast.Direction
	local distance = math.clamp(flat.Magnitude, settings.MinDistance, settings.MaxDistance)
	return groundBelow(cast, Vector3.new(origin.X, place.Y, origin.Z) + way * distance)
end

local function explode(cast: Cast)
	local settings = Config.Damage
	local position = cast.Focus
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { cast.Character, effectsFolder }

	local damaged = {}
	for _, part in Workspace:GetPartBoundsInRadius(position, settings.Radius, params) do
		local model = part:FindFirstAncestorOfClass("Model")
		local humanoid = model and model:FindFirstChildOfClass("Humanoid")
		while model and not humanoid do
			model = model:FindFirstAncestorOfClass("Model")
			humanoid = model and model:FindFirstChildOfClass("Humanoid")
		end
		if model and humanoid and not damaged[humanoid] and humanoid.Health > 0 and canDamage(cast, model) then
			damaged[humanoid] = true
			local root = humanoid.RootPart
			local offset = (if root then root.Position else part.Position) - position
			local falloff = 1 - math.clamp(offset.Magnitude / settings.Radius, 0, 1)
			humanoid:TakeDamage(settings.Min + (settings.Max - settings.Min) * falloff)

			if root and not root.Anchored and not Players:GetPlayerFromCharacter(model) then
				local flat = Vector3.new(offset.X, 0, offset.Z)
				local away = if flat.Magnitude > 0.1 then flat.Unit else cast.Direction
				root:ApplyImpulse((away + Vector3.yAxis * 0.7) * settings.NpcKnockback * (0.4 + 0.6 * falloff) * root.AssemblyMass)
			end
		end
	end
end

--------------------------------------------------------------------------------
-- State machine
--------------------------------------------------------------------------------

local function stepCast(cast: Cast, dt: number)
	cast.Time += dt
	if cast.State == "Channeling" then
		if not cast.Root:IsDescendantOf(Workspace) or cast.Humanoid.Health <= 0 then
			interrupt(cast)
		elseif cast.Time >= Config.TimeOf("Lock") then
			cast.State = "Locked"
			cast.Focus = aim(cast)
			castRemote:FireAllClients("Lock", { Id = cast.Id, Position = cast.Focus })
		end
	elseif cast.State == "Locked" then
		if cast.Time >= Config.TimeOf("Detonation") then
			cast.State = "Aftermath"
			explode(cast)
		end
	elseif cast.Time >= Config.TimeOf("Finish") then
		finish(cast)
	end
end

local function stepAll(dt: number)
	for _, cast in casts do
		local ok, err = pcall(stepCast, cast, dt)
		if not ok then
			-- Never leave a player frozen because of an error
			warn(`[BloodMoon] Cast stopped: {err}`)
			castRemote:FireAllClients("Interrupt", { Id = cast.Id })
			finish(cast)
		end
	end
end

--------------------------------------------------------------------------------
-- Requests
--------------------------------------------------------------------------------

local function isGrounded(root: BasePart, humanoid: Humanoid, character: Model): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local reach = root.Size.Y / 2 + math.max(humanoid.HipHeight, 2) + 1.5
	return Workspace:Spherecast(root.Position, 0.8, Vector3.yAxis * -reach, params) ~= nil
end

local function requestCast(player: Player)
	local remaining = (cooldownEnds[player] or 0) - os.clock()
	if casts[player] or remaining > 0 then
		castRemote:FireClient(player, "Rejected", { Remaining = math.max(remaining, 0) })
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = humanoid and humanoid.RootPart
	if
		not character
		or not humanoid
		or not root
		or humanoid.Health <= 0
		or humanoid.Sit
		or root.Anchored
		or (Config.Ability.RequireGrounded and not isGrounded(root, humanoid, character))
	then
		castRemote:FireClient(player, "Rejected", { Remaining = 0 })
		return
	end

	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	local direction = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.new(0, 0, -1)

	nextId += 1
	local cast: Cast = {
		Id = `{player.UserId}-{nextId}`,
		Player = player,
		Character = character,
		Humanoid = humanoid,
		Root = root,
		Direction = direction,
		Time = 0,
		State = "Channeling",
		Movement = nil,
		Target = nil,
		Focus = root.Position,
		Connections = {},
	}
	casts[player] = cast
	cast.Target = findTarget(cast)
	cast.Focus = aim(cast)
	lockMovement(cast)
	character:SetAttribute("BloodMoonInterrupt", nil)
	character:SetAttribute("BloodMoonCasting", true)
	table.insert(cast.Connections, humanoid.Died:Connect(function()
		interrupt(cast)
	end))
	table.insert(cast.Connections, character:GetAttributeChangedSignal("BloodMoonInterrupt"):Connect(function()
		if character:GetAttribute("BloodMoonInterrupt") then
			character:SetAttribute("BloodMoonInterrupt", nil)
			interrupt(cast)
		end
	end))
	setCooldown(player, math.max(Config.GetCooldown(), Config.TimeOf("Finish")))

	castRemote:FireAllClients("Begin", {
		Id = cast.Id,
		UserId = player.UserId,
		Character = character,
		Base = CFrame.lookAlong(root.Position, direction),
		Focus = cast.Focus,
		Seed = math.random(1, 2 ^ 30),
	})
	if not heartbeat then
		heartbeat = RunService.Heartbeat:Connect(stepAll)
	end
end

castRemote.OnServerEvent:Connect(function(player: Player, action: unknown)
	local now = os.clock()
	if now - (lastRequest[player] or 0) < Config.Ability.MinRequestInterval then
		return
	end
	lastRequest[player] = now
	-- Nothing but the action name is read from the client
	if action == "Cast" then
		requestCast(player)
	elseif action == "Interrupt" and Config.IsTestMode() then
		local cast = casts[player]
		if cast then
			interrupt(cast)
		end
	end
end)

--------------------------------------------------------------------------------
-- Players
--------------------------------------------------------------------------------

local function onPlayer(player: Player)
	player.CharacterRemoving:Connect(function(character)
		local cast = casts[player]
		if cast and cast.Character == character then
			interrupt(cast) -- does nothing once the strike is locked
		end
	end)
end
Players.PlayerAdded:Connect(onPlayer)
for _, player in Players:GetPlayers() do
	onPlayer(player)
end

Players.PlayerRemoving:Connect(function(player)
	local cast = casts[player]
	if cast then
		castRemote:FireAllClients("Interrupt", { Id = cast.Id })
		finish(cast)
	end
	cooldownEnds[player] = nil
	lastRequest[player] = nil
end)

--------------------------------------------------------------------------------
-- Test mode: practice dummies that come back after they are defeated
--------------------------------------------------------------------------------

if Config.IsTestMode() and Config.TestMode.Dummies > 0 then
	local spawnLocation = Workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	local origin = if spawnLocation then spawnLocation.CFrame else CFrame.new(0, 5, 0)
	local folder = Instance.new("Folder")
	folder.Name = "BloodMoonTestDummies"
	folder.Parent = Workspace

	local function spawnDummy(index: number)
		local ok, dummy = pcall(function()
			return Players:CreateHumanoidModelFromDescriptionAsync(Instance.new("HumanoidDescription"), Enum.HumanoidRigType.R15)
		end)
		if not ok then
			warn(`[BloodMoon] Test dummy could not be created: {dummy}`)
			return
		end
		local spread = (index - (Config.TestMode.Dummies + 1) / 2) * 11
		local place = origin * CFrame.new(spread, 0, -Config.TestMode.DummyDistance - (index % 2) * 10)
		local ground = Workspace:Raycast(place.Position + Vector3.yAxis * 40, Vector3.yAxis * -120)
		local floor = if ground then ground.Position else place.Position
		dummy.Name = `Blood Moon Dummy {index}`
		dummy:PivotTo(CFrame.lookAlong(floor + Vector3.yAxis * 3.2, -origin.LookVector))
		dummy.Parent = folder
		local humanoid = dummy:FindFirstChildOfClass("Humanoid")
		humanoid.Died:Once(function()
			task.wait(3)
			dummy:Destroy()
			spawnDummy(index)
		end)
	end
	for index = 1, Config.TestMode.Dummies do
		task.spawn(spawnDummy, index)
	end
end
