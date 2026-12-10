---@class ash.nw3
local nw3 = include "shared.lua"

MODULE.ClientFiles = {
	"cl_init.lua",
}

MODULE.Networks = {
	"send",
	"request",
}

---@type ash.bsp
local ash_bsp = import "ash.bsp"

local entity_values = nw3.entity_values

local registered_vars = nw3.registered_vars

local checkType = nw3.checkType
local getOwner = nw3.getOwner

local nw3_get = nw3.get

local Entity_EntIndex = Entity.EntIndex

---@type table<Entity, number>
local entity_version_for_player = setmetatable( {}, {
    __index = function( self, entity )
        local tbl = {}

        rawset( self, entity, tbl )

        return tbl
    end
} )
gc.setTableRules( entity_version_for_player, true )
--gc.setup( entity_version_for_player, "Player" )

nw3.entity_version_for_player = entity_version_for_player

--- [SERVER]
---
--- Send key value data to clients.
---
---@param entity Entity
---@param key string
---@param value any
---@param pl? Player
---@param force? boolean send even if the receiver is excluded as the owner ( full sync )
function nw3.send( entity, key, value, pl, force )
	local data = registered_vars[ key ]
	if not data then
		error( "[NW3] Unregisterd key" )
	end

	if not checkType( data, value ) then
		error( "[NW3] Wrong type: " .. type( value ) )
	end

	local send_id = data[ 4 ]
	local has_target = pl ~= nil and pl:IsValid()

	if has_target and not force then
		---@cast pl Player

		-- owner predicts these values by himself, server value must never overwrite it
		if send_id == nw3.SEND_PVS_OTHERS and getOwner( entity ) == pl then
			return
		end

		if send_id == nw3.SEND_LOCAL and getOwner( entity ) ~= pl then
			return
		end
	end


	net.Start( "send" )
	net.WriteUInt( Entity_EntIndex( entity ), 32 )
	net.WriteUInt( data[ 5 ], 12 )

	data[ 1 ][ 1 ]( entity, value )

	if has_target then
		---@cast pl Player
		net.Send( pl )
	else
		data[ 3 ]( entity )
	end
end

local nw3_send = nw3.send

--- [SERVER]
---
--- Sends all SEND_PVS_OTHERS values of the entity to its owner.
--- Owner never receives them on change, so call it when the owner gets the entity ( weapon deploy ).
---
---@param entity Entity
function nw3.syncOwner( entity )
	local owner = getOwner( entity )

	if owner == nil then
		return
	end

	local data = entity_values[ entity ]

	for j = 1, data[ 0 ] do
		local kv = data[ j ]
		local data_for_key = registered_vars[ kv[ 1 ] ]

		if data_for_key and data_for_key[ 4 ] == nw3.SEND_PVS_OTHERS then
			nw3_send( entity, kv[ 1 ], kv[ 2 ], owner, true )
		end
	end
end

local entity_list = nw3.entity_list

local map = ash_bsp.CurrentMap

local Entity_GetPos = Entity.GetPos

local function sendNW3Data( pl, position )
	for i = 1, entity_list[ 0 ] do
		local entity = entity_list[ i ]

		---@diagnostic disable-next-line: cast-type-mismatch
		---@cast entity Entity

		if entity ~= nil and entity:IsValid() then
			local data = entity_values[ entity ]
			local position_entity = Entity_GetPos( entity )

			for j = 1, data[ 0 ] do
				local kv = data[ j ]
				local key = kv[ 1 ]

				local data_for_key = registered_vars[ key ]

				if data_for_key then
					local typ = data_for_key[ 4 ]

					if ( typ == nw3.SEND_PVS or typ == nw3.SEND_PVS_OTHERS ) and map:PVSCheck( position, position_entity ) then
						nw3.send( entity, key, kv[ 2 ], pl )
					elseif typ == nw3.SEND_PAS and map:PASCheck( position, position_entity ) then
						nw3.send( entity, key, kv[ 2 ], pl )
					elseif typ == nw3.SEND_ALL then
						nw3.send( entity, key, kv[ 2 ], pl )
					elseif typ == nw3.SEND_LOCAL then
						-- nw3.send skips it if pl is not the owner
						nw3.send( entity, key, kv[ 2 ], pl )
					end
				end
			end
		end
	end
