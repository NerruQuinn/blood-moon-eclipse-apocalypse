--[[
	GroundEnergy
	The ground answers the caster: a seal under their palm, runes that light up one after another
	along the processional way, cracks full of light, the great seal under the place of the strike,
	and the wounds that the explosion leaves.
]]

local Config = require(script.Parent.Parent.Config)
local Toolkit = require(script.Parent.Toolkit)

local Palette = Config.Palette
local timeline = Config.Timeline
local Range, Ease, Lerp = Toolkit.Range, Toolkit.Ease, Toolkit.Lerp

local GroundEnergy = {}
GroundEnergy.__index = GroundEnergy

local WAY = { 26, 50, 78, 108, 140, 172 } -- seals along the processional way

function GroundEnergy.new(stage)
	return setmetatable({ _stage = stage, _seals = {}, _cracks = {} }, GroundEnergy)
end

-- `seal`: Center, Radius, Texture, Color, Brightness, Start, Stop, Spin
function GroundEnergy:_seal(seal)
	seal.Quad = Toolkit.Quad(self._stage.Folder, seal.Texture, Toolkit.Gradient(seal.Color), seal.Brightness)
	seal.Quad:SetOpacity(0)
	table.insert(self._seals, seal)
end

local function crackAt(origin: Vector3, angle: number, radius: number): CFrame
	local out = Vector3.new(math.sin(angle), 0, math.cos(angle))
	return CFrame.lookAlong(origin + out * radius, out)
end

