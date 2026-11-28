local Entity_GetNW2Var = Entity.GetNW2Var
local Entity_SetNW2Var = Entity.SetNW2Var
local CurTime = CurTime

---@type ash.model
local ash_model = import "ash.model"

---@type ash.nw3
local ash_nw3 = import "ash.nw3"

local ash_nw3_get = ash_nw3.get
local ash_nw3_set = ash_nw3.set

ash_nw3.register( "player.Noclip", "boolean" )

---@type ash.entity
local ash_entity = import "ash.entity"
local entity_getWaterLevel = ash_entity.getWaterLevel

---@type ash.trace
local ash_trace = import "ash.trace"
local trace_cast = ash_trace.cast

local CLIENT = CLIENT
local SERVER = SERVER

do
    -- i hope in one day rubat just khs
    local variables = debug.getupvalues( Player.ConCommand )
    Player.ConCommand = variables.SendConCommand or Player.ConCommand
end

---@class ash.player
local ash_player = {
    BitCount = math.ceil( math.log( 1 + game.MaxPlayers() ) / math.log( 2 ) )
}

---@class ash.Player
local Player = Player

---@class ash.Vector
local Vector = Vector

local rawget = rawget

local hook_Run = hook.Run
local bit_band = bit.band
local bit_bor = bit.bor

local tick_interval = engine.TickInterval()

local Entity_IsValid = Entity.IsValid
local Player_Alive = Player.Alive

local Entity_GetNW2Int = Entity.GetNW2Int
local Entity_SetNW2Int = Entity.SetNW2Int

ash_player.isAlive = Player_Alive

--- [SHARED]
---
--- Checks if the player is dead.
---
---@param pl Player
---@return boolean
function ash_player.isDead( pl )
    return not Player_Alive( pl )
end

do

    local Player_IsBot = Player.IsBot

    ash_player.isNextBot = Player_IsBot

    --- [SHARED]
    ---
    --- Checks if the player is uses real game client.
    ---
    ---@param pl Player
    ---@return boolean
    function ash_player.isHuman( pl )
        return not Player_IsBot( pl )
    end

end

do

    local Entity_GetNWBool = Entity.GetNWBool

    --- [SHARED]
    ---
    --- Checks if the player is fully initialized.
    ---
    --- Aka the player has been spawned (player entity available) and can receive network messages.
    ---
    ---@param pl Player
    ---@return boolean
    function ash_player.isInitialized( pl )
        return Entity_GetNWBool( pl, "m_bInitialized", false )
    end

end

do

    local table_removeByValue = table.removeByValue
    local raw_inext = raw.inext

    do

        local player_filter = ash_entity.Filter( function( entity )
            ---@cast entity Player
            return entity:IsPlayer()
        end )

        if player_filter.count == 0 then
            player_filter:update()
        end

        local bot_filter = ash_entity.Filter( function( entity )
            ---@cast entity Player
            return entity:IsPlayer() and entity:IsBot()
        end )

        local humans = ash_entity.Filter( function( entity )
            ---@cast entity Player
            return entity:IsPlayer() and not entity:IsBot()
        end )

        local empty_table = {}

        --- [SHARED]
        ---
        --- Iterates over players, optionally filtering by bots and humans.
        ---
        ---@param iterate_bots boolean?
        ---@param iterate_humans boolean?
        ---@return ( fun( players: Player[], i: ( integer | nil ) ): integer, Player ), Player[], integer
        function ash_player.iterator( iterate_bots, iterate_humans )
            if iterate_humans ~= false then
                if iterate_bots ~= false then
                    return raw_inext, player_filter.list, 0
                else
                    return raw_inext, humans.list, 0
                end
            elseif iterate_bots ~= false then
                return raw_inext, bot_filter.list, 0
            end

            return raw_inext, empty_table, 0
        end

        --- [SHARED]
        ---
        --- Get player table and player count, optionally filtering by bots and humans.
        ---
        ---@param include_bots boolean?
        ---@param include_humans boolean?
        ---@return Player[], integer
        function ash_player.getList( include_bots, include_humans )
            local player_list, player_count

            if include_humans ~= false then
                if include_bots ~= false then
                    player_list = player_filter.list
                    player_count = player_filter.count
                else
                    player_list = humans.list
                    player_count = humans.count
                end
            elseif include_bots ~= false then
                player_list = bot_filter.list
                player_count = bot_filter.count
            end

            local copy = {}

            for i = 1, player_count, 1 do
                copy[ i ] = player_list[ i ]
            end

            return copy, player_count
        end

        ---@deprecated
        ash_player.getAll = ash_player.getList

        --- [SHARED]
        ---
        --- Get player count, optionally filtering by bots and humans.
        ---
        ---@param include_humans boolean?
        ---@param include_bots boolean?
        ---@return integer
        function ash_player.getCount( include_humans, include_bots )
            if include_humans ~= false then
                if include_bots ~= false then
                    return player_filter.count
                else
                    return humans.count
                end
            elseif include_bots ~= false then
                return bot_filter.count
            end

            return 0
        end

    end

    if CLIENT then

        local Entity_WorldSpaceCenter = Entity.WorldSpaceCenter
        local Vector_DistToSqr = Vector.DistToSqr
        local entity_isInPVS = ash_entity.isInPVS
        local table_sort = table.sort

        ---@type Player[]
        local players_in_pvs = {}

        ---@type integer
        local player_count = 0

        for _, pl in ash_player.iterator() do
            if entity_isInPVS( pl ) then
                player_count = player_count + 1
                players_in_pvs[ player_count ] = pl
            end
        end

        --- [CLIENT]
        ---
        --- Get player table and player count that are in client's PVS.
        ---
        ---@return Player[], integer
        function ash_player.getInPVS()
            return players_in_pvs, player_count
        end

        --- [CLIENT]
        ---
        --- Iterates over all players that currently in client PVS.
        ---
        ---@return ( fun( players: Player[], i: ( integer | nil ) ): integer, Player ), Player[], integer
        function ash_player.iteratorPVS()
            return raw_inext, players_in_pvs, 0
        end

        ---@param pl Player
        ---@param isInPVS boolean
        hook.Add( "ash.player.PVS", "PVSUpdater", function( pl, isInPVS )
            if isInPVS then
                player_count = player_count + 1
                players_in_pvs[ player_count ] = pl
            elseif table_removeByValue( players_in_pvs, pl, player_count ) ~= nil then
                player_count = player_count - 1
            end
        end, PRE_HOOK )

        ---@type table<Player, number>
        local distances = {}

        hook.Add( "ash.entity.PlayerRemoved", "PVSUpdater", function( pl )
            if table_removeByValue( players_in_pvs, pl, player_count ) ~= nil then
                player_count = player_count - 1
            end

            distances[ pl ] = nil
        end, PRE_HOOK )

        ---@param pl Player
        ---@param pl2 Player
        ---@return boolean
        local function sort_fn( pl, pl2 )
            return distances[ pl ] > distances[ pl2 ]
        end

        ---@type ash.view
        local ash_view = import "ash.view"
        local view_Data = ash_view.Data

        ---@param local_player Player
        ---@param is_local boolean
        hook.Add( "ash.player.Tick", "PVSUpdater", function( local_player, is_local )
            if not is_local then return end

            -- TODO: recheck what kinda origin here we got
            local view_origin = view_Data.origin or local_player:WorldSpaceCenter()

            for i = 1, player_count, 1 do
                local pl = players_in_pvs[ i ]
                if pl == local_player then
                    distances[ local_player ] = 0
                else
                    distances[ pl ] = Vector_DistToSqr( view_origin, Entity_WorldSpaceCenter( pl ) )
                end
            end

            table_sort( players_in_pvs, sort_fn )
        end, PRE_HOOK )

    end

end

do

    local Player_GetHullDuck = Player.GetHullDuck
    local Player_GetHull = Player.GetHull

    --- [SHARED]
    ---
    --- Gets the player's hull.
    ---
    ---@param pl Player
    ---@param on_crouch boolean
    ---@return Vector mins
    ---@return Vector maxs
    function ash_player.getHull( pl, on_crouch )
        return (on_crouch and Player_GetHullDuck or Player_GetHull)( pl )
    end

    --- [SHARED]
    ---
    --- Gets the player's hull size.
    ---
    ---@param pl Player
    ---@param on_crouch boolean
    ---@return integer width
    ---@return integer depth
    ---@return integer height
    function ash_player.getHullSize( pl, on_crouch )
        local mins, maxs = ash_player.getHull( pl, on_crouch )
        return maxs[ 1 ] - mins[ 1 ], maxs[ 2 ] - mins[ 2 ], maxs[ 3 ] - mins[ 3 ]
    end

end

do

    local Entity_GetNWEntity = Entity.GetNWEntity

    --- [SHARED]
    ---
    --- Gets the player's ragdoll.
    ---
    ---@param pl Player
    ---@return Entity ragdoll
    function ash_player.getRagdoll( pl )
        return Entity_GetNWEntity( pl, "m_eRagdoll", NULL )
    end

