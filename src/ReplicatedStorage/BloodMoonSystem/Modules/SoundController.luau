--[[
	SoundController
	The sound of one cast. Everything is layered from sounds that ship with every Roblox client:
	rushing air, looped and bent in pitch; an explosion that is slowed down, sped up, distorted and
	echoed; a splash; and one pure tone, stacked with the partials of a church bell.

	To use your own sounds, replace the ids below.
]]

local TweenService = game:GetService("TweenService")

local Config = require(script.Parent.Config)

local SoundController = {}
SoundController.__index = SoundController

local AIR = "rbxasset://sounds/action_falling.ogg"
local BLAST = "rbxasset://sounds/impact_explosion_03.mp3"
local WATER = "rbxasset://sounds/impact_water.mp3"
local TONE = "rbxasset://sounds/volume_slider.ogg" -- 393 Hz

type Layer = {
	Id: string?, -- default BLAST
	Speed: number, -- playback speed: low is big and far, high is a sharp crack
	Volume: number,
	Delay: number?,
	Low: number?, -- equalizer, dB
	High: number?,
	Reverb: number?, -- decay time in seconds
	Distortion: number?,
}

-- Hum, prime, minor third, fifth, octave: the partials of a church bell, prime at `speed`.
local function bell(speed: number, volume: number, delay: number?): { Layer }
	local layers = {}
	for _, partial in { { 0.5, 1 }, { 1, 0.9 }, { 1.2, 0.7 }, { 1.5, 0.35 }, { 2, 0.55 }, { 2.7, 0.2 } } do
		table.insert(layers, {
			Id = TONE, Speed = speed * partial[1], Volume = volume * partial[2], Delay = delay, Low = 3, High = 0, Reverb = 7,
		})
	end
	table.insert(layers, { Speed = 2.6, Volume = volume * 0.12, Delay = delay, High = -4, Reverb = 5 }) -- the clapper
	return layers
end

