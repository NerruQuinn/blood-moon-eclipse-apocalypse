--[[
	EclipseController
	A black body slides over the moon. When the disc is closed, rings of runes, thorns and moon
	phases unfold around it, each with its own speed and direction, two of them tilted like the
	rings of an armillary sphere. Spears of light turn around the rim, lightning falls into the
	kingdom, and at the end the whole formation contracts and strikes the ground.
]]

local Config = require(script.Parent.Config)
local Toolkit = require(script.Parent.VFXController.Toolkit)

local Palette = Config.Palette
local timeline = Config.Timeline
local Range, Ease, Lerp = Toolkit.Range, Toolkit.Ease, Toolkit.Lerp

local EclipseController = {}
EclipseController.__index = EclipseController

-- Texture, radius in moon radii, turns per second, delay, brightness, tilt
local RINGS = {
	{ "ThornRing", 1.62, 0.05, 0.1, 3.4 },
	{ "RuneRing", 2.02, -0.035, 0.22, 3 },
	{ "PhaseRing", 2.62, 0.022, 0.36, 3.2 },
	{ "Sigil", 3.5, -0.014, 0.5, 2.6 },
	{ "RuneRing", 4.7, 0.012, 0.66, 2.2 },
	{ "ThornRing", 2.95, 0.07, 0.5, 2.4, Vector3.new(1.18, 0.35, 0) },
	{ "PhaseRing", 3.9, -0.06, 0.62, 2.2, Vector3.new(-1.05, -0.5, 0) },
}
local COLORS = { Palette.Scarlet, Palette.Orange, Palette.White:Lerp(Palette.Scarlet, 0.35), Palette.Scarlet, Palette.Blood, Palette.Orange, Palette.Scarlet }

function EclipseController.new(folder: Instance, moon, seed: number)
	local self = setmetatable({}, EclipseController)
	self._folder = folder
	self._moon = moon
	self._random = Random.new(seed + 7)
	self._bolts = {}
	self._nextBolt = 0
	return self
end

function EclipseController:_build()
	local folder, gradient = self._folder, Toolkit.Gradient
	self._umbra = Toolkit.Quad(folder, "Disc", gradient(Color3.fromRGB(4, 0, 1)), 1, true)
	self._fire = Toolkit.Quad(folder, "Halo", gradient(Palette.White, Palette.Orange), 6)
	self._flames = {}
	for index = 1, 2 do
		self._flames[index] = Toolkit.Quad(folder, "Corona", gradient(Palette.Orange, Palette.Scarlet), 4)
	end
	self._bead = Toolkit.Quad(folder, "Burst", gradient(Palette.White), 9)
	self._rings = {}
	for index, ring in RINGS do
		local quad = Toolkit.Quad(folder, ring[1], gradient(COLORS[index]), ring[5])
		quad:SetOpacity(0)
		self._rings[index] = quad
	end
	self._rays = {}
	local count = Toolkit.Quality.Rays
	for index = 1, count do
		local line = Toolkit.Line(folder, "Ray", gradient(Palette.White, Palette.Scarlet, Palette.Blood), { Brightness = 4, Fade = { 1, 0.55, 0 } })
		line:SetOpacity(0)
		table.insert(self._rays, {
			Line = line, Angle = index / count * math.pi * 2, Long = self._random:NextNumber(1.6, 4.2),
			Wide = self._random:NextNumber(0.07, 0.24), Seed = index * 1.7,
		})
	end
	self._built = true
end

-- Places that lightning may hit.
function EclipseController:SetTargets(targets: { Vector3 })
	self._targets = targets
end

--------------------------------------------------------------------------------
-- Lightning
--------------------------------------------------------------------------------

local BOLT_LIFE = 0.24
local BOLT_PARTS = 9