end

---@param entity Entity
---@param key string
---@param old_value any
---@param value any
hook.Add( "ash.entity.NW2Changed", "NW2Handler", function( entity, key, old_value, value )
    if not entity:IsPlayer() then return end

    hook_Run( "PlayerNW2Changed", entity, key, old_value, value )
end, PRE_HOOK )

---@type table<Player, integer>
local players_keys = {}

do

    ---@type table<Player, integer>
    local keys_cache = {}

    setmetatable( keys_cache, {
        __index = function( self, pl )
            return Entity_GetNW2Var( pl, "m_iPlayerKeys", 0 )
        end,
        __mode = "k"
    } )

    gc.setup( keys_cache, "Player" )

    setmetatable( players_keys, {
        __index = keys_cache,
        __newindex = function( self, pl, keys )
            if keys_cache[ pl ] == keys then return end

            Entity_SetNW2Var( pl, "m_iPlayerKeys", keys )
            keys_cache[ pl ] = keys
        end
    } )

    gc.setup( players_keys, "Player" )

end

--- [SHARED]
---
--- Gets the player's players_keys.
---
---@param pl Player
---@return integer players_keys
function ash_player.getKeys( pl )
    return players_keys[ pl ]
end

---@type table<Player, table<integer, boolean>>
local players_key_states = {}

setmetatable( players_key_states, {
    __index = function( self, pl )
        local keys = {}
        self[ pl ] = keys
        return keys
    end,
    __mode = "k"
} )

gc.setup( players_key_states, "Player" )

--- [SHARED]
---
--- Checks if the player is pressing a key.
---
---@param pl Player
---@param in_key integer
function ash_player.getKeyState( pl, in_key )
    return players_key_states[ pl ][ in_key ] == true
end

---@type table<Player, boolean>
local players_in_vehicle = {}

--- [SHARED]
---
--- Checks if the player is in a vehicle.
---
---@param pl Player
---@return boolean is_in_vehicle
function ash_player.isInVehicle( pl )
    return players_in_vehicle[ pl ]
end

---@type table<Player, integer>
local players_move_type = {}

--- [SHARED]
---
--- Gets the player's move type.
---
---@param pl Player
---@return integer move_type
function ash_player.getMoveType( pl )
    return players_move_type[ pl ]
end

do

    ---@type table<Player, table<integer, number>>
    local press_times = {}

    ---@type table<Player, table<integer, number>>
    local release_times = {}

    --- [SHARED]
    ---
    --- Gets the time the player pressed a key.
    ---
    ---@param pl Player
    ---@param key integer
    ---@return number cur_time
    function ash_player.getKeyPressedTime( pl, key )
        return press_times[ pl ][ key ]
    end

    --- [SHARED]
    ---
    --- Gets the time the player released a key.
    ---
    ---@param pl Player
    ---@param key integer
    ---@return number cur_time
    function ash_player.getKeyReleasedTime( pl, key )
        return release_times[ pl ][ key ]
    end

    --- [SHARED]
    ---
    --- Gets the time the player pressed a key.
    ---
    ---@param pl Player
    ---@param key integer
    ---@return number seconds_in_use
    function ash_player.getKeyDownTime( pl, key )
        return CurTime() - press_times[ pl ][ key ]
    end

    --- [SHARED]
    ---
    --- Gets the time the player released a key.
    ---
    ---@param pl Player
    ---@param key integer
    ---@return number seconds_in_use
    function ash_player.getKeyUpTime( pl, key )
        return CurTime() - release_times[ pl ][ key ]
    end

    do

        local key_meta = {
            __index = function( self, key )
                return 0
            end
        }

        local keys_meta = {
            __index = function( self, pl )
                local keys = {}
                setmetatable( keys, key_meta )
                self[ pl ] = keys
                return keys
            end,
            __mode = "k"
        }

        gc.setup( press_times, "Player" )
        setmetatable( press_times, keys_meta )

        gc.setup( release_times, "Player" )
        setmetatable( release_times, keys_meta )

    end

    hook.Add( "ash.player.Key", "InputTimeCapture", function( _, pl, in_key, is_pressed )
        if is_pressed then
            press_times[ pl ][ in_key ] = CurTime()
        else
            release_times[ pl ][ in_key ] = CurTime()
        end
    end, POST_HOOK )

end

---@type table<Player, boolean>
local players_on_ground = {}

--- [SHARED]
---
--- Checks if the player is on the ground.
---
---@param pl Player
---@return boolean is_on_ground
function ash_player.isOnGround( pl )
    return players_on_ground[ pl ]
end

---@type table<Player, integer>
local players_flags = {}

--- [SHARED]
---
--- Gets the player's flags.
---
---@param pl Player
---@return integer flags
function ash_player.getEntityFlags( pl )
    return players_flags[ pl ]
end

---@type table<Player, boolean>
local players_crouching = {}

--- [SHARED]
---
--- Checks if the player is crouching.
---
---@param pl Player
---@return boolean is_crouching
function ash_player.isCrouching( pl )
    return players_crouching[ pl ]
end

---@type table<Player, boolean>
local players_crouching_anim = {}

--- [SHARED]
---
--- Checks if the player is in crouching.
---
---@param pl Player
---@return boolean is_in_crouching
function ash_player.isInCrouchingAnim( pl )
    return players_crouching_anim[ pl ]
end

---@type table<Player, boolean>
local players_frozen = {}

--- [SHARED]
---
--- Checks if the player is frozen.
---
---@param pl Player
---@return boolean is_frozen
function ash_player.isFrozen( pl )
    return players_frozen[ pl ]
end

---@type table<Player, boolean>
local players_in_water = {}

--- [SHARED]
---
--- Checks if the player is in water.
---
---@param pl Player
---@return boolean is_in_water
function ash_player.isInWater( pl )
    return players_in_water[ pl ]
end

---@type table<Player, integer>
local players_sequence = {}

--- [SHARED]
---
--- Gets the player's sequence.
---
---@param pl Player
---@return integer sequence
function ash_player.getSequence( pl )
    return players_sequence[ pl ]
end

