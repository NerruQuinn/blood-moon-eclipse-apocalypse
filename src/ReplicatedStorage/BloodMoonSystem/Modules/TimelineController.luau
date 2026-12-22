--[[
	TimelineController
	The single clock of a cast. Animation, moon, eclipse, architecture, blast, sound and camera
	never start by themselves: each registers cues here, and all of them read the same time.

	  timeline:At(time, callback)     runs once when the clock passes `time`
	  timeline:Gate(time, ready, max) stops the clock at `time` until ready() is true, or until
	                                  `max` seconds went by. Used to wait for the server's strike
	                                  position and for the marker of an uploaded animation.
	  timeline:Progress(from, to)     0..1 between two times
]]

local Config = require(script.Parent.Config)

local TimelineController = {}
TimelineController.__index = TimelineController

function TimelineController.new()
	return setmetatable({
		Time = 0,
		Holding = false, -- true while a gate keeps the clock still
		_cues = {},
		_gates = {},
		_order = 0,
	}, TimelineController)
end

function TimelineController:At(time: number, callback: () -> ())
	self._order += 1
	table.insert(self._cues, { Time = time, Order = self._order, Callback = callback })
	table.sort(self._cues, function(a, b)
		return if a.Time == b.Time then a.Order < b.Order else a.Time < b.Time
	end)
end

function TimelineController:Gate(time: number, ready: () -> boolean, longest: number)
	table.insert(self._gates, { Time = time, Ready = ready, Left = longest })
	table.sort(self._gates, function(a, b)
		return a.Time < b.Time
	end)
end

function TimelineController:Progress(from: number, to: number): number
	return math.clamp((self.Time - from) / (to - from), 0, 1)
end

-- Advances the clock by `dt` real seconds and runs every cue that was passed, in order.
-- Returns how far the clock moved.
function TimelineController:Step(dt: number): number
	local from = self.Time
	local goal = from + dt * Config.TimelineSpeed
	self.Holding = false
	while true do
		local gate = self._gates[1]
		if not gate or gate.Time > goal then
			break
		end
		if gate.Ready() or gate.Left <= 0 then
			table.remove(self._gates, 1)
		else
			gate.Left -= dt
			goal = math.max(gate.Time, from)
			self.Holding = true
			break
		end
	end
	while not self._stopped do
		local cue = self._cues[1]
		if not cue or cue.Time > goal then
			break
		end
		table.remove(self._cues, 1)
		self.Time = cue.Time
		cue.Callback()
	end
	self.Time = goal
	return goal - from
end

-- Forgets every cue that has not run yet.
function TimelineController:Stop()
	self._stopped = true
	table.clear(self._cues)
	table.clear(self._gates)
end

return TimelineController
