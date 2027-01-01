-- Loads the addon's files in TOC order, the way the game does.
local function files()
    local list = {}
    for line in io.lines("Gearsetter/Gearsetter.toc") do
        local path = line:match("^([^#%s]%S*%.lua)%s*$")
        if path then
            list[#list + 1] = "Gearsetter/" .. path:gsub("\\", "/")
        end
    end
    return list
end

-- pattern picks which files to load. Returns the addon's private table.
return function(pattern)
    local ns = {}
    for _, path in ipairs(files()) do
        if path:match(pattern or ".") then
            assert(loadfile(path))("Gearsetter", ns)
        end
    end
    return ns
end
