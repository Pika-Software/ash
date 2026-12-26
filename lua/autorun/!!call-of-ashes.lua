assert( not ash, "'ash' won't support realtime reload." )
assert( dreamwork, "Failed to load 'ash', dreamwork is missing!" )

local _G = _G

---@type dreamwork.std
local std = dreamwork.std

local LUA_CLIENT = std.lua.client
local LUA_SERVER = std.lua.server

local ErrorNoHaltWithStack = _G.ErrorNoHaltWithStack

local setmetatable = std.setmetatable
local setTimeout = std.setTimeout
local setfenv = std.setfenv
local getfenv = std.getfenv
local xpcall = std.xpcall
local pcall = std.pcall

local isString = std.isString
local type = std.type

local debug = std.debug
local string = std.string
local table = std.table
local class = std.class
local path = std.path
local raw = std.raw
-- local fs = std.fs

local glua_cvars = _G.cvars
local glua_timer = _G.timer
local glua_util = _G.util
local glua_hook = _G.hook
local glua_file = _G.file
local glua_net = _G.net

local table_insert = table.insert
local table_remove = table.remove
local table_concat = table.concat

local string_format = string.format
local string_lower = string.lower
local string_match = string.match
local string_byte = string.byte
local string_sub = string.sub

local raw_pairs = raw.pairs

---TODO REPLACE WITH VFS
local file_Exists = glua_file.Exists
local file_IsDir = glua_file.IsDir
local file_Open = glua_file.Open
local file_Find = glua_file.Find

local base64 = std.codec.base64
local base64_encode = base64.encode
local base64_decode = base64.decode

local lzma = std.compress.lzma
local lzma_compress = lzma.compress
local lzma_decompress = lzma.decompress

local json = std.json
local json_serialize = json.serialize
local json_deserialize = json.deserialize

local vdf_deserialize = std.codec.vdf.deserialize

local SHA256_digest = std.crypto.SHA256.digest

--- Encode a table as unpadded base64(lzma(json)), for injection payloads.
---@param tbl table
---@return string
local function encode_payload( tbl )
    return base64_encode( lzma_compress( json_serialize( tbl ) ), { pad = false } )
end

local Addon = std.compress.GMA

local path_getDirectory = path.getDirectory
local Color = _G.Color

local hook_Add = glua_hook.Add
local hook_Run = glua_hook.Run

local watchdog_files = {}
local watchdog_files_map = {}
local watchdog_files_count = 0

local function watchdogCallback( pth )

end

local file_Time = file.Time

---TODO REPLACE WITH VFS WATCHDOG
---@param path_to_file string
---@param search_path string
---@return boolean
local function file_watchdog( path_to_file, search_path )
    if string_sub( path_to_file, 1, 1 ) == "/" then
        path_to_file = string_sub( path_to_file, 2 )
    end

    if not file_Exists( path_to_file, search_path ) then
        return false
    end

    if watchdog_files_map[ path_to_file ] then
        return false
    end

    watchdog_files_count = watchdog_files_count + 1


    local data = {
        path_to_file, search_path, file_Time( path_to_file, search_path )
    }

    watchdog_files_map[ path_to_file ] = data
    watchdog_files[ watchdog_files_count ] = data

    return true
end

timer.Create( "ash.file.think", 0.25, 0, function()
    for i = watchdog_files_count, 1, -1 do
        local v = watchdog_files[ i ]

        if v ~= nil then
            local path_to_file = v[ 1 ]
            local mount = v[ 2 ]

            if not file_Exists( path_to_file, mount ) then
                table.remove( watchdog_files, i )
            else
                local cur_time_file = file_Time( v[ 1 ], v[ 2 ] )
                if cur_time_file ~= v[ 3 ] then
                    v[ 3 ] = cur_time_file
                    if watchdogCallback ~= nil then
                        watchdogCallback( v[ 1 ] )
                    end
                end
            end
        end
    end
end )

---
--- The ash global namespace.
---
---@class ash : ash.Gamemode
---@field Name string
---@field Version string
---@field Author string
---@field Loaded boolean
ash = ash or {
    Name = "ash",
    Loaded = false,
    Version = "0.5.0",
    Author = "p1ka.eu",
    DedicatedServer = game.IsDedicated()
}

ash.Tag = string_lower( string_match( ash.Name, "[^%s%p]+" ) ) .. "@" .. ash.Version

--- [SHARED]
---
--- Throws an error with a formatted message.
---
---@param stack_level integer The stack level to blame, `1` is the function that calls `errorf`, `2` is its caller, and so on.
---@param dont_break boolean? If `true`, the error is only reported and the execution continues.
---@param fmt string The error message format.
---@param ... any The error message arguments to format/interpolate.
local function errorf( stack_level, dont_break, fmt, ... )
    local message = string_format( fmt, ... )

    -- `errorf` itself takes one level
    if dont_break then
        std.warn( message, stack_level + 1 )
        return
    end

    std.error( message, stack_level + 1 )
end

ash.errorf = errorf

setmetatable( ash, {
    __tostring = function( self )
        return string_format( "%s: %p", self.Tag, self )
    end
} )

---@type table<(string | integer), Color>
local color_scheme = {}
ash.Colors = color_scheme

do

    local to_col = std.color.toRGB

    for k, v in pairs( std.color.Scheme ) do
        color_scheme[ k ] = Color( to_col( v ) )
    end

end

color_scheme.ash_main = Color( 180, 120, 255 )

color_scheme.ash_white = Color( 255, 255, 255 )
color_scheme.ash_black = Color( 0, 0, 0 )
color_scheme.ash_red = Color( 220, 80, 80 )
color_scheme.ash_green = Color( 80, 200, 100 )
color_scheme.ash_blue = Color( 50, 150, 250 )
color_scheme.ash_yellow = Color( 220, 220, 80 )
color_scheme.ash_orange = Color( 255, 128, 0 )

color_scheme.ash_log = Color( 240, 240, 240 )
color_scheme.ash_time = Color( 100, 100, 100 )
color_scheme.ash_separator = Color( 150, 150, 150 )

color_scheme.ash_client = Color( 225, 170, 10 )
color_scheme.ash_server = Color( 5, 170, 250 )

setmetatable( color_scheme, {
    __index = function( self, value )
        if std.isNumber( value ) then
            local c = Color( value, value, value )
            self[ value ] = c
            return c
        end
    end
} )

local ash_main = color_scheme.ash_main

local logger = std.console.Logger( {
    color = std.color.fromRGB( ash_main.r, ash_main.g, ash_main.b ),
    title = ash.Tag,
    interpolation = false
} )

-- local logger = std.console.Logger( {
--     color = ash_main,
--     title = ash.Tag,
--     interpolation = false
-- } )

ash.Logger = logger

function ash.printTable( t )
    print( "{" )

    for k, v in raw_pairs( t ) do
        print( string_format( "\t[ %s ] = %s,", k, v ) )
    end

    print( "}" )
end

local active_gamemode = engine.ActiveGamemode()
ash.GamemodeName = active_gamemode

if not file_IsDir( active_gamemode .. "/gamemode", "LUA" ) then
    logger:error( "Could not find gamemode '%s', exiting...", active_gamemode )
    return
end

ash.ChainFile = "ash/" .. active_gamemode .. "_chain.lua"
ash.WorkshopFile = "ash/" .. active_gamemode .. "_workshop.lua"
ash.ChecksumFile = "ash/" .. active_gamemode .. "_checksums.lua"

local DEBUG
do

    local developer = std.console.Variable.get( "developer", "integer" )

    DEBUG = developer.value ~= 0
    ash.Debug = DEBUG

    developer:attach( function( _, value )
        DEBUG = value ~= 0
        ash.Debug = DEBUG
    end )
end

---@class ash.ErrorData
---@field name string
---@field message string
---@field size number
---@field stack debuginfo[]

-- ---@param message string | ash.ErrorData
-- ---@return ash.ErrorData
-- local function error_handler( message )
--     if isString( message ) then
--         ---@cast message string
--         local stack, stack_size = debug.getstack( 3 )

--         local short_src = stack[ 1 ].source

--         return {
--             name = string_match( short_src, "^@?[^/]+/([^/]+)" ) or short_src,
--             message = message,
--             size = stack_size,
--             stack = stack
--         }
--     end

--     ---@cast message ash.ErrorData
--     return message
-- end

local error_display
do
    local msgc = _G.MsgC
    local engine_consoleMessageColored = function( msg, color )
        msgc( color, msg )
    end

    local err_color = color_scheme.error

    ---@param message ash.ErrorData | string
    function error_display( message )
        if message == nil then
            engine_consoleMessageColored( "Unknown error.\n", err_color )
            return
        end

        if isString( message ) then
            ---@cast message string
            engine_consoleMessageColored( message .. "\n", err_color )
            return
        end

        ---@cast message ash.ErrorData

        local strings = { "\n[" .. message.name .. "] " .. message.message }
        local stack = message.stack
        local size = 1

        while true do
            local info = stack[ size + 1 ]
            if info == nil then
                break
            end

            size = size + 1
            strings[ size ] = table_concat( { string.rep( " ", size ), (size - 1), ". ", info.name or "unknown", " - ", info.short_src or "unknown", ":", info.currentline or -1 } )
        end

        size = size + 1
        strings[ size ] = "\n\n"

        engine_consoleMessageColored( table_concat( strings, "\n", 1, size ), err_color )
    end

