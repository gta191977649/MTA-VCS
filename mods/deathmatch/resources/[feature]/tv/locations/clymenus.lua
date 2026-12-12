-- The existing TV face shares an atlas with the cabinet. Cover only its glass.
Television.Register("clymenus",{
    interior=27,house="clymenus",memoirs=true,
    interaction={261.4172,-172.9441,28.9532},
    screen={id="nbw_sh_int",center={262.412,-173.382,28.929},normal={-.939,.344},width=1.20,height=.679},
    places={
        -- Two separate two-seat couches flank the glass table.
        {position={257.61,-172.90,29.075},exit={257.85,-172.85,28.91},heading=282},
        {position={257.85,-174.00,29.075},exit={258.12,-173.95,28.91},heading=282},
        {position={258.37,-170.73,29.075},exit={258.63,-170.93,28.91},heading=227,side=-1},
        {position={259.10,-169.91,29.075},exit={259.38,-170.16,28.91},heading=227,side=-1},
        {position={260.24,-174.03,28.91},standing=true,side=-1},
        {position={261.05,-171.22,28.91},standing=true}
    }
})
