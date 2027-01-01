-- Item link text handling. No WoW API calls.
local _, ns = ...

local ItemLink = {}
ns.ItemLink = ItemLink

-- Links read item:itemID:enchant:gem1:gem2:gem3:gem4:suffix:...
-- Blanking the enchant and gems leaves the base item, keeping its item level and bonuses.
function ItemLink.WithoutExtras(link)
    return (link:gsub("item:(%d+):[^:|]*:[^:|]*:[^:|]*:[^:|]*:[^:|]*:", "item:%1::::::", 1))
end

-- The first item link inside some text, such as a slash command's arguments.
function ItemLink.Find(text)
    return text:match("|c[^|]+|Hitem:.-|h.-|h|r") or text:match("|Hitem:.-|h.-|h")
end
