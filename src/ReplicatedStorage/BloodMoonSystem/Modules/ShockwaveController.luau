--[[
	ShockwaveController
	All expanding waves of the ability. Every wave has its own shape, size, speed, tilt, colour and
	fading, so that a blast reads as several events and not as one growing ring.

	Shapes: "Shock"  flat ring with a hot front            "Ring"  thin line of light
	        "Tide"   standing wave of blood with a crest   "Shell" transparent ball that bends light
	        "Ripple" flat painted rays that race outwards
]]

local Config = require(script.Parent.Config)
local Toolkit = require(script.Parent.VFXController.Toolkit)

local Palette = Config.Palette
local Range, Ease, Lerp = Toolkit.Range, Toolkit.Ease, Toolkit.Lerp

local ShockwaveController = {}
ShockwaveController.__index = ShockwaveController

function ShockwaveController.new(folder: Instance)
	return setmetatable({ _folder = folder, _waves = {} }, ShockwaveController)
end

--[[
	wave = {
		Shape, Center (CFrame, the wave lies in its XZ plane), From, To (radius), Time (seconds),
		Color, Opacity (1), Delay (0), Style ("Quint"), Height (studs, only Tide),
		Fade (1.5: exponent of the fading), Rise (studs the centre climbs), Spin (radians),
	}
]]
function ShockwaveController:Add(wave)
	wave.Age = -(wave.Delay or 0)
	table.insert(self._waves, wave)
end

function ShockwaveController:_start(wave)
	local color = wave.Color or Palette.Scarlet
	if wave.Shape == "Ripple" then
		wave.Piece = Toolkit.Quad(self._folder, "Burst", Toolkit.Gradient(color), 3)
	elseif wave.Shape == "Tide" then
		wave.Piece = Toolkit.Piece("Tide", self._folder, wave.Color) -- painted, usually not tinted
	else
		wave.Piece = Toolkit.Piece(wave.Shape, self._folder, color)
	end
end

function ShockwaveController:Step(dt: number, eye: Vector3)
	for index = #self._waves, 1, -1 do
		local wave = self._waves[index]
		wave.Age += dt
		if wave.Age < 0 then
			continue
		end
		local alpha = wave.Age / wave.Time
		if alpha >= 1 then
			if wave.Piece then
				wave.Piece:Release()
			end
			table.remove(self._waves, index)
			continue
		end
		if not wave.Piece then
			self:_start(wave)
		end
		local radius = Lerp(wave.From, wave.To, Ease(alpha, wave.Style or "Quint", "Out"))
		local opacity = (wave.Opacity or 1) * (1 - alpha) ^ (wave.Fade or 1.5) * math.min(alpha * 14, 1)
		local centre = wave.Center
		if wave.Rise or wave.Spin then
			centre = (centre + Vector3.yAxis * (wave.Rise or 0) * alpha) * CFrame.Angles(0, (wave.Spin or 0) * alpha, 0)
		end
		if wave.Shape == "Tide" then
			local height = wave.Height * Ease(alpha * 3, "Quad", "Out") * (1 - alpha * 0.55)
			wave.Piece:Place(centre, Vector3.new(radius, height, radius))
			-- A wall that passes the camera would cover the whole picture
			local gap = math.abs((eye - centre.Position).Magnitude - radius)
			opacity *= Range(gap, 4, 60)
		elseif wave.Shape == "Shell" then
			wave.Piece:Place(centre, radius)
			opacity *= Range(math.abs((eye - centre.Position).Magnitude - radius), 2, 40)
		else
			wave.Piece:Place(centre, radius)
		end
		wave.Piece:SetOpacity(opacity)
	end
end

function ShockwaveController:HasWaves(): boolean
	return #self._waves > 0
end

--------------------------------------------------------------------------------
-- Sets
--------------------------------------------------------------------------------

-- The palm hits the ground.
function ShockwaveController:Slam(position: Vector3)
	local ground = CFrame.new(position + Vector3.yAxis * 0.35)
	self:Add({ Shape = "Shock", Center = ground, From = 1, To = 62, Time = 0.9, Color = Palette.Scarlet })
	self:Add({ Shape = "Ring", Center = ground, From = 1, To = 120, Time = 1.5, Delay = 0.08, Color = Palette.Orange, Style = "Cubic" })
	self:Add({ Shape = "Shock", Center = ground, From = 1, To = 230, Time = 1.9, Delay = 0.2, Color = Palette.Blood, Style = "Quad", Opacity = 0.8 })
	self:Add({ Shape = "Tide", Center = ground, From = 2, To = 34, Time = 0.7, Height = 7, Opacity = 0.85 })
	self:Add({ Shape = "Ripple", Center = ground, From = 4, To = 46, Time = 0.6, Color = Palette.Scarlet })
end

-- Small rings while the caster gathers energy.
function ShockwaveController:Pulse(position: Vector3, radius: number)
	local ground = CFrame.new(position + Vector3.yAxis * 0.3)
	self:Add({ Shape = "Ring", Center = ground, From = 1, To = radius, Time = 1.1, Color = Palette.Scarlet, Style = "Cubic", Opacity = 0.8 })
end

