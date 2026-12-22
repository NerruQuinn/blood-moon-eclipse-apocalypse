--[[
	EnvironmentController
	Turns the world into the night of the blood moon and gives it back afterwards.

	One value, Level, drives everything: 0 is the game's own lighting, 0.5 is darkness (the day has
	gone, the moon is not lit yet), 1 is full moonlight. Restoring is always "Level back to 0", and
	an emergency restore writes the snapshot.

	The directional light of the engine is aimed so that it really falls from the moon. Buildings
	become silhouettes with crimson edges, and their shadows run towards the camera.

	Around that: a painted sky dome, curtains of light, stars, light shafts, banks of mist between
	the buildings, and the colour grade with flashes and impact frames.
]]

local Lighting = game:GetService("Lighting")

local Config = require(script.Parent.Config)
local Toolkit = require(script.Parent.VFXController.Toolkit)

local Palette = Config.Palette
local timeline = Config.Timeline
local Range, Ease, Lerp = Toolkit.Range, Toolkit.Ease, Toolkit.Lerp

local EnvironmentController = {}
EnvironmentController.__index = EnvironmentController

local active: any = nil

local MOONLIGHT = {
	Brightness = 2,
	Ambient = Color3.fromRGB(70, 24, 33),
	OutdoorAmbient = Color3.fromRGB(82, 27, 38),
	ColorShift_Top = Color3.fromRGB(255, 44, 62),
	ColorShift_Bottom = Color3.new(),
	ExposureCompensation = 0,
	EnvironmentDiffuseScale = 0,
	EnvironmentSpecularScale = 0,
	ShadowSoftness = 0.12,
}
local ATMOSPHERE = {
	Density = 0,
	Offset = 0,
	Color = Color3.fromRGB(120, 10, 30),
	Decay = Color3.fromRGB(50, 0, 12),
	Glare = 0,
	Haze = 0,
}

--------------------------------------------------------------------------------
-- Sky dome: twelve panels, because a single part cannot be larger than 2048 studs
--------------------------------------------------------------------------------

local DOME_RADIUS = 2400
local LOW, HIGH = math.rad(-16), math.rad(34) -- the lower row; four panels close the top

local function skyColor(direction: Vector3): Color3
	-- In the space of the dome, -Z points to the moon
	local up = direction.Y
	local toMoon = math.max(0, direction:Dot(Vector3.new(0, 0.5, -0.866)))
	local warp = math.noise(direction.X * 1.6, up * 2.6, direction.Z * 1.6) * 0.9
	local cloud = math.noise(direction.X * 2.6 + warp, up * 6.5, direction.Z * 2.6) + 0.55 * math.noise(direction.X * 6, up * 15 + warp * 2, direction.Z * 6)
	local color = Color3.fromRGB(9, 1, 4):Lerp(Color3.fromRGB(54, 2, 14), math.clamp(1 - up * 1.35, 0, 1) ^ 1.4)
	color = color:Lerp(Color3.fromRGB(142, 8, 28), math.exp(-math.max(up, 0) * 7) * (0.45 + 0.55 * toMoon))
	color = color:Lerp(Color3.fromRGB(168, 10, 34), toMoon ^ 5 * 0.42)
	local shade = math.clamp(0.86 + cloud * 0.95, 0.25, 1.5)
	if up < 0 then
		shade *= math.max(0.25, 1 + up * 4)
	end
	return Color3.new(math.min(color.R * shade, 1), math.min(color.G * shade, 1), math.min(color.B * shade, 1))
end

local OVERLAP = 0.0008 -- radians; without it the day shines through the seams

local function domePanel(from: number, to: number, low: number, high: number, columns: number, rows: number)
	from, to, low = from - OVERLAP, to + OVERLAP, low - OVERLAP
	return function()
		local grid = {}
		for row = 0, rows do
			local pitch = Lerp(low, high, row / rows)
			local cells = {}
			for column = 0, columns do
				local yaw = Lerp(from, to, column / columns)
				local direction = Vector3.new(math.sin(yaw) * math.cos(pitch), math.sin(pitch), -math.cos(yaw) * math.cos(pitch))
				table.insert(cells, { direction, skyColor(direction), 1 })
			end
			table.insert(grid, cells)
		end
		local shape = Toolkit.NewShape()
		Toolkit.AddGrid(shape, grid)
		return shape
	end