end

---@type table<string, string>
local client_checksums = {}
local clientFileSend

if LUA_SERVER then

    local AddCSLuaFile = _G.AddCSLuaFile
    local mount_point = "LUA"

    ---@param file_path string
    ---@param stack_level? integer
    ---@param dont_break? boolean
    ---@return boolean has_changes
    ---@return string lua_code
    ---@return string file_sha256
    function clientFileSend( file_path, stack_level, dont_break )
        if stack_level == nil then
            stack_level = 2
        else
            stack_level = stack_level + 1
        end

        local has_file, is_directory = file_Exists( file_path, "LUA" ), file_IsDir( file_path, mount_point )

        if not has_file then
            errorf( stack_level, dont_break, "File '%s' not found.", file_path )
            return false, "", ""
        end

        if is_directory then
            errorf( stack_level, dont_break, "File '%s' is a directory.", file_path )
            return false, "", ""
        end

        ---@type File
        ---@diagnostic disable-next-line: assign-type-mismatch
        local file_handler = file.Open( file_path, "rb", mount_point )

        if file_handler == nil then
            errorf( stack_level, dont_break, "File '%s' does not exist.", file_path )
            return false, "", ""
        end

        ---@cast file_handler File

        local lua_code = file_handler:Read( file_handler:Size() )
        file_handler:Close()

        if lua_code == nil or string_byte( lua_code, 1, 1 ) == nil then
            errorf( stack_level, dont_break, "File '%s' is empty.", file_path )
            return false, "", ""
        end

        ---@cast lua_code string

        local file_sha256 = SHA256_digest( lua_code .. "\0", true )

        if file_sha256 ~= client_checksums[ file_path ] then
            if pcall( AddCSLuaFile, file_path ) then
                logger:debug( "File '%s' with SHA-256 '%s' successfully sent to the client.", file_path, file_sha256 )
                client_checksums[ file_path ] = file_sha256

                if DEBUG then
                    if mount_point == "LUA" then
                        if not is_directory and has_file and file_watchdog( file_path, "LUA" ) then
                            logger:debug( "'%s' being watched for changes.", file_path )
                        end
                    end
                end

                return true, lua_code, file_sha256
            end

            errorf( stack_level, dont_break, "Failed to add file 'lua/%s' to the client.", file_path )
            return false, "", ""
        end

        return false, lua_code, file_sha256
    end

end

---@class ash.Gamemode
---@field Title string
---@field Name string
---@field Version string
---@field Maps string
---@field Logger dreamwork.std.console.Logger

if LUA_SERVER then

    file.CreateDir( "ash/injections" )

    do
        local files = file_Find( "ash/injections/*.dat", "DATA" )
        for i = 1, #files, 1 do
            glua_file.Delete( "ash/injections/" .. files[ i ] )
        end
    end

    ---@class ash.gamemode.Settings
    ---@field name string The name of ConVar.
    ---@field text string The title to show in game to describe this convar.
    ---@field help string The description text to show on the convar (in the console).
    ---@field type "Text" | "CheckBox" | "Numeric" VGUI element type. These are case-sensitive!
    ---@field replicate boolean Whether this convar should be replicated (networked) to clients automatically.
    ---@field dontcreate boolean Whether this convar should not be created, but still listed in the UI. Useful for engine convars.
    ---@field singleplayer boolean Whether this convar should show up for singleplayer, just having this key will enable it, it doesn't matter what the value is.
    ---@field default string The default value for the convar.

    ---@class ash.gamemode.Info
    ---@field name string
    ---@field title string
    ---@field base string
    ---@field maps string
    ---@field author string
    ---@field version string
    ---@field category "rp" | "pvp" | "pve" | "other" | string
    ---@field workshopid string
    ---@field menusystem boolean
    ---@field settings ash.gamemode.Settings[]

    --- [SERVER]
    ---
    --- Parse a gamemode file and return the gamemode info.
    ---
    ---@param name string
    ---@return ash.gamemode.Info | nil
    ---@return string | nil
    function ash.parse( name )
        local file_path = "gamemodes/" .. name .. "/" .. name .. ".txt"
        if not file_Exists( file_path, "GAME" ) then
            return nil, string_format( "could not find file '%s'", file_path )
        end

        ---@type File | nil
        ---@diagnostic disable-next-line: assign-type-mismatch
        local file_handler = file_Open( file_path, "rb", "GAME" )
        if file_handler == nil then
            return nil, string_format( "could not open file '%s'", file_path )
        end

        local file_content = file_handler:Read( file_handler:Size() )
        file_handler:Close()

        if file_content == nil or string_byte( file_content, 1, 1 ) == nil then
            return nil, string_format( "file '%s' is empty", file_path )
        end

        local ok, gamemode_info = pcall( vdf_deserialize, file_content, false, false )
        if not ok or gamemode_info == nil or not istable( gamemode_info ) then
            return nil, string_format( "could not parse file '%s'", file_path )
        end

        gamemode_info.name = name

        if gamemode_info.title == nil then
            gamemode_info.title = name
        end

        if gamemode_info.base == nil then
            gamemode_info.base = "base"
        end

        if gamemode_info.maps == nil then
            gamemode_info.maps = "[%w_]+"
        end

        if gamemode_info.author == nil then
            gamemode_info.author = "unknown"
        end

        if gamemode_info.version == nil then
            gamemode_info.version = "0.1.0"
        end

        if gamemode_info.category == nil then
            gamemode_info.category = "other"
        end

        if gamemode_info.workshopid == nil then
            gamemode_info.workshopid = 0
        else
            gamemode_info.workshopid = tostring( gamemode_info.workshopid )
        end

        if gamemode_info.menusystem == nil then
            gamemode_info.menusystem = false
        else
            gamemode_info.menusystem = std.toboolean( gamemode_info.menusystem )
        end

        -- TODO: settings

        return gamemode_info
    end

    --- [SERVER]
    ---
    --- Get the chain of ash gamemodes.
    ---
    ---@param gamemode_base string
    ---@return ash.gamemode.Info[] | nil
    ---@return nil | string
    function ash.chain( gamemode_base )
        local gamemode_info, err_msg = ash.parse( gamemode_base )

        ---@type ash.gamemode.Info[]
        local chain = {}

        ::ash_lookup_loop::

        if gamemode_info == nil then
            return nil, err_msg
        end

        gamemode_base = gamemode_info.base

        if gamemode_base == "base" then
            return nil, "current gamemode is not based on ash"
        end

        table_insert( chain, gamemode_info )

        if gamemode_base ~= "ash" then
            gamemode_info, err_msg = ash.parse( gamemode_base )
            goto ash_lookup_loop
        end

        do

            local ash_info = ash.parse( "ash" )
            ash_info.name = "ash"
            ash_info.author = ash.Author
            ash_info.version = ash.Version
            table_insert( chain, ash_info )

        end

        return chain, nil
    end

    do

        local chain, err_msg = ash.chain( active_gamemode )
        if chain == nil then
            logger:warn( "Tethering failed: %s", err_msg )
            return
        end

        logger:info( "Tethering completed, gamemode chain received!" )
        ---@cast chain ash.gamemode.Info[]

        ash.Chain = chain

    end

    do

        ---@param folder_path string
        local function folder_send( folder_path )
            local _, directory = file_Find( folder_path .. "*", "LUA" )
            for i = 1, #directory, 1 do
                local directory_path = folder_path .. directory[ i ]

                local cl_init_path = directory_path .. "/cl_init.lua"
                if file_Exists( cl_init_path, "LUA" ) then
                    clientFileSend( cl_init_path, 2, true )
                end

                local shared_path = directory_path .. "/shared.lua"
                if file_Exists( shared_path, "LUA" ) then
                    clientFileSend( shared_path, 2, true )
                end

                folder_send( directory_path .. "/" )
            end
        end

        local function resend( chain )
            for i = #chain, 1, -1 do
                folder_send( chain[ i ].name .. "/gamemode/modules/" )
            end
        end

        --- [SERVER]
        ---
        --- Resend all files to clients.
        ---
        function ash.resend()
            xpcall( resend, error_display, ash.Chain )
        end

    end

    --- [SERVER]
    ---
    --- Rebuild ash gamemode.
    ---
    ---@param is_post_init boolean
    function ash.rebuild( is_post_init )
        local chain = ash.Chain

        local injection_name = active_gamemode .. "_" .. std.uuid.unique( function( uuid_str )
            return not file_Exists( "ash/injections/" .. active_gamemode .. "_" .. uuid_str .. ".gma", "DATA" )
        end ) .. ".gma"

        local addon = Addon()
        addon.title = injection_name
        addon.description = "A magical injection into the game to bang greedy, fat f*ck Garry Newman."
        addon.author = ash.Author

        if LUA_SERVER then
            if is_post_init then
                addon:addFile( "lua/" .. ash.WorkshopFile, "return \"" .. encode_payload( ash.getWorkshopDL() ) .. "\"" )
                addon:addFile( "lua/" .. ash.ChecksumFile, "return \"" .. encode_payload( client_checksums ) .. "\"" )
            else
                addon:addFile( "lua/" .. ash.ChainFile, "return \"" .. encode_payload( chain ) .. "\"" )
                addon:addFile( "lua/" .. active_gamemode .. "/gamemode/cl_init.lua", "include( \"ash/cl_init.lua\" )" )
                addon:addFile( "lua/" .. active_gamemode .. "/gamemode/init.lua", "include( \"ash/init.lua\" )" )
            end
        end

        if not is_post_init then

            ---@param name string
            ---@param path_to string
            local function bake_content( name, path_to )
                local parent_path = "gamemodes/" .. name .. "/content/" .. path_to
                local files, directories = file_Find( parent_path .. "*", "GAME" )

                for i = 1, #files, 1 do
                    local file_name = files[ i ]
                    if not file_Exists( path_to .. file_name, "GAME" ) then
                        ---@type File | nil
                        ---@diagnostic disable-next-line: assign-type-mismatch
                        local file_handler = file_Open( path_getDirectory( parent_path, true ) .. file_name, "rb", "GAME" )
                        if file_handler ~= nil then
                            addon:addFile( path_to .. file_name, file_handler:Read( file_handler:Size() ) )
                            file_handler:Close()
                        end
                    end
                end

                for i = 1, #directories, 1 do
                    bake_content( name, path_to .. directories[ i ] .. "/" )
                end
            end

            for i = 1, #chain, 1 do
                bake_content( chain[ i ].name, "" )
            end

        end

        local file_path, err_msg

        if addon.file_count == 0 then
            err_msg = "no files to inject (gma would be empty)"
        else
            for i = 1, addon.file_count, 1 do
                logger:debug( "File '%s' (%d) will be injected.", addon.files[ i ].path, i )
            end

            local injection_rel = "ash/injections/" .. injection_name

            ---@type File | nil
            ---@diagnostic disable-next-line: assign-type-mismatch
            local injection_handler = file_Open( injection_rel, "wb", "DATA" )
            if injection_handler == nil then
                err_msg = "could not open injection file"
            else
                injection_handler:Write( addon:compile() )
                injection_handler:Close()
                file_path = "data/" .. injection_rel
            end
        end

        if file_path ~= nil and not game.MountGMA( file_path ) then
            file_path, err_msg = nil, "could not mount injection"
        end

        if file_path == nil then
            if LUA_SERVER then
                logger:error( "Failed to build injection '%s', %s.", injection_name, err_msg )
            else
                logger:warn( "Failed to build injection '%s', %s.", injection_name, err_msg )
            end
        else
            logger:info( "Injection '%s' successfully injected!", injection_name )
        end
    end

    ---@type string[]
    local workshop_list = {}

    ---@type integer
    local workshop_length = 0

    --- [SERVER]
    ---
    --- Checks if a workshop item is in the content watcher list.
    ---
    ---@param wsid string
    ---@return boolean exists
    ---@return integer index
    function ash.isInWorkshopDL( wsid )
        for i = 1, workshop_length, 1 do
            if workshop_list[ i ] == wsid then
                return true, i
            end
        end

        return false, -1
    end

    --- [SERVER]
    ---
    --- Adds/removes a workshop item from the content watcher list.
    ---
    ---@param wsid string
    function ash.setWorkshopDL( wsid, item_state )
        if item_state then
            if not ash.isInWorkshopDL( wsid ) then
                logger:info( "Workshop item '%s' added to content watcher list.", wsid )
                workshop_length = workshop_length + 1
                workshop_list[ workshop_length ] = wsid
            end

            return
        end

        local exists, index = ash.isInWorkshopDL( wsid )
        if exists then
            logger:info( "Workshop item '%s' removed from content watcher list.", wsid )
            table.remove( workshop_list, index )
        end
    end

    --- [SERVER]
    ---
    --- Returns the content watcher list.
    ---
    ---@return string[] workshop_list
    ---@return integer workshop_length
    function ash.getWorkshopDL()
        return workshop_list, workshop_length
    end

    ash.rebuild( false )

