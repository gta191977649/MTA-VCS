function getInteriorPassages()
    local document = xmlLoadFile("zones/interiors/portals.xml", true)
    if not document then return false end
    local routes = {}
    for _, pair in ipairs(xmlNodeGetChildren(document)) do
        local nodes = xmlNodeGetChildren(pair)
        if #nodes == 2 then
            routes[xmlNodeGetAttribute(pair, "id")] = {
                xmlNodeGetAttributes(nodes[1]), xmlNodeGetAttributes(nodes[2]),
                stadiumDay = tonumber(xmlNodeGetAttribute(pair, "stadiumDay")),
            }
        end
    end
    xmlUnloadFile(document)
    return routes
end
