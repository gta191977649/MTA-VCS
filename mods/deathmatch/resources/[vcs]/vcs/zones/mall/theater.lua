addEventHandler("onResourceStart", resourceRoot, function()
    local interior = resolveInteriorScope(0, 3090)
    if not interior then return end

    local projectionist = createPed(153, 421.58, 1036.46, -194.08, 0)
    if not projectionist then return end
    setElementInterior(projectionist, interior)
    setElementFrozen(projectionist, true)
    setPedAnimation(projectionist, "MISC", "Seat_talk_01", -1, true, false, false, false)
end)