end

if LUA_CLIENT then

    --- [CLIENT]
    ---
    --- Decode an info file.
    ---
    ---@param file_path string
    ---@return table | nil, string | nil
    function ash.infoFileDecode( file_path )
        if not file_Exists( file_path, "LUA" ) then
            return nil, string_format( "file '%s' does not exist", file_path )
        end

        local fn = CompileFile( file_path, false )
        if fn == nil then
            return nil, string_format( "failed to compile file '%s'", file_path )
        end

        -- script kiddy protection :p
        setfenv( fn, {} )

        local data_str = fn()

        if data_str == nil then
            return nil, string_format( "failed to run file '%s', no data :c", file_path )
        end

        if not isString( data_str ) then
            return nil, string_format( "failed to read file '%s', invalid data >:c", file_path )
        end

        local ok, decoded_data = pcall( base64_decode, data_str )
        if not ok or decoded_data == nil then
            return nil, string_format( "failed to decode file '%s', invalid data >:c", file_path )
        end

        ok, decoded_data = pcall( lzma_decompress, decoded_data )
        if not ok or decoded_data == nil then
            return nil, string_format( "failed to decompress file '%s', possibly data corruption :-c", file_path )
        end

        ok, decoded_data = pcall( json_deserialize, decoded_data )
        if not ok or decoded_data == nil or not istable( decoded_data ) then
            return nil, string_format( "failed to parse file '%s', possibly data corruption x_x", file_path )
        end

        return decoded_data
    end

    local chain, err_msg = ash.infoFileDecode( ash.ChainFile )
    if chain == nil then
        logger:error( "Satellite failed to receive gamemode '%s' information, %s", active_gamemode, err_msg )
        return
    end

    ---@cast chain ash.gamemode.Info[]

    if LUA_CLIENT then
        logger:debug( "Satellite successfully received information about the chain!" )
    end

    ---@type ash.gamemode.Info[]
    ash.Chain = chain

    client_checksums = ash.infoFileDecode( ash.ChecksumFile ) or client_checksums

    setmetatable( client_checksums, {
        __index = function( _, file_path )
            return file_path
        end
    } )

end

if ash.Chain == nil then return end

if _G[ active_gamemode ] == nil then
    local active_link = ash.Chain[ 1 ]
    if active_link == nil then return end

    local active_title = active_link.title
    local active_author = active_link.author

    _G[ active_gamemode ] = {
        Version = active_link.version,
        Author = active_author,
        Title = active_title,
        Maps = active_link.maps,
        Name = active_link.name,
        Logger = std.console.Logger( {
            title = active_gamemode .. "@" .. active_link.version,
            color = std.color.fromRGB( 255, 255, 255 ),
            interpolation = false
        } )
    }
end

---@class ash.Environment
local environment = {}
ash.Environment = environment

---@class ash.EnvironmentBlacklist
local environment_blacklist = {}
ash.EnvironmentBlacklist = environment_blacklist

setmetatable( environment, {
    __index = function( self, key )
        if environment_blacklist[ key ] then
            return nil
        end

        return _G[ key ]
    end
} )

environment.setTimeout = setTimeout
environment.console = std.console
environment.futures = std.futures
environment.sqlite = std.sqlite
environment.http = std.http.client
environment.string = string
environment.math = std.math
environment.table = table
environment.class = class
environment.debug = debug
environment.path = path

do
    local dw_gc = std.gc

    ---@class ash.gc : dreamwork.std.gc
    local ash_gc = setmetatable( {}, {
        __index = function( self, key )
            local v = dw_gc[ key ]

            if v ~= nil then
                rawset( self, key, v )
            end
            return v
        end,
    } )

    local gc_tables_entity = { [ -1 ] = {}, [ 0 ] = 0 }
    local gc_tables_entity_index = { [ -1 ] = {}, [ 0 ] = 0 }
    local gc_tables_player = { [ -1 ] = {}, [ 0 ] = 0 }
    local gc_tables_player_userid = { [ -1 ] = {}, [ 0 ] = 0 }
    local gc_tables_player_accountid = { [ -1 ] = {}, [ 0 ] = 0 }
    local gc_tables_player_steamid = { [ -1 ] = {}, [ 0 ] = 0 }
    local gc_tables_player_steamid64 = { [ -1 ] = {}, [ 0 ] = 0 }

    local gc_methods = {
        [ "Entity" ] = gc_tables_entity,
        [ "EntIndex" ] = gc_tables_entity_index,
        [ "Player" ] = gc_tables_player,
        [ "UserID" ] = gc_tables_player_userid,
        [ "SteamID" ] = gc_tables_player_steamid,
        [ "SteamID64" ] = gc_tables_player_steamid64,
        [ "AccountID" ] = gc_tables_player_accountid,
    }

    ---@param tbl table
    ---@param setup_type "Entity" | "EntIndex" | "UserID" | "Player" | "SteamID" | "SteamID64" | "AccountID"
    function ash_gc.setup( tbl, setup_type )
        local tbl_entity = gc_methods[ setup_type ]
        if tbl_entity == nil then return end

        if not tbl_entity[ -1 ][ tbl ] then
            local count = tbl_entity[ 0 ] + 1
            tbl_entity[ count ] = tbl
            tbl_entity[ 0 ] = count

            tbl_entity[ -1 ][ tbl ] = true
        end
    end

    local function removeFromTable( tbl, entity, get_method )
        local key

        if get_method then
            key = entity[ get_method ]( entity )
        else
            key = entity
        end

        for i = 1, tbl[ 0 ] do
            tbl[ i ][ key ] = nil
        end
    end

    hook.Add( "EntityRemoved", "ash.gc", function( entity, full_update )
        if full_update then
            return
        end

        removeFromTable( gc_tables_entity_index, entity, "EntIndex" )

        if entity:IsPlayer() then
            removeFromTable( gc_tables_player, entity )

            if not entity:IsBot() then
                removeFromTable( gc_tables_player_userid, entity, "UserID" )
                removeFromTable( gc_tables_player_accountid, entity, "AccountID" )
                removeFromTable( gc_tables_player_steamid, entity, "SteamID" )
                removeFromTable( gc_tables_player_steamid64, entity, "SteamID64" )
            end
        end
    end )

    environment.gc = ash_gc