function EclipseController:_strikeBolt(from: Vector3, to: Vector3, width: number)
	local parts = {}
	local points = { from }
	local way = to - from
	local side = way:Cross(Vector3.new(0.3, 0.2, 1)).Unit
	for index = 1, BOLT_PARTS - 1 do
		local t = index / BOLT_PARTS
		local jitter = way.Magnitude * 0.055 * math.sin(t * math.pi) ^ 0.5
		points[index + 1] = from + way * t
			+ side * self._random:NextNumber(-1, 1) * jitter
			+ Vector3.yAxis * self._random:NextNumber(-0.4, 0.4) * jitter
	end
	points[BOLT_PARTS + 1] = to
	for index = 1, BOLT_PARTS do
		local line = Toolkit.Line(self._folder, "Bolt", Toolkit.Gradient(Palette.White, Palette.Scarlet), { Brightness = 9, Fade = { 1, 1, 1 } })
		-- Perspective: the far end is wide so that it does not vanish
		local w0, w1 = Lerp(width, width * 0.35, (index - 1) / BOLT_PARTS), Lerp(width, width * 0.35, index / BOLT_PARTS)
		line:Place(points[index], points[index + 1], w0, w1)
		table.insert(parts, line)
		if index % 3 == 2 then
			local branch = Toolkit.Line(self._folder, "Bolt", Toolkit.Gradient(Palette.Scarlet, Palette.Blood), { Brightness = 6, Fade = { 1, 0.7, 0 } })
			local reach = way.Magnitude * self._random:NextNumber(0.08, 0.2)
			branch:Place(points[index + 1], points[index + 1] + (way.Unit + side * self._random:NextNumber(-1.3, 1.3)).Unit * reach, w1 * 0.6, w1 * 0.1)
			table.insert(parts, branch)
		end
	end
	table.insert(self._bolts, { Parts = parts, Age = 0 })
end

