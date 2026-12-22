--[[
	BloodMoonController
	The gigantic moon: a cratered burning surface, molten veins that turn above it, a rim of fire,
	a wide halo, liquid light that pours from the sky onto its crown, and one drop that falls to
	the caster.

	The moon is drawn at a fixed direction and angular size as seen from the camera, like a real
	celestial body. It therefore never shrinks when the camera flies away, and towers that pass in
	front of it become silhouettes.
]]

local Config = require(script.Parent.Config)
local Toolkit = require(script.Parent.VFXController.Toolkit)

local Palette = Config.Palette
local Settings = Config.Moon
local timeline = Config.Timeline
local Range, Ease, Lerp = Toolkit.Range, Toolkit.Ease, Toolkit.Lerp

local BloodMoonController = {}
BloodMoonController.__index = BloodMoonController

-- Behind the kingdom and in front of the sky dome
BloodMoonController.Distance = 1250
local DISTANCE = BloodMoonController.Distance

-- Times and sizes of the journey of the moon across the ability
local JOURNEY = {
	{ 0, Settings.Elevation.Reveal, Settings.Radius.Reveal * 0.9 },
	{ timeline.Awakening, Settings.Elevation.Reveal, Settings.Radius.Reveal },
	{ timeline.Revelation, Settings.Elevation.Kingdom, Settings.Radius.Kingdom },
	{ timeline.Descent, Settings.Elevation.Kingdom, Settings.Radius.Kingdom * 1.08 },
	{ timeline.Eclipse + 0.6, Settings.Elevation.Eclipse, Settings.Radius.Eclipse },
	{ timeline.Detonation, Settings.Elevation.Eclipse, Settings.Radius.Eclipse * 1.06 },
	{ timeline.Aftermath, Settings.Elevation.Aftermath, Settings.Radius.Aftermath },
	{ timeline.Finish, Settings.Elevation.Aftermath, Settings.Radius.Aftermath * 0.94 },
}

local STREAMS = 7

function BloodMoonController.new(ground: CFrame, folder: Instance)
	local self = setmetatable({}, BloodMoonController)
	self._ground = ground
	self._folder = folder
	self.Opacity = 1 -- set by the environment
	self.Flare = 0 -- 0..1, extra light during the detonation
	self.Eclipsed = 0 -- 0..1, how much of the disc is covered
	self.Position = ground.Position + ground.LookVector * DISTANCE
	self.Radius = 100
	self.Frame = CFrame.new(self.Position) -- faces the camera; the disc lies in its XZ plane
	-- Axes of the picture plane of the moon
	self.Right, self.Up, self.Back = ground.RightVector, ground.UpVector, -ground.LookVector

	local gradient = Toolkit.Gradient
	self._glow = Toolkit.Quad(folder, "Glow", gradient(Palette.Blood), 1.1)
	self._halo = Toolkit.Quad(folder, "Halo", gradient(Palette.Scarlet), 4)
	self._corona = Toolkit.Quad(folder, "Corona", gradient(Palette.Scarlet, Palette.Blood), 1.9)
	if Toolkit.HasTexture("Moon") then
		self._disc = Toolkit.Quad(folder, "Moon", gradient(Color3.new(1, 1, 1)), 1, true)
	else
		self._ball = Toolkit.Piece("Orb", folder, Palette.Black)
	end
	self._veins = Toolkit.Quad(folder, "Veins", gradient(Palette.Orange, Palette.Scarlet), 3)
	-- The thin shell in front gives the disc the depth of a ball when the camera moves
	self._shell = Toolkit.Piece("Shell", folder, Palette.Blood)
	self._shell:SetOpacity(0)

	self._streams = {}
	for index = 1, STREAMS do
		local spread = (index - (STREAMS + 1) / 2) / STREAMS
		local line = Toolkit.Line(folder, "Flow", gradient(Palette.Blood, Palette.Scarlet, Palette.Scarlet:Lerp(Palette.White, 0.35)), {
			Brightness = 3.4, TextureMode = Enum.TextureMode.Stretch, TextureLength = 0.5, TextureSpeed = 0.22 + 0.05 * (index % 3),
			Segments = 16, Fade = { 0, 0.8, 1 },
		})
		table.insert(self._streams, { Line = line, Spread = spread, Seed = index * 2.3 })
	end

	self._thread = Toolkit.Line(folder, "Bolt", gradient(Palette.Scarlet, Palette.White), { Brightness = 7, Fade = { 1, 1, 1 } })
	self._drop = Toolkit.Quad(folder, "Glow", gradient(Palette.White, Palette.Scarlet), 8)
	self._ring = Toolkit.Quad(folder, "Halo", gradient(Palette.Orange), 5)
	self._ring:SetOpacity(0)
	self._thread:SetOpacity(0)
	self._drop:SetOpacity(0)
	return self