end

environment.raw = raw

environment.printf = std.printf
environment.Color = Color

environment.DEBUG = DEBUG
environment._G = _G

environment.isfunction = std.isFunction
environment.isnumber = std.isNumber
environment.isbool = std.isBoolean
environment.isstring = isString

do

    local debug_getmetavalue = debug.getmetavalue

    function environment.type( value )
        return debug_getmetavalue( value, "MetaName" ) or type( value )
    end

end

local enviroment_metatable = {
    __index = environment,
    -- __newindex = debug.fempty
}

do

    local gamemode_Register = gamemode.Register

    ---@param it GM
    ---@param name string
    ---@param base_name string
    ---@diagnostic disable-next-line: duplicate-set-field
    function gamemode.Register( it, name, base_name )
        xpcall( glua_hook.Run, ErrorNoHaltWithStack, "GamemodeRegistered", name, it, base_name )
        return gamemode_Register( it, name, base_name )
    end

end

---@class ash.Module : dreamwork.std.Object
---@field __class ash.ModuleClass
---@field Name string The name of the module.
---@field Prefix string The prefix of the module.
---@field Location string The location of the module.
---@field EntryPoint string The entrypoint of the module.
---@field Networks? string[] The list of networks used by the module.
---@field ClientFiles? string[] The list of client files used by the module.
---@field Environment table The environment of the module.
---@field Result? any[] The result of the module execution.
---@field Error? string The error of the module execution.
---@field Time number The time of the module execution.
---@field Realm "shared" | "client" | "server" | "unknown" The execution realm of the module.
local Module = class.base( "ash.Module", false )

---@class ash.ModuleClass : ash.Module
---@field __base ash.Module
---@overload fun( name: string, location: string ): ash.Module
local ModuleClass = class.create( Module )
ash.Module = ModuleClass

---@protected
function Module:__tostring()
    return string_format( "%s: %p [%s]", type( self ), self, self.Name )
end

do

    local init_file = LUA_CLIENT and "/cl_init.lua" or "/init.lua"
    local os_clock = os.clock

    ---@param name string
    ---@param location string
    ---@protected
    function Module:__init( name, location )
        self.Prefix = name .. "::"
        self.Realm = "unknown"
        self.Time = os_clock()
        self.Name = name

        if file_Exists( location, "LUA" ) and file_IsDir( location, "LUA" ) then
            self.Location = location

            if LUA_SERVER then
                local client_path = location .. "/cl_init.lua"
                if file_Exists( client_path, "LUA" ) then
                    clientFileSend( client_path, 2, true )
                end

                local shared_path = location .. "/shared.lua"
                if file_Exists( shared_path, "LUA" ) then
                    clientFileSend( shared_path, 2, true )
                end
            end

            local entrypoint_path = location .. init_file
            if file_Exists( entrypoint_path, "LUA" ) then
                self.Realm = LUA_SERVER and "server" or "client"
            else

                entrypoint_path = location .. "/shared.lua"

                if file_Exists( entrypoint_path, "LUA" ) then
                    self.Realm = "shared"
                else

                    entrypoint_path = location .. "/cl_init.lua"

                    if LUA_SERVER and file_Exists( entrypoint_path, "LUA" ) and not file_IsDir( entrypoint_path, "LUA" ) then
                        self.Realm = "client"
                    end

                    self.Error = string_format( "entrypoint for '%s' not found", location )
                    return nil
                end

            end

            self.EntryPoint = entrypoint_path
            return
        end

        location = location .. ".lua"

        if file_Exists( location, "LUA" ) then
            if LUA_SERVER then
                clientFileSend( location, 2, true )
            end

            self.EntryPoint = location
            self.Location = location
            self.Realm = "shared"
            return
        end

        self.Error = string_format( "execution location '%s' not found", location )
    end

end

do

    local realm = LUA_SERVER and "server" or "client"

    --- [SHARED]
    ---
    --- Returns whether the module is executable.
    ---
    ---@return boolean
    function Module:isExecutable()
        local module_realm = self.Realm

        if module_realm == "unknown" then
            return false
        end

        if module_realm == "shared" then
            return true
        end

        return module_realm == realm
    end

end

--- [SHARED]
---
--- Returns whether the module is loaded.
---
---@return boolean is_loaded
function Module:isLoaded()
    return self.Environment ~= nil
end

--- [SHARED]
---
--- Returns whether the module is available.
---
---@return boolean is_available
function Module:isAvailable()
    return self.EntryPoint ~= nil
end

--- [SHARED]
---
--- Returns whether the module execution is failed.
---
---@return boolean is_failed
function Module:isFailed()
    return self.Error ~= nil
end

local path_perform

do

    local debug_getfmain = debug.getfmain
    local path_normalize = path.normalize

    ---@param file_path string
    ---@param stack_level? integer
    ---@return string file_path
    function path_perform( file_path, stack_level )
        if stack_level == nil then
            stack_level = 1
        end

        stack_level = stack_level + 1

        local uint8_1, uint8_2 = string_byte( file_path, 1, 2 )
        if uint8_1 == 0x2F --[[ / ]] then
            return string_sub( file_path, 2 )
        end

        local env = getfenv( debug_getfmain( stack_level ) or stack_level )

        if uint8_1 == 0x7E --[[ ~ ]] and uint8_2 == 0x2F --[[ / ]] then
            local home_path = env.__homedir

            if home_path == nil then
                error( "home directory not found", 2 )
            end

            return path_normalize( home_path .. string_sub( file_path, 2 ) )
        end

        local directory_path = env.__dir
        if directory_path == nil then
            error( "current directory not found", 2 )
        end

        return path_normalize( directory_path .. "/" .. file_path )
    end

end

if LUA_SERVER then

    --- [SHARED]
    ---
    --- Adds a file to the list of files to be sended to the client.
    ---
    ---@param file_path string
    function environment.AddCSLuaFile( file_path )
        clientFileSend( path_perform( file_path ), 2, false )
    end

    ash.send = environment.AddCSLuaFile

end

---@type table<string, string>
local client_contents = {}

local file_compile
do

    local loadstring = std.loadstring

    local compiler_fn

    if LUA_SERVER then
        local mount_point = "LUA"

        ---@param file_path string
        ---@param stack_level integer
        ---@return function
        function compiler_fn( file_path, stack_level )
            stack_level = stack_level + 1

            local has_file, is_directory = file_Exists( file_path, mount_point ), file_IsDir( file_path, mount_point )

            if not has_file then
                errorf( stack_level, false, "File '%s' not found.", file_path )
            end

            if is_directory then
                errorf( stack_level, false, "File '%s' is a directory.", file_path )
            end

            if DEBUG then
                if mount_point == "LUA" then
                    if not is_directory and has_file and file_watchdog( file_path, mount_point ) then
                        logger:debug( "'%s' being watched for changes.", file_path )
                    end
                end
            end

            ---@type File
            ---@diagnostic disable-next-line: assign-type-mismatch
            local file_handler = file.Open( file_path, "rb", mount_point )

            if file_handler == nil then
                local success, result = pcall( CompileFile, file_path, true )

                if not success or result == nil then
                    errorf( stack_level, false, "File '%s' compilation failed:\n %s.", file_path, result or "unknown error" )
                end

                ---@cast result function

                return result
            end

            local lua_code = file_handler:Read( file_handler:Size() )
            file_handler:Close()

            if string_byte( lua_code, 1, 1 ) == nil then
                errorf( stack_level, false, "File '%s' is empty.", file_path )
            end

            local success, result = pcall( loadstring, lua_code, file_path )
            if not success or result == nil then
                errorf( stack_level, false, "File '%s' compilation failed:\n %s.", file_path, result or "unknown error" )
            end

            ---@cast result function

            return result
        end

    elseif LUA_CLIENT then

        ---@param file_path string
        ---@param stack_level integer
        ---@return function
        function compiler_fn( file_path, stack_level )
            stack_level = stack_level + 1

            ---@type string | nil
            local lua_code = client_contents[ file_path ]
            if lua_code == nil then
                local success, result = pcall( CompileFile, file_path, true )
                if success and result ~= nil then
                    ---@cast result function
                    return result
                end

                ---@type File | nil
                ---@diagnostic disable-next-line: assign-type-mismatch
                local file_handler = file_Open( "cache/lua/" .. string_sub( client_checksums[ file_path ], 1, 40 ) .. ".lua", "rb", "MOD" )

                if file_handler == nil then
                    errorf( stack_level, false, "File '%s' does not exist.", file_path )
                end

                ---@cast file_handler File

                local compressed_data = file_handler:Read( file_handler:Size() )
                file_handler:Close()

                if compressed_data == nil or string_byte( compressed_data, 1, 1 ) == nil then
                    errorf( stack_level, false, "File '%s' is empty.", file_path )
                end

                ---@cast compressed_data string

                local ok, result = pcall( lzma_decompress, string_sub( compressed_data, 33 ) )
                lua_code = ok and result or nil
            end

            if lua_code == nil or string_byte( lua_code, 1, 1 ) == nil then
                errorf( stack_level, false, "File '%s' is empty.", file_path )
            end

            ---@cast lua_code string

            if SHA256_digest( lua_code, true ) ~= client_checksums[ file_path ] then
                errorf( stack_level, false, "File '%s' has been modified.", file_path )
            end

            local success, result = pcall( loadstring, lua_code, file_path )

            if not success or result == nil then
                errorf( stack_level, false, "File '%s' compilation failed:\n %s.", file_path, result or "unknown error" )
            end

            ---@cast result function

            return result
        end

    end

    ---@param file_path string
    ---@param file_environment table
    ---@param stack_level integer
    ---@return fun( ... ): ... fn
    ---@return table fn_environment
    function file_compile( file_path, file_environment, stack_level )
        stack_level = stack_level + 1

        local fn = compiler_fn( file_path, stack_level )

        ---@cast fn function

        local fn_environment = {
            __dir = path_getDirectory( file_path, false ),
            __file = file_path
        }

        setmetatable( fn_environment, {
            __index = file_environment,
            __newindex = file_environment
        } )

        setfenv( fn, fn_environment )
        return fn, fn_environment
    end