function EclipseController:_stepBolts(dt: number, time: number)
	for index = #self._bolts, 1, -1 do
		local bolt = self._bolts[index]
		bolt.Age += dt
		local alpha = bolt.Age / BOLT_LIFE
		for _, line in bolt.Parts do
			if alpha >= 1 then
				line:Release()
			else
				line:SetOpacity((1 - alpha) * (if math.noise(time * 40, index) > -0.12 then 1 else 0.25))
			end
		end
		if alpha >= 1 then
			table.remove(self._bolts, index)
		end
	end
	if time < timeline.Eclipse + 0.45 or time > timeline.Apocalypse + 0.4 or not self._targets or #self._targets == 0 then
		return
	end
	self._nextBolt -= dt
	if self._nextBolt <= 0 and #self._bolts < Toolkit.Quality.Bolts then
		self._nextBolt = self._random:NextNumber(0.1, 0.32)
		local angle = self._random:NextNumber(-2.2, 2.2)
		local from = self._moon:PointAt(math.sin(angle) * 1.05, -math.cos(angle) * 1.05, 60)
		local to = self._targets[self._random:NextInteger(1, #self._targets)]
		self:_strikeBolt(from, to, 26)
		if self.OnBolt then
			self.OnBolt(to)
		end
	end
end

--------------------------------------------------------------------------------
-- Frame
--------------------------------------------------------------------------------

function EclipseController:Step(dt: number, time: number)
	if time < timeline.Descent - 0.2 then
		return
	end
	if not self._built then
		self:_build()
	end
	local moon = self._moon
	local opacity = moon.Opacity
	-- The black body arrives from the upper right and leaves to the lower left
	local close = Ease(Range(time, timeline.Descent - 0.2, timeline.Eclipse + 0.35), "Sine", "InOut")
	local leave = Ease(Range(time, timeline.Detonation + 0.1, timeline.Aftermath - 0.2), "Sine", "InOut")
	local offset = (1 - close) * 2.3 - leave * 2.6
	local covered = math.clamp(1 - math.abs(offset) / 1.9, 0, 1)
	local total = Range(covered, 0.86, 1)
	moon.Eclipsed = covered ^ 2 * (1 - leave)

	local frame, radius = moon.Frame, moon.Radius
	local shift = (moon.Right * 0.82 + moon.Up * 0.57) * offset * radius
	self._umbra:Place(frame + shift + moon.Back * 24, radius * 0.985)
	-- Only visible where it covers the moon: outside it is as dark as the sky and fades
	self._umbra:SetOpacity(opacity * math.clamp(covered * 5, 0, 1))

	local form = Range(time, timeline.Eclipse, timeline.Eclipse + 0.4)
	local after = Range(time, timeline.Detonation, timeline.Detonation + 1.5)
	-- Everything contracts for the strike and is blown away by it
	local gather = Ease(Range(time, timeline.Command, timeline.Detonation), "Cubic", "In")
	local size = Lerp(1, 0.66, gather)
	local spread = Lerp(1, 2.6, Ease(after, "Quint", "Out"))
	local power = (1 + gather * 0.8) * (1 - after) ^ 1.4
	local beat = 1 + 0.06 * math.sin(time * 9)

	self._fire:Place(frame + moon.Back * 28, radius * 0.985 / 0.495)
	self._fire:SetOpacity(opacity * total * (0.7 + 0.3 * gather) * (1 - after) * beat)
	for index, flame in self._flames do
		local turn = if index == 1 then time * 0.22 else -time * 0.16 + 2
		flame:Place((frame + moon.Back * 26) * CFrame.Angles(0, turn, 0), radius / 0.4 * (1 + 0.14 * index + 0.05 * math.sin(time * 5 + index)))
		flame:SetOpacity(opacity * total * 0.75 * power)
	end
	-- The last bead of light before the disc closes
	local bead = Toolkit.Pulse(Range(covered, 0.72, 1), 0.7) * (1 - leave)
	self._bead:Place((frame + (moon.Right * -0.8 + moon.Up * -0.55) * radius * 0.98 + moon.Back * 34) * CFrame.Angles(0, time * 0.4, 0), radius * (0.35 + 0.75 * bead))
	self._bead:SetOpacity(opacity * bead)

	for index, quad in self._rings do
		local ring = RINGS[index]
		local appear = Range(time, timeline.Eclipse + ring[4], timeline.Eclipse + ring[4] + 0.42)
		local settle = Ease(appear, "Back", "Out")
		local spin = time * ring[3] * math.pi * 2 * (1 + gather * 3) + (1 - Ease(appear, "Cubic", "Out")) * 2.2 * math.sign(ring[3])
		local tilt = if ring[6] then CFrame.Angles(ring[6].X * (0.4 + 0.6 * settle), 0, ring[6].Y) else CFrame.identity
		-- Wide rings hang closer to the camera, at the same apparent size: the dome would cut them
		local depth = if ring[2] > 2.3 then 0.52 else 1 - (30 + index) / moon.Distance
		local place = (frame.Rotation + moon.Position + moon.Back * moon.Distance * (1 - depth)) * tilt * CFrame.Angles(0, spin, 0)
		quad:Place(place, radius * depth * ring[2] * Lerp(0.55, 1, settle) * size * spread)
		quad:SetOpacity(opacity * math.min(appear * 1.6, 1) * 0.85 * power * (if index % 2 == 0 then beat else 2 - beat))
	end

	for _, ray in self._rays do
		local angle = ray.Angle + time * 0.13
		local flicker = 0.45 + 0.55 * math.clamp(0.5 + math.noise(time * 1.6, ray.Seed) * 1.6, 0, 1)
		local grow = Ease(Range(time, timeline.Eclipse + 0.35, timeline.Eclipse + 1.1), "Quart", "Out")
		local reach = 1.02 + ray.Long * flicker * grow * (1 + gather * 0.5) * spread
		local x, y = math.sin(angle), math.cos(angle)
		ray.Line:Place(moon:PointAt(x * 1.0, y * 1.0, 36), moon:PointAt(x * reach, y * reach, 36), radius * ray.Wide * 0.35, radius * ray.Wide * 1.9)
		ray.Line:SetOpacity(opacity * form * flicker * 0.75 * power)
	end

	self:_stepBolts(dt, time)
end

function EclipseController:Destroy()
	for _, bolt in self._bolts do
		for _, line in bolt.Parts do
			line:Release()
		end
	end
	table.clear(self._bolts)
	if not self._built then
		return
	end
	self._built = false
	for _, item in { self._umbra, self._fire, self._bead } do
		item:Release()
	end
	for _, group in { self._flames, self._rings } do
		for _, quad in group do
			quad:Release()
		end
	end
	for _, ray in self._rays do
		ray.Line:Release()
	end
end

return EclipseController