end

do
	local entity_list_pvs = nw3.entity_list_pvs

	local entity_version = nw3.entity_version
	local entity_log = nw3.entity_log
	local entity_version_key = nw3.entity_version_key

	local getKnown = nw3.playerGetKnown

	---@param entity Entity
	local function checkAndUpdate( entity )
		local ev = entity_version[ entity ]

		if ev == nil then
			return
		end

		local log = rawget( entity_log, entity )

		if log == nil then
			return
		end

		local filter = RecipientFilter()
		filter:AddPVS( Entity_GetPos( entity ) )

		local plys = filter:GetPlayers()

		local keys, vers, n = log.keys, log.vers, log[ 0 ]
		local key_versions = entity_version_key[ entity ]

		for i = 1, #plys do
			local pl = plys[ i ]

			local known = getKnown( entity, pl )
			local seen = known[ 0 ]

			if seen ~= ev then
				for j = n, 1, -1 do
					local ver = vers[ j ]

					if ver <= seen then
						break
					end

					local key = keys[ j ]

					if key_versions[ key ] == ver and known[ key ] ~= ver then
					 	nw3.sendDirty( entity, key, pl )

						known[ key ] = ver
					end
				end

				known[ 0 ] = ev
			end
		end
	end

	timer.Create( "TickPVSEntity", 0.25, 0, function()
		for i = 1, entity_list_pvs[ 0 ] do
			local entity = entity_list_pvs[ i ]
			---@cast entity Entity

			checkAndUpdate( entity )
		end
	end )

	local entity_dirty_key = nw3.entity_dirty_key
	local entity_list_map = nw3.entity_list_map

	---@param entity Entity
	---@param key string
	---@param pl Player
	function nw3.sendDirty( entity, key, pl )
		local dirty = entity_dirty_key[ entity ]
		local count_dirty = dirty[ 0 ]

		count_dirty = count_dirty + 1
		dirty[ count_dirty ] = { [ 0 ] = pl, [ 1 ] = key }
		dirty[ 0 ] = count_dirty
	end

	hook.Add( "ash.entity.Tick", "DirtyKeys", function( entity )
		if entity_list_map[ entity ] then
			local dirty = entity_dirty_key[ entity ]
			local dirty_count = dirty[ 0 ]

			if dirty_count > 0 then
				local last = dirty[ dirty_count ]

				local pl = last[ 0 ]
				local key = last[ 1 ]

				if pl ~= nil and pl:IsValid() then
					local value = nw3_get( entity, key )
					nw3_send( entity, key, value, pl )

					ash.Logger:debug( "Send dirty key/value, entity = %s, key = %s, value = %s, player = %s", tostring( entity ), tostring( key ), tostring( value ), tostring( pl ) )
				end

				dirty[ dirty_count ] = nil
				dirty_count = dirty_count - 1
				dirty[ 0 ] = dirty_count
			end
		end
	end )
end

do
	concommand.Add( "nw3_trace", function( pl, _, args )
		pl:PrintMessage( HUD_PRINTCONSOLE, tostring( pl:GetEyeTrace().Entity ) )
	end )

	concommand.Add( "nw3_kv", function( pl, _, args )
		if not pl:IsSuperAdmin() then
			return
		end

		local entity = Entity( tonumber( args[ 1 ] or "-1" ) or -1 )

		if entity ~= nil and entity:IsValid() then
			local key = args[ 2 ]
			if key then
				local value = tonumber( args[ 3 ] or "0" ) or 0

				nw3.set( entity, key, value )
			end
		end
	end )
end

---@type table<Player, boolean>
local player_requested = {}
gc.setTableRules( player_requested, true )
--gc.setup( player_requested, "Player" )

net.Receive( "send", function( _, pl )
	if player_requested[ pl ] then
		return
	end

	player_requested[ pl ] = true

	sendNW3Data( pl, pl:EyePos() )
end )


return nw3
