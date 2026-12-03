-- Azeroth Survivors 0.87.0+ supplies these APIs before addon initialization.
-- The clock, encounters and run counters are owned by the game; this module draws them.
DFRL:NewMod("RunTimers", 5, function()
    local path = DFRL:GetInfoOrCons("tex") .. "timer\\"
    local BAR_WIDTH = 280
    local ROW_HEIGHT = 48
    local DEBUFF_SIZE, DEBUFF_GAP = 18, 4
    local SKULL_ICON = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"
    local ATTACK_ICON = "Interface\\Cursor\\Attack.blp"
    local CACHE_ICON = DFRL:GetInfoOrCons("tex") .. "waypoint\\Chest.blp"
    local COINS_ICON = DFRL:GetInfoOrCons("tex") .. "tally\\Coins.blp"
    local MARKER_SIZE = 18
    local ACTIVE_GLOW_PERIOD = 2.4
    local ACTIVE_GLOW_MIN_ALPHA, ACTIVE_GLOW_MAX_ALPHA = 0.5, 0.85
    local FLOW_WIDTH, FLOW_SPEED = 64, 32
    local FLOW_INTERVAL = 1 / 20
    local FLOW_SPACING = (BAR_WIDTH + FLOW_WIDTH) / 5 / 1.7
    local FLOW_COUNT = math.ceil((BAR_WIDTH + FLOW_WIDTH) / FLOW_SPACING)
    local FLOW_SPAN = FLOW_SPACING * FLOW_COUNT
    local RED_SPARKLE_OPACITY = 0.85
    local TALLY_COUNTER_INTERVAL = { normal = 0.25, performance = 5 }
    local performanceMode = DFRL.display.Get("performanceMode")
    local PHASES = {
        ready = true,
        playing = true,
        choosing = true,
        paused = true,
        dead = true,
        victory = true,
    }

    local function IsNumber(value) return type(value) == "number" and value >= 0 and value - value == 0 end

    local function Clock(seconds)
        seconds = math.floor(seconds)
        return string.format("%02d:%02d", math.floor(seconds / 60), math.mod(seconds, 60))
    end

    local function Read(name)
        if type(getglobal(name)) ~= "function" then return nil end
        local ok, value = pcall(getglobal(name))
        if ok then return value end
        return nil
    end

    local function CreateRunAffixes(owner)
        local rowWidth, rowHeight, iconSize, gap = 25, 23, 16, 5
        local iconOffsetX = rowWidth / 29
        local definitions = {
            bolstering = {
                name = "Bolstering",
                hint = "A death makes the enemies near it tougher and stronger, stacking.",
                left = 0,
            },
            sanguine = {
                name = "Sanguine",
                hint = "A slain elite leaves a pool that heals enemies standing in it.",
                left = 64 / 256,
            },
            explosive = {
                name = "Explosive",
                hint = "Orbs come out of the horde: only direct hits hurt them, so kill them before they burst.",
                left = 128 / 256,
            },
        }
        -- Affix artwork copyright Blizzard Entertainment; third_party/HeroicAffixes-ARTWORK.md.
        local atlas = path .. "Affixes.blp"
        local rimPath = DFRL:GetInfoOrCons("tex") .. "minimap\\LauncherBackground.blp"
        local view = { rows = {}, keys = {}, seen = {}, count = 0, width = 0, height = rowHeight, received = 0 }
        local detached = CreateFrame("Frame", nil, UIParent)
        detached:SetWidth(rowWidth * 3 + gap * 2)
        detached:SetHeight(rowHeight)
        detached:SetFrameStrata("HIGH")
        detached:EnableMouse(false)
        detached:Hide()
        local root = CreateFrame("Frame", nil, owner)
        root:SetWidth(rowWidth * 3 + gap * 2)
        root:SetHeight(rowHeight)
        root:EnableMouse(false)
        root:Hide()
        view.root, view.detached = root, detached
        HookScript(root, "OnShow", function() view.presentationDirty = true end)
        function view:HeaderWidth()
            if self.attached then return self.width end
            if not DFRL.layout.IsHidden("heroicAffixes") and not DFRL.layout.IsPlaced("heroicAffixes") then
                local ratio = detached:GetEffectiveScale() / owner:GetEffectiveScale()
                return IsNumber(ratio) and ratio > 0 and self.width * ratio or 0
            end
            return 0
        end
        function view:FirstCenter(fillWidth)
            -- With both captions shown, the centered affixes leave the numeral at its fixed percentage.
            if self.bothCaptions or (root.affixPoint ~= "BOTTOMLEFT" and root.affixPoint ~= "TOPLEFT") then return end
            if not self.attached or not self.rows[1] or not self.rows[1].active or not root:IsVisible() then return end
            local frameWidth, x = owner:GetWidth(), root.affixX
            if
                not IsNumber(frameWidth)
                or frameWidth <= 0
                or not IsNumber(fillWidth)
                or fillWidth <= 0
                or type(x) ~= "number"
                or x - x ~= 0
            then
                return
            end
            return x + rowWidth / 2 + iconOffsetX - (frameWidth - fillWidth) / 2
        end
        function view:Anchor(frame, force)
            local ratio = owner:GetEffectiveScale() / frame:GetEffectiveScale()
            if not IsNumber(ratio) or ratio <= 0 then return end
            local attached = self.attached and frame == root
            local below = attached and self.below
            local point, target = below and "TOP" or "BOTTOM", below and "BOTTOM" or "TOP"
            local x = 0
            if not self.bothCaptions then
                point, target = point .. "LEFT", target .. "LEFT"
                x = math.min(
                    attached and 18 or 0,
                    (owner:GetWidth() - (self.captionWidth or 0)) / 2 - 8 - frame:GetWidth() / ratio
                )
                x = x * ratio
            end
            local y = 2 * ratio
            if attached then
                y = (2 + ((self.captionHeight or rowHeight) - rowHeight) / 2) * ratio
                if below then y = -y end
            end
            if
                force
                or frame.affixPoint ~= point
                or not T.NearlyEqual(frame.affixX, x)
                or not T.NearlyEqual(frame.affixY, y)
            then
                frame:ClearAllPoints()
                frame:SetPoint(point, owner, target, x, y)
                frame.affixPoint, frame.affixX, frame.affixY = point, x, y
            end
        end
        function view:Place()
            if self.attached then
                self:Anchor(root)
            elseif self.registered then
                DFRL.layout.Place("heroicAffixes")
            end
        end
        function view:Context(runVisible, bossVisible, captionWidth, captionHeight, below)
            local both = runVisible and bossVisible and true or false
            local width, scale = owner:GetWidth(), owner:GetEffectiveScale()
            local laneChanged = self.captionHeight ~= captionHeight or self.below ~= below
            self.captionHeight, self.below = captionHeight, below
            if
                self.bothCaptions ~= both
                or self.captionWidth ~= captionWidth
                or self.ownerWidth ~= width
                or not T.NearlyEqual(self.ownerScale, scale)
                or (self.attached and laneChanged)
            then
                self.bothCaptions, self.captionWidth, self.ownerWidth, self.ownerScale =
                    both, captionWidth, width, scale
                self:Place()
            end
        end
        function view:SyncAttachment()
            local attached = not DFRL.display.Get("detachAffixes")
            if self.attached == attached then return end
            if root:IsShown() then root:Hide() end
            self.attached = attached
            local seat = attached and owner or detached
            if root:GetParent() ~= seat then root:SetParent(seat) end
            if not T.NearlyEqual(root:GetScale(), 1) then root:SetScale(1) end
            local level = seat:GetFrameLevel() + 1
            if root:GetFrameLevel() ~= level then root:SetFrameLevel(level) end
            for _, row in ipairs(self.rows) do
                if row:GetFrameLevel() ~= level + 1 then row:SetFrameLevel(level + 1) end
            end
            root.affixPoint, root.affixX, root.affixY = nil, nil, nil
            if attached then
                detached:Hide()
            else
                root:ClearAllPoints()
                root:SetPoint("TOPLEFT", detached, "TOPLEFT", 0, 0)
                detached:Show()
            end
            self.presentationDirty = true
            self:Place()
            if self.count > 0 then root:Show() end
            if self.onBounds then self.onBounds() end
        end
        function view:RegisterLayout()
            self.registered = true
            DFRL.layout.Register("heroicAffixes", detached, function(frame) self:Anchor(frame, true) end, {
                onlyWhenShown = true,
                refreshDefault = true,
                onEdit = function()
                    self.presentationDirty = true
                    if self.onBounds then self.onBounds() end
                end,
                onResize = function()
                    if self.onBounds then self.onBounds() end
                end,
            })
            DFRL.layout.ListenVisibility("heroicAffixes", function()
                self.presentationDirty = true
                if self.onBounds then self.onBounds() end
            end)
        end
        local function HideHover(row)
            if GameTooltip and GameTooltip:IsOwned(row) then GameTooltip:Hide() end
        end
        local function ShowHover(row)
            if
                not GameTooltip
                or not row:IsVisible()
                or not row.title
                or DFRL.layout.IsEditing()
                or DFRL.layout.IsHidden("tooltip")
            then
                return
            end
            GameTooltip:SetOwner(row, "ANCHOR_BOTTOM")
            GameTooltip:SetText(row.title, 1, 0.82, 0)
            if row.hint then GameTooltip:AddLine(row.hint, 1, 1, 1, true) end
            GameTooltip:Show()
        end
        local function Bind(texture, wanted)
            if texture.affixPath == wanted then return true end
            local loaded = texture:SetTexture(wanted)
            local assigned = texture:GetTexture()
            if T.TextureAssigned(loaded, assigned, wanted) then
                texture.affixPath = wanted
                return true
            end
            texture.affixPath = nil
            if assigned then texture:SetTexture(nil) end
            return false
        end
        local function Row(index)
            local row = view.rows[index]
            if row then return row end
            row = CreateFrame("Frame", nil, root)
            row:SetWidth(rowWidth)
            row:SetHeight(rowHeight)
            row:EnableMouse(false)
            row:Hide()
            row.icon = row:CreateTexture(nil, "ARTWORK")
            row.icon:SetWidth(iconSize)
            row.icon:SetHeight(iconSize)
            -- The gold opening is one source pixel right of the cropped
            -- canvas center; its left-side shadow is wider than the right.
            row.icon:SetPoint("CENTER", row, "CENTER", iconOffsetX, 0)
            row.rim = row:CreateTexture(nil, "BACKGROUND")
            row.rim:SetWidth(rowWidth)
            row.rim:SetHeight(rowHeight)
            row.rim:SetPoint("CENTER", row, "CENTER", 0, 0)
            row.rim:SetTexCoord(0, 29 / 32, 3 / 32, 29 / 32)
            row:SetScript("OnEnter", function() ShowHover(row) end)
            row:SetScript("OnLeave", function() HideHover(row) end)
            T.RegisterTooltipIcon(row, row.icon, "below")
            table.insert(view.rows, row)
            return row
        end
        local function HideRow(row)
            HideHover(row)
            if row:IsShown() then row:Hide() end
            if row.active then row:EnableMouse(false) end
            row.active, row.key, row.title, row.hint = false, nil, nil, nil
        end
        function view:Clear(retire)
            if retire then
                self.blockedPacket, self.blockedStamp = _G.AZS_ZONE, _G.AZS_ZONE_UPDATED
                self.blockedReceived = self.received
            end
            if self.count == 0 and not self.packet and not self.retry then return end
            if root:IsShown() then root:Hide() end
            for _, row in ipairs(self.rows) do
                HideRow(row)
            end
            for key in pairs(self.keys) do
                self.keys[key] = nil
            end
            for key in pairs(self.seen) do
                self.seen[key] = nil
            end
            local changed = self.width ~= 0
            self.count, self.width, self.retry = 0, 0, false
            self.packet, self.stamp, self.acceptedReceived, self.text, self.language = nil, nil, nil, nil, nil
            if changed and self.onBounds then self.onBounds() end
        end
        function view:ZoneChanged()
            self.received = self.received + 1
            self:Clear()
        end
        local function Snapshot(allowed)
            if not allowed then return end
            local packet, stamp = _G.AZS_ZONE, _G.AZS_ZONE_UPDATED
            if
                type(packet) ~= "table"
                or not IsNumber(stamp)
                or not IsNumber(packet.heroic)
                or packet.heroic <= 0
                or packet.heroic ~= math.floor(packet.heroic)
                or (
                    packet == view.blockedPacket
                    and stamp == view.blockedStamp
                    and view.received == view.blockedReceived
                )
            then
                return
            end
            return packet, stamp
        end
        function view:HeroicLevel(allowed)
            local packet = Snapshot(allowed)
            return packet and packet.heroic or nil
        end
        function view:Update(allowed, retry)
            if not allowed then
                if self.packet then self:Clear() end
                return
            end
            local seat = self.attached and owner or detached
            if not seat:IsVisible() then return end
            local packet, stamp = Snapshot(true)
            if not packet or type(packet.affixes) ~= "string" or packet.affixes == "" then
                if self.packet then self:Clear() end
                return
            end
            local language = DFRL.locale.code
            if
                self.packet == packet
                and self.stamp == stamp
                and self.acceptedReceived == self.received
                and self.text == packet.affixes
                and self.language == language
                and not self.presentationDirty
                and (not self.retry or not retry)
            then
                return
            end
            for key in pairs(self.seen) do
                self.seen[key] = nil
            end
            local count = 0
            for key in string.gfind(packet.affixes, "[^,]+") do
                if not self.seen[key] then
                    count = count + 1
                    self.keys[count], self.seen[key] = key, true
                end
            end
            for index = count + 1, self.count do
                self.keys[index] = nil
            end
            local width = count > 0 and count * rowWidth + (count - 1) * gap or 0
            local boundsChanged = self.width ~= width
            self.count, self.width = count, width
            if boundsChanged then
                local frameWidth = math.max(rowWidth, width)
                if not T.NearlyEqual(root:GetWidth(), frameWidth) then root:SetWidth(frameWidth) end
                if not T.NearlyEqual(detached:GetWidth(), frameWidth) then detached:SetWidth(frameWidth) end
                self:Place()
            end
            if count > 0 then
                if not root:IsShown() then root:Show() end
            elseif root:IsShown() then
                root:Hide()
            end
            self.retry = false
            local firstActive = self.rows[1] and self.rows[1].active or false
            for index = 1, count do
                local key = self.keys[index]
                local definition = definitions[key]
                local row = Row(index)
                local title = definition and DFRL.locale.Native(definition.name) or key
                local hint = definition and DFRL.locale.Native(definition.hint) or nil
                if row.key ~= key or row.title ~= title or row.hint ~= hint then
                    HideHover(row)
                    row.key, row.title, row.hint = key, title, hint
                end
                local x = (index - 1) * (rowWidth + gap)
                if row.x ~= x then
                    row:ClearAllPoints()
                    row:SetPoint("LEFT", root, "LEFT", x, 0)
                    row.x = x
                end
                local wanted = definition and atlas or SKULL_ICON
                local iconReady = Bind(row.icon, wanted)
                local rimReady = Bind(row.rim, rimPath)
                local left = definition and definition.left or 0
                if row.uvKey ~= key then
                    row.icon:SetTexCoord(left, definition and left + 64 / 256 or 1, 0, 1)
                    row.uvKey = key
                end
                if iconReady and rimReady then
                    if not row.active then
                        row:EnableMouse(true)
                        row:Show()
                        row.active = true
                    end
                else
                    HideRow(row)
                    self.retry = true
                end
            end
            for index = count + 1, table.getn(self.rows) do
                HideRow(self.rows[index])
            end
            self.packet, self.stamp, self.acceptedReceived = packet, stamp, self.received
            self.text, self.language, self.presentationDirty = packet.affixes, language, false
            if self.onBounds and (boundsChanged or firstActive ~= (self.rows[1] and self.rows[1].active or false)) then
                self.onBounds()
            end
        end
        view:SyncAttachment()
        return view
    end

    local function RunLength()
        local maximum = Read("AZS_GetRunLength")
        if IsNumber(maximum) and maximum > 0 then return maximum end
        -- ReloadUI creates fresh Lua tables, but AZSZONE is only sent once
        -- per run. The recurring AZSRUN line carries the same native final-
        -- boss time in fin, so no guessed duration or local clock is needed.
        local state = AZS_RUN
        if type(state) == "table" and IsNumber(state.fin) and state.fin > 0 then return state.fin end
        return nil
    end

    local function Texture(parent, name, layer, width, height, right, bottom)
        local texture = parent:CreateTexture(nil, layer)
        texture:SetTexture(path .. name .. ".blp")
        texture:SetWidth(width)
        texture:SetHeight(height)
        texture:SetTexCoord(0, right, 0, bottom)
        return texture
    end

    -- A separate Layout owner retains detached geometry while the captions are
    -- attached. Only presentation moves; native clock and countdown readers stay shared.
    local function CreateRunText()
        local view = { active = false }
        local detached = CreateFrame("Frame", "SurvivorsDragonUiRunTimerText", UIParent)
        detached:SetWidth(BAR_WIDTH + 16)
        detached:SetHeight(22)
        detached:SetFrameStrata("HIGH")
        detached:EnableMouse(false)
        detached:Hide()
        local root = CreateFrame("Frame", nil, detached)
        root:EnableMouse(false)
        root:SetAllPoints(detached)
        view.root, view.detached = root, detached
        function view:Visible() return root:IsVisible() end
        function view:CanDraw()
            if self.separate then
                return self.active and not DFRL.layout.IsHidden("runTimerText") and UIParent:IsVisible()
            end
            return self.owner and self.owner:IsVisible()
        end
        function view:SyncVisibility()
            local shown = self.separate and self.active and self.hasCaptions
            if shown then
                if not detached:IsShown() then detached:Show() end
            elseif detached:IsShown() then
                detached:Hide()
            end
        end
        function view:SetActive(active)
            if self.active == active then return end
            self.active = active
            self:SyncVisibility()
        end
        function view:Anchor(frame)
            if not self.owner then return end
            local ratio = self.owner:GetEffectiveScale() / frame:GetEffectiveScale()
            if not IsNumber(ratio) or ratio <= 0 then return end
            frame:ClearAllPoints()
            frame:SetPoint(
                self.below and "TOP" or "BOTTOM",
                self.owner,
                self.below and "BOTTOM" or "TOP",
                0,
                (self.below and -2 or 2) * ratio
            )
        end
        function view:SyncAttachment()
            if not self.owner then return end
            local separate = DFRL.display.Get("detachRunText")
            if self.separate == separate then return end
            self.separate = separate
            local seat = separate and detached or self.overlay
            root:SetParent(seat)
            root:ClearAllPoints()
            root:SetAllPoints(seat)
            root:SetFrameLevel(seat:GetFrameLevel() + 1)
            if self.onShow then
                self.onShow()
            elseif self.onBounds then
                self.onBounds()
            end
            self:SyncVisibility()
        end
        function view:Context(hasCaptions, width, height, below)
            self.hasCaptions = hasCaptions
            local changed = self.below ~= below
            self.below = below
            width, height = math.max(BAR_WIDTH + 16, width), math.max(1, height)
            if not T.NearlyEqual(detached:GetWidth(), width) then
                detached:SetWidth(width)
                changed = true
            end
            if not T.NearlyEqual(detached:GetHeight(), height) then
                detached:SetHeight(height)
                changed = true
            end
            if changed and self.registered then DFRL.layout.Place("runTimerText") end
            self:SyncVisibility()
        end
        function view:Bind(owner, overlay)
            self.owner, self.overlay = owner, overlay
            self:SyncAttachment()
            DFRL.display.Listen(function() self:SyncAttachment() end)
        end
        function view:RegisterLayout()
            self.registered = true
            DFRL.layout.Register("runTimerText", detached, function(frame) self:Anchor(frame) end, {
                refreshDefault = true,
                handleAvailable = function()
                    return DFRL.display.Get("detachRunText") and DFRL.display.Get("customRunTimer")
                end,
                onResize = function()
                    if self.onShow then
                        self.onShow()
                    elseif self.onBounds then
                        self.onBounds()
                    end
                end,
            })
            HookScript(root, "OnShow", function()
                if self.onShow then self.onShow() end
            end)
        end
        return view
    end

    local function Pill(name, fillName, clipped, captionParent)
        local frame = CreateFrame("Frame", name, UIParent)
        frame:SetWidth(BAR_WIDTH + 16)
        frame:SetHeight(31)
        frame:SetFrameStrata("HIGH")
        frame:EnableMouse(false)
        -- The run timer reserves BACKGROUND for effects behind the pill.
        local backgroundLayer = clipped and "BACKGROUND" or "BORDER"
        local background =
            Texture(frame, "BackgroundFixed", backgroundLayer, BAR_WIDTH + 4, 18, (BAR_WIDTH + 4) / 512, 18 / 32)
        background:SetPoint("LEFT", frame, "LEFT", 6, 0)

        local bar = CreateFrame("StatusBar", nil, frame)
        bar:SetHeight(15)
        bar:SetPoint("LEFT", frame, "LEFT", 8, 0)
        bar:SetPoint("RIGHT", frame, "RIGHT", -8, 0)
        bar:SetMinMaxValues(0, 1)
        local fill
        if clipped then
            fill = T.NewClippedFill(bar)
            fill.SetTexture(path .. fillName .. ".blp")
            fill.RefreshWidth(BAR_WIDTH)
        else
            bar:SetStatusBarTexture(path .. fillName .. ".blp")
        end
        bar:SetValue(0)

        local overlay = CreateFrame("Frame", nil, frame)
        overlay:SetAllPoints(frame)
        overlay:SetFrameLevel(bar:GetFrameLevel() + 1)
        local left = Texture(overlay, "BorderLeft", "OVERLAY", 35, 31, 35 / 64, 31 / 32)
        left:SetPoint("LEFT", frame, "LEFT", 0, 0)
        local right = Texture(overlay, "BorderRight", "OVERLAY", 35, 31, 35 / 64, 31 / 32)
        right:SetPoint("RIGHT", frame, "RIGHT", 0, 0)
        local center = Texture(overlay, "BorderCenter", "OVERLAY", BAR_WIDTH - 54, 31, 1, 31 / 32)
        center:SetPoint("LEFT", left, "RIGHT", 0, 0)
        center:SetPoint("RIGHT", right, "LEFT", 0, 0)
        local text = (captionParent or overlay):CreateFontString(nil, "OVERLAY")
        T.SetFont(text, 14, "OUTLINE")
        text:SetPoint("BOTTOM", frame, "TOP", 0, 2)
        text:SetTextColor(1, 1, 1)
        frame.paintedWidth = BAR_WIDTH
        function frame.RefreshWidth(outerWidth)
            outerWidth = outerWidth or frame:GetWidth()
            local inset = math.min(8, outerWidth / 4)
            local width = outerWidth - inset * 2
            if T.NearlyEqual(frame.paintedWidth, width) then
                frame.paintedOuterWidth = outerWidth
                return
            end
            -- Stretch the original background sample and keep the fill bounds aligned.
            local capWidth = math.min(35, outerWidth * 0.49)
            left:SetWidth(capWidth)
            right:SetWidth(capWidth)
            background:SetWidth(width + inset / 2)
            background:ClearAllPoints()
            background:SetPoint("LEFT", frame, "LEFT", inset * 0.75, 0)
            bar:ClearAllPoints()
            bar:SetPoint("LEFT", frame, "LEFT", inset, 0)
            bar:SetPoint("RIGHT", frame, "RIGHT", -inset, 0)
            frame.paintedWidth, frame.paintedOuterWidth = width, outerWidth
            if fill then fill.RefreshWidth(width) end
        end
        frame:Hide()
        return frame, bar, text, overlay, fill
    end

    local function BindBossMarkerArt(marker, art)
        if marker.bossArt == art then return end
        marker.hasBossArt = marker.skull:SetTexture(art.timer) ~= false
        if not marker.hasBossArt then marker.skull:SetTexture(SKULL_ICON) end
        marker.bossArt = art
    end

    local function NewRunMarker(parent)
        local marker = CreateFrame("Frame", nil, parent)
        marker:SetWidth(MARKER_SIZE)
        marker:SetHeight(MARKER_SIZE)
        marker:SetFrameLevel(parent:GetFrameLevel() + 1)
        marker:SetAlpha(1)
        marker:EnableMouse(false)
        marker.skull = marker:CreateTexture(nil, "ARTWORK")
        marker.skull:SetWidth(MARKER_SIZE)
        marker.skull:SetHeight(MARKER_SIZE)
        marker.skull:SetPoint("CENTER", marker, "CENTER", 0, 0)
        marker.skull:SetVertexColor(1, 1, 1, 1)
        marker.skull:SetAlpha(1)
        return marker
    end

    local HEROIC_NUMERAL_COLORS = {
        { 0.38, 0.84, 1 },
        { 0.66, 0.76, 0.83 },
        { 1, 0.65, 0.43 },
        { 1, 0.3, 0.18 },
        { 1, 0.1, 0.08 },
        { 1, 161 / 255, 108 / 255 },
        { 252 / 255, 116 / 255, 122 / 255 },
        { 244 / 255, 135 / 255, 169 / 255 },
        { 222 / 255, 157 / 255, 205 / 255 },
        { 1, 211 / 255, 200 / 255 },
    }

    local function NewHeroicNumeral(bar, border, affixes)
        local view = {}
        -- Bildad I/V/X raster artwork; personal-use notice in timer/LICENSE.txt.
        local atlas = path .. "HeroicNumerals.blp"
        local rim
        local function NewRimTexture(asset)
            local texture = border:GetParent():CreateTexture(nil, "BACKGROUND")
            texture:SetTexture(DFRL:GetInfoOrCons("tex") .. "tally\\" .. asset .. ".blp")
            texture:SetBlendMode("ADD")
            return texture
        end
        function view:HideRim()
            if not rim or not rim.rank then return end
            for _, glow in ipairs(rim.glows) do
                glow:Hide()
            end
            for index = 1, rim.rank - 4 do
                rim.embers[index]:Hide()
            end
            rim.rank, rim.paintedAt = nil, nil
        end
        function view:AnimateRim()
            local rank = self.rank
            if performanceMode or not rank or rank < 6 or not border:IsVisible() then
                self:HideRim()
                return
            end
            local now, paused, resumed = T.AnimationTime()
            local changing = not rim or rim.rank ~= rank
            if not changing and (paused or resumed or now - rim.paintedAt < FLOW_INTERVAL) then return end
            local intensity = (rank - 6) / 4
            local emberCount = rank - 4
            if changing then
                self:HideRim()
                if not rim then
                    rim = { glows = { NewRimTexture("AffordableGlow"), NewRimTexture("AffordableGlow") }, embers = {} }
                    rim.glows[1]:SetPoint("CENTER", bar, "LEFT", 5, 0)
                    rim.glows[2]:SetPoint("CENTER", bar, "RIGHT", -5, 0)
                end
                for _, glow in ipairs(rim.glows) do
                    glow:SetWidth(36 + 14 * intensity)
                    glow:SetHeight(34 + 10 * intensity)
                    glow:SetVertexColor(1, 0.43 - 0.34 * intensity, 0.07)
                end
                for index = 1, emberCount do
                    local ember = rim.embers[index] or NewRimTexture("AffordableSparkle")
                    rim.embers[index] = ember
                    ember:SetWidth(5 + 2 * intensity)
                    ember:SetHeight(5 + 2 * intensity)
                    ember:SetVertexColor(1, 0.64 - 0.38 * intensity, 0.18)
                end
                rim.rank = rank
            end
            for index, glow in ipairs(rim.glows) do
                local pulse = 0.5 + 0.5 * math.sin(now * (2.2 + 2.6 * intensity) + (index - 1) * math.pi)
                glow:SetAlpha(0.22 + 0.29 * intensity + pulse * (0.15 + 0.15 * intensity))
                if changing then glow:Show() end
            end
            for index = 1, emberCount do
                local ember = rim.embers[index]
                local left = math.mod(index, 2) == 1
                local travel = math.mod(now * (0.42 + 0.51 * intensity) + index * 0.37, 1)
                local drift = 4 - travel * (12 + 6 * intensity)
                local rise = -12 + travel * (24 + 6 * intensity)
                ember:SetPoint("CENTER", bar, left and "LEFT" or "RIGHT", left and drift or -drift, rise)
                ember:SetAlpha(math.sin(travel * math.pi) * (0.45 + 0.4 * intensity))
                if changing then ember:Show() end
            end
            rim.paintedAt = now
        end
        function view:Clear()
            self:HideRim()
            if self.texture and self.texture:IsShown() then self.texture:Hide() end
            self.rank, self.maximum = nil, nil
        end
        function view:Resize(width)
            if not self.rank or not self.texture or not border:IsVisible() then return end
            local center = affixes and affixes:FirstCenter(width)
            if type(center) ~= "number" or center - center ~= 0 then center = width * 3 / 32 end
            -- Keep the whole 32-unit cell inside exceptionally narrow bars.
            local x = math.max(16, math.min(width - 16, center))
            -- The visible glyph sits one source pixel above its cell center.
            local y = -0.25
            if not T.NearlyEqual(self.x, x) or self.y ~= y then
                self.texture:ClearAllPoints()
                self.texture:SetPoint("CENTER", bar, "LEFT", x, y)
                self.x, self.y = x, y
            end
        end
        function view:Update(rank, maximum, width)
            if
                not IsNumber(rank)
                or rank < 1
                or rank > 10
                or rank ~= math.floor(rank)
                or not IsNumber(maximum)
                or maximum <= 0
                or not IsNumber(width)
                or width < 32
            then
                self:Clear()
                return
            end
            if not border:IsVisible() then return end
            self.rank, self.maximum = rank, maximum
            if not self.texture then
                -- Four columns/rows of 128-by-64 source cells, drawn at quarter size.
                self.texture = border:CreateTexture(nil, "ARTWORK")
                self.texture:SetWidth(32)
                self.texture:SetHeight(16)
                self.texture:Hide()
            end
            local texture = self.texture
            if not self.bound then
                local loaded = texture:SetTexture(atlas)
                local assigned = texture:GetTexture()
                if not T.TextureAssigned(loaded, assigned, atlas) then
                    if assigned then texture:SetTexture(nil) end
                    if texture:IsShown() then texture:Hide() end
                    return
                end
                self.bound = true
            end
            if self.paintedRank ~= rank then
                local column, row = math.mod(rank - 1, 4), math.floor((rank - 1) / 4)
                texture:SetTexCoord(column / 4, (column + 1) / 4, row / 4, (row + 1) / 4)
                local color = HEROIC_NUMERAL_COLORS[rank]
                texture:SetVertexColor(color[1], color[2], color[3], 1)
                self.paintedRank = rank
            end
            self:Resize(width)
            if not texture:IsShown() then texture:Show() end
        end
        return view
    end

    local function CreateBossHealthLoss()
        local loss = { active = {}, count = 0 }
        local duration = 0.95

        local function Edge(row, now)
            local age = now - row.lossStart
            if age < 0 or age >= duration then return row.lossTo end
            return row.lossTo + (row.lossFrom - row.lossTo) * (1 - age / duration) ^ 1.45
        end

        function loss:Clear(row)
            if row.lossTexture and row.lossTexture:IsShown() then row.lossTexture:Hide() end
            if self.active[row] then
                self.active[row] = nil
                self.count = self.count - 1
            end
            row.lossValue, row.lossMaximum, row.lossKey, row.lossName = nil, nil, nil, nil
            row.lossFrom, row.lossTo, row.lossStart = nil, nil, nil
        end

        function loss:ClearAll(rows)
            if rows then
                for _, row in pairs(rows) do
                    self:Clear(row)
                end
            else
                for row in pairs(self.active) do
                    self:Clear(row)
                end
            end
        end

        local function Paint(row, edge)
            local width = T.GetLocalWidth(row.bar)
            if not IsNumber(width) or width <= 0 then return end
            local texture = row.lossTexture
            if not texture then
                texture = row.overlay:CreateTexture(nil, "BACKGROUND")
                texture:Hide()
                row.lossTexture = texture
            end
            local tintChanged = not row.lossReady or row.lossColor ~= row.color
            if not row.lossReady then
                local wanted = path .. "FillWhite.blp"
                local loaded = texture:SetTexture(wanted)
                local assigned = texture:GetTexture()
                if not T.TextureAssigned(loaded, assigned, wanted) then return end
                texture:SetTexCoord(0, 1, 0, 15 / 16)
                row.lossReady = true
            end
            if tintChanged then
                -- Bake the opacity against black into the tint so the strip
                -- stays uniform while the native fill catches up.
                local color = row.color
                texture:SetVertexColor(
                    (color and color.red or 235 / 255) * 0.74,
                    (color and color.green or 65 / 255) * 0.74,
                    (color and color.blue or 51 / 255) * 0.74,
                    1
                )
                row.lossColor = color
            end
            local left, span = width * row.lossTo, width * (edge - row.lossTo)
            if not T.NearlyEqual(row.lossLeft, left) then
                texture:ClearAllPoints()
                texture:SetPoint("TOPLEFT", row.bar, "TOPLEFT", left, 0)
                texture:SetPoint("BOTTOMLEFT", row.bar, "BOTTOMLEFT", left, 0)
                row.lossLeft = left
            end
            if not T.NearlyEqual(row.lossWidth, span) then
                texture:SetWidth(span)
                row.lossWidth = span
            end
            if not texture:IsShown() then texture:Show() end
        end

        function loss:Observe(row, value, maximum, key, name)
            if performanceMode or not row.bar:IsVisible() then
                self:Clear(row)
                return
            end
            local previous = row.lossValue
            if
                row.lossKey ~= key
                or row.lossName ~= name
                or row.lossMaximum ~= maximum
                or (previous and value > previous)
            then
                self:Clear(row)
                previous = nil
            end
            row.lossValue, row.lossMaximum, row.lossKey, row.lossName = value, maximum, key, name
            if not previous or value >= previous then return end
            local now = T.AnimationTime()
            -- Continue from the currently visible edge, never an old peak.
            local edge = self.active[row] and math.max(previous, Edge(row, now)) or previous
            row.lossFrom, row.lossTo, row.lossStart = edge, value, now
            if not self.active[row] then
                self.active[row] = true
                self.count = self.count + 1
            end
            Paint(row, edge)
        end

        function loss:Update()
            if self.count == 0 then return end
            if performanceMode then
                self:ClearAll()
                return
            end
            local now, paused = T.AnimationTime()
            for row in pairs(self.active) do
                if not row.bar:IsVisible() or now < row.lossStart then
                    self:Clear(row)
                elseif not paused and now - row.lossStart >= duration then
                    -- Keep the current accepted baseline after the trail ends.
                    if row.lossTexture and row.lossTexture:IsShown() then row.lossTexture:Hide() end
                    self.active[row] = nil
                    self.count = self.count - 1
                    row.lossFrom, row.lossTo, row.lossStart = nil, nil, nil
                elseif not paused then
                    Paint(row, Edge(row, now))
                end
            end
        end

        return loss
    end

    local RUN_TIER_STYLES = {
        [0] = { blueTint = 1, redFlows = 0, redFoam = 0, sparkles = 0, glow = 0, glintG = 0, glintB = 0 },
        [1] = { blueTint = 0.9, redFlows = 4, redFoam = 2, sparkles = 2, glow = 0, glintG = 0.16, glintB = 0.04 },
        [2] = {
            fill = { 0.2, 0.34, 0.46, 0.95 },
            redFlows = 9,
            redFoam = 5,
            sparkles = 5,
            glow = 0.025,
            glintG = 0.2,
            glintB = 0.06,
        },
        [3] = {
            fill = { 0.35, 0.3, 0.26, 0.93 },
            redFlows = 16,
            redFoam = 10,
            sparkles = 10,
            glow = 0.065,
            glintG = 0.3,
            glintB = 0.12,
        },
        [4] = {
            fill = { 0.6, 0.11, 0.06, 0.9 },
            redFlows = 23,
            redFoam = 14,
            sparkles = 18,
            glow = 0.12,
            glintG = 0.5,
            glintB = 0.3,
        },
        [5] = {
            fill = { 0.72, 0.025, 0.045, 0.9 },
            redFlows = 27,
            redFoam = 16,
            sparkles = 28,
            glow = 0.18,
            glintG = 0.8,
            glintB = 0.7,
        },
        [6] = {
            fill = { 154 / 255, 29 / 255, 12 / 255, 0.94 },
            light = { 1, 109 / 255, 46 / 255 },
            flowSlots = 4,
            flecks = 1,
            sparkles = 9,
            glow = 0,
            speed = 1,
            strength = 0.62,
        },
        [7] = {
            fill = { 132 / 255, 13 / 255, 26 / 255, 0.94 },
            light = { 1, 62 / 255, 69 / 255 },
            flowSlots = 4,
            flecks = 1,
            sparkles = 7,
            glow = 0,
            speed = 0.94,
            strength = 0.57,
        },
        [8] = {
            fill = { 110 / 255, 16 / 255, 48 / 255, 0.94 },
            light = { 238 / 255, 64 / 255, 110 / 255 },
            flowSlots = 3,
            flecks = 0,
            sparkles = 6,
            glow = 0,
            speed = 0.83,
            strength = 0.52,
        },
        [9] = {
            fill = { 83 / 255, 22 / 255, 69 / 255, 0.94 },
            light = { 203 / 255, 100 / 255, 172 / 255 },
            flowSlots = 3,
            flecks = 0,
            sparkles = 5,
            glow = 0,
            speed = 0.73,
            strength = 0.49,
        },
        [10] = {
            fill = { 54 / 255, 19 / 255, 44 / 255, 0.94 },
            light = { 1, 118 / 255, 111 / 255 },
            flowSlots = 2,
            flecks = 0,
            sparkles = 4,
            glow = 0,
            speed = 0.62,
            strength = 0.44,
        },
    }

    local function RunTier(heroic)
        if not IsNumber(heroic) or heroic ~= math.floor(heroic) then return 0 end
        return RUN_TIER_STYLES[heroic] and heroic or 5
    end

    local function ApplyRunFill(bar, tier, previousTier)
        local style = RUN_TIER_STYLES[tier]
        local previous = RUN_TIER_STYLES[previousTier]
        local fill = style.fill
        if not previous or (previous.fill ~= nil) ~= (fill ~= nil) then
            bar:SetStatusBarTexture(path .. (fill and "FillWhite" or "FillBlue") .. ".blp")
        end
        if fill then
            bar:SetStatusBarColor(fill[1], fill[2], fill[3], fill[4])
        else
            bar:SetStatusBarColor(style.blueTint, style.blueTint, style.blueTint, 1)
        end
    end

    local function NewRunViewport(parent, bar)
        local level = parent:GetFrameLevel()
        local viewport = CreateFrame("ScrollFrame", nil, parent)
        viewport:SetFrameLevel(level)
        viewport:SetPoint("LEFT", bar, "LEFT", 0, 0)
        viewport:EnableMouse(false)
        viewport:Hide()
        local canvas = CreateFrame("Frame", nil, viewport)
        canvas:SetFrameLevel(level)
        canvas:SetWidth(1)
        canvas:SetHeight(1)
        canvas:EnableMouse(false)
        viewport:SetScrollChild(canvas)
        return viewport, canvas
    end

    local function NewHyperReflection(bar, border)
        local view = {}
        local bandWidth, sweepSeconds, repeatSeconds = 128, 1.8, 5
        local wanted = path .. "HyperReflection.blp"
        local viewport, texture, bound, retryAt
        local started, sampledAt, paintedWidth, paintedLeft, paintedStatic
        local shown = false

        local function Hide()
            if not shown then return end
            viewport:Hide()
            shown = false
        end

        function view.Clear()
            Hide()
            started, sampledAt, retryAt = nil, nil, nil
        end

        function view.Update(enabled, width, static, uiNow)
            if not enabled or not IsNumber(width) or width == 0 then
                view.Clear()
                return
            end
            if not viewport then
                local canvas
                viewport, canvas = NewRunViewport(border, bar)
                local height = bar:GetHeight()
                viewport:SetHeight(height)
                -- Above the fill, beneath the bezel, numeral and boss markers.
                texture = canvas:CreateTexture(nil, "BACKGROUND")
                texture:SetWidth(bandWidth)
                texture:SetHeight(height)
            end
            if not bound then
                if retryAt and uiNow < retryAt then return end
                local loaded = texture:SetTexture(wanted)
                bound = T.TextureAssigned(loaded, texture:GetTexture(), wanted)
                if not bound then
                    retryAt = uiNow + 1
                    return
                end
                retryAt = nil
            end

            local left
            if static then
                started, sampledAt = nil, nil
                left = (width - bandWidth) / 2
            else
                local now = T.AnimationTime()
                if sampledAt and paintedWidth == width and now - sampledAt < FLOW_INTERVAL then return end
                started, sampledAt = started or now, now
                local progress = math.mod(now - started, repeatSeconds) / sweepSeconds
                if progress >= 1 then
                    Hide()
                    return
                end
                local eased = progress * progress * (3 - 2 * progress)
                left = (width + bandWidth) * eased - bandWidth
            end
            if paintedWidth ~= width then
                viewport:SetWidth(width)
                paintedWidth = width
            end
            if left <= -bandWidth or left >= width then
                Hide()
                return
            end
            if paintedLeft ~= left then
                texture:SetPoint("LEFT", bar, "LEFT", left, 0)
                paintedLeft = left
            end
            if paintedStatic ~= static then
                texture:SetAlpha(static and 0.58 or 1)
                paintedStatic = static
            end
            if not shown then
                viewport:Show()
                shown = true
            end
        end
        return view
    end

    -- One reusable effect pool; only received rank and mode select its artwork.
    local function AnimatedRunFill(bar)
        local dynamicWidth, dynamicSpan = BAR_WIDTH, FLOW_SPAN
        local style, endless = RUN_TIER_STYLES[0], false
        local flowSlots, fleckCount = FLOW_COUNT, 0
        local strength, sparkleOpacity = 1, RED_SPARKLE_OPACITY
        local sparkleCount, effectRight = 0, 0
        local configured, geometryDirty = false, true
        local effectWidth, effectSeconds, effectMaximum, effectEndless, filledWidth
        -- Native clipping keeps the source UVs fixed. Changing a texture crop
        -- in Lua creates a new clamp key in the client's material cache.
        local fillClip, fillCanvas = NewRunViewport(bar, bar)
        local foamClip, foamCanvas = NewRunViewport(bar, bar)
        local clipShown, clipWidth, foamWidth, clipHeight
        local runGlow = fillCanvas:CreateTexture(nil, "OVERLAY")
        runGlow:SetTexture(path .. "FillWhite.blp")
        runGlow:SetBlendMode("ADD")
        runGlow:SetHeight(15)
        runGlow:SetPoint("LEFT", bar, "LEFT", 0, 0)
        runGlow:SetVertexColor(0.65, 0.04, 0.055)
        runGlow:Hide()
        local glowShown, glowAlpha, lastGlowWidth = false, nil, nil
        local runFlows, activeFlows = {}, {}
        local flowUpdatedAt
        -- Broad, soft ripples in three staggered streams form a continuous
        -- current. Each stream drifts right at its own speed and gently bends.
        for lane = 1, 3 do
            for index = 1, FLOW_COUNT do
                local texture = fillCanvas:CreateTexture(nil, "OVERLAY")
                texture:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
                texture:SetBlendMode("ADD")
                texture:Hide()
                table.insert(runFlows, {
                    texture = texture,
                    lane = lane,
                    slot = index,
                    phase = lane * 1.7 + index * 1.2,
                })
            end
        end

        local blueFoam = {}
        local function NewFoam(r, g, b, redG, redB)
            local texture = foamCanvas:CreateTexture(nil, "OVERLAY")
            texture:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
            texture:SetBlendMode("ADD")
            local index = table.getn(blueFoam) + 1
            -- Scattered flecks change first; the broad crest changes last.
            local rank = index <= 4 and 11 + index or math.mod((index - 5) * 5, 12)
            texture:Hide()
            local piece = { texture = texture, rank = rank, r = r, g = g, b = b, redG = redG, redB = redB }
            table.insert(blueFoam, piece)
            return piece
        end
        local foamGlow = NewFoam(0.3, 0.8, 1, 0.16, 0.2)
        local foamCrest = NewFoam(0.8, 0.96, 1, 0.8, 0.7)
        local foamShoulders = { NewFoam(0.66, 0.92, 1, 0.38, 0.35), NewFoam(0.66, 0.92, 1, 0.38, 0.35) }
        local foamFlecks = {}
        for index = 1, 12 do
            local fleck = NewFoam(0.75, 0.94, 1, 0.45, 0.35)
            fleck.period = 0.7 + math.mod(index, 5) * 0.13
            fleck.phase = index * 0.618034
            fleck.drift = 7 + math.mod(index, 4) * 2.5
            fleck.y = (math.mod(index - 1, 5) - 2) * 2.1
            foamFlecks[index] = fleck
        end

        local function HideBlueFoam()
            for _, piece in ipairs(blueFoam) do
                if piece.shown then
                    piece.texture:Hide()
                    piece.shown = false
                end
            end
        end

        local function HideFlowStreams()
            for _, flow in ipairs(activeFlows) do
                if flow.shown then
                    flow.texture:Hide()
                    flow.shown = false
                end
            end
        end

        local function DrawFoam(piece, left, y, width, height, alpha, filledWidth, halfHeight)
            if
                left >= math.min(dynamicWidth, filledWidth + 6)
                or left + width <= 0
                or y - height / 2 >= halfHeight
                or y + height / 2 <= -halfHeight
            then
                if piece.shown then
                    piece.texture:Hide()
                    piece.shown = false
                end
                return
            end
            local texture = piece.texture
            if piece.drawnWidth ~= width then
                texture:SetWidth(width)
                piece.drawnWidth = width
            end
            if piece.drawnHeight ~= height then
                texture:SetHeight(height)
                piece.drawnHeight = height
            end
            if piece.x ~= left or piece.yOffset ~= y then
                texture:SetPoint("LEFT", bar, "LEFT", left, y)
                piece.x, piece.yOffset = left, y
            end
            alpha = math.min(1, math.max(0, alpha * 1.4))
            if piece.alpha ~= alpha then
                texture:SetAlpha(alpha)
                piece.alpha = alpha
            end
            if not piece.shown then
                texture:Show()
                piece.shown = true
            end
        end

        local function UpdateBlueFoam(now, filledWidth, halfHeight, fleckCount)
            -- A broad, uneven crest feathers past the native edge while
            -- puffs wash back into the current, inside the metal pill.
            local acrossBar = endless
            local spacing = acrossBar and fleckCount > 0 and filledWidth / fleckCount or 0
            DrawFoam(foamGlow, filledWidth - 11, 0, 17, 15, 0.42 + 0.08 * math.sin(now * 4.1), filledWidth, halfHeight)
            DrawFoam(
                foamCrest,
                filledWidth - 5 + 1.1 * math.sin(now * 4.7),
                0.7 * math.sin(now * 3.3),
                8,
                13.5,
                0.62 + 0.1 * math.sin(now * 5.3),
                filledWidth,
                halfHeight
            )
            for index, shoulder in ipairs(foamShoulders) do
                local phase = now * (3.7 + index * 0.6) + index * 2.1
                DrawFoam(
                    shoulder,
                    filledWidth - 5 + 1.2 * math.sin(phase),
                    (index == 1 and -3.8 or 3.8) + 0.5 * math.sin(phase + 1),
                    6,
                    6.5,
                    0.42 + 0.08 * math.sin(phase),
                    filledWidth,
                    halfHeight
                )
            end
            for index = 1, fleckCount do
                local fleck = foamFlecks[index]
                local age = math.mod(now / fleck.period + fleck.phase, 1)
                local swell = math.sin(age * math.pi)
                local width, height, left, alpha
                if acrossBar then
                    -- Reuse the twelve flecks as a faint, uneven wash.
                    width = spacing * (1.35 + 0.45 * swell)
                    height = 6 + 7 * swell + math.mod(index, 3) * 0.6
                    left = (index - 0.5 + (0.5 - age) * 0.3) * spacing - width / 2
                    alpha = 0.04 + 0.28 * swell
                else
                    width = 3.2 + swell * 2.2
                    height = 1.8 + math.mod(index, 3) * 0.5
                    left = filledWidth + 2.2 * (1 - age) - age * fleck.drift - width / 2
                    alpha = 0.78 * swell
                end
                local y = fleck.y + 1.1 * math.sin(age * 2 * math.pi + fleck.phase)
                DrawFoam(fleck, left, y, width, height, alpha, filledWidth, halfHeight)
            end
        end

        local redSparkles = {}
        local sparklesShown = false
        local function EnsureSparkles(count)
            for index = table.getn(redSparkles) + 1, count do
                local texture = fillCanvas:CreateTexture(nil, "OVERLAY")
                texture:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
                texture:SetBlendMode("ADD")
                texture:SetWidth(14)
                texture:SetHeight(9)
                texture:Hide()
                redSparkles[index] = {
                    texture = texture,
                    phase = index * 2.39996,
                    y = (math.mod(index - 1, 3) - 1) * 3,
                }
            end
        end

        local function SpaceFlowStreams()
            local spacing = dynamicSpan / flowSlots
            for _, flow in ipairs(activeFlows) do
                flow.offset = (flow.slot - 1) * spacing + (flow.lane - 1) * FLOW_WIDTH / 3
            end
        end

        local function ResizeEffects(filledWidth)
            local width = bar.layoutWidth or BAR_WIDTH
            if not T.NearlyEqual(dynamicWidth, width) then
                dynamicWidth = width
                dynamicSpan = (width + FLOW_WIDTH) / 5 / 1.7 * FLOW_COUNT
                SpaceFlowStreams()
                geometryDirty = true
            end
            if filledWidth ~= nil and not T.NearlyEqual(effectRight, filledWidth) then
                effectRight, geometryDirty = filledWidth, true
            end
            if not geometryDirty then return end
            local glowWidth = math.max(0.001, effectRight)
            if clipWidth ~= glowWidth then
                fillClip:SetWidth(glowWidth)
                clipWidth = glowWidth
            end
            local featherWidth = math.min(dynamicWidth, effectRight + 6)
            if foamWidth ~= featherWidth then
                foamClip:SetWidth(featherWidth)
                foamWidth = featherWidth
            end
            if style.glow > 0 and lastGlowWidth ~= glowWidth then
                runGlow:SetWidth(glowWidth)
                lastGlowWidth = glowWidth
            end
            for index = 1, sparkleCount do
                local sparkle = redSparkles[index]
                local center = (index - 0.5) * effectRight / sparkleCount
                local left = center - 7
                if sparkle.left ~= left then
                    sparkle.texture:SetPoint("LEFT", bar, "LEFT", left, sparkle.y)
                    sparkle.left = left
                end
            end
            geometryDirty = false
        end

        local function HideAnimatedFlow()
            flowUpdatedAt = nil
            if clipShown then
                fillClip:Hide()
                foamClip:Hide()
                clipShown = nil
            end
            HideBlueFoam()
            if glowShown then
                runGlow:Hide()
                glowShown = false
            end
            if sparklesShown then
                for _, sparkle in ipairs(redSparkles) do
                    if sparkle.shown then
                        sparkle.texture:Hide()
                        sparkle.shown = false
                    end
                end
                sparklesShown = false
            end
            HideFlowStreams()
        end

        local function SetAnimatedAppearance(tier, isEndless, force)
            local wanted = RUN_TIER_STYLES[tier]
            if configured and style == wanted and endless == isEndless and not force then return end
            if wanted.glow > 0 and style.glow == 0 then geometryDirty = true end
            HideAnimatedFlow()
            style, endless, configured = wanted, isEndless, true
            flowSlots = style.flowSlots or FLOW_COUNT
            fleckCount = style.flecks or table.getn(foamFlecks)
            strength = style.strength or 1
            sparkleOpacity = RED_SPARKLE_OPACITY * strength
            local light = style.light
            if sparkleCount ~= style.sparkles then geometryDirty = true end
            sparkleCount = style.sparkles
            if glowAlpha ~= style.glow then
                runGlow:SetAlpha(style.glow)
                glowAlpha = style.glow
            end
            local activeCount = 0
            for index, flow in ipairs(runFlows) do
                local lane, slot = flow.lane, flow.slot
                if slot <= flowSlots then
                    activeCount = activeCount + 1
                    activeFlows[activeCount] = flow
                    local point = endless and lane == 3
                    local red = not light and math.mod((index - 1) * 10, FLOW_COUNT * 3) < style.redFlows
                    if flow.light ~= light or flow.red ~= red or flow.sparkle ~= point then
                        local r, g, b = red and 1 or 0.22, red and 0.22 or 0.75, red and 0.08 or 1
                        if light then
                            r, g, b = light[1], light[2], light[3]
                        elseif point then
                            r, g, b = red and 1 or 0.65, red and 0.65 or 0.9, red and 0.45 or 1
                        end
                        flow.texture:SetVertexColor(r, g, b)
                        flow.texture:SetAlpha(
                            point and 0.35 * strength
                                or math.min(1, (lane == 2 and 0.7644 or 0.546) * (red and 1.25 or strength))
                        )
                    end
                    if flow.sparkle ~= point then
                        flow.texture:SetHeight(point and 3 + math.mod(slot, 3) or (lane == 2 and 4 or 3))
                        flow.y = point and (math.mod(slot - 1, 3) - 1) * 4 or (lane - 2) * 4
                        flow.width = point and 4 + math.mod(slot, 3) * 2 or FLOW_WIDTH
                        flow.texture:SetWidth(flow.width)
                        flow.frequency = point and 5.4 or 1.7
                    end
                    flow.speed = (FLOW_SPEED + (lane - 2) * 6) * (style.speed or 1)
                    flow.light, flow.red, flow.sparkle = light, red, point
                end
            end
            for index = activeCount + 1, table.getn(activeFlows) do
                activeFlows[index] = nil
            end
            SpaceFlowStreams()
            for index = 1, 4 + fleckCount do
                local piece = blueFoam[index]
                local red = not light and piece.rank < style.redFoam
                if piece.light ~= light or piece.red ~= red then
                    if light then
                        piece.texture:SetVertexColor(light[1] * strength, light[2] * strength, light[3] * strength)
                    elseif red then
                        piece.texture:SetVertexColor(1, piece.redG, piece.redB)
                    else
                        piece.texture:SetVertexColor(piece.r, piece.g, piece.b)
                    end
                    piece.light, piece.red = light, red
                end
            end
            EnsureSparkles(sparkleCount)
            local r, g, b = 1, style.glintG, style.glintB
            if light then
                r, g, b = light[1], light[2], light[3]
            end
            for index = 1, sparkleCount do
                local sparkle = redSparkles[index]
                if sparkle.r ~= r or sparkle.g ~= g or sparkle.b ~= b then
                    sparkle.texture:SetVertexColor(r, g, b)
                    sparkle.r, sparkle.g, sparkle.b = r, g, b
                end
                sparkle.period = (1.1 + math.mod(index, 7) * 0.2) / (endless and 1.2 or 1)
            end
        end

        local function UpdateAnimatedFlow(seconds, maximum, progressAdvanced)
            if seconds == 0 and not endless then
                HideAnimatedFlow()
                return
            end
            local width = bar.layoutWidth or BAR_WIDTH
            local sameBounds = effectWidth == width and effectMaximum == maximum and effectEndless == endless
            local now, paused, resumed = T.AnimationTime()
            -- A growing fill can keep its previous (narrower) decoration until
            -- the next cosmetic sample. Keep the progress-write frame clear,
            -- even when the sample is due. Shrinks and recovery clip immediately.
            if flowUpdatedAt and sameBounds and seconds >= effectSeconds and not geometryDirty then
                if (paused or resumed) and seconds == effectSeconds then return end
                if progressAdvanced then return end
                if (seconds ~= maximum or seconds == effectSeconds) and now - flowUpdatedAt < FLOW_INTERVAL then
                    return
                end
            end
            if geometryDirty or not sameBounds or effectSeconds ~= seconds then
                filledWidth = width * (endless and 1 or math.min(1, seconds / maximum))
                ResizeEffects(filledWidth)
                effectWidth, effectSeconds, effectMaximum, effectEndless = width, seconds, maximum, endless
            end
            local height = bar:GetHeight()
            if clipHeight ~= height then
                fillClip:SetHeight(height)
                foamClip:SetHeight(height)
                clipHeight = height
            end
            local showGlow = style.glow > 0
            if glowShown ~= showGlow then
                if showGlow then
                    runGlow:Show()
                else
                    runGlow:Hide()
                end
                glowShown = showGlow
            end
            if not sparklesShown then
                for index = 1, sparkleCount do
                    local sparkle = redSparkles[index]
                    sparkle.texture:Show()
                    sparkle.shown = true
                end
                sparklesShown = true
            end
            for index = 1, sparkleCount do
                local sparkle = redSparkles[index]
                local pulse = 0.5 + 0.5 * math.sin(now * 2 * math.pi / sparkle.period + sparkle.phase)
                local intensity
                if endless then
                    intensity = 0.28 + 0.72 * pulse * pulse
                else
                    intensity = 0.22 + 0.68 * pulse * pulse * pulse
                end
                sparkle.texture:SetAlpha(intensity * sparkleOpacity)
            end
            local span = dynamicSpan
            for _, flow in ipairs(activeFlows) do
                local width = flow.width
                local left = math.mod(now * flow.speed + flow.offset, span) - width
                if left < filledWidth and left + width > 0 then
                    local wave = math.sin(now * flow.frequency + flow.phase)
                    local y = flow.y + 0.65 * wave
                    if flow.sparkle then
                        local pulse = 0.5 + 0.5 * wave
                        flow.texture:SetAlpha((0.2 + 0.8 * pulse * pulse * pulse) * strength)
                    end
                    flow.texture:SetPoint("LEFT", bar, "LEFT", left, y)
                    if not flow.shown then
                        flow.texture:Show()
                        flow.shown = true
                    end
                elseif flow.shown then
                    flow.texture:Hide()
                    flow.shown = false
                end
            end
            UpdateBlueFoam(now, filledWidth, height / 2, fleckCount)
            if not clipShown then
                fillClip:Show()
                foamClip:Show()
                clipShown = true
            end
            flowUpdatedAt = now
        end
        return SetAnimatedAppearance, HideAnimatedFlow, UpdateAnimatedFlow
    end

    local timerText = CreateRunText()
    local run, runBar, runText, overlay = Pill("DFRL_RunTimerPill", "FillBlue", nil, timerText.root)
    timerText:Bind(run, overlay)
    HookScript(run, "OnSizeChanged", function() run.widthDirty = true end)
    run.affixes = CreateRunAffixes(run)
    run.heroicLevel = NewHeroicNumeral(runBar, overlay, run.affixes)
    run.hyperReflection = NewHyperReflection(runBar, overlay)
    local bossText = timerText.root:CreateFontString(nil, "OVERLAY")
    T.SetFont(bossText, 14, "OUTLINE")
    bossText:SetTextColor(1, 1, 1)
    bossText:SetJustifyH("RIGHT")
    bossText:SetText("")
    -- Static mode never prepares decoration; normal mode prepares one reusable
    -- pool only when visible progress or received Endless state needs it.
    local runEffects = {}
    local function SetRunAppearance(heroic, endless)
        endless = endless == true
        local tier = RunTier(heroic)
        runEffects.tier, runEffects.endless = tier, endless
        if runEffects.paintedTier ~= tier then
            ApplyRunFill(runBar, tier, runEffects.paintedTier)
            runEffects.paintedTier = tier
        end
        if not performanceMode and runEffects.Appearance then
            runEffects.Appearance(tier, endless, runEffects.restoreAppearance)
            runEffects.restoreAppearance = nil
        end
    end
    local function HideRunFlow()
        if runEffects.Hide then runEffects.Hide() end
        runEffects.restoreAppearance = true
    end
    local function UpdateRunFlow(seconds, maximum, progressAdvanced)
        if performanceMode then return end
        if seconds == 0 and not runEffects.endless then
            if not runEffects.empty then HideRunFlow() end
            runEffects.empty = true
            return
        end
        runEffects.empty = nil
        if not runEffects.Appearance then
            runEffects.Appearance, runEffects.Hide, runEffects.Update = AnimatedRunFill(runBar)
            runEffects.restoreAppearance = true
        end
        if runEffects.restoreAppearance then
            runEffects.Appearance(runEffects.tier, runEffects.endless, true)
            runEffects.restoreAppearance = nil
        end
        runEffects.Update(seconds, maximum, progressAdvanced)
    end
    local runMoveRegion = CreateFrame("Frame", nil, run)
    local fontFaces = {
        { label = "Game DEFAULT", face = "DEFAULT" },
        { label = "Friz Quadrata", face = "Fonts\\FRIZQT__.TTF" },
        { label = "Arial Narrow", face = "Fonts\\ARIALN.TTF" },
        { label = "Morpheus", face = "Fonts\\MORPHEUS.TTF" },
        { label = "Skurri", face = "Fonts\\SKURRI.TTF" },
        { label = "Custom", face = "custom" },
    }
    local fontOutlines = {
        { label = "None", value = "" },
        { label = "Outline", value = "OUTLINE" },
        { label = "Thick outline", value = "THICKOUTLINE" },
    }
    local fontDefaults = {
        face = "Fonts\\SKURRI.TTF",
        size = 14,
        outline = "OUTLINE",
        shadow = true,
        showText = true,
    }
    local currentFont, fontDraft, fontEditor, fontSample, fontSampleClock, fontMenu
    local faceLabel, sizeLabel, shadowControl
    local displayControls, displayNumbers, faceButtons = {}, {}, {}
    local displayColors = {}
    local dependentSettings = {}
    local incomingControl, sctDescription
    local sctSizeLabel

    local function SetSettingsEnabled(group, enabled)
        if not group or group.enabled == enabled then return end
        local owner = group.frame or group.controls[1]
        if not owner or not owner:IsVisible() then return end
        group.enabled = enabled
        if group.frame then group.frame:SetAlpha(enabled and 1 or 0.45) end
        for _, control in ipairs(group.controls) do
            local available = enabled and control.editorAvailable ~= false
            control:EnableMouse(available)
            if not group.frame then control:SetAlpha(available and 1 or 0.45) end
        end
    end

    local function UpdateSctLabels()
        if not incomingControl or not incomingControl:IsVisible() or not DFRL.sct then return end
        local mode = DFRL.sct.GetMode()
        if fontEditor.sctModeDropdown then fontEditor.sctModeDropdown:SetValue(mode) end
        local style = DFRL.display.Get("sctStyle")
        if fontEditor.sctStyleDropdown then fontEditor.sctStyleDropdown:SetValue(style) end
        if fontEditor.sctFontDropdown then fontEditor.sctFontDropdown:SetValue(DFRL.display.Get("sctFont")) end
        if mode == "on" then
            if style == "diablo" then
                T.SetTextIfChanged(
                    sctDescription,
                    "Diablo IV numbers burst around enemies; amber highlights big criticals."
                )
            elseif style == "msbt" then
                T.SetTextIfChanged(sctDescription, "Addon damage numbers scroll beside your character.")
            else
                T.SetTextIfChanged(sctDescription, "Addon damage numbers follow enemies.")
            end
        elseif mode == "off" then
            T.SetTextIfChanged(sctDescription, "Custom and native outgoing damage text are off.")
        else
            T.SetTextIfChanged(sctDescription, "Native outgoing text follows Show Target Damage.")
        end
        local incoming = DFRL.sct.GetIncoming()
        if incomingControl.editorChecked ~= incoming then incomingControl:SetChecked(incoming) end
        local classColors = displayControls.sctClassColors
        if classColors and classColors:IsVisible() then
            local available = style ~= "diablo"
            if classColors.editorAvailable ~= available then
                classColors:EnableMouse(mode == "on" and available)
                classColors:SetAlpha(available and 1 or 0.45)
                classColors.editorAvailable = available
            end
        end
        local distanceScaling = displayControls.sctDistanceScaling
        if distanceScaling and distanceScaling:IsVisible() then
            local available = style ~= "msbt"
            if distanceScaling.editorAvailable ~= available then
                distanceScaling:EnableMouse(mode == "on" and available)
                distanceScaling:SetAlpha(available and 1 or 0.45)
                distanceScaling.editorAvailable = available
            end
        end
        SetSettingsEnabled(
            fontEditor and fontEditor.sctDistanceSettings,
            mode == "on" and style ~= "msbt" and DFRL.display.Get("sctDistanceScaling")
        )
        local grouping = fontEditor.sctGroupSettings
        if grouping and grouping.frame:IsVisible() then
            grouping.dropdown:SetValue(DFRL.display.Get("sctGroupWindow"))
            SetSettingsEnabled(grouping, mode == "on" and DFRL.display.Get("sctGroupDamage"))
        end
        SetSettingsEnabled(fontEditor and fontEditor.combatSettings, mode == "on")
    end

    local function UpdateDisplayLabels()
        if not fontEditor or not fontEditor:IsVisible() then return end
        if fontEditor.uiFontDropdown and fontEditor.uiFontDropdown:IsVisible() then
            local selected, outline = DFRL.display.Get("uiFont"), DFRL.display.Get("uiFontOutline")
            fontEditor.uiFontDropdown:SetValue(selected)
            fontEditor.uiFontOutlineDropdown:SetValue(outline)
            if fontEditor.RefreshCustomFont then fontEditor.RefreshCustomFont() end
            if fontEditor.uiFont ~= selected or fontEditor.uiFontOutline ~= outline then
                fontEditor.uiFont, fontEditor.uiFontOutline = selected, outline
                if fontEditor.RefreshOptionLayout then fontEditor.RefreshOptionLayout() end
            end
        end
        if sctSizeLabel and sctSizeLabel:IsVisible() then
            T.SetTextIfChanged(sctSizeLabel, tostring(math.floor(DFRL.display.Get("sctScale") * 100 + 0.5)) .. "%")
        end
        if fontEditor.tallyStyleDropdown and fontEditor.tallyStyleDropdown:IsVisible() then
            fontEditor.tallyStyleDropdown:SetValue(DFRL.display.Get("tallyStyle"))
        end
        local jewelry = fontEditor.jewelryOrderSettings
        if jewelry and jewelry.controls[1]:IsVisible() then
            SetSettingsEnabled(jewelry, DFRL.display.Get("equippedJewelry") and DFRL.display.Get("jewelryCustomOrder"))
            local order = DFRL.display.Get("jewelryOrder")
            for position, row in ipairs(jewelry.rows) do
                local selected = string.sub(order, position, position)
                row.button:SetValue(selected)
                row.value = selected
            end
        end
        if fontEditor and fontEditor.displayModes then
            for key, group in pairs(fontEditor.displayModes) do
                if group.description:IsVisible() then
                    local selected = DFRL.display.Get(key)
                    group.dropdown:SetValue(selected)
                    T.SetTextIfChanged(group.description, group.descriptions[selected])
                end
            end
        end
        if fontEditor.iconSelectors then
            for key, picker in pairs(fontEditor.iconSelectors) do
                if picker:IsVisible() then picker:SetValue(DFRL.display.Get(key)) end
            end
        end
        for key, settings in pairs(displayColors) do
            local control = settings.control
            if control:IsVisible() then
                control:SetColor(DFRL.display.Get(key))
                control:SetAvailable(
                    DFRL.display.Get(settings.mode) == "custom"
                        and (not settings.master or DFRL.display.Get(settings.master))
                )
            end
        end
        for key, label in pairs(displayNumbers) do
            if label:IsVisible() then
                local value = DFRL.display.Get(key)
                local slider = label.slider
                if slider and slider:GetValue() ~= value then
                    slider.syncing = true
                    slider:SetValue(value)
                    slider.syncing = nil
                end
                T.SetTextIfChanged(label, label.formatValue and label.formatValue(value) or tostring(value))
            end
        end
        for key, control in pairs(displayControls) do
            if control:IsVisible() then
                local checked = DFRL.display.Get(key)
                if control.editorChecked ~= checked then control:SetChecked(checked) end
                local enabled
                if key == "roundPlayerPortrait" or key == "playerPortrait3D" then
                    enabled = not DFRL.display.Get("hidePortraits")
                elseif key == "hideClassResourceIcons" then
                    enabled = DFRL.display.Get("classResources")
                elseif key == "runTextBelow" then
                    enabled = not DFRL.display.Get("detachRunText")
                elseif key == "affixIconsBelow" then
                    enabled = DFRL.display.Get("customRunTimer") and not DFRL.display.Get("detachAffixes")
                elseif key == "attachJewelry" then
                    enabled = DFRL.display.Get("equippedJewelry") and DFRL.display.Get("customActionBar")
                elseif key == "jewelryCustomOrder" then
                    enabled = DFRL.display.Get("equippedJewelry")
                elseif
                    key == "lockActionButtons"
                    or key == "cooldownNumbers"
                    or key == "showGryphons"
                    or key == "attachXP"
                    or key == "xpShowText"
                    or key == "attachTally"
                then
                    enabled = DFRL.display.Get("customActionBar")
                elseif key == "worldCacheAffordableOnly" then
                    enabled = DFRL.display.Get("worldCacheIcons")
                elseif key == "guardianRespawnGuidance" then
                    enabled = DFRL.display.Get("guardianGuidance")
                elseif key == "detachGuardianBars" or key == "detachEliteBars" then
                    local visibleKey = key == "detachGuardianBars" and "guardiansInBossBar" or "elitesInBossBar"
                    enabled = DFRL.display.Get("customBossBars") and DFRL.display.Get(visibleKey)
                elseif
                    key == "guardianShowCurrentHealth"
                    or key == "guardianShowMaximumHealth"
                    or key == "guardianShowHealthPercentage"
                    or key == "guardianShortHealth"
                then
                    enabled = DFRL.display.Get("guardianShowHealthBars")
                end
                if enabled ~= nil and control.editorAvailable ~= enabled then
                    control:EnableMouse(enabled)
                    control:SetAlpha(enabled and 1 or 0.45)
                    control.editorAvailable = enabled
                end
            end
        end
        for key, group in pairs(dependentSettings) do
            local owner = group.frame or group.controls[1]
            if owner and owner:IsVisible() then
                local enabled = DFRL.display.Get(key)
                if group.value then enabled = enabled == group.value end
                SetSettingsEnabled(group, enabled)
                if not enabled and key == "customRunTimer" and fontMenu and fontMenu:IsShown() then fontMenu:Hide() end
            end
        end
        if fontEditor.worldIconRanges then
            for _, group in ipairs(fontEditor.worldIconRanges) do
                if group.frame:IsVisible() then
                    SetSettingsEnabled(
                        group,
                        DFRL.display.Get(group.master) and DFRL.display.Get(group.mode) ~= "always"
                    )
                end
            end
        end
        UpdateSctLabels()
    end

    local function FontSettings(value)
        value = type(value) == "table" and value or {}
        local settings = {
            face = fontDefaults.face,
            size = fontDefaults.size,
            outline = fontDefaults.outline,
            shadow = fontDefaults.shadow,
            showText = fontDefaults.showText,
        }
        for _, entry in ipairs(fontFaces) do
            if value.face == entry.face then settings.face = entry.face end
        end
        for _, entry in ipairs(fontOutlines) do
            if value.outline == entry.value then settings.outline = entry.value end
        end
        if IsNumber(value.size) then settings.size = math.max(8, math.min(32, math.floor(value.size))) end
        if type(value.shadow) == "boolean" then settings.shadow = value.shadow end
        if type(value.showText) == "boolean" then settings.showText = value.showText end
        return settings
    end

    local function ApplyFont(text, settings, caption)
        -- Initialize the game's DEFAULT face first so a missing native face
        -- leaves readable text at the requested size and outline.
        T.SetFont(text, settings.size, settings.outline, true)
        -- Translated run captions with non-ASCII glyphs use the game face;
        -- retain the user's saved font choice for the other languages.
        local face = settings.face
        if face == "custom" then face = settings.customFace end
        if face and face ~= "DEFAULT" and not string.find(DFRL.locale.Text(caption or "RUN"), "[\128-\255]") then
            local ok, loaded = pcall(text.SetFont, text, face, settings.size, settings.outline)
            if not ok or (not loaded and text:GetFont() ~= face) then
                T.SetFont(text, settings.size, settings.outline, true)
            end
        end
        text:SetShadowColor(0, 0, 0, settings.shadow and 1 or 0)
        text:SetShadowOffset(settings.shadow and 1 or 0, settings.shadow and -1 or 0)
    end

    local function NewClockLabel(source, caption)
        local ruler = source:GetParent():CreateFontString(nil, "OVERLAY")
        ruler:Hide()
        source:Hide()
        return { source = source, ruler = ruler, parts = {}, caption = caption }
    end

    local function RefreshClockLabel(clock, text)
        local source = clock.source
        if text == nil then text = source:GetText() or "" end
        local scale = source:GetParent():GetEffectiveScale()
        if not IsNumber(scale) or scale <= 0 then return end
        if clock.text == text and T.NearlyEqual(clock.scale, scale) and clock.drawn == clock.visible then return end
        local width, height = source:GetStringWidth() or 0, source:GetHeight() or 0
        if text ~= "" and (width <= 0 or height <= 0) then return end
        local pixel = 1 / scale
        local used, cursor = 0, 1
        local function Part(first, last)
            if last < first then return end
            used = used + 1
            local label = clock.parts[used]
            if not label then
                label = source:GetParent():CreateFontString(nil, "OVERLAY")
                ApplyFont(label, clock.settings, clock.caption)
                label:SetTextColor(source:GetTextColor())
                label:SetJustifyH("LEFT")
                label:SetJustifyV("MIDDLE")
                table.insert(clock.parts, label)
            end
            local x = 0
            if first > 1 then
                -- Keep the full string's kerning at each segment boundary.
                clock.ruler:SetText(string.sub(text, 1, first))
                x = clock.ruler:GetStringWidth() or 0
                clock.ruler:SetText(string.sub(text, first, first))
                x = x - (clock.ruler:GetStringWidth() or 0)
            end
            label:ClearAllPoints()
            label:SetPoint("BOTTOMLEFT", source, "BOTTOMLEFT", x, 0)
            label:SetHeight(height)
            label:SetText(string.sub(text, first, last))
            if clock.visible then
                label:Show()
            else
                label:Hide()
            end
        end
        while cursor <= string.len(text) do
            local first, last = string.find(text, "%d+:%d%d", cursor)
            if not first then
                Part(cursor, string.len(text))
                break
            end
            Part(cursor, last - 2)
            Part(last - 1, last)
            cursor = last + 1
        end
        for index = used + 1, table.getn(clock.parts) do
            clock.parts[index]:SetText("")
            clock.parts[index]:Hide()
        end
        clock.text, clock.scale, clock.pixel = text, scale, pixel
        clock.drawn = clock.visible
        return true
    end

    local function StyleClockLabel(clock, settings, visible)
        clock.settings, clock.visible, clock.text = settings, visible, nil
        ApplyFont(clock.source, settings, clock.caption)
        ApplyFont(clock.ruler, settings, clock.caption)
        for _, label in ipairs(clock.parts) do
            ApplyFont(label, settings, clock.caption)
            label:Hide()
        end
        RefreshClockLabel(clock)
    end

    local runClock = NewClockLabel(runText)
    -- Both captions resolve the same face, including translated RUN fallback.
    local bossClock = NewClockLabel(bossText, "RUN")
    local function UpdateRunFontBounds()
        local width = runClock.visible and (runText:GetStringWidth() or 0) or 0
        local bossWidth = bossClock.visible and (bossText:GetStringWidth() or 0) or 0
        local captionHeight = math.max(
            runClock.visible and (runText:GetHeight() or 0) or 0,
            bossClock.visible and (bossText:GetHeight() or 0) or 0
        )
        if captionHeight <= 0 then
            captionHeight = (runClock.visible or bossClock.visible) and currentFont.size or run.affixes.height
        end
        local below = DFRL.display.Get("runTextBelow") == true
        local separate = timerText and timerText.separate == true
        local both = runClock.visible and bossClock.visible and true or false
        local captionsOnTop = not below and not separate
        local affixBelow = run.affixes.attached == true and DFRL.display.Get("affixIconsBelow") == true
        local shareAffixLane = not separate and below == affixBelow
        if timerText then
            local naturalWidth = both and width + bossWidth + 16 or math.max(width, bossWidth) + 8
            timerText:Context(runClock.visible or bossClock.visible, naturalWidth, captionHeight + 4, below)
        end
        local frameWidth = separate and timerText.detached:GetWidth() or run:GetWidth()
        local overflow = math.max(0, (math.max(width, bossWidth) + 8 - frameWidth) / 2)
        local pixel = math.max(runClock.pixel or 0, bossClock.pixel or 0)
        local inset = runClock.visible and bossClock.visible and 5 * pixel or 0
        local affixWidth = shareAffixLane and run.affixes:HeaderWidth() or 0
        local left, right = 0, 0
        if runClock.visible and bossClock.visible then
            if affixWidth > 0 then
                left = math.min(inset, (frameWidth - affixWidth) / 2 - 8 - width)
                right = math.max(-inset, (affixWidth - frameWidth) / 2 + 8 + bossWidth)
                overflow = math.max(0, -left, right)
            else
                overflow = math.max(0, (width + bossWidth + 8 + 2 * inset - frameWidth) / 2)
                left, right = inset - overflow, overflow - inset
                overflow = math.max(0, overflow - inset)
            end
        end
        local top = captionsOnTop and (runClock.visible or bossClock.visible) and captionHeight + 4 or 0
        local bottom = below and not separate and (runClock.visible or bossClock.visible) and captionHeight + 4 or 0
        local leftOverflow, rightOverflow = separate and 0 or overflow, separate and 0 or overflow
        if run.affixes.attached and run.affixes.width > 0 then
            local besideHeight = shareAffixLane and captionHeight or run.affixes.height
            local affixHeight = 2 + (besideHeight + run.affixes.height) / 2
            if affixBelow then
                bottom = math.max(bottom, affixHeight)
            else
                top = math.max(top, affixHeight)
            end
            if both then
                leftOverflow = math.max(leftOverflow, (run.affixes.width - run:GetWidth()) / 2)
                rightOverflow = math.max(rightOverflow, (run.affixes.width - run:GetWidth()) / 2)
            else
                leftOverflow = math.max(
                    leftOverflow,
                    run.affixes.width + 8 - (run:GetWidth() - (shareAffixLane and math.max(width, bossWidth) or 0)) / 2
                )
            end
        end
        run.affixes:Context(
            runClock.visible,
            bossClock.visible,
            shareAffixLane and math.max(width, bossWidth) or 0,
            shareAffixLane and captionHeight or run.affixes.height,
            affixBelow
        )
        if run.heroicLevel then run.heroicLevel:Resize(runBar.layoutWidth or BAR_WIDTH) end
        local bounds = runClock.bounds or {}
        runClock.bounds = bounds
        if
            bounds.ready
            and bounds.below == below
            and bounds.separate == separate
            and bounds.both == both
            and bounds.left == left
            and bounds.right == right
            and bounds.top == top
            and bounds.bottom == bottom
            and bounds.leftOverflow == leftOverflow
            and bounds.rightOverflow == rightOverflow
        then
            return
        end
        bounds.ready, bounds.both, bounds.left, bounds.right, bounds.top = true, both, left, right, top
        bounds.below, bounds.separate, bounds.bottom = below, separate, bottom
        bounds.leftOverflow, bounds.rightOverflow = leftOverflow, rightOverflow
        runText:ClearAllPoints()
        bossText:ClearAllPoints()
        if separate then
            if both then
                runText:SetPoint("LEFT", timerText.root, "LEFT", left, 0)
                bossText:SetPoint("RIGHT", timerText.root, "RIGHT", right, 0)
            else
                runText:SetPoint("CENTER", timerText.root, "CENTER", 0, 0)
                bossText:SetPoint("CENTER", timerText.root, "CENTER", 0, 0)
            end
        elseif below and both then
            runText:SetPoint("TOPLEFT", run, "BOTTOMLEFT", left, -2)
            bossText:SetPoint("TOPRIGHT", run, "BOTTOMRIGHT", right, -2)
        elseif below then
            runText:SetPoint("TOP", run, "BOTTOM", 0, -2)
            bossText:SetPoint("TOP", run, "BOTTOM", 0, -2)
        elseif both then
            runText:SetPoint("BOTTOMLEFT", run, "TOPLEFT", left, 2)
            bossText:SetPoint("BOTTOMRIGHT", run, "TOPRIGHT", right, 2)
        else
            runText:SetPoint("BOTTOM", run, "TOP", 0, 2)
            bossText:SetPoint("BOTTOM", run, "TOP", 0, 2)
        end
        runMoveRegion:ClearAllPoints()
        runMoveRegion:SetPoint("TOPLEFT", run, "TOPLEFT", -leftOverflow, top)
        runMoveRegion:SetPoint("BOTTOMRIGHT", run, "BOTTOMRIGHT", rightOverflow, -bottom)
    end
    run.affixes.onBounds = UpdateRunFontBounds
    timerText.onBounds = UpdateRunFontBounds
    do
        local timerTextBelow, affixIconsBelow = DFRL.display.Get("runTextBelow"), DFRL.display.Get("affixIconsBelow")
        DFRL.display.Listen(function()
            local textBelow, iconsBelow = DFRL.display.Get("runTextBelow"), DFRL.display.Get("affixIconsBelow")
            if timerTextBelow == textBelow and affixIconsBelow == iconsBelow then return end
            timerTextBelow, affixIconsBelow = textBelow, iconsBelow
            UpdateRunFontBounds()
        end)
    end

    local function SetClockLabelText(clock, text, visible)
        local observed = clock.source:GetText()
        if observed ~= text then
            clock.source:SetText(text)
            observed = nil
        end
        clock.visible = visible
        return RefreshClockLabel(clock, observed)
    end

    local function RunCaption(seconds, maximum, textEnabled)
        local text = seconds ~= nil and Clock(seconds) or ""
        if maximum ~= nil then
            local limit = Clock(maximum)
            text = text ~= "" and text .. " / " .. limit or limit
        end
        if textEnabled then text = DFRL.locale.Text("RUN") .. (text ~= "" and " " .. text or "") end
        return text
    end

    local function RefreshTimerCaptions()
        if timerText and not timerText:CanDraw() then return end
        local mode = runClock.mode or "Regular"
        local currentEnabled, textEnabled
        if mode == "Regular" then
            currentEnabled = DFRL.display.Get("runCurrentRegular")
            textEnabled = DFRL.display.Get("runTextRegular")
        else
            currentEnabled = DFRL.display.Get("runCurrentEndless")
            textEnabled = DFRL.display.Get("runTextEndless")
        end
        local maximumEnabled = mode == "Regular" and DFRL.display.Get("runMaximumRegular")
        local countdownEnabled = bossClock.option and DFRL.display.Get(bossClock.option) or false
        local hasTime = runClock.seconds ~= nil
        local seconds = currentEnabled and runClock.seconds or nil
        local maximum = maximumEnabled and runClock.maximum or nil
        local remaining = countdownEnabled and bossClock.remaining or nil
        local language = DFRL.locale.code
        local cache = runClock.captionCache or {}
        runClock.captionCache = cache
        if
            not cache.ready
            or cache.mode ~= runClock.mode
            or cache.hasTime ~= hasTime
            or cache.seconds ~= seconds
            or cache.maximum ~= maximum
            or cache.remaining ~= remaining
            or cache.currentEnabled ~= currentEnabled
            or cache.maximumEnabled ~= maximumEnabled
            or cache.textEnabled ~= textEnabled
            or cache.countdownEnabled ~= countdownEnabled
            or cache.language ~= language
        then
            local text, countdown = "", ""
            if hasTime then text = RunCaption(seconds, maximum, textEnabled) end
            if remaining ~= nil then
                local time = string.format("%d:%02d", math.floor(remaining / 60), math.mod(remaining, 60))
                countdown = string.format(DFRL.locale.Text("BOSS IN: %s"), time)
            end
            cache.text, cache.countdown = text, countdown
            cache.mode, cache.hasTime, cache.seconds, cache.maximum, cache.remaining =
                runClock.mode, hasTime, seconds, maximum, remaining
            cache.currentEnabled, cache.maximumEnabled, cache.textEnabled, cache.countdownEnabled =
                currentEnabled, maximumEnabled, textEnabled, countdownEnabled
            cache.language, cache.ready = language, true
        end
        local changed = SetClockLabelText(runClock, cache.text, cache.text ~= "")
        if SetClockLabelText(bossClock, cache.countdown, cache.countdown ~= "") then changed = true end
        if changed then UpdateRunFontBounds() end
    end
    timerText.onShow = function()
        RefreshTimerCaptions()
        RefreshClockLabel(runClock)
        RefreshClockLabel(bossClock)
        UpdateRunFontBounds()
    end

    local function RefreshFontControls()
        -- The clock source is intentionally hidden; its page owns visibility.
        if not fontSampleClock or not fontSample:GetParent():IsVisible() then return end
        T.SetTextIfChanged(fontSample, DFRL.locale.Text("RUN") .. " 02:34 / 20:00")
        local style = fontSampleClock.editorStyle or {}
        if
            style.face ~= currentFont.face
            or style.customFile ~= currentFont.customFile
            or style.size ~= currentFont.size
            or style.outline ~= currentFont.outline
            or style.shadow ~= currentFont.shadow
            or style.language ~= DFRL.locale.code
        then
            StyleClockLabel(fontSampleClock, currentFont, true)
            local defaultFace = T.GetDefaultFont()
            local function FontReady(label)
                local face, size, flags = label:GetFont()
                return (face == currentFont.face or face == currentFont.customFace or face == defaultFace)
                    and size == currentFont.size
                    and (flags or "") == currentFont.outline
            end
            local ready = FontReady(fontSampleClock.source) and FontReady(fontSampleClock.ruler)
            for _, part in ipairs(fontSampleClock.parts) do
                if not FontReady(part) then ready = false end
            end
            if ready then
                style.face, style.size, style.outline = currentFont.face, currentFont.size, currentFont.outline
                style.customFile = currentFont.customFile
                style.shadow, style.language = currentFont.shadow, DFRL.locale.code
                fontSampleClock.editorStyle = style
            end
        else
            RefreshClockLabel(fontSampleClock)
        end
        for _, entry in ipairs(fontFaces) do
            if currentFont.face == entry.face then T.SetTextIfChanged(faceLabel, entry.label) end
            if faceButtons[entry.face] then faceButtons[entry.face]:SetSelected(currentFont.face == entry.face) end
        end
        if fontEditor.timerOutlineDropdown then fontEditor.timerOutlineDropdown:SetValue(currentFont.outline) end
        T.SetTextIfChanged(sizeLabel, tostring(currentFont.size))
        if shadowControl.editorChecked ~= currentFont.shadow then shadowControl:SetChecked(currentFont.shadow) end
    end

    local function PreviewFont(settings)
        currentFont = FontSettings(settings)
        if currentFont.face == "custom" then
            currentFont.customFile = DFRL.display.Get("uiCustomFont")
            currentFont.customFace = T.GetCustomFontFace(currentFont.customFile)
        end
        StyleClockLabel(runClock, currentFont, runClock.visible)
        StyleClockLabel(bossClock, currentFont, bossClock.visible)
        RefreshTimerCaptions()
        UpdateRunFontBounds()
        RefreshFontControls()
    end

    local function RefreshDisplayTimerFont()
        if currentFont.face == "custom" and currentFont.customFile ~= DFRL.display.Get("uiCustomFont") then
            PreviewFont(fontDraft or _G.SurvivorsDragonUiRunFont)
        else
            RefreshTimerCaptions()
        end
    end

    DFRL.runFont = {
        Copy = FontSettings,
        Snapshot = function() return FontSettings(fontDraft or _G.SurvivorsDragonUiRunFont) end,
        Load = function(settings)
            if not fontDraft then return end
            fontDraft = FontSettings(settings)
            PreviewFont(fontDraft)
        end,
    }

    local function ClearClockCaptions()
        local cache = runClock.captionCache
        if
            runClock.mode ~= nil
            or runClock.seconds ~= nil
            or runClock.maximum ~= nil
            or bossClock.remaining ~= nil
            or (cache and (cache.text ~= "" or cache.countdown ~= ""))
        then
            runClock.captionCache = nil
        end
        runClock.mode, runClock.seconds, runClock.maximum = nil, nil, nil
        bossClock.option, bossClock.remaining = nil, nil
        RefreshTimerCaptions()
    end

    local function UpdateClockCaptions(seconds, maximum, acceptRun, refreshLabels, raid)
        -- The caller has already checked the native phase. Only received run
        -- flags select Endless; passing the zone limit or a boss death cannot.
        local state = AZS_RUN
        local received = acceptRun and type(state) == "table" and IsNumber(AZS_RUN_UPDATED)
        local mode
        if raid then
            mode = "Regular"
        elseif received and state.endl == 1 then
            mode = "Endless"
        elseif received and state.endl == 0 then
            mode = "Regular"
        end
        local elapsed = math.floor(seconds)
        local limit = mode ~= "Endless" and (not raid or seconds < maximum) and math.floor(maximum) or nil
        local remaining
        if raid then
            if seconds < maximum then remaining = math.ceil(maximum - seconds) end
        elseif mode and IsNumber(state.nb) then
            -- Both modes supply pause-aware nb. Do not derive a countdown from
            -- schedules, the zone limit, boss deaths or a private deadline.
            remaining = math.ceil(state.nb)
        end
        local changed = runClock.mode ~= mode
            or runClock.seconds ~= elapsed
            or runClock.maximum ~= limit
            or bossClock.remaining ~= remaining
        runClock.mode, runClock.seconds, runClock.maximum = mode, elapsed, limit
        bossClock.option = remaining ~= nil and "bossCountdown" .. mode or nil
        bossClock.remaining = remaining
        if changed or refreshLabels ~= false then
            RefreshTimerCaptions()
            if fontSampleClock and fontSample:GetParent():IsVisible() then RefreshClockLabel(fontSampleClock) end
        end
        return mode
    end

    local function FontEditorLabel(parent, text, x, y, size)
        local label = parent:CreateFontString(nil, "OVERLAY")
        DFRL.locale.Bind(label)
        T.SetFont(label, size or 12, "OUTLINE")
        label:SetTextColor(1, 1, 1)
        label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
        label:SetText(text)
        return label
    end

    local function FontEditorButton(text, width, x, y, callback, parent)
        parent = parent or fontEditor
        local button = T.CreateEditorButton(parent, text, width, 28)
        button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
        button:SetScript("OnClick", callback)
        if parent.editorSettingsGroup then table.insert(parent.editorSettingsGroup.controls, button) end
        return button.label, button
    end

    DFRL.locale.Listen(function() PreviewFont(fontDraft or _G.SurvivorsDragonUiRunFont) end)

    local function ChangeSize(direction)
        if not fontDraft then return end
        fontDraft.size = math.max(8, math.min(32, fontDraft.size + direction))
        PreviewFont(fontDraft)
    end

    local function FitFontEditor()
        if not fontEditor then return end
        local screenWidth, screenHeight = T.GetLocalSize(UIParent)
        local scale = 0.8
            * math.min(1, (screenWidth - 20) / fontEditor:GetWidth(), (screenHeight - 20) / fontEditor:GetHeight())
        if scale > 0 and not T.NearlyEqual(fontEditor:GetScale(), scale) then fontEditor:SetScale(scale) end
    end

    local function PlaceFontEditor()
        if not fontEditor then return end
        FitFontEditor()
        fontEditor:ClearAllPoints()
        fontEditor:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end

    local function FinishFontEditorDrag()
        if not fontEditor then return end
        fontEditor:StopMovingOrSizing()
        if fontEditor.SetUserPlaced then fontEditor:SetUserPlaced(false) end
    end

    local function CreateFontEditor(initialPage)
        local contentWidth = 660
        local measure = FontEditorLabel(UIParent, "", 0, 0)
        measure:SetWidth(contentWidth)
        measure:Hide()
        local function TextWidth(text) return DFRL.locale.Width(measure, text, true) end
        local padding, gap = 24, 16
        local sidebarWidth = 232
        local function Dropdown(parent, entries, width, height, callback)
            local button = T.CreateEditorDropdown(parent, fontEditor, entries, width, height, callback)
            button.dropdownScroll = fontEditor.navigation.Scroll
            button:EnableMouseWheel(true)
            button:SetScript("OnMouseWheel", button.dropdownScroll)
            if parent.editorSettingsGroup then table.insert(parent.editorSettingsGroup.controls, button) end
            return button
        end
        local worldIconModes = {
            { "always", "Always", "Show icons at any distance." },
            { "near", "Nearby only", "Show icons at or within the distance cutoff." },
            { "far", "Distant only", "Show icons beyond the distance cutoff." },
        }
        local encounterIconOptions = { { "default", "Default" }, { "original", "Original" } }
        local function WorldIconSection(key, label, toggle, mode, distance, extra)
            local options = {
                toggle,
                {
                    distance,
                    "Distance cutoff (yards)",
                    "Nearby includes this distance; distant starts beyond it.",
                    step = 5,
                    wide = true,
                    range = true,
                },
            }
            if extra then table.insert(options, extra) end
            return {
                key = key,
                label = label,
                master = toggle[1],
                mode = { key = mode, label = "When to show", after = toggle[1], values = worldIconModes },
                options = options,
            }
        end
        local categories = {
            { key = "layout", label = "Layout" },
            { key = "profiles", label = "Profiles" },
            {
                key = "units",
                label = "Unit frames",
                options = {
                    { "showPlayerName", "Show player name", "Show the name above the player frame." },
                    { "showPlayerLevel", "Show player level", "Show the level above the player frame." },
                    { "showTargetName", "Show target name", "Show the name above the target frame." },
                    { "showTargetLevel", "Show target level", "Show the level above the target frame." },
                    {
                        "showHealthValue",
                        "Show health",
                        "Show current health on unit health bars.",
                        terms = { "shield", "absorb", "ABSORB" },
                    },
                    {
                        "showHealthPercentage",
                        "Show health percentage",
                        "Show remaining health as a percentage.",
                        terms = { "shield", "absorb", "ABSORB" },
                    },
                    {
                        "unitShortHealth",
                        "Shorten health numbers",
                        "Use K, M, B and T instead of full health numbers.",
                    },
                    {
                        "playerCombineHealthAbsorb",
                        "Combine health and absorb",
                        "Turn off to show player health and blue shield numbers separately.",
                        terms = { "shield", "ABSORB" },
                    },
                    {
                        "classHealth",
                        "Class-colored health",
                        "Use class colors for player, party and friendly target health.",
                    },
                    {
                        "healthLossAnimation",
                        "Health loss animation",
                        "Show recently lost health fading out on unit frames.",
                    },
                    { "classResources", "Class resources", "Show power in player and party frames." },
                    {
                        "hideClassResourceIcons",
                        "Hide class resource icons",
                        "Hide Rogue combo points, Warlock soul shards and the Priest Lightwell meter. Keep the power bar and numbers.",
                        terms = { "Seal Fate", "Rogue", "Soulfire", "Warlock", "Crystals", "Lightwell", "Priest" },
                    },
                    {
                        "hidePortraits",
                        "Hide portraits",
                        "Show player, target and target-of-target as bars without portraits.",
                    },
                    {
                        "roundPlayerPortrait",
                        "Round player portrait",
                        "Use the target's circular border without the pointed corner.",
                    },
                    {
                        "playerPortrait3D",
                        "3D Portrait",
                        "Use 3D for player, target and target-of-target.",
                    },
                },
            },
            {
                key = "chat",
                label = "Chat",
                options = {
                    {
                        "defaultChat",
                        "Use default chat",
                        "Disable SDUI chat, formatting and Copy. Confirm, then /reload.",
                    },
                },
            },
            {
                key = "pets",
                label = "Pet frames",
                options = {
                    { "petRows", "Rows", "Arrange pet groups in one to six rows.", step = 1 },
                    { "petSpacing", "Spacing", "Gap between pet groups.", step = 1 },
                    { "petGrowUp", "Grow upward", "Stack pet and totem rows upward from the bottom of the frame." },
                    { "hidePetNames", "Hide names", "Hide pet names beside the portraits." },
                    { "hidePetCounts", "Hide counts", "Hide the x2, x3 summon count." },
                    { "hidePetTimers", "Hide timers", "Hide the remaining summon duration." },
                },
            },
            {
                key = "nameplates",
                label = "Nameplates",
                options = {
                    {
                        "nameplateFontSize",
                        "Font size",
                        "Change name text size, including Names only.",
                        step = 1,
                    },
                    {
                        "nameplatesNamesOnly",
                        "Names only",
                        "Hide health bars and keep names. Custom combat text still works.",
                    },
                    { "nameplatesShowBosses", "Bosses" },
                    { "nameplatesShowGuardians", "Guardians" },
                    { "nameplatesShowElites", "Elites" },
                    { "nameplatesShowRegular", "Regular mobs" },
                    {
                        "nameplateDistance",
                        "Nameplate range (yards)",
                        "Regular mobs stay at 20 yards. This slider adjusts bosses, guardians and elites.",
                        slider = "SurvivorsDragonUiNameplateDistance",
                        wide = true,
                    },
                },
            },
            {
                key = "bosses",
                label = "Boss bars",
                master = "customBossBars",
                mode = {
                    key = "bossBarColorMode",
                    label = "Bar colors",
                    after = "customBossBars",
                    values = {
                        { "default", "Default", "Use red health bars." },
                        { "custom", "Custom", "Choose health bar colors for bosses, guardians and elites." },
                    },
                },
                options = {
                    { "customBossBars", "Enable custom boss bars", "Off: use the game's original boss bars." },
                    { "bossBarBossColor", "Boss color", color = true },
                    { "bossBarGuardianColor", "Guardian color", color = true },
                    { "bossBarEliteColor", "Elite color", color = true },
                    {
                        "bossCombineBars",
                        "Combine boss bars",
                        "Split one row equally between all visible health bars.",
                    },
                    { "bossShowCurrentHealth", "Show current health", "Show current health on health bars." },
                    { "bossShowMaximumHealth", "Show maximum health", "Show maximum health on health bars." },
                    { "bossShowHealthPercentage", "Show health percentage", "Show remaining health as a percentage." },
                    {
                        "bossShortHealth",
                        "Shorten health numbers",
                        "Use K, M, B and T instead of full health numbers.",
                    },
                    { "bossDebuffs", "Boss debuffs", "Effects on boss and guardian health bars." },
                    { "guardiansInBossBar", "Guardians in boss bar", "Show health bars for fighting guardians." },
                    { "detachGuardianBars", "Detach guardian bars", "Move guardian bars separately in Layout." },
                    { "elitesInBossBar", "Elites in boss bar", "Show health bars for living elites." },
                    { "detachEliteBars", "Detach elite bars", "Move elite bars separately in Layout." },
                },
            },
            {
                key = "meter",
                label = "Damage meter",
                mode = {
                    key = "meterColorMode",
                    label = "Bar colors",
                    after = "meterEnabled",
                    values = {
                        {
                            "default",
                            "Default",
                            "Use distinct colors for damage categories and spell schools. Party bars keep class colors.",
                        },
                        { "custom", "Custom", "Choose ability and proc colors. Party bars keep class colors." },
                    },
                },
                options = {
                    {
                        "meterEnabled",
                        "Enable damage meter",
                        "Show the custom damage meter. Off by default.",
                        wide = true,
                    },
                    { "meterAbilityColor", "Ability color", color = true },
                    { "meterProcColor", "Proc color", color = true },
                    { "meterRows", "Abilities shown", "Show 1 to 10 abilities at a time.", step = 1 },
                    {
                        "meterDpsWindow",
                        "DPS window",
                        "Damage Done: recent seconds, or All.",
                        step = 5,
                        format = function(value) return value == 0 and DFRL.locale.Text("All") or tostring(value) end,
                    },
                    {
                        "meterRefreshRate",
                        "Refresh rate",
                        "Update meter numbers every 0.25 to 2 seconds.",
                        step = 0.25,
                        format = function(value) return tostring(value) .. " s" end,
                    },
                    { "meterNameFontSize", "Name font size", "Change spell and player name size.", step = 1 },
                    { "meterFontSize", "Number font size", "Change meter numbers and header size.", step = 1 },
                    { "meterShowDamage", "Ability damage", "Show each ability's damage or healing total." },
                    { "meterShowDps", "Ability DPS", "Show DPS per ability, or HPS for healing." },
                    { "meterShowPercentage", "Ability percentage", "Show each ability's share of the total." },
                    { "meterShowIcons", "Ability icons", "Show spell icons inside gold rings." },
                    { "meterShowRanks", "Ability ranks", "Show each ability's position in the list." },
                    {
                        "meterGroupPets",
                        "Combine pet damage",
                        "Combine each pet's spells under its name. Off: show spells with their pet names.",
                        wide = true,
                    },
                    { "meterShowTotal", "Header total", "Show total damage or healing in the header." },
                    { "meterShowTotalDps", "Header DPS", "Show total DPS or HPS in the header." },
                },
            },
            {
                key = "loot",
                label = "Loot notifications",
                master = "lootMode",
                masterValue = "sdui",
                mode = {
                    key = "lootMode",
                    label = "Loot popups",
                    values = {
                        { "sdui", "SDUI", "SDUI loot popups." },
                        { "game", "Game", "The game's original loot popups." },
                        { "off", "Off", "Loot appears in chat only." },
                    },
                },
                options = {
                    { "lootShowMarks", "Show marks rewards", "Show marks from already-collected items." },
                },
            },
            {
                key = "rarityOdds",
                label = "Rarity odds",
                options = {
                    {
                        "rarityOdds",
                        "Show rarity odds",
                        "Estimate the rarity of spell and jewelry rewards.",
                        wide = true,
                    },
                },
            },
            {
                key = "stats",
                label = "Stats",
                master = "statsWindow",
                options = {
                    {
                        "statsWindow",
                        "Show stats",
                        "Show your run stats during a run. Move or resize it in Layout.",
                        wide = true,
                    },
                    { "statsShowTitle", "Show title" },
                    { "statsShowHeadings", "Show section headings" },
                    { "statsFontSize", "Font size", step = 1 },
                    { "statsRowHeight", "Row spacing", step = 1 },
                },
            },
            {
                key = "guardians",
                label = "Guardian tracker",
                options = {
                    {
                        "guardianTitleFontSize",
                        "Title font size",
                        "Change the Guardians title size.",
                        step = 1,
                    },
                    {
                        "guardianNameFontSize",
                        "Name font size",
                        "Change guardian name size.",
                        step = 1,
                    },
                    {
                        "guardianStatusFontSize",
                        "Status font size",
                        "Change guardian status, timer and health text size.",
                        step = 1,
                    },
                    { "guardianShowHealthBars", "Show health bars", "Off shows Combat in red.", wide = true },
                    { "guardianShowCurrentHealth", "Show current health", "Show current health on health bars." },
                    { "guardianShowMaximumHealth", "Show maximum health", "Show maximum health on health bars." },
                    {
                        "guardianShowHealthPercentage",
                        "Show health percentage",
                        "Show remaining health as a percentage.",
                    },
                    {
                        "guardianShortHealth",
                        "Shorten health numbers",
                        "Use K, M, B and T instead of full health numbers.",
                    },
                    { "guardianShowDead", "Show dead", "Show defeated guardians and their respawn timers." },
                    {
                        "guardianTimerOnly",
                        "Timer only",
                        "Show 2:07 instead of Respawns in 2:07, leaving more room for names.",
                    },
                },
            },
            {
                key = "auras",
                label = "Auras",
                options = {
                    { "flipBuffs", "Flip buff layout", "Flip icon order only; keep text placement." },
                    { "targetDebuffsOnTop", "Target debuffs on top", "Place target debuffs above the target frame." },
                },
            },
            {
                key = "abilities",
                label = "Action bar",
                options = {
                    {
                        "customActionBar",
                        "Use SDUI action bar",
                        "Turn off to use the game action bar. Jewelry and counters stay detached.",
                        wide = true,
                    },
                    {
                        "lockActionButtons",
                        "Lock action buttons",
                        "Off: Shift-click two occupied buttons to swap them.",
                    },
                    { "cooldownNumbers", "Cooldown numbers", "Show countdowns on ability buttons." },
                    { "showGryphons", "Show gryphons", "Show winged ornaments at both ends of the action bar." },
                    { "attachXP", "Attach XP to action bar", "Off: move and resize the XP bar separately." },
                    { "xpShowText", "Show XP text", "Show current and required XP on the XP bar." },
                },
            },
            {
                key = "tooltip",
                label = "Tooltip",
                options = {
                    { "enhancedTooltips", "Enhanced tooltips", "Show detailed ability tooltips." },
                    {
                        "tooltipAtCursor",
                        "Tooltip at cursor",
                        "Follow the mouse cursor instead of the saved or icon position.",
                    },
                },
            },
            {
                key = "tally",
                label = "Kills, Gold & Caches",
                stylePicker = true,
                options = {
                    {
                        "attachTally",
                        "Attach to action bar",
                        "Off: move and resize kills, gold and cache cost separately.",
                    },
                    { "showTallyKills", "Show kills", "Show the number of enemies killed." },
                    { "showTallyGold", "Show gold", "Show your current gold." },
                    { "showTallyCache", "Show cache cost", "Show the next cache cost." },
                    {
                        "highlightAffordableCache",
                        "Highlight affordable cache",
                        "Brighten the gold text when you can afford the next cache.",
                    },
                },
            },
            {
                key = "jewelry",
                label = "Equipped jewelry",
                jewelryPicker = true,
                mode = {
                    key = "jewelryFrameStyle",
                    label = "Frame style",
                    after = "equippedJewelry",
                    values = {
                        { "runecarver", "Runecarver", "Carved frames with rarity gems." },
                        { "original", "Original", "Restore the original circular jewelry frames." },
                    },
                },
                options = {
                    { "equippedJewelry", "Equipped jewelry", "Show five equipped items attached to the action bar." },
                    {
                        "attachJewelry",
                        "Attach jewelry to action bar",
                        "Off: move jewelry separately.",
                    },
                    {
                        "hideNativeBuild",
                        "Hide default jewelry / abilities",
                        "Off: show the game's original jewelry and ability rows.",
                    },
                    {
                        "jewelryCustomOrder",
                        "Custom jewelry order",
                        "Off: keep the original ring, ring, neck, trinket, trinket order.",
                    },
                },
            },
            {
                key = "waypoints",
                label = "Waypoints",
                options = {
                    { "cacheGuidance", "Cache guidance", "Show the cache direction and distance." },
                    { "worldPartyIcons", "Icons above fallen allies", "Requires an updated game." },
                    {
                        "mirrorCacheWaypoint",
                        "Mirror cache waypoint",
                        "Move the arrow to the left and the icon to the right.",
                    },
                    { "guardianGuidance", "Guardian guidance", "Show the guardian lair direction and distance." },
                    {
                        "guardianRespawnGuidance",
                        "Guide to next respawn",
                        "When all guardians are defeated, point to the lair due to respawn first.",
                    },
                    {
                        "mirrorGuardianWaypoint",
                        "Mirror guardian waypoint",
                        "Move the arrow to the left and the icon to the right.",
                    },
                    {
                        "partyGuidance",
                        "Fallen ally guidance",
                        "Show the direction and distance to a fallen party member.",
                    },
                    {
                        "mirrorPartyWaypoint",
                        "Mirror fallen ally waypoint",
                        "Move the arrow to the left and the icon to the right.",
                    },
                },
            },
            WorldIconSection(
                "cacheIcons",
                "World cache icons",
                { "worldCacheIcons", "Icons above caches", "Requires an updated game." },
                "worldCacheIconMode",
                "worldCacheIconDistance",
                {
                    "worldCacheAffordableOnly",
                    "Only show affordable caches",
                    "Hide world cache icons until you have enough gold.",
                    wide = true,
                }
            ),
            WorldIconSection(
                "bossIcons",
                "World boss icons",
                { "worldBossIcons", "Icons above bosses", "Requires an updated game." },
                "worldBossIconMode",
                "worldBossIconDistance",
                {
                    "bossIconStyle",
                    "Boss icon",
                    "Use this style above bosses and on the run timer.",
                    choices = encounterIconOptions,
                }
            ),
            WorldIconSection(
                "eliteIcons",
                "World elite icons",
                { "worldEliteIcons", "Icons above elites", "Requires an updated game." },
                "worldEliteIconMode",
                "worldEliteIconDistance"
            ),
            WorldIconSection(
                "guardianIcons",
                "World guardian icons",
                { "worldGuardianIcons", "Icons above guardians", "Requires an updated game." },
                "worldGuardianIconMode",
                "worldGuardianIconDistance",
                {
                    "guardianIconStyle",
                    "Guardian icon",
                    "Use this style for guardian markers and the tracker.",
                    choices = encounterIconOptions,
                }
            ),
            {
                key = "minimap",
                label = "Minimap",
                options = {
                    { "minimapShowClock", "Show clock", "Show local time beside the minimap zone name." },
                    { "minimapShowLauncher", "Show SDUI button", "You can always open settings with /sdui." },
                    {
                        "keepDefeatedGuardianIcons",
                        "Keep defeated guardian icons",
                        "Keep lair icons on the minimap while guardians are down.",
                    },
                    {
                        "guardianMinimapTimers",
                        "Show guardian timers",
                        "Keep defeated icons and show respawn times below them.",
                    },
                },
            },
            {
                key = "banners",
                label = "Banners",
                options = {
                    { "customBanners", "Custom banners", "Off: use the game's original banners." },
                },
            },
            { key = "combat", label = "Combat text" },
            { key = "timer", label = "Run timer" },
        }
        local modes = {
            { value = "on", label = "Custom" },
            { value = "off", label = "Off" },
            { value = "default", label = "Game settings" },
        }
        local sctStyles = {
            { value = "enemy", label = "Over enemies" },
            { value = "msbt", label = "MSBT-style scrolling" },
            { value = "diablo", label = "Diablo IV" },
        }
        local sctFonts = {
            { value = "default", label = "Default" },
            { value = "diablo", label = "Diablo IV (PT Serif)" },
        }
        local timerModes = {
            { label = "Regular runs", suffix = "Regular" },
            { label = "Endless", suffix = "Endless" },
        }
        local timerOptions = {
            { "runText", "Run text" },
            { "runCurrent", "Current time" },
            { "runMaximum", "Maximum zone time", regularOnly = true },
            { "bossCountdown", "Boss countdown" },
        }
        local combatFilters = {
            {
                label = "Damage type",
                y = -674,
                entries = {
                    { key = "sctNormalHits", label = "Normal damage" },
                    { key = "sctCriticalHits", label = "Critical damage" },
                },
            },
            {
                label = "Damage categories",
                y = -736,
                entries = {
                    { key = "sctAutoAttacks", label = "Auto-attacks" },
                    { key = "sctDirectDamage", label = "Direct abilities / spells" },
                    { key = "sctAreaDamage", label = "Area of Effect" },
                    { key = "sctPeriodicDamage", label = "Damage over time" },
                    { key = "sctReflectedDamage", label = "Reflected damage" },
                    { key = "sctPetDamage", label = "Pet damage" },
                    { key = "sctMisses", label = "Misses / avoidance" },
                },
            },
        }
        local statsSections = { "stats" }
        for _, group in ipairs(DFRL.statsCatalog) do
            local options = { { group.key, group.title, wide = true } }
            for _, stat in ipairs(group.stats) do
                table.insert(options, { "statsShow" .. stat[1], stat[2] })
            end
            table.insert(categories, { key = group.list, label = group.title, master = group.key, options = options })
            table.insert(statsSections, group.list)
        end
        local groups = {
            { key = "layout", label = "Layout", sections = { "layout" } },
            { key = "units", label = "Unit frames", sections = { "units", "pets", "auras" } },
            { key = "combat", label = "Combat", sections = { "combat", "nameplates" } },
            { key = "meter", label = "Damage meter", sections = { "meter" } },
            { key = "action", label = "Action bar", sections = { "abilities", "tally" } },
            { key = "jewelry", label = "Jewelry", sections = { "jewelry" } },
            { key = "encounters", label = "Encounters", sections = { "timer", "bosses", "guardians" } },
            {
                key = "map",
                label = "Map & navigation",
                sections = { "waypoints", "cacheIcons", "bossIcons", "eliteIcons", "guardianIcons", "minimap" },
            },
            {
                key = "interface",
                label = "Interface",
                sections = { "chat", "loot", "rarityOdds", "tooltip", "banners" },
            },
            { key = "stats", label = "Stats", sections = statsSections },
            { key = "profiles", label = "Profiles", sections = { "profiles" } },
        }
        local byKey, sections = {}, {}
        for _, category in ipairs(categories) do
            byKey[category.key] = category
        end
        for _, group in ipairs(groups) do
            for _, key in ipairs(group.sections) do
                local section = byKey[key]
                section.group = group.key
                table.insert(sections, section)
            end
        end
        -- Custom pages share their actual captions with the search index. The
        -- ordinary pages already supply captions and hints in category.options.
        local customCaptions = {
            layout = {
                {
                    key = "uiFont",
                    label = "Font",
                    description = "Change addon text except the run timer and combat text, which have their own fonts.",
                    offset = 338,
                },
                { key = "uiFontOutline", label = "Outline", offset = 338 },
                { key = "uiFontShadow", label = "Black shadow", offset = 454 },
                {
                    key = "uiCustomFont",
                    label = "Custom font file",
                    description = "Add a .ttf file to media/fonts. Enter its filename, then choose Custom in either font menu.",
                    offset = 490,
                },
            },
            combat = {
                { key = "outgoing", label = "Outgoing damage", offset = 0 },
                {
                    key = "incoming",
                    label = "Incoming / self text",
                    description = "Received damage and other native self feedback.",
                    offset = 112,
                },
                {
                    key = "damageIcons",
                    label = "Damage icons",
                    description = "Spell icons beside custom damage numbers.",
                    offset = 112,
                },
                { key = "sctStyle", label = "Damage number style", offset = 178 },
                { key = "sctFont", label = "Font", offset = 178 },
                { key = "sctScale", label = "SCT size", offset = 282 },
                { key = "sctClassColors", label = "Class-colored damage", offset = 282 },
                { key = "sctShortNumbers", label = "Abbreviate damage (K, M, B, T)", offset = 318 },
                {
                    key = "sctDistanceScaling",
                    label = "Scale damage by distance",
                    description = "Make distant damage numbers smaller. Requires an updated game.",
                    offset = 354,
                },
                {
                    key = "sctDistanceReference",
                    label = "Full size distance (yards)",
                    description = "Keep the chosen size within this distance.",
                    offset = 418,
                },
                {
                    key = "sctDistanceMinimum",
                    label = "Minimum size (%)",
                    description = "Smallest size relative to your SCT size.",
                    offset = 418,
                },
                {
                    key = "sctGroupDamage",
                    label = "Group damage numbers",
                    description = "Combine repeated hits from the same attack.",
                    offset = 522,
                },
                {
                    key = "sctGroupWindow",
                    label = "Grouping window",
                    description = "Time to collect hits after the first one.",
                    offset = 522,
                },
                {
                    key = "sctShowGroupCount",
                    label = "Show hit count",
                    description = "Show (x1), (x2) and so on beside grouped damage.",
                    offset = 594,
                },
            },
            timer = {
                {
                    key = "customRunTimer",
                    label = "Enable custom run timer",
                    description = "Off: use the game's original timer.",
                    offset = 0,
                },
                { key = "timerFont", label = "Font", offset = 126 },
                { key = "timerSize", label = "Size", offset = 126 },
                { key = "timerOutline", label = "Outline", offset = 164 },
                { key = "timerShadow", label = "Black shadow", offset = 192 },
                {
                    key = "runTextBelow",
                    label = "Text below the bar",
                    description = "Flip attached timer captions below the bar. Off puts them above.",
                    offset = 400,
                },
                {
                    key = "detachRunText",
                    label = "Detach timer text",
                    description = "Move both timer captions together using their own Layout handle.",
                    offset = 460,
                },
                { key = "affixIconsBelow", label = "Affix icons below the bar", offset = 520 },
                {
                    key = "detachAffixes",
                    label = "Detach affix icons",
                    description = "Move the icons with the Heroic affixes Layout handle.",
                    offset = 556,
                },
            },
        }
        local captions = {}
        for _, key in ipairs({ "layout", "combat", "timer" }) do
            local section = byKey[key]
            section.search = {}
            for _, entry in ipairs(customCaptions[key]) do
                captions[entry.key] = entry
                table.insert(section.search, entry)
            end
        end
        for _, entry in ipairs(DFRL.layout.search or {}) do
            table.insert(byKey.layout.search, entry)
        end
        byKey.combat.terms = { "SCT" }
        byKey.profiles.search = DFRL.profiles.search
        local function SearchChoices(section, choices, owner)
            for _, entry in ipairs(choices) do
                table.insert(byKey[section].search, {
                    label = entry.label,
                    description = owner.label,
                    offset = owner.offset,
                })
            end
        end
        SearchChoices("layout", DFRL.display.fonts, captions.uiFont)
        SearchChoices("layout", fontOutlines, captions.uiFontOutline)
        SearchChoices("combat", modes, captions.outgoing)
        SearchChoices("combat", sctStyles, captions.sctStyle)
        SearchChoices("combat", sctFonts, captions.sctFont)
        SearchChoices("combat", DFRL.display.sctGroupWindows, captions.sctGroupWindow)
        SearchChoices("timer", fontFaces, captions.timerFont)
        SearchChoices("timer", fontOutlines, captions.timerOutline)
        for _, group in ipairs(combatFilters) do
            table.insert(byKey.combat.search, { label = group.label, offset = -group.y })
            for index, entry in ipairs(group.entries) do
                entry.offset = -group.y + 24 + math.floor((index - 1) / 2) * 28
                table.insert(byKey.combat.search, entry)
            end
        end
        for _, mode in ipairs(timerModes) do
            local row = 0
            for _, entry in ipairs(timerOptions) do
                if not entry.regularOnly or mode.suffix == "Regular" then
                    local record = {
                        label = entry[2],
                        description = mode.label,
                        target = entry[1] .. mode.suffix,
                        offset = 264 + row * 32,
                    }
                    captions[entry[1] .. mode.suffix] = record
                    table.insert(byKey.timer.search, record)
                    row = row + 1
                end
            end
        end
        local jewelryOrderCaption = {
            label = "Slot order",
            description = "Left to right. Choosing an item swaps its position with the selected item.",
            target = "jewelryOrder",
        }
        local jewelryPositions = { "Position 1", "Position 2", "Position 3", "Position 4", "Position 5" }
        byKey.jewelry.search = { jewelryOrderCaption }
        for _, label in ipairs(jewelryPositions) do
            table.insert(byKey.jewelry.search, {
                label = label,
                description = jewelryOrderCaption.label,
                target = "jewelryOrder",
            })
        end
        for _, entry in ipairs(DFRL.display.jewelrySlots) do
            table.insert(byKey.jewelry.search, {
                label = entry.label,
                description = jewelryOrderCaption.label,
                target = "jewelryOrder",
            })
        end
        local tallyStyleCaption = {
            label = "Frame style",
            description = "Styles stay the same when attached or detached.",
            target = "tallyStyle",
        }
        byKey.tally.search = { tallyStyleCaption }
        for _, entry in ipairs(DFRL.tallyStyles or {}) do
            table.insert(byKey.tally.search, {
                label = entry.label,
                description = tallyStyleCaption.label,
                target = "style:" .. entry.id,
            })
        end
        local performanceCaption = { label = "Performance Mode", group = "layout" }
        local defaultsWidth = math.max(140, TextWidth("Addon defaults") + 24, TextWidth("Cancel") + 24)
        -- A long translation must wrap locally instead of expanding the entire
        -- dialog and shrinking every caption to fit the screen.
        local contentLeft = padding + sidebarWidth + 28
        local width = contentLeft + contentWidth + 24 + padding

        fontEditor = T.CreateEditorPanel(UIParent, width, 704, "SurvivorsDragonUiSettings")
        fontEditor:Hide()
        fontEditor.uiFont = DFRL.display.Get("uiFont")
        fontEditor.uiFontOutline = DFRL.display.Get("uiFontOutline")
        fontEditor:SetFrameStrata("TOOLTIP")
        fontEditor:SetFrameLevel(150)
        PlaceFontEditor()
        fontEditor:SetMovable(true)
        if fontEditor.SetClampedToScreen then fontEditor:SetClampedToScreen(false) end
        fontEditor:RegisterForDrag("LeftButton")
        fontEditor:SetScript("OnDragStart", function()
            if not fontDraft then return end
            if fontMenu then fontMenu:Hide() end
            fontEditor:StartMoving()
        end)
        fontEditor:SetScript("OnDragStop", FinishFontEditorDrag)
        fontEditor:SetScript("OnShow", function()
            FitFontEditor()
            if fontEditor.RefreshOptionLayout then fontEditor.RefreshOptionLayout() end
        end)
        local titleText = "SurvivorsDragonUi"
        if type(GetAddOnMetadata) == "function" then
            local ok, version = pcall(GetAddOnMetadata, "SurvivorsDragonUi", "Version")
            if ok and type(version) == "string" then
                -- An optional local build suffix shows as v88.1, v88.2 and so on.
                local _, _, patch = string.find(version, "^%d+%.%d+%.(%d+[%.%d]*)%-survivors$")
                if patch then titleText = titleText .. " v" .. patch end
            end
        end
        local title = FontEditorLabel(fontEditor, titleText, 0, 0, 16)
        title:ClearAllPoints()
        title:SetPoint("TOP", fontEditor, "TOP", 0, -5)
        title:SetTextColor(1, 0.84, 0.48)
        local sidebarTop, footerTop, sidebarInset = 56, 640, 4
        local sidebar = CreateFrame("Frame", nil, fontEditor)
        sidebar:SetPoint("TOPLEFT", fontEditor, "TOPLEFT", padding - 6, -sidebarTop)
        sidebar:SetWidth(sidebarWidth + 12)
        sidebar:SetHeight(footerTop - sidebarTop)
        sidebar:EnableMouse(false)
        local sidebarFill = sidebar:CreateTexture(nil, "BACKGROUND")
        sidebarFill:SetTexture("Interface\\Buttons\\WHITE8X8")
        sidebarFill:SetVertexColor(0.018, 0.02, 0.024, 0.88)
        sidebarFill:SetAllPoints(sidebar)
        local separator = fontEditor:CreateTexture(nil, "BORDER")
        separator:SetTexture("Interface\\Buttons\\WHITE8X8")
        separator:SetVertexColor(0.45, 0.38, 0.23, 0.5)
        separator:SetWidth(1)
        separator:SetPoint("TOPLEFT", fontEditor, "TOPLEFT", contentLeft - 12, -sidebarTop)
        separator:SetPoint("BOTTOMLEFT", fontEditor, "TOPLEFT", contentLeft - 12, -footerTop)
        local builders = {}
        local navigation = T.CreateEditorNavigator(fontEditor, sidebar, groups, sections, {
            width = contentWidth + 24,
            left = contentLeft,
            top = sidebarTop,
            height = footerTop - sidebarTop - 8,
            sidebarWidth = sidebarWidth,
            categoryPitch = 42,
            search = true,
            searchEntries = { performanceCaption },
            onEscape = function() DFRL.layout.CancelEdit() end,
            prepare = function(section, page)
                if section.options then
                    builders.options(page, section)
                else
                    builders[section.key](page)
                end
                HookScript(page, "OnShow", UpdateDisplayLabels)
                if section.key == "combat" then HookScript(page, "OnShow", UpdateSctLabels) end
                if section.key == "timer" then HookScript(page, "OnShow", RefreshFontControls) end
            end,
            arrange = function()
                if builders.arrange then builders.arrange() end
            end,
            onNavigate = function(key)
                DFRL.layout.SetHandlesVisible(key == "layout")
                if fontMenu and fontMenu:IsShown() then fontMenu:Hide() end
                if fontEditor.editorDropdownMenu and fontEditor.editorDropdownMenu:IsShown() then
                    fontEditor.editorDropdownMenu:Hide()
                end
            end,
        })
        fontEditor.navigation = navigation
        local function SelectPage(key) navigation.Select(byKey[key] and byKey[key].group or key) end
        local performance = T.CreateEditorToggle(
            sidebar,
            performanceCaption.label,
            nil,
            sidebarWidth,
            function(value) DFRL.display.Set("performanceMode", value) end
        )
        performance:SetHeight(36)
        performance:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 6, -sidebarInset - navigation.searchHeight)
        performance.label:SetHeight(28)
        displayControls.performanceMode = performance
        builders.layout = function(page)
            page:SetHeight(602)
            DFRL.layout.CreateControls(page, contentWidth, function() SelectPage("layout") end)
            local choiceWidth = (contentWidth - gap) / 2
            local fontLabel = FontEditorLabel(page, captions.uiFont.label, 0, -captions.uiFont.offset, 12)
            fontLabel:SetWidth(choiceWidth)
            fontLabel:SetJustifyH("LEFT")
            local hint = FontEditorLabel(page, captions.uiFont.description, 0, -365, 9)
            hint:SetWidth(contentWidth)
            hint:SetHeight(36)
            hint:SetJustifyH("LEFT")
            hint:SetJustifyV("TOP")
            fontEditor.uiFontDropdown = Dropdown(
                page,
                DFRL.display.fonts,
                choiceWidth,
                30,
                function(value) DFRL.display.Set("uiFont", value) end
            )
            fontEditor.uiFontDropdown:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -410)
            local outlineX = choiceWidth + gap
            local outlineLabel =
                FontEditorLabel(page, captions.uiFontOutline.label, outlineX, -captions.uiFontOutline.offset, 12)
            outlineLabel:SetWidth(choiceWidth)
            outlineLabel:SetJustifyH("LEFT")
            fontEditor.uiFontOutlineDropdown = Dropdown(
                page,
                fontOutlines,
                choiceWidth,
                30,
                function(value) DFRL.display.Set("uiFontOutline", value) end
            )
            fontEditor.uiFontOutlineDropdown:SetPoint("TOPLEFT", page, "TOPLEFT", outlineX, -410)
            local shadow = T.CreateEditorToggle(
                page,
                captions.uiFontShadow.label,
                nil,
                contentWidth,
                function(value) DFRL.display.Set("uiFontShadow", value) end
            )
            shadow:SetHeight(28)
            shadow:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -captions.uiFontShadow.offset)
            displayControls.uiFontShadow = shadow

            local record = captions.uiCustomFont
            FontEditorLabel(page, record.label, 0, -record.offset, 12)
            local status = FontEditorLabel(page, record.description, 0, -554, 9)
            status:SetWidth(contentWidth)
            status:SetHeight(40)
            status:SetJustifyH("LEFT")
            status:SetJustifyV("TOP")
            local preview = T.CreateEditorButton(page, "Preview font", choiceWidth, 26)
            preview:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, -520)
            local input = T.CreateEditorInput(page, choiceWidth, 26)
            input:SetMaxLetters(80)
            input:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -520)
            local shownFile
            fontEditor.RefreshCustomFont = function()
                local filename = DFRL.display.Get("uiCustomFont")
                if shownFile == filename then return end
                shownFile = filename
                T.SetTextIfChanged(input, filename)
                T.SetTextIfChanged(status, record.description)
            end
            local function ApplyCustomFont()
                local filename = T.NormalizeCustomFontFile(input:GetText() or "")
                if not filename or (filename ~= "" and not T.GetCustomFontFace(filename)) then
                    T.SetTextIfChanged(status, "Could not load that .ttf file from media/fonts.")
                    return
                end
                DFRL.display.Set("uiCustomFont", filename)
                T.SetTextIfChanged(status, record.description)
                input:ClearFocus()
            end
            preview:SetScript("OnClick", ApplyCustomFont)
            input:SetScript("OnEnterPressed", ApplyCustomFont)
            input:SetScript("OnEscapePressed", function()
                shownFile = nil
                fontEditor.RefreshCustomFont()
                input:ClearFocus()
            end)
            HookScript(page, "OnShow", fontEditor.RefreshCustomFont)
            HookScript(page, "OnHide", function()
                shownFile = nil
                input:ClearFocus()
            end)
            fontEditor.RefreshCustomFont()
        end
        builders.profiles = function(page) DFRL.profiles.CreateControls(page, contentWidth) end

        local function DisplayToggle(parent, key, label, description, y, rowWidth)
            local control = T.CreateEditorToggle(
                parent,
                label,
                description,
                rowWidth or contentWidth,
                function(value) DFRL.display.Set(key, value) end
            )
            control:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
            displayControls[key] = control
            if parent.editorSettingsGroup then table.insert(parent.editorSettingsGroup.controls, control) end
            return control
        end
        local function DisplayNumber(parent, entry, width, height)
            local control = CreateFrame("Frame", nil, parent)
            control:SetWidth(width)
            control:SetHeight(height)
            local label = FontEditorLabel(control, entry[2], 0, -7, 12)
            label:SetWidth(width)
            label:SetHeight(28)
            label:SetJustifyH("LEFT")
            label:SetJustifyV("TOP")
            local description = FontEditorLabel(control, entry[3], 0, -38, 9)
            description:SetTextColor(0.59, 0.59, 0.56)
            description:SetWidth(width - 144)
            description:SetHeight(40)
            description:SetJustifyH("LEFT")
            description:SetJustifyV("TOP")
            control.label, control.description = label, description
            local range = entry.range and { frame = control, controls = {} }
            control.rangeSettings = range
            for _, direction in ipairs({ -1, 1 }) do
                local step = direction * entry.step
                local button = T.CreateEditorButton(control, direction < 0 and "-" or "+", 28, 28)
                button:SetPoint("TOPRIGHT", control, "TOPRIGHT", direction < 0 and -108 or 0, -36)
                if parent.editorSettingsGroup then table.insert(parent.editorSettingsGroup.controls, button) end
                if range then table.insert(range.controls, button) end
                button:SetScript("OnClick", function()
                    if range and range.enabled == false then return end
                    local value = DFRL.display.Get(entry[1]) + step
                    if entry[1] == "meterDpsWindow" and value < 0 then return end
                    DFRL.display.Set(entry[1], value)
                end)
            end
            local value = FontEditorLabel(control, "", 0, 0, 12)
            value:ClearAllPoints()
            value:SetPoint("CENTER", control, "TOPRIGHT", -68, -50)
            value:SetWidth(64)
            value:SetHeight(16)
            value:SetJustifyH("CENTER")
            value.formatValue = entry.format
            displayNumbers[entry[1]] = value
            return control
        end
        local function DisplaySlider(parent, entry, width, height)
            local key, name = entry[1], entry.slider
            local control = CreateFrame("Frame", nil, parent)
            control:SetWidth(width)
            control:SetHeight(height)
            local title = FontEditorLabel(control, entry[2], 0, -7, 12)
            title:SetWidth(width - 76)
            local description = FontEditorLabel(control, entry[3], 0, -71, 9)
            description:SetWidth(width)
            description:SetHeight(32)
            description:SetJustifyV("TOP")
            description:SetTextColor(0.59, 0.59, 0.56)
            local slider = CreateFrame("Slider", name, control, "OptionsSliderTemplate")
            slider:SetWidth(width - 32)
            slider:SetHeight(16)
            slider:SetPoint("TOPLEFT", control, "TOPLEFT", 16, -36)
            local minimum, maximum = DFRL.display.GetRange(key)
            slider:SetMinMaxValues(minimum, maximum)
            slider:SetValueStep(1)
            for suffix, text in pairs({ Low = tostring(minimum), High = tostring(maximum), Text = "" }) do
                local label = _G[name .. suffix]
                if label then label:SetText(text) end
            end
            slider:SetScript("OnValueChanged", function()
                if not slider.syncing and slider:IsVisible() then DFRL.display.Set(key, slider:GetValue()) end
            end)
            slider:EnableMouseWheel(true)
            slider:SetScript("OnMouseWheel", navigation.Scroll)
            local value = FontEditorLabel(control, "", 0, 0, 12)
            value:ClearAllPoints()
            value:SetPoint("TOPRIGHT", control, "TOPRIGHT", -4, -7)
            value:SetWidth(64)
            value:SetJustifyH("RIGHT")
            value.slider = slider
            displayNumbers[key] = value
            return control
        end
        local optionLayouts = {}
        builders.options = function(page, category)
            local dependents
            if category.master then
                dependents = { controls = {}, value = category.masterValue }
                dependentSettings[category.master] = dependents
            end
            local columns = category.columns or (table.getn(category.options) > 1 and 2 or 1)
            local rowHeight = 88
            local sliderHeight = 112
            local modeHeight = category.mode and 112 or 0
            local rowWidth = (contentWidth - gap * (columns - 1)) / columns
            local content = page
            local ScrollOptions = navigation.Scroll
            local controls, beforeMode = {}, {}
            local leading = category.mode and category.mode.after ~= nil
            for _, entry in ipairs(category.options) do
                local span = (entry.wide or entry[1] == category.master) and columns or 1
                local controlWidth = span == columns and contentWidth or rowWidth
                local control
                if entry.color then
                    local key = entry[1]
                    control = T.CreateEditorColor(
                        content,
                        entry[2],
                        controlWidth,
                        function(value) DFRL.display.Set(key, value) end
                    )
                    displayColors[key] = { control = control, mode = category.mode.key, master = category.master }
                elseif entry.choices then
                    local key = entry[1]
                    control = CreateFrame("Frame", nil, content)
                    control:SetWidth(controlWidth)
                    control:SetHeight(rowHeight)
                    local title = FontEditorLabel(control, entry[2], 0, -3, 12)
                    title:SetWidth(controlWidth)
                    title:SetTextColor(0.94, 0.79, 0.47)
                    local hint = FontEditorLabel(control, entry[3], 0, -54, 9)
                    hint:SetWidth(controlWidth)
                    hint:SetHeight(32)
                    hint:SetJustifyV("TOP")
                    hint:SetTextColor(0.59, 0.59, 0.56)
                    local picker = Dropdown(
                        control,
                        entry.choices,
                        controlWidth,
                        30,
                        function(value) DFRL.display.Set(key, value) end
                    )
                    picker:SetPoint("TOPLEFT", control, "TOPLEFT", 0, -22)
                    picker.dropdownOpenUp = true
                    fontEditor.iconSelectors = fontEditor.iconSelectors or {}
                    fontEditor.iconSelectors[key] = picker
                elseif entry.slider then
                    control = DisplaySlider(content, entry, controlWidth, sliderHeight)
                elseif entry.step then
                    control = DisplayNumber(content, entry, controlWidth, rowHeight)
                    if entry.range then
                        local range = control.rangeSettings
                        range.master, range.mode = category.master, category.mode.key
                        fontEditor.worldIconRanges = fontEditor.worldIconRanges or {}
                        table.insert(fontEditor.worldIconRanges, range)
                    end
                else
                    control = DisplayToggle(content, entry[1], entry[2], entry[3], 0, controlWidth)
                end
                table.insert(leading and beforeMode or controls, {
                    frame = control,
                    span = span,
                    numeric = entry.step ~= nil,
                    color = entry.color,
                    height = entry.slider and sliderHeight or (entry.choices and rowHeight or nil),
                    entry = entry,
                })
                if leading and entry[1] == category.mode.after then leading = false end
                if
                    dependents
                    and entry[1] ~= category.master
                    and not entry.range
                    and not entry.choices
                    and not entry.color
                    and entry[1] ~= "detachGuardianBars"
                    and entry[1] ~= "detachEliteBars"
                then
                    table.insert(dependents.controls, control)
                end
                control:EnableMouseWheel(true)
                control:SetScript("OnMouseWheel", ScrollOptions)
            end
            local optionsHeight = 0
            local ArrangeMode
            local function LayoutOptions()
                local modeTop = 0
                if table.getn(beforeMode) > 0 then
                    modeTop = T.LayoutEditorOptions(content, beforeMode, columns, gap, 0)
                end
                optionsHeight = T.LayoutEditorOptions(content, controls, columns, gap, modeTop + modeHeight)
                category.searchOffsets = category.searchOffsets or {}
                for _, record in ipairs(beforeMode) do
                    category.searchOffsets[record.entry[1]] = -record.y
                end
                for _, record in ipairs(controls) do
                    category.searchOffsets[record.entry[1]] = -record.y
                end
                if category.mode then category.searchOffsets[category.mode.key] = modeTop end
                if ArrangeMode then ArrangeMode(modeTop) end
                if not category.stylePicker and not category.jewelryPicker and page:GetHeight() ~= optionsHeight then
                    page:SetHeight(optionsHeight)
                end
            end
            if category.mode then
                local mode = category.mode
                local heading = FontEditorLabel(content, mode.label, 0, -4, 12)
                heading:SetWidth(contentWidth)
                heading:SetJustifyH("CENTER")
                heading:SetTextColor(0.94, 0.79, 0.47)
                local group = { descriptions = {} }
                fontEditor.displayModes = fontEditor.displayModes or {}
                fontEditor.displayModes[mode.key] = group
                group.dropdown = Dropdown(
                    content,
                    mode.values,
                    300,
                    30,
                    function(value) DFRL.display.Set(mode.key, value) end
                )
                if dependents and category.master ~= mode.key then table.insert(dependents.controls, group.dropdown) end
                for _, entry in ipairs(mode.values) do
                    group.descriptions[entry[1]] = entry[3]
                end
                group.description = FontEditorLabel(content, "", 0, -68, 9)
                group.description:SetWidth(contentWidth)
                group.description:SetHeight(36)
                group.description:SetJustifyH("CENTER")
                group.description:SetJustifyV("TOP")
                group.description:SetTextColor(0.59, 0.59, 0.56)
                local appliedTop
                ArrangeMode = function(top)
                    if appliedTop == top then return end
                    heading:ClearAllPoints()
                    heading:SetPoint("TOP", content, "TOP", 0, -top - 4)
                    group.dropdown:ClearAllPoints()
                    group.dropdown:SetPoint("TOP", content, "TOP", 0, -top - 28)
                    group.description:ClearAllPoints()
                    group.description:SetPoint("TOP", content, "TOP", 0, -top - 68)
                    appliedTop = top
                end
            end
            LayoutOptions()
            table.insert(optionLayouts, { group = category.group, arrange = LayoutOptions })
            if category.jewelryPicker then
                local settings = { controls = {}, rows = {} }
                fontEditor.jewelryOrderSettings = settings
                local heading = FontEditorLabel(content, jewelryOrderCaption.label, 0, 0, 12)
                heading:SetTextColor(0.94, 0.79, 0.47)
                local hint = FontEditorLabel(content, jewelryOrderCaption.description, 0, 0, 9)
                hint:SetWidth(contentWidth)
                hint:SetHeight(40)
                hint:SetJustifyH("LEFT")
                hint:SetJustifyV("TOP")
                local labelWidth, choiceWidth = 100, 300
                for index, caption in ipairs(jewelryPositions) do
                    local position = index
                    local row = { label = FontEditorLabel(content, caption, 0, 0, 11) }
                    row.label:SetWidth(labelWidth - 6)
                    row.label:SetHeight(36)
                    row.label:SetJustifyV("MIDDLE")
                    settings.rows[index] = row
                    row.button = Dropdown(content, DFRL.display.jewelrySlots, choiceWidth, 36, function(value)
                        if settings.enabled then DFRL.display.SetJewelryPosition(position, value) end
                    end)
                    row.button.dropdownOpenUp = index >= 4
                    table.insert(settings.controls, row.button)
                end
                local appliedTop
                local function LayoutJewelry()
                    local top = optionsHeight + 16
                    if appliedTop == top then return end
                    appliedTop = top
                    heading:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -top)
                    hint:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -top - 24)
                    for position, row in ipairs(settings.rows) do
                        local y = -top - 72 - (position - 1) * 44
                        row.label:SetPoint("TOPLEFT", content, "TOPLEFT", 0, y)
                        row.button:SetPoint("TOPLEFT", content, "TOPLEFT", labelWidth, y)
                    end
                    category.searchOffsets.jewelryOrder = top
                    page:SetHeight(top + 72 + 5 * 44 + 8)
                end
                LayoutJewelry()
                table.insert(optionLayouts, { group = category.group, arrange = LayoutJewelry })
            end
            if category.stylePicker then
                local stylePageWidth = content:GetWidth()
                local heading = FontEditorLabel(content, tallyStyleCaption.label, 0, 0, 12)
                heading:SetWidth(stylePageWidth)
                heading:SetJustifyH("CENTER")
                heading:SetTextColor(0.94, 0.79, 0.47)
                local description = FontEditorLabel(content, tallyStyleCaption.description, 0, 0, 9)
                description:SetWidth(stylePageWidth)
                description:SetHeight(28)
                description:SetJustifyH("CENTER")
                description:SetJustifyV("TOP")
                description:SetTextColor(0.59, 0.59, 0.56)
                fontEditor.tallyStyleDropdown = Dropdown(
                    content,
                    DFRL.tallyStyles,
                    320,
                    30,
                    function(value) DFRL.display.Set("tallyStyle", value) end
                )
                local styleTop
                local function LayoutStyles()
                    local top = optionsHeight + 8
                    category.searchOffsets.tallyStyle = top
                    if styleTop ~= top then
                        heading:ClearAllPoints()
                        heading:SetPoint("TOP", content, "TOP", 0, -top)
                        description:ClearAllPoints()
                        description:SetPoint("TOP", content, "TOP", 0, -top - 22)
                        fontEditor.tallyStyleDropdown:ClearAllPoints()
                        fontEditor.tallyStyleDropdown:SetPoint("TOP", content, "TOP", 0, -top - 58)
                        for _, entry in ipairs(DFRL.tallyStyles) do
                            category.searchOffsets["style:" .. entry.id] = top + 58
                        end
                        styleTop = top
                    end
                    local height = top + 96
                    if page:GetHeight() ~= height then page:SetHeight(height) end
                end
                LayoutStyles()
                table.insert(optionLayouts, { group = category.group, arrange = LayoutStyles })
            end
        end
        builders.arrange = function()
            if not fontEditor:IsShown() then return end
            if fontEditor.RefreshShell then fontEditor.RefreshShell() end
            for _, record in ipairs(optionLayouts) do
                if record.group == navigation.selected then record.arrange() end
            end
        end
        local function RefreshOptionLayout()
            if fontEditor:IsShown() then navigation.Refresh(true) end
        end
        DFRL.locale.Listen(RefreshOptionLayout)
        fontEditor.RefreshOptionLayout = RefreshOptionLayout

        builders.combat = function(combat)
            local heading = FontEditorLabel(combat, captions.outgoing.label, 0, -captions.outgoing.offset, 12)
            heading:SetTextColor(0.94, 0.79, 0.47)
            fontEditor.sctModeDropdown = Dropdown(combat, modes, 300, 30, function(value)
                if DFRL.sct then DFRL.sct.SetMode(value) end
            end)
            fontEditor.sctModeDropdown:SetPoint("TOPLEFT", combat, "TOPLEFT", 0, -24)
            sctDescription = FontEditorLabel(combat, "", 0, -66, 9)
            sctDescription:SetWidth(contentWidth)
            sctDescription:SetHeight(28)
            sctDescription:SetJustifyH("LEFT")
            sctDescription:SetJustifyV("TOP")
            sctDescription:SetTextColor(0.75, 0.73, 0.67)
            local combatPage = combat
            combatPage:SetHeight(880)
            combat = CreateFrame("Frame", nil, combatPage)
            combat:SetAllPoints(combatPage)
            combat:EnableMouse(false)
            local combatSettings = { frame = combat, controls = {} }
            fontEditor.combatSettings = combatSettings
            combat.editorSettingsGroup = combatSettings
            local divider = T.EditorDivider(combat, contentWidth)
            divider:SetPoint("TOPLEFT", combat, "TOPLEFT", 0, -104)
            local combatToggleWidth = (contentWidth - gap) / 2
            incomingControl = T.CreateEditorToggle(
                combat,
                captions.incoming.label,
                captions.incoming.description,
                combatToggleWidth,
                function(value)
                    if DFRL.sct then DFRL.sct.SetIncoming(value) end
                end
            )
            table.insert(combatSettings.controls, incomingControl)
            incomingControl:SetPoint("TOPLEFT", combat, "TOPLEFT", 0, -captions.incoming.offset)
            local iconControl = DisplayToggle(
                combat,
                "damageIcons",
                captions.damageIcons.label,
                captions.damageIcons.description,
                -captions.damageIcons.offset,
                combatToggleWidth
            )
            iconControl:ClearAllPoints()
            iconControl:SetPoint("TOPLEFT", combat, "TOPLEFT", combatToggleWidth + gap, -captions.damageIcons.offset)
            for _, control in ipairs({ incomingControl, iconControl }) do
                control:SetHeight(60)
                control.description:SetHeight(28)
                control.description:SetJustifyV("TOP")
            end
            local choiceWidth = (contentWidth - gap) / 2
            local styleLabel = FontEditorLabel(combat, captions.sctStyle.label, 0, -captions.sctStyle.offset, 11)
            styleLabel:SetWidth(choiceWidth)
            styleLabel:SetJustifyH("LEFT")
            fontEditor.sctStyleDropdown = Dropdown(
                combat,
                sctStyles,
                choiceWidth,
                30,
                function(value) DFRL.display.Set("sctStyle", value) end
            )
            fontEditor.sctStyleDropdown:SetPoint("TOPLEFT", combat, "TOPLEFT", 0, -200)
            local fontX = choiceWidth + gap
            local fontLabel = FontEditorLabel(combat, captions.sctFont.label, fontX, -captions.sctFont.offset, 11)
            fontLabel:SetWidth(choiceWidth)
            fontLabel:SetJustifyH("LEFT")
            fontEditor.sctFontDropdown = Dropdown(
                combat,
                sctFonts,
                choiceWidth,
                30,
                function(value) DFRL.display.Set("sctFont", value) end
            )
            fontEditor.sctFontDropdown:SetPoint("TOPLEFT", combat, "TOPLEFT", fontX, -200)
            FontEditorLabel(combat, captions.sctScale.label, 0, -captions.sctScale.offset - 8, 11)
            local scaleX = TextWidth(captions.sctScale.label) + gap
            local function ChangeSctSize(direction)
                local percent = math.floor(DFRL.display.Get("sctScale") * 100 + 0.5)
                DFRL.display.Set("sctScale", (percent + direction * 5) / 100)
            end
            FontEditorButton("-", 28, scaleX, -captions.sctScale.offset, function() ChangeSctSize(-1) end, combat)
            sctSizeLabel = FontEditorLabel(combat, "", scaleX + 36, -captions.sctScale.offset - 8)
            sctSizeLabel:SetWidth(64)
            sctSizeLabel:SetJustifyH("CENTER")
            FontEditorButton("+", 28, scaleX + 108, -captions.sctScale.offset, function() ChangeSctSize(1) end, combat)
            local filterSize = (contentWidth - gap) / 2
            local function CombatToggle(key, label, x, y)
                local control = DisplayToggle(combat, key, label, nil, y, filterSize)
                control:ClearAllPoints()
                control:SetPoint("TOPLEFT", combat, "TOPLEFT", x, y)
                control:SetHeight(28)
                control.label:ClearAllPoints()
                control.label:SetPoint("LEFT", control, "LEFT", 32, 0)
            end
            CombatToggle(
                "sctClassColors",
                captions.sctClassColors.label,
                filterSize + gap,
                -captions.sctClassColors.offset
            )
            CombatToggle("sctShortNumbers", captions.sctShortNumbers.label, 0, -captions.sctShortNumbers.offset)
            local distanceScaling = DisplayToggle(
                combat,
                "sctDistanceScaling",
                captions.sctDistanceScaling.label,
                captions.sctDistanceScaling.description,
                -captions.sctDistanceScaling.offset
            )
            distanceScaling:SetHeight(60)
            distanceScaling.description:SetHeight(28)
            distanceScaling.description:SetJustifyV("TOP")
            local distanceOptions = CreateFrame("Frame", nil, combat)
            distanceOptions:SetPoint("TOPLEFT", combat, "TOPLEFT", 0, -418)
            distanceOptions:SetWidth(contentWidth)
            distanceOptions:SetHeight(88)
            local distanceSettings = { frame = distanceOptions, controls = {} }
            distanceOptions.editorSettingsGroup = distanceSettings
            fontEditor.sctDistanceSettings = distanceSettings
            for index, key in ipairs({ "sctDistanceReference", "sctDistanceMinimum" }) do
                local caption = captions[key]
                local control = DisplayNumber(
                    distanceOptions,
                    { key, caption.label, caption.description, step = 1 },
                    filterSize,
                    88
                )
                control:SetPoint("TOPLEFT", distanceOptions, "TOPLEFT", (index - 1) * (filterSize + gap), 0)
            end
            local groupCaption, windowCaption = captions.sctGroupDamage, captions.sctGroupWindow
            local groupToggle = DisplayToggle(
                combat,
                groupCaption.key,
                groupCaption.label,
                groupCaption.description,
                -groupCaption.offset,
                filterSize
            )
            groupToggle:SetHeight(66)
            groupToggle.description:SetHeight(34)
            groupToggle.description:SetJustifyV("TOP")
            local groupOptions = CreateFrame("Frame", nil, combat)
            groupOptions:SetPoint("TOPLEFT", combat, "TOPLEFT", 0, -windowCaption.offset)
            groupOptions:SetWidth(contentWidth)
            groupOptions:SetHeight(144)
            groupOptions:EnableMouse(false)
            local groupSettings = { frame = groupOptions, controls = {} }
            groupOptions.editorSettingsGroup = groupSettings
            fontEditor.sctGroupSettings = groupSettings
            local windowX = filterSize + gap
            local windowLabel = FontEditorLabel(groupOptions, windowCaption.label, windowX, -6, 11)
            windowLabel:SetWidth(filterSize)
            windowLabel:SetJustifyH("LEFT")
            local windowDropdown = Dropdown(
                groupOptions,
                DFRL.display.sctGroupWindows,
                filterSize,
                30,
                function(value) DFRL.display.Set(windowCaption.key, value) end
            )
            windowDropdown:SetPoint("TOPLEFT", groupOptions, "TOPLEFT", windowX, -26)
            groupSettings.dropdown = windowDropdown
            local groupHint = FontEditorLabel(groupOptions, windowCaption.description, windowX, -62, 9)
            groupHint:SetWidth(filterSize)
            groupHint:SetJustifyH("LEFT")
            groupHint:SetTextColor(0.59, 0.59, 0.56)
            local countCaption = captions.sctShowGroupCount
            local countToggle = DisplayToggle(
                groupOptions,
                countCaption.key,
                countCaption.label,
                countCaption.description,
                windowCaption.offset - countCaption.offset,
                filterSize
            )
            countToggle:SetHeight(66)
            countToggle.description:SetHeight(34)
            countToggle.description:SetJustifyV("TOP")
            divider = T.EditorDivider(combat, contentWidth)
            divider:SetPoint("TOPLEFT", combat, "TOPLEFT", 0, -730)
            for _, group in ipairs(combatFilters) do
                heading = FontEditorLabel(combat, group.label, 0, group.y, 12)
                heading:SetTextColor(0.94, 0.79, 0.47)
                for index, entry in ipairs(group.entries) do
                    CombatToggle(entry.key, entry.label, math.mod(index - 1, 2) * (filterSize + gap), -entry.offset)
                end
            end
        end

        builders.timer = function(timer)
            local labelWidth = math.max(TextWidth("Font"), TextWidth("Size"), TextWidth("Outline"))
            local timerSizeWidth = TextWidth("Size") + gap + 104
            local dropdownWidth = contentWidth - labelWidth - gap - gap * 3 - timerSizeWidth
            local timerTop = 60
            local timerEnabled = DisplayToggle(
                timer,
                "customRunTimer",
                captions.customRunTimer.label,
                captions.customRunTimer.description,
                0,
                contentWidth
            )
            timerEnabled:SetHeight(52)
            timerEnabled.description:SetHeight(28)
            local timerPage = timer
            timer = CreateFrame("Frame", nil, timerPage)
            timer:SetAllPoints(timerPage)
            timer:EnableMouse(false)
            local timerSettings = { frame = timer, controls = {} }
            timer.editorSettingsGroup = timerSettings
            dependentSettings.customRunTimer = timerSettings
            local caption = FontEditorLabel(timer, "Timer label preview", 0, -timerTop, 9)
            caption:SetTextColor(0.75, 0.73, 0.67)
            fontSample = FontEditorLabel(timer, DFRL.locale.Text("RUN") .. " 02:34 / 20:00", 0, 0)
            fontSample:ClearAllPoints()
            fontSample:SetPoint("TOP", timer, "TOP", 0, -16 - timerTop)
            fontSampleClock = NewClockLabel(fontSample)
            local controlX = labelWidth + gap
            FontEditorLabel(timer, captions.timerFont.label, 0, -captions.timerFont.offset, 11)
            local fontButton
            local function PrepareFontMenu()
                local fontListWidth = dropdownWidth
                for _, entry in ipairs(fontFaces) do
                    fontListWidth = math.max(fontListWidth, TextWidth(entry.label) + 36)
                end
                if fontMenu then
                    if fontMenu.list:GetWidth() ~= fontListWidth then fontMenu.list:SetWidth(fontListWidth) end
                    for _, button in pairs(faceButtons) do
                        if button:GetWidth() ~= fontListWidth - 16 then
                            button:SetWidth(fontListWidth - 16)
                            button.label:SetWidth(fontListWidth - 28)
                        end
                    end
                    return
                end
                fontMenu = CreateFrame("Button", nil, fontEditor)
                fontMenu:SetAllPoints(UIParent)
                fontMenu:SetFrameLevel(180)
                fontMenu:EnableMouse(true)
                fontMenu:SetScript("OnClick", function() fontMenu:Hide() end)
                fontMenu:Hide()
                local fontList = T.CreateEditorPanel(fontMenu, fontListWidth, table.getn(fontFaces) * 28 + 16)
                fontMenu.list = fontList
                fontList:SetFrameLevel(190)
                fontList:SetPoint("TOPLEFT", fontButton, "BOTTOMLEFT", 0, -4)
                for index, entry in ipairs(fontFaces) do
                    local selectedFace = entry.face
                    local _, button = FontEditorButton(
                        entry.label,
                        fontListWidth - 16,
                        8,
                        -8 - (index - 1) * 28,
                        function()
                            if not fontDraft then return end
                            fontDraft.face = selectedFace
                            PreviewFont(fontDraft)
                            fontMenu:Hide()
                        end,
                        fontList
                    )
                    faceButtons[selectedFace] = button
                end
            end
            faceLabel, fontButton = FontEditorButton("", dropdownWidth, controlX, -58 - timerTop, function()
                if not fontDraft then return end
                PrepareFontMenu()
                RefreshFontControls()
                if fontMenu:IsShown() then
                    fontMenu:Hide()
                else
                    fontMenu:Show()
                end
            end, timer)
            local arrow = FontEditorLabel(fontButton, "v", 0, 0)
            arrow:ClearAllPoints()
            arrow:SetPoint("RIGHT", fontButton, "RIGHT", -12, 0)

            local sizeX = contentWidth - timerSizeWidth
            local sizeCaption = FontEditorLabel(timer, captions.timerSize.label, sizeX, -captions.timerSize.offset, 11)
            sizeX = sizeX + TextWidth("Size") + gap
            local _, smaller = FontEditorButton("-", 28, sizeX, -58 - timerTop, function() ChangeSize(-1) end, timer)
            sizeLabel = FontEditorLabel(timer, "", sizeX + 42, -66 - timerTop)
            local _, larger = FontEditorButton("+", 28, sizeX + 76, -58 - timerTop, function() ChangeSize(1) end, timer)
            FontEditorLabel(timer, captions.timerOutline.label, 0, -captions.timerOutline.offset, 11)
            fontEditor.timerOutlineDropdown = Dropdown(timer, fontOutlines, contentWidth - controlX, 28, function(value)
                if not fontDraft then return end
                fontDraft.outline = value
                PreviewFont(fontDraft)
            end)
            fontEditor.timerOutlineDropdown:SetPoint("TOPLEFT", timer, "TOPLEFT", controlX, -96 - timerTop)
            local previousCaptionWidth, previousSizeWidth = labelWidth, timerSizeWidth
            local function LayoutTimerControls()
                labelWidth = math.max(TextWidth("Font"), TextWidth("Size"), TextWidth("Outline"))
                timerSizeWidth = TextWidth("Size") + gap + 104
                if previousCaptionWidth == labelWidth and previousSizeWidth == timerSizeWidth then return end
                previousCaptionWidth, previousSizeWidth = labelWidth, timerSizeWidth
                controlX = labelWidth + gap
                dropdownWidth = contentWidth - labelWidth - gap - gap * 3 - timerSizeWidth
                fontButton:ClearAllPoints()
                fontButton:SetPoint("TOPLEFT", timer, "TOPLEFT", controlX, -58 - timerTop)
                fontButton:SetWidth(dropdownWidth)
                faceLabel:SetWidth(dropdownWidth - 12)
                sizeX = contentWidth - timerSizeWidth
                sizeCaption:ClearAllPoints()
                sizeCaption:SetPoint("TOPLEFT", timer, "TOPLEFT", sizeX, -66 - timerTop)
                sizeX = sizeX + TextWidth("Size") + gap
                for _, record in ipairs({ { smaller, 0, -58 }, { sizeLabel, 42, -66 }, { larger, 76, -58 } }) do
                    record[1]:ClearAllPoints()
                    record[1]:SetPoint("TOPLEFT", timer, "TOPLEFT", sizeX + record[2], record[3] - timerTop)
                end
                fontEditor.timerOutlineDropdown:ClearAllPoints()
                fontEditor.timerOutlineDropdown:SetPoint("TOPLEFT", timer, "TOPLEFT", controlX, -96 - timerTop)
                fontEditor.timerOutlineDropdown:SetWidth(contentWidth - controlX)
                if fontMenu then fontMenu:Hide() end
            end
            table.insert(optionLayouts, { group = "encounters", arrange = LayoutTimerControls })
            local halfWidth = (contentWidth - gap) / 2
            shadowControl = T.CreateEditorToggle(timer, captions.timerShadow.label, nil, halfWidth, function(value)
                if not fontDraft then return end
                fontDraft.shadow = value
                PreviewFont(fontDraft)
            end)
            table.insert(timerSettings.controls, shadowControl)
            shadowControl:SetHeight(28)
            shadowControl:SetPoint("TOPLEFT", timer, "TOPLEFT", 0, -captions.timerShadow.offset)
            for index, mode in ipairs(timerModes) do
                local x = (index - 1) * (halfWidth + gap)
                local heading = FontEditorLabel(timer, mode.label, x, -184 - timerTop, 12)
                heading:SetTextColor(0.94, 0.79, 0.47)
                for _, entry in ipairs(timerOptions) do
                    if not entry.regularOnly or mode.suffix == "Regular" then
                        local key = entry[1] .. mode.suffix
                        local record = captions[key]
                        local y = -record.offset
                        local control = DisplayToggle(timer, key, record.label, nil, y, halfWidth)
                        control:SetHeight(28)
                        control:SetPoint("TOPLEFT", timer, "TOPLEFT", x, y)
                    end
                end
            end
            for _, key in ipairs({ "runTextBelow", "detachRunText", "affixIconsBelow", "detachAffixes" }) do
                local entry = captions[key]
                local control = DisplayToggle(timer, key, entry.label, entry.description, -entry.offset, contentWidth)
                control:SetHeight(entry.description and 52 or 28)
                if control.description then control.description:SetHeight(26) end
            end
            local placementHeight = captions.detachAffixes.offset + 56
            if timerPage:GetHeight() < placementHeight then timerPage:SetHeight(placementHeight) end
        end

        fontEditor:SetScript("OnHide", function()
            FinishFontEditorDrag()
            if fontMenu then fontMenu:Hide() end
            if fontEditor.editorDropdownMenu and fontEditor.editorDropdownMenu:IsShown() then
                fontEditor.editorDropdownMenu:Hide()
            end
        end)
        DFRL.layout.RegisterEditorWindow(fontEditor)
        local divider = T.EditorDivider(fontEditor, width - padding * 2)
        divider:SetPoint("TOPLEFT", fontEditor, "TOPLEFT", padding, -footerTop)
        local footer = CreateFrame("Frame", nil, fontEditor)
        footer:SetWidth(width - padding * 2)
        footer:SetHeight(30)
        footer:SetPoint("BOTTOM", fontEditor, "BOTTOM", 0, 16)
        local defaults = T.CreateEditorButton(footer, "Addon defaults", defaultsWidth, 30)
        defaults:SetPoint("LEFT", footer, "LEFT", 0, 0)
        defaults:SetScript("OnClick", function() DFRL.layout.Reset() end)
        local cancel = T.CreateEditorButton(footer, "Cancel", defaultsWidth, 30)
        cancel:SetPoint("RIGHT", footer, "RIGHT", 0, 0)
        cancel:SetScript("OnClick", function() DFRL.layout.CancelEdit() end)
        DFRL.layout.SetConfirmAnchor(footer)
        fontEditor.RefreshShell = function()
            local buttonWidth = math.max(140, TextWidth("Addon defaults") + 24, TextWidth("Cancel") + 24)
            for _, button in ipairs({ defaults, cancel }) do
                if button:GetWidth() ~= buttonWidth then
                    button:SetWidth(buttonWidth)
                    button.label:SetWidth(buttonWidth - 12)
                end
            end
        end
        navigation.Select(initialPage or "layout")
        UpdateDisplayLabels()
        if DFRL.sct then DFRL.sct.Listen(UpdateSctLabels) end
        UpdateSctLabels()
    end

    local function EditRunFont(active, save)
        if active then
            DFRL.display.BeginEdit()
            if DFRL.sct then DFRL.sct.BeginEdit() end
            fontDraft = FontSettings(_G.SurvivorsDragonUiRunFont)
            PreviewFont(fontDraft)
            UpdateSctLabels()
        else
            DFRL.display.FinishEdit(save)
            if DFRL.sct then DFRL.sct.FinishEdit(save) end
            if save and fontDraft then _G.SurvivorsDragonUiRunFont = FontSettings(fontDraft) end
            fontDraft = nil
            PreviewFont(_G.SurvivorsDragonUiRunFont)
            if fontEditor then fontEditor:Hide() end
        end
    end

    DFRL.layout.SetEditorVisibilityHandler(function(shown, page)
        if shown then
            if not fontEditor then
                CreateFontEditor(page)
            elseif page then
                fontEditor.navigation.Select(page)
            end
            PreviewFont(fontDraft)
            UpdateSctLabels()
            DFRL.layout.SetHandlesVisible(fontEditor.navigation.selected == "layout")
            fontEditor:Show()
        elseif fontEditor then
            fontEditor:Hide()
        end
    end)

    PreviewFont(_G.SurvivorsDragonUiRunFont)

    DFRL.layout.Register("runTimer", run, function()
        run:ClearAllPoints()
        run:SetPoint("TOP", UIParent, "TOP", 0, -30)
    end, {
        region = runMoveRegion,
        edgeWidth = true,
        minWidth = 120,
        maxWidth = 1200,
        onEdit = EditRunFont,
        onResize = function()
            runBar.layoutWidth = run:GetWidth() - 16
            run.widthDirty = true
            RefreshClockLabel(runClock)
            RefreshClockLabel(bossClock)
            UpdateRunFontBounds()
        end,
        onReset = function()
            _G.SurvivorsDragonUiRunFont = nil
            DFRL.display.Reset()
            fontDraft = nil
            PreviewFont(nil)
            if fontEditor then fontEditor:Hide() end
            PlaceFontEditor()
        end,
    })

    run.affixes:RegisterLayout()
    timerText:RegisterLayout()

    -- Encounters share a movable group, independent of the run clock.
    -- Its bounds include the first name and every stacked health pill.
    local bossGroup = CreateFrame("Frame", "DFRL_BossHealthGroup", UIParent)
    bossGroup.layoutKey, bossGroup.rows, bossGroup.entries = "bossBars", {}, {}
    bossGroup:SetWidth(BAR_WIDTH + 16)
    bossGroup:SetHeight(
        math.max(47, (DFRL.display.Get("bossCombineBars") and 0 or DFRL.display.Get("bossRows")) * ROW_HEIGHT - 1)
    )
    bossGroup:SetFrameStrata("HIGH")
    bossGroup:Hide()
    DFRL.layout.Register("bossBars", bossGroup, function()
        bossGroup:ClearAllPoints()
        bossGroup:SetPoint("TOP", run, "BOTTOM", 0, 0)
    end, {
        edgeWidth = true,
        minWidth = 120,
        maxWidth = 1200,
        onResize = function() bossGroup.widthDirty = true end,
        onHeightDrag = function(height, start)
            if DFRL.display.Get("bossCombineBars") then return end
            start.rows = start.rows
                or math.max(
                    1,
                    DFRL.display.Get("bossRows") > 0 and DFRL.display.Get("bossRows") or bossGroup.visibleRows or 1
                )
            DFRL.display.Set(
                "bossRows",
                math.max(1, start.rows + math.floor((height - start.frameHeight) / ROW_HEIGHT + 0.5))
            )
        end,
        onMouseWheel = function(direction)
            if bossGroup.ScrollRows then bossGroup.ScrollRows(direction) end
        end,
    })

    local tally = CreateFrame("Frame", "DFRL_RunTallyPill", UIParent)
    tally:SetWidth(BAR_WIDTH + 16)
    tally:SetHeight(31)
    tally:SetFrameStrata("HIGH")
    tally:EnableMouse(false)
    tally:Hide()
    local tallyOverlay = CreateFrame("Frame", nil, tally)
    tallyOverlay:SetAllPoints(tally)
    tallyOverlay:SetFrameLevel(tally:GetFrameLevel() + 2)
    local tallyFields = {}
    local tallyAttachment = {}
    local visibleTallyFields, tallyPresentationDirty = 3, true
    local goldField
    local fieldWidth = BAR_WIDTH / 3
    local counters = {
        { key = "kills", visibility = "showTallyKills", label = "Enemies killed", icon = ATTACK_ICON },
        { key = "gold", visibility = "showTallyGold", label = "Gold", icon = COINS_ICON },
        { key = "chest", visibility = "showTallyCache", label = "Next cache cost", icon = CACHE_ICON },
    }
    local tallyMeasure = tallyOverlay:CreateFontString(nil, "OVERLAY")
    tallyMeasure:Hide()
    local function RefreshTallyGlowBounds(entry)
        if not entry.glowPrepared then return end
        local contentWidth = entry.content:GetWidth()
        local width = contentWidth * entry.glowWidthScale
        if not T.NearlyEqual(entry.glowWidth, width) then
            local light = entry.glowLights[1]
            light.spotlight:SetWidth(width)
            light.rays:SetWidth(width)
            light.radiusX = math.max(1, (contentWidth - light.sparkleSize) / 2 - math.abs(light.centerX))
            entry.glowWidth = width
        end
    end
    local function FitTallyField(entry)
        if entry.enabled == false then return end
        local value = entry.text:GetText() or ""
        local scale = entry.content:GetScale()
        local face = entry.text:GetFont()
        if
            entry.fitFace == face
            and entry.fitText == value
            and T.NearlyEqual(entry.fitWidth, entry.fieldWidth)
            and T.NearlyEqual(entry.fitScale, scale)
        then
            return
        end
        -- Measure the full integer without a constrained box adding an ellipsis.
        -- Keep the theme scale; only long numbers need a smaller font.
        local iconWidth = entry.icon and 22 or 0
        local available = math.max(1, (entry.fieldWidth - 2) / scale - iconWidth)
        local budget = math.max(1, available - 2)
        local fontSize = 12
        T.SetFont(tallyMeasure, fontSize, "OUTLINE")
        tallyMeasure:SetText(value)
        local measured = tallyMeasure:GetStringWidth() or 0
        if value ~= "" and measured <= 0 then return end
        if measured > budget then
            fontSize = math.max(1, math.floor(fontSize * budget / measured))
            T.SetFont(tallyMeasure, fontSize, "OUTLINE")
            measured = tallyMeasure:GetStringWidth() or 0
            while fontSize > 1 and measured > budget do
                fontSize = fontSize - 1
                T.SetFont(tallyMeasure, fontSize, "OUTLINE")
                measured = tallyMeasure:GetStringWidth() or 0
            end
        end
        if value ~= "" and measured <= 0 then return end
        local baseline = math.max(1, math.min(64, entry.fieldWidth - 32))
        local textWidth = math.max(1, math.min(baseline, available), math.ceil(measured) + 2)
        if entry.fitFontSize ~= fontSize then
            T.SetFont(entry.text, fontSize, "OUTLINE")
            if entry.glow then
                for _, glow in ipairs(entry.glow) do
                    T.SetFont(glow, fontSize, "")
                end
            end
            entry.fitFontSize = fontSize
        end
        if not T.NearlyEqual(entry.fitTextWidth, textWidth) then
            -- The packaged client needs explicit FontString widths.
            entry.text:SetWidth(textWidth)
            entry.content:SetWidth(iconWidth + textWidth)
            if entry.glow then
                for _, glow in ipairs(entry.glow) do
                    glow:SetWidth(textWidth)
                end
            end
            entry.fitTextWidth = textWidth
        end
        entry.fitFace = face
        entry.fitText, entry.fitWidth, entry.fitScale = value, entry.fieldWidth, scale
        RefreshTallyGlowBounds(entry)
    end
    local function SetTallyFieldWidth(entry, width)
        entry.frame:SetWidth(width)
        entry.fieldWidth = width
        FitTallyField(entry)
    end
    local function PaintTallyValue(entry)
        if not entry.counterText and entry.counterValue ~= nil then entry.counterText = tostring(entry.counterValue) end
        T.SetTextIfChanged(entry.text, entry.counterText or "")
    end
    local function CreateGoldGlow(entry)
        local content, text = entry.content, entry.text
        local glowOpacity = 1.4
        local glyphSpread = 1.25
        entry.glowWidthScale = 1.65
        entry.glow, entry.glowDirections = {}, {}
        entry.glowLights = {
            { anchor = content, centerX = -5, height = 26, sparkleSize = 5, radiusY = 9.5, offset = 0 },
        }
        local function PrepareGlow()
            if entry.glowPrepared then return end
            for _, light in ipairs(entry.glowLights) do
                local spotlight = light.spotlight or content:CreateTexture(nil, "BACKGROUND")
                light.spotlight = spotlight
                spotlight:SetTexture(DFRL:GetInfoOrCons("tex") .. "tally\\AffordableGlow.blp")
                spotlight:SetBlendMode("ADD")
                spotlight:SetVertexColor(1, 0.86, 0.64, 0.16 * glowOpacity)
                spotlight:SetHeight(light.height)
                spotlight:SetPoint("CENTER", light.anchor, "CENTER", light.centerX, 0)
                spotlight:Hide()
                local rays = light.rays or content:CreateTexture(nil, "BORDER")
                light.rays = rays
                rays:SetTexture(DFRL:GetInfoOrCons("tex") .. "tally\\AffordableRays.blp")
                rays:SetBlendMode("ADD")
                rays:SetVertexColor(1, 0.87, 0.66, 0.32 * glowOpacity)
                rays:SetHeight(light.height)
                rays:SetPoint("CENTER", light.anchor, "CENTER", light.centerX, 0)
                rays:Hide()
                light.sparkles = light.sparkles or {}
                for index = 1, 3 do
                    local prepared = light.sparkles[index]
                    local sparkle = prepared and prepared.texture or content:CreateTexture(nil, "ARTWORK")
                    light.sparkles[index] = prepared
                        or {
                            texture = sparkle,
                            offset = (index - 1) * 2 * math.pi / 3 + light.offset,
                        }
                    sparkle:SetTexture(DFRL:GetInfoOrCons("tex") .. "tally\\AffordableSparkle.blp")
                    sparkle:SetBlendMode("ADD")
                    sparkle:SetVertexColor(1, 0.94, 0.78)
                    sparkle:SetWidth(light.sparkleSize)
                    sparkle:SetHeight(light.sparkleSize)
                    sparkle:Hide()
                end
            end
            local copy = 1
            for y = -1, 1 do
                for x = -1, 1 do
                    if x ~= 0 or y ~= 0 then
                        local glow = entry.glow[copy] or content:CreateFontString(nil, "ARTWORK")
                        entry.glow[copy] = glow
                        T.SetFont(glow, entry.fitFontSize or 12, "")
                        glow:SetTextColor(1, 0.91, 0.68)
                        glow:SetAlpha(0.04 * glowOpacity)
                        glow:SetHeight(18)
                        if entry.fitTextWidth then glow:SetWidth(entry.fitTextWidth) end
                        glow:SetJustifyH("CENTER")
                        glow:SetJustifyV("MIDDLE")
                        glow:SetPoint("CENTER", text, "CENTER", x * 1.5 * glyphSpread, y * 1.5)
                        glow:Hide()
                        local length = math.sqrt(x * x + y * y)
                        entry.glowDirections[copy] = entry.glowDirections[copy] or { x = x / length, y = y / length }
                        copy = copy + 1
                    end
                end
            end
            table.setn(entry.glow, copy - 1)
            table.setn(entry.glowDirections, copy - 1)
            entry.glowPrepared = true
        end
        function entry.UpdateGlow()
            if not entry.glowPrepared or not content:IsVisible() then return end
            local value = text:GetText() or ""
            if entry.glowText ~= value then
                for _, glow in ipairs(entry.glow) do
                    glow:SetText(value)
                end
                entry.glowText = value
            end
            RefreshTallyGlowBounds(entry)
        end
        local function PaintGlow()
            local c, s = math.cos(entry.glowPhase), math.sin(entry.glowPhase)
            for index, glow in ipairs(entry.glow) do
                local direction = entry.glowDirections[index]
                local facing = math.max(0, c * direction.x - s * direction.y)
                local alpha = (0.04 + 0.14 * facing * facing * facing * facing) * glowOpacity
                if glow.glowPaintAlpha ~= alpha then
                    glow:SetAlpha(alpha)
                    glow.glowPaintAlpha = alpha
                end
            end
            for _, light in ipairs(entry.glowLights) do
                T.RotateTexture(light.rays, entry.glowPhase)
                for _, sparkle in ipairs(light.sparkles) do
                    local twinkle = math.max(0, math.sin(entry.glowPhase * 3 + sparkle.offset * 0.7 + 0.8))
                    local alpha = 0.55 * twinkle * twinkle * twinkle * twinkle
                    if alpha > 0.01 then
                        local angle = entry.glowPhase + sparkle.offset
                        sparkle.texture:SetPoint(
                            "CENTER",
                            light.anchor,
                            "CENTER",
                            light.centerX + light.radiusX * math.cos(angle),
                            -light.radiusY * math.sin(angle)
                        )
                        sparkle.texture:SetAlpha(alpha * glowOpacity)
                        if not sparkle.shown then sparkle.texture:Show() end
                        sparkle.shown = true
                    elseif sparkle.shown then
                        sparkle.texture:Hide()
                        sparkle.shown = false
                    end
                end
            end
        end
        function entry.StopGlow()
            if not entry.glowRunning then return end
            entry.glowRunning = false
            content:SetScript("OnUpdate", nil)
            for _, light in ipairs(entry.glowLights) do
                light.rays:Hide()
                for _, sparkle in ipairs(light.sparkles) do
                    sparkle.texture:Hide()
                    sparkle.shown = false
                end
            end
            entry.glowAge, entry.glowPhase = nil, nil
        end
        local function AnimateGlow()
            if performanceMode or not entry.affordable or not content:IsVisible() then
                entry.StopGlow()
                return
            end
            local elapsed = T.AnimationElapsed(math.max(0, math.min(tonumber(arg1) or 0, 0.1)))
            if elapsed <= 0 then return end
            entry.glowAge = entry.glowAge + elapsed
            if entry.glowAge < 1 / 30 then return end
            entry.glowPhase = math.mod(entry.glowPhase + entry.glowAge * 2 * math.pi / 4.8, 2 * math.pi)
            entry.glowAge = 0
            PaintGlow()
        end
        function entry.StartGlow()
            if performanceMode or entry.glowRunning or not entry.affordable or not content:IsVisible() then return end
            PrepareGlow()
            entry.UpdateGlow()
            for _, glow in ipairs(entry.glow) do
                glow.glowPaintAlpha = nil
                if not glow:IsShown() then glow:Show() end
            end
            for _, light in ipairs(entry.glowLights) do
                if not light.spotlight:IsShown() then light.spotlight:Show() end
            end
            entry.glowRunning = true
            entry.glowAge, entry.glowPhase = 0, 0
            for _, light in ipairs(entry.glowLights) do
                T.ClearRotation(light.rays)
            end
            PaintGlow()
            for _, light in ipairs(entry.glowLights) do
                light.rays:Show()
            end
            content:SetScript("OnUpdate", AnimateGlow)
        end
        content:SetScript("OnShow", entry.StartGlow)
        content:SetScript("OnHide", entry.StopGlow)
        goldField = entry
    end
    for index, counter in ipairs(counters) do
        local field = CreateFrame("Frame", nil, tallyOverlay)
        field:SetHeight(20)
        field:SetPoint("LEFT", tally, "LEFT", 8 + (index - 1) * fieldWidth, 0)
        field:EnableMouse(true)

        local content = CreateFrame("Frame", nil, field)
        content:SetHeight(20)
        content:SetPoint("CENTER", field, "CENTER", 0, 0)
        content:EnableMouse(false)

        local icon
        if counter.icon then
            icon = content:CreateTexture(nil, "ARTWORK")
            icon:SetTexture(counter.icon)
            if counter.key == "gold" then
                -- The original 64x64 coin atlas places gold in the top-left 32x32.
                icon:SetTexCoord(0, 0.5, 0, 0.5)
            end
            icon:SetWidth(18)
            icon:SetHeight(18)
            icon:SetPoint("LEFT", content, "LEFT", 0, 0)
        end

        local text = content:CreateFontString(nil, "OVERLAY")
        T.SetFont(text, 12, "OUTLINE")
        text:SetTextColor(1, 0.88, 0.55)
        text:SetHeight(18)
        if icon then
            text:SetPoint("LEFT", icon, "RIGHT", 4, 0)
        else
            text:SetPoint("LEFT", content, "LEFT", 0, 0)
        end
        text:SetJustifyH("CENTER")
        text:SetJustifyV("MIDDLE")
        local entry = {
            key = counter.key,
            visibility = counter.visibility,
            label = counter.label,
            icon = icon,
            text = text,
            frame = field,
            content = content,
        }
        if counter.key == "gold" then CreateGoldGlow(entry) end
        SetTallyFieldWidth(entry, fieldWidth)
        table.insert(tallyFields, entry)
        field:SetScript("OnEnter", function()
            GameTooltip:SetOwner(this, "ANCHOR_LEFT")
            GameTooltip:AddLine(DFRL.locale.Text(entry.label), 1, 0.82, 0)
            GameTooltip:AddLine(entry.text:GetText() or "", 1, 1, 1)
            GameTooltip:Show()
        end)
        field:SetScript("OnLeave", function() GameTooltip:Hide() end)
        T.RegisterTooltipIcon(field, icon or text)

        if index > 1 then
            local divider = tallyOverlay:CreateTexture(nil, "ARTWORK")
            divider:SetTexture("Interface\\Buttons\\WHITE8X8")
            divider:SetVertexColor(0.9, 0.7, 0.3, 0.6)
            divider:SetWidth(1)
            divider:SetHeight(15)
            divider:SetPoint("LEFT", field, "LEFT", 0, 0)
            entry.divider = divider
        end
    end

    local function SetGoldHighlight(affordable)
        affordable = not performanceMode and affordable
        local previous = goldField.affordable
        goldField.affordable = affordable
        if affordable then
            if goldField.glowRunning then
                goldField.UpdateGlow()
            else
                goldField.StartGlow()
            end
            return
        end
        if previous == false then return end
        goldField.StopGlow()
        for _, glow in ipairs(goldField.glow) do
            glow:SetText("")
            glow:Hide()
        end
        if goldField.glowPrepared then
            for _, light in ipairs(goldField.glowLights) do
                light.spotlight:Hide()
            end
        end
        goldField.glowText, goldField.glowWidth = nil, nil
    end

    do
        local detached = CreateFrame("Frame", "SurvivorsDragonUiDetachedRunTally", UIParent)
        detached:SetHeight(tally:GetHeight())
        detached:SetFrameStrata("HIGH")
        detached:EnableMouse(false)
        detached:Hide()
        local docked, lastBottom, lastWidth, lastStyle, lastMask, joinOverlap
        local artwork = T.CreateArtworkStrip(tally, "BACKGROUND", 2)
        artwork:SetTexCoord(DFRL.tallyStyleCanvas.left, DFRL.tallyStyleCanvas.right, 0, DFRL.tallyStyleCanvas.bottom)
        artwork:SetPoint("TOPLEFT", tally, "TOPLEFT", 0, 0)
        artwork:Hide()

        function tallyAttachment.SetShown(shown)
            tallyAttachment.shown = shown
            if not tallyAttachment.ready then return end
            local visible = shown and visibleTallyFields > 0
            if docked or not visible then
                detached:Hide()
            else
                detached:Show()
            end
            if visible then
                tally:Show()
            else
                tally:Hide()
            end
            DFRL.SetRunTallyBarExtent(docked and visible and (tally:GetHeight() - joinOverlap) or 0)
        end

        function tallyAttachment.Refresh(force)
            if not tallyAttachment.ready then return end
            local joined
            if type(DFRL.ActionBarAttached) == "function" then
                joined = DFRL.ActionBarAttached("attachTally")
            else
                joined = DFRL.display.Get("customActionBar") ~= false and DFRL.display.Get("attachTally")
            end
            -- Share one reference unit of the lower bevel instead of abutting its soft outer edge.
            local overlap = joined and lastWidth / DFRL.tallyStyleCanvas.width or 0
            local bottom = joined and (DFRL.GetActionBarSilverBottom() + overlap) or nil
            local style = DFRL.tallyStyleById[DFRL.display.Get("tallyStyle")]
            local appearance = not joined and style.detached or style
            local mask = ""
            visibleTallyFields = 0
            for _, entry in ipairs(tallyFields) do
                entry.enabled = DFRL.display.Get(entry.visibility)
                mask = mask .. (entry.enabled and "1" or "0")
                if entry.enabled then visibleTallyFields = visibleTallyFields + 1 end
            end
            if not force and docked == joined and lastBottom == bottom and lastStyle == style and lastMask == mask then
                return
            end
            tally:Hide()
            docked, lastBottom, lastStyle, lastMask, joinOverlap = joined, bottom, style, mask, overlap
            local owner = joined and DFRL.mainBar or detached
            if tally:GetParent() ~= owner then tally:SetParent(owner) end
            tally:SetScale(1)
            local strata = joined and "LOW" or "HIGH"
            tally:SetFrameStrata(strata)
            tallyOverlay:SetFrameStrata(strata)
            tally:SetFrameLevel(owner:GetFrameLevel() + 2)
            tallyOverlay:SetFrameLevel(tally:GetFrameLevel() + 2)
            tally:ClearAllPoints()
            local artScale = lastWidth / DFRL.tallyStyleCanvas.width
            local height = appearance.extent * artScale
            tally:SetHeight(height)
            detached:SetHeight(height)
            if joined then
                tally:SetPoint("TOP", owner, "BOTTOM", 0, bottom)
            else
                tally:SetPoint("TOPLEFT", owner, "TOPLEFT", 0, 0)
            end
            artwork:SetTextures(DFRL:GetInfoOrCons("tex") .. "tally\\", appearance.textures)
            artwork:SetWidth(lastWidth)
            artwork:SetHeight(DFRL.tallyStyleCanvas.height * artScale)
            artwork:Show()
            local rowCenter, contentScale = appearance.contentY * artScale, style.contentScale
            local divided = style.id == "silver" or style.id == "graphite"
            local inset = divided and 8 or 40 * artScale
            local sectionWidth = (lastWidth - 2 * inset) / math.max(1, visibleTallyFields)
            local visibleIndex = 0
            for _, entry in ipairs(tallyFields) do
                entry.frame:SetFrameStrata(strata)
                entry.frame:SetFrameLevel(tallyOverlay:GetFrameLevel() + 1)
                entry.content:SetFrameStrata(strata)
                entry.content:SetFrameLevel(entry.frame:GetFrameLevel() + 1)
                entry.content:SetScale(contentScale)
                if entry.enabled then
                    if not entry.frame:IsShown() then PaintTallyValue(entry) end
                    SetTallyFieldWidth(entry, sectionWidth)
                    entry.frame:ClearAllPoints()
                    entry.frame:SetPoint("LEFT", tally, "TOPLEFT", inset + visibleIndex * sectionWidth, -rowCenter)
                    entry.frame:Show()
                else
                    entry.frame:Hide()
                end
                if entry.divider then
                    if entry.enabled and visibleIndex > 0 and divided then
                        entry.divider:SetVertexColor(0.55, 0.56, 0.58, 0.6)
                        entry.divider:Show()
                    else
                        entry.divider:Hide()
                    end
                end
                if entry.enabled then visibleIndex = visibleIndex + 1 end
            end
            DFRL.layout.Place("runTally", detached)
            tallyAttachment.SetShown(tallyAttachment.shown)
        end
        DFRL.RefreshRunTallyAttachment = tallyAttachment.Refresh

        function DFRL.AttachRunTally()
            local action = DFRL.actionBarDefaults
            if not DFRL.mainBar or not action or not DFRL.GetActionBarSilverBottom then return false end
            local width = DFRL.mainBar:GetWidth() + 2 * action.sideInset
            if not IsNumber(width) or width <= 70 then return false end
            local resized = lastWidth ~= width
            if resized then
                tally:SetWidth(width)
                detached:SetWidth(width)
                lastWidth = width
            end
            if not tallyAttachment.ready then
                DFRL.layout.Register("runTally", detached, function()
                    detached:ClearAllPoints()
                    detached:SetPoint("TOP", UIParent, "BOTTOM", 0, math.max(39, detached:GetHeight()))
                end, { onlyWhenShown = true, refreshDefault = true })
                tallyAttachment.ready = true
            end
            tallyAttachment.Refresh(resized)
            return true
        end
        DFRL.display.Listen(function()
            tallyPresentationDirty = true
            tallyAttachment.Refresh()
        end)
    end
    DFRL.AttachRunTally()

    local markers = {}
    local markerStates = {}
    local activeRows = {}
    local spareRows = {}
    local createdRows = 0
    local nativeParts = {
        clock = T.NewHudOwner("clock"),
        bosses = T.NewHudOwner("bosses"),
        tally = T.NewHudOwner("tally"),
    }
    local inWorld = true
    local pollAge = 0
    local refreshRows = true
    local previousTime
    local previousZone
    local previousPhase, previousNativeTime
    local packetSequence, runSequence, scheduleSequence = 0, 0, 0
    local zoneSequence, zoneRunPending
    local scheduleBarrier = -1
    local reloading = false
    local render = {
        emptySchedule = {},
        clockNow = 0,
        readPending = true,
        unitSequence = 0,
        unitBarrier = -1,
        activeMarkers = {},
        activeMarkerCount = 0,
        bossLoss = CreateBossHealthLoss(),
        encounterGroups = { bossGroup },
        detachedByKind = {},
        detachOptions = {
            { kind = "guardian", key = "guardianBars", option = "detachGuardianBars", visible = "guardiansInBossBar" },
            { kind = "elite", key = "eliteBars", option = "detachEliteBars", visible = "elitesInBossBar" },
        },
    }
    HookScript(run, "OnHide", function()
        if render.runShown then render.clockHidden = true end
        run.heroicLevel:Clear()
        run.hyperReflection.Clear()
        HideRunFlow()
        runEffects.empty = nil
    end)
    -- Only ReloadUI writes this handoff. Consume it once, keeping an initial
    -- nil phase from destroying it before the native API has replayed AZSRUN.
    local scheduleCache = _G.SurvivorsDragonUiBossSchedule
    _G.SurvivorsDragonUiBossSchedule = nil

    local function TakeOver(part) return nativeParts[part].Acquire() end
    local function Restore(part) return nativeParts[part].Release(true) end

    local function ClearTally()
        render.tallyCountersAt, render.tallyCounterWait = nil, nil
        if render.tallyShown then
            render.tallyShown = false
            tallyAttachment.SetShown(false)
        end
        for _, field in ipairs(tallyFields) do
            field.counterValue, field.counterText = nil, nil
            T.SetTextIfChanged(field.text, "")
        end
        SetGoldHighlight(false)
        Restore("tally")
    end

    local function TallyCountersDue()
        if not performanceMode then
            if render.tallyCounterWait then return false end
            render.tallyCounterWait = TALLY_COUNTER_INTERVAL.normal
            return true
        end
        local now = GetTime()
        local previous = render.tallyCountersAt
        if previous and now >= previous and now - previous < TALLY_COUNTER_INTERVAL.performance then return false end
        render.tallyCountersAt = now
        return true
    end

    local function AdvanceTallyCounters(elapsed)
        -- Normal counters can wake between the shared encounter and cache-cost passes.
        local wait = render.tallyCounterWait
        if not wait then return false end
        wait = wait - elapsed
        if wait > 0 then
            render.tallyCounterWait = wait
            return false
        end
        render.tallyCounterWait = nil
        return tally:IsVisible()
    end

    local function UpdateTally(countersOnly)
        tallyPresentationDirty = false
        local state = AZS_RUN
        -- Zero is a valid counter or free cache. Missing fields must not be
        -- replaced by invented values while the native overlay is hidden.
        if
            type(state) ~= "table"
            or not IsNumber(state.kills)
            or not IsNumber(state.gold)
            or not IsNumber(state.chest)
        then
            ClearTally()
            return
        end
        if not tallyAttachment.ready and not DFRL.AttachRunTally() then
            ClearTally()
            return
        end
        if not render.tallyShown then
            render.tallyShown = true
            tallyAttachment.SetShown(true)
        end
        if tally:IsVisible() then
            local refreshCounters = TallyCountersDue()
            for _, field in ipairs(tallyFields) do
                local counter = field.key == "kills" or field.key == "gold"
                if counter or not countersOnly then
                    if refreshCounters or not counter then
                        local value = math.floor(state[field.key])
                        if field.counterValue ~= value then
                            field.counterValue, field.counterText = value, nil
                        end
                        if field.enabled ~= false then PaintTallyValue(field) end
                    end
                    FitTallyField(field)
                end
            end
            if countersOnly then
                if goldField.glowRunning then goldField.UpdateGlow() end
            else
                SetGoldHighlight(DFRL.display.Get("highlightAffordableCache") and state.gold >= state.chest)
            end
        end
        if not countersOnly and not TakeOver("tally") then ClearTally() end
    end
    HookScript(tally, "OnShow", function()
        tallyPresentationDirty, render.readPending = true, true
    end)

    local function HideDebuff(icon)
        icon.tooltipDrawn = nil
        icon.stackValue, icon.stackText, icon.timeValue, icon.timeMinutes, icon.timeText = nil, nil, nil, nil, nil
        if GameTooltip and GameTooltip:IsOwned(icon) then GameTooltip:Hide() end
        if icon:IsShown() then icon:Hide() end
        if icon.iconPath or icon.effect then icon.texture:SetTexture(nil) end
        icon.iconPath = nil
        T.SetTextIfChanged(icon.count, "")
        T.SetTextIfChanged(icon.time, "")
        icon.effect = nil
    end

    local function ClearDebuffs(row)
        for index = 1, row.debuffCount or 0 do
            HideDebuff(row.debuffs[index])
        end
        row.debuffCount, row.debuffHeight = 0, 0
    end
    local function WatchEncounterGroup(group)
        HookScript(group, "OnHide", function()
            for _, row in ipairs(group.rows) do
                if row.group == group then
                    render.bossLoss:Clear(row)
                    ClearDebuffs(row)
                end
            end
        end)
        HookScript(group, "OnShow", function()
            refreshRows, render.readPending = true, true
        end)
    end
    WatchEncounterGroup(bossGroup)

    local function CreateDetachedGroup(option)
        local group = CreateFrame("Frame", nil, UIParent)
        local viewWidth = T.GetLocalWidth(UIParent) or 960
        group:SetWidth(math.max(120, math.min(BAR_WIDTH + 16, (viewWidth - BAR_WIDTH - 16) / 2 - 24)))
        group:SetHeight(ROW_HEIGHT - 1)
        group:SetFrameStrata("HIGH")
        group:EnableMouse(false)
        group:Hide()
        group.layoutKey, group.rows, group.entries = option.key, {}, {}
        DFRL.layout.Register(option.key, group, function()
            local left = option.kind == "guardian"
            local point = left and "TOPLEFT" or "TOPRIGHT"
            group:ClearAllPoints()
            group:SetPoint(point, UIParent, point, left and 12 or -12, -92)
        end, {
            edgeWidth = true,
            minWidth = 120,
            maxWidth = 1200,
            handleAvailable = function() return render.detachedByKind[option.kind] == group end,
            onResize = function() group.widthDirty = true end,
        })
        WatchEncounterGroup(group)
        table.insert(render.encounterGroups, group)
        return group
    end

    function render.RefreshEncounterGroups()
        for _, option in ipairs(render.detachOptions) do
            local detached = render.customBosses
                and DFRL.display.Get(option.visible)
                and DFRL.display.Get(option.option)
            if detached and not option.group then option.group = CreateDetachedGroup(option) end
            local group = detached and option.group or nil
            if render.detachedByKind[option.kind] ~= group then
                render.detachedByKind[option.kind] = group
                render.readPending = true
            end
        end
    end

    function render.HasVisibleEncounterGroup()
        for _, group in ipairs(render.encounterGroups) do
            if group:IsVisible() then return true end
        end
        return false
    end

    local function Retire(row)
        render.bossLoss:Clear(row)
        ClearDebuffs(row)
        row.frame:Hide()
        T.SetTextIfChanged(row.name, "")
        T.SetEncounterHealthText(row.health, nil, nil, false, false)
        if row.value ~= 0 then row.bar:SetValue(0) end
        row.fill.SetFraction(0)
        row.value, row.layoutOffset, row.layoutX = 0, nil, nil
        row.id, row.key, row.kind, row.group = nil, nil, nil, nil
        table.insert(spareRows, row)
    end

    local function ClearRows()
        for key, row in pairs(activeRows) do
            Retire(row)
            activeRows[key] = nil
        end
        for _, group in ipairs(render.encounterGroups) do
            for index in ipairs(group.rows) do
                group.rows[index] = nil
            end
            table.setn(group.rows, 0)
            for index in ipairs(group.entries) do
                group.entries[index] = nil
            end
            table.setn(group.entries, 0)
            if group.hasRows then
                group.hasRows = false
                group:Hide()
            end
            group.rowsDirty, group.presentationDirty, group.paint = nil, nil, nil
            group.offset, group.count, group.visibleRows = 0, 0, 0
            if group.visibleKeys then
                for key in pairs(group.visibleKeys) do
                    group.visibleKeys[key] = nil
                end
            end
        end
    end

    local function RetireEncounters(sequence)
        if sequence > render.unitBarrier then
            render.unitBarrier, refreshRows = sequence, true
        end
        if render.encountersRetired then return end
        ClearRows()
        if render.encounters then
            for index in ipairs(render.encounters) do
                render.encounters[index] = nil
            end
            table.setn(render.encounters, 0)
        end
        if render.encounterSeen then
            for key in pairs(render.encounterSeen) do
                render.encounterSeen[key] = nil
            end
        end
        render.encountersRetired, refreshRows = true, true
    end

    local function PrepareMarkerGlow(marker)
        local art = marker.bossArt.halo
        if marker.glowArt == art then return true end
        local glow = marker.glow
        if not glow then
            glow = marker:CreateTexture(nil, "BACKGROUND")
            marker.glow = glow
            glow:Hide()
            -- The 64-pixel canvas holds a 48-pixel skull mask with an 8-pixel fade on each side.
            local side = MARKER_SIZE * 64 / 48
            glow:SetWidth(side)
            glow:SetHeight(side)
            glow:SetPoint("CENTER", marker, "CENTER", 0, 0)
            glow:SetBlendMode("BLEND")
            glow:SetAlpha(ACTIVE_GLOW_MIN_ALPHA)
            marker.glowAlpha = ACTIVE_GLOW_MIN_ALPHA
        end
        if glow:SetTexture(art) == false then return false end
        marker.glowArt = art
        return true
    end

    local function ShowMarkerGlow(marker, shown)
        shown = shown and marker.hasBossArt and marker:GetParent():IsVisible() and PrepareMarkerGlow(marker) or false
        if marker.glowShown == shown then return shown end
        if marker.glow then
            if shown then
                marker.glow:Show()
            else
                marker.glow:Hide()
            end
        end
        marker.glowShown = shown
        return shown
    end

    local function HideMarkerTooltip(marker)
        if GameTooltip and GameTooltip:IsOwned(marker) then GameTooltip:Hide() end
    end

    local function ShowMarkerTooltip(marker)
        if not GameTooltip then return end
        if not marker.name then
            HideMarkerTooltip(marker)
            return
        end
        GameTooltip:SetOwner(marker, "ANCHOR_BOTTOM")
        GameTooltip:SetText(marker.name, 1, 0.82, 0)
        GameTooltip:Show()
    end

    local function HideMarker(marker)
        if marker.state then render.markerStatesDirty = true end
        HideMarkerTooltip(marker)
        if marker:IsShown() then marker:Hide() end
        if marker.check:IsShown() then marker.check:Hide() end
        ShowMarkerGlow(marker, false)
        marker.state = nil
    end

    local function ReleaseClock(keepSamples)
        timerText:SetActive(false)
        if not keepSamples then
            render.clockNextAt, render.clockSeconds, render.clockRunSequence = nil, nil, nil
            render.clockScheduleAt, render.clockMaximum, render.clockMarkers, render.clockPhase = nil, nil, nil, nil
            render.clockRaid = nil
            render.clockFin, render.clockBossCount, render.clockSpawned, render.clockKilled = nil, nil, nil, nil
            render.clockHidden = nil
        end
        render.runHeroic, render.runEndless = nil, nil
        run.affixes:Clear()
        run.heroicLevel:Clear()
        if render.runShown then
            render.runShown = false
            run:Hide()
        end
        ClearClockCaptions()
        HideRunFlow()
        for _, marker in ipairs(markers) do
            HideMarker(marker)
        end
        for index = 1, render.activeMarkerCount do
            render.activeMarkers[index] = nil
        end
        table.setn(render.activeMarkers, 0)
        render.activeMarkerCount, render.markerStatesDirty, render.markerAtLimit = 0, true, nil
        Restore("clock")
    end

    local function SyncReplacements()
        local clock = DFRL.display.Get("customRunTimer")
        local bosses = DFRL.display.Get("customBossBars")
        if render.customClock ~= clock then
            render.customClock = clock
            if not clock then
                -- Explicit opt-out turns the matching native setting back on,
                -- including when it was hidden before this Lua session.
                nativeParts.clock.SetRestorePreference(true)
                scheduleCache = nil
                ReleaseClock()
            end
            refreshRows, render.readPending = true, true
        end
        if render.customBosses ~= bosses then
            render.customBosses = bosses
            if not bosses then
                nativeParts.bosses.SetRestorePreference(true)
                ClearRows()
                Restore("bosses")
            end
            refreshRows, render.readPending = true, true
        end
    end

    local function ReleaseHUD()
        run.affixes:Clear(true)
        run.heroicLevel:Clear()
        if not render.hudReleased then
            ReleaseClock()
            ClearTally()
            ClearRows()
            render.hudReleased = true
        else
            Restore("clock")
            Restore("tally")
        end
        Restore("bosses")
        previousTime = nil
        previousZone = nil
        refreshRows = true
    end

    local function ExpectedBosses()
        local state, zone = AZS_RUN, AZS_ZONE
        local expected = type(state) == "table" and state.bt or nil
        if not IsNumber(expected) or expected <= 0 then expected = type(zone) == "table" and zone.bt or nil end
        if not IsNumber(expected) or expected <= 0 or expected ~= math.floor(expected) then return nil end
        return expected
    end

    local function ValidateSchedule(schedule, maximum, expected)
        if type(schedule) ~= "table" then return nil end
        local entries = {}
        local seen, final = {}, false
        -- An empty table after /reload is not a received schedule. Require
        -- every zone boss, including those already up/dead, and matching native
        -- final-boss time before drawing markers. Clock recovery is independent.
        for _, entry in ipairs(schedule) do
            if
                type(entry) ~= "table"
                or not IsNumber(entry.index)
                or entry.index ~= math.floor(entry.index)
                or entry.index < 1
                or entry.index > expected
                or seen[entry.index]
                or not IsNumber(entry.at)
                or entry.at <= 0
                or entry.at > maximum
                or (entry.state ~= "due" and entry.state ~= "up" and entry.state ~= "dead")
            then
                return nil
            end
            seen[entry.index] = true
            if entry.final == 1 or entry.final == true then
                if final or entry.at ~= maximum then return nil end
                final = true
            end
            table.insert(entries, {
                index = entry.index,
                at = entry.at,
                name = type(entry.name) == "string" and entry.name ~= "" and entry.name or nil,
                final = entry.final == 1 or entry.final == true,
                state = entry.state,
            })
        end
        if table.getn(entries) ~= expected or not final then return nil end
        return entries
    end

    local function ScheduleSample(maximum, expected)
        local state = AZS_RUN
        if type(state) ~= "table" or state.fin ~= maximum or state.bt ~= expected then return nil end
        if not IsNumber(state.t) or not IsNumber(state.bs) or not IsNumber(state.bk) or not IsNumber(state.kills) then
            return nil
        end
        local sample = render.sample
        if
            not sample
            or sample.t ~= state.t
            or sample.bs ~= state.bs
            or sample.bk ~= state.bk
            or sample.kills ~= state.kills
        then
            sample = { t = state.t, bs = state.bs, bk = state.bk, kills = state.kills }
            render.sample = sample
        end
        return sample
    end

    local function AcceptedSchedule(source, maximum, expected, replay)
        local key = replay and "replayValidation" or "nativeValidation"
        local cache = render[key] or {}
        render[key] = cache
        if
            cache.source ~= source
            or cache.sequence ~= scheduleSequence
            or cache.maximum ~= maximum
            or cache.expected ~= expected
            or not cache.read
        then
            cache.entries = ValidateSchedule(source, maximum, expected)
            if not replay and cache.entries then
                cache.spawned, cache.killed = 0, 0
                for _, entry in ipairs(cache.entries) do
                    if entry.state ~= "due" then cache.spawned = cache.spawned + 1 end
                    if entry.state == "dead" then cache.killed = cache.killed + 1 end
                end
            end
            cache.source, cache.sequence = source, scheduleSequence
            cache.maximum, cache.expected, cache.read = maximum, expected, true
        end
        return cache.entries
    end

    local function ScheduleMarkers(maximum, phase)
        local expected = ExpectedBosses()
        if not expected then return nil end
        local sample = not zoneRunPending and phase ~= "ready" and ScheduleSample(maximum, expected) or nil
        local entries
        -- After a known run boundary, retained native tables are not a fresh
        -- schedule. Packet order is recorded before reading the parsed tables.
        if scheduleSequence > scheduleBarrier then entries = AcceptedSchedule(AZS_SCHEDULE, maximum, expected) end
        if entries then
            local cached = scheduleCache
            scheduleCache = nil
            if sample then
                local validation = render.nativeValidation
                -- The two prefixes can arrive separately. Never stamp new run
                -- counters onto old schedule states for the next reload.
                if
                    validation.spawned == math.min(expected, sample.bs)
                    and validation.killed == math.min(expected, sample.bk)
                then
                    local hero = UnitName("player")
                    if
                        type(cached) == "table"
                        and cached.entries == entries
                        and cached.sample == sample
                        and cached.hero == hero
                    then
                        scheduleCache = cached
                    else
                        scheduleCache = {
                            version = 1,
                            maximum = maximum,
                            expected = expected,
                            hero = hero,
                            entries = entries,
                            sample = sample,
                        }
                    end
                end
            end
            return entries
        end
        -- A cache never supplies phase, time, length or boss count. Wait for
        -- native data, including a raw clock sample rather than interpolation.
        if not sample then return nil end
        local cache = scheduleCache
        local saved = type(cache) == "table" and cache.sample or nil
        if
            type(cache) ~= "table"
            or cache.version ~= 1
            or cache.maximum ~= maximum
            or cache.expected ~= expected
            or cache.hero ~= UnitName("player")
            or type(saved) ~= "table"
            or not IsNumber(saved.t)
            or not IsNumber(saved.kills)
            or sample.t < saved.t
            or sample.kills < saved.kills
            or sample.bs ~= saved.bs
            or sample.bk ~= saved.bk
        then
            scheduleCache = nil
            return nil
        end
        entries = AcceptedSchedule(cache.entries, maximum, expected, true)
        if not entries then
            scheduleCache = nil
            return nil
        end
        cache.sample = sample
        return entries
    end

    local function InvalidateSchedule(sequence)
        scheduleCache = nil
        render.nativeValidation, render.replayValidation, render.sample = nil, nil, nil
        render.clockScheduleAt, render.clockNextAt = nil, nil
        scheduleBarrier = math.max(scheduleBarrier, sequence)
        run.hyperReflection.Clear()
    end

    local function UpdateMarkers(maximum, entries)
        for index, entry in ipairs(entries) do
            local at = entry.at
            local marker = markers[index]
            if not marker then
                marker = NewRunMarker(overlay)
                HookScript(marker, "OnShow", function() render.markerStatesDirty = true end)
                marker:SetScript("OnEnter", function() ShowMarkerTooltip(marker) end)
                marker:SetScript("OnLeave", function() HideMarkerTooltip(marker) end)
                T.RegisterTooltipIcon(marker)
                marker.check = T.CreateDefeatedMarkerCheck(marker, MARKER_SIZE)
                HideMarker(marker)
                markers[index] = marker
            end
            if marker.name ~= entry.name then
                marker.name = entry.name
                marker:EnableMouse(marker.name ~= nil)
                if GameTooltip and GameTooltip:IsOwned(marker) then ShowMarkerTooltip(marker) end
            end
            if markerStates[index] ~= entry.state then render.markerStatesDirty = true end
            markerStates[index] = entry.state
            local width = runBar.layoutWidth or BAR_WIDTH
            if marker.at ~= at or marker.maximum ~= maximum or marker.width ~= width then
                marker:ClearAllPoints()
                if at == maximum then
                    marker:SetPoint("RIGHT", runBar, "RIGHT", 0, 0)
                else
                    marker:SetPoint("CENTER", runBar, "LEFT", width * at / maximum, 0)
                end
                marker.at, marker.maximum, marker.width = at, maximum, width
            end
        end
        for index = table.getn(entries) + 1, table.getn(markers) do
            if markerStates[index] then render.markerStatesDirty = true end
            markerStates[index] = nil
            local marker = markers[index]
            HideMarker(marker)
            if marker:IsShown() or marker.check:IsShown() then render.markerStatesDirty = true end
        end
    end

    local function UpdateMarkerStates(atLimit)
        -- Reconcile pooled markers on schedule changes or when the pill reaches its limit.
        if render.markerStatesDirty or render.markerAtLimit ~= atLimit then
            local count, pending = 0, false
            local art = DFRL.display.BossIcon()
            render.bossIcon = art
            for index, marker in ipairs(markers) do
                local state = markerStates[index]
                if state == "raidPrelude" then
                    state = atLimit and "raidPreludeComplete" or "due"
                elseif atLimit then
                    state = nil
                end
                if state then
                    BindBossMarkerArt(marker, art)
                    if marker.state ~= state then
                        local size = state == "due" and MARKER_SIZE * 0.95 or MARKER_SIZE
                        T.StyleDefeatedMarker(marker.skull, marker.check, size, state == "dead")
                        marker.state = state
                    end
                    local highlight = state == "up" or state == "raidPreludeComplete"
                    local glowShown = ShowMarkerGlow(marker, highlight and not performanceMode)
                    if glowShown then
                        count = count + 1
                        render.activeMarkers[count] = marker
                    end
                    if not marker:IsShown() then
                        marker:Show()
                        if not marker:IsShown() then pending = true end
                    end
                else
                    HideMarker(marker)
                    if marker:IsShown() or marker.check:IsShown() then pending = true end
                end
            end
            for index = count + 1, render.activeMarkerCount do
                render.activeMarkers[index] = nil
            end
            table.setn(render.activeMarkers, count)
            render.activeMarkerCount = count
            render.markerStatesDirty, render.markerAtLimit = pending or nil, atLimit
        end
        if render.activeMarkerCount == 0 then return end
        -- Cosmetic time holds the glow's phase during a native pause.
        local pulse = 0.5 - 0.5 * math.cos(T.AnimationTime() * 2 * math.pi / ACTIVE_GLOW_PERIOD)
        local glowAlpha = ACTIVE_GLOW_MIN_ALPHA + (ACTIVE_GLOW_MAX_ALPHA - ACTIVE_GLOW_MIN_ALPHA) * pulse
        for _, marker in ipairs(render.activeMarkers) do
            if marker.glowAlpha ~= glowAlpha then
                marker.glow:SetAlpha(glowAlpha)
                marker.glowAlpha = glowAlpha
            end
        end
    end

    local function EncounterRows(phase)
        -- Same-VM retries retain AZS_UNITS and its old finite timestamp.
        -- A terminal/ready phase or retired publication cannot own new rows.
        if phase == "dead" or phase == "ready" or render.unitSequence <= render.unitBarrier then return nil end
        -- The API initializes its unit table to {} in each new Lua VM.
        -- Until an actual unit snapshot arrives after /reload, an empty
        -- getter result does not mean the native encounters disappeared.
        local stamp = AZS_UNITS_UPDATED
        if not IsNumber(stamp) then return nil end
        local bosses = Read("AZS_GetBosses")
        local showGuardians = DFRL.display.Get("guardiansInBossBar")
        local guardianGroup = render.detachedByKind.guardian
        if guardianGroup and DFRL.layout.IsHidden(guardianGroup.layoutKey) then showGuardians = false end
        local guardians = showGuardians and Read("AZS_GetGuardians") or nil
        -- The native "bosses" part includes guardians. Only awake guardians
        -- are fighting; the full list also includes sleeping lairs on the map.
        -- Boss-only mode does not depend on the excluded guardian list.
        if type(bosses) ~= "table" or (showGuardians and type(guardians) ~= "table") then return nil end
        local entries, seen = render.encounters or {}, render.encounterSeen or {}
        render.encounters, render.encounterSeen = entries, seen
        local elites
        local eliteGroup = render.detachedByKind.elite or bossGroup
        if DFRL.display.Get("elitesInBossBar") and not DFRL.layout.IsHidden(eliteGroup.layoutKey) then
            local roster = AZS_UNITS
            if T.EncounterRosterSize(roster, stamp) and T.ValidateEncounterEntries(roster, seen) then
                elites = roster
            end
        end
        -- A fresh candidate may fail validation after partially copying rows;
        -- the next retirement must clear those copies as well.
        render.encountersRetired = nil
        for key in pairs(seen) do
            seen[key] = nil
        end
        local used = 0
        local function Append(list, kind)
            for _, entry in ipairs(list) do
                if type(entry) ~= "table" then return false end
                -- Getter flags are booleans; also accept the native 1 form.
                -- Lua considers 0 truthy, so do not test awake by truthiness.
                local engaged = kind ~= "guardian" or entry.awake == true or entry.awake == 1
                if kind == "elite" then engaged = entry.kind == "elite" and entry.hp > 0 end
                if engaged then
                    if
                        not IsNumber(entry.id)
                        or entry.id ~= math.floor(entry.id)
                        or type(entry.name) ~= "string"
                        or entry.name == ""
                        or not IsNumber(entry.hp)
                        or not IsNumber(entry.hpm)
                        or entry.hpm <= 0
                    then
                        return false
                    end
                    local copy = entries[used + 1]
                    local key = copy and copy.id == entry.id and copy.kind == kind and copy.key
                    if not key then key = kind .. ":" .. tostring(entry.id) end
                    if seen[key] then return false end
                    seen[key] = true
                    used = used + 1
                    copy = copy or {}
                    copy.key, copy.id, copy.kind = key, entry.id, kind
                    copy.name, copy.hp, copy.maximum = entry.name, entry.hp, entry.hpm
                    entries[used] = copy
                end
            end
            return true
        end
        if
            not Append(bosses, "boss")
            or (showGuardians and not Append(guardians, "guardian"))
            or (elites and not Append(elites, "elite"))
        then
            return nil
        end
        for index = used + 1, table.getn(entries) do
            entries[index] = nil
        end
        table.setn(entries, used)
        return entries, seen
    end

    local function NewRow(group)
        local row = table.remove(spareRows)
        if row then return row end
        createdRows = createdRows + 1
        local frame, bar, name, rowOverlay, fill =
            Pill("DFRL_BossHealthPill" .. tostring(createdRows), "FillWhite", true)
        frame:SetParent(group)
        fill.BindViewport()
        T.SetFont(name, 12, "OUTLINE")
        name:SetWidth(BAR_WIDTH)
        name:SetHeight(14)
        local health = rowOverlay:CreateFontString(nil, "OVERLAY")
        health:SetPoint("CENTER", frame, "CENTER", 0, 0)
        health:SetHeight(14)
        T.StyleEncounterHealth(bar, health, fill)
        return {
            frame = frame,
            bar = bar,
            fill = fill,
            overlay = rowOverlay,
            name = name,
            health = health,
            debuffs = {},
        }
    end

    local function Permanent(effect) return effect.permanent == true or effect.permanent == 1 end

    local function DebuffRemaining(effect)
        if not Permanent(effect) and IsNumber(effect.remaining) then return effect.remaining end
    end

    local function DebuffTooltip(icon, opening)
        local effect = icon.effect
        if not GameTooltip or not effect or not GameTooltip:IsOwned(icon) then return end
        if not opening and not GameTooltip:IsVisible() then return end
        local permanent = Permanent(effect)
        local remaining = DebuffRemaining(effect)
        remaining = remaining and math.ceil(remaining) or nil
        local duration = not permanent
                and IsNumber(effect.duration)
                and effect.duration > 0
                and math.ceil(effect.duration)
            or nil
        local stacks = IsNumber(effect.stacks) and effect.stacks > 1 and math.floor(effect.stacks) or nil
        local name = type(effect.name) == "string" and effect.name ~= "" and effect.name or nil
        local dispel = type(effect.dispelType) == "string" and effect.dispelType ~= "" and effect.dispelType or nil
        local language, scale = DFRL.locale.code, GameTooltip:GetEffectiveScale()
        local cached = icon.tooltipCache
        if
            not opening
            and icon.tooltipDrawn
            and cached
            and cached.name == name
            and cached.stacks == stacks
            and cached.dispel == dispel
            and cached.permanent == permanent
            and cached.remaining == remaining
            and cached.duration == duration
            and cached.language == language
            and T.NearlyEqual(cached.scale, scale)
        then
            return
        end
        GameTooltip:SetText(name or DFRL.locale.Text("Debuff"), 1, 1, 1)
        if stacks then GameTooltip:AddLine(DFRL.locale.Text("Stacks: ") .. tostring(stacks), 1, 1, 1) end
        if dispel then GameTooltip:AddLine(DFRL.locale.Text(dispel), 0.65, 0.8, 1) end
        if permanent then
            GameTooltip:AddLine(DFRL.locale.Text("No expiration"), 1, 0.85, 0.4)
        elseif remaining then
            GameTooltip:AddLine(DFRL.locale.Text("Remaining: ") .. Clock(remaining), 1, 0.85, 0.4)
        else
            GameTooltip:AddLine(DFRL.locale.Text("Remaining time unavailable"), 0.7, 0.7, 0.7)
        end
        if duration then GameTooltip:AddLine(DFRL.locale.Text("Duration: ") .. Clock(duration), 0.8, 0.8, 0.8) end
        GameTooltip:Show()
        cached = cached or {}
        cached.name, cached.stacks, cached.dispel, cached.permanent = name, stacks, dispel, permanent
        cached.remaining, cached.duration, cached.language, cached.scale = remaining, duration, language, scale
        icon.tooltipCache, icon.tooltipDrawn = cached, GameTooltip:IsVisible() and true or nil
    end

    local function DebuffIcon(row, index)
        local icon = row.debuffs[index]
        if icon then
            if icon.columns ~= row.columns then
                icon:ClearAllPoints()
                icon:SetPoint(
                    "TOPLEFT",
                    row.frame,
                    "BOTTOMLEFT",
                    8 + math.mod(index - 1, row.columns) * (DEBUFF_SIZE + DEBUFF_GAP),
                    -DEBUFF_GAP - math.floor((index - 1) / row.columns) * (DEBUFF_SIZE + DEBUFF_GAP)
                )
                icon.columns = row.columns
            end
            return icon
        end
        icon = CreateFrame("Frame", nil, row.frame)
        icon:SetWidth(DEBUFF_SIZE)
        icon:SetHeight(DEBUFF_SIZE)
        icon:SetPoint(
            "TOPLEFT",
            row.frame,
            "BOTTOMLEFT",
            8 + math.mod(index - 1, row.columns) * (DEBUFF_SIZE + DEBUFF_GAP),
            -DEBUFF_GAP - math.floor((index - 1) / row.columns) * (DEBUFF_SIZE + DEBUFF_GAP)
        )
        icon.columns = row.columns
        icon:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" })
        icon:SetBackdropColor(0, 0, 0, 1)
        -- Reuse straight metal strips from the pill artwork, keeping squared
        -- corners instead of squeezing rounded end caps around a small icon.
        local top = Texture(icon, "BorderCenter", "OVERLAY", DEBUFF_SIZE, 2, 1, 7 / 32)
        top:SetTexCoord(0, 1, 5 / 32, 7 / 32)
        top:SetPoint("TOPLEFT", icon, "TOPLEFT", 0, 0)
        local bottom = Texture(icon, "BorderCenter", "OVERLAY", DEBUFF_SIZE, 2, 1, 26 / 32)
        bottom:SetTexCoord(0, 1, 24 / 32, 26 / 32)
        bottom:SetPoint("BOTTOMLEFT", icon, "BOTTOMLEFT", 0, 0)
        local left = Texture(icon, "BorderLeft", "OVERLAY", 2, DEBUFF_SIZE - 4, 7 / 64, 20 / 32)
        left:SetTexCoord(5 / 64, 7 / 64, 11 / 32, 20 / 32)
        left:SetPoint("TOPLEFT", icon, "TOPLEFT", 0, -2)
        local right = Texture(icon, "BorderRight", "OVERLAY", 2, DEBUFF_SIZE - 4, 30 / 64, 20 / 32)
        right:SetTexCoord(28 / 64, 30 / 64, 11 / 32, 20 / 32)
        right:SetPoint("TOPRIGHT", icon, "TOPRIGHT", 0, -2)
        icon.texture = icon:CreateTexture(nil, "ARTWORK")
        icon.texture:SetPoint("TOPLEFT", icon, "TOPLEFT", 2, -2)
        icon.texture:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", -2, 2)
        icon.texture:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        icon.count = icon:CreateFontString(nil, "OVERLAY")
        T.SetFont(icon.count, 10, "OUTLINE")
        icon.count:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, -1)
        icon.time = icon:CreateFontString(nil, "OVERLAY")
        T.SetFont(icon.time, 8, "OUTLINE")
        icon.time:SetPoint("TOP", icon, "TOP", 0, -1)
        icon:EnableMouse(true)
        icon:SetScript("OnEnter", function()
            if row.RefreshDebuffs then row.RefreshDebuffs(row) end
            if not GameTooltip or not icon:IsVisible() or not icon.effect then return end
            GameTooltip:SetOwner(icon, "ANCHOR_BOTTOMRIGHT")
            DebuffTooltip(icon, true)
        end)
        icon:SetScript("OnLeave", function()
            icon.tooltipDrawn = nil
            if GameTooltip and GameTooltip:IsOwned(icon) then GameTooltip:Hide() end
        end)
        T.RegisterTooltipIcon(icon, nil, "below")
        row.debuffs[index] = icon
        return icon
    end

    local function UpdateDebuffs(row, enabled)
        local count = 0
        local paint = row.group and row.group:IsVisible()
        if not paint then return row.debuffHeight or 0 end
        local getter = _G.AZS_GetDebuffs
        if enabled and row.kind ~= "elite" and row.debuffsFit ~= false and type(getter) == "function" then
            -- The getter owns timing and returns current effects for this exact
            -- spawn, including when no unit is targeted. Never advance a local clock.
            local ok, effects = pcall(getter, row.id)
            if ok and type(effects) == "table" then
                for _, effect in ipairs(effects) do
                    if type(effect) == "table" and type(effect.icon) == "string" and effect.icon ~= "" then
                        count = count + 1
                        if paint then
                            local icon = DebuffIcon(row, count)
                            -- Include partial painting in lifecycle cleanup if
                            -- a later native operation fails before this pass ends.
                            row.debuffCount = math.max(row.debuffCount or 0, count)
                            icon.effect = effect
                            if icon.iconPath ~= effect.icon then
                                local loaded = icon.texture:SetTexture(effect.icon)
                                local assigned = icon.texture:GetTexture()
                                icon.iconPath = T.TextureAssigned(loaded, assigned, effect.icon) and effect.icon or nil
                            end
                            local stacks = IsNumber(effect.stacks) and effect.stacks > 1 and math.floor(effect.stacks)
                                or nil
                            if icon.stackValue ~= stacks or icon.stackText == nil then
                                icon.stackValue, icon.stackText = stacks, stacks and tostring(stacks) or ""
                            end
                            T.SetTextIfChanged(icon.count, icon.stackText)
                            local remaining = DebuffRemaining(effect)
                            local minutes = remaining ~= nil and remaining >= 60
                            local value = remaining and math.ceil(minutes and remaining / 60 or remaining) or nil
                            if icon.timeValue ~= value or icon.timeMinutes ~= minutes or icon.timeText == nil then
                                local text = value and tostring(value) or ""
                                if minutes then text = text .. "m" end
                                icon.timeValue, icon.timeMinutes, icon.timeText = value, minutes, text
                            end
                            T.SetTextIfChanged(icon.time, icon.timeText)
                            if not icon:IsShown() then icon:Show() end
                            if GameTooltip and GameTooltip:IsOwned(icon) then DebuffTooltip(icon) end
                        end
                    end
                end
            end
        end
        if paint then
            for index = count + 1, row.debuffCount or 0 do
                HideDebuff(row.debuffs[index])
            end
            row.debuffCount = count
        end
        return math.ceil(count / row.columns) * (DEBUFF_SIZE + DEBUFF_GAP)
    end

    local function ReflowRows(group)
        local combined = group.combined
        local count = table.getn(group.rows)
        local groupWidth = group:GetWidth()
        local width = groupWidth / math.max(1, count)
        local offset, deepest = 0, 0
        for index, row in ipairs(group.rows) do
            local x = combined and ((index - 0.5) * width - groupWidth / 2) or 0
            if row.layoutOffset ~= offset or not T.NearlyEqual(row.layoutX, x) then
                row.frame:ClearAllPoints()
                row.frame:SetPoint("TOP", group, "TOP", x, -16 - offset)
                row.layoutOffset, row.layoutX = offset, x
            end
            if combined then
                deepest = math.max(deepest, row.debuffHeight or 0)
            else
                offset = offset + ROW_HEIGHT + (row.debuffHeight or 0)
            end
        end
        local height = combined and (ROW_HEIGHT - 1 + deepest)
            or (offset - 1 + math.max(0, group.capacity - count) * ROW_HEIGHT)
        height = math.max(47, height)
        if not T.NearlyEqual(group:GetHeight(), height) then
            group:SetHeight(height)
            DFRL.layout.Place(group.layoutKey, group)
        end
    end

    local function RefreshDebuffHover(row)
        local phase = Read("AZS_GetPhase")
        local enabled = PHASES[phase] and phase ~= "ready" and phase ~= "dead" and DFRL.display.Get("bossDebuffs")
        local height = UpdateDebuffs(row, enabled)
        if row.debuffHeight ~= height then
            row.debuffHeight = height
            ReflowRows(row.group)
        end
    end

    local function UpdateDebuffRows(group, phase, reflow)
        if not group:IsVisible() then return end
        local enabled = phase ~= "ready" and phase ~= "dead" and DFRL.display.Get("bossDebuffs")
        for _, row in ipairs(group.rows) do
            row.RefreshDebuffs = RefreshDebuffHover
            local height = UpdateDebuffs(row, enabled)
            if row.debuffHeight ~= height then reflow = true end
            row.debuffHeight = height
        end
        if reflow or group.rowsDirty then
            if group:IsVisible() then
                ReflowRows(group)
                group.rowsDirty = nil
            else
                group.rowsDirty = true
            end
        end
    end

    local function PlanEncounterGroup(group, entries)
        local count = table.getn(entries)
        local combined = group == bossGroup and DFRL.display.Get("bossCombineBars")
        local capacity = group == bossGroup and not combined and DFRL.display.Get("bossRows") or 0
        group.combined, group.capacity, group.count = combined, capacity, count
        group.offset = math.min(group.offset or 0, math.max(0, count - (capacity > 0 and capacity or count)))
        local first = group.offset + 1
        local last = capacity > 0 and math.min(count, group.offset + capacity) or count
        group.first, group.last = first, last
        group.visibleRows = math.max(0, last - first + 1)
        local shown = count > 0
        if group.hasRows ~= shown then
            group.hasRows = shown
            if shown then
                group:Show()
            else
                group:Hide()
            end
        end
        group.paint = shown and group:IsVisible()
        group.presentationDirty = shown and not group.paint or nil
        if not group.paint then
            if not shown then
                for index in ipairs(group.rows) do
                    group.rows[index] = nil
                end
                table.setn(group.rows, 0)
            end
            return
        end
        local order = group.rows
        local changed = not group.visibleKeys or group.visibleRows ~= table.getn(order)
        if not changed then
            for index = first, last do
                local row = order[index - first + 1]
                if not row or row.key ~= entries[index].key then
                    changed = true
                    break
                end
            end
        end
        if changed then
            local visible = group.visibleKeys or {}
            group.visibleKeys = visible
            for key in pairs(visible) do
                visible[key] = nil
            end
            for index = first, last do
                visible[entries[index].key] = true
            end
        end
    end

    local function PaintEncounterGroup(group, entries, phase)
        local rowOrder, first, combined = group.rows, group.first, group.combined
        local showCurrent = DFRL.display.Get("bossShowCurrentHealth")
        local showMaximum = DFRL.display.Get("bossShowMaximumHealth")
        local showPercentage = DFRL.display.Get("bossShowHealthPercentage")
        local shortenHealth = DFRL.display.Get("bossShortHealth")
        local reflow = group.visibleRows ~= table.getn(rowOrder)
        local width = group:GetWidth() / (combined and math.max(1, group.visibleRows) or 1)
        local textWidth = width - 2 * math.min(8, width / 4)
        local columns = math.max(1, math.floor((width - 16 + DEBUFF_GAP) / (DEBUFF_SIZE + DEBUFF_GAP)))
        for sourceIndex = first, group.last do
            local entry = entries[sourceIndex]
            local index = sourceIndex - first + 1
            local row = activeRows[entry.key]
            if not row then
                row = NewRow(group)
                activeRows[entry.key] = row
                reflow = true
            end
            if row.group ~= group then
                if row.group then
                    render.bossLoss:Clear(row)
                    ClearDebuffs(row)
                end
                if row.frame:GetParent() ~= group then
                    row.frame:SetParent(group)
                    row.fill.BindViewport()
                end
                row.group, row.layoutX, row.layoutOffset = group, nil, nil
                reflow = true
            end
            row.key = entry.key
            row.id, row.kind = entry.id, entry.kind
            local rowWidth = row.frame:GetWidth()
            if not T.NearlyEqual(rowWidth, width) then
                row.frame:SetWidth(width)
                rowWidth = row.frame:GetWidth()
                reflow = true
            end
            if row.frame.paintedOuterWidth ~= rowWidth then row.frame.RefreshWidth(rowWidth) end
            row.debuffsFit = textWidth >= DEBUFF_SIZE
            if not T.NearlyEqual(row.name:GetWidth(), textWidth) then row.name:SetWidth(textWidth) end
            if not T.NearlyEqual(row.health:GetWidth(), textWidth) then row.health:SetWidth(textWidth) end
            if row.columns ~= columns then
                row.columns, reflow = columns, true
            end
            local value = math.min(1, entry.hp / entry.maximum)
            if row.value ~= value then row.bar:SetValue(value) end
            row.fill.SetFraction(value)
            row.value = value
            local color = render.bossColors and render.bossColors[entry.kind]
            if row.color ~= color then
                local tint = color or T.EncounterHealthStyle
                row.fill.SetColor(tint.red, tint.green, tint.blue, 1)
                row.color = color
            end
            T.SetTextIfChanged(row.name, entry.name)
            T.SetEncounterHealthText(
                row.health,
                entry.hp,
                entry.maximum,
                showCurrent,
                showMaximum,
                shortenHealth,
                showPercentage
            )
            if not row.frame:IsShown() then row.frame:Show() end
            render.bossLoss:Observe(row, value, entry.maximum, entry.key, entry.name)
            if rowOrder[index] ~= row then reflow = true end
            rowOrder[index] = row
        end
        for index = group.visibleRows + 1, table.getn(rowOrder) do
            rowOrder[index] = nil
        end
        table.setn(rowOrder, group.visibleRows)
        UpdateDebuffRows(group, phase, reflow)
    end

    local function UpdateRows(phase)
        if not render.customBosses then
            Restore("bosses")
            return
        end
        local entries, seen = EncounterRows(phase)
        if not entries then
            if not render.encountersRetired then ClearRows() end
            Restore("bosses")
            return
        end
        local detached, groups = render.detachedByKind, render.encounterGroups
        local attached = entries
        if detached.guardian or detached.elite then
            for _, group in ipairs(groups) do
                group.entryCount = 0
            end
            for _, entry in ipairs(entries) do
                local group = detached[entry.kind] or bossGroup
                group.entryCount = group.entryCount + 1
                group.entries[group.entryCount] = entry
            end
            attached = bossGroup.entries
        else
            for _, group in ipairs(groups) do
                group.entryCount = 0
            end
        end
        for _, group in ipairs(groups) do
            for index = group.entryCount + 1, table.getn(group.entries) do
                group.entries[index] = nil
            end
            table.setn(group.entries, group.entryCount)
            PlanEncounterGroup(group, group == bossGroup and attached or group.entries)
        end
        for key, row in pairs(activeRows) do
            local target = detached[row.kind] or bossGroup
            if
                not seen[key]
                or (target.paint and not target.visibleKeys[key])
                or (not target.paint and target ~= row.group)
            then
                Retire(row)
                activeRows[key] = nil
            end
        end
        for _, group in ipairs(groups) do
            if group.paint then PaintEncounterGroup(group, group == bossGroup and attached or group.entries, phase) end
        end
        if not TakeOver("bosses") then
            ClearRows()
            Restore("bosses")
        end
    end

    function bossGroup.ScrollRows(direction)
        if DFRL.display.Get("bossCombineBars") then return end
        local capacity = DFRL.display.Get("bossRows")
        if capacity <= 0 then return end
        local offset = math.max(
            0,
            math.min(
                math.max(0, (bossGroup.count or 0) - capacity),
                (bossGroup.offset or 0) - (tonumber(direction) or 0)
            )
        )
        if bossGroup.offset ~= offset then
            bossGroup.offset, refreshRows, render.readPending = offset, true, true
        end
    end
    bossGroup:EnableMouseWheel(true)
    bossGroup:SetScript("OnMouseWheel", function() bossGroup.ScrollRows(arg1) end)

    function render.RefreshBossColors()
        if DFRL.display.Get("bossBarColorMode") ~= "custom" then
            render.bossColors = nil
            return
        end
        local colors = render.bossColors or {}
        local selected = {
            boss = DFRL.display.Get("bossBarBossColor"),
            guardian = DFRL.display.Get("bossBarGuardianColor"),
            elite = DFRL.display.Get("bossBarEliteColor"),
        }
        for kind, hex in pairs(selected) do
            if not colors[kind] or colors[kind].hex ~= hex then
                local red, green, blue = DFRL.display.ColorRGB(hex)
                colors[kind] = { hex = hex, red = red, green = green, blue = blue }
            end
        end
        render.bossColors = colors
    end
    render.RefreshBossColors()

    DFRL.display.Listen(function()
        render.RefreshBossColors()
        if render.bossIcon ~= DFRL.display.BossIcon() then render.markerStatesDirty = true end
        local performance = DFRL.display.Get("performanceMode")
        if performanceMode ~= performance then
            performanceMode = performance
            render.bossLoss:ClearAll(activeRows)
            render.tallyCountersAt, render.tallyCounterWait = nil, nil
            HideRunFlow()
            if performance then
                run.heroicLevel:HideRim()
                SetGoldHighlight(false)
                for _, marker in ipairs(markers) do
                    ShowMarkerGlow(marker, false)
                end
            end
            render.markerStatesDirty = true
            if run:IsVisible() and render.runMaximum then SetRunAppearance(render.runHeroic, runEffects.endless) end
        end
        SyncReplacements()
        render.RefreshEncounterGroups()
        run.affixes:SyncAttachment()
        UpdateDisplayLabels()
        RefreshDisplayTimerFont()
        refreshRows = true
        local combined = DFRL.display.Get("bossCombineBars")
        local capacity = DFRL.display.Get("bossRows")
        if render.bossCapacity ~= capacity or render.bossCombined ~= combined then
            render.bossCapacity, render.bossCombined, bossGroup.offset = capacity, combined, 0
            -- Keep the shared edit outline useful without painting hidden rows.
            local slots = combined and 1 or (capacity > 0 and capacity or bossGroup.count or 0)
            local height = math.max(47, slots * ROW_HEIGHT - 1)
            if not T.NearlyEqual(bossGroup:GetHeight(), height) then
                bossGroup:SetHeight(height)
                DFRL.layout.Place("bossBars", bossGroup)
            end
        end
        -- Clearing is immediate even outside a run; valid encounters will reflow
        -- on the next native HUD update without affecting clock takeover.
        for _, row in pairs(activeRows) do
            ClearDebuffs(row)
        end
        for _, group in ipairs(render.encounterGroups) do
            group.rowsDirty = true
        end
    end)

    -- Keep boundary and clock work in separate closures. Lua 5.0 permits only
    -- 32 captured locals per closure; the combined HUD update exceeded that
    -- limit and prevented this entire module from compiling on the new client.
    local function UpdateRunBoundary(phase)
        local nativeTime = type(AZS_RUN) == "table" and AZS_RUN.t or nil
        local zoneBoundary = zoneSequence
        if zoneBoundary then
            render.tallyCountersAt, render.tallyCounterWait = nil, nil
            InvalidateSchedule(zoneBoundary)
            RetireEncounters(zoneBoundary)
            zoneSequence = nil
            zoneRunPending = zoneBoundary
            previousPhase, previousNativeTime = nil, nil
        end
        -- Zone, schedule and run prefixes can land in different frames. Do not
        -- mistake the first new clock sample for another boundary and reject
        -- a schedule already received after AZSZONE.
        if zoneRunPending and runSequence > zoneRunPending then
            render.tallyCountersAt, render.tallyCounterWait = nil, nil
            zoneRunPending = nil
            render.clockScheduleAt, render.clockNextAt = nil, nil
        end
        if
            not zoneRunPending
            and (
                (phase == "ready" and (scheduleCache or (previousPhase and previousPhase ~= "ready")))
                or (previousNativeTime and IsNumber(nativeTime) and nativeTime < previousNativeTime)
            )
        then
            render.tallyCountersAt, render.tallyCounterWait = nil, nil
            InvalidateSchedule(runSequence)
            RetireEncounters(runSequence)
            run.affixes:Clear(true)
            run.heroicLevel:Clear()
        end
        -- Death is the native run phase, not temporary co-op downed health.
        -- Reject late inactive-run units, but preserve publications after a new
        -- zone while its matching run packet has yet to replace the old phase.
        if not zoneRunPending and (phase == "dead" or phase == "ready") then RetireEncounters(packetSequence) end
        if not zoneRunPending then
            previousPhase = phase
            if IsNumber(nativeTime) then previousNativeTime = nativeTime end
        end
    end

    local function UpdateClock(phase)
        if not render.customClock then
            Restore("clock")
            return
        end
        local now = render.clockNow
        local phaseChanged = render.clockPhase ~= phase
        local showing = render.clockHidden and run:IsVisible()
        local zonePacket = type(AZS_ZONE) == "table" and AZS_ZONE or nil
        local zone = zonePacket and zonePacket.zone
        local raid = zone == "onyxia" or nil
        if
            (raid or render.clockRaid)
            and (
                zoneRunPending
                or (
                    raid
                    and (
                        zonePacket == render.retiredRaidZone
                        or not IsNumber(AZS_ZONE_UPDATED)
                        or not IsNumber(AZS_RUN_UPDATED)
                        or (phase ~= "playing" and phase ~= "paused" and phase ~= "choosing")
                    )
                )
            )
        then
            if render.runShown then ReleaseClock() end
            return
        end
        local zoneChanged = previousZone ~= zone
        if zoneChanged then
            ClearRows()
            refreshRows = true
        end
        previousZone = zone

        -- AZSRUN also carries schedule continuity fields. Ordinary clock and
        -- counter publications leave the accepted schedule alone.
        local runPublished = render.clockRunSequence ~= runSequence
        local state = runPublished and type(AZS_RUN) == "table" and AZS_RUN or nil
        local scheduleChanged
        if state then
            scheduleChanged = render.clockFin ~= state.fin
                or render.clockBossCount ~= state.bt
                or render.clockSpawned ~= state.bs
                or render.clockKilled ~= state.bk
            render.clockFin, render.clockBossCount = state.fin, state.bt
            render.clockSpawned, render.clockKilled = state.bs, state.bk
        end
        render.clockRunSequence = runSequence
        local previousMaximum = render.clockMaximum
        if
            phaseChanged
            or zoneChanged
            or raid ~= render.clockRaid
            or showing
            or scheduleChanged
            or now >= (render.clockScheduleAt or 0)
        then
            -- The raid's native prelude length is separate from the zone's final-boss time.
            local maximum = raid and 300 or RunLength()
            render.clockMaximum = maximum
            if raid then
                render.raidPreludeMarkers = render.raidPreludeMarkers or { { at = maximum, state = "raidPrelude" } }
                render.clockMarkers = render.raidPreludeMarkers
            else
                render.clockMarkers = maximum and ScheduleMarkers(maximum, phase) or nil
            end
            render.clockScheduleAt = now + 1
        end
        render.clockPhase, render.clockRaid = phase, raid
        local maximum, entries = render.clockMaximum, render.clockMarkers
        local seconds = render.clockSeconds
        local publishedSecond = state and IsNumber(state.t) and (not seconds or state.t >= math.floor(seconds) + 1)
        local timeDue = phaseChanged
            or zoneChanged
            or showing
            or publishedSecond
            or maximum ~= previousMaximum
            or now >= (render.clockNextAt or 0)
        if timeDue then
            seconds = Read("AZS_GetRunTime")
            if not IsNumber(seconds) then seconds = nil end
            local wait = 1
            if seconds then
                if previousTime and seconds < previousTime and not zoneChanged then
                    ClearRows()
                    refreshRows = true
                end
                previousTime = seconds
                if phase == "playing" then
                    wait = math.floor(seconds) + 1 - seconds
                    -- The exact native limit can fall between displayed seconds.
                    if maximum and seconds < maximum then wait = math.min(wait, maximum - seconds) end
                end
            end
            -- UI time schedules the next read. Every displayed value still
            -- comes from the native pause-aware clock or countdown.
            render.clockNextAt, render.clockSeconds = now + wait, seconds
        end
        if IsNumber(seconds) and maximum then
            timerText:SetActive(true)
            local starting = not render.runShown
            if starting then
                render.runShown = true
                run:Show()
            end
            if
                timerText.separate
                and not DFRL.layout.IsHidden("runTimerText")
                and UIParent:IsVisible()
                and not run:IsVisible()
            then
                if timeDue or runPublished or starting or refreshRows then
                    UpdateClockCaptions(seconds, maximum, not zoneRunPending, refreshRows or starting, raid)
                end
            end
            if run:IsVisible() then
                if starting or showing or run.widthDirty then
                    local width = run:GetWidth()
                    if IsNumber(width) and width > 0 then
                        run.widthDirty = nil
                        run.RefreshWidth(width)
                    else
                        run.widthDirty = true
                    end
                end
                if render.runMaximum ~= maximum then runBar:SetMinMaxValues(0, maximum) end
                local atLimit = seconds >= maximum
                if timeDue or runPublished or starting then
                    local mode =
                        UpdateClockCaptions(seconds, maximum, not zoneRunPending, refreshRows or starting, raid)
                    render.runEndless = mode == "Endless"
                elseif refreshRows then
                    -- Retry metrics and effective scale on the shared UI pass.
                    RefreshTimerCaptions()
                end
                local endless = render.runEndless or (raid and atLimit) == true
                -- Two-second native steps avoid per-frame fill/crop rewrites.
                local value = (endless or atLimit) and maximum or math.floor(seconds / 2) * 2
                local previousValue = render.runValue
                local progressAdvanced = not atLimit
                    and not endless
                    and render.runMaximum == maximum
                    and previousValue
                    and previousValue > 0
                    and previousValue < value
                if render.runValue ~= value then runBar:SetValue(value) end
                render.runMaximum, render.runValue = maximum, value
                -- Missing schedule replay affects only spawn markers, never a clock
                -- whose native elapsed time and duration have already recovered.
                local markerWidth = runBar.layoutWidth or BAR_WIDTH
                local markerInputsChanged = starting
                    or render.clockHidden
                    or render.markerEntries ~= entries
                    or render.markerMaximum ~= maximum
                    or render.markerWidth ~= markerWidth
                if refreshRows or markerInputsChanged then
                    render.runHeroic = run.affixes:HeroicLevel(not zoneRunPending)
                    run.heroicLevel:Update(render.runHeroic, maximum, markerWidth)
                end
                if markerInputsChanged then
                    UpdateMarkers(maximum, entries or render.emptySchedule)
                    render.markerEntries, render.markerMaximum, render.markerWidth = entries, maximum, markerWidth
                end
                SetRunAppearance(render.runHeroic, endless)
                run.heroicLevel:AnimateRim()
                UpdateRunFlow(value, maximum, progressAdvanced)
                -- The 0.143.0 native writers halve the final deadline before
                -- publishing it. Require the current AZSRUN to agree with the clock.
                local hyper = (maximum == 480 or maximum == 540 or maximum == 600)
                    and (phase == "playing" or phase == "choosing" or phase == "paused")
                    and not zoneRunPending
                    and runSequence > (render.hyperWorldBarrier or -1)
                    and type(AZS_RUN) == "table"
                    and AZS_RUN.fin == maximum
                    and IsNumber(AZS_RUN_UPDATED)
                run.hyperReflection.Update(hyper, run.paintedWidth, performanceMode, now)
                UpdateMarkerStates(atLimit)
                render.clockHidden = nil
            else
                render.clockHidden = true
            end
            run.affixes:Update(not zoneRunPending, refreshRows)
            if raid then
                Restore("clock")
            elseif not TakeOver("clock") then
                ReleaseClock(true)
            end
        else
            ReleaseClock(true)
        end
    end

    local function Update(tallyDue)
        if not inWorld then
            ReleaseHUD()
            return
        end
        -- Out-of-run tables can retain the previous run. Phase must be read
        -- first; no old table values or invented clocks may stand in for it.
        local phase = Read("AZS_GetPhase")
        if not PHASES[phase] then
            if phase ~= nil then InvalidateSchedule(packetSequence) end
            if previousPhase then RetireEncounters(packetSequence) end
            ReleaseHUD()
            return
        end
        render.hudReleased = false
        UpdateRunBoundary(phase)
        if refreshRows or run:IsVisible() then UpdateClock(phase) end
        for _, group in ipairs(render.encounterGroups) do
            if group:IsVisible() and (group.presentationDirty or group.widthDirty) then
                refreshRows, group.widthDirty = true, nil
            end
        end
        if refreshRows then
            refreshRows = false
            UpdateTally()
            UpdateRows(phase)
        elseif tallyPresentationDirty then
            UpdateTally()
        elseif tallyDue then
            UpdateTally(true)
        end
        render.bossLoss:Update()
    end

    if type(_G.ReloadUI) == "function" then
        local reloadUI = _G.ReloadUI
        _G.ReloadUI = function()
            -- Refresh from native data before the client saves addon variables.
            -- Repeated reloads can hand off an accepted cached schedule too.
            refreshRows = true
            render.clockScheduleAt, render.clockNextAt = nil, nil
            local ok = pcall(Update)
            local phase = render.customClock and Read("AZS_GetPhase") or nil
            local maximum = render.customClock and RunLength() or nil
            local expected = render.customClock and ExpectedBosses() or nil
            local sample = maximum and expected and ScheduleSample(maximum, expected) or nil
            _G.SurvivorsDragonUiBossSchedule = nil
            if
                ok
                and inWorld
                and PHASES[phase]
                and phase ~= "ready"
                and IsNumber(Read("AZS_GetRunTime"))
                and sample
            then
                _G.SurvivorsDragonUiBossSchedule = scheduleCache
            end
            reloading = true
            render.bossLoss:ClearAll(activeRows)
            run.affixes:Clear(true)
            run.heroicLevel:Clear()
            run.hyperReflection.Clear()
            return reloadUI()
        end
    end

    local reader = CreateFrame("Frame", "DFRL_NativeHUDReader", UIParent)
    reader:RegisterEvent("CHAT_MSG_ADDON")
    reader:RegisterEvent("PLAYER_ENTERING_WORLD")
    reader:RegisterEvent("PLAYER_LEAVING_WORLD")
    reader:RegisterEvent("PLAYER_LOGOUT")
    reader:RegisterEvent("CVAR_UPDATE")
    reader:SetScript("OnEvent", function()
        if event == "PLAYER_LEAVING_WORLD" or event == "PLAYER_LOGOUT" then
            if not reloading then
                InvalidateSchedule(packetSequence)
                _G.SurvivorsDragonUiBossSchedule = nil
            end
            inWorld = false
            render.retiredRaidZone = AZS_ZONE
            render.hyperWorldBarrier = runSequence
            RetireEncounters(packetSequence)
            ReleaseHUD()
            return
        end
        if event == "PLAYER_ENTERING_WORLD" then
            inWorld = true
            -- Native preferences can be reloaded independently of addon drafts.
            if not render.customClock then nativeParts.clock.SetRestorePreference(true) end
            if not render.customBosses then nativeParts.bosses.SetRestorePreference(true) end
            refreshRows = true
        elseif event == "CVAR_UPDATE" then
            if type(arg1) ~= "string" then return end
            for _, owner in pairs(nativeParts) do
                if owner.IsApplying() then return end
            end
            local name = string.lower(arg1)
            if name == "hudclock" and not render.customClock then
                nativeParts.clock.SetRestorePreference(true)
            elseif name == "hudbosses" and not render.customBosses then
                nativeParts.bosses.SetRestorePreference(true)
            else
                return
            end
            refreshRows, render.readPending = true, true
            return
        elseif event == "CHAT_MSG_ADDON" then
            if arg1 == "AZSDEBUFFS" then
                refreshRows, render.readPending = true, true
                return
            end
            if arg1 ~= "AZSZONE" and arg1 ~= "AZSRUN" and arg1 ~= "AZSBOSSES" and arg1 ~= "AZSUNITS" then return end
            packetSequence = packetSequence + 1
            if arg1 == "AZSZONE" then
                zoneSequence = packetSequence
                run.affixes:ZoneChanged()
                run.heroicLevel:Clear()
                run.hyperReflection.Clear()
                HideRunFlow()
                render.runHeroic, render.runEndless = nil, nil
                ClearClockCaptions()
            elseif arg1 == "AZSRUN" then
                runSequence = packetSequence
            elseif arg1 == "AZSBOSSES" then
                scheduleSequence = packetSequence
                render.clockScheduleAt = nil
            elseif arg1 == "AZSUNITS" then
                render.unitSequence = packetSequence
            end
            refreshRows, render.readPending = true, true
            -- The native parser may run after this handler. Read all prefixes
            -- on the next frame so cache decisions see their parsed values.
            return
        end
        Update()
    end)
    reader:SetScript("OnUpdate", function()
        -- Visible groups retain frame-cadence phase/boundary detection. Debuffs
        -- use native timing at ten Hz, deferred publications and immediate hover.
        local elapsed = tonumber(arg1) or 0
        render.clockNow = render.clockNow + elapsed
        pollAge = pollAge + elapsed
        local tallyDue = AdvanceTallyCounters(elapsed)
        if
            not tallyDue
            and not run:IsVisible()
            and not render.HasVisibleEncounterGroup()
            and not render.readPending
            and pollAge < 0.1
        then
            return
        end
        render.readPending = false
        if pollAge >= 0.1 then
            pollAge = 0
            refreshRows = true
        end
        Update(tallyDue)
    end)
    SyncReplacements()
    render.RefreshEncounterGroups()
    Update()
end)
