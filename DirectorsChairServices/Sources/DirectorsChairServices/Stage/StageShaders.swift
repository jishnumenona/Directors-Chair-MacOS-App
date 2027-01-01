import Foundation
import simd

/// The Stage view's shaders, as text that Metal compiles when the view first opens.
///
/// They are kept as text, not as a .metal file, so the Swift packages build and test without
/// Xcode's separate Metal compiler, and so the same code draws in the app, in the tests and
/// in the pictures an agent asks for.
enum StageShaders {
    /// One of these for each picture drawn. Only 16-byte members, so Swift and Metal lay it out alike.
    struct Frame {
        var viewProjection: simd_float4x4
        /// From the model's space to the key light's picture of it.
        var shadow: simd_float4x4
        var eye: SIMD4<Float>
        /// The direction the camera looks in. w is 1 for a flat view.
        var forward: SIMD4<Float>
        /// The direction towards the key light. w is 1 when shadows are drawn.
        var key: SIMD4<Float>
        /// x: the look (0 clay, 1 colour, 2 outline, 3 depth). y, z: the near and far distance of the depth look.
        var params: SIMD4<Float>
    }

    /// One of these for each thing drawn.
    struct Draw {
        var colour: SIMD4<Float>
        /// x: roughness. y: metallic. z: 1 when there is a picture. w: 1 when the part is selected.
        var surface: SIMD4<Float>
    }