end

local PANELS = {}
for index = 0, 7 do
	local name = `Dome{index + 1}`
	Toolkit.Register(name, domePanel(index / 8 * math.pi * 2, (index + 1) / 8 * math.pi * 2, LOW, HIGH, 16, 18), { Solid = true, Precise = true })
	table.insert(PANELS, name)
end
for index = 0, 3 do
	local name = `Dome{index + 9}`
	Toolkit.Register(name, domePanel(index / 4 * math.pi * 2, (index + 1) / 4 * math.pi * 2, HIGH, math.pi / 2, 24, 14), { Solid = true, Precise = true })
	table.insert(PANELS, name)
end

-- Stand-in for the dome where meshes are unavailable: flat tiles around the eye. It has the
-- methods of a Toolkit.Piece that the sky uses.
local BLACK = Color3.new()
local VAULT_RADIUS = 1900
local VAULT_STEP, VAULT_COUNT = 15, 16 -- degrees between the rows, tiles in a row
local VAULT_SIZE = Vector3.new(900, 640, 4)
local VAULT_ROLL = math.rad(2) -- the seams look less like a grid

local VaultTile = {}
VaultTile.__index = VaultTile

function VaultTile:Place(cframe: CFrame, radius: number)
	self.Part.CFrame = cframe * self.Turn * CFrame.new(0, 0, -math.min(radius, VAULT_RADIUS))
end

function VaultTile:SetOpacity(opacity: number)
	self.Part.Transparency = 1 - opacity
end

function VaultTile:SetColor(color: Color3)
	self.Part.Color = Color3.new(color.R * self.Tint.R, color.G * self.Tint.G, color.B * self.Tint.B)
end

function VaultTile:Release()
	self.Part:Destroy()
end

local function createVault(folder: Instance)
	local tiles = {}
	for pitch = 0, 90, VAULT_STEP do
		for index = 0, (if pitch == 90 then 1 else VAULT_COUNT) - 1 do
			local turn = CFrame.Angles(0, -index / VAULT_COUNT * math.pi * 2, 0) * CFrame.Angles(math.rad(pitch), 0, VAULT_ROLL)
			local part = Instance.new("Part")
			part.Name = "Vault"
			part.Anchored = true
			part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = false, false, false, false
			part.Material = Enum.Material.Neon
			part.Size = VAULT_SIZE
			part.Parent = folder
			table.insert(tiles, setmetatable({ Part = part, Turn = turn, Tint = BLACK:Lerp(skyColor(turn.LookVector), 0.6) }, VaultTile))
		end
	end
	return tiles
end

--------------------------------------------------------------------------------
-- Light from the moon
--------------------------------------------------------------------------------

-- ClockTime and GeographicLatitude that put the engine's sun into `direction`. The path of the
-- sun is a circle with the radius 0.917 that is tilted by the latitude.
local AXIS_X, AXIS_Z = 0.91706, 0.39874
local function aimSun(direction: Vector3): (number, number)
	local x = math.clamp(direction.X, -AXIS_X, AXIS_X)
	local height = math.sqrt(AXIS_X * AXIS_X - x * x)
	local latitude = math.deg(math.atan2(direction.Z, direction.Y) - math.atan2(-AXIS_Z, height))
	if latitude > 180 then
		latitude -= 360
	elseif latitude < -180 then
		latitude += 360
	end
	return 6 + math.deg(math.acos(x / AXIS_X)) / 15, latitude
end

local function mix(from: any, to: any, alpha: number): any
	return if typeof(from) == "Color3" then from:Lerp(to, alpha) else from + (to - from) * alpha
end

local function snapshot(instance: Instance, properties: { [string]: any })
	local saved = {}
	for property in properties do
		saved[property] = (instance :: any)[property]
	end
	return saved
end

--------------------------------------------------------------------------------
-- Life cycle
--------------------------------------------------------------------------------

function EnvironmentController.IsActive(): boolean
	return active ~= nil
end