function GroundEnergy:_crack(cframe: CFrame, length: number, width: number, start: number, stop: number)
	local strip = Toolkit.Strip(self._stage.Folder, "Crack", Toolkit.Gradient(Palette.White, Palette.Orange, Palette.Scarlet, Palette.Blood), 3.6)
	strip:SetOpacity(0)
	table.insert(self._cracks, { Strip = strip, CFrame = cframe, Length = length, Width = width, Start = start, Stop = stop, Seed = #self._cracks * 1.9 })
end

-- The palm hits the ground.
function GroundEnergy:Slam()
	local ground = self._stage.Ground
	local now = timeline.Slam
	local random = self._stage.Random
	local lift = Vector3.yAxis
	self:_seal({ Center = ground + lift * 0.12, Radius = 13, Texture = "Sigil", Color = Palette.Scarlet, Brightness = 3, Start = now, Stop = timeline.Detonation, Spin = 0.05 })
	self:_seal({ Center = ground + lift * 0.16, Radius = 19, Texture = "RuneRing", Color = Palette.Orange, Brightness = 3, Start = now + 0.08, Stop = timeline.Detonation, Spin = -0.04 })
	self:_seal({ Center = ground + lift * 0.2, Radius = 27, Texture = "PhaseRing", Color = Palette.Scarlet, Brightness = 2.8, Start = now + 0.18, Stop = timeline.Detonation, Spin = 0.025 })
	self:_seal({ Center = ground + lift * 0.1, Radius = 95, Texture = "Glow", Color = Palette.Blood, Brightness = 0.9, Start = now, Stop = timeline.Detonation + 0.4, Spin = 0 })
	for index, ahead in WAY do
		self:_seal({
			Center = ground * CFrame.new(0, 0.14, -ahead), Radius = 9 + index, Texture = if index % 2 == 0 then "PhaseRing" else "RuneRing",
			Color = Palette.Scarlet:Lerp(Palette.Orange, 0.3), Brightness = 3.4, Start = now + 0.12 + index * 0.13, Stop = timeline.Detonation, Spin = if index % 2 == 0 then 0.06 else -0.06,
		})
		self:_seal({
			Center = ground * CFrame.new(0, 0.1, -ahead), Radius = 30, Texture = "Glow",
			Color = Palette.Blood, Brightness = 1.2, Start = now + 0.12 + index * 0.13, Stop = timeline.Detonation, Spin = 0,
		})
	end
	local count = Toolkit.Quality.Fissures
	for index = 1, count do
		local angle = index / count * math.pi * 2 + random:NextNumber(-0.2, 0.2)
		self:_crack(crackAt(ground.Position + lift * 0.22, angle, 2), random:NextNumber(30, 84), random:NextNumber(5, 11), now + 0.02, timeline.Detonation + 0.2)
	end
end

-- The great seal under the eclipse. `focus` may still move with the target.
function GroundEnergy:Mark(focus: Vector3)
	self.Focus = focus
	if self._marked then
		return
	end
	self._marked = true
	local function follow(height: number)
		return function()
			return CFrame.new(self.Focus + Vector3.yAxis * height)
		end
	end
	local start, stop = timeline.Eclipse, timeline.Detonation
	self:_seal({ Follow = follow(0.3), Radius = 56, Texture = "Sigil", Color = Palette.Scarlet, Brightness = 5, Start = start, Stop = stop, Spin = -0.03 })
	self:_seal({ Follow = follow(0.36), Radius = 74, Texture = "ThornRing", Color = Palette.Orange, Brightness = 4, Start = start + 0.15, Stop = stop, Spin = 0.05 })
	self:_seal({ Follow = follow(0.42), Radius = 100, Texture = "RuneRing", Color = Palette.Scarlet, Brightness = 3.6, Start = start + 0.3, Stop = stop, Spin = -0.02 })
end

-- Wounds of the explosion.
function GroundEnergy:Detonate(focus: Vector3)
	local random = self._stage.Random
	local count = Toolkit.Quality.Fissures
	local now = timeline.Detonation
	for index = 1, count do
		local angle = index / count * math.pi * 2 + random:NextNumber(-0.14, 0.14)
		self:_crack(crackAt(focus + Vector3.yAxis * 0.5, angle, 6), random:NextNumber(110, 290), random:NextNumber(18, 40), now + 0.03, timeline.Aftermath + random:NextNumber(-0.3, 0.8))
	end
	self:_seal({ Center = CFrame.new(focus + Vector3.yAxis * 0.4), Radius = 210, Texture = "Glow", Color = Palette.Scarlet, Brightness = 1.4, Start = now, Stop = timeline.Aftermath, Spin = 0 })
end

function GroundEnergy:Step(_dt: number, time: number)
	local cut = self._cut
	for index = #self._seals, 1, -1 do
		local seal = self._seals[index]
		local appear = Range(time, seal.Start, seal.Start + 0.35)
		local leave = Range(time, seal.Stop, seal.Stop + 0.7)
		if cut then
			leave = math.max(leave, Range(time, cut, cut + 0.3))
		end
		if leave >= 1 then
			seal.Quad:Release()
			table.remove(self._seals, index)
			continue
		end
		if appear > 0 then
			local centre = if seal.Follow then seal.Follow() else seal.Center
			local grow = Lerp(0.3, 1, Ease(appear, "Back", "Out")) * (1 + leave * 0.6)
			local spin = time * seal.Spin * math.pi * 2 + (1 - Ease(appear, "Cubic", "Out")) * 2
			seal.Quad:Place(centre * CFrame.Angles(0, spin, 0), seal.Radius * grow)
			local beat = 0.82 + 0.16 * math.sin(time * 5 + seal.Radius)
			seal.Quad:SetOpacity(math.min(appear * 2, 1) * (1 - leave) * beat)
		end
	end
	for index = #self._cracks, 1, -1 do
		local crack = self._cracks[index]
		local leave = Range(time, crack.Stop, crack.Stop + 0.9)
		if cut then
			leave = math.max(leave, Range(time, cut, cut + 0.3))
		end
		if leave >= 1 then
			crack.Strip:Release()
			table.remove(self._cracks, index)
			continue
		end
		local grow = Ease(Range(time, crack.Start, crack.Start + 0.3), "Quart", "Out")
		if grow > 0 then
			crack.Strip:Place(crack.CFrame, math.max(crack.Length * grow, 0.5), crack.Width)
			-- White-hot when it opens, then it only smoulders
			local heat = Lerp(1, 0.42, Range(time, crack.Start + 0.25, crack.Start + 1.6))
			crack.Strip:SetOpacity((1 - leave) * heat * (0.75 + 0.25 * math.sin(time * 7 + crack.Seed)))
		end
	end
end

-- Fades everything within a third of a second.
function GroundEnergy:Stop(time: number)
	self._cut = time
end

function GroundEnergy:Destroy()
	for _, seal in self._seals do
		seal.Quad:Release()
	end
	for _, crack in self._cracks do
		crack.Strip:Release()
	end
	table.clear(self._seals)
	table.clear(self._cracks)
end

return GroundEnergy
