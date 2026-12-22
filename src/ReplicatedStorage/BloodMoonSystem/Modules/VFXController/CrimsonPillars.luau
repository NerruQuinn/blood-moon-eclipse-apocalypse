--[[
	CrimsonPillars
	Pillars of light that break out of the ground while the blast wave passes: a white core, a
	liquid sheath, a glowing foot, sparks, and light for the nearest ones.
]]

local Config = require(script.Parent.Parent.Config)
local Toolkit = require(script.Parent.Toolkit)

local Palette = Config.Palette
local timeline = Config.Timeline
local Range, Ease, Lerp = Toolkit.Range, Toolkit.Ease, Toolkit.Lerp

local CrimsonPillars = {}
CrimsonPillars.__index = CrimsonPillars

function CrimsonPillars.new(stage)
	return setmetatable({ _stage = stage, _pillars = {} }, CrimsonPillars)
end

-- One pillar after `delay` seconds.
function CrimsonPillars:Raise(position: Vector3, width: number, height: number, delay: number, life: number)
	table.insert(self._pillars, {
		Position = position, Width = width, Height = height, Life = life, Age = -delay,
		Lean = Vector3.new(self._stage.Random:NextNumber(-0.05, 0.05), 1, self._stage.Random:NextNumber(-0.05, 0.05)),
		Seed = self._stage.Random:NextNumber(0, 50),
	})
end

-- A field of pillars around `origin`. They appear when a wave with `speed` studs per second
-- arrives, in growing distance and in all directions.
function CrimsonPillars:Erupt(origin: Vector3, speed: number)
	local random = self._stage.Random
	local ground = self._stage.Ground
	local count = Toolkit.Quality.Pillars
	local turn = random:NextNumber(0, 6)
	for index = 1, count do
		local t = (index - 0.5) / count
		local radius = Lerp(62, 430, t ^ 1.15)
		local angle = turn + index * 2.39996 -- golden angle: never two in one line
		local offset = Vector3.new(math.sin(angle) * radius, 0, -math.cos(angle) * radius)
		-- The camera flies behind the caster, so that sector stays free
		if offset.Z > 0 and radius > 90 then
			offset *= Vector3.new(1.2, 0, -1)
		end
		local position = origin + ground:VectorToWorldSpace(offset)
		self:Raise(position, Lerp(11, 40, t) * random:NextNumber(0.8, 1.25), Lerp(360, 780, t), radius / speed + random:NextNumber(0, 0.2), random:NextNumber(1.5, 2.3))
	end
end

function CrimsonPillars:_start(pillar, order: number)
	local folder, gradient = self._stage.Folder, Toolkit.Gradient
	pillar.Core = Toolkit.Line(folder, "Core", gradient(Palette.White, Palette.Orange, Palette.Scarlet), { Brightness = 6, Fade = { 1, 0.9, 0 } })
	pillar.Sheath = Toolkit.Line(folder, "Flow", gradient(Palette.Scarlet, Palette.Blood), {
		Brightness = 5, TextureMode = Enum.TextureMode.Wrap, TextureLength = pillar.Width * 5, TextureSpeed = -2.4, Fade = { 1, 0.8, 0 },
	})
	pillar.Body = Toolkit.Line(folder, "Ray", gradient(Palette.Scarlet, Palette.Blood), { Brightness = 2.6, Fade = { 1, 0.7, 0 } })
	pillar.Foot = Toolkit.Quad(folder, "Burst", gradient(Palette.Orange), 5)
	local anchor = Toolkit.Anchor(folder, CFrame.new(pillar.Position + Vector3.yAxis), "Pillar")
	anchor.Size = Vector3.new(pillar.Width * 0.7, 1, pillar.Width * 0.7)
	pillar.Anchor = anchor
	Toolkit.Emit(Toolkit.Emitter(anchor, {
		Texture = "Spark",
		Color = gradient(Palette.White, Palette.Orange, Palette.Scarlet),
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Rotation = NumberRange.new(90),
		Size = Toolkit.Fade(0, pillar.Width * 0.22, 1, 0),
		Squash = Toolkit.Fade(0, -1.6, 1, -1.6),
		Lifetime = NumberRange.new(0.6, 1.5),
		Speed = NumberRange.new(pillar.Width * 3, pillar.Width * 9),
		SpreadAngle = Vector2.new(28, 28),
		Drag = 1.2,
		EmissionDirection = Enum.NormalId.Top,
		Brightness = 6,
	}), 22)
	if order <= Toolkit.Quality.Lights then
		pillar.Light = Toolkit.Light(anchor, Palette.Scarlet, 60)
	end
end

function CrimsonPillars:Step(dt: number, time: number)
	for index = #self._pillars, 1, -1 do
		local pillar = self._pillars[index]
		pillar.Age += dt
		if pillar.Age < 0 then
			continue
		end
		local alpha = pillar.Age / pillar.Life
		if alpha >= 1 then
			self:_release(pillar)
			table.remove(self._pillars, index)
			continue
		end
		if not pillar.Core then
			self:_start(pillar, index)
		end
		local climb = Ease(pillar.Age / 0.22, "Quart", "Out")
		-- Thick at the first moment, then it breathes, then it thins out
		local swell = Ease(pillar.Age / 0.12, "Back", "Out") * Lerp(1.35, 1, Range(pillar.Age, 0.1, 0.45)) * (1 - Ease(Range(alpha, 0.55, 1), "Quad", "In"))
		local flicker = 0.9 + 0.22 * math.noise(time * 22, pillar.Seed)
		local width = pillar.Width * swell * flicker
		local top = pillar.Position + pillar.Lean * pillar.Height * climb
		pillar.Core:Place(pillar.Position, top, width * 1.1, width * 0.7)
		pillar.Sheath:Place(pillar.Position, top, width * 2.3, width * 1.6)
		pillar.Body:Place(pillar.Position, top, width * 4, width * 3)
		local opacity = math.min(1, (1 - alpha) * 3)
		pillar.Core:SetOpacity(opacity)
		pillar.Sheath:SetOpacity(opacity * 0.85)
		pillar.Body:SetOpacity(opacity * 0.55)
		pillar.Foot:Place(CFrame.new(pillar.Position + Vector3.yAxis * 0.5) * CFrame.Angles(0, pillar.Seed, 0), pillar.Width * (2.2 + 2 * climb))
		pillar.Foot:SetOpacity(opacity * 0.8)
		if pillar.Light then
			-- Dark long before the last shot: the engine's light grid needs time to forget a light
			pillar.Light.Brightness = 1.6 * opacity * swell * (1 - Range(time, timeline.Apocalypse + 0.3, timeline.Apocalypse + 0.8))
		end
	end
end

function CrimsonPillars:_release(pillar)
	if pillar.Core then
		pillar.Core:Release()
		pillar.Sheath:Release()
		pillar.Body:Release()
		pillar.Foot:Release()
		pillar.Anchor:Destroy()
	end
end

function CrimsonPillars:Destroy()
	for _, pillar in self._pillars do
		self:_release(pillar)
	end
	table.clear(self._pillars)
end

return CrimsonPillars
