--[[
    Azeroth Creature Compendium - CompendiumWindow.lua
    Authentic Classic 1.15 Bronze/Copper Two-Pane Pokédex Window:
    - Left Pane: Searchable & sortable Zone and Creature registry tree with creature levels
    - Right Pane: Creature Pokédex Card with interactive 3D model,
      metadata, and dedicated [Loot Table], [Combat & Abilities], and [Professions] tabs!
    - Draggable Minimap Button with dynamic HUD scaling.
]]

local _, addon = ...

-- State tracking
addon.zoneExpanded = {}
addon.selectedTab = "LOOT" -- "LOOT", "COMBAT", or "PROFESSIONS"
addon.searchText = ""

local ROW_HEIGHT = 24
local NUM_LEFT_ROWS = 18
local NUM_RIGHT_ROWS = 8
local RIGHT_ROW_HEIGHT = 28

local function ApplySmallButtonFont(btn)
    if not btn then return end
    if GameFontNormalSmall then
        btn:SetNormalFontObject(GameFontNormalSmall)
    end
    if GameFontHighlightSmall then
        btn:SetHighlightFontObject(GameFontHighlightSmall)
    end
    if GameFontDisableSmall then
        btn:SetDisabledFontObject(GameFontDisableSmall)
    end
    local fs = btn:GetFontString()
    if fs and GameFontNormalSmall then
        fs:SetFontObject(GameFontNormalSmall)
    end
end

local function PlayTabSound()
    if PlaySound and SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_TAB then
        PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
    end
end

local function GetBrowserSortState()
    local s = addon.db and addon.db.settings
    local sortBy = (s and s.browserSortBy) or addon.browserSortBy or "ZONE"
    if sortBy ~= "ZONE" and sortBy ~= "LEVEL" and sortBy ~= "KILLS" then
        sortBy = "ZONE"
    end
    local sortAsc
    if s and s.browserSortAsc ~= nil then
        sortAsc = s.browserSortAsc and true or false
    elseif addon.browserSortAsc ~= nil then
        sortAsc = addon.browserSortAsc and true or false
    else
        sortAsc = true
    end
    return sortBy, sortAsc
end

local function SetBrowserSortState(mode)
    if mode ~= "ZONE" and mode ~= "LEVEL" and mode ~= "KILLS" then
        mode = "ZONE"
    end
    local currentMode, currentAsc = GetBrowserSortState()
    local newAsc
    if currentMode == mode then
        newAsc = not currentAsc
    elseif mode == "KILLS" then
        newAsc = false -- Highest kill count first by default
    else
        newAsc = true  -- A-Z for Zone, lowest-to-highest for Level
    end

    addon.browserSortBy = mode
    addon.browserSortAsc = newAsc
    if addon.db and addon.db.settings then
        addon.db.settings.browserSortBy = mode
        addon.db.settings.browserSortAsc = newAsc
    end
end

local function GetMobSortLevels(mob)
    if not mob then return nil, nil end
    local minLvl = addon:SafeNumber(mob.minLevel, nil)
    local maxLvl = addon:SafeNumber(mob.maxLevel, nil)
    if not minLvl or minLvl <= 0 then
        minLvl = nil
    end
    if not maxLvl or maxLvl <= 0 then
        maxLvl = minLvl
    end
    if not minLvl and maxLvl then
        minLvl = maxLvl
    end
    return minLvl, maxLvl
end

local function FormatMobLevelPrefix(mob)
    local minLvl, maxLvl = GetMobSortLevels(mob)
    if minLvl then
        if maxLvl and maxLvl > minLvl then
            return string.format("|cffb0b0b0[%d-%d]|r ", minLvl, maxLvl)
        end
        return string.format("|cffb0b0b0[%d]|r ", minLvl)
    end
    if mob and mob.classification == "worldboss" then
        return "|cffff2020[??]|r "
    end
    return "|cff888888[??]|r "
end

local function GetMobTotalLoots(mob)
    if not mob then return 0 end
    local loots = (mob.loot and mob.loot.totalLoots) or mob.totalLoots or 0
    return addon:SafeNumber(loots, 0) or 0
end

local function CompareMobsAlphabetical(a, b)
    local aName = string.lower((a and a.name) or "")
    local bName = string.lower((b and b.name) or "")
    if aName ~= bName then
        return aName < bName
    end
    return (addon:SafeNumber(a and a.npcID, 0) or 0) < (addon:SafeNumber(b and b.npcID, 0) or 0)
end

-------------------------------------------------------------------------------
-- 1. Main Pokédex Browser Window
-------------------------------------------------------------------------------
function addon:UpdateSortButtons()
    if not self.sortButtons then return end
    local activeMode, activeAsc = GetBrowserSortState()
    local arrow = activeAsc and "^" or "v"
    for _, btn in ipairs(self.sortButtons) do
        local cfg = btn.sortCfg
        if cfg.mode == activeMode then
            btn:SetText(string.format("|cffffd100%s %s|r", cfg.label, arrow))
        else
            btn:SetText(string.format("|cffffffff%s|r", cfg.label))
        end
    end
end

