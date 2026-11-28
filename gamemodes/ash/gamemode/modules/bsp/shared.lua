_G.require( "niknaks" )

if not _G.NikNaks then
	error( "NikNaks library needed!" )
end

---@class ash.bsp
local bsp = {}

local Entity_EyePos = Entity.EyePos
local hook_Run = hook.Run
local player_iterator = _G.player.Iterator

local map = NikNaks.CurrentMap
bsp.CurrentMap = map

--- Last known eye position per player.
---@type table< Player, Vector >
local player_pos = {}

--- Current PVS cluster per player (nil or -1 if unknown).
---@type table< Player, number >
local player_leafcluster = {}

--- visible[ a ][ b ] = true if b is in a's PVS (and vice versa)
---@type table< Player, table< Player, boolean > >
local player_visible = setmetatable( {}, {
	__index = function( self, entity )
		local tbl = {}

		rawset( self, entity, tbl )

		return tbl
	end
} )

--- PVS per cluster: cluster_pvs[ a ][ b ] = true if cluster b is visible from cluster a.
--- Built for every cluster in InitPostEntity, straight from the map leafs (no PointInLeaf calls),
--- and stripped to plain tables. The map is static, so it never needs invalidation.
---@type table< number, table< number, boolean > >
local cluster_pvs = {}

--- Builds the PVS of the leaf's cluster, unless it is already built or the cluster is invalid.
---
---@param leaf BSPLeafObject
local function buildClusterPVS( leaf )
	local cluster = leaf.cluster

	if cluster < 0 or cluster_pvs[ cluster ] ~= nil then
		return
	end

	-- we only need plain [ cluster ] = true lookups, no PVS methods
	cluster_pvs[ cluster ] = setmetatable( leaf:CreatePVS(), nil )
end

hook.Add( "InitPostEntity", "ash.bsp.BuildPVS", function()
	local leafs = map:GetLeafs()

	-- leafs are 0-indexed
	for i = 0, #leafs do
		local leaf = leafs[ i ]

		if leaf ~= nil then
			buildClusterPVS( leaf )
		end
	end
end )

--- Checks whether cluster_b is in the PVS of cluster_a.
---
---@param cluster_a number
---@param cluster_b number
---@return boolean
local function clusterVisible( cluster_a, cluster_b )
	if cluster_a < 0 or cluster_b < 0 then
		return false
	end

	if cluster_a == cluster_b then
		return true
	end

	local pvs = cluster_pvs[ cluster_a ]

	return pvs ~= nil and pvs[ cluster_b ] == true
end

--- Recalculates the player's visibility relative to all other players and runs hooks.
---
---@param pl Player
local function updateVisibility( pl )
	local cluster = player_leafcluster[ pl ] or -1
	local visible = player_visible[ pl ]

	for _, other in player_iterator() do
		if other ~= pl then
			local other_cluster = player_leafcluster[ other ]

			-- a player without a known cluster cannot be visible, skip the PVS check
			local sees = other_cluster ~= nil
				and clusterVisible( cluster, other_cluster )
				or false

			if sees ~= ( visible[ other ] == true ) then
				local value = sees or nil

				visible[ other ] = value
				player_visible[ other ][ pl ] = value

				if sees then
					hook_Run( "ash.bsp.PlayerEnterPVS", pl, other )
					hook_Run( "ash.bsp.PlayerEnterPVS", other, pl )
				else
					hook_Run( "ash.bsp.PlayerLeavePVS", pl, other )
					hook_Run( "ash.bsp.PlayerLeavePVS", other, pl )
				end
			end
		end
	end
end

-- reusable buffers, so no tables are created every tick
local changed_players, changed_old, changed_count = {}, {}, 0

timer.Create( "ash.bsp.ClusterThink", 0.25, 0, function()
	changed_count = 0

	-- Phase 1: update the clusters of ALL players first
	for _, pl in player_iterator() do
		local position = Entity_EyePos( pl )

		if position ~= player_pos[ pl ] then
			player_pos[ pl ] = position

			local leaf = map:PointInLeaf( 0, position )

			if leaf then
				local cluster = leaf.cluster
				local cur_cluster = player_leafcluster[ pl ] or -1

				if cluster ~= cur_cluster then
					player_leafcluster[ pl ] = cluster

					-- fallback: normally already built in InitPostEntity, this is a no-op then
					buildClusterPVS( leaf )

					changed_count = changed_count + 1
					changed_players[ changed_count ] = pl
					changed_old[ changed_count ] = cur_cluster
				end
			end
		end
	end

	-- Phase 2: run hooks and recalculate visibility using up-to-date clusters
	for i = 1, changed_count do
		local pl = changed_players[ i ]

		-- the player may have disconnected inside a hook
		if pl:IsValid() then
			hook_Run( "ash.bsp.PlayerChangeCluster", pl, player_pos[ pl ], changed_old[ i ], player_leafcluster[ pl ] )

			updateVisibility( pl )
		end

		changed_players[ i ] = nil
	end
end )

--- [ SHARED ]
---
--- Checks whether target is in the viewer's PVS.
---
---@param viewer Player
---@param target Player
---@return boolean
function bsp.isInPVS( viewer, target )
	local visible = rawget( player_visible, viewer )

	return visible ~= nil and visible[ target ] == true
end

--- [ SHARED ]
---
--- Returns the player's current cluster (-1 if unknown).
---
---@param pl Player
---@return number
function bsp.getPlayerCluster( pl )
	return player_leafcluster[ pl ] or -1
end

--- [ SHARED ]
---
--- Returns a list of players that are in the given player's PVS.
--- You can pass your own `out` table to avoid allocating a new one.
---
---@param pl Player
---@param out? Player[]
---@return Player[], number
function bsp.getPlayersInPVS( pl, out )
	out = out or {}

	local count = 0
	local visible = rawget( player_visible, pl )

	if visible then
		for _, other in player_iterator() do
			if visible[ other ] then
				count = count + 1
				out[ count ] = other
			end
		end
	end

	return out, count
end

hook.Add( "PlayerDisconnected", "ash.bsp.Cleanup", function( pl )
	local visible = rawget( player_visible, pl )

	if visible then
		player_visible[ pl ] = nil

		for _, other in player_iterator() do
			if visible[ other ] then
				local other_visible = rawget( player_visible, other )

				if other_visible then
					other_visible[ pl ] = nil
				end

				hook_Run( "ash.bsp.PlayerLeavePVS", other, pl )
				hook_Run( "ash.bsp.PlayerLeavePVS", pl, other )
			end
		end
	end

	player_pos[ pl ] = nil
	player_leafcluster[ pl ] = nil
end )

return bsp
