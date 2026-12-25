local surface_GetAlphaMultiplier = surface.GetAlphaMultiplier
local surface_SetAlphaMultiplier = surface.SetAlphaMultiplier

---@class ash.ui.falcon
local falcon = {}

---@type ash.ui
local ash_ui = import "ash.ui"

---@type ash.ui.rndx
local rndx = import "ash.ui.rndx"

---@type ash.ui.svg
local ash_svg = import "ash.ui.svg"

local last_dock_margin = {
    top = 0,
    left = 0,
    right = 0,
    bottom = 0,
}

local last_dock_padding = {
    top = 0,
    left = 0,
    right = 0,
    bottom = 0,
}

local force_dock

---@class ash.ui.falcon.State : dreamwork.std.Object
---@field __class ash.ui.falcon.StateClass
---@field value any
---@field default any
---@field isState boolean
---@field type any
---@field callbacks table
local State = class.base( "ash.ui.falcon.State" )

---@param value any
function State:set( value )
    if self.value == value then
        return
    end

    self.value = value

    local callbacks = self.callbacks
    local count = callbacks[ 0 ]

    for i = count, 1, -1 do
        if callbacks[ i ][ 1 ]( self, value ) == false then
            table.remove( callbacks, i )
            callbacks[ 0 ] = callbacks[ 0 ] - 1
        end
    end
end

function State:removeCallback( data )
    local callbacks = self.callbacks
    for i = callbacks[ 0 ], 1, -1 do
        local v = callbacks[ i ]
        if v[ 1 ] == data then
            table.remove( callbacks, i )
            callbacks[ 0 ] = callbacks[ 0 ] - 1
            return
        end
    end
end

---@param default any
function State:get( default )
    local value = self.value
    if value == nil then
        return default or self.default
    end

    return value
end

---@param callback function
function State:addCallback( callback )
    local callbacks = self.callbacks
    local count = callbacks[ 0 ] + 1

    callbacks[ 0 ] = count

    local data = { callback }

    callbacks[ count ] = data

    return function()
        if self ~= nil then
            self:removeCallback( data )
        end
    end
end

---@param value any
function State:__init( value )
    self.default = value
    self.isState = true
    self.type = type( value )
    self.value = value
    self.callbacks = { [ 0 ] = 0 }
end

---@class ash.ui.falcon.StateClass : ash.ui.falcon.State
---@field __base ash.ui.falcon.State
---@overload fun( value: any ): ash.ui.falcon.State
local StateClass = class.create( State )


falcon.State = StateClass

local contex_panel = nil

