--[[
	CrimsonEnergy
	Everything that lives around the caster: ribbons of blood that spiral up their body, thin
	streams that rise from the ground, a burning aura, the drop in the palm, stones that lose
	their weight, and a weak light. It grows with every phase and is thrown into the sky at the
	command.
]]

local Config = require(script.Parent.Parent.Config)
local Toolkit = require(script.Parent.Toolkit)

local Palette = Config.Palette
local timeline = Config.Timeline
local Range, Ease, Lerp = Toolkit.Range, Toolkit.Ease, Toolkit.Lerp

local CrimsonEnergy = {}
CrimsonEnergy.__index = CrimsonEnergy

local RIBBONS = 6
local STREAMS = 12
local STONES = 14

function CrimsonEnergy.new(stage)
	local self = setmetatable({ _stage = stage }, CrimsonEnergy)
	local folder, gradient = stage.Folder, Toolkit.Gradient
	local random = stage.Random

	self._body = Toolkit.Anchor(folder, stage.Ground, "Aura")
	self._body.Size = Vector3.new(3.4, 0.4, 3.4)
	self._light = Toolkit.Light(self._body, Palette.Scarlet, 26)
	self._flames = Toolkit.Emitter(self._body, {
		Texture = "Smoke",
		Color = gradient(Palette.Orange, Palette.Scarlet, Palette.Deep),
		Size = Toolkit.Fade(0, 1.4, 0.3, 2.6, 1, 0.6),
		Transparency = Toolkit.Fade(0, 1, 0.15, 0.55, 0.6, 0.75, 1, 1),
		Lifetime = NumberRange.new(0.5, 1),
		Speed = NumberRange.new(5, 11),
		SpreadAngle = Vector2.new(10, 10),
		RotSpeed = NumberRange.new(-80, 80),
		EmissionDirection = Enum.NormalId.Top,
		Brightness = 2.4,
	})
	self._embers = Toolkit.Emitter(self._body, {
		Texture = "Glow",
		Color = gradient(Palette.White, Palette.Orange, Palette.Scarlet),
		Size = Toolkit.Fade(0, 0, 0.1, 0.34, 1, 0),
		Lifetime = NumberRange.new(0.9, 2),
		Speed = NumberRange.new(4, 15),
		SpreadAngle = Vector2.new(34, 34),
		EmissionDirection = Enum.NormalId.Top,
		Brightness = 7,
	})

	-- Ribbons
	self._ribbons = {}
	for index = 1, RIBBONS do
		local part = Toolkit.Anchor(folder, stage.Ground, "Ribbon")
		local trail = Toolkit.Trail(part, 0.9, {
			Color = gradient(Palette.White, Palette.Orange, Palette.Scarlet, Palette.Blood),
			Brightness = 7,
			Lifetime = 0.55,
			WidthScale = Toolkit.Fade(0, 1, 0.6, 0.6, 1, 0),
			Enabled = false,
		})
		self._ribbons[index] = { Part = part, Trail = trail, Phase = index / RIBBONS * math.pi * 2, Turn = if index % 2 == 0 then 1 else -0.8, Seed = index * 1.3 }
	end

	-- Streams that climb out of the ground
	self._streams = {}
	for index = 1, STREAMS do
		local angle = index / STREAMS * math.pi * 2 + random:NextNumber(-0.2, 0.2)
		local line = Toolkit.Line(folder, "Core", gradient(Palette.Orange, Palette.Scarlet, Palette.Blood), { Brightness = 5, Fade = { 0.9, 0.8, 0 } })
		line:SetOpacity(0)
		self._streams[index] = {
			Line = line, Angle = angle, Radius = random:NextNumber(5, 15), Height = random:NextNumber(14, 44),
			Delay = random:NextNumber(0, 0.9), Seed = index * 2.1,
		}
	end

	-- The drop, and what it becomes in the hand
	self._heart = Toolkit.Quad(folder, "Glow", gradient(Palette.White, Palette.Scarlet), 7)
	self._star = Toolkit.Quad(folder, "Burst", gradient(Palette.Orange, Palette.Scarlet), 5)
	self._heart:SetOpacity(0)
	self._star:SetOpacity(0)

	self._stones = {}
	return self
end

-- Loose stones around the caster lose their weight.
function CrimsonEnergy:Lift()
	local random = self._stage.Random
	local count = math.max(4, math.floor(STONES * Toolkit.Quality.Particles))
	for index = 1, count do
		local angle = index * 2.39996
		local radius = random:NextNumber(5, 26)
		local piece = Toolkit.Piece(`Chunk{index % 3 + 1}`, self._stage.Folder)
		piece:SetColor(Config.Architecture.Stone)
		self._stones[index] = {
			Piece = piece, Angle = angle, Radius = radius, Height = random:NextNumber(2, 15), Size = random:NextNumber(0.3, 1.3),
			Delay = radius / 40, Spin = Vector3.new(random:NextNumber(-1, 1), random:NextNumber(-1, 1), random:NextNumber(-1, 1)), Seed = index * 1.7,
		}
	end
	self._liftedAt = self._stage.Timeline.Time
end

