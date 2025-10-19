local function dbg(...)
    if Config and Config.Debug then
        local args = {...}
        for i=1,#args do args[i] = tostring(args[i]) end
        print('[catdev-craft] ' .. table.concat(args, ' '))
    end
end

-- Player progress stored keyed by ESX identifier (persistent across reconnects)
local playerProgress = {}

-- Active crafting sessions to prevent exploits
local activeCrafting = {}

local function getIdentifierFromSource(src)
    if not ESX then return tostring(src) end
    local xPlayer = ESX.GetPlayerFromId(src)
    if xPlayer and xPlayer.identifier then
        return xPlayer.identifier
    end
    -- fallback to source string if identifier not available
    return tostring(src)
end

local function ensurePlayerProgress(srcOrIdentifier)
    local id
    if type(srcOrIdentifier) == 'number' then
        id = getIdentifierFromSource(srcOrIdentifier)
    else
        id = tostring(srcOrIdentifier)
    end
    if not playerProgress[id] then
        playerProgress[id] = { level = 1, xp = 0 }
    end
    return playerProgress[id]
end

local function xpForNextLevel(level)
    -- baseXP * level (simple scaling)
    local base = (Config and Config.Leveling and Config.Leveling.baseXP) or 100
    -- If maxLevel is set and we're at or above it, there's no next level
    local maxL = (Config and Config.Leveling and Config.Leveling.maxLevel) or nil
    if maxL and level >= maxL then
        return nil
    end
    return base * level
end

-- Server callback: return player's level/xp
RegisterNetEvent('catdev-craft:getProgress')
AddEventHandler('catdev-craft:getProgress', function()
    local src = source
    local prog = ensurePlayerProgress(src)
    TriggerClientEvent('catdev-craft:sendProgress', src, prog.level, prog.xp, xpForNextLevel(prog.level))
end)

-- Persistence helpers (progress.json in resource folder)
local progressFileName = 'progress.json'
local function saveProgressToFile()
    local resource = GetCurrentResourceName()
    local out = {}
    for src, prog in pairs(playerProgress) do
        out[tostring(src)] = prog
    end
    local ok, encoded = pcall(function() return json.encode(out) end)
    if ok and encoded then
        local saved = SaveResourceFile(resource, progressFileName, encoded, -1)
        dbg('Saved progress to', progressFileName, 'success=', tostring(saved))
        return saved
    else
        dbg('Failed to encode progress for saving')
        return false
    end
end

local function loadProgressFromFile()
    local resource = GetCurrentResourceName()
    local content = LoadResourceFile(resource, progressFileName)
    if not content or content == '' then
        dbg('No progress file found, starting fresh')
        return false
    end
    local ok, decoded = pcall(function() return json.decode(content) end)
    if not ok or type(decoded) ~= 'table' then
        dbg('Failed to decode progress file, ignoring')
        return false
    end
    -- Keys are identifiers (strings) – store directly
    for k, v in pairs(decoded) do
        playerProgress[tostring(k)] = v
    end
    dbg('Loaded progress from', progressFileName)
    return true
end

-- Load progress when this resource starts and save when it stops
AddEventHandler('onResourceStart', function(resourceName)
    if resourceName == GetCurrentResourceName() then
        loadProgressFromFile()
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName == GetCurrentResourceName() then
        saveProgressToFile()
    end
end)

-- Validate recipe and requirements server-side
local function validateCraftRequest(src, recipeKey)
    -- Check if player exists
    local xPlayer = ESX.GetPlayerFromId(src)
    if not xPlayer then
        dbg('Player not found:', src)
        return false, 'Player not found'
    end

    -- Check if recipe exists
    local recipe = Config.Recipes[recipeKey]
    if not recipe then
        dbg('Invalid recipe:', recipeKey)
        return false, 'Invalid recipe'
    end

    -- Check if player is already crafting
    if activeCrafting[src] then
        dbg('Player already crafting:', src)
        return false, 'Already crafting'
    end

    -- Check level requirement
    local prog = ensurePlayerProgress(src)
    local reqLevel = recipe.level or 1
    if prog.level < reqLevel then
        dbg('Player level too low:', src, prog.level, reqLevel)
        return false, 'Your crafting level is too low'
    end

    -- Check inventory requirements
    if not exports.ox_inventory then
        dbg('ox_inventory not available')
        return false, 'Inventory system not available'
    end

    for _, req in ipairs(recipe.requirements) do
        local count = exports.ox_inventory:Search(src, 'count', req.item) or 0
        if count < req.count then
            dbg('Missing ingredient:', src, req.item, 'needed:', req.count, 'has:', count)
            return false, 'Missing ingredients: ' .. req.item
        end
    end

    -- Check if player can carry the output
    local canCarry = exports.ox_inventory:CanCarryItem(src, recipe.output.item, recipe.output.count)
    if not canCarry then
        dbg('Cannot carry output:', src, recipe.output.item)
        return false, 'Cannot carry crafted item (inventory full)'
    end

    return true, 'Valid'
end

RegisterNetEvent("catdev-craft:craftItem")
AddEventHandler("catdev-craft:craftItem", function(recipeKey)
    local src = source
    dbg('Craft request from', src, 'recipe:', recipeKey)

    -- Validate the craft request
    local valid, message = validateCraftRequest(src, recipeKey)
    if not valid then
        return TriggerClientEvent('ox_lib:notify', src, {
            type = 'error',
            description = message
        })
    end

    local recipe = Config.Recipes[recipeKey]
    
    -- Mark player as crafting to prevent spam
    activeCrafting[src] = {
        recipeKey = recipeKey,
        startTime = GetGameTimer(),
        cancelled = false
    }

    dbg('Starting craft progress for', src, 'recipe:', recipeKey)
    local progressData = {
        duration = recipe.duration,
        label = 'Crafting '..recipe.label,
        useWhileDead = false,
        canCancel = true
    }

    -- Tell the client to run the progress bar and report back
    TriggerClientEvent('catdev-craft:doProgress', src, progressData, recipeKey)
end)

