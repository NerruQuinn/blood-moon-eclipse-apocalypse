--[[
	EnergyBurst
	The explosion itself: the spear of light that the eclipse throws down, the white flash, the
	column that answers it, a cloud of black and crimson billows that rolls outwards and climbs,
	long radial streaks, and secondary explosions all over the kingdom.
]]

local Config = require(script.Parent.Parent.Config)
local Toolkit = require(script.Parent.Toolkit)

local Palette = Config.Palette
local Range, Ease, Lerp = Toolkit.Range, Toolkit.Ease, Toolkit.Lerp

local EnergyBurst = {}
EnergyBurst.__index = EnergyBurst

function EnergyBurst.new(stage, shockwaves)
	return setmetatable({
		_stage = stage,
		_shockwaves = shockwaves,
		_billows = {},
		_flashes = {},
		_blasts = {},
	}, EnergyBurst)
end

--------------------------------------------------------------------------------
-- The spear and the column
--------------------------------------------------------------------------------

-- The eclipse strikes `origin`. `length` seconds later the explosion follows.
function EnergyBurst:Spear(origin: Vector3, length: number)
	local folder, gradient = self._stage.Folder, Toolkit.Gradient
	self._spear = {
		Origin = origin, Age = 0, Length = length,
		Core = Toolkit.Line(folder, "Core", gradient(Palette.White, Palette.Orange), { Brightness = 10, Fade = { 1, 1, 1 } }),
		Sheath = Toolkit.Line(folder, "Flow", gradient(Palette.Scarlet, Palette.Orange), {
			Brightness = 6, TextureMode = Enum.TextureMode.Wrap, TextureLength = 260, TextureSpeed = 4, Fade = { 1, 1, 1 },
		}),
		Mark = Toolkit.Quad(folder, "Glow", gradient(Palette.White, Palette.Orange), 8),
	}
end

function EnergyBurst:_stepSpear(dt: number, moon)
	local spear = self._spear
	if not spear then
		return
	end
	spear.Age += dt
	local fall = Ease(spear.Age / spear.Length, "Quint", "In")
	local fade = Range(spear.Age, spear.Length + 0.35, spear.Length + 1)
	if fade >= 1 then
		spear.Core:Release()
		spear.Sheath:Release()
		spear.Mark:Release()
		self._spear = nil
		return
	end
	local from = if moon then moon.Position else spear.Origin + Vector3.new(0, 900, 0)
	local head = from:Lerp(spear.Origin, math.max(fall, 0.02))
	local swell = Lerp(0.35, 1.9, Range(spear.Age, spear.Length, spear.Length + 0.12)) * (1 - fade)
	spear.Core:Place(from, head, 130 * swell, Lerp(90, 26, fall) * swell)
	spear.Sheath:Place(from, head, 260 * swell, Lerp(180, 60, fall) * swell)
	spear.Core:SetOpacity(1 - fade)
	spear.Sheath:SetOpacity(1 - fade)
	spear.Mark:Place(CFrame.new(spear.Origin + Vector3.yAxis * 0.6), 40 + 60 * fall)
	spear.Mark:SetOpacity((1 - fade) * fall)
end

--------------------------------------------------------------------------------
-- Billows
--------------------------------------------------------------------------------

-- `velocity` is lost to the air; `rise` lifts the billow for as long as it lives.
function EnergyBurst:_billow(position: Vector3, velocity: Vector3, rise: number, size: number, life: number, delay: number)
	local random = self._stage.Random
	table.insert(self._billows, {
		Position = position, Velocity = velocity, Rise = rise, Size = size, Life = life, Age = -delay,
		Turn = CFrame.Angles(random:NextNumber(0, 6), random:NextNumber(0, 6), random:NextNumber(0, 6)),
		Spin = Vector3.new(random:NextNumber(-0.8, 0.8), random:NextNumber(-0.8, 0.8), random:NextNumber(-0.8, 0.8)),
		Stretch = Vector3.new(random:NextNumber(0.85, 1.15), random:NextNumber(0.8, 1.1), random:NextNumber(0.85, 1.15)),
	})
end

