--[[
	CameraController
	The film of the ability, for the caster only. Eleven shots, and none of them stands still:

	  LunarReveal   low behind the caster, tilts up to the waking moon
	  Awakening     orbit with the moon behind, drops to the ground with the palm, rises with the runes
	  FirstTower    from the foot of the clock tower while it climbs out of the earth
	  Ascent        up along the face of the cathedral
	  Revelation    crane over the whole kingdom while the gate opens
	  Silhouette    long lens: spires in front of the moon as the shadow slides over it
	  Eclipse       whip up from the floating caster into the rings
	  Judgement     face to face with the caster who tears down the sky
	  Detonation    hurled backwards by the blast
	  Apocalypse    high and wide: waves, pillars and the falling kingdom
	  Aftermath     behind the caster, small under the moon

	Then the camera glides back to the player. The original camera is saved by Begin and given
	back by Restore; a watchdog and ForceRestore guarantee it even if a cast breaks half way.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Config = require(script.Parent.Config)

local timeline = Config.Timeline

local CameraController = {}
CameraController.__index = CameraController

local active: any = nil

local function ease(alpha: number, style: string, direction: string): number
	return TweenService:GetValue(math.clamp(alpha, 0, 1), (Enum.EasingStyle :: any)[style], (Enum.EasingDirection :: any)[direction])
end

local function lerp(from: number, to: number, alpha: number): number
	return from + (to - from) * alpha
end

local function range(value: number, from: number, to: number): number
	return math.clamp((value - from) / (to - from), 0, 1)
end

--------------------------------------------------------------------------------
-- Shots
--
-- A shot gets the time since it started and returns the CFrame, the field of view and, if walls
-- of the map must not come between them, the point that has to stay visible.
-- Points are given as seen from the caster: x to the right, y up from the ground, ahead.
--------------------------------------------------------------------------------

local Shots = {}

local function spot(self, x: number, y: number, ahead: number): Vector3
	return self.Ground * Vector3.new(x, y, -ahead)
end

-- Same, around the place of the strike.
local function around(self, x: number, y: number, ahead: number): Vector3
	return self.Focus + self.Ground:VectorToWorldSpace(Vector3.new(x, y, -ahead))
end

-- Direction with the angles in degrees: yaw to the right of the cast, pitch up.
local function gaze(self, yaw: number, pitch: number): Vector3
	local a, e = math.rad(yaw), math.rad(pitch)
	return self.Ground:VectorToWorldSpace(Vector3.new(math.sin(a) * math.cos(e), math.sin(e), -math.cos(a) * math.cos(e)))
end

local function roll(degrees: number): CFrame
	return CFrame.Angles(0, 0, math.rad(degrees))
end

function Shots.LunarReveal(self, time: number)
	local length = timeline.Awakening
	local dolly = ease(time / length, "Sine", "InOut")
	local tilt = ease((time - 0.35) / (length - 0.55), "Quad", "InOut")
	local eye = spot(self, lerp(2.6, 1.3, dolly), lerp(2.2, 1.1, dolly), lerp(-8.5, -14.5, dolly))
	return CFrame.lookAlong(eye, gaze(self, lerp(-6, 0, dolly), lerp(3, 25, tilt))), lerp(64, 55, tilt), spot(self, 0, 3, 0)
end

function Shots.Awakening(self, time: number)
	local slam = timeline.Slam - timeline.Awakening
	local length = timeline.Kingdom - timeline.Awakening
	local near = ease(time / slam, "Sine", "InOut")
	local away = ease((time - slam + 0.08) / (length - slam + 0.3), "Quart", "Out")
	local angle = math.rad(lerp(184, 222, ease(time / length, "Sine", "InOut")))
	local distance = lerp(lerp(14.5, 7.6, near), 22, away)
	local eye = spot(self, math.sin(angle) * distance, lerp(lerp(1.1, 1.7, near), 8.5, away), math.cos(angle) * distance)
	-- First the raised hand and the moon, then the ground that lights up
	local up = (spot(self, 0, lerp(4.4, 6.4, near), 0) - eye).Unit:Lerp(gaze(self, 0, 30), 0.38 - 0.1 * near)
	local down = (spot(self, 0, 1.2, 13) - eye).Unit
	local look = up:Lerp(down, ease((time - slam + 0.16) / 0.3, "Quad", "InOut"))
	return CFrame.lookAlong(eye, look.Unit) * roll(lerp(0, -5, near) * (1 - away)), lerp(lerp(55, 60, near), 78, away), spot(self, 0, 3, 0)
end

function Shots.FirstTower(self, time: number)
	local length = timeline.Ascent - timeline.Kingdom
	local move = ease(time / length, "Sine", "InOut")
	local climb = ease(time / (length * 0.9), "Cubic", "Out")
	local eye = spot(self, lerp(-98, -107, move), lerp(4.5, 2.4, move), lerp(54, 70, move))
	return CFrame.lookAt(eye, spot(self, lerp(-112, -116, climb), lerp(24, 100, climb), 152)) * roll(lerp(9, 3, move)), lerp(80, 92, climb)
end

function Shots.Ascent(self, time: number)
	local length = timeline.Revelation - timeline.Ascent
	local climb = ease(time / length, "Sine", "InOut")
	local eye = spot(self, lerp(60, 26, climb), lerp(16, 158, climb), lerp(266, 236, climb))
	return CFrame.lookAt(eye, spot(self, lerp(-4, 0, climb), lerp(84, 192, climb), 372)) * roll(lerp(-7, 3, climb)), lerp(80, 72, climb)
end

function Shots.Revelation(self, time: number)
	local length = timeline.Descent - timeline.Revelation
	local sweep = ease(time / length, "Sine", "InOut")
	local eye = spot(self, lerp(-150, 26, sweep), lerp(92, 50, sweep), lerp(-34, -104, sweep))
	return CFrame.lookAt(eye, spot(self, lerp(24, 0, sweep), lerp(84, 98, sweep), 250)) * roll(lerp(5, 0, sweep)), lerp(76, 69, sweep)
end

function Shots.Silhouette(self, time: number)
	local length = timeline.Eclipse - timeline.Descent
	local push = ease(time / length, "Sine", "Out")
	local eye = spot(self, lerp(-26, 2, push), lerp(112, 124, push), lerp(20, 66, push))
	return CFrame.lookAlong(eye, gaze(self, lerp(3.5, -0.4, push), lerp(15, 19, push))) * roll(lerp(-3, 0, push)), lerp(56, 47, push)
end

function Shots.Eclipse(self, time: number)
	local length = timeline.Command - timeline.Eclipse
	local whip = ease(time / 0.62, "Quint", "InOut")
	local drift = ease(time / length, "Sine", "InOut")
	local eye = spot(self, lerp(4.5, -2.5, drift), lerp(2.4, 1, drift), lerp(-10.5, -19, drift))
	return CFrame.lookAlong(eye, gaze(self, lerp(-10, 1, whip), lerp(12, 27, whip) + 4 * drift)) * roll(lerp(-10, 3, whip)),
		lerp(lerp(58, 94, whip), 100, drift), spot(self, 0, 5, 0)
end

function Shots.Judgement(self, time: number)
	local strike = timeline.Detonation - timeline.Command
	local push = ease(time / strike, "Sine", "InOut")
	local drop = ease((time - strike + 0.2) / 0.2, "Quad", "In")
	local eye = spot(self, lerp(7, 4.6, push), lerp(4.8, 3.4, push), lerp(9.6, 8, push))
	return CFrame.lookAt(eye, spot(self, 0, lerp(lerp(7.6, 9.4, push), 5.6, drop), 0)) * roll(lerp(8, -4, push)), lerp(50, 62, push), spot(self, 0, 5, 0)
end

function Shots.Detonation(self, time: number)
	local length = timeline.Apocalypse - timeline.Detonation
	local thrown = ease(time / length, "Quint", "Out")
	local eye = around(self, lerp(17, 92, thrown), lerp(9, 46, thrown), lerp(-50, -262, thrown))
	return CFrame.lookAt(eye, around(self, 0, lerp(24, 88, thrown), 0)) * roll(lerp(-11, 2, thrown)), lerp(110, 76, ease(time / 1, "Quad", "Out"))
end

function Shots.Apocalypse(self, time: number)
	local length = timeline.Aftermath - timeline.Apocalypse
	local fly = ease(time / length, "Sine", "InOut")
	local eye = around(self, lerp(-206, -118, fly), lerp(92, 168, fly), lerp(-150, -262, fly))
	return CFrame.lookAt(eye, around(self, lerp(10, 26, fly), lerp(62, 74, fly), 110)) * roll(lerp(-8, 2, fly)), lerp(84, 72, fly)
end

function Shots.Aftermath(self, time: number)
	local length = timeline.Return - timeline.Aftermath
	local rise = ease(time / (length + 0.4), "Sine", "InOut")
	local eye = spot(self, lerp(2.4, 0.6, rise), lerp(1.3, 4.6, rise), lerp(-12.5, -24, rise))
	return CFrame.lookAlong(eye, gaze(self, 0, lerp(21, 17, rise))), lerp(54, 60, rise), spot(self, 0, 3, 0)
end

-- How long each shot takes to blend in from wherever the camera was. 0 is a cut.
local BLEND = { LunarReveal = 0.7, Awakening = 0.4 }

local SCHEDULE = {
	{ timeline.Omen, "LunarReveal" }, { timeline.Awakening, "Awakening" }, { timeline.Kingdom, "FirstTower" },
	{ timeline.Ascent, "Ascent" }, { timeline.Revelation, "Revelation" }, { timeline.Descent, "Silhouette" },
	{ timeline.Eclipse, "Eclipse" }, { timeline.Command, "Judgement" }, { timeline.Detonation, "Detonation" },
	{ timeline.Apocalypse, "Apocalypse" }, { timeline.Aftermath, "Aftermath" },
}
local MOTION_BLUR = { Eclipse = 3, Detonation = 7, Ascent = 2 }

--------------------------------------------------------------------------------
-- Letterbox
--------------------------------------------------------------------------------

local function createLetterbox(): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = "BloodMoonLetterbox"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 50
	for _, edge in { "Top", "Bottom" } do
		local bar = Instance.new("Frame")
		bar.Name = edge
		bar.BackgroundColor3 = Color3.new(0, 0, 0)
		bar.BorderSizePixel = 0
		bar.Size = UDim2.fromScale(1, 0)
		bar.AnchorPoint = Vector2.new(0, if edge == "Top" then 0 else 1)
		bar.Position = UDim2.fromScale(0, if edge == "Top" then 0 else 1)
		bar.Parent = gui
	end
	return gui
end

function CameraController:_setLetterbox(size: number, duration: number)
	if not self._letterbox then
		return
	end
	for _, bar in self._letterbox:GetChildren() do
		TweenService:Create(bar, TweenInfo.new(duration, Enum.EasingStyle.Sine), { Size = UDim2.fromScale(1, size) }):Play()
	end
end

--------------------------------------------------------------------------------
-- Life cycle
--------------------------------------------------------------------------------

--[[
	ground       CFrame on the ground under the caster, looking along the cast
	base         CFrame of the caster's root when the cast began
	environment  EnvironmentController: flashes, blur and focus belong to the picture
	clock        TimelineController; the shots are cues on it
	ignore       instances the camera may pass through (characters, effects)
]]
-- A player in first person has a hidden character, and Roblox stops updating that
-- while the camera is scripted. The film needs its lead, so it is shown until Restore.
function CameraController:_showCharacter()
	self._hidden = {}
	local character = Players.LocalPlayer.Character
	if not character then
		return
	end
	for _, item in character:GetDescendants() do
		if (item:IsA("BasePart") or item:IsA("Decal")) and item.LocalTransparencyModifier > 0 then
			self._hidden[item] = item.LocalTransparencyModifier
			item.LocalTransparencyModifier = 0
		end
	end
end

function CameraController.Begin(ground: CFrame, base: CFrame, environment, clock, ignore: { Instance })
	CameraController.ForceRestore()

	local camera = workspace.CurrentCamera
	local self = setmetatable({}, CameraController)
	self.Ground = ground
	self.Focus = ground * Vector3.new(0, 0, -Config.Strike.DefaultDistance)
	self._base = base
	self._environment = environment
	self._camera = camera
	self._saved = {
		CameraType = camera.CameraType,
		CameraSubject = camera.CameraSubject,
		FieldOfView = camera.FieldOfView,
		Offset = base:ToObjectSpace(camera.CFrame),
	}
	self._clean, self._fov = camera.CFrame, camera.FieldOfView -- without shake
	self._blendFrom, self._blendFov = self._clean, self._fov
	self._shotStart = 0
	self._age = 0
	self._trauma, self._quake, self._quakeRate = 0, 0, 1
	self._kick, self._kickSpeed = Vector3.zero, Vector3.zero
	self._seed = math.random() * 100
	self._reduced = GuiService.ReducedMotionEnabled
	self._rayParams = RaycastParams.new()
	self._rayParams.FilterType = Enum.RaycastFilterType.Exclude
	self._rayParams.FilterDescendantsInstances = ignore
	-- Longer than any cast can last, even with every gate held to the end
	self._limit = (timeline.Finish / Config.TimelineSpeed) + timeline.ConfirmTimeout + timeline.MarkerGrace + 3

	camera.CameraType = Enum.CameraType.Scriptable
	self:_showCharacter()
	if Config.Camera.Letterbox then
		self._letterbox = createLetterbox()
		self._letterbox.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
		self:_setLetterbox(0.09, 0.8)
	end
	for _, entry in SCHEDULE do
		clock:At(entry[1], function()
			self:SetShot(entry[2], entry[1])
		end)
	end
	clock:At(timeline.Return, function()
		self:Return((timeline.Finish - timeline.Return) / Config.TimelineSpeed)
	end)
	self._clock = clock
	active = self
	return self
end

function CameraController.IsActive(): boolean
	return active ~= nil
end

-- `start` is the time on the timeline when the shot begins.
function CameraController:SetShot(name: string, start: number)
	if self._returning or self._restored or self._shot == name then
		return
	end
	self._shot = name
	self._shotStart = start
	self._blendFrom, self._blendFov = self._clean, self._fov
	self._environment:SetMotionBlur(MOTION_BLUR[name] or 0)
	-- The kingdom melts away behind the caster when they are the subject
	self._environment:SetFocus(if name == "Judgement" then 10 else nil)
end

-- Shake that decays quickly: 0..1, adds up.
function CameraController:Shake(amount: number)
	self._trauma = math.min(1, self._trauma + amount)
end

-- Shake of something that happens at `position`: weaker the further away it is.
function CameraController:ShakeFrom(position: Vector3, strength: number)
	local distance = (position - self._clean.Position).Magnitude
	self:Shake(strength * math.clamp(1.15 - distance / 420, 0.12, 1))
	if not self._reduced and distance > 1 then
		-- Pushed away from it as well
		self._kickSpeed += (self._clean.Position - position).Unit * strength * math.clamp(1 - distance / 500, 0, 1) * 26
	end
end

-- A long, heavy tremble that fades over `duration` seconds.
function CameraController:Quake(duration: number, strength: number?)
	self._quake = math.max(self._quake, strength or 1)
	self._quakeRate = self._quake / duration
end

function CameraController:Flash(strength: number)
	self._environment:Flash(if self._reduced then strength * 0.3 else strength)
end

function CameraController:ImpactFrame(duration: number, invert: boolean?)
	if Config.Camera.ImpactFrame and not self._reduced then
		self._environment:ImpactFrame(duration, invert)
	end
end

-- Blends back to the player's camera within `duration` real seconds, then restores it.
function CameraController:Return(duration: number)
	if self._returning or self._restored then
		return
	end
	self._returning = duration
	self._returnTime = 0
	self._blendFrom, self._blendFov = self._clean, self._fov
	self._environment:SetMotionBlur(0)
	self._environment:SetFocus(nil)
	self:_setLetterbox(0, duration)
end

-- Pulls the camera in when something solid is between it and what it looks at.
function CameraController:_avoidWalls(focus: Vector3, cframe: CFrame): CFrame
	local offset = cframe.Position - focus
	if offset.Magnitude < 1 then
		return cframe
	end
	local result = workspace:Spherecast(focus, 0.6, offset, self._rayParams)
	if result then
		return cframe.Rotation + focus + offset.Unit * math.max(result.Distance - 0.2, 0.5)
	end
	return cframe
end

function CameraController:_goal(dt: number): (CFrame, number)
	if self._returning then
		self._returnTime += dt
		local alpha = ease(self._returnTime / self._returning, "Quart", "InOut")
		return self._blendFrom:Lerp(self._base * self._saved.Offset, alpha), lerp(self._blendFov, self._saved.FieldOfView, alpha)
	elseif not self._shot then
		return self._clean, self._fov
	end
	local time = self._clock.Time - self._shotStart
	local wanted, fov, visible = Shots[self._shot](self, time)
	if self._reduced then
		fov = math.min(fov, 84)
	end
	if visible then
		wanted = self:_avoidWalls(visible, wanted)
	end
	local blend = BLEND[self._shot]
	if blend and time < blend then
		local alpha = ease(time / blend, "Sine", "InOut")
		wanted, fov = self._blendFrom:Lerp(wanted, alpha), lerp(self._blendFov, fov, alpha)
	end
	return wanted, fov
end

-- `dt` is in real seconds.
function CameraController:Step(dt: number)
	if self._restored then
		return
	end
	self._age += dt
	if self._age > self._limit or self._camera ~= workspace.CurrentCamera then
		self:Restore()
		return
	end
	local goal, fov = self:_goal(dt)
	if self._returning and self._returnTime >= self._returning then
		self:Restore()
		return
	end
	self._clean, self._fov = goal, fov

	-- Three layers: fast noise for hits, slow heavy noise for the quake, a spring for the push
	self._trauma = math.max(0, self._trauma - dt * 1.7)
	self._quake = math.max(0, self._quake - dt * self._quakeRate)
	local scale = Config.Camera.ShakeScale * (if self._reduced then 0.2 else 1)
	local fast, slow = self._trauma ^ 2 * scale, self._quake ^ 1.5 * scale
	local seed, age = self._seed, self._age
	if fast + slow > 0.0005 then
		local a, b = age * 18, age * 6.5
		local function wave(channel: number): number
			return math.noise(seed + channel, a) * fast + math.noise(seed + channel + 50, b) * slow * 1.3
		end
		goal *= CFrame.new(wave(0) * 1.5, wave(9) * 1.5, 0) * CFrame.Angles(wave(21) * 0.08, wave(33) * 0.08, wave(47) * 0.11)
	end
	self._kickSpeed += (self._kick * -90 - self._kickSpeed * 11) * dt
	self._kick += self._kickSpeed * dt
	goal += self._kick * scale

	self._camera.CameraType = Enum.CameraType.Scriptable
	self._camera.CFrame = goal
	self._camera.FieldOfView = math.clamp(fov, 20, 118)
end

-- Gives the camera back immediately. Safe to call more than once.
function CameraController:Restore()
	if self._restored then
		return
	end
	self._restored = true
	if active == self then
		active = nil
	end
	local saved = self._saved
	local camera = workspace.CurrentCamera
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	for item, modifier in self._hidden do
		item.LocalTransparencyModifier = modifier
	end
	table.clear(self._hidden)
	camera.CFrame = self._base * saved.Offset
	camera.FieldOfView = saved.FieldOfView
	-- After a respawn the saved subject is gone: follow the current character instead.
	if saved.CameraSubject and saved.CameraSubject:IsDescendantOf(workspace) then
		camera.CameraSubject = saved.CameraSubject
	elseif humanoid then
		camera.CameraSubject = humanoid
	end
	-- Begin restores a running cinematic first, so this is never our own Scriptable mode.
	camera.CameraType = saved.CameraType
	if self._letterbox then
		self._letterbox:Destroy()
	end
end

function CameraController.ForceRestore()
	if active then
		active:Restore()
	end
end

return CameraController
