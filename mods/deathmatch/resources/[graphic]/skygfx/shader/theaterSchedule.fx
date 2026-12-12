texture ScheduleTexture;

// Keep native geometry, transforms, fog, and depth state for this opaque lightbox.
technique BacklitLetterboard {
    pass P0 {
        Texture[0] = ScheduleTexture;
        ColorOp[0] = SelectArg1;
        ColorArg1[0] = Texture;
        AlphaOp[0] = SelectArg1;
        AlphaArg1[0] = Texture;
        ColorOp[1] = Disable;
        MinFilter[0] = Linear;
        MagFilter[0] = Linear;
        AddressU[0] = Clamp;
        AddressV[0] = Clamp;
    }
}
