--!strict
local Stepper = require(script.Parent.Stepper);
local CullerState = require(script.CullerState);

local DEFAULT_UPDATE_TICK = 4;

type Fields = {
	States: { CullerState.CullerState },
	Stepper: any,
	Enabled: boolean,
	Destroyed: boolean,
};

local CullingOptimizer = {};
CullingOptimizer.__index = CullingOptimizer;

export type CullingOptimizer = typeof(setmetatable({} :: Fields, CullingOptimizer));

-- Create the controller; it checks every state updateTick times a second (spread
-- over frames by the Stepper) and starts enabled.
function CullingOptimizer.new(updateTick: number?): CullingOptimizer
	local self = setmetatable({} :: Fields, CullingOptimizer);

	self.States = {};
	self.Stepper = Stepper.new(updateTick or DEFAULT_UPDATE_TICK);
	self.Enabled = true;
	self.Destroyed = false;

	return self;
end;

function CullingOptimizer.AddCullerState(self: CullingOptimizer, state: CullerState.CullerState): CullerState.CullerState
	assert(not self.Destroyed, "[CullingOptimizer] Attempt to use a destroyed optimizer.");

	if state.Optimizer == self then
		return state;
	elseif state.Optimizer ~= nil then
		state.Optimizer:RemoveCullerState(state);
	end;

	state.Optimizer = self;
	table.insert(self.States, state);

	if self.Enabled then
		self.Stepper:Add(state);
	end;

	return state;
end;

function CullingOptimizer.CreateCullerState(self: CullingOptimizer, target: CullerState.Target?, radius: number?): CullerState.CullerState
	return self:AddCullerState(CullerState.new(target, radius));
end;

function CullingOptimizer.RemoveCullerState(self: CullingOptimizer, state: CullerState.CullerState)
	local index = table.find(self.States, state);

	if index == nil then
		return;
	end;

	table.remove(self.States, index);
	self.Stepper:Remove(state);
	state.Optimizer = nil;
end;

-- Checks every state now, without waiting for its turn; force also skips their switch debounce.
function CullingOptimizer.Tick(self: CullingOptimizer, force: boolean?)
	for _, state in table.clone(self.States) do
		state:Update(force);
	end;
end;

function CullingOptimizer.SetUpdateTick(self: CullingOptimizer, updateTick: number)
	self.Stepper.Frequency = math.max(updateTick, 0);
end;

function CullingOptimizer.Enable(self: CullingOptimizer)
	if self.Enabled or self.Destroyed then
		return;
	end;

	self.Enabled = true;

	for _, state in self.States do
		self.Stepper:Add(state);
	end;
end;

-- States keep their last answer while the optimizer is off.
function CullingOptimizer.Disable(self: CullingOptimizer)
	if not self.Enabled then
		return;
	end;

	self.Enabled = false;

	for _, state in self.States do
		self.Stepper:Remove(state);
	end;
end;

function CullingOptimizer.Destroy(self: CullingOptimizer)
	if self.Destroyed then
		return;
	end;

	self:Disable();
	self.Destroyed = true;

	for _, state in table.clone(self.States) do
		state:Destroy();
	end;

	table.clear(self.States);
	self.Stepper:Destroy();
end;

return CullingOptimizer