do

    local Entity_GetMoveType = Entity.GetMoveType
    local Entity_GetSequence = Entity.GetSequence
    local Entity_GetModel = Entity.GetModel
    local Entity_GetFlags = Entity.GetFlags
    local Entity_GetSkin = Entity.GetSkin

    local Player_GetRenderAngles = Player.GetRenderAngles
    local Player_GetVehicle = Player.GetVehicle
    local Player_InVehicle = Player.InVehicle
    local Player_IsTyping = Player.IsTyping

    ---@type table<Player, boolean>
    local players_typing = {}

    --- [SHARED]
    ---
    --- Checks if the player is typing a chat message.
    ---
    ---@param pl Player
    ---@return boolean is_typing
    function ash_player.isTyping( pl )
        return players_typing[ pl ]
    end

    setmetatable( players_typing, {
        __index = function( self, pl )
            local is_typing = Player_IsTyping( pl )
            self[ pl ] = is_typing
            return is_typing
        end,
        __mode = "k"
    } )

    gc.setup( players_typing, "Player" )

    ---@type table<Player, Entity>
    local players_vehicle = {}

    --- [SHARED]
    ---
    --- Gets the player's vehicle.
    ---
    ---@param pl Player
    ---@return Entity vehicle
    function ash_player.getVehicle( pl )
        return players_vehicle[ pl ]
    end

    setmetatable( players_vehicle, {
        __index = function( self, pl )
            local vehicle = Player_GetVehicle( pl )
            self[ pl ] = vehicle
            return vehicle
        end,
        __mode = "k"
    } )

    gc.setup( players_vehicle, "Player" )

    setmetatable( players_in_vehicle, {
        __index = function( self, pl )
            local in_vehicle = Player_InVehicle( pl )
            self[ pl ] = in_vehicle
            return in_vehicle
        end,
        __mode = "k"
    } )

    gc.setup( players_in_vehicle, "Player" )

    setmetatable( players_move_type, {
        __index = function( self, pl )
            local move_type = Entity_GetMoveType( pl )
            self[ pl ] = move_type
            return move_type
        end,
        __mode = "k"
    } )

    gc.setup( players_move_type, "Player" )

    setmetatable( players_flags, {
        __index = function( self, pl )
            local flags = Entity_GetFlags( pl )
            self[ pl ] = flags
            return flags
        end,
        __mode = "k"
    } )

    gc.setup( players_flags, "Player" )

    setmetatable( players_on_ground, {
        __index = function( self, pl )
            local is_on_ground = bit_band( players_flags[ pl ], 1 ) ~= 0
            self[ pl ] = is_on_ground
            return is_on_ground
        end,
        __mode = "k"
    } )

    gc.setup( players_on_ground, "Player" )

    setmetatable( players_crouching, {
        __index = function( self, pl )
            local is_crouching = bit_band( players_flags[ pl ], 2 ) ~= 0
            self[ pl ] = is_crouching
            return is_crouching
        end,
        __mode = "k"
    } )

    gc.setup( players_crouching, "Player" )

    setmetatable( players_crouching_anim, {
        __index = function( self, pl )
            local is_in_crouching = bit_band( players_flags[ pl ], 4 ) ~= 0
            self[ pl ] = is_in_crouching
            return is_in_crouching
        end,
        __mode = "k"
    } )

    gc.setup( players_crouching_anim, "Player" )

    setmetatable( players_frozen, {
        __index = function( self, pl )
            local is_frozen = bit_band( players_flags[ pl ], 64 ) ~= 0
            self[ pl ] = is_frozen
            return is_frozen
        end,
        __mode = "k"
    } )

    gc.setup( players_frozen, "Player" )

    setmetatable( players_in_water, {
        __index = function( self, pl )
            local is_in_water = bit_band( players_flags[ pl ], 1024 ) ~= 0
            self[ pl ] = is_in_water
            return is_in_water
        end,
        __mode = "k"
    } )

    gc.setup( players_in_water, "Player" )

    setmetatable( players_sequence, {
        __index = function( self, pl )
            local sequence = Entity_GetSequence( pl )
            self[ pl ] = sequence
            return sequence
        end,
        __mode = "k"
    } )

    gc.setup( players_sequence, "Player" )

    ---@type table<Player, string>
    local players_model = {}

    --- [SHARED]
    ---
    --- Gets the player's model.
    ---
    ---@param pl Player
    ---@return string model_path
    function ash_player.getModel( pl )
        return players_model[ pl ]
    end

    do

        local model_precache = ash_model.precache
        local Entity_SetModel = Entity.SetModel

        --- [SERVER]
        ---
        --- Sets the player's model.
        ---
        ---@param pl Player
        ---@param model_path string
        function ash_player.setModel( pl, model_path )
            model_path = model_precache( model_path )

            if rawget( players_model, pl ) ~= model_path then
                local new_model = hook_Run( "ash.player.Model", pl, players_model[ pl ], model_path ) or model_path

                if new_model ~= model_path then
                    new_model = model_precache( new_model )
                    Entity_SetModel( pl, new_model )
                end

                players_model[ pl ] = new_model
            end
        end

    end

    setmetatable( players_model, {
        __index = function( self, pl )
            local model_path = Entity_GetModel( pl )
            self[ pl ] = model_path
            return model_path
        end,
        __mode = "k"
    } )

    gc.setup( players_model, "Player" )

    ---@type table<Player, integer>
    local players_skin = {}

    --- [SHARED]
    ---
    --- Gets the player's skin.
    ---
    ---@param pl Player
    ---@return integer skin
    function ash_player.getSkin( pl )
        return players_skin[ pl ]
    end

    setmetatable( players_skin, {
        __index = function( self, pl )
            local skin = Entity_GetSkin( pl )
            self[ pl ] = skin
            return skin
        end,
        __mode = "k"
    } )

    gc.setup( players_skin, "Player" )

    ---@type table<Player, boolean>
    local players_water_jumping = {}

    --- [SHARED]
    ---
    --- Checks if the player is jumping in water.
    ---
    ---@param pl Player
    ---@return boolean is_jumping_in_water
    function ash_player.isJumpingInWater( pl )
        return players_water_jumping[ pl ]
    end

    setmetatable( players_water_jumping, {
        __index = function( self, pl )
            local is_jumping_in_water = bit_band( players_flags[ pl ], 8 ) ~= 0
            self[ pl ] = is_jumping_in_water
            return is_jumping_in_water
        end,
        __mode = "k"
    } )

    gc.setup( players_water_jumping, "Player" )

    ---@type table<Player, boolean>
    local players_in_train = {}

    --- [SHARED]
    ---
    --- Checks if the player is in a train.
    ---
    ---@param pl Player
    ---@return boolean is_in_train
    function ash_player.isInTrain( pl )
        return players_in_train[ pl ]
    end

    setmetatable( players_in_train, {
        __index = function( self, pl )
            local is_in_train = bit_band( players_flags[ pl ], 16 ) ~= 0
            self[ pl ] = is_in_train
            return is_in_train
        end,
        __mode = "k"
    } )

    gc.setup( players_in_train, "Player" )

    ---@type table<Player, boolean>
    local players_under_rain = {}

    --- [SHARED]
    ---
    --- Checks if the player is under rain.
    ---
    ---@param pl Player
    ---@return boolean is_under_rain
    function ash_player.isUnderRain( pl )
        return players_under_rain[ pl ]
    end

    setmetatable( players_under_rain, {
        __index = function( self, pl )
            local is_under_rain = bit_band( players_flags[ pl ], 32 ) ~= 0
            self[ pl ] = is_under_rain
            return is_under_rain
        end,
        __mode = "k"
    } )

    gc.setup( players_under_rain, "Player" )

    ---@type table<Player, Angle>
    local player_angles = {}

    setmetatable( player_angles, {
        __index = function( self, pl )
            local angles = Player_GetRenderAngles( pl )
            self[ pl ] = angles
            return angles
        end,
        __mode = "k"
    } )

    gc.setup( player_angles, "Player" )

    --- [SHARED]
    ---
    --- Returns the angles of the player.
    ---
    ---@param pl Player
    ---@return Angle
    function ash_player.getAngles( pl )
        return player_angles[ pl ]
    end

    ---@type table<Player, string>
    local player_holdtypes = {}

    do

        local Weapon_GetHoldType = Weapon.GetHoldType

        setmetatable( player_holdtypes, {
            __index = function( self, pl )
                local hold_type = "normal"

                local weapon = ash_player.getActiveWeapon( pl )
                if weapon ~= nil and Entity_IsValid( weapon ) then
                    hold_type = Weapon_GetHoldType( weapon ) or "normal"
                end

                self[ pl ] = hold_type
                return hold_type
            end,
            __mode = "k"
        } )

        gc.setup( player_holdtypes, "Player" )

    end

    ---@param pl Player
    hook.Add( "ash.player.Tick", "StateController", function( pl )
        local in_vehicle = Player_InVehicle( pl )
        if rawget( players_in_vehicle, pl ) ~= in_vehicle then
            players_in_vehicle[ pl ] = in_vehicle
            players_vehicle[ pl ] = Player_GetVehicle( pl )
        end

        local move_type = Entity_GetMoveType( pl )
        if rawget( players_move_type, pl ) ~= move_type then
            local new_type = hook_Run( "ash.player.MoveType", pl, players_move_type[ pl ], move_type ) or move_type
            players_move_type[ pl ] = move_type

            if new_type ~= move_type then
                pl:SetMoveType( new_type )
            end
        end

        local model_path = Entity_GetModel( pl ) or "models/player/infoplayerstart.mdl"
        if rawget( players_model, pl ) ~= model_path then
            ash_player.setModel( pl, model_path )
        end

        local skin = Entity_GetSkin( pl )
        if rawget( players_skin, pl ) ~= skin then
            local new_skin = hook_Run( "ash.player.Skin", pl, skin, players_skin[ pl ] ) or skin
            players_skin[ pl ] = new_skin

            if new_skin ~= skin then
                pl:SetSkin( new_skin )
            end
        end

        local sequence = Entity_GetSequence( pl )
        if rawget( players_sequence, pl ) ~= sequence then
            local new_sequence = hook_Run( "ash.player.Sequence", pl, players_sequence[ pl ], sequence ) or sequence
            players_sequence[ pl ] = new_sequence

            if new_sequence ~= sequence then
                pl:ResetSequence( new_sequence )
            end
        end

        local is_typing = Player_IsTyping( pl )
        if rawget( players_typing, pl ) ~= is_typing then
            players_typing[ pl ] = (hook_Run( "ash.player.Typing", pl, is_typing ) or is_typing) == true
        end

        local flags = Entity_GetFlags( pl )
        if rawget( players_flags, pl ) ~= flags then
            players_flags[ pl ] = flags

            local is_on_ground = bit_band( flags, 1 ) ~= 0
            if rawget( players_on_ground, pl ) ~= is_on_ground then
                local new_state = hook_Run( "ash.player.OnGround", pl, is_on_ground ) or is_on_ground
                players_on_ground[ pl ] = is_on_ground

                if new_state ~= is_on_ground then
                    if new_state then
                        flags = bit_bor( flags, 1 )
                        pl:AddFlags( 1 )
                    else
                        flags = bit_band( flags, -2 )
                        pl:RemoveFlags( 1 )
                    end
                end
            end

            local is_crouching = bit_band( flags, 2 ) ~= 0
            if rawget( players_crouching, pl ) ~= is_crouching then
                local new_state = hook_Run( "ash.player.Crouching", pl, is_crouching ) or is_crouching
                players_crouching[ pl ] = is_crouching

                if new_state ~= is_crouching then
                    if new_state then
                        flags = bit_bor( flags, 2 )
                        pl:AddFlags( 2 )
                    else
                        flags = bit_band( flags, -3 )
                        pl:RemoveFlags( 2 )
                    end
                end
            end

            local in_crouching = bit_band( flags, 4 ) ~= 0
            if rawget( players_crouching_anim, pl ) ~= in_crouching then
                local new_state = hook_Run( "ash.player.CrouchingAnimation", pl, in_crouching ) or in_crouching
                players_crouching_anim[ pl ] = in_crouching

                if new_state ~= in_crouching then
                    if new_state then
                        flags = bit_bor( flags, 4 )
                        pl:AddFlags( 4 )
                    else
                        flags = bit_band( flags, -5 )
                        pl:RemoveFlags( 4 )
                    end
                end
            end

            players_water_jumping[ pl ] = bit_band( flags, 8 ) ~= 0
            players_in_train[ pl ] = bit_band( flags, 16 ) ~= 0

            local is_under_rain = bit_band( flags, 32 ) ~= 0
            if rawget( players_under_rain, pl ) ~= is_under_rain then
                local new_state = hook_Run( "ash.player.UnderRain", pl, is_under_rain ) or is_under_rain
                players_under_rain[ pl ] = is_under_rain

                if new_state ~= is_under_rain then
                    if new_state then
                        flags = bit_bor( flags, 32 )
                        pl:AddFlags( 32 )
                    else
                        flags = bit_band( flags, -33 )
                        pl:RemoveFlags( 32 )
                    end
                end
            end

            local is_frozen = bit_band( flags, 64 ) ~= 0
            if rawget( players_frozen, pl ) ~= is_frozen then
                local new_state = hook_Run( "ash.player.Frozen", pl, is_frozen ) or is_frozen
                players_frozen[ pl ] = is_frozen

                if new_state ~= is_frozen then
                    if new_state then
                        flags = bit_bor( flags, 64 )
                        pl:AddFlags( 64 )
                    else
                        flags = bit_band( flags, -65 )
                        pl:RemoveFlags( 64 )
                    end
                end
            end

            local in_water = bit_band( flags, 1024 ) ~= 0
            if rawget( players_in_water, pl ) ~= in_water then
                local new_state = hook_Run( "ash.player.InWater", pl, in_water ) or in_water
                players_in_water[ pl ] = in_water

                if new_state ~= in_water then
                    if new_state then
                        flags = bit_bor( flags, 1024 )
                        pl:AddFlags( 1024 )
                    else
                        flags = bit_band( flags, -1025 )
                        pl:RemoveFlags( 1024 )
                    end
                end
            end
        end

        local angles = Player_GetRenderAngles( pl )
        if rawget( player_angles, pl ) ~= angles then
            hook_Run( "ash.player.Angles", pl, player_angles[ pl ], angles )
            player_angles[ pl ] = angles
        end

        local weapon = ash_player.getActiveWeapon( pl )
        if weapon ~= nil and Entity_IsValid( weapon ) then
            local hold_type = weapon:GetHoldType() or "normal"
            if rawget( player_holdtypes, pl ) ~= hold_type then
                hook_Run( "ash.player.HoldType", pl, player_holdtypes[ pl ], hold_type )
                player_holdtypes[ pl ] = hold_type
            end
        end
    end, PRE_HOOK )