function EnergyBurst:_stepBillows(dt: number, eye: Vector3)
	for index = #self._billows, 1, -1 do
		local billow = self._billows[index]
		billow.Age += dt
		if billow.Age < 0 then
			continue
		end
		local alpha = billow.Age / billow.Life
		if alpha >= 1 then
			if billow.Piece then
				billow.Piece:Release()
			end
			table.remove(self._billows, index)
			continue
		end
		if not billow.Piece then
			billow.Piece = Toolkit.Piece("Billow", self._stage.Folder)
		end
		billow.Velocity *= math.exp(-dt * 2.1)
		billow.Position += (billow.Velocity + Vector3.yAxis * billow.Rise * (1 - alpha * 0.5)) * dt
		local grow = Ease(billow.Age / 0.5, "Quart", "Out") * (1 + alpha * 0.35)
		local shrink = 1 - Ease(Range(alpha, 0.55, 1), "Quad", "In")
		local spin = billow.Spin * billow.Age
		-- A cloud never swallows the camera
		local size = math.clamp(billow.Size * grow * shrink, 0.05, math.max((billow.Position - eye).Magnitude * 0.34, 0.05))
		billow.Piece:Place(
			CFrame.new(billow.Position) * CFrame.Angles(spin.X, spin.Y, spin.Z) * billow.Turn,
			billow.Stretch * size
		)
		-- White fire first, then blood, then soot
		local heat = Range(billow.Age, 0, billow.Life * 0.75)
		local color = if heat < 0.35
			then Color3.new(1, 1, 1):Lerp(Color3.fromRGB(255, 196, 180), heat / 0.35)
			else Color3.fromRGB(255, 196, 180):Lerp(Color3.fromRGB(132, 58, 66), (heat - 0.35) / 0.65)
		billow.Piece:SetColor(color)
	end
end

--------------------------------------------------------------------------------
-- Flashes and streaks
--------------------------------------------------------------------------------

function EnergyBurst:_flash(position: Vector3, texture: string, color: ColorSequence, size: number, life: number, brightness: number, delay: number?)
	table.insert(self._flashes, {
		Position = position, Texture = texture, Color = color, Size = size, Life = life, Brightness = brightness,
		Age = -(delay or 0), Roll = self._stage.Random:NextNumber(0, 6),
	})
end

function EnergyBurst:_stepFlashes(dt: number, eye: Vector3)
	for index = #self._flashes, 1, -1 do
		local flash = self._flashes[index]
		flash.Age += dt
		if flash.Age < 0 then
			continue
		end
		local alpha = flash.Age / flash.Life
		if alpha >= 1 then
			if flash.Quad then
				flash.Quad:Release()
			end
			table.remove(self._flashes, index)
			continue
		end
		if not flash.Quad then
			flash.Quad = Toolkit.Quad(self._stage.Folder, flash.Texture, flash.Color, flash.Brightness)
		end
		local toEye = eye - flash.Position
		flash.Quad:Face(flash.Position + toEye.Unit * math.min(flash.Size * 0.2, toEye.Magnitude * 0.3), eye, flash.Size * Lerp(0.5, 1, Ease(alpha, "Quint", "Out")), flash.Roll + alpha * 0.25)
		flash.Quad:SetOpacity((1 - alpha) ^ 1.4)
	end
end

local function sparks(folder: Instance, position: Vector3, size: number, count: number, spread: number)
	local anchor = Toolkit.Anchor(folder, CFrame.new(position), "Sparks")
	local emitter = Toolkit.Emitter(anchor, {
		Texture = "Spark",
		Color = Toolkit.Gradient(Palette.White, Palette.Orange, Palette.Scarlet, Palette.Deep),
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Rotation = NumberRange.new(90),
		Size = Toolkit.Fade(0, size * 0.075, 0.5, size * 0.05, 1, 0),
		Squash = Toolkit.Fade(0, -1.7, 1, -1.2),
		Lifetime = NumberRange.new(0.8, 2.2),
		Speed = NumberRange.new(size * 0.9, size * 3.4),
		SpreadAngle = Vector2.new(spread, spread),
		Drag = 1.5,
		Acceleration = Vector3.yAxis * -size * 0.3,
		EmissionDirection = Enum.NormalId.Top,
		Brightness = 7,
	})
	Toolkit.Emit(emitter, count)
	task.delay(2.4, anchor.Destroy, anchor)
end

--------------------------------------------------------------------------------
-- The main explosion
--------------------------------------------------------------------------------

