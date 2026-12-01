-- Section "equipment": what the character wears and carries in the equipped bag slots.

local _, Almanac = ...
local call = Almanac.call

local SLOTS = {
    [0] = "Ammo", "Head", "Neck", "Shoulder", "Shirt", "Chest", "Waist", "Legs", "Feet", "Wrist", "Hands",
    "Finger1", "Finger2", "Trinket1", "Trinket2", "Back", "MainHand", "OffHand", "Ranged", "Tabard",
}
local LAST_EQUIPPED = 19

-- The inventory slots to read: the worn gear (0-19), then the equipped bags, whose inventory slots the game gives by bag
-- number (this client keeps them from CONTAINER_BAG_OFFSET = 30 on, not right after the gear).
local function slotList()
    local list = {}
    for slot = 0, LAST_EQUIPPED do list[#list + 1] = { slot = slot, name = SLOTS[slot] } end
    local count = _G.NUM_TOTAL_EQUIPPED_BAG_SLOTS or _G.NUM_BAG_SLOTS or 4
    for bag = 1, count do
        local slot = call("C_Container.ContainerIDToInventoryID", bag) or ((_G.CONTAINER_BAG_OFFSET or 30) + bag)
        list[#list + 1] = { slot = slot, name = "Bag" .. bag }
    end
    return list
end

Almanac.RegisterSection("equipment", function()
    local items = {}
    for _, entry in ipairs(slotList()) do
        local slot = entry.slot
        local link = call("GetInventoryItemLink", "player", slot)
        if link then
            local itemID, enchant, gems = Almanac.itemString(link)
            local current, maximum = call("GetInventoryItemDurability", slot)
            items[#items + 1] = {
                slot = slot, slotName = entry.name,
                itemID = call("GetInventoryItemID", "player", slot) or itemID,
                name = Almanac.linkName(link), link = link,
                quality = call("GetInventoryItemQuality", "player", slot),
                count = call("GetInventoryItemCount", "player", slot),
                itemLevel = call("C_Item.GetDetailedItemLevelInfo", link),
                enchantID = enchant, gems = (gems and #gems > 0) and gems or nil, -- (no item string: no gems either)
                durability = current and { current = current, max = maximum } or nil,
                broken = call("GetInventoryItemBroken", "player", slot) or nil,
            }
        end
    end
    local average, equipped = call("GetAverageItemLevel")
    return { items = items, averageItemLevel = average, equippedItemLevel = equipped }
end)
