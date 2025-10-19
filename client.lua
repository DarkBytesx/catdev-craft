local playerProgress = { level = 1, xp = 0, nextXP = 100 }
local lastProgReceived = 0
local nuiOpen = false
local craftingInProgress = false

-- Helper to load animation dictionary
local function loadAnimDict(dict)
    if not dict then return false end
    if HasAnimDictLoaded(dict) then return true end
    RequestAnimDict(dict)
    local timeout = GetGameTimer() + 2000
    while not HasAnimDictLoaded(dict) and GetGameTimer() < timeout do
        Wait(10)
    end
    return HasAnimDictLoaded(dict)
end

-- Open the crafting NUI
local function openCraftingNUI()
    if nuiOpen then return end
    
    -- Request fresh progress data
    TriggerServerEvent('catdev-craft:getProgress')
    
    -- Wait for progress data
    local timeout = 1000
    local start = GetGameTimer()
    while GetGameTimer() - start < timeout do
        if lastProgReceived > 0 and GetGameTimer() - lastProgReceived < 2000 then
            break
        end
        Wait(10)
    end
    
    nuiOpen = true
    
    -- Send data to NUI first
    SendNUIMessage({
        action = 'openUI',
        playerData = playerProgress,
        recipes = Config.Recipes
    })
    
    -- Then enable focus
    SetNuiFocus(true, true)
end

-- Close the crafting NUI
local function closeCraftingNUI()
    if not nuiOpen then return end
    
    nuiOpen = false
    
    -- Disable focus first
    SetNuiFocus(false, false)
    
    -- Then send close message
    SendNUIMessage({
        action = 'closeUI'
    })
end

-- NUI Callbacks
RegisterNUICallback('closeUI', function(data, cb)
    closeCraftingNUI()
    cb('ok')
end)

RegisterNUICallback('craftItem', function(data, cb)
    if Config.Debug then
        print('[DEBUG] Craft item callback received:', data.recipeKey)
    end
    
    if craftingInProgress then
        if Config.Debug then
            print('[DEBUG] Crafting already in progress')
        end
        cb('error')
        return
    end
    
    -- Validate recipe exists client-side
    if not data.recipeKey or not Config.Recipes[data.recipeKey] then
        if Config.Debug then
            print('[DEBUG] Invalid recipe key:', data.recipeKey)
        end
        cb('error')
        return
    end
    
    if Config.Debug then
        print('[DEBUG] Triggering server event for crafting:', data.recipeKey)
    end
    TriggerServerEvent('catdev-craft:craftItem', data.recipeKey)
    cb('ok')
end)

RegisterNUICallback('cancelCrafting', function(data, cb)
    if craftingInProgress then
        TriggerServerEvent('catdev-craft:cancelCraft')
    end
    cb('ok')
end)

-- ESC key handler
CreateThread(function()
    while true do
        Wait(0)
        if nuiOpen and IsControlJustPressed(0, 322) then -- ESC key
            if craftingInProgress then
                TriggerServerEvent('catdev-craft:cancelCraft')
            else
                closeCraftingNUI()
            end
        end
    end
end)

-- Target / zone for crafting stations
CreateThread(function()
    local mode = Config.Interaction or 'target'

    for _, coords in pairs(Config.CraftingStations) do
        if mode == 'target' then
            -- Use ox_target box zones
            if exports.ox_target then
                exports.ox_target:addBoxZone({
                    coords = coords,
                    size = vec3(2, 2, 2),
                    debug = Config.Debug,
                    options = {
                        {
                            name = "crafting",
                            label = "Open Crafting",
                            icon = "fa-solid fa-hammer",
                            onSelect = function()
                                openCraftingNUI()
                            end
                        }
                    }
                })
            else
                print('[catdev-craft] ox_target not available for target interaction')
            end

        elseif mode == 'marker' then
            -- Marker mode: draw markers and detect keypress
            CreateThread(function()
                while true do
                    local sleep = 1000
                    local ped = PlayerPedId()
                    local pcoords = GetEntityCoords(ped)
                    local md = Config.InteractionOptions.marker
                    for _, mcoords in pairs(Config.CraftingStations) do
                        local dist = #(pcoords - mcoords)
                        if dist < md.drawDistance then
                            sleep = 0
                            DrawMarker(md.type, mcoords.x, mcoords.y, mcoords.z - 1.0, 0,0,0, 0,0,0, md.scale.x, md.scale.y, md.scale.z, md.color.r, md.color.g, md.color.b, md.color.a, false, true, 2, false, nil, nil, false)
                            if dist < md.interactDistance then
                                lib.showTextUI('[E] Open Crafting')
                                if IsControlJustReleased(0, Config.InteractionOptions.key) then
                                    lib.hideTextUI()
                                    openCraftingNUI()
                                end
                            else
                                lib.hideTextUI()
                            end
                        end
                    end
                    Wait(sleep)
                end
            end)

        elseif mode == 'ped' then
            -- Ped interaction: spawn ped and attach ox_target
            CreateThread(function()
                for _, pcoords in pairs(Config.CraftingStations) do
                    local modelName = Config.InteractionOptions.ped.model or 'a_m_m_business_01'
                    local model = type(modelName) == 'string' and GetHashKey(modelName) or tonumber(modelName)

                    if not HasModelLoaded(model) then
                        RequestModel(model)
                        local timeout = GetGameTimer() + 5000
                        while not HasModelLoaded(model) and GetGameTimer() < timeout do
                            Wait(10)
                        end
                    end

                    if HasModelLoaded(model) then
                        local ped = CreatePed(4, model, pcoords.x, pcoords.y, pcoords.z - 1.0, Config.InteractionOptions.ped.heading or 0.0, false, true)
                        SetEntityInvincible(ped, true)
                        FreezeEntityPosition(ped, true)
                        SetBlockingOfNonTemporaryEvents(ped, true)

                        -- Make the ped perform the repair animation
                        local dict, anim = 'mini@repair', 'fixing_a_ped'
                        if loadAnimDict(dict) then
                            TaskPlayAnim(ped, dict, anim, 8.0, -8.0, -1, 1, 0, false, false, false)
                        else
                            TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_VEHICLE_MECHANIC', 0, true)
                        end

                        SetModelAsNoLongerNeeded(model)

                        if exports.ox_target then
                            local td = Config.InteractionOptions.targetDistance or 1.2
                            exports.ox_target:addTargetEntity(ped, {
                                options = {
                                    {
                                        name = 'crafting',
                                        label = 'Open Crafting',
                                        icon = 'fa-solid fa-hammer',
                                        onSelect = openCraftingNUI
                                    }
                                },
                                distance = td
                            })
                        end
                    else
                        print('[catdev-craft] Failed to load ped model', tostring(modelName))
                    end
                end
            end)
        end
    end
end)

