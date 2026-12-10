_G.require( "niknaks" )

if not _G.NikNaks then
	error( "NikNaks library needed!" )
end

---@class ash.bsp
local bsp = {}


local hook_Run = hook.Run
local NikNaks = NikNaks


local map = NikNaks.CurrentMap
bsp.CurrentMap = map

--- Last known eye position per player.
---@type table< Player, Vector >
local player_pos = {}

--- Current PVS cluster per player (nil or -1 if unknown).
---@type table< Entity, number >
local entity_leafcluster = setmetatable( {}, {
    __index = function( self, entity )
        rawset( self, entity, -1 )

        return -1
    end
} )
gc.setTableRules( entity_leafcluster, true )
gc.setup( entity_leafcluster, "Entity" )

hook.Add( "ash.entity.ChangePosition", "ChangeCluster", function( entity, _, position )
	local leaf = map:PointInLeaf( 0, position )

	if leaf ~= nil then
		local cluster = leaf.cluster
		local old_cluster = entity_leafcluster[ entity ]

		if old_cluster ~= cluster then
			entity_leafcluster[ entity ] = cluster

			hook_Run( "ash.bsp.EntityChangeCluster", entity, old_cluster, cluster )

			if entity:IsPlayer() then
				hook_Run( "ash.bsp.PlayerChangeCluster", entity, old_cluster, cluster )
			end
		end
	end
end )

do
	local player_iterator = _G.player.Iterator
	local Entity_EyePos = Entity.EyePos

	timer.Create( "ClusterPlayer", 0.5, 0, function()
		for _, pl in player_iterator() do
			local leaf = map:PointInLeaf( 0, Entity_EyePos( pl ) )

			if leaf ~= nil then
				local cluster = leaf.cluster
				local old_cluster = entity_leafcluster[ pl ]

				if old_cluster ~= cluster then
					entity_leafcluster[ pl ] = cluster

					hook_Run( "ash.bsp.PlayerChangeCluster", pl, old_cluster, cluster )
				end
			end
		end
	end )
end

return bsp
