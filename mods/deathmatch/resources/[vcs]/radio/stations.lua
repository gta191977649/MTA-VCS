-- IDs 1–9 are the PS2 disc order. Preserve ID 10 for vehicles tuned to Smooth.
RadioStations = {
    "Flash FM", "V-Rock", "Paradise FM", "VCPR", "VCFL", "Wave 103",
    "Fresh 105 FM", "Radio Espantoso", "Emotion 98.3", "Smooth 95.3",
}

function isRadioStation(id)
    return type(id)=="number" and id%1==0 and id>=0 and id<=#RadioStations
end