end

--- [SHARED]
---
--- Loads the module and compiles it with the given environment.
---
---@param stack_level integer
---@param enviroment table
function Module:load( stack_level, enviroment )
    if self.Environment ~= nil then return end

    local entry_point_path = self.EntryPoint
    if entry_point_path == nil then
        errorf( 2, false, "%s does not have an entry point.", self )
    end

    ---@cast entry_point_path string

    setmetatable( enviroment, enviroment_metatable )
    self.Environment = enviroment

    local success, result = pcall( file_compile( entry_point_path, enviroment, stack_level ) )

    if success then
        self.Result = result
    else
        self.Error = result
    end

    hook_Run( "ash.ModuleLoaded", self )
end

--- [SHARED]
---
--- Post-load operations for the module.
---
function Module:postload()
    if LUA_SERVER then

        local networks = self.Networks
        if networks ~= nil then
            local prefix = self.Prefix

            for i = 1, #networks, 1 do
                logger:debug( "Add network string %s", prefix .. networks[ i ] )

                glua_util.AddNetworkString( prefix .. networks[ i ] )
            end
        end

        local client_files = self.ClientFiles
        if client_files ~= nil then
            for i = 1, #client_files, 1 do
                local file_path = self.Location .. "/" .. client_files[ i ]
                if file_Exists( file_path, "lsv" ) and not file_IsDir( file_path, "lsv" ) then
                    clientFileSend( file_path, 2, true )
                else
                    logger:error( "Failed to send file '%s' to the client from '%s'.", file_path, self )
                end
            end
        end

    end
end

--- [SHARED]
---
--- Unloads the module.
---
function Module:unload()
    if self.Environment == nil then return end

    self.Environment = nil
    self.Result = nil
    self.Error = nil

    hook_Run( "ash.ModuleUnloaded", self )
    logger:debug( "'%s' unloaded.", self )
end

---@class ash.EntityModule : ash.Module
---@field __class ash.EntityModuleClass
local EntityModule = class.base( "ash.EntityModule", false, ModuleClass )
EntityModule.__init = Module.__init

---@class ash.EntityModuleClass : ash.EntityModule
---@field __base ash.EntityModule
---@overload fun( name: string, location: string ): ash.EntityModule
local EntityModuleClass = class.create( EntityModule )

---@class ash.WeaponModule : ash.Module
---@field __class ash.WeaponModuleClass
local WeaponModule = class.base( "ash.WeaponModule", false, ModuleClass )
WeaponModule.__init = Module.__init

---@class ash.WeaponModuleClass : ash.WeaponModule
---@field __base ash.WeaponModule
---@overload fun( name: string, location: string ): ash.WeaponModule
local WeaponModuleClass = class.create( WeaponModule )

