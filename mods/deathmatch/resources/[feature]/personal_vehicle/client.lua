local vehicles={}
function getPlayerPersonalVehicles() return vehicles end
function getPlayerPeronsalVehicles() return vehicles end
function isPersonalVehicle(vehicle)
    return isElement(vehicle) and getElementData(vehicle,"personal_vehicle:id",false)~=false
end
function getGarageScene() return GarageScene end
addEvent("personal_vehicle:profile",true)
addEventHandler("personal_vehicle:profile",resourceRoot,function(data) vehicles=data end,false)
addEventHandler("onClientResourceStart",resourceRoot,function()
    triggerServerEvent("personal_vehicle:ready",resourceRoot)
end)

function getPersonalVehicleName(model)
    local item=PersonalVehicleCatalog[model]
    if not item then return "Unknown vehicle" end
    return exports.frontend:getVcsText(item.textKey) or item.name
end
