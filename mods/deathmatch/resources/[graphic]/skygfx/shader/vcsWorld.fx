#include "mta-helper.fx"
#include "pointLights.fx"

float3 PrelightScale = float3(0.5, 0.5, 0.5);
float3 PrelightOffset = 0;
float3 ObjectAmbient = 1;
float3 FogColor = 0;
float2 FogRange = float2(0, 2000);

// RenderWare's unlit/prelit path applies material opacity with a texture
// factor stage instead of D3D lighting. This includes native distance fades
// on vegetation and street furniture; gMaterialDiffuse can be stale here.
float4 TextureFactor < string renderState="TEXTUREFACTOR"; >;
int TextureTransformFlags0 < string stageState="0,TEXTURETRANSFORMFLAGS"; >;
float4x4 TextureTransform0 < string transformState="TEXTURE0"; >;
int ColorOp1 < string stageState="1,COLOROP"; >;
int AlphaOp1 < string stageState="1,ALPHAOP"; >;
int AlphaArg1 < string stageState="1,ALPHAARG1"; >;
int AlphaArg2 < string stageState="1,ALPHAARG2"; >;

float CalculateBuildingAlpha(float4 diffuse) {
    float alpha = MTACalcGTABuildingDiffuse(diffuse).a;
    // D3DTOP_DISABLE=1, MODULATE=4; D3DTA_CURRENT=1, TFACTOR=3.
    // Check the active stage as well as its arguments: the factor and alpha
    // registers may retain an earlier draw when the stage is disabled.
    if (ColorOp1 != 1 && AlphaOp1 == 4 &&
        ((AlphaArg1 == 1 && AlphaArg2 == 3) || (AlphaArg1 == 3 && AlphaArg2 == 1))) {
        alpha *= TextureFactor.a;
    }
    return alpha;
}

sampler WorldSampler = sampler_state {
    Texture = (gTexture0);
#ifdef VCS_WORLD_FOLIAGE
    MinFilter = Linear;
    MagFilter = Linear;
    MipFilter = Linear;
#endif
};

struct VertexIn {
    float4 position : POSITION;
    float2 uv : TEXCOORD0;
    float4 color : COLOR0;
};

struct VertexOut {
    float4 position : POSITION;
    float2 uv : TEXCOORD0;
    float fog : TEXCOORD1;
    float3 worldPosition : TEXCOORD2;
    float4 color : COLOR0;
};

VertexOut worldVertex(VertexIn input) {
    VertexOut output;
    output.position = mul(input.position, gWorldViewProjection);
    output.uv = input.uv;
#ifdef VCS_MARQUEE_RELAY
    // The theater atlas has eight relay positions, each held for four frames at 24 fps.
    output.uv.y -= floor(frac(gTime * 0.75) * 8.0) * 0.125;
#else
    if (TextureTransformFlags0 == 2)
        output.uv = mul(float3(input.uv, 1.0), (float3x3)TextureTransform0).xy;
#ifdef VCS_BULB_STRIP
    // The direct DFF replacement path can skip the leading UV dictionary.
    else
        output.uv.y += frac(gTime);
#endif
#endif
    output.worldPosition = mul(input.position, gWorld).xyz;
#ifdef VCS_STREET_FIXTURE
    // The stock DFF already carries full-range prelight on the pole and case.
    output.color = float4(saturate(input.color.rgb * ObjectAmbient + PrelightOffset), CalculateBuildingAlpha(input.color));
#elif defined(VCS_WORLD_ADDITIVE)
    // Neon and lit-window meshes carry their emitted color in the prelight.
    output.color = float4(input.color.rgb, CalculateBuildingAlpha(input.color));
#else
#ifdef VCS_WORLD_PROP
    // The VCS converter bakes material tint into the expanded vertex colors.
    // The current D3D material state can belong to an earlier draw.
    float3 lit = clamp(input.color.rgb * 255.0 * PrelightScale + PrelightOffset, 0.0, 255.0);
#else
    // Recover the VIF RGB555 values from the DFF's expanded vertex colors.
    // VU1 clips and truncates the result before the GS interpolates it.
    float3 prelight = floor(input.color.rgb * 31.0 + 0.5) * 8.0;
    float3 lit = floor(clamp(prelight * PrelightScale + PrelightOffset, 0.0, 255.0));
#endif
    output.color = float4(lit / 255.0, CalculateBuildingAlpha(input.color));
#endif
    output.fog = saturate((output.position.w - FogRange.x) / max(FogRange.y - FogRange.x, 1.0));
    return output;
}

float4 worldPixel(VertexOut input) : COLOR0 {
    float4 texel = tex2D(WorldSampler, input.uv);
#ifdef VCS_WORLD_ADDITIVE
    return float4(texel.rgb * input.color.rgb, texel.a * input.color.a * (1.0 - input.fog));
#else
#ifdef VCS_STREET_FIXTURE
    float3 surface = saturate(texel.rgb * (input.color.rgb + GetFireLighting(input.worldPosition)));
#else
    float3 surface = saturate(texel.rgb * (input.color.rgb * (255.0 / 128.0) + GetFireLighting(input.worldPosition)));
#endif
    float alpha = texel.a * input.color.a;
    return float4(lerp(surface, FogColor, input.fog), alpha);
#endif
}

// Ordinary world materials inherit the native render states.
technique vcs_leeds {
    pass P0 {
#ifdef VCS_WORLD_ADDITIVE
        AlphaTestEnable = false;
        AlphaBlendEnable = true;
        BlendOp = ADD;
        SrcBlend = SRCALPHA;
        DestBlend = ONE;
        ZWriteEnable = false;
#endif
#ifdef VCS_SHOP_SHADOW
        AlphaTestEnable = false;
        AlphaBlendEnable = true;
        SrcBlend = SRCALPHA;
        DestBlend = INVSRCALPHA;
        ZWriteEnable = false;
#endif
        FogEnable = false;
        VertexShader = compile vs_2_0 worldVertex();
        PixelShader = compile ps_2_0 worldPixel();
    }
}