function addon:CreateCompendiumWindow()
    if self.browserWindow then return self.browserWindow end

    local frame = CreateFrame("Frame", "AzerothCompendiumFrame", UIParent, "ButtonFrameTemplate")
    frame:SetSize(800, 560)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
    frame:SetFrameStrata("HIGH")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()

    tinsert(UISpecialFrames, "AzerothCompendiumFrame")

    -- Window Title
    if frame.SetTitle then
        frame:SetTitle("|cff00ff96Azeroth Creature Compendium|r")
    else
        local title = frame.TitleText or _G[frame:GetName() .. "TitleText"]
        if title then
            title:SetText("|cff00ff96Azeroth Creature Compendium|r")
        end
    end

    -- Window Portrait: Golden Tome
    if frame.SetPortraitToAsset then
        frame:SetPortraitToAsset("Interface\\Icons\\INV_Misc_Book_09")
    elseif SetPortraitToTexture and frame.portrait then
        SetPortraitToTexture(frame.portrait, "Interface\\Icons\\INV_Misc_Book_09")
    end

    -- Search Box
    local searchBox = CreateFrame("EditBox", "AzerothCompendiumSearchBox", frame, "SearchBoxTemplate")
    searchBox:SetPoint("TOPLEFT", frame, "TOPLEFT", 64, -28)
    searchBox:SetSize(210, 22)
    searchBox:SetAutoFocus(false)
    searchBox:SetFontObject("GameFontHighlightSmall")
    searchBox.Instructions:SetText("Search zone, mob, spell, item...")
    searchBox:SetScript("OnTextChanged", function(editBox)
        SearchBoxTemplate_OnTextChanged(editBox)
        addon.searchText = string.lower(strtrim(editBox:GetText() or ""))
        addon:RefreshTreeList()
    end)
    self.searchBox = searchBox

    -- Top Summary Counter
    local summaryText = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    summaryText:SetPoint("LEFT", searchBox, "RIGHT", 14, 0)
    summaryText:SetTextColor(0.78, 0.63, 0.42, 1) -- Warm bronze
    summaryText:SetText("0 zones | 0 creatures discovered")
    self.summaryText = summaryText

    -- "Expand All" / "Collapse All" Button
    local toggleAllBtn = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    toggleAllBtn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -36, -28)
    toggleAllBtn:SetSize(100, 22)
    toggleAllBtn:SetText("|cffffd100Collapse All|r")
    toggleAllBtn:SetScript("OnClick", function(btn)
        if btn:GetText() == "|cffffd100Collapse All|r" or btn:GetText() == "Collapse All" then
            addon.zoneExpanded = {}
            btn:SetText("|cffffd100Expand All|r")
        else
            for mapID in pairs(addon.db.zones or {}) do
                addon.zoneExpanded[mapID] = true
            end
            btn:SetText("|cffffd100Collapse All|r")
        end
        addon:RefreshTreeList()
    end)
    self.toggleAllBtn = toggleAllBtn

    ---------------------------------------------------------------------------
    -- LEFT PANE: Creature Registry List (Width ~284px)
    ---------------------------------------------------------------------------
    local leftInset = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
    leftInset:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -56)
    leftInset:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 12, 14)
    leftInset:SetWidth(284)

    -- Compact Sort Bar (Taint-Free Native Buttons)
    local sortLabel = leftInset:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    sortLabel:SetPoint("TOPLEFT", leftInset, "TOPLEFT", 8, -10)
    sortLabel:SetTextColor(0.78, 0.63, 0.42, 1)
    sortLabel:SetText("Sort:")

    local sortButtons = {}
    local sortConfigs = {
        { mode = "ZONE",  label = "Zone",  width = 72, ascDesc = "A to Z",       descDesc = "Z to A",        scope = "zones alphabetically" },
        { mode = "LEVEL", label = "Level", width = 74, ascDesc = "low to high",  descDesc = "high to low",   scope = "creatures in each zone by level" },
        { mode = "KILLS", label = "Kills", width = 74, ascDesc = "lowest first", descDesc = "highest first", scope = "creatures in each zone by kill count" },
    }

    for idx, cfg in ipairs(sortConfigs) do
        local sBtn = CreateFrame("Button", nil, leftInset, "UIPanelButtonTemplate")
        sBtn:SetSize(cfg.width, 20)
        ApplySmallButtonFont(sBtn)
        if idx == 1 then
            sBtn:SetPoint("LEFT", sortLabel, "RIGHT", 6, 0)
        else
            sBtn:SetPoint("LEFT", sortButtons[idx - 1], "RIGHT", 4, 0)
        end
        sBtn.sortCfg = cfg
        sBtn:SetScript("OnClick", function()
            SetBrowserSortState(cfg.mode)
            PlayTabSound()
            addon:UpdateSortButtons()
            addon:RefreshTreeList()
        end)
        sBtn:SetScript("OnEnter", function(btn)
            local activeMode, activeAsc = GetBrowserSortState()
            GameTooltip:SetOwner(btn, "ANCHOR_TOP")
            GameTooltip:SetText("Sort by " .. cfg.label, 1, 0.82, 0)
            if activeMode == cfg.mode then
                local dirText = activeAsc and cfg.ascDesc or cfg.descDesc
                GameTooltip:AddLine(string.format("Sorting %s (%s).", cfg.scope, dirText), 1, 1, 1, true)
                GameTooltip:AddLine("Click again to reverse direction.", 0.78, 0.63, 0.42)
            else
                GameTooltip:AddLine(string.format("Sort %s.", cfg.scope), 1, 1, 1, true)
            end
            GameTooltip:Show()
        end)
        sBtn:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)
        sortButtons[idx] = sBtn
    end
    self.sortButtons = sortButtons
    self:UpdateSortButtons()

    local sortDivider = leftInset:CreateLine()
    sortDivider:SetColorTexture(0.35, 0.30, 0.22, 0.75)
    sortDivider:SetStartPoint("TOPLEFT", leftInset, "TOPLEFT", 6, -30)
    sortDivider:SetEndPoint("TOPRIGHT", leftInset, "TOPRIGHT", -6, -30)
    sortDivider:SetThickness(1)

    local leftScroll = CreateFrame("ScrollFrame", "AzerothCompendiumLeftScrollFrame", leftInset, "FauxScrollFrameTemplate")
    leftScroll:SetPoint("TOPLEFT", leftInset, "TOPLEFT", 4, -34)
    leftScroll:SetPoint("BOTTOMRIGHT", leftInset, "BOTTOMRIGHT", -26, 4)
    leftScroll:SetScript("OnVerticalScroll", function(scroll, offset)
        FauxScrollFrame_OnVerticalScroll(scroll, offset, ROW_HEIGHT, function()
            addon:UpdateTreeListRows()
        end)
    end)
    self.leftScroll = leftScroll

    -- Left Rows
    self.leftRows = {}
    for i = 1, NUM_LEFT_ROWS do
        local row = CreateFrame("Button", "AzerothCompendiumLeftRow" .. i, leftInset)
        row:SetHeight(ROW_HEIGHT)
        row:SetPoint("LEFT", leftInset, "LEFT", 4, 0)
        row:SetPoint("RIGHT", leftScroll, "RIGHT", 0, 0)
        row:SetPoint("TOP", leftScroll, "TOP", 0, -((i - 1) * ROW_HEIGHT))

        local highlight = row:CreateTexture(nil, "HIGHLIGHT")
        highlight:SetAllPoints()
        highlight:SetColorTexture(1, 0.85, 0.5, 0.10)

        -- Persistent selection texture
        row.selectTex = row:CreateTexture(nil, "BACKGROUND")
        row.selectTex:SetAllPoints()
        row.selectTex:SetColorTexture(0.2, 0.6, 1.0, 0.20)
        row.selectTex:Hide()

        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(14, 14)
        row.icon:SetPoint("LEFT", row, "LEFT", 6, 0)

        row.value = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        row.value:SetPoint("RIGHT", row, "RIGHT", -6, 0)
        row.value:SetJustifyH("RIGHT")
        row.value:SetWordWrap(false)

        row.title = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        row.title:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
        row.title:SetPoint("RIGHT", row.value, "LEFT", -6, 0)
        row.title:SetJustifyH("LEFT")
        row.title:SetWordWrap(false)

        row:SetScript("OnClick", function(btn)
            local data = btn.data
            if not data then return end

            if data.type == "ZONE" then
                addon.zoneExpanded[data.id] = not addon.zoneExpanded[data.id]
                addon:RefreshTreeList()
            elseif data.type == "MOB" then
                addon.selectedMob = data.mob
                addon.selectedZone = data.zone
                addon:RefreshSelectedMobCard()
                addon:UpdateTreeListRows()
            end
        end)

        row:SetScript("OnEnter", function(btn)
            local data = btn.data
            if data and data.type == "ZONE" and data.rankCounts then
                GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
                GameTooltip:SetText(data.name, 1, 0.82, 0)
                GameTooltip:AddLine(string.format("%d Species Documented", data.count), 1, 1, 1)

                local r4 = data.rankCounts[4] or 0
                local r3 = data.rankCounts[3] or 0
                local r2 = data.rankCounts[2] or 0
                local r1 = data.rankCounts[1] or 0

                local details = {}
                if r4 > 0 and addon.RESEARCH_RANKS[4] then
                    table.insert(details, string.format("|T%s:12:12:0:0|t |cffa335ee%d Hemetinator|r", addon.RESEARCH_RANKS[4].icon, r4))
                end
                if r3 > 0 and addon.RESEARCH_RANKS[3] then
                    table.insert(details, string.format("|T%s:12:12:0:0|t |cff0070dd%d Master|r", addon.RESEARCH_RANKS[3].icon, r3))
                end
                if r2 > 0 and addon.RESEARCH_RANKS[2] then
                    table.insert(details, string.format("|T%s:12:12:0:0|t |cff1eff00%d Apprentice|r", addon.RESEARCH_RANKS[2].icon, r2))
                end
                if r1 > 0 and addon.RESEARCH_RANKS[1] then
                    table.insert(details, string.format("|T%s:12:12:0:0|t |cffe0e0e0%d Greenhorn|r", addon.RESEARCH_RANKS[1].icon, r1))
                end

                if #details > 0 then
                    GameTooltip:AddLine(table.concat(details, "  ·  "), 1, 1, 1)
                end

                GameTooltip:Show()
            elseif data and data.type == "MOB" and data.mob then
                local mob = data.mob
                local minLvl, maxLvl = GetMobSortLevels(mob)
                local lvlText = minLvl and ((maxLvl and maxLvl > minLvl) and (minLvl .. "-" .. maxLvl) or tostring(minLvl)) or "??"
                GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
                GameTooltip:SetText(data.name or ("Creature " .. tostring(data.id)), 1, 0.82, 0)
                GameTooltip:AddLine(string.format("Level %s %s", lvlText, mob.creatureType or "Creature"), 1, 1, 1)
                GameTooltip:AddLine(string.format("Kills: %d  |  Loots: %d", mob.kills or 0, GetMobTotalLoots(mob)), 0.78, 0.63, 0.42)
                GameTooltip:Show()
            end
        end)

        row:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)

        self.leftRows[i] = row
    end

    ---------------------------------------------------------------------------
    -- RIGHT PANE: Pokédex Entry Card (Width ~484px)
    ---------------------------------------------------------------------------
    local rightInset = CreateFrame("Frame", nil, frame, "InsetFrameTemplate")
    rightInset:SetPoint("TOPLEFT", leftInset, "TOPRIGHT", 6, 0)
    rightInset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -12, 14)
    self.rightInset = rightInset

    -- Empty state notice
    local emptyNotice = rightInset:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    emptyNotice:SetPoint("CENTER", rightInset, "CENTER", 0, 20)
    emptyNotice:SetWidth(380)
    emptyNotice:SetJustifyH("CENTER")
    emptyNotice:SetText("|cff888888Select a creature from the registry on the left to inspect its profile, 3D model, combat abilities, immunities, and loot drops.|r")
    self.emptyNotice = emptyNotice

    -- Mob Card Container Frame
    local mobCard = CreateFrame("Frame", nil, rightInset)
    mobCard:SetAllPoints()
    mobCard:Hide()
    self.mobCard = mobCard

    -- 3D Creature Model Container Frame (Clean sliced bronze border, no overlay lines)
    local modelContainer = CreateFrame("Frame", nil, mobCard, "BackdropTemplate")
    modelContainer:SetSize(116, 116)
    modelContainer:SetPoint("TOPLEFT", mobCard, "TOPLEFT", 12, -12)
    modelContainer:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = false,
        tileSize = 16,
        edgeSize = 12,
        insets = { left = 2, right = 2, top = 2, bottom = 2 }
    })
    modelContainer:SetBackdropColor(0.05, 0.05, 0.07, 0.95)
    modelContainer:SetBackdropBorderColor(0.68, 0.52, 0.35, 1) -- Warm classic bronze

    -- 3D Creature Model Frame (Interactive Pokédex Viewer)
    local model = CreateFrame("PlayerModel", "AzerothCompendium3DModel", modelContainer)
    model:SetPoint("TOPLEFT", modelContainer, "TOPLEFT", 4, -4)
    model:SetPoint("BOTTOMRIGHT", modelContainer, "BOTTOMRIGHT", -4, 4)
    model:EnableMouse(true)

    -- Fallback 2D Creature Icon (when 3D model unavailable)
    local fallbackIcon = model:CreateTexture(nil, "ARTWORK")
    fallbackIcon:SetSize(48, 48)
    fallbackIcon:SetPoint("CENTER", model, "CENTER", 0, 0)
    fallbackIcon:SetTexture("Interface\\Icons\\INV_Misc_Head_Dragon_01")
    fallbackIcon:Hide()
    self.modelFallback = fallbackIcon

    -- 360-Degree Interactive Model Rotation on Left Drag
    model:SetScript("OnMouseDown", function(selfModel, button)
        if button == "LeftButton" then
            selfModel.isDragging = true
            local startX, _ = GetCursorPosition()
            selfModel.startX = startX
            selfModel.startFacing = selfModel:GetFacing() or 0
        end
    end)
    model:SetScript("OnMouseUp", function(selfModel, button)
        if button == "LeftButton" then
            selfModel.isDragging = false
        end
    end)
    model:SetScript("OnUpdate", function(selfModel)
        if selfModel.isDragging then
            local currentX, _ = GetCursorPosition()
            local diff = (currentX - selfModel.startX) * 0.015
            selfModel:SetFacing(selfModel.startFacing + diff)
        end
    end)
    self.creatureModel = model
    self.modelContainer = modelContainer

    -- Creature Title & Metadata (Right of 3D Model)
    local mobNameText = mobCard:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    mobNameText:SetPoint("TOPLEFT", modelContainer, "TOPRIGHT", 14, -2)
    mobNameText:SetJustifyH("LEFT")
    self.mobNameText = mobNameText

    local mobMetaText = mobCard:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    mobMetaText:SetPoint("TOPLEFT", mobNameText, "BOTTOMLEFT", 0, -4)
    mobMetaText:SetJustifyH("LEFT")
    self.mobMetaText = mobMetaText

    local mobStatsText = mobCard:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    mobStatsText:SetPoint("TOPLEFT", mobMetaText, "BOTTOMLEFT", 0, -6)
    mobStatsText:SetTextColor(0.78, 0.63, 0.42, 1)
    mobStatsText:SetJustifyH("LEFT")
    self.mobStatsText = mobStatsText

    local mobCoordsText = mobCard:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    mobCoordsText:SetPoint("TOPLEFT", mobStatsText, "BOTTOMLEFT", 0, -4)
    mobCoordsText:SetJustifyH("LEFT")
    self.mobCoordsText = mobCoordsText

    local mobRankText = mobCard:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    mobRankText:SetPoint("TOPLEFT", mobCoordsText, "BOTTOMLEFT", 0, -4)
    mobRankText:SetJustifyH("LEFT")
    self.mobRankText = mobRankText

    local mobLocationText = mobCard:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    mobLocationText:SetPoint("TOPLEFT", mobRankText, "BOTTOMLEFT", 0, -4)
    mobLocationText:SetJustifyH("LEFT")
    mobLocationText:SetWidth(340)
    self.mobLocationText = mobLocationText

    -- Model Spin Hint
    local spinHint = mobCard:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    spinHint:SetPoint("TOPLEFT", modelContainer, "BOTTOMLEFT", 0, -4)
    spinHint:SetText("|cff666666(Drag 3D model to rotate)|r")

    -- Divider between header and tab content
    local headerDivider = mobCard:CreateLine()
    headerDivider:SetColorTexture(0.3, 0.3, 0.3, 0.8)
    headerDivider:SetStartPoint("TOPLEFT", modelContainer, "BOTTOMLEFT", 0, -18)
    headerDivider:SetEndPoint("TOPRIGHT", mobCard, "TOPRIGHT", -12, -130)
    headerDivider:SetThickness(1)

    -- Tab Switcher Buttons (Authentic Bronze Style: Loot Table first & default)
    local tabLoot = CreateFrame("Button", nil, mobCard, "UIPanelButtonTemplate")
    tabLoot:SetPoint("TOPLEFT", modelContainer, "BOTTOMLEFT", 0, -26)
    tabLoot:SetSize(110, 24)
    tabLoot:SetText("|cffffd100Loot Table|r")
    tabLoot:Show()

    local tabCombat = CreateFrame("Button", nil, mobCard, "UIPanelButtonTemplate")
    tabCombat:SetPoint("LEFT", tabLoot, "RIGHT", 6, 0)
    tabCombat:SetSize(145, 24)
    tabCombat:SetText("|cffffffffCombat & Abilities|r")
    tabCombat:Show()

    local tabProfessions = CreateFrame("Button", nil, mobCard, "UIPanelButtonTemplate")
    tabProfessions:SetPoint("LEFT", tabCombat, "RIGHT", 6, 0)
    tabProfessions:SetSize(115, 24)
    tabProfessions:SetText("|cffffffffProfessions|r")
    tabProfessions:Show()

    local function UpdateTabHighlight()
        if addon.selectedTab == "COMBAT" then
            tabLoot:SetText("|cffffffffLoot Table|r")
            tabCombat:SetText("|cffffd100Combat & Abilities|r")
            tabProfessions:SetText("|cffffffffProfessions|r")
        elseif addon.selectedTab == "LOOT" then
            tabLoot:SetText("|cffffd100Loot Table|r")
            tabCombat:SetText("|cffffffffCombat & Abilities|r")
            tabProfessions:SetText("|cffffffffProfessions|r")
        elseif addon.selectedTab == "PROFESSIONS" then
            tabLoot:SetText("|cffffffffLoot Table|r")
            tabCombat:SetText("|cffffffffCombat & Abilities|r")
            tabProfessions:SetText("|cffffd100Professions|r")
        end
    end

    tabLoot:SetScript("OnClick", function()
        addon.selectedTab = "LOOT"
        PlayTabSound()
        UpdateTabHighlight()
        addon:RefreshSelectedMobCard()
    end)

    tabCombat:SetScript("OnClick", function()
        addon.selectedTab = "COMBAT"
        PlayTabSound()
        UpdateTabHighlight()
        addon:RefreshSelectedMobCard()
    end)

    tabProfessions:SetScript("OnClick", function()
        addon.selectedTab = "PROFESSIONS"
        PlayTabSound()
        UpdateTabHighlight()
        addon:RefreshSelectedMobCard()
    end)

    self.tabLootBtn = tabLoot
    self.tabCombatBtn = tabCombat
    self.tabProfessionsBtn = tabProfessions
    self.UpdateTabHighlight = UpdateTabHighlight

    -- Sub-header inside Card (Immunities summary / coin info)
    local cardSubHeader = mobCard:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    cardSubHeader:SetPoint("TOPLEFT", tabLoot, "BOTTOMLEFT", 2, -10)
    cardSubHeader:SetJustifyH("LEFT")
    self.cardSubHeader = cardSubHeader

    -- Right Content Scroll Frame
    local rightScroll = CreateFrame("ScrollFrame", "AzerothCompendiumRightScrollFrame", mobCard, "FauxScrollFrameTemplate")
    rightScroll:SetPoint("TOPLEFT", cardSubHeader, "BOTTOMLEFT", 0, -8)
    rightScroll:SetPoint("BOTTOMRIGHT", mobCard, "BOTTOMRIGHT", -26, 8)
    rightScroll:SetScript("OnVerticalScroll", function(scroll, offset)
        FauxScrollFrame_OnVerticalScroll(scroll, offset, RIGHT_ROW_HEIGHT, function()
            addon:UpdateRightCardRows()
        end)
    end)
    self.rightScroll = rightScroll

    -- Right Content Rows (for Spells or Items)
    self.rightRows = {}
    for i = 1, NUM_RIGHT_ROWS do
        local rRow = CreateFrame("Button", "AzerothCompendiumRightRow" .. i, mobCard)
        rRow:SetHeight(RIGHT_ROW_HEIGHT)
        rRow:SetPoint("LEFT", mobCard, "LEFT", 12, 0)
        rRow:SetPoint("RIGHT", rightScroll, "RIGHT", 0, 0)
        rRow:SetPoint("TOP", rightScroll, "TOP", 0, -((i - 1) * RIGHT_ROW_HEIGHT))

        local rHigh = rRow:CreateTexture(nil, "HIGHLIGHT")
        rHigh:SetAllPoints()
        rHigh:SetColorTexture(1, 0.85, 0.5, 0.08)

        rRow.icon = rRow:CreateTexture(nil, "ARTWORK")
        rRow.icon:SetSize(20, 20)
        rRow.icon:SetPoint("LEFT", rRow, "LEFT", 4, 0)

        rRow.title = rRow:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        rRow.title:SetPoint("LEFT", rRow.icon, "RIGHT", 8, 0)
        rRow.title:SetJustifyH("LEFT")

        rRow.desc = rRow:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        rRow.desc:SetPoint("LEFT", rRow.title, "RIGHT", 8, 0)
        rRow.desc:SetTextColor(0.6, 0.6, 0.6, 1)

        rRow.value = rRow:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        rRow.value:SetPoint("RIGHT", rRow, "RIGHT", -6, 0)
        rRow.value:SetJustifyH("RIGHT")

        -- Tooltips on Hover
        rRow:SetScript("OnEnter", function(btn)
            local itemData = btn.itemData
            local spellData = btn.spellData
            if itemData and itemData.itemLink then
                GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
                GameTooltip:SetHyperlink(itemData.itemLink)
                GameTooltip:Show()
            elseif spellData and spellData.id then
                GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
                if GameTooltip.SetSpellByID then
                    GameTooltip:SetSpellByID(spellData.id)
                else
                    GameTooltip:AddLine(spellData.name or "Spell", 1, 1, 1)
                end
                GameTooltip:Show()
            end
        end)

        rRow:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)

        rRow:SetScript("OnClick", function(btn)
            local itemData = btn.itemData
            if itemData and itemData.itemLink and IsModifiedClick("CHATLINK") then
                ChatEdit_InsertLink(itemData.itemLink)
            end
        end)

        self.rightRows[i] = rRow
    end

    self.browserWindow = frame
    return frame
