-- =============================================================================
-- Shadsun Quest Export — GuideEngine/RegistryData.lua
-- Created by Tarak Ben Abda – décembre 2026
-- FR : Registre sémantique du contrat #SQE-GUIDE-PACK v1. FICHIER GÉNÉRÉ
--      depuis schemas/registry-v1.json par tools/gen_registry_lua.py : ne pas
--      le modifier à la main (les tests vérifient qu'il est identique).
-- EN : Semantic registry of the pack contract. GENERATED from
--      schemas/registry-v1.json; do not edit by hand.
-- =============================================================================

local _, addon = ...
local A = function(t) return setmetatable(t, addon.Json.ARRAY) end
local O = function(t) return setmetatable(t, addon.Json.OBJECT) end

addon.REGISTRY = O{
    about = "Registre sémantique du contrat #SQE-GUIDE-PACK v1 (actions, conditions, coordonnées, états). Source unique pour GuideEngine/Schema.lua et tools/sqe_pack.py. Created by Tarak Ben Abda.",
    actionCommon = O{
        completion = "completion",
        eligibility = "condition",
        extensions = "object",
        id = "string",
        optional = "bool",
        source = "string",
        text = "string",
        textKey = "textKey",
        type = "string",
        verification = "string",
    },
    actions = O{
        acceptQuest = O{
            completion = "observed",
            params = O{
                coords = "coords",
                npc = "npc",
                questId = "questId",
            },
            required = A{"questId"},
            v1 = "accept",
        },
        bankHint = O{
            completion = "manual",
            params = O{
                coords = "coords",
                itemId = "itemId",
            },
            required = A{},
            v1 = "shop",
        },
        bindHearthstone = O{
            completion = "observed",
            params = O{
                coords = "coords",
                destination = "string",
                npc = "npc",
            },
            required = A{"destination"},
            v1 = "talk",
        },
        collectItem = O{
            completion = "observed",
            params = O{
                coords = "coords",
                count = "int",
                itemId = "itemId",
                questId = "questId",
                sources = "npcList",
            },
            required = A{"itemId"},
            v1 = "loot",
        },
        discoverFlight = O{
            completion = "observed",
            params = O{
                coords = "coords",
                mapId = "mapId",
                node = "string",
                nodeId = "int",
                npc = "npc",
            },
            required = A{"node"},
            v1 = "fly",
        },
        dungeonHint = O{
            completion = "manual",
            params = O{
                instance = "string",
                mapId = "mapId",
            },
            required = A{},
            v1 = "note",
        },
        enterZone = O{
            completion = "observed",
            params = O{
                coords = "coords",
                mapId = "mapId",
            },
            required = A{"mapId"},
            v1 = "go",
        },
        equipmentHint = O{
            completion = "manual",
            params = O{
                itemId = "itemId",
                slot = "string",
            },
            required = A{},
            v1 = "note",
        },
        fly = O{
            completion = "arrival_zone",
            params = O{
                coords = "coords",
                from = "string",
                to = "string",
                toMapId = "mapId",
            },
            required = A{"toMapId"},
            v1 = "fly",
        },
        interact = O{
            completion = "manual",
            params = O{
                coords = "coords",
                npc = "npc",
                object = "string",
            },
            required = A{},
            v1 = "talk",
        },
        inventoryCheck = O{
            completion = "observed",
            params = O{
                count = "int",
                itemId = "itemId",
            },
            required = A{"itemId"},
            v1 = "note",
        },
        manual = O{
            completion = "manual",
            params = O{
                sensitive = "bool",
            },
            required = A{},
            v1 = "note",
        },
        navigate = O{
            completion = "arrival",
            params = O{
                alternatives = "coordsList",
                coords = "coords",
                landmarkKey = "textKey",
                waypoints = "coordsList",
            },
            required = A{},
            v1 = "go",
        },
        note = O{
            completion = "manual",
            params = O{},
            required = A{},
            v1 = "note",
        },
        questObjective = O{
            completion = "observed",
            params = O{
                coords = "coords",
                count = "int",
                itemId = "itemId",
                objectiveIndex = "int",
                questId = "questId",
                targets = "npcList",
            },
            required = A{"questId"},
            v1 = "kill",
        },
        reputation = O{
            completion = "observed",
            params = O{
                factionId = "int",
                standing = "int",
            },
            required = A{"factionId", "standing"},
            v1 = "note",
        },
        spellHint = O{
            completion = "manual",
            params = O{
                spell = "string",
                spellId = "int",
            },
            required = A{},
            v1 = "note",
        },
        target = O{
            completion = "manual",
            params = O{
                coords = "coords",
                targets = "npcList",
            },
            required = A{"targets"},
            v1 = "kill",
        },
        timer = O{
            completion = "manual",
            params = O{
                seconds = "int",
            },
            required = A{"seconds"},
            v1 = "note",
        },
        trainSkill = O{
            completion = "observed_or_manual",
            params = O{
                coords = "coords",
                level = "int",
                npc = "npc",
                skill = "string",
                spellId = "int",
            },
            required = A{},
            v1 = "train",
        },
        transport = O{
            completion = "arrival_zone",
            params = O{
                connectionId = "string",
                coords = "coords",
                mode = "transportMode",
                to = "string",
                toMapId = "mapId",
            },
            required = A{"mode", "toMapId"},
            v1 = "boat",
        },
        turnInQuest = O{
            completion = "observed",
            params = O{
                coords = "coords",
                npc = "npc",
                questId = "questId",
                rewardChoice = "int",
            },
            required = A{"questId"},
            v1 = "turnin",
        },
        useHearthstone = O{
            completion = "arrival_zone",
            params = O{
                destination = "string",
                toMapId = "mapId",
            },
            required = A{},
            v1 = "hearth",
        },
        useItem = O{
            completion = "manual",
            params = O{
                coords = "coords",
                itemId = "itemId",
                questId = "questId",
            },
            required = A{"itemId"},
            v1 = "use",
        },
        vendorHint = O{
            completion = "manual",
            params = O{
                coords = "coords",
                itemId = "itemId",
                npc = "npc",
            },
            required = A{},
            v1 = "shop",
        },
        waypoint = O{
            completion = "arrival",
            params = O{
                coords = "coords",
                landmarkKey = "textKey",
            },
            required = A{"coords"},
            v1 = "go",
        },
        xp = O{
            completion = "observed",
            params = O{
                level = "int",
            },
            required = A{"level"},
            v1 = "note",
        },
    },
    completionModes = A{"observed", "manual", "arrival", "arrival_zone", "observed_or_manual"},
    conditions = O{
        all = O{
            params = O{
                args = "conditionList",
            },
            required = A{"args"},
        },
        any = O{
            params = O{
                args = "conditionList",
            },
            required = A{"args"},
        },
        classIs = O{
            params = O{
                class = "string",
                classes = "stringList",
            },
            required = A{},
        },
        cooldownReady = O{
            params = O{
                itemId = "itemId",
                spellId = "int",
            },
            required = A{},
        },
        dependencyComplete = O{
            params = O{
                ref = "ref",
            },
            required = A{"ref"},
        },
        factionIs = O{
            params = O{
                faction = "faction",
            },
            required = A{"faction"},
        },
        ["false"] = O{
            params = O{},
            required = A{},
        },
        flightKnown = O{
            params = O{
                node = "string",
            },
            required = A{"node"},
        },
        hasAura = O{
            params = O{
                spellId = "int",
            },
            required = A{"spellId"},
        },
        hearthDestinationIs = O{
            params = O{
                destination = "string",
            },
            required = A{"destination"},
        },
        hearthDestinationKnown = O{
            params = O{},
            required = A{},
        },
        inZone = O{
            params = O{
                mapId = "mapId",
            },
            required = A{"mapId"},
        },
        itemCountAtLeast = O{
            params = O{
                count = "int",
                itemId = "itemId",
            },
            required = A{"itemId"},
        },
        levelAtLeast = O{
            params = O{
                level = "int",
            },
            required = A{"level"},
        },
        levelAtMost = O{
            params = O{
                level = "int",
            },
            required = A{"level"},
        },
        modeIs = O{
            params = O{
                mode = "string",
            },
            required = A{"mode"},
        },
        ["not"] = O{
            params = O{
                arg = "condition",
            },
            required = A{"arg"},
        },
        questAvailable = O{
            params = O{
                questId = "questId",
            },
            required = A{"questId"},
        },
        questComplete = O{
            params = O{
                questId = "questId",
            },
            required = A{"questId"},
        },
        questInLog = O{
            params = O{
                questId = "questId",
            },
            required = A{"questId"},
        },
        questObjectiveComplete = O{
            params = O{
                objectiveIndex = "int",
                questId = "questId",
            },
            required = A{"questId", "objectiveIndex"},
        },
        questTurnedIn = O{
            params = O{
                questId = "questId",
            },
            required = A{"questId"},
        },
        raceIs = O{
            params = O{
                race = "string",
                races = "stringList",
            },
            required = A{},
        },
        skillAtLeast = O{
            params = O{
                level = "int",
                skill = "string",
            },
            required = A{"skill", "level"},
        },
        ["true"] = O{
            params = O{},
            required = A{},
        },
    },
    coordinateKinds = O{
        instance = O{
            requires = A{"system", "unit", "instanceId", "x", "y"},
        },
        map_normalized = O{
            range = A{0, 1},
            requires = A{"mapId", "x", "y"},
        },
        map_percent = O{
            range = A{0, 100},
            requires = A{"mapId", "x", "y"},
        },
        unknown = O{
            requires = A{},
        },
        world = O{
            requires = A{"system", "unit", "x", "y"},
        },
    },
    factions = A{"Alliance", "Horde", "Neutral"},
    limits = O{
        maxDepth = 64,
        maxFragmentBytes = 262144,
        maxLoopIterations = 100,
        maxPrerequisites = 64,
        maxStringBytes = 65536,
        maxTargets = 8,
        maxTransactionBytes = 33554432,
    },
    parallelKinds = A{"none", "persistent", "group"},
    paramTypes = A{"string", "textKey", "int", "number", "bool", "mapId", "questId", "itemId", "coords", "coordsList", "npc", "npcList", "condition", "stringList", "faction", "transportMode"},
    patchOps = A{"CHECKPOINT", "INSERT_BEFORE", "INSERT_AFTER", "REPLACE", "SKIP", "MOVE", "OPTIONAL", "WAYPOINT", "REQUIRE", "NOTE", "RESUME"},
    radiusUnits = A{"yards", "map_percent", "world_units"},
    registryVersion = 1,
    stepStates = A{"pending", "active", "complete_observed", "complete_manual", "skipped_inapplicable", "skipped_manual", "blocked", "unknown", "optional_pending", "failed"},
    transportModes = A{"boat", "zeppelin", "tram", "portal", "other"},
    verification = A{"verified", "unverified", "estimated", "unknown"},
}