    static let source = """
    #include <metal_stdlib>
    using namespace metal;

    struct Frame {
        float4x4 viewProjection;
        float4x4 shadow;
        float4 eye;
        float4 forward;
        float4 key;
        float4 params;
    };

    struct Draw {
        float4 colour;
        float4 surface;
    };

    struct MeshIn {
        float3 position [[attribute(0)]];
        float3 normal [[attribute(1)]];
        float2 uv [[attribute(2)]];
    };

    struct MeshOut {
        float4 position [[position]];
        float3 world;
        float3 normal;
        float2 uv;
        float4 shadow;
    };

    vertex MeshOut stage_mesh_vertex(MeshIn in [[stage_in]], constant Frame &frame [[buffer(1)]]) {
        MeshOut out;
        float4 world = float4(in.position, 1.0);
        out.position = frame.viewProjection * world;
        out.world = in.position;
        out.normal = in.normal;
        out.uv = in.uv;
        out.shadow = frame.shadow * world;
        return out;
    }

    vertex float4 stage_shadow_vertex(MeshIn in [[stage_in]], constant Frame &frame [[buffer(1)]]) {
        return frame.shadow * float4(in.position, 1.0);
    }

    // 1 where the key light reaches, 0 in full shadow.
    static float stage_lit(float4 place, depth2d<float> map, sampler compare) {
        float3 p = place.xyz / place.w;
        float2 uv = float2(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5);
        if (uv.x <= 0.0 || uv.x >= 1.0 || uv.y <= 0.0 || uv.y >= 1.0 || p.z >= 1.0) { return 1.0; }
        float texel = 1.5 / float(map.get_width());
        float lit = 0.0;
        for (int y = -1; y <= 1; y++) {
            for (int x = -1; x <= 1; x++) {
                lit += map.sample_compare(compare, uv + float2(x, y) * texel, p.z - 0.003);
            }
        }
        return lit / 9.0;
    }

    // The value to write so that the picture file holds `v` after the sRGB step.
    static float stage_plain(float v) {
        return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4);
    }

    fragment float4 stage_mesh_fragment(MeshOut in [[stage_in]],
                                        constant Frame &frame [[buffer(1)]],
                                        constant Draw &draw [[buffer(2)]],
                                        texture2d<float> picture [[texture(0)]],
                                        depth2d<float> shadowMap [[texture(1)]],
                                        sampler pictureSampler [[sampler(0)]],
                                        sampler shadowSampler [[sampler(1)]]) {
        int look = int(frame.params.x + 0.5);
        float3 toEye = frame.eye.xyz - in.world;

        if (look == 3) {
            float distance = dot(-toEye, frame.forward.xyz);
            float t = saturate((distance - frame.params.y) / max(frame.params.z - frame.params.y, 1e-5));
            float v = stage_plain(1.0 - t);
            return float4(v, v, v, 1.0);
        }
        if (look == 2) {
            float3 fill = mix(float3(0.0116), float3(0.02, 0.18, 0.16), draw.surface.w * 0.55);
            return float4(fill, 1.0);
        }

        float3 N = normalize(in.normal);
        float3 V = frame.forward.w > 0.5 ? -frame.forward.xyz : normalize(toEye);
        if (dot(N, V) < 0.0) { N = -N; }

        float3 albedo = float3(0.486, 0.461, 0.417);   // the clay, #b9b5ad
        float roughness = 0.92;
        float metallic = 0.0;
        float alpha = 1.0;
        if (look == 1) {
            albedo = draw.colour.rgb;
            alpha = draw.colour.a;
            if (draw.surface.z > 0.5) {
                float4 texel = picture.sample(pictureSampler, in.uv);
                albedo *= texel.rgb;
            }
            roughness = clamp(draw.surface.x, 0.05, 1.0);
            metallic = saturate(draw.surface.y);
        }

        float3 L = normalize(frame.key.xyz);
        float lit = frame.key.w > 0.5 ? stage_lit(in.shadow, shadowMap, shadowSampler) : 1.0;
        float towards = saturate(dot(N, L));
        // Facing away from the light is shadow whatever the map says.
        lit *= smoothstep(0.0, 0.12, dot(N, L));

        float3 sky = float3(0.74, 0.79, 0.86) * 0.38;
        float3 ground = float3(0.21, 0.18, 0.15) * 0.42;
        float3 ambient = mix(ground, sky, N.y * 0.5 + 0.5);
        float3 key = float3(1.0, 0.94, 0.85) * 0.92;
        float fill = saturate(dot(N, V)) * 0.13;

        float3 diffuse = albedo * (1.0 - metallic * 0.85);
        float3 colour = diffuse * (ambient + key * towards * lit + fill);

        float3 H = normalize(L + V);
        float shine = mix(140.0, 6.0, roughness);
        float gloss = pow(saturate(dot(N, H)), shine) * (1.0 - roughness) * 0.9;
        float3 tint = mix(float3(0.28), albedo, metallic);
        colour += tint * gloss * towards * lit;
        // A metal also mirrors the sky a little, so it is never black.
        colour += albedo * metallic * ambient * 0.9;

        colour = mix(colour, float3(0.03, 0.66, 0.53), draw.surface.w * 0.16);
        return float4(colour, alpha);
    }

    struct PlainOut {
        float4 position [[position]];
        float3 world;
        float4 shadow;
    };

    vertex PlainOut stage_plain_vertex(const device packed_float3 *points [[buffer(0)]],
                                       constant Frame &frame [[buffer(1)]],
                                       uint id [[vertex_id]]) {
        PlainOut out;
        float4 world = float4(float3(points[id]), 1.0);
        out.position = frame.viewProjection * world;
        out.world = world.xyz;
        out.shadow = frame.shadow * world;
        return out;
    }

    fragment float4 stage_line_fragment(PlainOut in [[stage_in]], constant Draw &draw [[buffer(2)]]) {
        return draw.colour;
    }

    // The floor under the model: nothing but the model's shadow, fading out with distance.
    fragment float4 stage_ground_fragment(PlainOut in [[stage_in]],
                                          constant Frame &frame [[buffer(1)]],
                                          constant Draw &draw [[buffer(2)]],
                                          depth2d<float> shadowMap [[texture(1)]],
                                          sampler shadowSampler [[sampler(1)]]) {
        float lit = frame.key.w > 0.5 ? stage_lit(in.shadow, shadowMap, shadowSampler) : 1.0;
        float away = distance(in.world.xz, draw.colour.xz);
        float fade = 1.0 - smoothstep(draw.colour.w * 0.55, draw.colour.w, away);
        return float4(0.0, 0.0, 0.0, (1.0 - lit) * 0.42 * fade);
    }

    struct FillOut {
        float4 position [[position]];
    };

    // One triangle that covers the whole of the part of the picture being drawn, at the far end of the depth.
    vertex FillOut stage_fill_vertex(uint id [[vertex_id]]) {
        FillOut out;
        float2 corner = float2(float((id << 1) & 2), float(id & 2));
        out.position = float4(corner * 2.0 - 1.0, 1.0, 1.0);
        return out;
    }

    fragment float4 stage_fill_fragment(FillOut in [[stage_in]], constant Draw &draw [[buffer(2)]]) {
        return draw.colour;
    }
    """
}