end

-------------------------------------------------------------------------------
-- 2. Tree List & Pokédex Card Refresh
-------------------------------------------------------------------------------

function addon:BuildTreeList()
    local list = {}
    local query = self.searchText or ""
    local totalZones = 0
    local totalMobs = 0
    local totalItems = 0
    local totalSpells = 0

    local sortBy, sortAsc = GetBrowserSortState()

    local sortedZones = {}
    for mapID, zone in pairs(self.db.zones or {}) do
        table.insert(sortedZones, { id = mapID, name = zone.name or "Zone", mobs = zone.mobs or {} })
    end
    table.sort(sortedZones, function(a, b)
        local aName = string.lower(a.name or "")
        local bName = string.lower(b.name or "")
        if aName ~= bName then
            if sortBy == "ZONE" and not sortAsc then
                return aName > bName
            end
            return aName < bName
        end
        return (a.id or 0) < (b.id or 0)
    end)

    for _, zone in ipairs(sortedZones) do
        totalZones = totalZones + 1
        local zoneMobs = {}
        for _, mob in pairs(zone.mobs) do
            table.insert(zoneMobs, mob)
        end
        table.sort(zoneMobs, function(a, b)
            if sortBy == "LEVEL" then
                local aMin, aMax = GetMobSortLevels(a)
                local bMin, bMax = GetMobSortLevels(b)
                -- Always keep unknown/unrecorded levels at the bottom
                if aMin == nil and bMin == nil then
                    return CompareMobsAlphabetical(a, b)
                elseif aMin == nil then
                    return false
                elseif bMin == nil then
                    return true
                end
                if sortAsc then
                    if aMin ~= bMin then return aMin < bMin end
                    if aMax ~= bMax then return aMax < bMax end
                else
                    if aMax ~= bMax then return aMax > bMax end
                    if aMin ~= bMin then return aMin > bMin end
                end
                return CompareMobsAlphabetical(a, b)
            elseif sortBy == "KILLS" then
                local aKills = addon:SafeNumber(a and a.kills, 0) or 0
                local bKills = addon:SafeNumber(b and b.kills, 0) or 0
                if aKills ~= bKills then
                    if sortAsc then
                        return aKills < bKills
                    end
                    return aKills > bKills
                end
                local aLoots = GetMobTotalLoots(a)
                local bLoots = GetMobTotalLoots(b)
                if aLoots ~= bLoots then
                    if sortAsc then
                        return aLoots < bLoots
                    end
                    return aLoots > bLoots
                end
                return CompareMobsAlphabetical(a, b)
            end
            return CompareMobsAlphabetical(a, b)
        end)

        local zoneMatches = (query == "" or string.find(string.lower(zone.name or ""), query, 1, true))

        local matchingMobs = {}
        for _, mob in ipairs(zoneMobs) do
            local hasKilled = (mob.kills and mob.kills > 0)
            local hasLooted = (mob.loot and (mob.loot.totalLoots or 0) > 0) or ((mob.totalLoots or 0) > 0)
            local hasHarvested = (mob.professions and (mob.professions.totalHarvests or 0) > 0)

            -- ONLY track mobs the player has killed, looted, or harvested!
            local isRareMob = (mob.classification == "rare" or mob.classification == "rareelite")
            -- Track mobs the player has killed, looted, harvested, or spotted rare spawns!
            if hasKilled or hasLooted or hasHarvested or isRareMob then
                totalMobs = totalMobs + 1
                local mobMatches = zoneMatches or string.find(string.lower(mob.name or ""), query, 1, true)

                -- Check spells and items for search matches
                local matchSpell = false
                if mob.combat and mob.combat.spells then
                    for _, sp in pairs(mob.combat.spells) do
                        totalSpells = totalSpells + 1
                        if string.find(string.lower(sp.name or ""), query, 1, true) then
                            matchSpell = true
                        end
                    end
                end

                local matchItem = false
                local items = (mob.loot and mob.loot.items) or mob.items or {}
                for _, it in pairs(items) do
                    totalItems = totalItems + 1
                    if string.find(string.lower(it.name or ""), query, 1, true) then
                        matchItem = true
                    end
                end

                if mob.professions and mob.professions.items then
                    for _, it in pairs(mob.professions.items) do
                        totalItems = totalItems + 1
                        if string.find(string.lower(it.name or ""), query, 1, true) then
                            matchItem = true
                        end
                    end
                end

                local matchSubZone = false
                if mob.subZones then
                    for szName in pairs(mob.subZones) do
                        if string.find(string.lower(szName), query, 1, true) then
                            matchSubZone = true
                            break
                        end
                    end
                end

                if mobMatches or matchSpell or matchItem or matchSubZone then
                    table.insert(matchingMobs, mob)
                end
            end
        end

        if #matchingMobs > 0 then
            local isZoneExp = self.zoneExpanded[zone.id]
            if query ~= "" then isZoneExp = true end

            local rankCounts = { [0] = 0, [1] = 0, [2] = 0, [3] = 0, [4] = 0 }
            for _, mob in ipairs(matchingMobs) do
                local rIndex = addon:GetMobResearchRank(mob)
                rankCounts[rIndex] = rankCounts[rIndex] + 1
            end

            table.insert(list, {
                type = "ZONE",
                id = zone.id,
                name = zone.name,
                count = #matchingMobs,
                expanded = isZoneExp,
                rankCounts = rankCounts
            })

            if isZoneExp then
                for _, mob in ipairs(matchingMobs) do
                    table.insert(list, {
                        type = "MOB",
                        id = mob.npcID,
                        name = mob.name,
                        mob = mob,
                        zone = zone,
                    })
                end
            end
        end
    end

    self.treeDisplayList = list

    if self.summaryText then
        self.summaryText:SetText(string.format("%d zones | %d creatures | %d drops | %d spells", totalZones, totalMobs, totalItems, totalSpells))
    end

    -- Auto-select first mob if none selected yet
    if not self.selectedMob and #list > 0 then
        for _, entry in ipairs(list) do
            if entry.type == "MOB" then
                self.selectedMob = entry.mob
                self.selectedZone = entry.zone
                break
            end
        end
    end
