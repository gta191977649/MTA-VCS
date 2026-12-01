addEventHandler("onClientResourceStart", resourceRoot, function()
    triggerServerEvent("account:ready", resourceRoot)
end)