do
    local BASE_PANEL = {}

    ---@type ash.ui.falcon.base_panel[]
    local panels = {}
    local panels_count = 0

    local function convertUnitsToPixels( struct )
        for name, v in pairs( struct ) do
            struct[ name ] = ash_ui.scale( v )
        end
    end

    local color_background = Color( 10, 10, 10, 200 )
    function BASE_PANEL:Init()
        self.keyValue = {}
        self.steps = { [ 0 ] = 0 }
        self.methods = {}
        self.paints = {}
        self.paintsBack = {}
        self.actions = {}
        self.states = {}

        panels_count = panels_count + 1
        panels[ panels_count ] = self

        self:set( "background.color", color_background )
        self:set( "background.round", 4 )
        self:set( "background.flags", rndx.SHAPE_FIGMA )

        self:newMethod( "dock", function( pnl, dock_type )
            pnl:Dock( dock_type )
        end )

        self:newMethod( "dockMargin", function( pnl, tbl )
            local left, top, right, bottom = pnl:GetDockMargin()

            convertUnitsToPixels( tbl )

            left = tbl.left or left
            top = tbl.top or top
            right = tbl.right or right
            bottom = tbl.bottom or bottom

            pnl:DockMargin( left, top, right, bottom )
        end )

        self:newMethod( "dockPadding", function( pnl, tbl )
            local left, top, right, bottom = pnl:GetDockPadding()

            convertUnitsToPixels( tbl )

            left = tbl.left or left
            top = tbl.top or top
            right = tbl.right or right
            bottom = tbl.bottom or bottom

            pnl:DockPadding( left, top, right, bottom )
        end )

        self:newMethod( "setSize", function( pnl, tbl )
            local w, h = pnl:GetSize()

            convertUnitsToPixels( tbl )

            if tbl.width then
                w = tbl.width
            end

            if tbl.height then
                h = tbl.height
            end

            pnl:SetSize( w, h )
        end )

        self:newMethod( "paint", function( pnl, name, func )
            pnl.paints[ name ] = func
        end, true )

        self:newMethod( "paintBack", function( pnl, name, func )
            pnl.paintsBack[ name ] = func
        end, true )

        self:newMethod( "removePaint", function( pnl, name )
            pnl.paints[ name ] = nil
        end, true )

        self:newMethod( "removePaintBack", function( pnl, name )
            pnl.paintsBack[ name ] = nil
        end, true )

        self:newMethod( "center", function( pnl )
            pnl:Center()

            self.centerV = 0.5
            self.centerH = 0.5
        end, true )

        self:newMethod( "centerVertical", function( pnl, f )
            pnl:CenterVertical( f )

            self.centerV = f or 0.5
        end )

        self:newMethod( "centerHorizontal", function( pnl, f )
            pnl:CenterHorizontal( f )

            self.centerH = f or 0.5
        end )

        self:newMethod( "uncenter", function( pnl, boolean_x, boolean_y )
            if boolean_x == nil and boolean_y == nil then
                self.centerV = nil
                self.centerH = nil
            else
                if boolean_x then
                    self.centerV = nil
                end

                if boolean_y then
                    self.centerH = nil
                end
            end
        end )

        self:newMethod( "makePopup", function( pnl )
            pnl:MakePopup()
        end, true )

        self:newMethod( "setVisible", function( pnl, visible )
            pnl:set( "isVisible", visible )
            if istable( visible ) and visible.isState then
                pnl:SetVisible( visible:get() )
            else
                pnl:SetVisible( visible )
            end
        end, true )

        self:newMethod( "setPos", function( pnl, x, y )
            x = x or "0px"
            y = y or "0px"

            pnl:SetPos( ash_ui.scale( x ), ash_ui.scale( y ) )
        end )

        self:newMethod( "setX", function( pnl, x )
            pnl:SetX( ash_ui.scale( x ) )
        end )


        self:newMethod( "setY", function( pnl, y )
            pnl:SetY( ash_ui.scale( y ) )
        end )

        self:newMethod( "keyboardInput", function( pnl, boolean )
            pnl:SetKeyBoardInputEnabled( boolean )
        end, true )

        self:newMethod( "mouseInput", function( pnl, boolean )
            pnl:SetMouseInputEnabled( boolean )
        end, true )

        self:newMethod( "paintedManually", function( pnl, boolean )
            pnl:SetPaintedManually( boolean )
        end, true )

        self:newMethod( "addState", function( pnl, st, callback )
            local states = pnl.states

            states[ #states + 1 ] = { st, st:addCallback( callback ) }
        end, true )

        self:newMethod( "alpha", function( pnl, alpha )
            self:SetAlpha( alpha )
        end, true )

        self:newMethod( "animation", function( pnl, animation, ... )
            if animation == "alpha" then
                pnl:AlphaTo( ... )
            end
        end, true )

        self:newMethod( "invalidateLayout", function( pnl, boolean )
            self:InvalidateLayout( boolean )
        end )

        self:newMethod( "sizeToChildren", function( pnl, booleanW, booleanH )
            self:SizeToChildren( booleanW, booleanH )
        end )

        self:set( "isVisible", true )

        self:newMethod( "insertSizeToState", function( pnl, state )
            self.stateSize = state
            local data_size = { width = tostring( pnl:GetWide() ) .. "px", height = tostring( pnl:GetWide() ) .. "px" }
            state:set( data_size )

            self:invalidateLayout( true )
        end )

        self:newMethod( "copySizeFromState", function( pnl, state )
            pnl:addState( state, function( st, data )
                if pnl ~= nil and pnl:IsValid() then
                    pnl:SetSize( data[ 1 ], data[ 2 ] )
                end
            end )
        end )

        self:newMethod( "invalidateLayoutParent", function( pnl )
            local parent = pnl:GetParent()

            if parent ~= nil and parent:IsValid() then
                parent:invalidateLayout( true )
            end
        end )

        self:newMethod( "sizeToChildrenParent", function( pnl, boolean_w, boolean_h, recursive, invalidateRecursive )
            local parent = pnl:GetParent()

            if parent ~= nil and parent:IsValid() and parent.sizeToChildren then
                parent:sizeToChildren( boolean_w, boolean_h )

                if recursive then
                    local parent_parent = parent:GetParent()

                    if parent_parent ~= nil and parent_parent:IsValid() and parent_parent.sizeToChildren then

                        if invalidateRecursive then
                            parent_parent:invalidateLayout( true )
                        end

                        parent_parent:sizeToChildren( true, true )
                    end
                end
            end
        end )

        self:newMethod( "scheme", function( pnl, data )
            for i = 1, #data do
                local v = data[ i ]
                local func = pnl[ v[ 1 ] ]
                if isfunction( func ) then
                    func( pnl, v[ 2 ], v[ 3 ], v[ 4 ], v[ 5 ], v[ 6 ], v[ 7 ], v[ 8 ], v[ 9 ] )
                end
            end
        end )

        self:newMethod( "clipping", function( pnl, boolean )
            pnl:NoClipping( not boolean )
        end, true )

        self:addAction( "think", "visible", function( pnl )
            pnl:SetVisible( pnl:get( "isVisible", false ) )
        end )

        self:addAction( "resolution", "rebuild", function( pnl )
            pnl:build()
        end )

        function self:PerformLayout( w, h )
            local stateSize = self.stateSize

            if stateSize ~= nil then
                local stateData = stateSize:get() or { width = "0px", height = "0px" }

                stateData.width = tostring( w ) .. "px"
                stateData.height = tostring( h ) .. "px"

                stateSize:set( stateData )
            end

            local childrens = self:GetChildren()

            for i = 1, #childrens do
                local pnl = childrens[ i ]

                if pnl ~= nil and pnl:IsValid() then
                    if pnl.centerV then
                        pnl:CenterVertical( pnl.centerV )
                    end

                    if pnl.centerH then
                        pnl:CenterHorizontal( pnl.centerH )
                    end
                end
            end

            self:runAction( "performLayout", w, h )
        end

        --TODO: Dock CENTER

    end

    function BASE_PANEL:addPaint( func, name, isback )
        if isback then
            self.paintsBack[ name ] = func
        else
            self.paints[ name ] = func
        end

        return self
    end

    function BASE_PANEL:Paint( w, h )
        for _, func in pairs( self.paintsBack ) do
            func( self, w, h )
        end

        if self:get( "blur.draw", false ) then
            rndx.DrawBlur( self:getValue( "background.round" ), w, h, self:getValue( "outline.flags", self:getValue( "background.flags", 0 ) ) or 0, self:getValue( "blur.tl" ), self:getValue( "blur.tr" ), self:getValue( "blur.bl" ), self:getValue( "blur.br" ), self:getValue( "blur.thickness" ) )
        end

        if not self:getValue( "noDrawBackground", false ) then
            rndx.Draw( self:getValue( "background.round" ) or 0, 0, 0, w, h, self:getValue( "background.color" ) or color_background, self:getValue( "background.flags" ) or 0 )

            if self:getValue( "outline.draw", false ) then
                rndx.DrawOutlined( self:getValue( "outline.round", self:getValue( "background.round" ) ) or 0, 0, 0, w, h, self:getValue( "outline.color" ) or color_white, self:getValue( "outline.thickness", 1 ), self:getValue( "outline.flags", self:getValue( "background.flags", 0 ) ) or 0 )
            end
        end

        for _, func in pairs( self.paints ) do
            func( self, w, h )
        end
    end

    function BASE_PANEL:set( key, value )
        local keyValue = self.keyValue
        local data = keyValue[ key ] or {}
        keyValue[ key ] = data

        if istable( value ) and value.isState then
            data[ 1 ] = 1
            data[ 2 ] = value
        else
            data[ 1 ] = 0
            data[ 2 ] = value
        end

        return self
    end

    ---@param key string
    ---@param default any
    ---@return any
    function BASE_PANEL:get( key, default )
        local data = self.keyValue[ key ]

        if data ~= nil then
            local t = data[ 1 ]
            local value = data[ 2 ]
            if t == 0 then

                ---@cast value string
                return value
            elseif t == 1 then

                ---@cast value ash.ui.falcon.State
                return value:get()
            end
        end

        return default
    end

    BASE_PANEL.setValue = BASE_PANEL.set
    BASE_PANEL.getValue = BASE_PANEL.get

    function BASE_PANEL:addStep( key, ... )
        local steps = self.steps
        local steps_count = steps[ 0 ]

        for i = 1, steps_count do
            if steps[ i ][ 1 ] == key then
                table.remove( steps, i )

                steps_count = steps_count - 1
                break
            end
        end

        steps_count = steps_count + 1

        steps[ steps_count ] = { key, { ... } }
        steps[ 0 ] = steps_count
    end

    function BASE_PANEL:runMethod( key, ... )
        local func = self.methods[ key ]
        if func then
            func( self, ... )
        end
    end

    function BASE_PANEL:struct( struct )
        for name, tbl in pairs( struct ) do
            self:addStep( name, unpack( tbl ) )
        end

        return self
    end

    ---@param key string
    ---@param func function
    ---@param noToStep? boolean
    function BASE_PANEL:newMethod( key, func, noToStep )
        self[ key ] = function( pnl, ... )
            if not noToStep then
                pnl:addStep( key, ... )
            end

            func( pnl, ... )

            return pnl
        end

        self.methods[ key ] = func
    end

    function BASE_PANEL:addAction( class, name, callback )
        self.actions[ class ] = self.actions[ class ] or {}
        self.actions[ class ][ name ] = callback

        return self
    end

    function BASE_PANEL:runAction( class, ... )
        local actions = self.actions[ class ]
        if actions then
            for _, func in pairs( actions ) do
                func( self, ... )
            end
        end
    end

    function BASE_PANEL:OnKeyCodeReleased( keycode )
        self:runAction( "keyCodeReleased", keycode )
    end

    function BASE_PANEL:OnKeyCodePressed( keycode )
        self:runAction( "keyCodePressed", keycode )
    end

    function BASE_PANEL:OnMouseMoved( x, y )
        self:runAction( "mouseMoved", x, y )
    end

    function BASE_PANEL:OnMousePressed( keyCode )
        self:runAction( "mousePressed", keyCode )
    end

    function BASE_PANEL:OnMouseReleased( keyCode )
        self:runAction( "mouseReleased", keyCode )

        if keyCode == MOUSE_LEFT then
            self:runAction( "onClick" )
        elseif keyCode == MOUSE_RIGHT then
            self:runAction( "onRightClick" )
        end
    end

    function BASE_PANEL:OnRemove()
        local states = self.states
        for i = 1, #states do
            states[ i ][ 2 ]()
        end

        if table.removeByValue( panels, self, panels_count ) then
            panels_count = panels_count - 1
        end

        self:runAction( "remove" )
    end

    function BASE_PANEL:OnCursorEntered()
        self:runAction( "cursorEntered" )
    end

    function BASE_PANEL:OnCursorExited()
        self:runAction( "cursorExited" )
    end

    function BASE_PANEL:Think()
        self:runAction( "think" )
    end

    function BASE_PANEL:show()
        self:SetVisible( true )
        self:runAction( "show" )
        self:AlphaTo( 255, 0.2, 0, function()
            if IsValid( self ) then
                self:runAction( "showComplete" )
            end
        end )

        input.SetCursorPos( self:getValue( "saved_mouse_x", ash_ui.ScreenCenterX ), self:getValue( "saved_mouse_y", ash_ui.ScreenCenterY ) )

        return self
    end

    function BASE_PANEL:hide()
        local x, y = input.GetCursorPos()
        self:set( "saved_mouse_x", x )
        self:set( "saved_mouse_y", y )
        self:runAction( "hide" )
        self:AlphaTo( 0, 0.2, 0, function()
            if IsValid( self ) then
                x, y = input.GetCursorPos()
                self:set( "saved_mouse_x", x )
                self:set( "saved_mouse_y", y )
                self:runAction( "hideComplete" )
                self:setVisible( false )
            end
        end )

        return self
    end

    function BASE_PANEL:build()
        local steps = self.steps
        local steps_count = #steps

        for i = 1, steps_count do
            local v = steps[ i ]
            local t = v[ 2 ]
            local func = self[ v[ 1 ] ]

            if func then
                if #t > 1 then
                    func( self, unpack( t ) )
                elseif v[ 1 ] then
                    func( self, t[ 1 ] )
                end
            end
        end

        return self
    end

    function BASE_PANEL:context( callback )
        local old_context_panel = contex_panel
        contex_panel = self
        callback()
        contex_panel = old_context_panel

        return self
    end

    function BASE_PANEL:tstack( callback )
        local old_context_panel = contex_panel
        contex_panel = self
        local old_force_dock = force_dock
        force_dock = TOP
        callback()
        force_dock = old_force_dock
        contex_panel = old_context_panel

        return self
    end

    function BASE_PANEL:bstack( callback )
        local old_context_panel = contex_panel
        contex_panel = self
        local old_force_dock = force_dock
        force_dock = BOTTOM
        callback()
        force_dock = old_force_dock
        contex_panel = old_context_panel

        return self
    end

    function BASE_PANEL:lstack( callback )
        local old_context_panel = contex_panel
        contex_panel = self
        local old_force_dock = force_dock
        force_dock = LEFT
        callback()
        force_dock = old_force_dock
        contex_panel = old_context_panel

        return self
    end

    function BASE_PANEL:rstack( callback )
        local old_context_panel = contex_panel
        contex_panel = self
        local old_force_dock = force_dock
        force_dock = RIGHT
        callback()
        force_dock = old_force_dock
        contex_panel = old_context_panel

        return self
    end

    timer.Create( "ash.falcon.think", 0.25, 0, function()
        for i = panels_count, 1, -1 do
            local panel = panels[ i ]
            ---@cast panel ash.falcon.panel

            if panel ~= nil and panel:IsValid() then
                panel:runAction( "think" )
            else
                table.remove( panels, i )

                panels_count = panels_count - 1
            end
        end
    end )

    hook.Add( "ash.ui.ScreenResolution", "ResolutionChanged", function()
        for i = 1, panels_count do
            local panel = panels[ i ]

            if panel ~= nil and panel:IsValid() then
                panel:runAction( "resolution" )
            end
        end
    end )

    do
        ---@class ash.falcon.panel : ash.ui.falcon.base_panel
        local PANEL = {}

        vgui.Register( "ash.falcon.panel", BASE_PANEL, "Panel" )
    end

    do
        ---@class ash.falcon.frame : ash.ui.falcon.base_panel
        local PANEL = {}

        vgui.Register( "ash.falcon.frame", BASE_PANEL, "EditablePanel" )
    end

    do
        ---@class ash.falcon.button : ash.ui.falcon.base_panel
        local PANEL = {}

        function PANEL:Init()
            self:dock( TOP )
        end

        vgui.Register( "ash.falcon.button", PANEL, "ash.falcon.panel" )
    end

    do
        ---@class ash.falcon.layout : ash.ui.falcon.base_panel
        ---@field setSpace fun( self: ash.falcon.layout, tbl: table )
        ---@field SetSpaceX fun( self: ash.falcon.layout, w: number )
        ---@field SetSpaceY fun( self: ash.falcon.layout, h: number )
        local PANEL = {}

        for key, value in pairs( BASE_PANEL ) do
            PANEL[ key ] = value
        end

        local old_init = PANEL.Init
        function PANEL:Init()
            old_init( self )

            self:dock( FILL )

            self:set( "background.color", Color( 0, 0, 0, 0 ) )

            self:newMethod( "setSpace", function( pnl, tbl )
                local w, h = pnl:GetSize()

                convertUnitsToPixels( tbl )

                if tbl.x then
                    w = tbl.x
                end

                if tbl.y then
                    h = tbl.y
                end

                self:SetSpaceX( w )
                self:SetSpaceY( h )
            end )
        end

        vgui.Register( "ash.falcon.layout", PANEL, "DIconLayout" )
    end

    do
        ---@class ash.falcon.scroll : ash.ui.falcon.base_panel
        local PANEL = {}

        for key, value in pairs( BASE_PANEL ) do
            PANEL[ key ] = value
        end

        local old_init = PANEL.Init
        local color_background_vbar = Color( 255, 255, 255 )
        local rndx_flags = rndx.SHAPE_FIGMA
        PANEL.Init = function( self )
            old_init( self )
            self:dock( FILL )
            ---@diagnostic disable-next-line: undefined-field
            local vbar = self.VBar

            ---@cast vbar DVScrollBar

            vbar:SetWide( 8 )

            -- ---@diagnostic disable-next-line: inject-field
            -- vbar.Paint = function( _, w, h )
            --     rndx.Draw( 0, 0, 0, w, h, color_background_vbar )
            -- end

            -- ---@diagnostic disable-next-line: undefined-field
            -- vbar.btnGrip.Paint = function( _, w, h )
            --     rndx.Draw( 8, 0, 0, w, h, color_white, rndx_flags )
            -- end

            -- ---@diagnostic disable-next-line: undefined-field
            -- vbar.btnUp.Paint = function() end
            -- ---@diagnostic disable-next-line: undefined-field
            -- vbar.btnDown.Paint = function() end
        end

        function PANEL:Paint() end

        vgui.Register( "ash.falcon.scroll", PANEL, "DScrollPanel" )
    end

    do
        local draw_text = draw.DrawText

        ---@class ash.falcon.label : ash.falcon.panel
        local PANEL = {}

        local color_gray = Color( 200, 200, 200 )
        function PANEL:Init()
            self:newMethod( "sizeToContent", function( pnl, boolean_w, boolean_h )
                if boolean_w == nil and boolean_h == nil then
                    local w, h = ash_ui.getTextSize( self:get( "text" ), self:get( "font" ) )
                    pnl:setSize( { width = tostring( w ) .. "px", height = tostring( h ) .. "px" } )
                else
                    local w, h = ash_ui.getTextSize( self:get( "text" ), self:get( "font" ) )
                    local size = {}
                    if boolean_w then
                        size.width = tostring( w ) .. "px"
                    end

                    if not boolean_h then
                        size.height = tostring( h ) .. "px"
                    end

                    pnl:setSize( size )
                end
            end )

            self:newMethod( "setTextData", function( pnl, data )
                if isstring( data ) then
                    self:set( "text", data )
                else
                    local old_text = pnl:get( "text" )
                    local new_text = data.text

                    if data.text ~= nil and not isstring( new_text ) then
                        if old_text ~= new_text then
                            local removeStateCallback = pnl.removeStateCallback

                            if removeStateCallback ~= nil then
                                removeStateCallback()
                            end

                            pnl.removeStateCallback = new_text:addCallback( function( _, value )
                                if pnl ~= nil and pnl:IsValid() then
                                    if not pnl:get( "staticSize", false ) then
                                        pnl:sizeToContent()
                                        if not pnl:get( "noResizeParent", false ) then
                                            pnl:invalidateLayoutParent()

                                            local recursive = self:get( "recursiveResize", true )
                                            -- pnl:sizeToChildrenParent( true, true, recursive, recursive )
                                        end
                                    end
                                end
                            end )
                        end
                    end

                    data.text = data.text or pnl:get( "text", "" )
                    data.color = data.color or pnl:get( "color", color_white )
                    data.font = data.font or pnl:get( "font", "DermaLarge" )

                    self:set( "text", data.text )
                    self:set( "font", data.font )
                    self:set( "color", data.color )
                end

                if not self:get( "staticSize", false ) then
                    pnl:sizeToContent()
                end
            end )

            self:set( "color", color_gray )
            self:set( "color.cursor", color_white )
            self:set( "cursorColorEnabled", false )

            self:addAction( "cursorEntered", "cursor", function( pnl )
                pnl:set( "cursor", true )
            end )

            self:addAction( "cursorExited", "cursor", function( pnl )
                pnl:set( "cursor", false )
            end )
        end

        function PANEL:Paint( w, h )
            local align = self:get( "align", TEXT_ALIGN_LEFT )
            local color = self:get( "color", color_white )

            if self:get( "cursorColorEnabled", false ) and self:get( "cursor", false ) then
                color = self:get( "color.cursor", color_white )
            end

            -- rndx.Draw( 0, 0, 0, w, h, color_white )
            local text, font = self:get( "text" ), self:get( "font" )

            local wt, ht = ash_ui.getTextSize( text, font )

            if align == TEXT_ALIGN_LEFT then
                draw_text( text, font, 0, h * 0.5 - (ht * 0.5), color, TEXT_ALIGN_LEFT )
            elseif align == TEXT_ALIGN_CENTER then
                draw_text( text, font, w * 0.5, h * 0.5 - (ht * 0.5), color, TEXT_ALIGN_CENTER )
            elseif align == TEXT_ALIGN_RIGHT then
                draw_text( text, font, w, h * 0.5 - (ht * 0.5), color, TEXT_ALIGN_RIGHT )
            elseif align == TEXT_ALIGN_BOTTOM then
                draw_text( text, font, 0, 0, color, TEXT_ALIGN_BOTTOM )
            end
        end

        vgui.Register( "ash.falcon.label", PANEL, "ash.falcon.panel" )
    end

    do
        ---@class ash.falcon.model_icon : ash.falcon.panel
        ---@field icon SpawnIcon
        ---@field model fun(pnl: self, model: string)
        local PANEL = {}

        local model_default = Model( "models/props_borealis/bluebarrel001.mdl" )
        function PANEL:Init()
            local icon = self:Add( "SpawnIcon" )
            icon:SetModel( model_default )
            icon:Dock( FILL )
            icon:SetKeyboardInputEnabled( false )
            icon:SetMouseInputEnabled( false )
            icon:DockPadding( 5, 5, 5, 5 )
            self.icon = icon

            self:newMethod( "model", function( pnl, model )
                pnl.icon:SetModel( model )
                self:set( "model", model )
                local w, h = pnl:GetSize()
                w = w - 5
                h = h - 5
                pnl.icon:SetSize( w, h )
            end )

            self:addAction( "cursorEntered", "outline", function( pnl )
                pnl:set( "drawOutline", true )
            end )

            self:addAction( "cursorExited", "outline", function( pnl )
                pnl:set( "drawOutline", false )
            end )
        end

        function PANEL:Paint( w, h )
            if self:getValue( "drawOutline", false ) then
                rndx.DrawOutlined( self:getValue( "outline.radius", 4 ), 0, 0, w, h, self:getValue( "outline.color", color_white ), 1, rndx.SHAPE_FIGMA )
            end
        end

        vgui.Register( "ash.falcon.model_icon", PANEL, "ash.falcon.panel" )
    end

    do
        ---@class ash.falcon.image : ash.falcon.panel
        ---@field setImage fun(pnl: ash.falcon.image, img: any, params: string? )
        ---@field image_type integer
        ---@field image any
        ---@filed opts_svg table
        local PANEL = {}

        local surface_SetDrawColor = surface.SetDrawColor
        local surface_SetMaterial = surface.SetMaterial
        local surface_DrawTexturedRect = surface.DrawTexturedRect

        function PANEL:Init()
            self:newMethod( "setImage", function( pnl, img, params )
                local img_type = type( img )
                if img_type == "string" then
                    if string.hasSuffix( img, ".svg.txt" ) or string.hasSuffix( img, ".svg" ) then
                        pnl.image_type = 1
                        pnl.image = ash_svg.Load( img )
                    else
                        pnl.image_type = 0
                        pnl.image = Material( img, params )
                    end
                elseif img_type == "IMaterial" then
                    pnl.image_type = 0
                    pnl.image = img
                end
            end )
        end

        function PANEL:Paint( w, h )
            local img_type = self.image_type

            local max_w, max_h = w * self:get( "image.scaleW", 1 ), h * self:get( "image.scaleH", 1 )
            local size_w, size_h = max_w, max_h

            -- image.fit: "contain" (default, keeps aspect ratio), "cover" (fills, crops nothing, may overflow),
            -- "stretch" (old behaviour: fills the whole box, distorts)
            local fit = self:get( "image.fit", "contain" )

            if img_type == 0 and fit ~= "stretch" and self.image ~= nil then
                local tw, th = self.image:Width(), self.image:Height()

                if tw ~= nil and th ~= nil and tw > 0 and th > 0 and max_w > 0 and max_h > 0 then
                    local ratio = tw / th
                    local box_ratio = max_w / max_h

                    -- contain: width limits when the box is narrower than the image; cover: the opposite
                    local use_width = ( fit == "cover" ) ~= ( box_ratio < ratio )

                    if use_width then
                        size_w, size_h = max_w, max_w / ratio
                    else
                        size_w, size_h = max_h * ratio, max_h
                    end
                end
            end

            local x, y = w * 0.5 - (size_w * 0.5), h * 0.5 - (size_h * 0.5)

            if self.image then
                if img_type == 0 then
                    surface_SetDrawColor( self:getValue( "image.color", color_white ) )
                    surface_SetMaterial( self.image )
                    surface_DrawTexturedRect( x, y, size_w, size_h )
                elseif img_type == 1 then
                    local svg_method = self:get( "svg.method", "render" )
                    if svg_method == "render" then
                        local opts_svg = self.opts_svg or {}
                        self.opts_svg = opts_svg
                        local alpha = surface_GetAlphaMultiplier()
                        opts_svg.alpha = alpha

                        surface_SetAlphaMultiplier( 1 )
                        self.image:Render( x, y, size_w, size_h, opts_svg )
                        surface_SetAlphaMultiplier( alpha )
                    elseif svg_method == "draw" then
                        self.image:Draw( x, y, size_w, size_h )
                    end
                end
            end
        end

        vgui.Register( "ash.falcon.image", PANEL, "ash.falcon.panel" )
    end

    -------------------------------------------------------------------------
    -- Extensions: list, grid, model, slider, text entry, number, color palette, text button
    -------------------------------------------------------------------------

    local function toPx( v )
        if isnumber( v ) then return v end

        return ash_ui.scale( v )
    end

    --- Applies a plain value or a falcon.State now and on every change.
    --- Listeners are removed together with the panel (through addState).
    local function bindValue( pnl, value, apply )
        if istable( value ) and value.isState then
            apply( value:get() )
            pnl:addState( value, function( _, v )
                apply( v )
            end )
        elseif value ~= nil then
            apply( value )
        end
    end

    local function derive()
        local PANEL = {}

        for key, value in pairs( BASE_PANEL ) do
            PANEL[ key ] = value
        end

        return PANEL
    end

    --- Removes the old children and builds one child per item.
    --- `items` is a plain table or a falcon.State holding a table; `template` builds one item.
    local function populate( pnl )
        for _, child in ipairs( pnl:GetChildren() ) do
            child:Remove()
        end

        local list = pnl.listItems
        local template = pnl.listTemplate

        if list == nil or template == nil then return end

        local function fill()
            for i = 1, #list do
                template( list[ i ], i )
            end
        end

        if pnl.listMode == "grid" or pnl.listMode == "row" or pnl.listMode == "column" then
            pnl:context( fill )
        else
            pnl:tstack( fill )
            -- A list in a scroll panel has to know its own height
            pnl:SizeToChildren( false, true )
        end

        pnl:InvalidateLayout( true )
    end

    local function addListMethods( pnl, mode )
        pnl.listMode = mode

        pnl:newMethod( "items", function( p, value )
            bindValue( p, value, function( list )
                p.listItems = list or {}
                populate( p )
            end )
        end )

        -- Named "template", not "build": "build" is already the falcon method that applies the struct
        pnl:newMethod( "template", function( p, fn )
            p.listTemplate = fn
            populate( p )
        end )
    end

    -- list: items are stacked from top to bottom
    do
        local PANEL = derive()
        local base_init = PANEL.Init

        function PANEL:Init()
            base_init( self )

            self:set( "noDrawBackground", true )
            addListMethods( self, "list" )
        end

        vgui.Register( "ash.falcon.list", PANEL, "Panel" )
    end

    -- row: items go left to right, centred vertically; the row takes the width of its items.
    -- Items keep their own size (setSize), so squares and icons of different sizes line up.
    do
        local PANEL = derive()
        local base_init = PANEL.Init

        function PANEL:Init()
            base_init( self )

            self:set( "noDrawBackground", true )

            self.rowGap = 0

            addListMethods( self, "row" )

            local base_layout = self.PerformLayout

            self.PerformLayout = function( pnl, w, h )
                base_layout( pnl, w, h )
                pnl:layoutRow()
            end

            self:newMethod( "gap", function( pnl, v )
                pnl.rowGap = toPx( v )
                pnl:InvalidateLayout( true )
            end )
        end

        --- Children are aligned to the top; the row takes the width and the height of its children.
        function PANEL:layoutRow()
            local x = 0
            local max_h = 0
            local children = self:GetChildren()

            for i = 1, #children do
                local child = children[ i ]

                -- A nested panel must know its size before it is placed
                child:InvalidateLayout( true )
                child:SetPos( x, 0 )

                x = x + child:GetWide() + self.rowGap
                max_h = math.max( max_h, child:GetTall() )
            end

            local total_w = math.max( 0, x - self.rowGap )

            if self:GetWide() ~= total_w or self:GetTall() ~= max_h then
                self:SetSize( total_w, max_h )

                -- The parent may centre this row, so it has to lay out again
                local parent = self:GetParent()

                if IsValid( parent ) then
                    parent:InvalidateLayout( true )
                end
            end
        end

        vgui.Register( "ash.falcon.row", PANEL, "Panel" )
    end

    -- column: items go top to bottom, aligned to the left; the column takes the size of its items
    do
        local PANEL = derive()
        local base_init = PANEL.Init

        function PANEL:Init()
            base_init( self )

            self:set( "noDrawBackground", true )

            self.colGap = 0

            addListMethods( self, "column" )

            local base_layout = self.PerformLayout

            self.PerformLayout = function( pnl, w, h )
                base_layout( pnl, w, h )
                pnl:layoutColumn()
            end

            self:newMethod( "gap", function( pnl, v )
                pnl.colGap = toPx( v )
                pnl:InvalidateLayout( true )
            end )
        end

        function PANEL:layoutColumn()
            local y = 0
            local max_w = 0
            local children = self:GetChildren()

            for i = 1, #children do
                local child = children[ i ]

                child:InvalidateLayout( true )
                child:SetPos( 0, y )

                y = y + child:GetTall() + self.colGap
                max_w = math.max( max_w, child:GetWide() )
            end

            local total_h = math.max( 0, y - self.colGap )

            if self:GetWide() ~= max_w or self:GetTall() ~= total_h then
                self:SetSize( max_w, total_h )

                local parent = self:GetParent()

                if IsValid( parent ) then
                    parent:InvalidateLayout( true )
                end
            end
        end

        vgui.Register( "ash.falcon.column", PANEL, "Panel" )
    end

    -- grid: items are placed in rows, the number of columns follows the real width
    do
        local PANEL = derive()
        local base_init = PANEL.Init

        function PANEL:Init()
            base_init( self )

            self:set( "noDrawBackground", true )

            self.gridCell = 100
            self.gridGap = 0

            addListMethods( self, "grid" )

            local base_layout = self.PerformLayout

            self.PerformLayout = function( pnl, w, h )
                base_layout( pnl, w, h )
                pnl:layoutGrid( w )
            end

            self:newMethod( "cellSize", function( pnl, v )
                pnl.gridCell = toPx( v )
                pnl:InvalidateLayout( true )
            end )

            self:newMethod( "gap", function( pnl, v )
                pnl.gridGap = toPx( v )
                pnl:InvalidateLayout( true )
            end )
        end

        function PANEL:layoutGrid( w )
            local cell, gap = self.gridCell, self.gridGap
            local per_row = math.max( 1, math.floor( ( w - gap ) / ( cell + gap ) ) )
            local index = 0

            for _, child in ipairs( self:GetChildren() ) do
                local col = index % per_row
                local row = math.floor( index / per_row )

                child:SetPos( gap + col * ( cell + gap ), gap + row * ( cell + gap ) )

                index = index + 1
            end

            local rows = math.max( 1, math.ceil( index / per_row ) )
            local tall = gap + rows * ( cell + gap )

            if self:GetTall() ~= tall then
                self:SetTall( tall )
            end
        end

        vgui.Register( "ash.falcon.grid", PANEL, "Panel" )
    end

    -- model: preview of a player model (alium.model_panel)
    do
        local PANEL = derive()
        local base_init = PANEL.Init

        function PANEL:Init()
            base_init( self )

            self:set( "noDrawBackground", true )

            self.viewer = self:Add( "alium.model_panel" )
            self.viewer:Dock( FILL )

            -- Fires after the model is set, with the new entity: runAction( "modelChanged", ent )
            self:newMethod( "model", function( pnl, value )
                bindValue( pnl, value, function( path )
                    if path == nil or path == "" then return end

                    pnl.viewer:SetModel( path )
                    pnl:runAction( "modelChanged", pnl.viewer.Entity )
                end )
            end )

            self:newMethod( "camPos", function( pnl, v )
                pnl.viewer:SetCamPos( v )
            end )
        end

        vgui.Register( "ash.falcon.model", PANEL, "Panel" )
    end

    -- slider: alium.slider; the "change" action receives the new value
    do
        local PANEL = derive()
        local base_init = PANEL.Init

        function PANEL:Init()
            base_init( self )

            self:set( "noDrawBackground", true )

            local control = self:Add( "alium.slider" )
            control:Dock( FILL )
            control.OnChange = function( _, v )
                self:runAction( "change", v )
            end

            self.control = control

            self:newMethod( "min", function( pnl, v ) pnl.control:SetMin( v ) end )
            self:newMethod( "max", function( pnl, v ) pnl.control:SetMax( v ) end )
            self:newMethod( "decimals", function( pnl, v ) pnl.control:SetDecimals( v ) end )

            self:newMethod( "value", function( pnl, value )
                bindValue( pnl, value, function( x )
                    pnl.control:SetProgress( x )
                end )
            end )
        end

        vgui.Register( "ash.falcon.slider", PANEL, "Panel" )
    end

    -- text entry: the "change" action receives the text
    do
        local PANEL = derive()
        local base_init = PANEL.Init

        function PANEL:Init()
            base_init( self )

            self:set( "noDrawBackground", true )

            local control = self:Add( "DTextEntry" )
            control:Dock( FILL )
            control:SetPaintBackground( false )
            control.OnChange = function( s )
                self:runAction( "change", s:GetValue() )
            end

            self.control = control

            self:newMethod( "placeholder", function( pnl, v ) pnl.control:SetPlaceholderText( v ) end )
            self:newMethod( "font", function( pnl, v ) pnl.control:SetFont( v ) end )
            self:newMethod( "textColor", function( pnl, v ) pnl.control:SetTextColor( v ) end )
        end

        vgui.Register( "ash.falcon.text_entry", PANEL, "Panel" )
    end

    -- number: DNumberWang; the "change" action receives the number
    do
        local PANEL = derive()
        local base_init = PANEL.Init

        function PANEL:Init()
            base_init( self )

            self:set( "noDrawBackground", true )

            local control = self:Add( "DNumberWang" )
            control:Dock( FILL )
            control.OnValueChanged = function( s )
                self:runAction( "change", s:GetValue() )
            end

            self.control = control

            self:newMethod( "min", function( pnl, v ) pnl.control:SetMin( v ) end )
            self:newMethod( "max", function( pnl, v ) pnl.control:SetMax( v ) end )
            self:newMethod( "textColor", function( pnl, v ) pnl.control:SetTextColor( v ) end )

            self:newMethod( "value", function( pnl, value )
                bindValue( pnl, value, function( x )
                    pnl.control:SetValue( x )
                end )
            end )
        end

        vgui.Register( "ash.falcon.number", PANEL, "Panel" )
    end

    -- color palette: DColorPalette; the "change" action receives the Color
    do
        local PANEL = derive()
        local base_init = PANEL.Init

        function PANEL:Init()
            base_init( self )

            self:set( "noDrawBackground", true )

            local control = self:Add( "DColorPalette" )
            control:Dock( FILL )
            control.OnValueChanged = function( _, value )
                self:runAction( "change", value )
            end

            self.control = control
        end

        vgui.Register( "ash.falcon.color_palette", PANEL, "Panel" )
    end

    -- text button: a clickable panel with a centred label; use the "onClick" action
    do
        local PANEL = derive()
        local base_init = PANEL.Init

        local function applyText( pnl )
            local data = pnl.textData

            pnl.label:setTextData( {
                text = data.text or "",
                font = data.font,
                color = data.color,
            } )
        end

        function PANEL:Init()
            base_init( self )

            self.textData = {}

            self.label = self:Add( "ash.falcon.label" )
            self.label:dock( FILL )
            self.label:set( "staticSize", true )
            self.label:set( "align", TEXT_ALIGN_CENTER )
            self.label:mouseInput( false )

            self:newMethod( "text", function( pnl, v )
                pnl.textData.text = v
                applyText( pnl )
            end )

            self:newMethod( "font", function( pnl, v )
                pnl.textData.font = v
                applyText( pnl )
            end )

            self:newMethod( "textColor", function( pnl, v )
                pnl.textData.color = v
                applyText( pnl )
            end )
        end

        vgui.Register( "ash.falcon.text_button", PANEL, "Panel" )
    end

    -------------------------------------------------------------------------
    -- Constructors
    -------------------------------------------------------------------------

    local function create( panel_name, struct )
        assert( contex_panel ~= nil, "parent panel is required" )

        local pnl = contex_panel:Add( panel_name )

        pnl:struct( struct or {} )
            :build()

        if force_dock ~= nil then
            pnl:dock( force_dock )
        end

        return pnl
    end

    function falcon.list( struct ) return create( "ash.falcon.list", struct ) end
    function falcon.grid( struct ) return create( "ash.falcon.grid", struct ) end
    function falcon.row( struct ) return create( "ash.falcon.row", struct ) end
    function falcon.column( struct ) return create( "ash.falcon.column", struct ) end
    function falcon.model( struct ) return create( "ash.falcon.model", struct ) end
    function falcon.slider( struct ) return create( "ash.falcon.slider", struct ) end
    function falcon.textEntry( struct ) return create( "ash.falcon.text_entry", struct ) end
    function falcon.numberWang( struct ) return create( "ash.falcon.number", struct ) end
    function falcon.colorPalette( struct ) return create( "ash.falcon.color_palette", struct ) end
    function falcon.textButton( struct ) return create( "ash.falcon.text_button", struct ) end
end



do
    ---@return ash.falcon.scroll
    local function scroll( struct )
        assert( contex_panel ~= nil, "parent panel is required" )

        local panel = contex_panel:Add( "ash.falcon.scroll" )
        ---@cast panel ash.falcon.scroll

        panel:struct( struct )
            :build()

        if force_dock ~= nil then
            panel:dock( force_dock )
        end

        return panel
    end

    falcon.scroll = scroll


    ---@param name string
    ---@param struct table
    ---@return ash.falcon.frame
    local function root( name, struct )
        local panel = ash_ui.setPanel( name, "ash.falcon.frame", nil )
        ---@cast panel ash.falcon.frame

        panel:struct( struct )
            :build()

        if force_dock ~= nil then
            panel:dock( force_dock )
        end

        return panel
    end

    falcon.root = root

    ---@return ash.falcon.button
    local function button( struct )
        assert( contex_panel ~= nil, "parent panel is required" )


        local panel = contex_panel:Add( "ash.falcon.button" )
        ---@cast panel ash.falcon.button

        panel:struct( struct )
            :build()

        if force_dock ~= nil then
            panel:dock( force_dock )
        end

        return panel
    end

    falcon.button = button

    ---@return ash.falcon.layout
    local function layout( struct )
        assert( contex_panel ~= nil, "parent panel is required" )

        local panel = contex_panel:Add( "ash.falcon.layout" )
        ---@cast panel ash.falcon.layout

        panel:struct( struct )
            :build()

        if force_dock ~= nil then
            panel:dock( force_dock )
        end

        return panel
    end

    falcon.layout = layout

    ---@return ash.falcon.label
    local function label( struct )
        assert( contex_panel ~= nil, "parent panel is required" )

        local panel = contex_panel:Add( "ash.falcon.label" )
        ---@cast panel ash.falcon.label

        panel:struct( struct )
            :build()

        if force_dock ~= nil then
            panel:dock( force_dock )
        end

        return panel
    end

    falcon.label = label

    ---@return ash.falcon.model_icon
    local function modelIcon( struct )
        assert( contex_panel ~= nil, "parent panel is required" )

        local panel = contex_panel:Add( "ash.falcon.model_icon" )
        ---@cast panel ash.falcon.model_icon

        panel:struct( struct )
            :build()

        if force_dock ~= nil then
            panel:dock( force_dock )
        end

        return panel
    end

    falcon.modelIcon = modelIcon

    ---@return ash.falcon.panel
    local function panel( struct )
        assert( contex_panel ~= nil, "parent panel is required" )

        local pnl = contex_panel:Add( "ash.falcon.panel" )
        ---@cast pnl ash.falcon.panel

        pnl:struct( struct )
            :build()

        if force_dock ~= nil then
            pnl:dock( force_dock )
        end

        return pnl
    end

    falcon.panel = panel

    local function image( struct )
        assert( contex_panel ~= nil, "parent panel is required" )

        local pnl = contex_panel:Add( "ash.falcon.image" )
        ---@cast pnl ash.falcon.image

        pnl:struct( struct )
            :build()

        if force_dock ~= nil then
            pnl:dock( force_dock )
        end

        return pnl
    end

    falcon.image = image
end


return falcon