local function join(...: { Layer }): { Layer }
	local all = {}
	for _, list in { ... } do
		table.move(list, 1, #list, #all + 1, all)
	end
	return all
end

local EVENTS: { [string]: { Layer } } = {
	-- Far below hearing: the sky opens
	Omen = {
		{ Speed = 0.22, Volume = 1.4, Low = 9, High = -30, Reverb = 9 },
	},
	MoonRise = join(bell(0.3, 1.5), {
		{ Speed = 0.3, Volume = 1.2, Low = 8, High = -24, Reverb = 8 },
	}),
	Toll = bell(0.3, 1.7),
	Catch = {
		{ Id = WATER, Speed = 1.7, Volume = 0.8, High = 4, Reverb = 5 },
		{ Id = TONE, Speed = 1.9, Volume = 0.5, Reverb = 6 },
	},
	Slam = {
		{ Speed = 1.25, Volume = 1.3, High = 3, Distortion = 0.2 },
		{ Speed = 0.6, Volume = 1.8, Low = 8, High = -8, Reverb = 4 },
		{ Speed = 0.33, Volume = 1.6, Low = 9, High = -20, Reverb = 7, Delay = 0.05 },
	},
	-- Stone grinding against stone
	Rise = {
		{ Speed = 0.42, Volume = 1.5, Low = 6, High = -16, Reverb = 5 },
		{ Speed = 0.55, Volume = 1, Low = 4, High = -14, Reverb = 5, Delay = 0.28 },
		{ Speed = 0.36, Volume = 1.3, Low = 8, High = -18, Reverb = 6, Delay = 0.6 },
	},
	Gate = {
		{ Speed = 0.8, Volume = 1, Low = 4, High = -6, Reverb = 5 },
		{ Speed = 0.3, Volume = 1.8, Low = 10, High = -22, Reverb = 8 },
	},
	Eclipse = join(bell(0.2, 1.9), {
		{ Speed = 0.26, Volume = 2, Low = 10, High = -24, Reverb = 9 },
	}),
	Bolt = {
		{ Speed = 2.3, Volume = 0.55, High = 4, Reverb = 4 },
		{ Speed = 0.9, Volume = 0.45, Low = 3, High = -8, Reverb = 5, Delay = 0.05 },
	},
	Blast = {
		{ Speed = 0.8, Volume = 0.9, Low = 3, High = -6, Reverb = 4 },
	},
	-- A crack, the body, a sub that you feel, the great bell, and echoes that roll over the land
	Detonation = join({
		{ Speed = 1.15, Volume = 2.4, High = 5, Distortion = 0.45 },
		{ Speed = 0.72, Volume = 3, Low = 5, Distortion = 0.3, Reverb = 3 },
		{ Speed = 0.42, Volume = 3.6, Low = 10, High = -14, Reverb = 6 },
		{ Speed = 0.25, Volume = 3.8, Low = 10, High = -24, Delay = 0.05, Reverb = 9 },
		{ Speed = 0.6, Volume = 1.3, Low = 4, High = -10, Delay = 0.5, Reverb = 6 },
		{ Speed = 0.5, Volume = 1.1, Low = 5, High = -14, Delay = 1.1, Reverb = 7 },
		{ Speed = 0.34, Volume = 1.4, Low = 8, High = -18, Delay = 1.7, Reverb = 9 },
	}, bell(0.15, 1.6, 0.08)),
	Aftermath = bell(0.25, 0.9),
}

local function equalize(sound: Sound, low: number, middle: number, high: number)
	local equalizer = Instance.new("EqualizerSoundEffect")
	equalizer.LowGain, equalizer.MidGain, equalizer.HighGain = low, middle, high
	equalizer.Parent = sound
end

-- `parent` holds the emitters of this cast, `position` is where the caster stands.
function SoundController.new(parent: Instance, position: Vector3)
	local self = setmetatable({}, SoundController)
	self._enabled = Config.Sound.Enabled and Config.Sound.Volume > 0
	self._threads = {} :: { thread }
	if not self._enabled then
		return self
	end
	local anchor = Instance.new("Part")
	anchor.Name = "BloodMoonSound"
	anchor.Anchored = true
	anchor.CanCollide, anchor.CanQuery, anchor.CanTouch = false, false, false
	anchor.Transparency = 1
	anchor.Size = Vector3.one * 0.2
	anchor.Position = position
	anchor.Parent = parent
	self._anchor = anchor

	local air = self:_sound(AIR, 0, 0.3)
	air.Looped = true
	equalize(air, 8, 0, -10)
	air:Play()
	self._air = air
	return self
end

function SoundController:_sound(id: string, volume: number, speed: number): Sound
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = volume * Config.Sound.Volume
	sound.PlaybackSpeed = speed
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 300
	sound.RollOffMaxDistance = 3000
	sound.Parent = self._anchor
	return sound
end

-- Where the sound comes from.
function SoundController:SetPosition(position: Vector3)
	if self._anchor then
		self._anchor.Position = position
	end
end

-- Bends the rushing air towards a new volume and pitch within `duration` seconds.
function SoundController:Rush(volume: number, speed: number, duration: number)
	if self._air then
		TweenService:Create(self._air, TweenInfo.new(duration, Enum.EasingStyle.Sine, Enum.EasingDirection.In), {
			Volume = volume * Config.Sound.Volume, PlaybackSpeed = speed,
		}):Play()
	end
end

function SoundController:_layer(layer: Layer, volume: number, pitch: number)
	if not self._anchor or not self._anchor.Parent then
		return
	end
	local sound = self:_sound(layer.Id or BLAST, layer.Volume * volume, layer.Speed * pitch)
	equalize(sound, layer.Low or 0, 0, layer.High or 0)
	if layer.Distortion then
		local distortion = Instance.new("DistortionSoundEffect")
		distortion.Level = layer.Distortion
		distortion.Parent = sound
	end
	if layer.Reverb then
		local reverb = Instance.new("ReverbSoundEffect")
		reverb.DecayTime = layer.Reverb
		reverb.WetLevel, reverb.DryLevel = -4, 0
		reverb.Parent = sound
	end
	sound:Play()
end

function SoundController:Play(name: string, volume: number?, pitch: number?)
	if not self._enabled then
		return
	end
	for _, layer in EVENTS[name] do
		if layer.Delay then
			table.insert(self._threads, task.delay(layer.Delay, self._layer, self, layer, volume or 1, pitch or 1))
		else
			self:_layer(layer, volume or 1, pitch or 1)
		end
	end
end

-- Lets what is already sounding ring out for `tail` seconds, then removes everything.
function SoundController:Destroy(tail: number)
	if self._destroyed then
		return
	end
	self._destroyed = true
	if self._anchor then
		self:Rush(0, 0.2, 0.4)
		task.delay(tail, function()
			for _, thread in self._threads do
				if coroutine.status(thread) == "suspended" then
					task.cancel(thread)
				end
			end
			self._anchor:Destroy()
		end)
	end
end

return SoundController
