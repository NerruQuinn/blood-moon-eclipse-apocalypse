--[[
	AtmosphericParticles
	Embers, ash and dust in three depths. The nearest layer travels with the camera, so there is
	always something small in front of the picture that makes everything behind it look bigger.
]]

local Config = require(script.Parent.Parent.Config)
local Toolkit = require(script.Parent.Toolkit)

local Palette = Config.Palette
local timeline = Config.Timeline
local Range = Toolkit.Range

local AtmosphericParticles = {}
AtmosphericParticles.__index = AtmosphericParticles

function AtmosphericParticles.new(stage)
	local self = setmetatable({ _stage = stage, _rates = {} }, AtmosphericParticles)
	local gradient, fade = Toolkit.Gradient, Toolkit.Fade
	local ground = stage.Ground

	self._near = Toolkit.Anchor(stage.Folder, ground, "NearAir")
	self._near.Size = Vector3.new(70, 40, 70)
	self._wide = Toolkit.Anchor(stage.Folder, ground * CFrame.new(0, 45, -120), "WideAir")
	self._wide.Size = Vector3.new(420, 90, 380)

	local function layer(parent: Instance, rate: number, properties: { [string]: any })
		properties.Shape = Enum.ParticleEmitterShape.Box
		properties.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		local emitter = Toolkit.Emitter(parent, properties)
		self._rates[emitter] = rate * Toolkit.Quality.Particles
		return emitter
	end

	self._embers = layer(self._near, 62, {
		Texture = "Glow", Color = gradient(Palette.Orange, Palette.Scarlet), Brightness = 6,
		Size = fade(0, 0, 0.2, 0.2, 0.8, 0.15, 1, 0), Lifetime = NumberRange.new(2, 4), Speed = NumberRange.new(1, 4),
		Acceleration = Vector3.new(1.5, 1.6, 0),
	})
	self._ash = layer(self._near, 26, {
		Texture = "Ash", Color = gradient(Color3.fromRGB(70, 14, 20), Color3.fromRGB(24, 4, 8)), LightEmission = 0, LightInfluence = 0,
		Size = fade(0, 0, 0.15, 0.32, 0.85, 0.28, 1, 0), Lifetime = NumberRange.new(2.5, 5), Speed = NumberRange.new(1, 3),
		RotSpeed = NumberRange.new(-120, 120), Acceleration = Vector3.new(1, -1.2, 0), Brightness = 2,
	})
	self._far = layer(self._wide, 95, {
		Texture = "Glow", Color = gradient(Palette.Orange, Palette.Scarlet, Palette.Blood), Brightness = 6,
		Size = fade(0, 0, 0.2, 1.7, 0.8, 1.1, 1, 0), Lifetime = NumberRange.new(3, 6), Speed = NumberRange.new(2, 9),
		Acceleration = Vector3.new(1, 2.4, 0),
	})
	self._shards = layer(self._wide, 26, {
		Texture = "Ash", Color = gradient(Palette.Scarlet, Palette.Deep), LightEmission = 0.5, Brightness = 3,
		Size = fade(0, 0, 0.15, 3, 0.85, 2.2, 1, 0), Lifetime = NumberRange.new(3, 6), Speed = NumberRange.new(3, 10),
		RotSpeed = NumberRange.new(-90, 90), Acceleration = Vector3.new(0, 2, 0),
	})
	return self
end

-- Glowing fragments thrown up by the explosion, which rain down through the aftermath.
function AtmosphericParticles:Detonate(focus: Vector3)
	local anchor = Toolkit.Anchor(self._stage.Folder, CFrame.new(focus + Vector3.yAxis * 40), "Rain")
	anchor.Size = Vector3.new(120, 60, 120)
	local rain = Toolkit.Emitter(anchor, {
		Texture = "Ash", Color = Toolkit.Gradient(Palette.White, Palette.Orange, Palette.Scarlet, Palette.Deep), Brightness = 6,
		Shape = Enum.ParticleEmitterShape.Box, ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		Size = Toolkit.Fade(0, 1.6, 0.5, 1.9, 1, 0), Lifetime = NumberRange.new(2.4, 5), Speed = NumberRange.new(40, 190),
		SpreadAngle = Vector2.new(85, 85), Drag = 1.5, Acceleration = Vector3.yAxis * -13, RotSpeed = NumberRange.new(-200, 200),
		EmissionDirection = Enum.NormalId.Top,
	})
	Toolkit.Emit(rain, 260)
end

function AtmosphericParticles:Step(time: number, eye: Vector3, look: Vector3)
	self._near.CFrame = CFrame.new(eye + look * 26)
	local wake = Range(time, timeline.MoonRise, timeline.Awakening)
	local kingdom = Range(time, timeline.Slam, timeline.Revelation)
	local storm = Range(time, timeline.Detonation, timeline.Detonation + 0.3) * (1 - 0.6 * Range(time, timeline.Aftermath, timeline.Return))
	local rest = if self._stopped then 0 else 1 - Range(time, timeline.Return - 0.4, timeline.Return)
	self._embers.Rate = self._rates[self._embers] * (0.35 * wake + 0.65 * kingdom + 0.8 * storm) * rest
	self._ash.Rate = self._rates[self._ash] * (0.6 * wake + 1.6 * storm) * rest
	self._far.Rate = self._rates[self._far] * (0.25 * wake + 0.75 * kingdom + storm) * rest
	self._shards.Rate = self._rates[self._shards] * (0.3 * kingdom + storm) * rest
end

function AtmosphericParticles:Stop()
	self._stopped = true
end

function AtmosphericParticles:Destroy()
	self._near:Destroy()
	self._wide:Destroy()
end

return AtmosphericParticles