-- Only one environment can exist. Returns nil while another cast owns the sky.
function EnvironmentController.Begin(ground: CFrame, folder: Instance)
	if active then
		return nil
	end
	local self = setmetatable({}, EnvironmentController)
	active = self
	self._ground = ground
	self._folder = folder
	self.Level = 0
	self._goal, self._rate = nil, 1
	self._flash, self._freeze, self._invertUntil = 0, 0, math.huge
	self._dim, self._dimGoal, self._dimRate = 0, 0, 1
	self._spark = 0

	self._saved = snapshot(Lighting, MOONLIGHT)
	self._savedClock, self._savedLatitude = Lighting.ClockTime, Lighting.GeographicLatitude
	local elevation = math.rad(Config.Moon.Light)
	local azimuth = math.rad(Config.Moon.Azimuth)
	self._clock, self._latitude = aimSun(ground:VectorToWorldSpace(
		Vector3.new(math.sin(azimuth) * math.cos(elevation), math.sin(elevation), -math.cos(azimuth) * math.cos(elevation))
	))

	self._atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if self._atmosphere then
		self._savedAtmosphere = snapshot(self._atmosphere, ATMOSPHERE)
	end
	self._sky = Lighting:FindFirstChildOfClass("Sky")
	if self._sky then
		self._savedCelestial = self._sky.CelestialBodiesShown
	end
	-- The game's own bloom, blur and rays pause while the cinematic ones run
	self._paused = {}
	for _, effect in Lighting:GetChildren() do
		if (effect:IsA("BloomEffect") or effect:IsA("DepthOfFieldEffect") or effect:IsA("SunRaysEffect")) and effect.Enabled then
			effect.Enabled = false
			table.insert(self._paused, effect)
		end
	end

	local function effect(class: string, name: string, properties: { [string]: any })
		local instance = Instance.new(class :: any)
		instance.Name = name
		for property, value in properties do
			instance[property] = value
		end
		instance.Parent = Lighting
		return instance
	end
	self._grade = effect("ColorCorrectionEffect", "BloodMoonGrade", {})
	self._bloom = effect("BloomEffect", "BloodMoonBloom", { Intensity = 0, Size = 30, Threshold = 1.4 })
	self._blur = effect("BlurEffect", "BloodMoonBlur", { Size = 0 })
	self._focus = effect("DepthOfFieldEffect", "BloodMoonFocus", { Enabled = false, FarIntensity = 0.2, NearIntensity = 0, InFocusRadius = 40 })

	self:_buildSky()
	self:_buildMist()
	self:_apply()
	return self
end