end

function addon:RefreshTreeList()
    self:BuildTreeList()
    self:UpdateTreeListRows()
    self:RefreshSelectedMobCard()
end

function addon:UpdateTreeListRows()
    if not self.treeDisplayList or not self.leftScroll then return end

    local count = #self.treeDisplayList
    FauxScrollFrame_Update(self.leftScroll, count, NUM_LEFT_ROWS, ROW_HEIGHT)
    local offset = FauxScrollFrame_GetOffset(self.leftScroll)

    for i = 1, NUM_LEFT_ROWS do
        local row = self.leftRows[i]
        local index = offset + i

        if index <= count then
            local data = self.treeDisplayList[index]
            row.data = data

            if data.type == "ZONE" then
                row.icon:ClearAllPoints()
                row.icon:SetTexture(data.expanded and "Interface\\Buttons\\UI-MinusButton-Up" or "Interface\\Buttons\\UI-PlusButton-Up")
                row.icon:SetSize(14, 14)
                row.icon:SetPoint("LEFT", row, "LEFT", 6, 0)

                row.value:SetText(string.format("|cffc7a16b(%d)|r", data.count))
                row.title:ClearAllPoints()
                row.title:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
                row.title:SetPoint("RIGHT", row.value, "LEFT", -6, 0)
                row.title:SetText(string.format("|cffffd100%s|r", data.name))
                row.selectTex:Hide()

            elseif data.type == "MOB" then
                row.icon:ClearAllPoints()
                row.icon:SetTexture("Interface\\TargetingFrame\\UI-TargetingFrame-Skull")
                row.icon:SetSize(12, 12)
                row.icon:SetPoint("LEFT", row, "LEFT", 22, 0)

                local mob = data.mob
                local isRareMob = (mob.classification == "rare" or mob.classification == "rareelite")
                local isEliteMob = (mob.classification == "elite" or mob.classification == "worldboss")
                -- Silver for rarespawns, Gold for elites, Bronze for normal mobs
                local col = isRareMob and "|cffe0e0e0" or (isEliteMob and "|cffffd100" or "|cffe5a558")

                local killsOrLoots
                if isRareMob and (not mob.kills or mob.kills == 0) and (not mob.loot or not mob.loot.totalLoots or mob.loot.totalLoots == 0) then
                    killsOrLoots = "|cffe0e0e0[Rare]|r"
                elseif mob.kills and mob.kills > 0 then
                    killsOrLoots = mob.kills .. " kills"
                elseif mob.loot and mob.loot.totalLoots and mob.loot.totalLoots > 0 then
                    killsOrLoots = mob.loot.totalLoots .. " loots"
                elseif mob.professions and mob.professions.totalHarvests and mob.professions.totalHarvests > 0 then
                    killsOrLoots = mob.professions.totalHarvests .. " harvests"
                else
                    killsOrLoots = "0 loots"
                end
                row.value:SetText(string.format("|cff888888%s|r", killsOrLoots))

                local levelPrefix = FormatMobLevelPrefix(mob)
                local coordTag = ""
                if isRareMob and mob.coords and mob.coords[1] then
                    coordTag = string.format(" |cffaaaaaa(%0.1f, %0.1f)|r", mob.coords[1].x, mob.coords[1].y)
                end
                row.title:ClearAllPoints()
                row.title:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
                row.title:SetPoint("RIGHT", row.value, "LEFT", -6, 0)
                row.title:SetText(string.format("%s%s%s|r%s", levelPrefix, col, data.name, coordTag))

                if self.selectedMob and self.selectedMob.npcID == mob.npcID then
                    row.selectTex:Show()
                else
                    row.selectTex:Hide()
                end
            end

            row:Show()
        else
            row:Hide()
        end
    end