-- `body` is the CFrame of the caster's root, `palm` the place of the energy in their hands.
function CrimsonEnergy:Step(dt: number, time: number, eye: Vector3, body: CFrame, palm: Vector3)
	local ground = self._stage.Ground
	local wake = Range(time, timeline.Awakening - 0.6, timeline.Catch)
	local strong = Range(time, timeline.Slam, timeline.Slam + 0.4)
	local rage = Range(time, timeline.Descent, timeline.Command)
	local over = Range(time, timeline.Detonation + 0.1, timeline.Detonation + 0.7)
	if self._stopped then
		over = 1
	end
	local power = (wake * 0.35 + strong * 0.35 + rage * 0.3) * (1 - over)
	self.Power = power

	self._body.CFrame = CFrame.new(ground.X, math.max(body.Y - 3, ground.Y + 0.2), ground.Z) * ground.Rotation
	local particles = Toolkit.Quality.Particles
	self._flames.Rate = 38 * power * particles
	self._embers.Rate = 70 * power * particles
	self._light.Brightness = (0.35 * power + 0.8 * Toolkit.Pulse(Range(time, timeline.Slam - 0.05, timeline.Slam + 0.5), 0.15)) * (1 - over)
	self._light.Range = 18 + 22 * power

	-- Ribbons: a tight helix, then wide wings, at last a knot above the hands
	local gather = Ease(Range(time, timeline.Command - 0.1, timeline.Detonation - 0.15), "Cubic", "InOut")
	for _, ribbon in self._ribbons do
		local cycle = (time * (0.42 + 0.2 * strong) + ribbon.Phase / 6.28) % 1
		local angle = ribbon.Phase + time * (4.6 + 3 * strong) * ribbon.Turn
		local radius = Lerp(2, 3.4, strong) + 5.5 * rage * math.sin(cycle * math.pi) + math.sin(time * 3 + ribbon.Seed) * 0.4
		local height = cycle * (7 + 9 * rage)
		local point = (self._body.CFrame * CFrame.new(math.sin(angle) * radius, height, math.cos(angle) * radius)).Position
		if gather > 0 then
			local knot = palm + CFrame.Angles(ribbon.Seed, angle * 1.6, 0).LookVector * Lerp(3, 0.4, gather)
			point = point:Lerp(knot, gather)
		end
		ribbon.Part.CFrame = CFrame.new(point) * CFrame.Angles(0, angle, 0.5)
		-- A ribbon that jumps back to the ground must not draw a line through the body
		local jumped = ribbon.Cycle and cycle < ribbon.Cycle and gather < 0.5
		ribbon.Cycle = cycle
		ribbon.Trail.Enabled = wake > 0.2 and over <= 0 and not jumped
		if jumped then
			ribbon.Trail:Clear()
		end
	end

	for _, stream in self._streams do
		local grow = Ease(Range(time, timeline.Slam + stream.Delay * 0.4, timeline.Slam + stream.Delay * 0.4 + 0.5), "Quart", "Out")
		local sway = math.sin(time * 1.5 + stream.Seed) * 0.5
		local angle = stream.Angle + time * 0.12
		local foot = (ground * CFrame.new(math.sin(angle) * stream.Radius, 0.1, math.cos(angle) * stream.Radius)).Position
		local height = stream.Height * grow * (0.8 + 0.7 * rage)
		stream.Line:Place(foot, foot + Vector3.new(sway, height, sway * 0.6), 0.9 + 0.7 * rage, 0.5)
		stream.Line:SetOpacity(grow * (0.35 + 0.3 * math.sin(time * 6 + stream.Seed)) * (1 - over))
	end

	-- In the hand
	local held = Range(time, timeline.Catch, timeline.Catch + 0.12) * (1 - Range(time, timeline.Slam - 0.02, timeline.Slam + 0.1))
	local spark = held + gather * 1.6 * (1 - over)
	local size = 0.8 + 0.25 * math.sin(time * 22)
	self._heart:Face(palm, eye, (size + 0.9 * held + 5 * gather) * 1.2)
	self._heart:SetOpacity(math.min(spark, 1))
	self._star:Face(palm, eye, size * 2.2 + 9 * gather, time * 1.4)
	self._star:SetOpacity(math.min(spark, 1) * 0.8)

	if self._liftedAt then
		self:_stepStones(time)
	end
end

function CrimsonEnergy:_stepStones(time: number)
	local ground = self._stage.Ground
	local age = time - self._liftedAt
	local thrown = Range(time, timeline.Detonation, timeline.Detonation + 0.8)
	if thrown >= 1 or self._stopped then
		for _, stone in self._stones do
			stone.Piece:Release()
		end
		table.clear(self._stones)
		self._liftedAt = nil
		return
	end
	for _, stone in self._stones do
		local up = Ease(Range(age, stone.Delay, stone.Delay + 1.4), "Cubic", "Out")
		local angle = stone.Angle + time * 0.16
		local radius = stone.Radius * (1 + thrown * 5)
		local height = -stone.Size + (stone.Height + stone.Size + math.sin(time * 1.1 + stone.Seed) * 0.7) * up + age * 0.7 * up
		local spin = stone.Spin * age * 0.8
		stone.Piece:Place(
			ground * CFrame.new(math.sin(angle) * radius, height, math.cos(angle) * radius) * CFrame.Angles(spin.X, spin.Y, spin.Z),
			stone.Size * (1 - thrown * 0.9)
		)
	end
end

function CrimsonEnergy:Stop()
	self._stopped = true
end

function CrimsonEnergy:Destroy()
	for _, ribbon in self._ribbons do
		ribbon.Part:Destroy()
	end
	for _, stream in self._streams do
		stream.Line:Release()
	end
	for _, stone in self._stones do
		stone.Piece:Release()
	end
	self._heart:Release()
	self._star:Release()
	self._body:Destroy()
end

return CrimsonEnergy