function EnvironmentController:_buildSky()
	local folder = self._folder
	self._panels = {}
	if Toolkit.HasMesh(PANELS[#PANELS]) then
		for _, name in PANELS do
			table.insert(self._panels, Toolkit.Piece(name, folder))
		end
	else
		self._panels = createVault(folder)
	end
	for _, panel in self._panels do
		panel:SetOpacity(0)
	end

	-- Curtains of light, hung around the horizon at different depths and heights
	self._veils = {}
	local count = Toolkit.Quality.Veils
	for index = 1, count do
		local side = if index % 2 == 0 then 1 else -1
		local yaw = side * (0.2 + 0.24 * math.floor((index + 1) / 2)) + 0.1 * math.noise(index * 3.1, 0.5)
		local distance = 1500 + 90 * index
		local height = 520 + 240 * ((index * 0.618) % 1)
		local length = 1500 + 500 * ((index * 0.37) % 1)
		local anchor = Toolkit.Anchor(folder, CFrame.identity, "Veil")
		local beam = Instance.new("Beam")
		beam.FaceCamera = false
		beam.LightEmission, beam.LightInfluence = 1, 0
		beam.Brightness = 2.1 * Config.Glow
		beam.Color = Toolkit.Gradient(Palette.Blood, Palette.Scarlet, Palette.Blood)
		beam.Segments = 24
		beam.TextureMode = Enum.TextureMode.Stretch
		beam.TextureLength = 1
		beam.TextureSpeed = side * (0.008 + 0.006 * (index % 3))
		beam.Width0, beam.Width1 = height, height * 0.8
		local bend = math.rad(34 + 10 * (index % 3))
		local function edge(x: number, turn: number): CFrame
			local along = Vector3.new(math.cos(turn), 0, math.sin(turn))
			return CFrame.fromMatrix(Vector3.new(x, 0, 0), along, Vector3.yAxis)
		end
		beam.Attachment0 = Toolkit.Attachment(anchor, edge(-length / 2, bend))
		beam.Attachment1 = Toolkit.Attachment(anchor, edge(length / 2, -bend * 0.7))
		beam.CurveSize0, beam.CurveSize1 = length * 0.4, length * 0.4
		Toolkit.SetTexture(beam, "Veil")
		beam.Parent = anchor
		table.insert(self._veils, {
			Anchor = anchor, Beam = beam, Yaw = yaw, Distance = distance, Seed = index * 1.9,
			Lift = height * 0.5 + 90 + 170 * ((index * 0.73) % 1),
		})
	end

	self._stars = {}
	for index, spot in { { -52, 52 }, { 50, 58 }, { 4, 80 }, { -96, 40 }, { 98, 44 } } do
		local quad = Toolkit.Quad(folder, "Stars", Toolkit.Gradient(Color3.fromRGB(255, 190, 190)), 5)
		quad:SetOpacity(0)
		local yaw, pitch = math.rad(spot[1]), math.rad(spot[2])
		self._stars[index] = {
			Quad = quad,
			Direction = self._ground:VectorToWorldSpace(Vector3.new(math.sin(yaw) * math.cos(pitch), math.sin(pitch), -math.cos(yaw) * math.cos(pitch))),
		}
	end

	-- Shafts that fall from the moon, slightly tilted, as in an old painting
	self._shafts = {}
	for index = 1, Toolkit.Quality.Shafts do
		local side = if index % 2 == 0 then 1 else -1
		local line = Toolkit.Line(folder, "Ray", Toolkit.Gradient(Palette.Scarlet, Palette.Blood), { Brightness = 1.5, Fade = { 0.2, 1, 0 } })
		line:SetOpacity(0)
		table.insert(self._shafts, { Line = line, X = side * (0.3 + 0.32 * index), Width = 0.35 + 0.3 * ((index * 0.618) % 1), Seed = index * 2.7 })
	end
end

function EnvironmentController:_buildMist()
	-- Glowing banks between the rows of buildings: they separate the silhouettes in depth
	self._banks = {}
	for index, bank in { { 262, 900, 120, 0.55 }, { 540, 1700, 230, 0.8 }, { 690, 2100, 330, 0.9 }, { 130, 520, 46, 0.3 } } do
		local line = Toolkit.Line(self._folder, "Glow", Toolkit.Gradient(Palette.Blood, Palette.Scarlet, Palette.Blood), { Brightness = 1.25, Fade = { 1, 1, 1 } })
		line:SetOpacity(0)
		self._banks[index] = { Line = line, Ahead = bank[1], Width = bank[2], Height = bank[3], Strength = bank[4] }
	end
	-- Starts well ahead of the caster: a cloud that the retreating camera leaves behind would
	-- pop up in front of the lens and cover the whole picture
	local floor = Toolkit.Anchor(self._folder, self._ground * CFrame.new(0, 5, -275), "Mist")
	floor.Size = Vector3.new(620, 2, 310)
	self._mist = Toolkit.Emitter(floor, {
		Texture = "Smoke",
		Color = Toolkit.Gradient(Palette.Blood:Lerp(Palette.Scarlet, 0.2), Palette.Deep),
		LightEmission = 0.5,
		Brightness = 1.3,
		Size = Toolkit.Fade(0, 40, 1, 86),
		Transparency = Toolkit.Fade(0, 1, 0.25, 0.74, 0.7, 0.8, 1, 1),
		Lifetime = NumberRange.new(3, 5),
		Speed = NumberRange.new(2, 7),
		SpreadAngle = Vector2.new(80, 80),
		RotSpeed = NumberRange.new(-10, 10),
		Rate = 0,
	})
end

--------------------------------------------------------------------------------
-- Controls
--------------------------------------------------------------------------------

-- Moves Level to `level` within `duration` seconds.
function EnvironmentController:SetLevel(level: number, duration: number)
	self._goal = level
	self._rate = math.abs(level - self.Level) / math.max(duration, 0.01)
end

-- 0..1: how visible the sky, the moon and everything on it is.
function EnvironmentController:GetNight(): number
	return Ease(Range(self.Level, 0.16, 0.5), "Sine", "InOut")
end

function EnvironmentController:SetFocus(distance: number?)
	self._focus.Enabled = distance ~= nil and Toolkit.Quality.DepthOfField
	if distance then
		self._focus.FocusDistance = distance
	end
end

function EnvironmentController:SetMotionBlur(size: number)
	self._blur.Size = if Toolkit.Quality.MotionBlur then size else 0
end

-- White-red exposure pop that decays on its own.
function EnvironmentController:Flash(strength: number)
	self._flash = math.max(self._flash, strength)
end

-- Short flicker of the whole sky, for lightning.
function EnvironmentController:Spark(strength: number)
	self._spark = math.max(self._spark, strength)
end

-- Drains the light out of the picture, 0..1, over `duration` seconds.
function EnvironmentController:SetDim(amount: number, duration: number)
	self._dimGoal = amount
	self._dimRate = if duration > 0 then 1 / duration else math.huge
end

-- A few frames of hard contrast. With `invert` the first half is a negative.
function EnvironmentController:ImpactFrame(duration: number, invert: boolean?)
	self._freeze = duration
	self._invertUntil = if invert then duration * 0.5 else math.huge
end

--------------------------------------------------------------------------------
-- Frame
--------------------------------------------------------------------------------

function EnvironmentController:_apply()
	local level = self.Level
	local day, moon = Range(level, 0.5, 0), Range(level, 0.5, 1)
	local saved = self._saved
	for property, target in MOONLIGHT do
		local value
		if property == "Brightness" then
			value = saved.Brightness * day + target * moon * (1 + self._spark * 0.8)
		elseif property == "Ambient" or property == "OutdoorAmbient" then
			local dark = Color3.new():Lerp(target, 0.22 + 0.78 * moon)
			value = dark:Lerp(saved[property], day)
		else
			value = mix(target, saved[property], day)
		end
		(Lighting :: any)[property] = value
	end
	-- A flash opens the aperture: lights burn out and shadows stay black
	Lighting.ExposureCompensation += self._flash * 1.7
	-- The light changes its direction in the moment when there is none
	local lunar = level >= 0.5
	Lighting.ClockTime = if lunar then self._clock else self._savedClock
	Lighting.GeographicLatitude = if lunar then self._latitude else self._savedLatitude
	if self._atmosphere and self._atmosphere.Parent then
		for property, target in ATMOSPHERE do
			self._atmosphere[property] = mix(self._savedAtmosphere[property], target, 1 - day)
		end
	end
	if self._sky then
		self._sky.CelestialBodiesShown = self._savedCelestial and level < 0.08
	end
	self._bloom.Intensity = 0.55 * math.min(level * 2, 1)
end

-- `eye` is the position of the camera, `moon` the BloodMoonController.
function EnvironmentController:Step(dt: number, time: number, eye: Vector3, moon)
	if self._destroyed then
		return
	end
	if self._goal then
		local change = self._goal - self.Level
		self.Level += math.sign(change) * math.min(math.abs(change), dt * self._rate)
		if self.Level == self._goal then
			self._goal = nil
		end
	end
	self._flash = math.max(0, self._flash - dt * (1.5 + self._flash * 3))
	self._spark = math.max(0, self._spark - dt * 6)
	self._freeze = math.max(0, self._freeze - dt)
	local change = self._dimGoal - self._dim
	self._dim += math.sign(change) * math.min(math.abs(change), dt * self._dimRate)
	self:_apply()
	self:_stepGrade()
	self:_stepSky(time, eye, moon)
end

function EnvironmentController:_stepGrade()
	local grade, level, dim = self._grade, math.min(self.Level * 2, 1), self._dim
	if self._freeze > self._invertUntil then
		grade.Saturation, grade.Contrast, grade.Brightness = -0.7, -3, 0
		grade.TintColor = Color3.fromRGB(255, 214, 214)
	elseif self._freeze > 0 then
		grade.Saturation, grade.Contrast, grade.Brightness = -0.35, 1, -0.1
		grade.TintColor = Color3.fromRGB(255, 150, 158)
	else
		grade.Saturation = -0.04 * level - 0.3 * dim
		grade.Contrast = 0.06 * level + 0.3 * dim
		grade.Brightness = self._flash * 0.08 + self._spark * 0.04 - 0.17 * dim
		grade.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(255, 226, 224), level)
	end
end

function EnvironmentController:_stepSky(time: number, eye: Vector3, moon)
	local night = self:GetNight()
	local lit = Range(self.Level, 0.5, 1)
	local shine = math.clamp((0.3 + 0.62 * lit) * (1 - self._dim * 0.6) + self._spark * 0.3 + moon.Flare * 0.22, 0, 1)
	local rotation = self._ground.Rotation
	for _, panel in self._panels do
		panel:Place(rotation + eye, DOME_RADIUS)
		panel:SetColor(Color3.new(shine, shine * 0.94, shine * 0.94))
		-- Fully opaque as soon as possible: everything transparent sorts correctly then
		panel.Part.Transparency = if night >= 0.99 then 0 else 1 - night
	end

	for _, veil in self._veils do
		local yaw = veil.Yaw + 0.03 * math.sin(time * 0.17 + veil.Seed)
		local frame = rotation * CFrame.Angles(0, -yaw, 0)
		veil.Anchor.CFrame = frame + eye + frame.LookVector * veil.Distance + Vector3.yAxis * veil.Lift
		local breath = 0.55 + 0.3 * math.sin(time * 0.9 + veil.Seed) + 0.3 * moon.Flare
		local opacity = night * lit * math.clamp(breath, 0, 1)
		veil.Beam.Transparency = Toolkit.Fade(0, 1, 0.2, 1 - opacity, 0.8, 1 - opacity, 1, 1)
	end
	for index, star in self._stars do
		star.Quad:Face(eye + star.Direction * 2150, eye, 640, index)
		star.Quad:SetOpacity(night * (0.75 + 0.2 * math.sin(time * 2 + index * 2)))
	end
	for _, shaft in self._shafts do
		local opacity = night * lit * (0.2 + 0.1 * math.sin(time * 0.8 + shaft.Seed))
		shaft.Line:Place(moon:PointAt(shaft.X * 0.45, 0.6, 30), moon:PointAt(shaft.X * 1.5, -2.6, 30), moon.Radius * shaft.Width, moon.Radius * shaft.Width * 2.2)
		shaft.Line:SetOpacity(opacity)
	end

	-- The mist wakes together with the kingdom
	local wake = night * Range(time, timeline.Slam, timeline.Kingdom + 1.4)
	for _, bank in self._banks do
		local centre = self._ground * CFrame.new(0, bank.Height * 0.12, -bank.Ahead)
		local half = centre.RightVector * bank.Width / 2
		bank.Line:Place(centre.Position - half, centre.Position + half, bank.Height * 2)
		bank.Line:SetOpacity(wake * bank.Strength * (0.6 + 0.1 * math.sin(time + bank.Ahead) + moon.Flare * 0.4))
	end
	self._mist.Rate = if wake > 0.1 and not self._goal then 17 * Toolkit.Quality.Particles else 0
end

--------------------------------------------------------------------------------
-- Restore
--------------------------------------------------------------------------------

-- Gives the lighting back immediately. Safe to call more than once.
function EnvironmentController:Destroy()
	if self._destroyed then
		return
	end
	self.Level = 0
	self._spark = 0
	self:_apply()
	self._destroyed = true
	if active == self then
		active = nil
	end
	for _, item in { self._grade, self._bloom, self._blur, self._focus } do
		item:Destroy()
	end
	for _, effect in self._paused do
		effect.Enabled = true
	end
	for _, panel in self._panels do
		panel:Release()
	end
	for _, veil in self._veils do
		veil.Anchor:Destroy()
	end
	for _, star in self._stars do
		star.Quad:Release()
	end
	for _, group in { self._shafts, self._banks } do
		for _, item in group do
			item.Line:Release()
		end
	end
	self._mist.Parent:Destroy()
end

function EnvironmentController.ForceRestore()
	if active then
		active:Destroy()
	end
end

return EnvironmentController