end

do

    local UserCommand_GetMouseWheel = UserCommand.GetMouseWheel
    local UserCommand_GetViewAngles = UserCommand.GetViewAngles
    local UserCommand_GetButtons = UserCommand.GetButtons
    local UserCommand_GetImpulse = UserCommand.GetImpulse
    local UserCommand_GetMouseX = UserCommand.GetMouseX
    local UserCommand_GetMouseY = UserCommand.GetMouseY

    ---@type table<Player, Angle>
    local player_view_angles = {}

    setmetatable( player_view_angles, {
        ---@param pl Player
        __index = function( self, pl )
            return pl:EyeAngles()
        end,
        __mode = "k"
    } )

    gc.setup( player_view_angles, "Player" )

    --- [SHARED]
    ---
    --- Returns the player's view angles (eye angles) that client requires.
    ---
    ---@param pl Player
    ---@return Angle view_angles
    function ash_player.getViewAngles( pl )
        return player_view_angles[ pl ]
    end

    ---@type integer[]
    local in_keys = {}

    for i = 0, 24, 1 do
        in_keys[ i ] = 2 ^ i
    end

    if CLIENT then

        hook.Add( "PlayerNW2Changed", "NW2Sync", function( pl, key, _, keys )
            if key == "m_iPlayerKeys" then
                if rawget( players_keys, pl ) == keys then return end

                local pressed_keys = players_key_states[ pl ]

                for i = 0, 24, 1 do
                    local in_key = in_keys[ i ]

                    local key_state = bit_band( keys, in_key ) ~= 0
                    if pressed_keys[ in_key ] ~= key_state then
                        pressed_keys[ in_key ] = key_state
                        hook_Run( "ash.player.Key", pl, in_key, key_state )
                    end
                end
            end
        end, PRE_HOOK )

    end

    ---@type table<Player, number>
    local fake_wheels = {}

    setmetatable( fake_wheels, {
        __index = function( self, pl )
            self[ pl ] = 0
            return 0
        end,
        __mode = "k"
    } )

    gc.setup( fake_wheels, "Player" )

    ---@param pl Player
    ---@param key_code KEY
    hook.Add( "PlayerButtonDown", "sadasd", function( pl, key_code )
        if key_code == 49 --[[ - ]] or key_code == 50 --[[ + ]] then
            fake_wheels[ pl ] = (key_code == 50) and 1 or -1
        end
    end, PRE_HOOK )

    ---@param pl Player
    ---@param cmd CUserCmd
    hook.Add( "StartCommand", "InputCapture", function( pl, cmd )
        local keys = UserCommand_GetButtons( cmd )
        if players_keys[ pl ] ~= keys then
            local pressed_keys = players_key_states[ pl ]
            players_keys[ pl ] = keys

            for i = 0, 24, 1 do
                local in_key = in_keys[ i ]

                local key_state = bit_band( keys, in_key ) ~= 0
                if pressed_keys[ in_key ] ~= key_state then
                    pressed_keys[ in_key ] = key_state
                    hook_Run( "ash.player.Key", pl, in_key, key_state )
                end
            end
        end

        local mouse_wheel = UserCommand_GetMouseWheel( cmd )
        if mouse_wheel == 0 then
            local fake_wheel = fake_wheels[ pl ]
            if fake_wheel ~= 0 then
                fake_wheels[ pl ] = 0
                mouse_wheel = fake_wheel
                cmd:SetMouseWheel( fake_wheel )
            end
        end

        if mouse_wheel ~= 0 then
            hook_Run( "ash.player.MouseWheel", pl, mouse_wheel )
        end

        local impulse = UserCommand_GetImpulse( cmd )
        if impulse ~= 0 then
            if hook_Run( "ash.player.Impulse", pl, impulse ) == false then
                cmd:SetImpulse( 0 )
            end
        end

        local view_angles = UserCommand_GetViewAngles( cmd )
        if rawget( player_view_angles, pl ) ~= view_angles then
            player_view_angles[ pl ] = view_angles
            hook_Run( "ash.player.ViewAngles", pl, cmd, view_angles )
        end

        local x, y = UserCommand_GetMouseX( cmd ), UserCommand_GetMouseY( cmd )
        if x ~= 0 or y ~= 0 then
            hook_Run( "ash.player.Mouse", pl, cmd, x, y, view_angles )
        end
    end, PRE_HOOK )

end

do

    local UserCommand_ClearMovement = UserCommand.ClearMovement
    local UserCommand_ClearButtons = UserCommand.ClearButtons
    local UserCommand_SetImpulse = UserCommand.SetImpulse

    ---@param pl Player
    ---@param cmd CUserCmd
    ---@diagnostic disable-next-line: redundant-parameter
    hook.Add( "StartCommand", "MovementControl", function( _, pl, cmd )
        if hook_Run( "ash.player.ShouldMove", pl, cmd ) == false then
            UserCommand_SetImpulse( cmd, 0 )
            UserCommand_ClearMovement( cmd )
            UserCommand_ClearButtons( cmd )
        end
    end, POST_HOOK )

end