end

-- Refresh the Right-hand Pokédex Entry Card
function addon:RefreshSelectedMobCard()
    local mob = self.selectedMob
    if not mob then
        self.emptyNotice:Show()
        self.mobCard:Hide()
        return
    end

    self.emptyNotice:Hide()
    self.mobCard:Show()

    -- 1. Setup 3D Creature Model
    local modelLoaded = false
    if self.creatureModel then
        self.creatureModel:ClearModel()
        if self.creatureModel.SetCreature then
            pcall(function()
                self.creatureModel:SetCreature(mob.npcID)
                self.creatureModel:SetFacing(0.2)
                modelLoaded = true
            end)
        end
    end

    if modelLoaded then
        self.creatureModel:Show()
        self.modelFallback:Hide()
    else
        self.creatureModel:Hide()
        self.modelFallback:Show()
    end

    -- 2. Header Text
    local isRareMob = (mob.classification == "rare" or mob.classification == "rareelite")
    local isEliteMob = (mob.classification == "elite" or mob.classification == "worldboss")
    local nameCol = isRareMob and "|cffe0e0e0" or (isEliteMob and "|cffffd100" or "|cffe5a558")
    self.mobNameText:SetText(string.format("%s%s|r", nameCol, mob.name or ("Creature " .. mob.npcID)))

    local classificationName = ""
    if mob.classification == "rare" then
        classificationName = "|cffe0e0e0Rare|r"
    elseif mob.classification == "rareelite" then
        classificationName = "|cffe0e0e0Rare Elite|r"
    elseif mob.classification == "elite" then
        classificationName = "|cffffd100Elite|r"
    elseif mob.classification == "worldboss" then
        classificationName = "|cffff2020Boss|r"
    end

    local levelStr = "Level " .. (mob.minLevel and (mob.minLevel == mob.maxLevel and mob.minLevel or (mob.minLevel .. "-" .. mob.maxLevel)) or "??")
    local typeStr = mob.creatureType or "Unknown Family"
    if classificationName ~= "" then
        self.mobMetaText:SetText(string.format("|cffffffff%s|r %s |cffffffff%s|r", levelStr, classificationName, typeStr))
    else
        self.mobMetaText:SetText(string.format("|cffffffff%s %s|r", levelStr, typeStr))
    end

    local lootsCount = (mob.loot and mob.loot.totalLoots) or mob.totalLoots or 0
    local killsCount = mob.kills or 0
    local harvestsCount = (mob.professions and mob.professions.totalHarvests) or 0
    self.mobStatsText:SetText(string.format("Kills: |cffffffff%d|r   Loot: |cffffffff%d|r   Harvests: |cffffffff%d|r   NPC ID: |cffffffff%d|r", killsCount, lootsCount, harvestsCount, mob.npcID))

    -- Coordinates Line: ONLY displayed for rare spawns!
    if self.mobCoordsText then
        if isRareMob and mob.coords and #mob.coords > 0 then
            local pt = mob.coords[1]
            self.mobCoordsText:SetText(string.format("|cffe0e0e0Coords:|r |cffffffff(%0.1f, %0.1f)|r", pt.x, pt.y))
            self.mobCoordsText:Show()
        elseif isRareMob then
            self.mobCoordsText:SetText("|cffe0e0e0Coords:|r |cff888888(Target to record)|r")
            self.mobCoordsText:Show()
        else
            self.mobCoordsText:Hide()
        end
    end

    if self.mobRankText then
        local _, rankName, rankColor, interactions, nextThreshold, rankIcon = addon:GetMobResearchRank(mob)
        local progressStr
        if nextThreshold > 0 then
            progressStr = string.format(" |cff888888(%d/%d to next rank)|r", interactions, nextThreshold)
        else
            progressStr = " |cff888888(Max Rank)|r"
        end
        local iconStr = (rankIcon and string.format("|T%s:14:14:0:0|t ", rankIcon)) or ""
        self.mobRankText:SetText(string.format("Research Rank: %s|cff%s%s|r%s", iconStr, rankColor, rankName, progressStr))

        self.mobRankText:ClearAllPoints()
        if self.mobCoordsText and self.mobCoordsText:IsShown() then
            self.mobRankText:SetPoint("TOPLEFT", self.mobCoordsText, "BOTTOMLEFT", 0, -4)
        else
            self.mobRankText:SetPoint("TOPLEFT", self.mobStatsText, "BOTTOMLEFT", 0, -4)
        end
    end

    -- Subzone / Local Area Line under Research Rank
    if self.mobLocationText then
        self.mobLocationText:ClearAllPoints()
        self.mobLocationText:SetPoint("TOPLEFT", self.mobRankText, "BOTTOMLEFT", 0, -4)

        local zoneName = (self.selectedZone and self.selectedZone.name) or mob.zoneName
        local locStr = addon:FormatMobLocationString(mob, zoneName)
        if locStr and locStr ~= "" then
            self.mobLocationText:SetText(string.format("|cffe0e0e0Found in:|r |cffffffff%s|r", locStr))
            self.mobLocationText:Show()
        else
            self.mobLocationText:Hide()
        end
    end

    -- 3. Populate Active Tab Content
    if self.UpdateTabHighlight then
        self:UpdateTabHighlight()
    end

    if self.selectedTab == "COMBAT" then
        self:PopulateRightCombatTab(mob)
    elseif self.selectedTab == "LOOT" then
        self:PopulateRightLootTab(mob)
    elseif self.selectedTab == "PROFESSIONS" then
        self:PopulateRightProfessionsTab(mob)
    end