-- Run NUI progress bar ONLY (no ox_lib progress)
RegisterNetEvent('catdev-craft:doProgress')
AddEventHandler('catdev-craft:doProgress', function(progressData, recipeKey)
    craftingInProgress = true
    local cancelled = false
    
    -- Send crafting start to NUI
    local recipe = Config.Recipes[recipeKey]
    if recipe then
        SendNUIMessage({
            action = 'startCrafting',
            recipe = recipe,
            duration = progressData.duration or 5000
        })
    end
    
    local ped = PlayerPedId()
    local duration = progressData.duration or 5000
    local startTime = GetGameTimer()

    -- Play crafting animation
    local dict, anim = 'mini@repair', 'fixing_a_ped'
    if loadAnimDict(dict) then
        TaskPlayAnim(ped, dict, anim, 8.0, -8.0, -1, 1, 0, false, false, false)
    else
        TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_VEHICLE_MECHANIC', 0, true)
    end

    -- Wait for the duration with cancel check
    while GetGameTimer() - startTime < duration do
        Wait(100)
        
        -- Check if crafting was cancelled
        if not craftingInProgress then
            cancelled = true
            break
        end
    end

    -- Clear animation
    ClearPedTasks(ped)
    
    if cancelled then
        -- Hide the NUI progress overlay
        SendNUIMessage({
            action = 'stopCrafting',
            success = false,
            message = 'Crafting cancelled'
        })
        
        -- Notify server that crafting was cancelled
        TriggerServerEvent('catdev-craft:progressResult', recipeKey, true)
    else
        -- Hide the NUI progress overlay
        SendNUIMessage({
            action = 'stopCrafting',
            success = true,
            message = 'Crafting completed!'
        })
        
        -- Notify server that crafting completed
        TriggerServerEvent('catdev-craft:progressResult', recipeKey, false)
    end
    
    craftingInProgress = false
end)

-- Receive progress data from server
RegisterNetEvent('catdev-craft:sendProgress')
AddEventHandler('catdev-craft:sendProgress', function(level, xp, nextXP)
    playerProgress.level = level or 1
    playerProgress.xp = xp or 0
    playerProgress.nextXP = nextXP or 100
    lastProgReceived = GetGameTimer()
    
    -- Update NUI if open
    if nuiOpen then
        SendNUIMessage({
            action = 'updateProgress',
            playerData = playerProgress
        })
    end
end)

-- Handle crafting cancellation
RegisterNetEvent('catdev-craft:cancelCraft')
AddEventHandler('catdev-craft:cancelCraft', function()
    craftingInProgress = false
    local ped = PlayerPedId()
    ClearPedTasks(ped)
    
    SendNUIMessage({
        action = 'stopCrafting',
        success = false,
        message = 'Crafting cancelled'
    })
end)

-- ESX player loaded event
RegisterNetEvent('esx:playerLoaded')
AddEventHandler('esx:playerLoaded', function(_xPlayer)
    Wait(200)
    TriggerServerEvent('catdev-craft:getProgress')
end)

-- Command for testing (remove in production)
if Config.Debug then
    RegisterCommand('testcraft', function()
        openCraftingNUI()
    end, false)
end