do

    local MoveData_SetMaxClientSpeed = MoveData.SetMaxClientSpeed
    local MoveData_SetMaxSpeed = MoveData.SetMaxSpeed

    local MoveData_GetVelocity = MoveData.GetVelocity
    local MoveData_SetVelocity = MoveData.SetVelocity

    local MoveData_GetMoveAngles = MoveData.GetMoveAngles

    local MoveData_GetOrigin = MoveData.GetOrigin
    local MoveData_SetOrigin = MoveData.SetOrigin

    local Angle_Forward = Angle.Forward
    local Angle_Right = Angle.Right
    local Angle_Up = Angle.Up

    local Vector_Add = Vector.Add

    local math_max = math.max

    --- [SHARED]
    ---
    --- Checks if the player is in noclip.
    ---
    ---@param pl Player
    ---@return boolean is_in_noclip
    function ash_player.isInNoclip( pl )
        return ash_nw3_get( pl, "player.Noclip", false ) == true
    end

    ---@type table<Player, Vector>
    local directions = {}

    setmetatable( directions, {
        __index = function( self, pl )
            return Vector( 1, 0, 0 )
        end,
        __mode = "k"
    } )

    gc.setup( directions, "Player" )

    --- [SHARED]
    ---
    --- Gets the player's direction.
    ---
    ---@param pl Player
    ---@return Vector direction
    function ash_player.getDirection( pl )
        return directions[ pl ]
    end

    ---@alias ash.player.MoveState "standing" | "crouching" | "jumping" | "falling" | "swimming" | "wandering" | "running" | "walking" | string

    ---@type table<Player, ash.player.MoveState>
    local move_states = {}

    setmetatable( move_states, {
        __index = function()
            return "standing"
        end,
        __mode = "k"
    } )

    gc.setup( move_states, "Player" )

    --- [SHARED]
    ---
    --- Gets the player's current move state.
    ---
    ---@param pl Player
    ---@return ash.player.MoveState move_state
    function ash_player.getMoveState( pl )
        return move_states[ pl ]
    end

    ---@param pl Player
    ---@param mv CMoveData
    hook.Add( "FinishMove", "MovementCapture", function( pl, mv )
        local move_angles = MoveData_GetMoveAngles( mv )
        move_angles[ 1 ], move_angles[ 3 ] = 0, 0

        local direction = Vector( 0, 0, 0 )
        local keys = players_keys[ pl ]

        if bit_band( keys, 2 ) == 0 then     -- is not up
            if bit_band( keys, 4 ) ~= 0 then -- is down
                Vector_Add( direction, -Angle_Up( move_angles ) )
            end
        elseif bit_band( keys, 4 ) == 0 then -- is not down and is up
            Vector_Add( direction, Angle_Up( move_angles ) )
        end

        if bit_band( keys, 8 ) == 0 then      -- is not forward
            if bit_band( keys, 16 ) ~= 0 then -- is backward
                Vector_Add( direction, -Angle_Forward( move_angles ) )
            end
        elseif bit_band( keys, 16 ) == 0 then -- is not backward and is forward
            Vector_Add( direction, Angle_Forward( move_angles ) )
        end

        if bit_band( keys, 1024 ) == 0 then    -- is not right
            if bit_band( keys, 512 ) ~= 0 then -- is left
                Vector_Add( direction, -Angle_Right( move_angles ) )
            end
        elseif bit_band( keys, 512 ) == 0 then -- is not left and is right
            Vector_Add( direction, Angle_Right( move_angles ) )
        end

        directions[ pl ] = direction

        if Player_Alive( pl ) then
            move_states[ pl ] = hook_Run( "ash.player.MoveState", pl, mv, keys )
        else
            move_states[ pl ] = "standing"
        end
    end, PRE_HOOK )

    local IN_MOVE = bit_bor( IN_FORWARD, IN_MOVELEFT, IN_MOVERIGHT, IN_BACK )

    ---@param arguments string[]
    ---@param pl Player
    ---@param mv CMoveData
    ---@param buttons integer
    ---@return string
    hook.Add( "ash.player.MoveState", "DefaultStates", function( arguments, pl, mv, buttons )
        ---@type ash.player.MoveState | nil
        local move_state = arguments[ 2 ]

        if move_state == nil then
            if players_on_ground[ pl ] then
                if bit_band( buttons, 4 ) ~= 0 then     -- in duck
                    move_state = "crouching"
                elseif bit_band( buttons, 2 ) ~= 0 then -- in jump
                    move_state = "jumping"
                elseif bit_band( buttons, IN_MOVE ) ~= 0 then
                    if bit_band( buttons, 262144 ) ~= 0 then     -- in walk
                        move_state = "wandering"
                    elseif bit_band( buttons, 131072 ) ~= 0 then -- in run
                        move_state = "running"
                    else
                        move_state = "walking"
                    end
                else
                    move_state = "standing"
                end
            elseif entity_getWaterLevel( pl ) ~= 0 then
                move_state = "swimming"
            else
                move_state = "falling"
            end
        end

        return move_state
    end, POST_HOOK_RETURN )

    if SERVER then
        ---@param pl Player
        hook.Add( "ash.player.Tick", "i hopes garry got as painful death as it possible", function( pl )
            local move_type = players_move_type[ pl ]
            local player_speed = 0

            if move_type == 2 then -- walking
                local water_level = entity_getWaterLevel( pl )
                if players_on_ground[ pl ] then
                    player_speed = hook_Run( "ash.player.WalkSpeed", pl, players_keys[ pl ], players_crouching[ pl ], water_level ) or 200
                elseif water_level == 0 then
                    player_speed = hook_Run( "ash.player.FallSpeed", pl, players_keys[ pl ], players_crouching[ pl ] ) or 10
                else
                    player_speed = hook_Run( "ash.player.SwimSpeed", pl, players_keys[ pl ], water_level ) or 150
                end
            elseif move_type == 9 then -- ladder movement
                player_speed = hook_Run( "ash.player.LadderSpeed", pl, players_keys[ pl ] ) or 150
            end

            if pl:GetRunSpeed() == player_speed then return end

            pl:SetSlowWalkSpeed( player_speed )
            pl:SetWalkSpeed( player_speed )
            pl:SetRunSpeed( player_speed )
            pl:SetMaxSpeed( player_speed )
        end, PRE_HOOK )
    end

    ---@param pl Player
    ---@param mv CMoveData
    ---@diagnostic disable-next-line: redundant-parameter
    hook.Add( "Move", "SpeedController", function( arguments, pl, mv )
        if players_in_vehicle[ pl ] then return end

        -- noclip must win over any other Move hook, otherwise the engine walk code runs (gravity) for that tick
        if ash_player.isInNoclip( pl ) then -- noclip movement
            local player_speed = hook_Run( "ash.player.NoclipSpeed", pl, players_keys[ pl ] ) or 1000

            MoveData_SetMaxClientSpeed( mv, player_speed )
            MoveData_SetMaxSpeed( mv, player_speed )

            local origin = MoveData_GetOrigin( mv )
            local velocity = (((directions[ pl ] or vector_origin) * player_speed) - MoveData_GetVelocity( mv )) * tick_interval

            MoveData_SetVelocity( mv, velocity )

            Vector_Add( origin, velocity )
            MoveData_SetOrigin( mv, origin )

            return true
        end

        local suppress_engine = arguments[ 2 ]
        if suppress_engine ~= nil then
            return suppress_engine
        end
    end, POST_HOOK_RETURN )

    if SERVER then

        local Player_PrintMessage = Player.PrintMessage

        local string_format = string.format
        local math_snap = math.snap
        local math_min = math.min

        ---@param pl Player
        ---@param wheel number
        hook.Add( "ash.player.MouseWheel", "NoclipSpeed", function( pl, wheel )
            if ash_player.isInNoclip( pl ) then
                if ash_player.isInVehicle( pl ) then return end

                local noclip_speed = Entity_GetNW2Var( pl, "m_fNoclipSpeed", 500 )
                local in_keys = players_keys[ pl ]

                if bit_band( in_keys, 262144 ) ~= 0 then
                    noclip_speed = noclip_speed + wheel
                elseif bit_band( in_keys, 131072 ) ~= 0 then
                    noclip_speed = math_snap( noclip_speed + wheel * 500, 100 )
                elseif wheel > 0 then
                    if noclip_speed >= 100 then
                        noclip_speed = math_snap( noclip_speed + wheel * 100, 100 )
                    elseif noclip_speed >= 10 then
                        noclip_speed = math_snap( noclip_speed + wheel * 10, 10 )
                    else
                        noclip_speed = noclip_speed + wheel
                    end
                elseif noclip_speed > 100 then
                    noclip_speed = math_snap( noclip_speed + wheel * 100, 100 )
                elseif noclip_speed > 10 then
                    noclip_speed = math_snap( noclip_speed + wheel * 10, 10 )
                else
                    noclip_speed = noclip_speed + wheel
                end

                noclip_speed = math_min( 10000, math_max( 0, noclip_speed ) )

                Entity_SetNW2Var( pl, "m_fNoclipSpeed", noclip_speed )
                Player_PrintMessage( pl, 4, string_format( "Noclip Speed: %d ups", noclip_speed ) )
            end
        end, PRE_HOOK )

        hook.Add( "ash.player.PreSpawn", "NoclipSpeed", function( pl )
            Entity_SetNW2Var( pl, "m_fNoclipSpeed", 500 )
        end, PRE_HOOK )

    end

    if CLIENT then

        hook.Add( "ash.player.ShouldDrawHUD", "NoclipHUD", function( pl, name )
            if name == "CHudWeaponSelection" and ash_player.isInNoclip( pl ) then
                return false
            end
        end )

    end

    hook.Add( "ash.player.NoclipSpeed", "Defaults", function( pl )
        return Entity_GetNW2Var( pl, "m_fNoclipSpeed", 500 )
    end )

    local side_keys = bit_bor( IN_MOVELEFT, IN_MOVERIGHT )

    hook.Add( "ash.player.WalkSpeed", "Defaults", function( pl, in_keys, is_crouching )
        if bit_band( in_keys, 262144 ) ~= 0 then -- in walk
            if is_crouching then
                -- slowly crawling
                return 60
            end

            if bit_band( in_keys, 8 ) == 0 then
                if bit_band( in_keys, 16 ) ~= 0 then
                    -- backward walking
                    return 80
                elseif bit_band( in_keys, side_keys ) ~= 0 then
                    -- side walking
                    return 60
                end
            end

            -- forward walking
            return 100
        elseif bit_band( in_keys, 131072 ) ~= 0 then -- in run
            if is_crouching then
                -- fast crawling
                return 120
            end

            if bit_band( in_keys, 8 ) == 0 then
                if bit_band( in_keys, 16 ) ~= 0 then
                    -- backward running
                    return 160
                elseif bit_band( in_keys, side_keys ) ~= 0 then
                    -- side running
                    return 170
                end
            end

            -- forward running
            return 300
        else
            if is_crouching then
                -- crawling
                return 80
            end

            if bit_band( in_keys, 8 ) == 0 then
                if bit_band( in_keys, 16 ) ~= 0 then
                    -- backward walking
                    return 140
                elseif bit_band( in_keys, side_keys ) ~= 0 then
                    -- side walking
                    return 160
                end
            end

            -- walking
            return 180
        end
    end )

    hook.Add( "ash.player.WalkSpeed", "DefaultModifiers", function( arguments, pl, in_keys, is_crouching, water_level )
        local speed = arguments[ 2 ] or 200

        if water_level == 3 then     -- walking underwater
            speed = speed * 0.25
        elseif water_level == 2 then -- walking waist-deep in water
            speed = speed * 0.5
        elseif water_level == 1 then -- walking in shallow water
            speed = speed * 0.6
        end

        return speed
    end, POST_HOOK_RETURN )

    hook.Add( "ash.player.SwimSpeed", "Defaults", function( pl, in_keys )
        if bit_band( in_keys, 262144 ) ~= 0 then     -- slowly swimming
            return 80
        elseif bit_band( in_keys, 131072 ) ~= 0 then -- fast swimming
            return 250
        else                                         -- swimming
            return 150
        end
    end )

    hook.Add( "ash.player.SwimSpeed", "DefaultModifiers", function( arguments, pl, in_keys, water_level )
        local speed = arguments[ 2 ] or 150

        if water_level == 3 then     -- swimming underwater
            speed = speed * 0.5 + 50
        elseif water_level == 2 then -- surface swimming
            speed = speed + 20
        end

        return speed
    end, POST_HOOK_RETURN )

    hook.Add( "ash.player.LadderSpeed", "Defaults", function( pl )
        return pl:GetLadderClimbSpeed()
    end )

