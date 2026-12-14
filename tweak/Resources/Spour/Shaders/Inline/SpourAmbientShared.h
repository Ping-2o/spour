#ifndef SpourAmbientShared_h
#define SpourAmbientShared_h

// The blocks every pass of the Ambient program shares. These are the port's ABI:
// the same struct and field names the CPU side and the shader host fill.

#ifdef __METAL_VERSION__
#define SGA_F2 float2
#define SGA_F4 float4
#else
#include <simd/simd.h>
#define SGA_F2 simd_float2
#define SGA_F4 simd_float4
#endif

// Scene space is uv 0..1 over the whole screen. Glass units are x 0..1 across and
// y 0..aspect down, so circles stay round. Levels are eased mix times how far the
// scene is from paused.
typedef struct {
    SGA_F4 view;           // target uv -> scene uv: view.xy + uv * view.zw
    SGA_F4 trainLights[4];  // x (head, scene uv), y (scene uv), length, intensity
    SGA_F4 lampTint;       // linear colour of the scene's lights, for drop highlights
    SGA_F2 resolution;     // target pixels
    SGA_F2 waterSize;      // water map pixels
    SGA_F2 sway;           // plate offset in scene uv
    float aspect;          // scene height / width
    float time;            // the scene clock, slowing to a stop while paused
    float grainSeed;       // changes every frame the grain moves
    float amp;             // 1 playing, 0 paused
    float brightness;      // exposure from the mix, dimmed while paused
    float plateBlend;      // 0 plate A, 1 plate B
    float scrollA, scrollB;
    float zoom;            // plate scale about its middle, above 1 so edges never show
    float rain, thunder, fire, wind, noise;
    float ocean, forest, cafe, train;
    float blur;            // background mip behind the glass
    float fog;             // condensation
    float flash, flashX;   // lightning now, and where across the sky
    float fireLeft, fireRight;
    float slant;           // falling rain dx per dy
    float wipeFade, fogFade;
    float bead;
    float hearth;          // the cabin's share of the picture
    float grade;           // 0 as is, 1 the lift a 40 pt thumbnail needs
} SGAFrame;

// A drop on the glass, in glass units; `stretch` lengthens its tail upward.
typedef struct {
    SGA_F2 position;
    float radius;
    float stretch;
} SGADrop;

// A rising ember, drawn as a streak along its velocity.
typedef struct {
    SGA_F2 position;
    SGA_F2 velocity;
    float size;
    float heat;    // 1 white-hot, 0 dull red
    float alpha;
    float spare;
} SGAEmber;

// Where a sliding drop swept the glass clean, in glass units.
typedef struct {
    SGA_F2 from;
    SGA_F2 to;
    float radius;
    float spare[3];
} SGAWipe;

// One procedural plate's drawing.
typedef struct {
    SGA_F2 size;    // pixels
    float aspect;
    float place;    // the sound index of the place
} SGAPlate;

#endif