end

-- Populate Combat Tab Rows
function addon:PopulateRightCombatTab(mob)
    local imms = self:GetMobImmunities(mob)
    local subHeaderText

    if #imms > 0 then
        subHeaderText = "|cffffd100Immunities:|r "
        for _, imm in ipairs(imms) do
            local info = addon.IMMUNITY_COLORS[imm.key]
            local hex = (info and info.hex) or "ffffff"
            subHeaderText = subHeaderText .. string.format("|cff%s[%s]|r ", hex, imm.name)
        end
    else
        subHeaderText = "|cffffd100Immunities:|r |cff888888None observed in combat yet|r"
    end

    self.cardSubHeader:SetText(subHeaderText)

    -- Build spells list
    local spells = self:GetSortedSpellList(mob, 999)
    self.rightDisplayItems = {}
    for _, sp in ipairs(spells) do
        table.insert(self.rightDisplayItems, { type = "SPELL", spell = sp })
    end

    self:UpdateRightCardRows()
end

-- Populate Loot Tab Rows
function addon:PopulateRightLootTab(mob)
    local loot = mob.loot or {}
    local coinStr = (loot.avgMoney and loot.avgMoney > 0) and self:FormatCoinString(loot.avgMoney) or "0c"
    self.cardSubHeader:SetText(string.format("|cffffd100Loot Sessions:|r |cffffffff%d|r  (|cff888888%d empty|r)   |cffffd100Avg Coin:|r %s",
        loot.totalLoots or 0, loot.emptyLoots or 0, coinStr))

    local items = self:GetSortedItemList(mob, 999, 0)
    self.rightDisplayItems = {}
    for _, it in ipairs(items) do
        table.insert(self.rightDisplayItems, { type = "ITEM", item = it })
    end

    self:UpdateRightCardRows()