do

    local sub_metatable = {
        __index = function( self, event_name )
            local identifiers = {}
            self[ event_name ] = identifiers
            return identifiers
        end
    }

    do

        ---@type table<ash.Module, table<string, any[]>>
        local hooks = {}

        setmetatable( hooks, {
            __index = function( self, module_object )
                local events = {}
                setmetatable( events, sub_metatable )
                self[ module_object ] = events
                return events
            end,
            __mode = "k"
        } )

        local hook_Remove = glua_hook.Remove

        local ash_hook = {}
        environment.hook = ash_hook

        ---@param event_name string
        ---@param identifier any
        ---@param fn function
        ---@param priority? integer
        function ash_hook.Add( event_name, identifier, fn, priority )
            if isString( identifier ) then
                local call_environment = getfenv( 2 )
                if call_environment ~= nil then
                    ---@type ash.Module | nil
                    local module_object = call_environment.MODULE
                    if module_object ~= nil then
                        local identifiers = hooks[ module_object ][ event_name ]

                        for i = #identifiers, 1, -1 do
                            if identifiers[ i ] == identifier then
                                table_remove( identifiers, i )
                                break
                            end
                        end

                        table_insert( identifiers, identifier )

                        ---@diagnostic disable-next-line: redundant-parameter
                        return hook_Add( event_name, module_object.Prefix .. identifier, fn, priority )
                    end
                end
            end

            ---@diagnostic disable-next-line: redundant-parameter
            return hook_Add( event_name, identifier, fn, priority )
        end

        ---@param event_name string
        ---@param identifier any
        function ash_hook.Remove( event_name, identifier )
            if isString( identifier ) then
                local call_environment = getfenv( 2 )
                if call_environment ~= nil then
                    ---@type ash.Module | nil
                    local module_object = call_environment.MODULE
                    if module_object ~= nil then
                        local identifiers = hooks[ module_object ][ event_name ]

                        for i = #identifiers, 1, -1 do
                            if identifiers[ i ] == identifier then
                                table_remove( identifiers, i )
                                return hook_Remove( event_name, module_object.Prefix .. identifier )
                            end
                        end
                    end
                end
            end

            return hook_Remove( event_name, identifier )
        end

        ash_hook.Call = glua_hook.Call
        ash_hook.Run = hook_Run

        ---@param module_object ash.Module
        hook_Add( "ash.ModuleUnloaded", "ash.UnloadHooks", function( module_object )
            local prefix = module_object.Prefix

            for event_name, identifiers in raw_pairs( hooks[ module_object ] ) do
                for i = #identifiers, 1, -1 do
                    local identifier = identifiers[ i ]

                    if isString( identifier ) then
                        identifier = prefix .. identifier
                    end

                    hook_Remove( event_name, identifier )
                end
            end
        end )

    end

    do

        ---@type table<ash.Module, string[]>
        local timers = {}

        setmetatable( timers, {
            __index = function( self, event_name )
                local names = {}
                self[ event_name ] = names
                return names
            end,
            __mode = "k"
        } )

        local timer_Create = glua_timer.Create
        local timer_Remove = glua_timer.Remove

        local ash_timer = {}
        environment.timer = ash_timer

        ---@param identifier string
        ---@param delay number
        ---@param repetitions integer
        ---@param event_fn function
        function ash_timer.Create( identifier, delay, repetitions, event_fn )
            local call_environment = getfenv( 2 )
            if call_environment ~= nil then
                ---@type ash.Module | nil
                local module_object = call_environment.MODULE
                if module_object ~= nil then
                    local identifiers = timers[ module_object ]

                    for i = #identifiers, 1, -1 do
                        if identifiers[ i ] == identifier then
                            table_remove( identifiers, i )
                            break
                        end
                    end

                    table_insert( identifiers, identifier )

                    return timer_Create( module_object.Prefix .. identifier, delay, repetitions, event_fn )
                end
            end

            return timer_Create( identifier, delay, repetitions, event_fn )
        end

        ---@param timer_name string
        function ash_timer.Remove( timer_name )
            local call_environment = getfenv( 2 )
            if call_environment ~= nil then
                ---@type ash.Module | nil
                local module_object = call_environment.MODULE
                if module_object ~= nil then
                    local identifiers = timers[ module_object ]

                    for i = #identifiers, 1, -1 do
                        if identifiers[ i ] == timer_name then
                            table_remove( identifiers, i )
                            return timer_Remove( module_object.Prefix .. timer_name )
                        end
                    end
                end
            end

            return timer_Remove( timer_name )
        end

        ---@param fn function
        ---@return fun( identifier: string, ... ): ...
        local function timer_fn( fn )
            return function( identifier, ... )
                local call_environment = getfenv( 2 )
                if call_environment ~= nil then
                    ---@type ash.Module | nil
                    local module_object = call_environment.MODULE
                    if module_object ~= nil then
                        local identifiers = timers[ module_object ]

                        for i = #identifiers, 1, -1 do
                            if identifiers[ i ] == identifier then
                                return fn( module_object.Prefix .. identifier, ... )
                            end
                        end
                    end
                end

                return fn( identifier, ... )
            end
        end

        ash_timer.Adjust = timer_fn( glua_timer.Adjust )
        ash_timer.Create = timer_fn( glua_timer.Create )
        ash_timer.Exists = timer_fn( glua_timer.Exists )

        ash_timer.Start = timer_fn( glua_timer.Start )
        ash_timer.Stop = timer_fn( glua_timer.Stop )

        ash_timer.Pause = timer_fn( glua_timer.Pause )
        ash_timer.UnPause = timer_fn( glua_timer.UnPause )
        ash_timer.Toggle = timer_fn( glua_timer.Toggle )

        ash_timer.RepsLeft = timer_fn( glua_timer.RepsLeft )
        ash_timer.TimeLeft = timer_fn( glua_timer.TimeLeft )

        ---@param module_object ash.Module
        hook_Add( "ash.ModuleUnloaded", "ash.UnloadTimers", function( module_object )
            local timer_list = timers[ module_object ]

            for i = #timer_list, 1, -1 do
                timer_Remove( timer_list[ i ] )
            end
        end )

        setmetatable( ash_timer, {
            __index = glua_timer,
            -- __newindex = glua_timer
        } )

    end

    do

        ---@type table<ash.Module, table<string, integer>>
        local networks = {}

        setmetatable( networks, {
            __index = function( self, module_object )
                local name = {}
                self[ module_object ] = name
                return name
            end,
            __mode = "k"
        } )

        if LUA_SERVER then

            local ash_util = {}
            environment.util = ash_util

            local util_AddNetworkString = glua_util.AddNetworkString

            function ash_util.AddNetworkString( network_name )
                local call_environment = getfenv( 2 )
                if call_environment ~= nil then
                    ---@type ash.Module | nil
                    local module_object = call_environment.MODULE
                    if module_object ~= nil then
                        network_name = module_object.Prefix .. network_name

                        local network_id = util_AddNetworkString( network_name )
                        networks[ module_object ][ network_name ] = network_id
                        return network_id
                    end
                end

                return util_AddNetworkString( network_name )
            end

            setmetatable( ash_util, {
                __index = glua_util,
                -- __newindex = glua_util
            } )

        end

        local net_Receive = glua_net.Receive
        local net_Start = glua_net.Start

        local ash_net = {}
        environment.net = ash_net

        ---@param network_name string
        ---@param unreliable boolean
        ---@return boolean
        function ash_net.Start( network_name, unreliable )
            local call_environment = getfenv( 2 )
            if call_environment ~= nil then
                ---@type ash.Module | nil
                local module_object = call_environment.MODULE
                if module_object ~= nil then
                    network_name = module_object.Prefix .. network_name
                end
            end

            return net_Start( network_name, unreliable )
        end

        ---@param network_name string
        ---@param fn function
        function ash_net.Receive( network_name, fn )
            local call_environment = getfenv( 2 )
            if call_environment ~= nil then
                ---@type ash.Module | nil
                local module_object = call_environment.MODULE
                if module_object ~= nil then
                    network_name = module_object.Prefix .. network_name
                end
            end

            return net_Receive( network_name, fn )
        end

        ---@param module_object ash.Module
        hook_Add( "ash.ModuleUnloaded", "ash.UnloadNetworks", function( module_object )
            for network_name, network_id in raw_pairs( networks[ module_object ] ) do
                ---@diagnostic disable-next-line: param-type-mismatch
                net_Receive( network_name, nil )
            end
        end )

        setmetatable( ash_net, {
            __index = glua_net,
            -- __newindex = glua_net
        } )

    end

    do

        ---@type table<ash.Module, table<string, string[]>>
        local cvar_callbacks = {}

        setmetatable( cvar_callbacks, {
            __index = function( self, module_object )
                local identifiers = {}
                setmetatable( identifiers, sub_metatable )

                self[ module_object ] = identifiers
                return identifiers
            end,
            __mode = "k"
        } )

        local cvars_RemoveChangeCallback = glua_cvars.RemoveChangeCallback
        local cvars_AddChangeCallback = glua_cvars.AddChangeCallback

        local ash_cvars = {}
        environment.cvars = ash_cvars

        ---@param cvar_name string
        ---@param fn function
        ---@param identifier? string
        function ash_cvars.AddChangeCallback( cvar_name, fn, identifier )
            if identifier == nil then
                identifier = "Default"
            end

            local call_environment = getfenv( 2 )
            if call_environment ~= nil then
                ---@type ash.Module | nil
                local module_object = call_environment.MODULE
                if module_object ~= nil then
                    local identifiers = cvar_callbacks[ module_object ][ cvar_name ]

                    for i = #identifiers, 1, -1 do
                        if identifiers[ i ] == identifier then
                            table_remove( identifiers, i )
                            break
                        end
                    end

                    table_insert( identifiers, identifier )

                    identifier = module_object.Prefix .. identifier
                end
            end

            return cvars_AddChangeCallback( cvar_name, fn, identifier )
        end

        ---@param cvar_name string
        ---@param identifier? string
        function ash_cvars.RemoveChangeCallback( cvar_name, identifier )
            if identifier == nil then
                identifier = "Default"
            end

            local call_environment = getfenv( 2 )
            if call_environment ~= nil then
                ---@type ash.Module | nil
                local module_object = call_environment.MODULE
                if module_object ~= nil then
                    local identifiers = cvar_callbacks[ module_object ][ cvar_name ]

                    for i = #identifiers, 1, -1 do
                        if identifiers[ i ] == identifier then
                            identifier = module_object.Prefix .. identifier
                            table_remove( identifiers, i )
                            break
                        end
                    end
                end
            end

            return cvars_RemoveChangeCallback( cvar_name, identifier )
        end

        ---@param module_object ash.Module
        hook_Add( "ash.ModuleUnloaded", "ash.UnloadCvars", function( module_object )
            for cvar_name, identifiers in raw_pairs( cvar_callbacks[ module_object ] ) do
                for i = 1, #identifiers, 1 do
                    cvars_RemoveChangeCallback( cvar_name, identifiers[ i ] )
                end
            end
        end )

        setmetatable( ash_cvars, {
            __index = glua_cvars,
            -- __newindex = glua_cvars
        } )

    end

    if LUA_SERVER then

        local ash_resource = {}
        environment.resource = ash_resource

        function ash_resource.AddWorkshop( wsid )
            ash.setWorkshopDL( wsid, true )
        end

        setmetatable( ash_resource, {
            __index = _G.resource,
            -- __newindex = _G.resource
        } )

    end

end

do

    local raw_set = raw.set

    --- [SHARED]
    ---
    --- Executes lua file with given path.
    ---
    ---@param file_path string The path of the file to execute.
    ---@param ... any The arguments to pass to the file.
    ---@return any ... The return values from the file.
    function ash.include( file_path, ... )
        local abs_path = path_perform( file_path, 2 )
        local call_environment = getfenv( 2 )

        ---@type ash.Module | nil
        local module_object = call_environment.MODULE

        if module_object ~= nil then
            call_environment = module_object.Environment
        end

        local success, fn, fn_environment = pcall( file_compile, abs_path, call_environment, 2 )

        if not success then
            ---@diagnostic disable-next-line: param-type-mismatch
            error( fn, 2 )
        end

        if module_object ~= nil then
            raw_set( fn_environment, "__homedir", module_object.Location )
        end

        return fn( ... )
    end

    environment.include = ash.include
    environment.dofile = ash.include

end

