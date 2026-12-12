// Suite 317 has one 256x256 front panel. The knobs and bezel stay in the base pass.
texture ScheduleTexture;
sampler Video = sampler_state {
    Texture = <ScheduleTexture>;
    AddressU = Clamp;
    AddressV = Clamp;
    MinFilter = Linear;
    MagFilter = Linear;
};

float4 Glass(float2 uv : TEXCOORD0) : COLOR0 {
    float2 p = uv * 256.0;
    float x = (p.x - 116.5) / 93.0;
    float top = 36.0 + 3.0*x*x;
    float bottom = 223.0 - 12.0*x*x;
    float y = (p.y - top) / (bottom - top);
    float2 q = abs(float2(x, y*2.0-1.0));
    float2 q2 = q*q;
    float2 q4 = q2*q2;
    clip(1.0 - dot(q4*q4, q4));
    return tex2D(Video,float2(x*.5+.5,y));
}

technique TelevisionGlass {
    pass P0 {
        DepthBias = -0.00001;
        ZWriteEnable = false;
        PixelShader = compile ps_2_0 Glass();
    }
}
