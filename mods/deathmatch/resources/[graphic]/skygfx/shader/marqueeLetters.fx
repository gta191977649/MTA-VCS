// Both original overlapping lettering meshes keep their native lifetime and geometry.
technique HidePrintedLetters {
    pass P0 { ColorWriteEnable=0; ZWriteEnable=False; }
}