do
    ---@type table<string, ash.Module>
    local modules = {}
    ash.Modules = modules

    --- [SHARED]
    ---
    --- Includes and sends a module in the server and/or client.
    ---
    ---@param module_path string
    ---@param ignore_cache boolean
    ---@param stack_level integer
    ---@return ash.Module | nil module_object
    local function module_require( module_path, ignore_cache, stack_level )
        if stack_level == nil then
            stack_level = 2
        else
            stack_level = stack_level + 1
        end

        local segments, segments_count = string.byteSplit( module_path, 0x2e --[[ . ]] )

        if segments_count == 0 then
            error( "Module path cannot be empty.", stack_level )
        end

        if segments_count == 1 then
            segments[ 2 ] = segments[ 1 ]

            local main_fn = debug.getfmain( stack_level )
            if main_fn ~= nil then
                local fn_path = debug.getfsource( main_fn )
                if fn_path ~= nil then
                    fn_path = string.gsub( fn_path, "@", "" )

                    segments[ 1 ] = string_match( fn_path, "([^/]+)/gamemode/" )
                end
            end

            if segments[ 1 ] == nil then
                segments[ 1 ] = active_gamemode
            end

            segments_count = 2
        end

        local root_name = segments[ 1 ]
        local folder_name = segments[ 2 ]

        local module_name = table.concat( segments, ".", 1, segments_count )

        ---@type ash.Module | nil
        ---@diagnostic disable-next-line: assign-type-mismatch
        local module_object = modules[ module_name ]

        if module_object ~= nil and not ignore_cache then
            return module_object
        end

        local location = root_name .. "/gamemode/autorun/" .. folder_name
        if not file_IsDir( location, "LUA" ) then
            location = root_name .. "/gamemode/modules/" .. folder_name
            if not file_IsDir( location, "LUA" ) then return nil end
        end

        if segments_count > 2 then
            location = location .. "/" .. table_concat( segments, "/", 3, segments_count )
        end

        if module_object == nil or not module_object:isAvailable() then
            module_object = ModuleClass( module_name, location )
            if not module_object:isExecutable() then return end

            modules[ module_name ] = module_object
        else
            module_object:unload()
        end

        if not module_object:isAvailable() then
            logger:error( "'%s' is not available, %s.", module_object, module_object.Error or "unknown error" )
            return nil
        end

        module_object:load( stack_level, {
            MODULE = module_object
        } )

        if module_object:isFailed() then
            logger:error( "'%s' loading is failed, %s.", module_object, module_object.Error or "unknown error" )
            return nil
        end

        module_object:postload()

        logger:debug( "Successfully '%s' initialized.", module_object )

        return module_object
    end

    ---@class ash.Entity.Structure : ENT
    ---@field ClassName string The class name of the entity to register.
    ---@field Type "anim" | "brush" | "point" | "ai" | "nextbot" | "filter" | nil The type of the entity. Defaults to `"anim"`.
    ---@field PrintName string | nil The name of the entity. Defaults use the class name.
    ---@field Spawnable boolean | nil Whether the entity can be spawned by players. Defaults to `false`.
    ---@field Editable boolean | nil Whether the entity can be edited by players. Defaults to `false`.
    ---@field Category string | nil The name of the entity category. Defaults to `nil`.
    ---@field RenderGroup RENDERGROUP | integer | nil The render group of the entity. Defaults to `RENDERGROUP_TRANSLUCENT`.
    ---@field WantsTranslucency boolean | nil Whether the entity wants translucency. Defaults to `true`.
    ---@field DisableDuplicator boolean | nil Whether the entity should be disabled in the duplicator. Defaults to `false`.
    ---@field IconOverride string | nil The icon of the entity. Defaults to `nil`.
    ---@field PhysicsSolidMask CONTENTS | integer | nil The physics solid mask of the entity. Defaults to `nil`.

    ---@class ash.Weapon.Structure : SWEP
    ---@field ClassName string The class name of the entity to register.
    ---@field PrintName string | nil The name of the entity. Defaults use the class name.
    ---@field Spawnable boolean | nil Whether the entity can be spawned by players. Defaults to `false`.
    ---@field Category string | nil The name of the entity category. Defaults to `nil`.
    ---@field DisableDuplicator boolean | nil Whether the entity should be disabled in the duplicator. Defaults to `false`.
    ---@field IconOverride string | nil The icon of the entity. Defaults to `nil`.

    local entity_require, weapon_require
    do

        ---@class ENTITY
        local ENTITY = debug.findmetatable( "Entity" )
        local ENTITY_DrawModel = ENTITY.DrawModel

        local entity_Register = scripted_ents.Register
        local weapon_Register = weapons.Register

        ---@param class_name string
        ---@param gamemode_name string
        ---@param location string
        ---@param ignore_cache? boolean
        function entity_require( class_name, gamemode_name, location, ignore_cache )
            local module_name = "@entity." .. gamemode_name .. "." .. class_name

            ---@type ash.EntityModule | nil
            ---@diagnostic disable-next-line: assign-type-mismatch
            local module_object = modules[ module_name ]

            if module_object ~= nil and not ignore_cache then
                return module_object
            end

            if module_object == nil or not module_object:isAvailable() then
                module_object = EntityModuleClass( module_name, location )
                if not module_object:isExecutable() then return end

                modules[ module_name ] = module_object
            else
                module_object:unload()
            end

            if not module_object:isAvailable() then
                logger:error( "'%s' is not available, %s.", module_object, module_object.Error or "unknown error" )
                return nil
            end

            ---@type ash.Entity.Structure
            local entity_structure = {
                Type = "anim",
                RenderGroup = 8,
                ClassName = class_name,
                Draw = ENTITY_DrawModel,
                PrintName = "#" .. class_name,
                Folder = module_object.Location,
                DrawTranslucent = ENTITY_DrawModel
            }

            module_object:load( 2, {
                MODULE = module_object,
                ENT = entity_structure
            } )

            if module_object:isFailed() then
                logger:error( "'%s' loading is failed, %s.", module_object, module_object.Error or "unknown error" )
                return nil
            end

            entity_structure.Spawnable = entity_structure.Spawnable == true
            entity_structure.Editable = entity_structure.Editable == true

            entity_structure.WantsTranslucency = entity_structure.WantsTranslucency ~= false
            entity_structure.DisableDuplicator = entity_structure.DisableDuplicator == true

            module_object:postload()

            class_name = entity_structure.ClassName or class_name
            entity_Register( entity_structure, class_name )

            logger:debug( "The entity class '%s' has been registered as %s.", class_name, module_object )
        end

        ---@param class_name string
        ---@param gamemode_name string
        ---@param location string
        ---@param ignore_cache? boolean
        function weapon_require( class_name, gamemode_name, location, ignore_cache )
            local module_name = "@weapon." .. gamemode_name .. "." .. class_name

            ---@type ash.WeaponModule | nil
            ---@diagnostic disable-next-line: assign-type-mismatch
            local module_object = modules[ module_name ]

            if module_object ~= nil and not ignore_cache then
                return module_object
            end

            if module_object == nil or not module_object:isAvailable() then
                module_object = WeaponModuleClass( module_name, location )
                if not module_object:isExecutable() then return end

                modules[ module_name ] = module_object
            else
                module_object:unload()
            end

            if not module_object:isAvailable() then
                logger:error( "'%s' is not available, %s.", module_object, module_object.Error or "unknown error" )
                return nil
            end

            ---@type ash.Weapon.Structure
            local weapon_structure = {
                Base = "weapon_base",
                ClassName = class_name,
                Folder = module_object.Location,
                UseHands = true,
                PrintName = "#" .. class_name,
                DrawAmmo = false,
                DrawWeaponInfoBox = false,
                Primary = {},
                Secondary = {}
            }

            module_object:load( 2, {
                MODULE = module_object,
                SWEP = weapon_structure
            } )

            if module_object:isFailed() then
                logger:error( "'%s' loading is failed, %s.", module_object, module_object.Error or "unknown error" )
                return nil
            end

            weapon_structure.Spawnable = weapon_structure.Spawnable == true
            weapon_structure.DisableDuplicator = weapon_structure.DisableDuplicator == true

            module_object:postload()

            class_name = weapon_structure.ClassName or class_name
            weapon_Register( weapon_structure, class_name )

            logger:debug( "The weapon class '%s' has been registered as %s.", class_name, module_object )
        end

    end

    --- [SHARED]
    ---
    --- Reloads the module.
    ---
    function Module:reload()
        logger:debug( "'%s' is being reloaded.", self )

        local module_name = self.Name
        local module_object = module_require( module_name, true, 2 )

        if module_object == nil then
            logger:error( "Failed to reload module '%s', module not found.", module_name )
            return
        end

        local error_msg = module_object.Error
        if error_msg ~= nil then
            error_display( error_msg )
        end
    end

    ---@type table<string, fun( gamemode_name: string, directory_path: string, lua_path: string )>
    local handlers = {
        entities = function( gamemode_name, directory_path )
            local class_name = string_match( directory_path, "^([^/]+)" )
            if class_name ~= nil then
                entity_require( class_name, gamemode_name, gamemode_name .. "/gamemode/entities/" .. class_name, true )
            end
        end,
        weapons = function( gamemode_name, directory_path )
            local class_name = string_match( directory_path, "^([^/]+)" )
            if class_name ~= nil then
                weapon_require( class_name, gamemode_name, gamemode_name .. "/gamemode/weapons/" .. class_name, true )
            end
        end,
        modules = function( gamemode_name, directory_path )
            local segments, segment_count = string.byteSplit( directory_path, 0x2F --[[ / ]] )
            if segment_count == 0 then
                return
            end

            for i = segment_count, 1, -1 do
                local module_object = modules[ gamemode_name .. "." .. table_concat( segments, ".", 1, i ) ]

                if module_object ~= nil then
                    ---@cast module_object ash.Module
                    module_object:reload()
                    break
                end
            end
        end
    }

    handlers.autorun = handlers.modules

    if LUA_SERVER then
        watchdogCallback = function( pth )
            if not ash.Debug then return end

            local gamemode_name, module_type, rest = string_match( pth, "^([^/]+)/gamemode/([^/]+)/(.+)$" )
            if gamemode_name == nil or module_type == nil or rest == nil then
                return
            end

            local directory_path, file_name = string_match( rest, "^(.+)/([^/]+)$" )
            if directory_path == nil then
                file_name = rest
                directory_path = string_match( rest, "^(.+)%.lua$" )
                if directory_path == nil then return end
            end

            local handler = handlers[ module_type ]
            if handler == nil then return end

            local lua_path = pth

            if client_checksums[ lua_path ] ~= nil then
                local has_changes, lua_code, file_sha256 = clientFileSend( lua_path, 2, true )

                if has_changes then
                    setTimeout( function()
                        glua_net.Start( "ash.network" )
                        glua_net.WriteUInt( 2, 2 )
                        glua_net.WriteString( lua_path )
                        glua_net.WriteData( lzma_compress( lua_code ) )
                        glua_net.Broadcast()

                        logger:debug( "File '%s' with SHA-256 '%s' successfully sent to the clients over net.", lua_path, file_sha256 )
                    end )
                end
            end

            handler( gamemode_name, directory_path, lua_path )
        end
    end

    --- [SHARED]
    ---
    --- Imports the module with the given name and returns the result.
    ---
    --- Also sends a specified module files to the client.
    ---
    ---@param module_name string The name of the module. e.g. "ash.utils"
    ---@return any ... The result of the module.
    function ash.import( module_name )
        local module_object = module_require( module_name, false, 2 )

        if module_object == nil then
            errorf( 2, false, "Module '%s' not found!", module_name )
        end

        ---@cast module_object ash.Module

        local err_msg = module_object.Error
        if err_msg ~= nil then
            error( err_msg, 2 )
        end

        return module_object.Result
    end

    environment.import = ash.import

    --- [SHARED]
    ---
    --- Loads the given module.
    ---
    ---@param name string The name of the module.
    ---@param ... any The arguments to pass to the module.
    ---@return any ... The result of the module.
    function environment.require( name, ... )

    end

    do

        local raw_tonumber = raw.tonumber

        local function reload( chain )
            for module_name, module_object in raw_pairs( modules ) do
                module_object:unload()
                modules[ module_name ] = nil
            end

            for i = #chain, 1, -1 do
                local gamemode_info = chain[ i ]
                local gamemode_name = gamemode_info.name

                local workshopid = gamemode_info.workshopid
                if workshopid ~= nil and (raw_tonumber( workshopid, 10 ) or 0) > 0 then
                    ash.setWorkshopDL( workshopid, true )
                end

                -- Autorun
                local _, autorun_directories = file_Find( gamemode_name .. "/gamemode/autorun/" .. "*", "LUA" )
                for j = 1, #autorun_directories, 1 do
                    local module_object = module_require( gamemode_name .. "." .. autorun_directories[ j ], false, 2 )
                    if module_object ~= nil then
                        local err_msg = module_object.Error
                        if err_msg ~= nil then
                            error( err_msg )
                        end
                    end
                end

                -- Entities
                local entities_path = gamemode_name .. "/gamemode/entities/"
                local entity_files, entity_directories = file_Find( entities_path .. "*", "LUA" )

                ---@type table<string, boolean>
                local loaded_entities = {}

                for j = 1, #entity_directories, 1 do
                    local folder_name = entity_directories[ j ]
                    if loaded_entities[ folder_name ] == nil then
                        entity_require( folder_name, gamemode_name, entities_path .. folder_name, false )
                        loaded_entities[ folder_name ] = true
                    end
                end

                for j = 1, #entity_files, 1 do
                    local class_name = path.getFile( entity_files[ j ], false )
                    if loaded_entities[ class_name ] == nil then
                        entity_require( class_name, gamemode_name, entities_path .. class_name, false )
                        loaded_entities[ class_name ] = true
                    else
                        logger:error( "Detected same named file and directory for entity class '%s', file will be ignored.", class_name )
                    end
                end

                --- Weapons
                local weapons_path = gamemode_name .. "/gamemode/weapons/"
                local weapon_files, weapon_directories = file_Find( weapons_path .. "*", "LUA" )

                ---@type table<string, boolean>
                local loaded_weapons = {}

                for j = 1, #weapon_directories, 1 do
                    local folder_name = weapon_directories[ j ]
                    if loaded_weapons[ folder_name ] == nil then
                        weapon_require( folder_name, gamemode_name, weapons_path .. folder_name, false )
                        loaded_weapons[ folder_name ] = true
                    end
                end

                for j = 1, #weapon_files, 1 do
                    local class_name = path.getFile( weapon_files[ j ], false )
                    if loaded_weapons[ class_name ] == nil then
                        weapon_require( class_name, gamemode_name, weapons_path .. class_name, false )
                        loaded_weapons[ class_name ] = true
                    else
                        logger:error( "Detected same named file and directory for weapon class '%s', file will be ignored.", class_name )
                    end
                end
            end
        end

        --- [SHARED]
        ---
        --- Reloads all modules.
        ---
        function ash.reload()
            xpcall( reload, error_display, ash.Chain )
        end

    end

    if LUA_SERVER then

        glua_util.AddNetworkString( "ash.network" )

        concommand.Add( "ash.reload", function( pl )
            local is_player = pl and pl:IsValid()
            if is_player and not (pl:IsSuperAdmin() or pl:IsListenServerHost()) then
                pl:PrintMessage( 2, "You don't have permission to use this command!" )
            end

            ash.resend()
            ash.reload()

            glua_timer.Create( "ash.reload", 1, 1, function()
                glua_net.Start( "ash.network" )
                glua_net.WriteUInt( 0, 2 )
                glua_net.Broadcast()
            end )
        end )

        glua_net.Receive( "ash.network", function( len, pl )
            pl:Kick( "WorkshopDL is corrupted, please reconnect to the server!" )
        end )

    end

    if LUA_CLIENT then

        glua_net.Receive( "ash.network", function()
            local uint1_1 = glua_net.ReadUInt( 2 )

            if uint1_1 == 0 then
                glua_timer.Create( "ash.reload", 1, 1, ash.reload )
            elseif uint1_1 == 1 then
                local module_name = glua_net.ReadString()
                local timer_name = "ash.reload." .. module_name

                glua_timer.Create( timer_name, 1, 1, function()
                    glua_timer.Remove( timer_name )

                    local module_object = module_require( module_name, true, 2 )
                    if module_object ~= nil then
                        local err_msg = module_object.Error
                        if err_msg ~= nil then
                            -- ErrorNoHalt( err_msg .. "\n" )
                            error( err_msg, 2 )
                        end
                    end
                end )
            elseif uint1_1 == 2 then
                local lua_path = glua_net.ReadString()

                local compressed_lua = glua_net.ReadData( glua_net.BytesLeft() * 8 )
                local ok, lua_code = pcall( lzma_decompress, compressed_lua )

                if not ok or lua_code == nil then
                    logger:error( "Failed to decompress file '%s'.", lua_path )
                    return
                end

                client_contents[ lua_path ] = lua_code

                local file_sha256 = SHA256_digest( lua_code, true )
                client_checksums[ lua_path ] = file_sha256

                logger:debug( "Received file '%s' checksum SHA-256 '%s'.", lua_path, file_sha256 )

                local gamemode_name, module_type, directory_path = string_match( lua_path, "^([^/]+)/gamemode/(%w+)/(.+)/.+%.lua$" )
                if gamemode_name == nil or module_type == nil or directory_path == nil then
                    return
                end

                local handler = handlers[ module_type ]
                if handler == nil then
                    return
                end

                handler( gamemode_name, directory_path, lua_path )
            end
        end )

    end

    concommand.Add( "ash.info." .. (LUA_SERVER and "server" or "client"), function()
        print( string_format( "%s by %s\n\nModules:", ash.Tag, ash.Author ) )

        ---@type ash.Module[]
        local list = {}
        local list_size = 0

        for _, module_object in raw_pairs( modules ) do
            list_size = list_size + 1
            list[ list_size ] = module_object
        end

        ---@param v1 ash.Module
        ---@param v2 ash.Module
        table.sort( list, function( v1, v2 )
            return v1.Time > v2.Time
        end )

        for i = 1, list_size, 1 do
            print( string_format( "%d. %s", i, list[ i ].Name ) )
        end

        print()
    end )