end

local function journey(time: number): (number, number)
	for index = 2, #JOURNEY do
		local a, b = JOURNEY[index - 1], JOURNEY[index]
		if time <= b[1] then
			local alpha = Ease((time - a[1]) / (b[1] - a[1]), "Sine", "InOut")
			return Lerp(a[2], b[2], alpha), Lerp(a[3], b[3], alpha)
		end
	end
	local last = JOURNEY[#JOURNEY]
	return last[2], last[3]
end

-- Unit vector from the camera towards the sky, `azimuth` degrees to the right of the cast.
function BloodMoonController:Direction(azimuth: number, elevation: number): Vector3
	local a, e = math.rad(azimuth), math.rad(elevation)
	return self._ground:VectorToWorldSpace(Vector3.new(math.sin(a) * math.cos(e), math.sin(e), -math.cos(a) * math.cos(e)))
end

-- Point on the picture plane of the moon: x to the right, y up, in moon radii. `near` moves it
-- towards the camera, in studs.
function BloodMoonController:PointAt(x: number, y: number, near: number?): Vector3
	return self.Position + (self.Right * x + self.Up * y) * self.Radius + self.Back * (near or 0)
end

-- `hand` is the place where the drop lands.
function BloodMoonController:Step(dt: number, time: number, eye: Vector3, hand: Vector3)
	local elevation, degrees = journey(time)
	local direction = self:Direction(Settings.Azimuth, elevation)
	self.Position = eye + direction * DISTANCE
	self.Radius = DISTANCE * math.tan(math.rad(degrees))
	self.Back = -direction
	self.Right = direction:Cross(Vector3.yAxis).Unit
	self.Up = self.Right:Cross(direction)
	self.Frame = CFrame.lookAt(self.Position, eye) * CFrame.Angles(math.pi / 2, 0, 0)

	-- A black hole in the sky at first. The rim catches fire, then the whole surface.
	local rim = Ease(Range(time, timeline.MoonRise, timeline.MoonRise + 0.7), "Quad", "In")
	local heat = Ease(Range(time, timeline.MoonRise + 0.35, timeline.Awakening - 0.2), "Sine", "InOut")
	local pulse = 1 + 0.05 * math.sin(time * 2.6) + 0.03 * math.noise(time * 5, 1.5)
	local flare = self.Flare
	local opacity = self.Opacity
	local radius = self.Radius
	local dim = 1 - self.Eclipsed * 0.55

	local light = heat * (0.86 + 0.1 * pulse) * (1 + flare * 1.5)
	if self._disc then
		self._disc:Place(self.Frame, radius)
		self._disc:SetOpacity(opacity)
		self._disc.Beam.Brightness = 0.04 + light * 1.25
	else
		self._ball:Place(CFrame.new(self.Position), radius)
		self._ball.Part.Color = Palette.Black:Lerp(Palette.Blood, math.min(light, 1))
		self._ball:SetOpacity(opacity)
	end
	local frame = self.Frame
	self._veins:Place(frame * CFrame.new(0, 8, 0) * CFrame.Angles(0, time * 0.05, 0), radius * 0.97)
	self._veins:SetOpacity(opacity * heat * (0.42 + 0.16 * math.sin(time * 1.7)) * dim + flare * 0.5)
	self._halo:Place(frame * CFrame.new(0, -6, 0), radius / 0.495)
	self._halo:SetOpacity(opacity * rim * 0.85 * pulse)
	self._corona:Place(frame * CFrame.new(0, -10, 0) * CFrame.Angles(0, -time * 0.035, 0), radius / 0.41)
	self._corona:SetOpacity(opacity * math.max(rim * 0.45, heat * 0.55) * pulse * dim)
	self._glow:Place(frame * CFrame.new(0, -16, 0), radius * (3.1 + flare * 0.6))
	self._glow:SetOpacity(opacity * math.min(1, rim * 0.35 + heat * 0.4 + flare * 0.3))
	self._shell:Place(CFrame.new(self.Position) * CFrame.Angles(0.3, time * 0.03, 0.2), radius * 1.012)
	self._shell:SetOpacity(opacity * heat * 0.25)

	self:_stepStreams(time, opacity * heat)
	self:_stepDrop(time, hand, opacity, eye)
	self:_stepRing(time, opacity)
end

-- Liquid light from the sky. It lands on the crown of the moon and clings to its shoulders.
function BloodMoonController:_stepStreams(time: number, opacity: number)
	local pour = Ease(Range(time, timeline.MoonRise + 0.8, timeline.Awakening + 0.5), "Sine", "Out")
	for _, stream in self._streams do
		local sway = math.sin(time * 0.7 + stream.Seed) * 0.05
		local x = stream.Spread * 1.55
		local rim = math.sqrt(math.max(0, 1 - x * x * 0.9)) * 0.97
		local to = self:PointAt(x * 0.95 + sway, rim, 14)
		local from = self:PointAt(stream.Spread * 3.6 + sway * 2, 3.3 + math.abs(stream.Spread), 14)
		local bend = (self.Right * (stream.Spread * -1.1 + math.sin(time * 0.5 + stream.Seed) * 0.12)) * self.Radius
		stream.Line:Place(from, from:Lerp(to, math.max(pour, 0.05)), self.Radius * 0.55, self.Radius * 0.34, bend)
		stream.Line:SetOpacity(opacity * pour * (0.62 + 0.2 * math.sin(time * 1.3 + stream.Seed)) * (1 - self.Eclipsed * 0.7))
	end
end

function BloodMoonController:_stepDrop(time: number, hand: Vector3, opacity: number, eye: Vector3)
	local fall = Range(time, timeline.Drop, timeline.Catch)
	local cut = Range(time, timeline.Slam - 0.15, timeline.Slam + 0.25)
	if fall <= 0 or cut >= 1 then
		self._thread:SetOpacity(0)
		self._drop:SetOpacity(0)
		return
	end
	local from = self:PointAt(0, -0.99, 10)
	-- The way is a thousand studs long and points at the camera. Falling evenly through the
	-- picture, instead of through space, is what the eye expects.
	local start, stop = from - eye, hand - eye
	local along = Ease(fall, "Quad", "In")
	local head = eye + start.Unit:Lerp(stop.Unit, along).Unit * start.Magnitude ^ (1 - along) * stop.Magnitude ^ along
	-- Thin like a hair, no matter how far away it is
	self._thread:Place(from, head, 7 * (1 - cut), Lerp(5, 0.16, fall) * (1 - cut))
	self._thread:SetOpacity(opacity * 0.9)
	local reach = (head - eye).Magnitude
	self._drop:Face(head, eye, math.max(reach * 0.028, 0.7) * (1 - cut), 0)
	self._drop:SetOpacity(opacity)
end

-- Ring of fire that runs away from the moon at the detonation.
function BloodMoonController:Burst(time: number)
	self._burstAt = time
end

function BloodMoonController:_stepRing(time: number, opacity: number)
	local alpha = if self._burstAt then Range(time, self._burstAt, self._burstAt + 1.5) else 0
	if alpha <= 0 or alpha >= 1 then
		self._ring:SetOpacity(0)
		return
	end
	self._ring:Place(self.Frame * CFrame.new(0, 20, 0), self.Radius * Lerp(2, 7.5, Ease(alpha, "Quint", "Out")))
	self._ring:SetOpacity(opacity * (1 - alpha) ^ 1.5)
end

function BloodMoonController:Destroy()
	for _, item in { self._glow, self._halo, self._corona, self._veins, self._thread, self._drop, self._ring, self._shell } do
		item:Release()
	end
	if self._disc then
		self._disc:Release()
	else
		self._ball:Release()
	end
	for _, stream in self._streams do
		stream.Line:Release()
	end
end

return BloodMoonController
