-- Stable IDs, independent of display order. SAFEHOU_830 supplies the four VCS homes.
-- Floors follow the converted collision/ENEX catalog, not the original SCM ped Z.
Houses = {
    barracks = {name="Fort Baxter Barracks", price=5000, route="ARMYH",
        buy={-1648.87,-260.0,14.33}, save={-1645.749,-285.766,15.27},
        spawn={-1645.749,-284.766,15.27,20.5123}, interior=88, dimension=0},
    bayshore = {name="101 Bayshore Avenue", price=10000, route="SFDOCK", garage=913, exit={-807.348,-1178.505,13.56519},
        buy={-812.22,-1186.5,10.87}, save={-817.5618,-1181.4255,13.5652},
        spawn={-816.5618,-1181.4255,13.5652,288}, interior=25, dimension=0},
    ocean_view = {name="Ocean View Hotel - Suite 317", price=20000, route="VC_HOTELSUITE",
        buy={231.7,-1278.35,11.888}, save={230,-1267,19.91725},
        spawn={230,-1266,19.91725,167}, interior=182, dimension=0},
    compound = {name="The Compound", price=30000, route="COMPO", garage=914, exit={-1076.3263,358.0935,11.67881},
        buy={-1081.5,358.1629,11.07737}, save={-1073.2482,353.3371,11.67881},
        spawn={-1072.2482,353.3371,11.67881,45}, interior=91, dimension=0},
    standing_vice_point = {name="Standing Vice Point", price=35000, route="VC_STANDING_VICE_POINT",
        radio={speaker={583.411424,-359.855450,41.899573}, interaction={583.670532,-359.348633,41.837502}, defaultStation=6},
        buy={544.4,-196.4,13.637}, save={580.006470,-358.399292,41.837502},
        spawn={577,-360,41.688,90}, interior=212, dimension=0},
    clymenus = {name="The Clymenus Suite", price=50000, route="SAFE_BEACH", garage=915, exit={251.3438,-162.0632,28.76318},
        radio={speaker={248.29,-176.33,33.35}, interaction={248.53,-175.67,33.36}, defaultStation=6},
        buy={261.8,-172.0,11.44189}, save={255.6124,-176.7641,28.76318},
        spawn={254.6124,-176.7641,28.76318,237.9043}, interior=27, dimension=0},
}
HouseOrder = {"barracks","bayshore","ocean_view","compound","standing_vice_point","clymenus"}

function getSafeHouseOwner(player)
    local account = getPlayerAccount(player)
    return account and not isGuestAccount(account) and "account/"..getAccountName(account) or false
end

-- Exterior purchase shots are independent of the buyer's heading and room.
HousePurchaseCameras = {
    barracks={from={-1643,-244,21},to={-1644,-248,20},target={-1649,-260,16}},
    bayshore={from={-795,-1162,20},to={-798,-1167,18},target={-816,-1185,14}},
    ocean_view={from={256,-1301,20},to={251,-1295,19},target={230,-1276,20}},
    compound={from={-1102,331,20},to={-1095,335,18},target={-1073,356,16}},
    standing_vice_point={from={616,-422,53},to={606,-402,46},target={579,-367,41}},
    clymenus={from={300,-230,42},to={295,-225,48},target={255,-176,43}},
}
for _,shot in pairs(HousePurchaseCameras) do shot.fallback=shot.from end