end

do

    local cls2fn = {}

    local function call( cls, ... )
        local fn = cls2fn[ cls ]
        if fn == nil then
            errorf( 3, false, "attempt to call %s", cls )
        else
            return fn( ... )
        end
    end

    ---@param name string
    ---@param create_fn nil | function
    local function addMetatable( name, create_fn )
        local obj = newproxy( true )

        local obj_metatable = debug.getmetatable( obj )
        obj_metatable.MetaName = name
        obj_metatable.__call = call

        local metatable = debug.findmetatable( name )
        obj_metatable.__newindex = metatable
        obj_metatable.__index = metatable


        cls2fn[ obj ] = create_fn

        return obj
    end

    ---@diagnostic disable-next-line: param-type-mismatch
    environment.DamageInfo = addMetatable( "CTakeDamageInfo", DamageInfo )

    ---@diagnostic disable-next-line: param-type-mismatch
    environment.Material = addMetatable( "IMaterial", Material )

    environment.MoveData = addMetatable( "CMoveData" )
    environment.UserCommand = addMetatable( "CUserCmd" )

    if LUA_CLIENT then

        environment.AudioChannel = addMetatable( "IGModAudioChannel" )
        environment.Panel = addMetatable( "Panel", vgui.Create )

    end

    environment.Texture = addMetatable( "ITexture" )

    ---@diagnostic disable-next-line: param-type-mismatch
    environment.Entity = addMetatable( "Entity", _G.Entity )
    environment.Weapon = addMetatable( "Weapon", LUA_SERVER and ents.Create or ents.CreateClientside )

    ---@diagnostic disable-next-line: param-type-mismatch
    environment.Player = addMetatable( "Player", Player )

    ---@diagnostic disable-next-line: param-type-mismatch
    environment.Vector = addMetatable( "Vector", Vector )

    ---@diagnostic disable-next-line: param-type-mismatch
    environment.Angle = addMetatable( "Angle", Angle )

    ---@diagnostic disable-next-line: param-type-mismatch
    environment.Matrix = addMetatable( "VMatrix", Matrix )

    -- ---@diagnostic disable-next-line: param-type-mismatch
    -- environment.Color = addMetatable( "Color", Color )

    environment.ConVar = addMetatable( "ConVar", CreateConVar )

    environment.Physics = addMetatable( "PhysObj" )

end