function EnergyBurst:Detonate(origin: Vector3)
	local random, gradient = self._stage.Random, Toolkit.Gradient
	local centre = origin + Vector3.yAxis * 14
	self:_flash(centre, "Glow", gradient(Palette.White), 330, 0.42, 9)
	self:_flash(centre, "Burst", gradient(Palette.White, Palette.Orange), 300, 0.8, 6)
	self:_flash(centre + Vector3.yAxis * 20, "Burst", gradient(Palette.Scarlet), 520, 1.3, 4, 0.05)
	self:_flash(centre, "Glow", gradient(Palette.Scarlet), 330, 1.1, 1.5, 0.1)
	sparks(self._stage.Folder, origin + Vector3.yAxis * 3, 62, 170, 70)
	sparks(self._stage.Folder, origin + Vector3.yAxis * 3, 110, 90, 45)

	-- Three bodies of cloud: a front that rolls outwards, a dome, and a torn column
	local count = Toolkit.Quality.Billows
	for index = 1, count do
		local kind = index % 5
		local angle = index * 2.39996
		local out = Vector3.new(math.sin(angle), 0, math.cos(angle))
		if kind <= 1 then
			self:_billow(origin + out * 12 + Vector3.yAxis * 5, out * random:NextNumber(120, 200), 7, random:NextNumber(13, 23), random:NextNumber(1.9, 2.7), random:NextNumber(0, 0.12))
		elseif kind <= 3 then
			local lift = random:NextNumber(0.35, 1.5)
			self:_billow(origin + Vector3.yAxis * 12, (out + Vector3.yAxis * lift).Unit * random:NextNumber(70, 150), 13, random:NextNumber(17, 31), random:NextNumber(2, 2.9), random:NextNumber(0, 0.18))
		else
			self:_billow(origin + out * random:NextNumber(0, 9) + Vector3.yAxis * 16, Vector3.yAxis * random:NextNumber(120, 330) + out * random:NextNumber(5, 34), 20, random:NextNumber(12, 22), random:NextNumber(1.8, 2.8), random:NextNumber(0.02, 0.3))
		end
	end
end

--------------------------------------------------------------------------------
-- Secondary explosions
--------------------------------------------------------------------------------

function EnergyBurst:Blast(position: Vector3, size: number, delay: number?)
	table.insert(self._blasts, { Position = position, Size = size, Left = delay or 0 })
end

function EnergyBurst:_explode(position: Vector3, size: number)
	local random, gradient = self._stage.Random, Toolkit.Gradient
	self:_flash(position, "Glow", gradient(Palette.White, Palette.Orange), size * 2.1, 0.3, 7)
	self:_flash(position, "Burst", gradient(Palette.Orange, Palette.Scarlet), size * 2.4, 0.7, 5)
	self._shockwaves:Blast(position, size, random)
	sparks(self._stage.Folder, position, size * 1.1, 34, 180)
	local count = if Toolkit.Quality.Billows >= 30 then 4 else 2
	for index = 1, count do
		local way = Vector3.new(random:NextNumber(-1, 1), random:NextNumber(-0.2, 1), random:NextNumber(-1, 1))
		self:_billow(position, way.Unit * size * random:NextNumber(1, 2.2), size * 0.25, size * random:NextNumber(0.26, 0.46), random:NextNumber(1, 1.6), index * 0.03)
	end
end

function EnergyBurst:_stepBlasts(dt: number)
	for index = #self._blasts, 1, -1 do
		local blast = self._blasts[index]
		blast.Left -= dt
		if blast.Left <= 0 then
			table.remove(self._blasts, index)
			self:_explode(blast.Position, blast.Size)
			if self.OnBlast then
				self.OnBlast(blast.Position, blast.Size)
			end
		end
	end
end

function EnergyBurst:Step(dt: number, eye: Vector3, moon)
	self:_stepSpear(dt, moon)
	self:_stepBlasts(dt)
	self:_stepFlashes(dt, eye)
	self:_stepBillows(dt, eye)
end

function EnergyBurst:Destroy()
	if self._spear then
		self._spear.Core:Release()
		self._spear.Sheath:Release()
		self._spear.Mark:Release()
		self._spear = nil
	end
	for _, billow in self._billows do
		if billow.Piece then
			billow.Piece:Release()
		end
	end
	for _, flash in self._flashes do
		if flash.Quad then
			flash.Quad:Release()
		end
	end
	table.clear(self._billows)
	table.clear(self._flashes)
	table.clear(self._blasts)
end

return EnergyBurst