end

do

    ---@param pl Player
    ---@param sound_data EmitSoundInfo
    ---@return boolean | nil
    hook.Add( "ash.player.EmitsSound", "StopDrowning", function( pl, sound_data )
        if entity_getWaterLevel( pl ) < 2 and sound_data.OriginalSoundName == "Player.DrownStart" then
            return false
        end
    end, PRE_HOOK_RETURN )

end

--- [SHARED]
---
--- Returns the distance the player can use an entity.
---
---@return number distance
function ash_player.getUseDistance( pl )
    return Entity_GetNW2Var( pl, "m_fUseDistance", 72 )
end

--- [SHARED]
---
--- Sets the distance the player can use an entity.
---
---@param pl Player
---@param distance number
function ash_player.setUseDistance( pl, distance )
    Entity_SetNW2Var( pl, "m_fUseDistance", distance )
end

do

    local entity_use = ash_entity.use

    ---@type table<Player, number>
    local usage_starts = {}

    gc.setTableRules( usage_starts, true )
    gc.setup( usage_starts, "Player" )

    --- [SHARED]
    ---
    --- Returns the amount of time the player has been using an entity.
    ---
    ---@param pl Player
    ---@return number seconds_in_use
    function ash_player.getUsageTime( pl )
        local usage_start = Entity_GetNW2Var( pl, "m_fUseStartTime", 0 )
        if usage_start == 0 then
            return 0
        else
            return CurTime() - usage_start
        end
    end

    hook.Add( "ash.player.Key", "UsageHandler", function( pl, in_key, is_pressed )
        if in_key == 32 then
            if is_pressed then
                local seleted_entity = hook_Run( "ash.player.SelectsUseEntity", pl )
                if seleted_entity ~= nil and Entity_IsValid( seleted_entity ) and hook_Run( "ash.player.ShouldUse", pl, seleted_entity ) ~= false then
                    entity_use( seleted_entity, pl, pl, hook_Run( "ash.player.SelectsUseType", pl, seleted_entity ) )
                    Entity_SetNW2Var( pl, "m_eUseEntity", seleted_entity )
                    Entity_SetNW2Var( pl, "m_fUseStartTime", CurTime() )

                    hook_Run( "ash.player.UsedEntity", pl, seleted_entity, true )
                end

                return
            end

            local seleted_entity = Entity_GetNW2Var( pl, "m_eUseEntity" )

            Entity_SetNW2Var( pl, "m_fUseStartTime", 0 )
            Entity_SetNW2Var( pl, "m_eUseEntity", nil )

            if seleted_entity ~= nil and Entity_IsValid( seleted_entity ) then
                hook_Run( "ash.player.UsedEntity", pl, seleted_entity, false )
            end
        end
    end, PRE_HOOK )

end

hook.Add( "ash.entity.WaterLevel", "WaterLevel", function( entity, old, new )
    if entity:IsPlayer() then
        hook_Run( "ash.player.WaterLevel", entity, old, new )
    end
end, PRE_HOOK )

hook.Add( "FindUseEntity", "DisableDefaultUse", debug.fempty, PRE_HOOK_RETURN )

hook.Add( "PlayerUse", "DisableDefaultUse", function( pl, entity )
    return false
end, PRE_HOOK_RETURN )

hook.Add( "PlayerShouldTakeDamage", "DamageHandler", function( arguments )
    return arguments[ 2 ] ~= false
end, POST_HOOK_RETURN )