end

-- Populate Professions Tab Rows
function addon:PopulateRightProfessionsTab(mob)
    local prof = mob.professions or {}
    local totalHarvests = prof.totalHarvests or 0
    local emptyHarvests = prof.emptyHarvests or 0

    local skillSummary = ""
    if prof.bySkill then
        for skillName, skillData in pairs(prof.bySkill) do
            if skillData.totalHarvests and skillData.totalHarvests > 0 then
                skillSummary = skillSummary .. string.format("   |cffffd100%s:|r |cffffffff%d|r", skillName, skillData.totalHarvests)
            end
        end
    end

    if totalHarvests > 0 then
        self.cardSubHeader:SetText(string.format("|cffffd100Total Harvests:|r |cffffffff%d|r  (|cff888888%d empty|r)%s",
            totalHarvests, emptyHarvests, skillSummary))
    else
        self.cardSubHeader:SetText("|cffffd100Professions:|r |cff888888No gathering or skinning recorded for this creature yet|r")
    end

    local items = self:GetSortedProfessionItemList(mob, 999, 0)
    self.rightDisplayItems = {}
    for _, it in ipairs(items) do
        table.insert(self.rightDisplayItems, { type = "PROFESSION_ITEM", item = it })
    end

    self:UpdateRightCardRows()
end

function addon:UpdateRightCardRows()
    if not self.rightDisplayItems or not self.rightScroll then return end

    local count = #self.rightDisplayItems
    FauxScrollFrame_Update(self.rightScroll, count, NUM_RIGHT_ROWS, RIGHT_ROW_HEIGHT)
    local offset = FauxScrollFrame_GetOffset(self.rightScroll)

    for i = 1, NUM_RIGHT_ROWS do
        local row = self.rightRows[i]
        local index = offset + i

        if index <= count then
            local data = self.rightDisplayItems[index]
            row.itemData = nil
            row.spellData = nil

            if data.type == "SPELL" then
                local sp = data.spell
                row.spellData = sp
                row.icon:SetTexture(sp.icon or "Interface\\Icons\\Spell_Holy_MagicalSentry")

                local schoolInfo = addon.SCHOOL_MASKS[sp.school or 1]
                local schoolColor = schoolInfo and schoolInfo.color or "ffffff"
                row.title:SetText(string.format("|cff%s%s|r", schoolColor, sp.name or ("Spell " .. sp.id)))

                local extraTag = sp.isAutoAttack and "|cffffffff[Melee]|r" or (sp.isHeal and "|cff44ff44[Heal]|r" or (sp.isBuff and "|cff71d5ff[Buff]|r" or (sp.isDebuff and "|cffff5533[Debuff]|r" or "")))
                row.desc:SetText(extraTag)

                local valStr
                if sp.isAutoAttack then
                    valStr = "|cffffffffPhysical Attack|r"
                elseif sp.avgDmg and sp.avgDmg > 0 then
                    valStr = string.format("|cffffffff%d-%d dmg|r |cff888888(%d casts)|r", sp.minDmg or sp.avgDmg, sp.maxDmg or sp.avgDmg, sp.casts or 1)
                else
                    valStr = string.format("|cff888888%d casts|r", sp.casts or 1)
                end
                row.value:SetText(valStr)

            elseif data.type == "ITEM" then
                local it = data.item
                row.itemData = it
                row.icon:SetTexture(it.icon or "Interface\\Icons\\INV_Misc_QuestionMark")

                local coloredName = addon:FormatQualityName(it.name, it.quality)
                row.title:SetText(coloredName)
                row.desc:SetText(string.format("|cffc7a16b(%d/%d drops)|r", it.dropLootCount or 0, (addon.selectedMob and addon.selectedMob.loot and addon.selectedMob.loot.totalLoots) or 1))
                row.value:SetText(string.format("|cffffffff%s|r", it.dropChance or "0%"))

            elseif data.type == "PROFESSION_ITEM" then
                local it = data.item
                row.itemData = it
                row.icon:SetTexture(it.icon or "Interface\\Icons\\INV_Misc_QuestionMark")

                local coloredName = addon:FormatQualityName(it.name, it.quality)
                row.title:SetText(coloredName)

                local profTag = ""
                if it.profession then
                    local profColor = "c7a16b"
                    if it.profession == "Skinning" then profColor = "cc9966"
                    elseif it.profession == "Mining" then profColor = "70b0ff"
                    elseif it.profession == "Herbalism" then profColor = "55ee77"
                    elseif it.profession == "Engineering" then profColor = "ffaa33"
                    end
                    profTag = string.format("|cff%s[%s]|r ", profColor, it.profession)
                end

                local totalHarvests = (addon.selectedMob and addon.selectedMob.professions and addon.selectedMob.professions.totalHarvests) or 1
                row.desc:SetText(string.format("%s|cffc7a16b(%d/%d drops)|r", profTag, it.dropLootCount or it.harvestCount or 0, totalHarvests))
                row.value:SetText(string.format("|cffffffff%s|r", it.dropChance or "0%"))
            end

            row:Show()
        else
            row:Hide()
        end
    end
end

-- Toggle window
function addon:ToggleCompendiumWindow()
    local win = self:CreateCompendiumWindow()
    if win:IsShown() then
        win:Hide()
    else
        win:Show()
        if self.UpdateSortButtons then
            self:UpdateSortButtons()
        end
        self:RefreshTreeList()
        if self.QueueUnresolvedCreatureNames then
            self:QueueUnresolvedCreatureNames(false, false)
        end
    end
end

-- Backward compatibility alias
function addon:ToggleLootWindow()
    self:ToggleCompendiumWindow()
end

-------------------------------------------------------------------------------
-- 3. Draggable Minimap Button with Bronze Theme & Addon Compatibility
-------------------------------------------------------------------------------

local MINIMAP_ADDON_NAME = "AzerothCreatureCompendium"
local MINIMAP_ICON_TEXTURE = "Interface\\Icons\\INV_Misc_Book_09"

local function GetMinimapRadius()
    if not Minimap then return 80 end
    local width = Minimap:GetWidth() or 140
    local height = Minimap:GetHeight() or 140
    return ((width + height) / 4) + 4
end

local function UpdateMinimapButtonPosition(btn, angle)
    if not Minimap or not btn or btn:GetParent() ~= Minimap then return end
    local rad = math.rad(angle or 210)
    local radius = GetMinimapRadius()
    local cos = math.cos(rad)
    local sin = math.sin(rad)

    local x, y
    local getShape = _G["GetMinimapShape"]
    local isSquare = type(getShape) == "function" and getShape() == "SQUARE"
    if isSquare then
        local maxCoord = math.max(math.abs(cos), math.abs(sin))
        if maxCoord > 0 then
            x = (cos / maxCoord) * radius
            y = (sin / maxCoord) * radius
        else
            x = cos * radius
            y = sin * radius
        end
    else
        x = cos * radius
        y = sin * radius
    end

    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function PopulateMinimapTooltip(tt)
    if not tt or not tt.AddLine then return end
    tt:AddLine("|cff00ff96Azeroth Creature Compendium|r")
    tt:AddLine("|cffffffffLeft-Click:|r Open Creature Compendium", 0.8, 0.8, 0.8)
    tt:AddLine("|cffffffffRight-Click:|r Addon Settings", 0.8, 0.8, 0.8)
    tt:AddLine("|cffc7a16b(Drag left click to move)|r", 0.6, 0.6, 0.6)
