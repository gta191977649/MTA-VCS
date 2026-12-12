texture Panel < string textureState="0,Texture"; >;
texture ScheduleTexture;
sampler Base = sampler_state { Texture=(Panel); MinFilter=Linear; MagFilter=Linear; };
sampler Letters = sampler_state { Texture=(ScheduleTexture); MinFilter=Linear; MagFilter=Linear; AddressU=Clamp; AddressV=Clamp; };

float4 illuminate(float2 uv:TEXCOORD0,float4 diffuse:COLOR0):COLOR0 {
    float4 base=tex2D(Base,uv);
    float ink=tex2D(Letters,uv).r;
    return float4(lerp(base.rgb,float3(.12,.09,.075),ink)*max(diffuse.rgb,.86),base.a);
}
technique Letterboard {
    pass P0 { PixelShader=compile ps_2_0 illuminate(); }
}