-- Continuation after client-side progress finishes
RegisterNetEvent('catdev-craft:progressResult')
AddEventHandler('catdev-craft:progressResult', function(recipeKey, cancelled)
    local src = source
    dbg('Progress result from', src, 'recipe:', recipeKey, 'cancelled:', tostring(cancelled))

    -- Check if there's an active crafting session
    if not activeCrafting[src] then
        dbg('No active crafting session for', src)
        return
    end

    -- Verify the recipe matches
    if activeCrafting[src].recipeKey ~= recipeKey then
        dbg('Recipe mismatch for', src, 'expected:', activeCrafting[src].recipeKey, 'got:', recipeKey)
        activeCrafting[src] = nil
        return
    end

    -- Clear crafting state
    activeCrafting[src] = nil

    if cancelled then
        dbg('Player cancelled crafting', src)
        return TriggerClientEvent('ox_lib:notify', src, {
            type = 'error',
            description = 'Crafting cancelled'
        })
    end

    -- Re-validate the craft (anti-cheat)
    local valid, message = validateCraftRequest(src, recipeKey)
    if not valid then
        dbg('Craft validation failed after progress:', src, message)
        return TriggerClientEvent('ox_lib:notify', src, {
            type = 'error',
            description = 'Crafting failed: ' .. message
        })
    end

    local recipe = Config.Recipes[recipeKey]

    -- Remove ingredients first
    local ingredientsRemoved = {}
    for _, req in ipairs(recipe.requirements) do
        local success, response = exports.ox_inventory:RemoveItem(src, req.item, req.count)
        if not success then
            dbg('Failed to remove ingredient:', src, req.item, response)
            -- Restore previously removed ingredients
            for _, restored in ipairs(ingredientsRemoved) do
                exports.ox_inventory:AddItem(src, restored.item, restored.count)
            end
            return TriggerClientEvent('ox_lib:notify', src, {
                type = 'error',
                description = 'Crafting failed: Could not consume ingredients'
            })
        end
        table.insert(ingredientsRemoved, { item = req.item, count = req.count })
    end

    -- Add the crafted item
    local success, response = exports.ox_inventory:AddItem(src, recipe.output.item, recipe.output.count)
    if not success then
        dbg('Failed to add crafted item:', src, recipe.output.item, response)
        -- Restore ingredients
        for _, restored in ipairs(ingredientsRemoved) do
            exports.ox_inventory:AddItem(src, restored.item, restored.count)
        end
        return TriggerClientEvent('ox_lib:notify', src, {
            type = 'error',
            description = 'Crafting failed: Could not add crafted item'
        })
    end

    dbg('Crafting completed successfully for', src, 'recipe:', recipeKey)
    
    -- Award XP
    local prog = ensurePlayerProgress(src)
    local gained = recipe.xp or 0
    if gained > 0 then
        local nextXP = xpForNextLevel(prog.level)
        if nextXP then
            prog.xp = prog.xp + gained
            local leveled = false
            local maxL = (Config and Config.Leveling and Config.Leveling.maxLevel) or nil
            
            -- Check for level ups
            while true do
                local needed = xpForNextLevel(prog.level)
                if not needed or prog.xp < needed then break end
                if maxL and prog.level >= maxL then break end
                
                prog.xp = prog.xp - needed
                prog.level = prog.level + 1
                leveled = true
            end
            
            dbg('Awarded XP to', src, 'gained:', gained, 'new level:', prog.level, 'xp:', prog.xp)
            
            -- Update client progress
            TriggerClientEvent('catdev-craft:sendProgress', src, prog.level, prog.xp, xpForNextLevel(prog.level))
            
            if leveled then
                TriggerClientEvent('ox_lib:notify', src, { 
                    type = 'success', 
                    description = 'Level Up! You are now level ' .. prog.level 
                })
            end
            
            -- Save progress
            saveProgressToFile()
        end
    end

    -- Success notification
    TriggerClientEvent('ox_lib:notify', src, {
        type = 'success',
        description = 'Successfully crafted ' .. recipe.label .. (gained > 0 and (' (+' .. gained .. ' XP)') or '')
    })
end)

-- Handle crafting cancellation
RegisterNetEvent('catdev-craft:cancelCraft')
AddEventHandler('catdev-craft:cancelCraft', function()
    local src = source
    dbg('Craft cancel request from', src)
    
    -- Check if player is actually crafting
    if not activeCrafting[src] then
        dbg('No active crafting session to cancel for', src)
        return
    end
    
    -- Mark as cancelled
    activeCrafting[src].cancelled = true
    dbg('Marked crafting as cancelled for', src)
    
    -- Tell client to cancel
    TriggerClientEvent('catdev-craft:cancelCraft', src)
end)

-- Clean up disconnected players
AddEventHandler('playerDropped', function(reason)
    local src = source
    activeCrafting[src] = nil
end)

-- Auto-save progress every 5 minutes
CreateThread(function()
    while true do
        Wait(300000) -- 5 minutes
        saveProgressToFile()
    end
end)