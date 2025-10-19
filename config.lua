Config = {}

-- Enable debug prints on the server (set to false in production)
Config.Debug = true

-- Leveling configuration
Config.Leveling = {
    baseXP = 100, -- XP required for level 1 -> 2 (multiplied by current level)
    maxLevel = 10, -- maximum achievable crafting level
}

Config.Recipes = {
    ["bandage"] = {
        label = "Bandage",
        duration = 99000, -- time in ms
        level = 1,
        xp = 20,
        requirements = {
            { item = "water", count = 1 },
            { item = "burger", count = 1 }
        },
        output = { item = "bandage", count = 1 }
    },
    ["water"] = {
        label = "Water Bottle",
        duration = 3000,
        level = 2,
        xp = 15,
        requirements = {
            { item = "burger", count = 2 }
        },
        output = { item = "water", count = 2 }
    },
    ["oricalkum"] = {
        label = "Oricalkum",
        duration = 8000,
        level = 3,
        xp = 50,
        requirements = {
            { item = "water", count = 3 },
            { item = "bandage", count = 2 }
        },
        output = { item = "oricalkum", count = 1 }
    },
    ["burger"] = {
        label = "Burger",
        duration = 4000,
        level = 4,
        xp = 30,
        requirements = {
            { item = "water", count = 2 },
            { item = "bandage", count = 1 }
        },
        output = { item = "burger", count = 1 }
    },
    ["sprunk"] = {
        label = "Sprunk",
        duration = 3000,
        level = 5,
        xp = 25,
        requirements = {
            { item = "water", count = 1 },
            { item = "oricalkum", count = 1 }
        },
        output = { item = "sprunk", count = 1 }
    }
}

Config.CraftingStations = {
    vector3(213.1084, -896.4910, 30.6926), -- coords of a crafting table
}

-- Interaction mode: 'target' (ox_target), 'marker' (3D marker + keypress), or 'ped' (NPC + target zone)
Config.Interaction = 'target' -- change to 'target' or 'ped' if desired

Config.InteractionOptions = { 
    ped = {
        model = 'a_m_m_business_01', -- ped model to spawn
        heading = 237.5264
    },
    targetDistance = 1.2,
    marker = {
        type = 27,
        scale = vec3(1.0, 1.0, 1.0),
        color = { r = 100, g = 255, b = 218, a = 150 },
        drawDistance = 2.0,
        interactDistance = 1.5
    },
    key = 38 -- default E key
}