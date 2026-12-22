--[[
	BloodCrystals
	Thorns of frozen blood that burst out of the ground in widening circles, lean away from the
	explosion and crumble during the aftermath.
]]

local Config = require(script.Parent.Parent.Config)
local Toolkit = require(script.Parent.Toolkit)

local Range, Ease, Lerp = Toolkit.Range, Toolkit.Ease, Toolkit.Lerp

local BloodCrystals = {}
BloodCrystals.__index = BloodCrystals

local CIRCLES = 6

function BloodCrystals.new(stage)
	return setmetatable({ _stage = stage, _crystals = {}, _age = 0 }, BloodCrystals)
end

-- `life` is the time until they start to crumble.
function BloodCrystals:Erupt(origin: Vector3, speed: number, life: number)
	local random = self._stage.Random
	local count = Toolkit.Quality.Crystals
	self._life = life
	for index = 1, count do
		local circle = (index - 1) % CIRCLES
		local radius = 20 + circle * 17 + circle * circle * 2.6
		local inCircle = math.ceil(count / CIRCLES)
		local angle = (math.floor((index - 1) / CIRCLES) + 0.5 * (circle % 2)) / inCircle * math.pi * 2 + random:NextNumber(-0.16, 0.16)
		radius += random:NextNumber(-5, 5)
		local out = Vector3.new(math.sin(angle), 0, math.cos(angle))
		-- Nothing may stand between the caster and the moon in the last shot
		local seen = self._stage.Ground:PointToObjectSpace(origin + out * radius)
		if math.abs(seen.X) < 30 and seen.Z > -46 then
			continue
		end
		local size = Lerp(13, 38, circle / (CIRCLES - 1)) * random:NextNumber(0.65, 1.35)
		local lean = random:NextNumber(0.35, 0.75)
		local up = (Vector3.yAxis + out * lean + Vector3.new(random:NextNumber(-0.2, 0.2), 0, random:NextNumber(-0.2, 0.2))).Unit
		local right = up:Cross(Vector3.new(out.Z, 0.01, -out.X)).Unit
		table.insert(self._crystals, {
			Base = CFrame.fromMatrix(origin + out * radius - up * 2, right, up) * CFrame.Angles(0, random:NextNumber(0, 6), 0),
			Size = Vector3.new(size * 0.17, size, size * 0.17),
			Start = radius / speed + random:NextNumber(0, 0.06),
			Crumble = random:NextNumber(0, 0.4),
		})
	end
end

function BloodCrystals:Step(dt: number, _time: number)
	if #self._crystals == 0 then
		return
	end
	self._age += dt
	local left = false
	for _, crystal in self._crystals do
		local age = self._age - crystal.Start
		if age < 0 then
			left = true
			continue
		end
		if crystal.Gone then
			continue
		end
		left = true
		if not crystal.Piece then
			crystal.Piece = Toolkit.Piece("Crystal", self._stage.Folder)
		end
		local grow = Ease(age / 0.2, "Back", "Out")
		local crumble = Range(self._age, self._life + crystal.Crumble, self._life + crystal.Crumble + 0.7)
		if crumble >= 1 then
			crystal.Piece:Release()
			crystal.Gone = true
			continue
		end
		local size = crystal.Size * Vector3.new(1, grow, 1) * (1 - Ease(crumble, "Quad", "In") * 0.9)
		crystal.Piece:Place(crystal.Base * CFrame.new(0, -crumble * 6, 0), size)
		-- White-hot when it appears, then it cools down
		local heat = Lerp(1, 0.62, Range(age, 0, 0.9))
		crystal.Piece:SetColor(Color3.new(heat, heat, heat))
	end
	if not left then
		table.clear(self._crystals)
	end
end

function BloodCrystals:Destroy()
	for _, crystal in self._crystals do
		if crystal.Piece and not crystal.Gone then
			crystal.Piece:Release()
		end
	end
	table.clear(self._crystals)
end

return BloodCrystals