do

    local Entity_SetMoveType = Entity.SetMoveType

    ---@type TraceResult
    local trace_result = {}

    ---@type HullTrace
    local trace = {
        mask = MASK_PLAYERSOLID,
        output = trace_result,
    }

    local in_call = false

    local unstuck_offsets = {}

    for distance = 16, 128, 16 do
        unstuck_offsets[ #unstuck_offsets + 1 ] = Vector( 0, 0, distance )
        unstuck_offsets[ #unstuck_offsets + 1 ] = Vector( 0, 0, -distance )

        for yaw = 0, 315, 45 do
            local direction = Angle( 0, yaw, 0 ):Forward()
            unstuck_offsets[ #unstuck_offsets + 1 ] = direction * distance
            unstuck_offsets[ #unstuck_offsets + 1 ] = direction * distance + Vector( 0, 0, distance )
        end
    end

    ---@param pl Player
    ---@param position Vector
    ---@return boolean
    local function is_hull_free( pl, position )
        trace.start = position
        trace.endpos = position
        trace.mins, trace.maxs = pl:GetCollisionBounds()
        trace.filter = pl

        util.TraceHull( trace )
        return not trace_result.StartSolid
    end

    --- Finds a position near the player where their hull is not inside of anything, dropped to the ground if it's close.
    ---@param pl Player
    ---@return Vector | nil
    local function find_exit_position( pl )
        local origin = pl:GetPos()
        local position

        if is_hull_free( pl, origin ) then
            position = origin
        else
            for i = 1, #unstuck_offsets do
                local candidate = origin + unstuck_offsets[ i ]
                if is_hull_free( pl, candidate ) then
                    position = candidate
                    break
                end
            end
        end

        if position == nil then
            return nil
        end

        trace.start = position
        trace.endpos = position - Vector( 0, 0, 128 )

        util.TraceHull( trace )

        if trace_result.Hit and not trace_result.StartSolid then
            return trace_result.HitPos * 1
        end

        return position
    end

    ---@param pl Player
    hook.Add( "PlayerNoClip", "NoclipController", function( pl )
        if in_call then return end

        -- the server owns the noclip state; a client-side guess that the server rejects
        -- never gets corrected and desyncs prediction (rubberbanding / falling)
        if CLIENT then return false end

        local previous_value = ash_player.isInNoclip( pl ) == true
        local requested = not previous_value
        local value = false

        if requested and Player_Alive( pl ) then
            if hook_Run( "ash.player.CanNoclip", pl ) ~= true then
                in_call = true

                local success, result = pcall( hook_Run, "PlayerNoClip", pl, requested )
                in_call = false

                if success then
                    if result then
                        value = requested
                    else
                        value = false
                    end
                else
                    ErrorNoHalt( result .. "\n" )
                end
            else
                value = true
            end
        end

        local exit_position

        if previous_value and not value and Player_Alive( pl ) then
            exit_position = find_exit_position( pl )

            if exit_position == nil then
                pl:ChatPrint( "You can't leave noclip here, move out of the wall first." )
                return false
            end
        end

        ash_nw3_set( pl, "player.Noclip", value )
        Entity_SetMoveType( pl, value and 8 or 2 )

        if exit_position ~= nil then
            setTimeout( function()
                if IsValid( pl ) then
                    pl:SetPos( exit_position )
                    pl:SetLocalVelocity( vector_origin )
                end
            end )
        end

        return false
    end, PRE_HOOK_RETURN )

    hook.Add( "ash.player.animator.PlaybackRate", "NoclipController", function( pl )
        if ash_player.isInNoclip( pl ) then
            return 0
        end
    end )

    ---@param pl Player
    hook.Add( "ash.player.Spawn", "NoclipController", function( pl )
        ash_nw3_set( pl, "player.Noclip", false )
        Entity_SetMoveType( pl, 2 )
    end, PRE_HOOK )

end

---@type ash.player.animator
local animator = include( "animator.lua", ash_player )

do

    local Entity_GetCollisionBounds = Entity.GetCollisionBounds
    local math_min = math.min

    ---@type ash.trace.Output
    ---@diagnostic disable-next-line: missing-fields
    local trace_result = {}

    ---@type ash.trace.Params
    local trace = {
        output = trace_result
    }

    local temp_vector = Vector( 0, 0, 0 )

    local function perform_trace( pl, speed )
        trace.mins, trace.maxs = Entity_GetCollisionBounds( pl )
        trace.filter = pl

        temp_vector[ 3 ] = speed

        local start = pl:GetPos()
        trace.start = start
        trace.endpos = start + temp_vector

        trace_cast( trace )
    end

    hook.Add( "OnPlayerHitGround", "LandingHandler", function( pl, _, __, fall_speed )
        fall_speed = -fall_speed
        perform_trace( pl, fall_speed )
        hook_Run( "ash.player.Landed", pl, fall_speed, false, trace_result )
    end, PRE_HOOK )

    hook.Add( "ash.player.WaterLevel", "LandingHandler", function( pl, old, new )
        if players_on_ground[ pl ] or players_in_water[ pl ] or old > new then return end

        local fall_speed = math_min( 0, animator.getVelocity( pl )[ 3 ] )
        perform_trace( pl, fall_speed )

        hook_Run( "ash.player.Landed", pl, fall_speed, true, trace_result )
    end, PRE_HOOK )

end

do

    local Player_Nick = Player.Nick

    --- [SHARED]
    ---
    --- Gets the player's name.
    ---
    ---@param pl Player
    ---@return string
    function ash_player.getName( pl )
        return Entity_GetNW2Var( pl, "m_sNickname", Player_Nick( pl ) )
    end

end

--- [SHARED]
---
--- Sets the player's name.
---
---@param pl Player
---@param name string
function ash_player.setName( pl, name )
    if ash_player.getName( pl ) == name then return end

    Entity_SetNW2Var( pl, "m_sNickname", name )
    hook_Run( "ash.player.Name", pl, name )
end

---@param pl Player
---@param damage_info CTakeDamageInfo
hook.Add( "ScalePlayerDamage", "DamageControl", function( pl, _, damage_info )
    if hook_Run( "ash.player.ShouldTakeDamage", pl, damage_info ) == false then
        return true
    end
end, PRE_HOOK_RETURN )

---@alias ash.player.GESTURE_SLOT integer
---| `0` Slot for weapon gestures
---| `1` Slot for grenade gestures
---| `2` Slot for jump gestures
---| `3` Slot for swimming gestures
---| `4` Slot for flinching gestures
---| `5` Slot for VCD gestures
---| `6` Slot for custom gestures

do

    local Player_AddVCDSequenceToGestureSlot = Player.AddVCDSequenceToGestureSlot
    local Player_AnimSetGestureWeight = Player.AnimSetGestureWeight
    local Player_AnimResetGestureSlot = Player.AnimResetGestureSlot
    local Player_AnimRestartGesture = Player.AnimRestartGesture

    local Entity_SelectWeightedSequence = Entity.SelectWeightedSequence
    local Entity_LookupSequence = Entity.LookupSequence

    --- [SHARED]
    ---
    --- Starts a player's gesture.
    ---
    ---@param pl Player
    ---@param slot ash.player.GESTURE_SLOT
    ---@param activity integer
    ---@param cycle? number
    ---@param auto_kill? boolean
    ---@param networked? boolean
    function ash_player.startGestureByActivity( pl, slot, activity, cycle, auto_kill, networked )
        if SERVER and networked ~= false then
            net.Start( "network" )
            net.WriteUInt( 3, 8 )
            net.WritePlayer( pl )
            net.WriteUInt( slot, 3 )
            net.WriteUInt( activity, 32 )
            net.WriteBool( auto_kill ~= false )
            net.WriteDouble( CurTime() )
            net.WriteFloat( cycle or 0 )
            net.Broadcast()
        end

        local sequence_id = Entity_SelectWeightedSequence( pl, activity )
        if sequence_id ~= nil and sequence_id > 0 then
            return Player_AddVCDSequenceToGestureSlot( pl, slot, sequence_id, cycle or 0, auto_kill )
        end

        return Player_AnimRestartGesture( pl, slot, activity, auto_kill )
    end

    --- [SHARED]
    ---
    --- Starts a player's gesture.
    ---
    ---@param pl Player
    ---@param slot ash.player.GESTURE_SLOT
    ---@param sequence_name string
    ---@param cycle? number
    ---@param auto_kill? boolean
    ---@param networked? boolean
    function ash_player.startGestureBySequence( pl, slot, sequence_name, cycle, auto_kill, networked )
        if SERVER and networked ~= false then
            net.Start( "network" )
            net.WriteUInt( 4, 8 )
            net.WritePlayer( pl )
            net.WriteUInt( slot, 3 )
            net.WriteString( sequence_name )
            net.WriteBool( auto_kill ~= false )
            net.WriteDouble( CurTime() )
            net.WriteFloat( cycle or 0 )
            net.Broadcast()
        end

        local sequence_id = Entity_LookupSequence( pl, sequence_name )
        if sequence_id ~= nil and sequence_id > 0 then
            return Player_AddVCDSequenceToGestureSlot( pl, slot, sequence_id, cycle or 0, auto_kill )
        end

        return Player_AnimResetGestureSlot( pl, slot )
    end

    --- [SHARED]
    ---
    --- Stops a player's gesture.
    ---
    ---@param pl Player
    ---@param slot ash.player.GESTURE_SLOT
    ---@param networked? boolean
    function ash_player.stopGesture( pl, slot, networked )
        if SERVER and networked ~= false then
            net.Start( "network" )
            net.WriteUInt( 5, 8 )
            net.WritePlayer( pl )
            net.WriteUInt( slot, 3 )
            net.Broadcast()
        end

        return Player_AnimResetGestureSlot( pl, slot )
    end

    --- [SHARED]
    ---
    --- Sets the weight of a player's gesture.
    ---
    ---@param pl Player
    ---@param slot ash.player.GESTURE_SLOT
    ---@param weight number
    ---@param networked boolean
    function ash_player.setGestureWeight( pl, slot, weight, networked )
        if SERVER and networked ~= false then
            net.Start( "network" )
            net.WriteUInt( 6, 8 )
            net.WritePlayer( pl )
            net.WriteUInt( slot, 3 )
            net.WriteFloat( weight )
            net.Broadcast()
        end

        return Player_AnimSetGestureWeight( pl, slot, weight )
    end

end

do

    ---@type table<Player, string>
    local holdtypes = {}

    setmetatable( holdtypes, {
        ---@param pl Player
        __index = function( self, pl )
            local wep = ash_player.getActiveWeapon( pl )
            if wep ~= nil and Entity_IsValid( wep ) then
                return wep:GetHoldType()
            end

            return "normal"
        end,
    } )

    hook.Add( "ash.player.SwitchedWeapon", "HoldTypeHandler", function( pl, _, wep )
        if wep ~= nil and Entity_IsValid( wep ) then
            holdtypes[ pl ] = wep:GetHoldType()
        end
    end, PRE_HOOK )

    --- [SHARED]
    ---
    --- Returns the player's hold type.
    ---
    ---@param pl Player
    ---@return string holdType
    function ash_player.getHoldType( pl )
        return holdtypes[ pl ]
    end

end

--- [SERVER]
---
--- Gets the player's voice volume scale.
---
---@param pl Player
---@return number scale
function ash_player.getVoiceVolumeScale( pl )
    return Entity_GetNW2Var( pl, "m_fVoiceVolumeScale", 1 )
end

--- [SHARED]
---
--- Sets the player's voice volume scale.
---
---@param pl Player
---@param scale number
function ash_player.setVoiceVolumeScale( pl, scale )
    Entity_SetNW2Var( pl, "m_fVoiceVolumeScale", scale )
end

--- [SHARED]
---
--- Returns the player's camera name.
---
---@param pl Player
---@return string name
function ash_player.getCamera( pl )
    return Entity_GetNW2Var( pl, "m_sCamera", "default" )
end

--- [SHARED]
---
--- Sets the player's camera name.
---
---@param pl Player
---@param name string
function ash_player.setCamera( pl, name )
    Entity_SetNW2Var( pl, "m_sCamera", name )
end

--- [SHARED]
---
--- Get player deaths
---
---@param pl Player
---@return number
function ash_player.getDeaths( pl )
    return Entity_GetNW2Int( pl, "ash.deaths", 0 )
end

--- [SHARED]
---
--- Set player deaths
---
---@param pl Player
---@param amount number
function ash_player.setDeaths( pl, amount )
    Entity_SetNW2Int( pl, "ash.deaths", amount )
end

--- [SHARED]
---
--- Get player frags
---
---@param pl Player
---@param include_players boolean
---@param include_npc? boolean
---@return number
function ash_player.getFrags( pl, include_players, include_npc )
    local amount = 0

    if include_players then
        amount = amount + Entity_GetNW2Int( pl, "ash.player.frags_player", 0 )
    end

    if include_npc then
        amount = amount + Entity_GetNW2Int( pl, "ash.player.frags_npc", 0 )
    end

    return amount
end

--- [SHARED]
---
--- Set player frags (player)
---
---@param pl Player
---@param amount number
function ash_player.setFragsPlayer( pl, amount )
    Entity_SetNW2Int( pl, "ash.player.frags_player", amount )
end

--- [SHARED]
---
--- Set player frags (NPC)
---
---@param pl Player
---@param amount number
function ash_player.setFragsNPC( pl, amount )
    Entity_SetNW2Int( pl, "ash.player.frags_npc", amount )
end

-- ---@param pl Player
-- ---@param is_local boolean
-- hook.Add( "ash.player.Initialized", "Sync", function( pl, is_local )
--     hook_Run( "ash.player.Sync", pl, is_local )
-- end )

-- https://steamcommunity.com/groups/thealium/memberslistxml/?xml=1

-- do


--     local function flatten_vector(dir, norm)
--         return dir - dir:Dot(norm) * norm
--     end

--     local function rotate_hull(mins, maxs, mat)
--         local mins = mat * mins
--         local maxs = mat * maxs

--         -- since we rotated the OBB, we need to get the actual min and max again
--         local min_mins = Vector(math.min(mins[1], maxs[1]), math.min(mins[2], maxs[2]), math.min(mins[3], maxs[3]))
--         local max_maxs = Vector(math.max(mins[1], maxs[1]), math.max(mins[2], maxs[2]), math.max(mins[3], maxs[3]))
--         return min_mins, max_maxs
--     end

--     local gravity_convar = GetConVar( "sv_gravity" )
--     local collision_ignore_flags = bit.bor( COLLISION_GROUP_WORLD, COLLISION_GROUP_WEAPON )

--     hook.Add("SetupMove", "gravityeditor_test", function(ply, mv, cmd)
--         ply:SetGravity( 1e-10 )

--         local gravity_velocity = physenv.GetGravity()

--         local gravity_direction = gravity_velocity:GetNormalized()

--         -- player on ground?
--         local mins, maxs = ply:GetHull()

--         local on_ground_table = {
--             start = mv:GetOrigin(),
--             endpos = mv:GetOrigin() - gravity_direction,
--             maxs = maxs * ply:GetModelScale(),
--             mins = mins * ply:GetModelScale(),
--             filter = function(e)
--                 return e ~= ply and bit.band(e:GetCollisionGroup(), collision_ignore_flags) == 0
--             end
--         }

--         local ground = util.TraceHull(on_ground_table)
--         --debugoverlay.Box(mv:GetOrigin(), mins, maxs, 0.1, Color(255, 255, 255, 0))

--         -- movement variables
--         local buttons = mv:GetButtons()
--         local jumped = ply:KeyPressed(IN_JUMP)
--         local crouch = bit.band(buttons, IN_DUCK) > 0
--         local sprint = bit.band(buttons, IN_SPEED) > 0
--         local walk = bit.band(buttons, IN_WALK) > 0
--         local gravity = Vector()
--         local damping = Vector()
--         local jump = Vector()
--         local forward = mv:GetForwardSpeed()
--         local side = mv:GetSideSpeed()
--         local rotated_dir = Vector()

--         -- stop crouch, we do our own
--         mv:SetButtons( bit.band( mv:GetButtons(), bit.bnot( IN_DUCK ) ))

--         -- if ply:KeyPressed(IN_DUCK) and !ply.HULL_CROUCHING then
--         --     mv:SetOrigin(mv:GetOrigin() + gravity_direction * ply.HULL_DATA[5][3] * 0.5)   --SCARY
--         --     ply:SetHull(rotate_hull(ply.HULL_DATA[3], ply.HULL_DATA[4], ply.HULL_MATRIX))
--         -- end

--         -- uncrouch detection code
--         -- if ply.HULL_CROUCHING and !crouch then
--         --     on_ground_table.endpos = mv:GetOrigin() + gravity_direction
--         --     on_ground_table.mins, on_ground_table.maxs = rotate_hull(ply.HULL_DATA[1] * ply:GetModelScale(), ply.HULL_DATA[2] * ply:GetModelScale(), ply.HULL_MATRIX)
--         --     local ground = util.TraceHull(on_ground_table)

--         --     if !ground.Hit then
--         --         ply:SetHull(rotate_hull(ply.HULL_DATA[1], ply.HULL_DATA[2], ply.HULL_MATRIX))

--         --         --extrude onto ground
--         --         on_ground_table.endpos = mv:GetOrigin() - gravity_direction * ply.HULL_DATA[5][3] * 0.5
--         --         local ground = util.TraceHull(on_ground_table)
--         --         mv:SetOrigin(ground.HitPos)
--         --         ply.HULL_CROUCHING = nil
--         --     else
--         --         crouch = true
--         --     end
--         -- elseif crouch then
--         --     ply.HULL_CROUCHING = true
--         -- end

--         -- movement calculations
--         if forward ~= 0 or side ~= 0 then
--             rotated_dir = flatten_vector( flatten_vector( ply:EyeAngles():Forward(), gravity_direction ), ground.HitNormal ):GetNormalized() * forward
--             rotated_dir = rotated_dir + flatten_vector( flatten_vector( ply:EyeAngles():Right(), gravity_direction ), ground.HitNormal ):GetNormalized() * side
--             rotated_dir = rotated_dir / math.sqrt( forward * forward + side * side )
--         end

--         if ground.Hit and ground.HitNormal:Dot( gravity_direction ) > 0.5 then  -- cant walk up >45 deg slopes
--             if crouch then
--                 rotated_dir = rotated_dir * ply:GetWalkSpeed() * ply:GetCrouchedWalkSpeed() * 10
--             else
--                 rotated_dir = rotated_dir * ( sprint and ply:GetRunSpeed() or ( walk and ply:GetSlowWalkSpeed() or ply:GetWalkSpeed() ) ) * 10
--             end

--             damping = flatten_vector( mv:GetVelocity(), ground.HitNormal ) * 10 -- 10x damping

--             if jumped then
--                 jump = gravity_direction * ply:GetJumpPower()
--                 mv:SetVelocity( flatten_vector( mv:GetVelocity(), gravity_direction ) )
--             end
--         else
--             rotated_dir = rotated_dir * 100 -- some arbitrary strafe value
--             gravity = gravity_velocity

--             -- gravity = --[[ply.HULL_MATRIX *]] Vector(0, 0, -(gravity_convar and gravity_convar:GetFloat() or 600))  -- physenv.GetGravity is a lil weird with gravity arrow so imma use the convar
--         end

--         -- unfuck player movement
--         mv:SetVelocity( mv:GetVelocity() + jump + (rotated_dir - damping + gravity ) * FrameTime() )

--         if ply:GetMoveType() ~= MOVETYPE_NOCLIP	then
--             mv:SetSideSpeed(0)  -- breaks swimming, Too Bad!
--             mv:SetForwardSpeed(0)
--         end

--         if ply:OnGround() then
--             ply:SetGroundEntity( NULL )
--         end
--     end, PRE_HOOK )

-- end

-- TODO: bone manipulation hooks

do
    local Entity_GetNW2Bool = Entity.GetNW2Bool

    hook.Add( "ash.entity.CanCollide", "DisableCollisionCorpse", function( entity1, entity2 )
        if entity2:IsPlayer() and Entity_GetNW2Bool( entity1, "ash.IsRagdoll", false ) then
            return false
        end
    end )
end

return ash_player
