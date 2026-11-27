--!nocheck
--[[
	TemplateAdapter - copy this file to write an adapter for YOUR game
	(or a game whose developer gave you permission and a public interface).

	An adapter must only use things the game deliberately exposes to the local
	client: Attributes, BindableEvents, a shared ModuleScript API, replicated
	instances you own. GodAim never touches RemoteEvents, never reads memory,
	and never takes shots.

	Coordinate rules
	  * World positions are Vector3. GodAim works on the X/Z plane.
	  * Aim yaw is an angle `a` in radians where the shot direction is
	    Vector3.new(math.cos(a), 0, math.sin(a)). Convert from/to your game's
	    own cue angle inside GetAim/SetAim.
	  * HalfX / HalfZ are the extents available to ball CENTRES
	    (cushion face minus ball radius), measured from Center.

	Contract
	  IsSupported()  (module level) -> boolean. Cheap, side-effect free.
	  Create()       (module level) -> adapter table below.

	  adapter.Capabilities = {
	    Pitch = false,             -- true if SetAim can use cue elevation
	    ReadBack = true,           -- GetAim() returns what SetAim() just set
	    RebindOnRespawn = false,   -- re-run Create() after respawn
	  }
	  adapter.Policy = {           -- the GAME decides what is allowed
	    Trajectory = true, Collision = true, Bank = true,
	    Ghost = true, Pocket = true, Align = true,
	  }                            -- set any to false to hard-disable it
	  adapter:GetTable() -> { SurfaceY, Center, HalfX, HalfZ, BallRadius, PocketRadius, Pockets = {Vector3} } | nil
	  adapter:GetBalls() -> { {Id, Position, IsCue, Legal?} } | nil
	  adapter:IsMyTurn() -> boolean   (assist is hidden when false)
	  adapter:GetAim()   -> yaw, pitch
	  adapter:SetAim(yaw, pitch)      (the game's own *authorized* aiming call)
	  adapter:Attach(api)  optional   (api.AddInput(dx,dy), AddYaw, AddPitch, SetTargetYaw)
	                                   use it if the game feeds its own input to GodAim
	  adapter:Destroy()    optional
]]

local Template = {
	Name = "Template (edit me)",
	Priority = 10, -- higher is tried first
}

function Template.IsSupported()
	-- Example: only claim games that publish this attribute on Workspace.
	-- return workspace:GetAttribute("BilliardsApiVersion") == 1
	return false -- never claims a game until you implement it
end

function Template.Create()
	local adapter = {
		Name = "My Game Adapter",
		Capabilities = { Pitch = false, ReadBack = true },
		Policy = { Trajectory = true, Collision = true, Bank = true, Ghost = true, Pocket = true, Align = true },
	}

	local yaw = 0 -- replace with your game's real cue state

	function adapter:GetTable()
		-- TODO: read geometry from whatever your game exposes.
		return nil
	end

	function adapter:GetBalls()
		-- TODO: return { {Id = "Cue", Position = Vector3.new(...), IsCue = true}, ... }
		return nil
	end

	function adapter:IsMyTurn()
		-- TODO: e.g. return workspace:GetAttribute("TurnUserId") == game.Players.LocalPlayer.UserId
		return true
	end

	function adapter:GetAim()
		return yaw, 0
	end

	function adapter:SetAim(newYaw, _pitch)
		-- TODO: call the game's own aiming API here (never a RemoteEvent you were not given).
		yaw = newYaw
	end

	return adapter
end

return Template