end

local function ApplyBronzeMinimapStyling(btn, iconDB)
    if not btn or btn.accBronzeStyled then return end
    btn.accBronzeStyled = true

    if btn.icon and not btn.Icon then
        btn.Icon = btn.icon
    end

    for i = 1, btn:GetNumRegions() do
        local region = select(i, btn:GetRegions())
        if region and region:IsObjectType("Texture") then
            local layer = region:GetDrawLayer()
            if layer == "OVERLAY" then
                region:SetVertexColor(0.92, 0.76, 0.48)
                btn.border = btn.border or region
            elseif layer == "BACKGROUND" then
                region:SetVertexColor(0.12, 0.10, 0.08, 1)
                btn.background = btn.background or region
            end
        end
    end

    if btn.HookScript then
        btn:HookScript("OnDragStop", function()
            if addon.db and addon.db.settings and iconDB and iconDB.minimapPos then
                addon.db.settings.minimapAngle = iconDB.minimapPos
            end
        end)
    end
end

function addon:RegisterDataBrokerLauncher()
    if self.ldbObject then return self.ldbObject end
    local LibStub = _G["LibStub"]
    if not LibStub or type(LibStub) ~= "table" or not LibStub.GetLibrary then return nil end

    local LDB = LibStub:GetLibrary("LibDataBroker-1.1", true)
    if not LDB then return nil end

    local dataObj = LDB:GetDataObjectByName(MINIMAP_ADDON_NAME)
    if not dataObj then
        dataObj = LDB:NewDataObject(MINIMAP_ADDON_NAME, {
            type = "launcher",
            text = "Azeroth Creature Compendium",
            label = "Creature Compendium",
            icon = MINIMAP_ICON_TEXTURE,
            OnClick = function(_, button)
                if button == "RightButton" then
                    addon:OpenOptions()
                else
                    addon:ToggleCompendiumWindow()
                end
            end,
            OnTooltipShow = function(tt)
                PopulateMinimapTooltip(tt)
            end,
        })
    end

    self.ldbObject = dataObj
    return dataObj
end

function addon:SetMinimapButtonShown(shown)
    local isShown = (shown ~= false)
    if self.db and self.db.settings then
        self.db.settings.showMinimap = isShown
        if self.db.settings.minimapIcon then
            self.db.settings.minimapIcon.hide = not isShown
        end
    end

    if self.ldbIcon then
        if isShown then
            self.ldbIcon:Show(MINIMAP_ADDON_NAME)
        else
            self.ldbIcon:Hide(MINIMAP_ADDON_NAME)
        end
    elseif self.minimapButton then
        if isShown then
            self.minimapButton:Show()
        else
            self.minimapButton:Hide()
        end
    end
end

function addon:CreateMinimapButton()
    if self.minimapButton then return self.minimapButton end

    local ldbObject = self:RegisterDataBrokerLauncher()
    local LibStub = _G["LibStub"]
    local LDBIcon = (LibStub and type(LibStub) == "table" and LibStub.GetLibrary) and LibStub:GetLibrary("LibDBIcon-1.0", true) or nil

    -- 1. Prefer LibDBIcon-1.0 when present in the addon environment (Leatrix Plus, BugSack, MBB, etc.)
    if LDBIcon and ldbObject then
        local s = self.db and self.db.settings
        local iconDB = (s and s.minimapIcon) or {}
        iconDB.hide = (s and s.showMinimap == false) or false
        iconDB.minimapPos = (s and s.minimapAngle) or iconDB.minimapPos or 210
        if s then
            s.minimapIcon = iconDB
        end

        if not LDBIcon:IsRegistered(MINIMAP_ADDON_NAME) then
            LDBIcon:Register(MINIMAP_ADDON_NAME, ldbObject, iconDB)
        end
        self.ldbIcon = LDBIcon

        local ldbBtn = LDBIcon:GetMinimapButton(MINIMAP_ADDON_NAME)
        if ldbBtn then
            ApplyBronzeMinimapStyling(ldbBtn, iconDB)
            self.minimapButton = ldbBtn
            return ldbBtn
        end
    end

    -- 2. Standalone fallback button using standard 3-region LibDBIcon layout (no MaskTexture)
    local btn = CreateFrame("Button", "AzerothCompendiumMinimapButton", Minimap)
    btn:SetSize(32, 32)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")

    -- Solid dark background (standard BACKGROUND region)
    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(21, 21)
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetVertexColor(0.12, 0.10, 0.08, 1)
    bg:SetPoint("CENTER", btn, "CENTER", 0, 0)
    btn.background = bg

    -- Tome icon (named "$parentIcon" and exposed on .icon / .Icon for third-party minimap button managers)
    local icon = btn:CreateTexture("$parentIcon", "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetTexture(MINIMAP_ICON_TEXTURE)
    icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
    icon:SetPoint("CENTER", btn, "CENTER", 0, 0)
    btn.icon = icon
    btn.Icon = icon

    -- Warm bronze tracking border ring (standard OVERLAY region)
    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetSize(52, 52)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0)
    border:SetVertexColor(0.92, 0.76, 0.48)
    btn.border = border

    if ldbObject then
        btn.dataObject = ldbObject
    end

    -- Dragging (skip radial Minimap clamping if reparented into a button bag frame)
    btn:SetScript("OnDragStart", function(b)
        if b:GetParent() ~= Minimap then return end
        b.isDragging = true
        b:SetScript("OnUpdate", function(selfBtn)
            local mx, my = Minimap:GetCenter()
            local px, py = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            px, py = px / scale, py / scale
            local angle = math.deg(math.atan2(py - my, px - mx))
            addon.db.settings.minimapAngle = angle
            UpdateMinimapButtonPosition(selfBtn, angle)
        end)
    end)

    btn:SetScript("OnDragStop", function(b)
        b.isDragging = false
        b:SetScript("OnUpdate", nil)
    end)

    -- Tooltip on Hover
    btn:SetScript("OnEnter", function(b)
        GameTooltip:SetOwner(b, "ANCHOR_LEFT")
        PopulateMinimapTooltip(GameTooltip)
        GameTooltip:Show()
    end)

    btn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    -- Click handler
    btn:SetScript("OnClick", function(b, button)
        if button == "RightButton" then
            addon:OpenOptions()
        else
            addon:ToggleCompendiumWindow()
        end
    end)

    self.minimapButton = btn

    local savedAngle = (self.db and self.db.settings and self.db.settings.minimapAngle) or 210
    UpdateMinimapButtonPosition(btn, savedAngle)

    if self.db and self.db.settings and self.db.settings.showMinimap == false then
        btn:Hide()
    else
        btn:Show()
    end

    return btn
end

-- Initialize on PLAYER_LOGIN
local initFrame = CreateFrame("Frame")
initFrame:RegisterEvent("PLAYER_LOGIN")
initFrame:SetScript("OnEvent", function(self, event)
    addon:CreateMinimapButton()
    self:UnregisterEvent("PLAYER_LOGIN")
end)