-- The main explosion: ten waves on different planes, with different speeds.
function ShockwaveController:Detonate(position: Vector3)
	local ground = CFrame.new(position + Vector3.yAxis * 0.6)
	self:Add({ Shape = "Ripple", Center = ground, From = 20, To = 300, Time = 0.75, Color = Palette.White })
	self:Add({ Shape = "Ring", Center = ground, From = 6, To = 900, Time = 1.5, Color = Palette.White, Style = "Quad", Fade = 1 })
	self:Add({ Shape = "Shock", Center = ground + Vector3.yAxis, From = 8, To = 520, Time = 1.9, Color = Palette.Orange, Style = "Cubic" })
	self:Add({ Shape = "Tide", Center = ground, From = 10, To = 330, Time = 2.3, Height = 46, Style = "Quad", Fade = 1, Opacity = 0.9 })
	self:Add({ Shape = "Tide", Center = ground, From = 6, To = 170, Time = 2.1, Delay = 0.32, Height = 74, Style = "Cubic", Opacity = 0.7 })
	self:Add({ Shape = "Shock", Center = ground + Vector3.yAxis * 2, From = 6, To = 760, Time = 2.8, Delay = 0.45, Color = Palette.Scarlet, Style = "Quad" })
	-- Rings that leave the ground: tilted, rising, vertical
	self:Add({ Shape = "Ring", Center = ground * CFrame.Angles(0.42, 0.3, 0), From = 10, To = 420, Time = 1.7, Delay = 0.06, Color = Palette.Orange })
	self:Add({ Shape = "Ring", Center = ground * CFrame.Angles(-0.6, 1.1, 0.35), From = 10, To = 360, Time = 1.9, Delay = 0.16, Color = Palette.Scarlet })
	self:Add({ Shape = "Shock", Center = ground + Vector3.yAxis * 90, From = 12, To = 300, Time = 2.2, Delay = 0.28, Color = Palette.Scarlet, Rise = 90, Opacity = 0.8 })
	self:Add({ Shape = "Ring", Center = ground + Vector3.yAxis * 190, From = 10, To = 460, Time = 2.4, Delay = 0.5, Color = Palette.Orange, Rise = 60, Opacity = 0.7 })
	-- Bubbles of bent light
	self:Add({ Shape = "Shell", Center = ground, From = 10, To = 250, Time = 1.5, Color = Palette.Scarlet, Style = "Cubic", Opacity = 0.7 })
	self:Add({ Shape = "Shell", Center = ground, From = 6, To = 440, Time = 2.4, Delay = 0.25, Color = Palette.Orange, Style = "Quad", Opacity = 0.5 })
end

-- The energy that is left keeps running out over the land: huge, slow rings, one after another,
-- on the ground and leaning in the sky.
function ShockwaveController:Expand(position: Vector3)
	local ground = CFrame.new(position + Vector3.yAxis * 1.5)
	for index = 0, 3 do
		self:Add({
			Shape = "Shock", Center = ground, From = 20, To = 620 + 90 * index, Time = 1.9, Delay = index * 0.34, Style = "Sine", Fade = 1,
			Color = if index % 2 == 0 then Palette.Orange else Palette.Scarlet,
		})
		self:Add({ Shape = "Ring", Center = ground, From = 26, To = 660 + 90 * index, Time = 1.9, Delay = index * 0.34, Color = Palette.White, Style = "Sine", Fade = 1.2 })
	end
	self:Add({ Shape = "Tide", Center = ground, From = 30, To = 420, Time = 1.8, Delay = 0.1, Height = 34, Style = "Sine", Fade = 1, Opacity = 0.8 })
	for index, lean in { CFrame.Angles(0.3, 0, 0.2), CFrame.Angles(-0.35, 0.8, 0.25), CFrame.Angles(0.15, 2, -0.45) } do
		self:Add({
			Shape = "Ring", Center = (ground + Vector3.yAxis * (60 + 45 * index)) * lean, From = 30, To = 380 + 110 * index, Time = 1.9, Delay = 0.12 + index * 0.2,
			Color = if index == 2 then Palette.Scarlet else Palette.Orange, Style = "Quad", Rise = 40, Fade = 1.2,
		})
	end
	self:Add({ Shape = "Shell", Center = ground, From = 40, To = 520, Time = 2, Delay = 0.2, Color = Palette.Scarlet, Style = "Sine", Opacity = 0.5 })
end

-- Secondary explosion with the radius `size`.
function ShockwaveController:Blast(position: Vector3, size: number, random: Random)
	local tilt = CFrame.Angles(random:NextNumber(-0.7, 0.7), random:NextNumber(0, 6), random:NextNumber(-0.7, 0.7))
	self:Add({ Shape = "Ring", Center = CFrame.new(position) * tilt, From = size * 0.2, To = size * 2.6, Time = 1, Color = Palette.Orange })
	self:Add({ Shape = "Shock", Center = CFrame.new(position), From = size * 0.2, To = size * 1.9, Time = 1.2, Delay = 0.05, Color = Palette.Scarlet, Opacity = 0.8 })
end

function ShockwaveController:Destroy()
	for _, wave in self._waves do
		if wave.Piece then
			wave.Piece:Release()
		end
	end
	table.clear(self._waves)
end

return ShockwaveController
