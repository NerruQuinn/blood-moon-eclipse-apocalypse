--!native
--!optimize 2
--[[
	Painters
	Procedural textures. A painter returns the opacity at x, y in -1..1, or opacity, red, green,
	blue (0..1) for coloured pictures. Beams run along the vertical axis of the picture, so a
	painter for a Beam uses y as the way along the beam and x as the way across it.
]]

local exp, sin, cos, abs, sqrt, atan2, noise, floor, max, min =
	math.exp, math.sin, math.cos, math.abs, math.sqrt, math.atan2, math.noise, math.floor, math.max, math.min
local TAU = math.pi * 2

local function line(distance: number, width: number): number
	local ratio = distance / width
	return if ratio > 4 or ratio < -4 then 0 else exp(-ratio * ratio)
end

local function hash(value: number): number
	local scrambled = sin(value * 127.1 + 311.7) * 43758.5453
	return scrambled - floor(scrambled)
end

local function smooth(value: number, from: number, to: number): number
	local t = math.clamp((value - from) / (to - from), 0, 1)
	return t * t * (3 - 2 * t)
end

-- Distance from a point to a line segment.
local function segment(x: number, y: number, ax: number, ay: number, bx: number, by: number): number
	local dx, dy = bx - ax, by - ay
	local t = math.clamp(((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy), 0, 1)
	local ex, ey = x - ax - dx * t, y - ay - dy * t
	return sqrt(ex * ex + ey * ey)
end

local Painters = {}

--------------------------------------------------------------------------------
-- Particles
--------------------------------------------------------------------------------

function Painters.Glow(x: number, y: number)
	local r = sqrt(x * x + y * y)
	return (exp(-r * r * 9) * 0.75 + exp(-r * r * 40) * 0.6) * min(1, max(0, 1 - r) * 3)
end

function Painters.Spark(x: number, y: number)
	return exp(-x * x * 60) * max(0, 1 - y * y) ^ 1.5
end

-- Torn piece of ash: an irregular flake with a hot edge.
function Painters.Ash(x: number, y: number)
	local r = sqrt(x * x + y * y)
	local edge = 0.55 + noise(x * 1.7 + 4, y * 1.7, 2.1) * 0.7
	return smooth(edge - r, 0, 0.12) * (0.35 + 0.65 * line(edge - r - 0.08, 0.1))
end

function Painters.Smoke(x: number, y: number)
	local r = sqrt(x * x + y * y)
	if r > 1 then
		return 0
	end
	local wx = x + noise(x * 1.6, y * 1.6, 7.7) * 0.5
	local wy = y + noise(x * 1.6, y * 1.6, 3.1) * 0.5
	local cloud = noise(wx * 2.2, wy * 2.2, 4.2) + noise(wx * 5, wy * 5, 9.1) * 0.5 + noise(wx * 10, wy * 10, 1.7) * 0.25
	return math.clamp((1 - r * r) * (0.48 + cloud * 1.2), 0, 1) * (1 - r) ^ 0.6 * 0.85
end

function Painters.Burst(x: number, y: number)
	local r = sqrt(x * x + y * y)
	if r > 1 then
		return 0
	end
	local angle = atan2(y, x)
	local rays = noise(cos(angle) * 5.5 + 3, sin(angle) * 5.5, 0.5) + 0.5
	local fine = noise(cos(angle) * 17, sin(angle) * 17 + 7, 2.5) + 0.5
	local reach = math.clamp(rays * 0.8 + fine * 0.45, 0.05, 1)
	return max(0, 1 - r / reach) ^ 1.25 + exp(-r * r * 22)
end

function Painters.Stars(x: number, y: number)
	local cells = 22
	local u, v = (x + 1) / 2 * cells, (y + 1) / 2 * cells
	local column, row = floor(u), floor(v)
	local id = row * 61 + column
	if hash(id) > 0.4 then
		return 0
	end
	u -= column + 0.25 + 0.5 * hash(id + 0.3)
	v -= row + 0.25 + 0.5 * hash(id + 0.6)
	local size = 0.045 + 0.1 * hash(id + 0.9) ^ 5
	local edge = min(1, (1 - max(abs(x), abs(y))) * 6)
	return exp(-(u * u + v * v) / (size * size)) * (0.3 + 0.7 * hash(id + 0.45)) * edge
end

--------------------------------------------------------------------------------
-- Moon and eclipse
--------------------------------------------------------------------------------

local CRATERS = {}
for index = 1, 34 do
	local pitch, yaw = math.acos(1 - 1.55 * hash(index + 0.13)), hash(index + 0.57) * TAU
	table.insert(CRATERS, {
		sin(pitch) * cos(yaw), sin(pitch) * sin(yaw), cos(pitch),
		0.035 + 0.15 * hash(index + 0.71) ^ 2.4,
	})
end

local RAMP = {
	{ 0.045, 0.0, 0.012 }, { 0.2, 0.004, 0.03 }, { 0.47, 0.012, 0.055 }, { 0.8, 0.045, 0.1 }, { 1, 0.2, 0.17 },
}

-- The surface: dark seas, craters and bright highlands, wrapped around a ball, with a burning rim.
function Painters.Moon(x: number, y: number)
	local r = sqrt(x * x + y * y)
	if r > 1 then
		return 0, 1, 0.1, 0.2
	end
	local z = sqrt(1 - r * r)
	-- Warped noise gives the seas their torn, liquid shores
	local wx = noise(x * 1.9 + 11, y * 1.9, z * 1.9) * 0.9
	local wy = noise(x * 1.9, y * 1.9 + 23, z * 1.9) * 0.9
	local seas = noise(x * 1.5 + wx, y * 1.5 + wy, z * 1.5 + 3)
	local veins = 1 - abs(noise(x * 3.4 + wx * 2, y * 3.4 + wy * 2, z * 3.4 + 8)) * 3.2
	local grain = noise(x * 9, y * 9, z * 9) * 0.5 + noise(x * 21, y * 21, z * 21) * 0.3
	local value = 0.36 + seas * 0.85 + grain * 0.3 + max(0, veins) ^ 3 * 0.2
	for _, crater in CRATERS do
		local dot = x * crater[1] + y * crater[2] + z * crater[3]
		local size = crater[4]
		if dot > 1 - size * size * 1.6 then
			local distance = sqrt(max(0, 2 - 2 * dot)) / size
			value += 0.26 * line(distance - 1, 0.2) - 0.16 * smooth(1 - distance, 0, 0.35)
		end
	end
	value *= 0.62 + 0.38 * z
	local position = math.clamp(value, 0, 0.999) * (#RAMP - 1)
	local step = floor(position)
	local a, b, t = RAMP[step + 1], RAMP[step + 2], position - step
	local rim = (1 - z) ^ 3.2 * (0.8 + 0.5 * noise(x * 3, y * 3, 5))
	local red = a[1] + (b[1] - a[1]) * t + rim * 1.1
	local green = a[2] + (b[2] - a[2]) * t + rim * 0.3
	local blue = a[3] + (b[3] - a[3]) * t + rim * 0.36
	return smooth(1 - r, 0, 0.012), red, green, blue
end

-- Plain disc: the body that darkens the moon.
function Painters.Disc(x: number, y: number)
	return smooth(1 - sqrt(x * x + y * y), 0, 0.014)
end

-- Molten cracks that glow through the crust. Drawn over the moon, turning slowly.
function Painters.Veins(x: number, y: number)
	local r = sqrt(x * x + y * y)
	if r > 0.99 then
		return 0
	end
	local z = sqrt(1 - r * r)
	local wx = noise(x * 2.6 + 5, y * 2.6, z * 2.6) * 1.1
	local first = 1 - abs(noise(x * 2.1 + wx, y * 2.1, z * 2.1 + 1)) * 9
	local second = 1 - abs(noise(x * 4.7, y * 4.7 + wx, z * 4.7 + 6)) * 8
	local mask = math.clamp(0.4 + noise(x * 1.3, y * 1.3, 9) * 1.8, 0, 1)
	return (max(0, first) ^ 2 + max(0, second) ^ 2 * 0.5) * mask * (1 - r * r) ^ 0.5
end

-- Light that spills over the edge of a disc with the radius 0.5.
function Painters.Halo(x: number, y: number)
	local r = sqrt(x * x + y * y)
	if r > 1 then
		return 0
	end
	local outside = r - 0.495
	local fade = (1 - r) / 0.505
	if outside > 0 then
		return (0.75 * exp(-outside * 26) + 0.5 * exp(-outside * 7.5)) * min(1, fade * 1.6)
	end
	return 0.75 * exp(outside * 60)
end

-- Ragged flames around a disc with the radius 0.4.
function Painters.Corona(x: number, y: number)
	local r = sqrt(x * x + y * y)
	if r > 1 or r < 0.36 then
		return 0
	end
	local angle = atan2(y, x)
	local c, s = cos(angle), sin(angle)
	local swirl = (r - 0.4) * 2.2
	local cs, sn = cos(angle + swirl), sin(angle + swirl)
	local long = max(0, noise(cs * 2.6, sn * 2.6, 1.4) + 0.32) * 0.75
	local fine = max(0, noise(c * 11, s * 11, r * 2.2) + 0.35)
	local reach = 0.05 + long * 0.55
	local flame = if r > 0.4 then exp(-(r - 0.4) / reach * 1.5) * (0.35 + fine) else exp(-((0.4 - r) / 0.012) ^ 2)
	return flame * min(1, (1 - r) * 4)
end

-- Eleven moons in all their phases, between two thin rims.
function Painters.PhaseRing(x: number, y: number)
	local r = sqrt(x * x + y * y)
	if r > 0.995 or r < 0.7 then
		return 0
	end
	local value = line(r - 0.975, 0.006) + 0.6 * line(r - 0.735, 0.005) + 0.4 * line(r - 0.955, 0.004)
	local count = 22
	local turn = (atan2(y, x) / TAU) % 1 * count
	local cell = floor(turn)
	local u, v = (turn - cell - 0.5) / count * TAU * 0.845, r - 0.845
	if cell % 2 == 0 then
		local size = 0.075
		local d = sqrt(u * u + v * v)
		local phase = cell / count * 2 - 1 -- -1 .. 1: new, full, new
		local shadow = sqrt((u - phase * size * 2) ^ 2 + v * v)
		value += line(d - size, 0.006) * 0.8
		if d < size then
			value += smooth(shadow - size, -0.006, 0.006) * 0.75 + 0.06
		end
	else
		-- A small lozenge between two moons
		value += smooth(0.03 - (abs(u) * 1.5 + abs(v) * 0.75), 0, 0.012) * 0.8
	end
	return value
end

-- Crown of thorns: long and short spikes that point outwards.
function Painters.ThornRing(x: number, y: number)
	local r = sqrt(x * x + y * y)
	if r > 1 or r < 0.55 then
		return 0
	end
	local count = 36
	local turn = (atan2(y, x) / TAU) % 1 * count
	local cell = floor(turn)
	local u = abs(turn - cell - 0.5) * 2 -- 0 in the middle of a spike
	local long = if cell % 3 == 0 then 0.36 elseif cell % 3 == 1 then 0.17 else 0.24
	local along = (r - 0.62) / long
	local value = line(r - 0.6, 0.012) + 0.5 * line(r - 0.57, 0.005)
	if along > 0 and along < 1 then
		local width = (1 - along) ^ 1.5 * 0.62
		value += smooth(width - u, 0, 0.12) * (0.28 + 0.5 * line(width - u - 0.06, 0.1)) + line(width - u, 0.07) * 0.5
	end
	return value
end

-- Rose window: lancets, trefoils and invented letters between bold rims.
function Painters.RuneRing(x: number, y: number)
	local r = sqrt(x * x + y * y)
	if r > 0.995 or r < 0.6 then
		return 0
	end
	local value = line(r - 0.98, 0.008) + 0.6 * line(r - 0.955, 0.004) + 0.8 * line(r - 0.63, 0.006)
	local count = 30
	local turn = (atan2(y, x) / TAU) % 1 * count
	local cell = floor(turn)
	local u, v = (turn - cell - 0.5) * 2, (r - 0.65) / 0.29 -- u -1..1, v 0..1
	if v < 0 or v > 1 then
		return value
	end
	if cell % 2 == 0 then
		-- Pointed arch
		local spring = 0.52
		local half = 0.7
		local wall
		if v < spring then
			wall = half - abs(u)
		else
			local rise = (v - spring) / (0.94 - spring)
			wall = half * sqrt(max(0, 1 - rise ^ 1.7)) - abs(u)
			if rise > 1 then
				wall = -1
			end
		end
		value += line(wall, 0.09) * 0.9 + (if wall > 0 then 0.1 + 0.22 * line(u, 0.07) else 0)
	else
		local bits = floor(hash(cell + 3) * 63) + 1
		local strokes = 0
		if v > 0.14 and v < 0.86 and abs(u) < 0.62 then
			strokes += line(u, 0.1)
			if bit32.btest(bits, 1) then strokes += line(v - 0.24 - abs(u) * 0.2, 0.03) end
			if bit32.btest(bits, 2) then strokes += line(v - 0.42 + abs(u) * 0.2, 0.03) end
			if bit32.btest(bits, 4) then strokes += line(v - 0.6 - u * 0.16, 0.03) end
			if bit32.btest(bits, 8) then strokes += line(v - 0.76 + u * 0.16, 0.03) end
			if bit32.btest(bits, 16) then strokes += line(sqrt((u * 0.24) ^ 2 + (v - 0.5) ^ 2) - 0.1, 0.022) end
		end
		value += min(1, strokes) * 0.85
	end
	return value
end

-- The great seal: a seven-pointed star of long blades, crescents and an empty heart.
function Painters.Sigil(x: number, y: number)
	local r = sqrt(x * x + y * y)
	if r > 0.995 then
		return 0
	end
	local value = line(r - 0.975, 0.007) + 0.55 * line(r - 0.945, 0.003) + 0.7 * line(r - 0.6, 0.004)
	local angle = atan2(x, y)
	-- Star {7/3}: every corner is joined to the third next one
	local star = 1
	for corner = 0, 6 do
		local a, b = corner / 7 * TAU, (corner + 3) / 7 * TAU
		local d = segment(x, y, sin(a) * 0.93, cos(a) * 0.93, sin(b) * 0.93, cos(b) * 0.93)
		star = min(star, d)
	end
	value += line(star, 0.0055) + 0.2 * exp(-star * 55)
	-- A crescent in each gap
	local cell = (angle / TAU * 7) % 1 - 0.5
	local u, v = cell / 7 * TAU * 0.78, r - 0.78
	local outer, inner = sqrt(u * u + v * v), sqrt(u * u + (v - 0.035) ^ 2)
	if outer < 0.075 and inner > 0.062 then
		value += 0.8
	end
	value += line(sqrt(u * u + (v - 0.022) ^ 2), 0.012) * 0.8
	-- Ticks
	local tick = (angle / TAU * 84) % 1 - 0.5
	if r > 0.945 and r < 0.975 then
		value += line(tick, 0.1) * 0.8
	elseif r > 0.56 and r < 0.6 then
		value += line(tick, 0.16) * 0.45
	end
	value += line(r - 0.27, 0.007) + 0.5 * line(r - 0.245, 0.003)
	return value + 0.1 * exp(-(r - 0.27) ^ 2 * 40)
end

--------------------------------------------------------------------------------
-- Beams
--------------------------------------------------------------------------------

-- Curtain of light. The lower hem (x = 1) is bright and torn, rays fade upwards.
function Painters.Veil(x: number, y: number)
	local along = (y + 1) * math.pi
	local c, s = cos(along), sin(along) -- tiles along its length
	local hem = 0.1 + 0.16 * (noise(c * 1.7, s * 1.7, 2) + 0.5) + 0.07 * noise(c * 8, s * 8, 5)
	local up = (1 - x) / 2 - hem
	if up < -0.03 then
		return 0
	end
	local rays = 0.42 + 0.9 * max(-0.3, noise(c * 9, s * 9, 0.4)) + 0.45 * noise(c * 27, s * 27, up * 1.5)
	local body = exp(-max(up, 0) * 3.1) * math.clamp(rays, 0.05, 1.2)
	return (body + 0.5 * line(up - 0.012, 0.022)) * smooth(up, -0.03, 0.012) * min(1, (1 + x) * 3)
end

-- Liquid light: tendrils that split, thicken into drops and run along the beam. Tiles.
function Painters.Flow(x: number, y: number)
	local along = (y + 1) * math.pi
	local c, s = cos(along), sin(along)
	local total = 0
	for strand = 1, 5 do
		local seed = hash(strand)
		local centre = (seed - 0.5) * 1.1 + 0.3 * sin(along * (1 + strand % 2) + seed * 9) + 0.12 * sin(along * 3 + seed * 20)
		local swell = 0.5 + noise(c * 1.4 + strand * 3, s * 1.4, 2)
		local width = 0.03 + 0.13 * max(0, swell) ^ 2
		total += line(x - centre, width) * (0.45 + 0.6 * max(0, swell))
	end
	return total * (1 - x * x)
end

-- Soft shaft with finer rays inside.
function Painters.Ray(x: number, _y: number)
	local fine = 0.7 + 0.8 * noise(x * 5.3, 1.7, 0.2) + 0.4 * noise(x * 14, 4.1, 0.2)
	return exp(-x * x * 5) * max(0, fine) * (1 - x * x)
end

-- Core of a pillar: white heart, thin sheaths, soft body.
function Painters.Core(x: number, y: number)
	local along = (y + 1) * math.pi
	local side = line(abs(x) - 0.52 - 0.05 * sin(along * 2), 0.04) * 0.5
	return (exp(-x * x * 7) * 0.4 + line(x, 0.13) + side) * (1 - x * x)
end

-- Lightning.
function Painters.Bolt(x: number, _y: number)
	return (line(x, 0.1) + 0.35 * exp(-x * x * 9)) * (1 - x * x)
end

-- Split in the ground: a jagged hot line with side cracks. Not tiled.
function Painters.Crack(x: number, y: number)
	local centre = 0.24 * noise(y * 2.2, 3.3, 0.7) * 2 + 0.1 * noise(y * 9, 1.1, 0.7) * 2
	local taper = (1 - ((y + 1) / 2) ^ 1.6)
	local width = 0.015 + 0.075 * taper * (0.6 + noise(y * 7, 8.2, 0.4))
	local value = line(x - centre, max(width, 0.01)) * 1.1 + 0.3 * exp(-abs(x - centre) * 7) * taper
	for branch = 1, 5 do
		local start = -0.85 + branch * 0.3
		local reach = (y - start) / 0.42
		if reach > 0 and reach < 1 then
			local side = if branch % 2 == 0 then 1 else -1
			local way = centre + side * reach * (0.55 + 0.2 * hash(branch)) + 0.05 * noise(y * 14, branch, 0.3)
			value += line(x - way, 0.03 * (1 - reach) + 0.008) * 0.8 * (1 - reach)
		end
	end
	return value * smooth(1 - abs(x), 0, 0.12)
end

return Painters
