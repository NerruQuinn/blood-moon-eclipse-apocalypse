--[[
	BloodMoonClient
	Input, HUD and the presentation of every cast in the server.

	Each cast becomes a Session with its own TimelineController. The session writes the score of
	the ability on that clock: motion, sound, light and camera accents. The effect stage and the
	camera add their own cues to the same clock, so nothing runs by itself.

	All clients near the caster see animation, effects, the red sky and the moon. Only the caster's
	client gets the cinematic camera. One PreRender connection drives everything, and it only
	exists while a cast is running.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local BloodMoonSystem = ReplicatedStorage:WaitForChild("BloodMoonSystem")
local Modules = BloodMoonSystem:WaitForChild("Modules")
local Config = require(Modules:WaitForChild("Config"))
local AnimationController = require(Modules:WaitForChild("AnimationController"))
local CameraController = require(Modules:WaitForChild("CameraController"))
local EnvironmentController = require(Modules:WaitForChild("EnvironmentController"))
local SoundController = require(Modules:WaitForChild("SoundController"))
local TimelineController = require(Modules:WaitForChild("TimelineController"))
local VFXController = require(Modules:WaitForChild("VFXController"))
local castRemote: RemoteEvent = BloodMoonSystem:WaitForChild("Remotes"):WaitForChild("CastBloodMoon")

local timeline = Config.Timeline
local qualityLevel = Config.QualityLevel

VFXController.Init()
task.spawn(AnimationController.Preload)

--------------------------------------------------------------------------------
-- Session
--------------------------------------------------------------------------------

local INTERRUPT_FADE = 0.6 -- seconds

local sessions: { [string]: any } = {}

local Session = {}
Session.__index = Session

local function playerCharacters(): { Instance }
	local list: { Instance } = { VFXController.GetFolder() }
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(list, other.Character)
		end
	end
	return list
end

local function findGround(base: CFrame, ignore: { Instance }): CFrame
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local result = Workspace:Raycast(base.Position, Vector3.yAxis * -12, params)
	local position = if result then result.Position else base.Position - Vector3.yAxis * 3
	return base.Rotation + position
end

function Session.new(data)
	local character = data.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return nil -- streamed out: nothing to show
	end
	local isLocal = data.UserId == player.UserId
	local distance = (data.Base.Position - Workspace.CurrentCamera.CFrame.Position).Magnitude
	if not isLocal and distance > Config.Sky.EffectRadius then
		return nil
	end

	local self = setmetatable({}, Session)
	self.Id = data.Id
	self.Character = character
	self.IsLocal = isLocal
	self.Base = CFrame.lookAlong(if isLocal then root.Position else data.Base.Position, data.Base.LookVector)
	self._body = root.CFrame
	self._palm = root.Position

	local ignore = playerCharacters()
	local ground = findGround(self.Base, ignore)
	self._clock = TimelineController.new()

	-- One sky for everybody: the caster's own cast takes it over from a cast nearby
	if isLocal then
		for _, other in sessions do
			other:ReleaseSky()
		end
	end
	if isLocal or distance <= Config.Sky.SharedRadius then
		self._environment = EnvironmentController.Begin(ground, VFXController.GetFolder())
	end

	self._animation = AnimationController.new(character, isLocal)
	self._sound = SoundController.new(VFXController.GetFolder(), self.Base.Position)
	self._stage = VFXController.CreateStage({
		Ground = ground,
		Focus = data.Focus,
		Seed = data.Seed,
		Timeline = self._clock,
		Environment = self._environment,
		Ignore = ignore,
	})
	self._stage.OnShake = function(position, strength)
		if self._camera then
			self._camera:ShakeFrom(position, strength)
		end
	end
	self._stage.OnBolt = function()
		self._sound:Play("Bolt", 1, 0.85 + math.random() * 0.4)
	end
	self._stage.OnBlast = function(_, size)
		self._sound:Play("Blast", math.clamp(size / 45, 0.4, 1.2), 0.75 + math.random() * 0.4)
	end

	if isLocal then
		root.AssemblyLinearVelocity = Vector3.new(0, root.AssemblyLinearVelocity.Y, 0)
		if Config.Camera.Enabled then
			self._camera = CameraController.Begin(ground, self.Base, self._environment, self._clock, ignore)
			self._camera.Focus = data.Focus
			self._hud = player.PlayerGui:FindFirstChild("BloodMoonHud")
			if self._hud then
				self._hud.Enabled = false
			end
		end
	end
	self:_compose()
	return self
end

-- The score. Every entry is a cue on the one clock of this cast.
function Session:_compose()
	local clock, animation, sound = self._clock, self._animation, self._sound
	local function at(time: number, callback: () -> ())
		clock:At(time, callback)
	end
	local function camera(method: string, ...)
		if self._camera then
			self._camera[method](self._camera, ...)
		end
	end
	local function environment(method: string, ...)
		if self._environment then
			self._environment[method](self._environment, ...)
		end
	end

	-- An uploaded animation leads: the clock waits for its markers. The strike also waits for
	-- the server, but never forever.
	for marker, time in { Catch = timeline.Catch, Slam = timeline.Slam, Detonate = timeline.Detonation } do
		clock:Gate(time, function()
			return animation:HasReached(marker)
		end, timeline.MarkerGrace)
	end
	clock:Gate(timeline.Detonation - 0.3, function()
		return self._locked == true
	end, timeline.ConfirmTimeout)

	for stage, time in {
		Omen = timeline.Omen, Offering = timeline.Awakening, Raise = timeline.Kingdom,
		Eclipse = timeline.Descent, Judgement = timeline.Command, Recovery = timeline.Return,
	} do
		at(time, function()
			animation:Play(stage)
		end)
	end

	-- 01 The Red Omen
	at(timeline.Omen, function()
		environment("SetLevel", 1, 1.5)
		sound:Play("Omen")
		sound:Rush(0.5, 0.3, 2)
	end)
	at(timeline.MoonRise, function()
		sound:Play("MoonRise")
		camera("Quake", 1.6, 0.22)
	end)
	-- 02 Crimson Awakening
	at(timeline.Awakening, function()
		camera("Shake", 0.16)
	end)
	at(timeline.Drop, function()
		sound:Rush(0.8, 0.95, timeline.Catch - timeline.Drop)
	end)
	at(timeline.Catch, function()
		sound:Play("Catch")
		sound:Rush(0.3, 0.3, 0.2)
		camera("Shake", 0.34)
		camera("Flash", 0.14)
	end)
	at(timeline.Slam, function()
		sound:Play("Slam")
		sound:Rush(1, 0.34, 0.2)
		camera("Shake", 0.8)
		camera("Quake", 1.4, 0.55)
		camera("Flash", 0.42)
	end)
	-- The kingdom
	at(timeline.Kingdom, function()
		sound:Play("Rise")
		camera("Quake", 2.6, 0.42)
	end)
	at(timeline.Ascent, function()
		sound:Play("Rise", 0.9, 0.88)
	end)
	at(timeline.Revelation, function()
		sound:Play("Toll")
	end)
	at(timeline.GateOpen, function()
		sound:Play("Gate")
		camera("Shake", 0.3)
		camera("Flash", 0.16)
	end)
	at(timeline.Descent, function()
		sound:Rush(1, 0.24, 0.6)
	end)
	-- 03 Eclipse Formation
	at(timeline.Eclipse, function()
		sound:Play("Eclipse")
		sound:Rush(0.8, 0.5, timeline.Command - timeline.Eclipse)
		camera("Shake", 0.55)
		camera("Quake", 1.8, 0.5)
		camera("Flash", 0.4)
	end)
	at(timeline.Command, function()
		sound:Rush(1.9, 2.3, timeline.Detonation - timeline.Command)
		camera("Quake", 1, 0.55)
	end)
	at(timeline.Command + 0.12, function()
		environment("SetDim", 1, 0.42) -- the held breath
	end)
	-- 04 Divine Detonation
	at(timeline.Detonation, function()
		sound:SetPosition(self._stage.Focus)
		sound:Play("Detonation")
		sound:Rush(1.6, 0.32, 0.1)
		environment("SetDim", 0, 0.05)
		camera("ImpactFrame", 0.15, true)
		camera("Flash", 1.35)
		camera("Shake", 1)
		camera("Quake", 3.4, 1)
	end)
	-- 05 Apocalyptic Expansion
	at(timeline.Apocalypse, function()
		camera("Shake", 0.25)
	end)
	-- 06 The Aftermath
	at(timeline.Aftermath, function()
		sound:Play("Aftermath")
		sound:Rush(0.35, 0.22, 1)
	end)
	at(timeline.Return, function()
		environment("SetLevel", 0, timeline.Finish - timeline.Return)
		sound:Rush(0, 0.2, 0.6)
	end)
	at(timeline.Finish, function()
		self:End()
	end)
end

function Session:OnLock(position: Vector3)
	self._locked = true
	self._stage:SetFocus(position)
	if self._camera then
		self._camera.Focus = position
	end
end

local function torsoOf(character: Model): BasePart?
	return (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")) :: BasePart?
end

function Session:Step(dt: number)
	self._clock:Step(dt)
	if self._interrupted then
		self._interrupted -= dt
		if self._interrupted <= 0 then
			self:End()
		end
	end
	if self._ended then
		return
	end
	if self._camera then
		self._camera:Step(dt)
	end
	-- Keeps the last pose when the character is removed half way
	local torso = torsoOf(self.Character)
	if torso and self.Character:IsDescendantOf(Workspace) then
		self._body = torso.CFrame
		self._palm = AnimationController.GetPalm(self.Character, self._clock.Time > timeline.Kingdom)
	end
	local eye = Workspace.CurrentCamera.CFrame
	local moved = dt * Config.TimelineSpeed
	if self._environment then
		self._environment:Step(moved, self._clock.Time, eye.Position, self._stage.Moon)
	end
	self._stage:Step(moved, eye, self._body, self._palm)
end

-- The server cancelled the cast: everything sinks back and the camera glides to the player.
function Session:Interrupt()
	if self._ended or self._interrupted or self._clock.Time >= timeline.Detonation then
		return
	end
	self._interrupted = INTERRUPT_FADE + 0.1
	self._clock:Stop()
	self._animation:Stop(0.25)
	self._sound:Destroy(0.7)
	self._stage:Dissolve(INTERRUPT_FADE * 0.8)
	if self._environment then
		self._environment:SetDim(0, 0.2)
		self._environment:SetLevel(0, INTERRUPT_FADE * Config.TimelineSpeed)
	end
	if self._camera then
		self._camera:Return(INTERRUPT_FADE)
	end
end

-- Gives the camera back early, for example when the caster dies during the strike.
function Session:ReleaseCamera()
	if self._camera then
		self._camera:Restore()
		self._camera = nil
	end
	if self._hud then
		self._hud.Enabled = true
		self._hud = nil
	end
end

function Session:ReleaseSky()
	if self._environment then
		self._environment:Destroy()
		self._environment = nil
		self._stage:RemoveSky()
	end
end

function Session:End()
	if self._ended then
		return
	end
	self._ended = true
	sessions[self.Id] = nil
	self:ReleaseCamera()
	self:ReleaseSky()
	self._clock:Stop()
	self._animation:Stop(0.2)
	self._stage:Destroy()
	self._sound:Destroy(4)
end

--------------------------------------------------------------------------------
-- Frame loop
--------------------------------------------------------------------------------

local frameConnection: RBXScriptConnection?

local function onFrame(dt: number)
	dt = math.min(dt, 0.1)
	for id, session in sessions do
		local ok, err = pcall(session.Step, session, dt)
		if not ok then
			-- Never leave a player in a broken cinematic
			warn(`[BloodMoon] Session stopped: {err}`)
			sessions[id] = nil
			pcall(session.End, session)
			CameraController.ForceRestore()
			EnvironmentController.ForceRestore()
		end
	end
	if next(sessions) == nil and frameConnection then
		frameConnection:Disconnect()
		frameConnection = nil
	end
end

local function ensureFrameLoop()
	if not frameConnection then
		frameConnection = RunService.PreRender:Connect(onFrame)
	end
end

--------------------------------------------------------------------------------
-- HUD
--------------------------------------------------------------------------------

local cooldownStart, cooldownDuration = 0, 0

local hud = Instance.new("ScreenGui")
hud.Name = "BloodMoonHud"
hud.ResetOnSpawn = false

local button = Instance.new("TextButton")
button.Name = "Cast"
button.AnchorPoint = Vector2.new(0.5, 1)
button.Position = UDim2.new(0.5, 0, 1, -22)
button.Size = UDim2.fromOffset(62, 62)
button.BackgroundColor3 = Color3.fromRGB(26, 2, 8)
button.BackgroundTransparency = 0.1
button.AutoButtonColor = false
button.Text = ""
button.ClipsDescendants = true
button.Parent = hud
Instance.new("UICorner", button).CornerRadius = UDim.new(1, 0)

local stroke = Instance.new("UIStroke")
stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
stroke.Thickness = 2
stroke.Color = Config.Palette.Scarlet
stroke.Parent = button

local fill = Instance.new("Frame")
fill.Name = "Cooldown"
fill.AnchorPoint = Vector2.new(0, 1)
fill.Position = UDim2.fromScale(0, 1)
fill.Size = UDim2.fromScale(1, 0)
fill.BackgroundColor3 = Config.Palette.Blood
fill.BackgroundTransparency = 0.45
fill.BorderSizePixel = 0
fill.Parent = button

local label = Instance.new("TextLabel")
label.BackgroundTransparency = 1
label.Size = UDim2.fromScale(1, 1)
label.Font = Enum.Font.GothamBold
label.TextSize = 24
label.TextColor3 = Config.Palette.White
label.ZIndex = 2
label.Parent = button

local testLabel: TextLabel?
if Config.IsTestMode() then
	local text = Instance.new("TextLabel")
	text.Name = "TestMode"
	text.AnchorPoint = Vector2.new(0.5, 1)
	text.Position = UDim2.new(0.5, 0, 1, -92)
	text.Size = UDim2.fromOffset(460, 18)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamMedium
	text.TextSize = 13
	text.TextColor3 = Config.Palette.White
	text.TextStrokeTransparency = 0.6
	text.Parent = hud
	testLabel = text
end
hud.Parent = player:WaitForChild("PlayerGui")

-- The meshes and textures take some seconds after joining. A cast before that would show stand-ins.
local function isReady(): boolean
	return VFXController.GetFolder():GetAttribute("Ready") == true
end

local function castKeyName(): string
	if UserInputService.PreferredInput == Enum.PreferredInput.Touch then
		return "☾"
	elseif UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		return UserInputService:GetStringForKeyCode(Config.Input.Gamepad)
	end
	return UserInputService:GetStringForKeyCode(Config.Input.Keyboard)
end

local function refreshHud()
	local remaining = cooldownStart + cooldownDuration - os.clock()
	label.Text = if not isReady() then "..." elseif remaining > 0 then tostring(math.ceil(remaining)) else castKeyName()
	stroke.Color = if remaining > 0 or not isReady() then Config.Palette.Deep else Config.Palette.Scarlet
	if testLabel then
		local test = Config.TestMode
		testLabel.Text = `TEST MODE   {test.InterruptKey.Name}: interrupt   {test.QualityKey.Name}: quality ({qualityLevel})`
	end
end
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refreshHud)
VFXController.GetFolder():GetAttributeChangedSignal("Ready"):Connect(refreshHud)
refreshHud()

local countdown: thread?
local function startCooldown(duration: number)
	cooldownStart, cooldownDuration = os.clock(), duration
	fill.Size = UDim2.fromScale(1, 1)
	TweenService:Create(fill, TweenInfo.new(duration, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(1, 0) }):Play()
	if countdown then
		task.cancel(countdown)
	end
	countdown = task.spawn(function()
		while os.clock() < cooldownStart + cooldownDuration do
			refreshHud()
			task.wait(0.1)
		end
		countdown = nil
		refreshHud()
	end)
end

--------------------------------------------------------------------------------
-- Server messages
--------------------------------------------------------------------------------

local handlers = {}

function handlers.Begin(data)
	local session = Session.new(data)
	if session then
		sessions[data.Id] = session
		ensureFrameLoop()
	end
end

function handlers.Lock(data)
	local session = sessions[data.Id]
	if session then
		session:OnLock(data.Position)
	end
end

function handlers.Interrupt(data)
	local session = sessions[data.Id]
	if session then
		session:Interrupt()
	end
end

function handlers.Cooldown(data)
	startCooldown(data.Duration)
end

function handlers.Rejected()
	stroke.Color = Config.Palette.White
	task.delay(0.2, refreshHud)
end

castRemote.OnClientEvent:Connect(function(action: string, data)
	local handler = handlers[action]
	if handler then
		handler(data)
	end
end)

--------------------------------------------------------------------------------
-- Death and respawn
--------------------------------------------------------------------------------

local function releaseOwnCamera()
	for _, session in sessions do
		if session.IsLocal then
			session:ReleaseCamera()
		end
	end
	CameraController.ForceRestore()
end

local function watchCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid then
		humanoid.Died:Once(releaseOwnCamera)
	end
end
player.CharacterAdded:Connect(watchCharacter)
player.CharacterRemoving:Connect(releaseOwnCamera)
if player.Character then
	task.spawn(watchCharacter, player.Character)
end

--------------------------------------------------------------------------------
-- Input (Input Action System: one action, one binding per device)
--------------------------------------------------------------------------------

local context = Instance.new("InputContext")
context.Name = "BloodMoonInput"

local function addAction(name: string, bindings: { any }, callback: () -> ())
	local action = Instance.new("InputAction")
	action.Name = name
	action.Type = Enum.InputActionType.Bool
	for _, source in bindings do
		local binding = Instance.new("InputBinding")
		if typeof(source) == "EnumItem" then
			binding.KeyCode = source
		else
			binding.UIButton = source
		end
		binding.Parent = action
	end
	action.Pressed:Connect(function()
		if not UserInputService:GetFocusedTextBox() and not GuiService.MenuIsOpen then
			callback()
		end
	end)
	action.Parent = context
end

addAction("Cast", { Config.Input.Keyboard, Config.Input.Gamepad, button }, function()
	if isReady() then
		castRemote:FireServer("Cast")
	end
end)

if Config.IsTestMode() then
	addAction("Interrupt", { Config.TestMode.InterruptKey }, function()
		castRemote:FireServer("Interrupt")
	end)
	addAction("Quality", { Config.TestMode.QualityKey }, function()
		local order = Config.QualityOrder
		qualityLevel = order[table.find(order, qualityLevel) % #order + 1]
		VFXController.SetQuality(qualityLevel)
		refreshHud()
	end)
end
context.Parent = BloodMoonSystem
