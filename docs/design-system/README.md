# TOBY TV Design System

This directory records approved TOBY TV visual foundations. The design system is still in progress; only rules explicitly documented here should be treated as approved.

## Brand colour

The official TOBY TV blue is:

```text
#045DAB
```

Use the official blue consistently for approved brand accents and splash motion. Do not substitute a nearby blue without a reviewed design-system decision.

## Splash background

The cinematic splash background is pure black:

```text
#000000
```

The background must not contain simulated phone status bars, home indicators, or unrelated interface elements.

## Brush-symbol assets

The six approved brush assets collectively express TOBY TV and must remain in this order:

1. `splash_brush_01.png`
2. `splash_brush_02.png`
3. `splash_brush_03.png`
4. `splash_brush_04.png`
5. `splash_brush_05.png`
6. `splash_brush_06.png`

Preserve their white brush treatment, transparent backgrounds, proportions, and supplied artwork. Do not replace them with text, icons, fonts, redrawn symbols, or full-screen screenshot slides.

## Wordmark asset

Use the supplied `toby_tv_wordmark.png` for the splash wordmark. Do not approximate it with a system font or reconstruct it from text when the approved asset is available. Preserve its aspect ratio and transparent background.

## Glow usage

Glow should be restrained, blue, and purposeful. Pair `#045DAB` with black or dark gradient sections to retain cinematic contrast. Avoid excessive bloom that obscures brush details, wordmark edges, or surrounding motion.

Splash luminous shapes use one shared visual language:

- Mostly dark cores built from black and deep navy.
- Directional gradients that reserve `#045DAB` for illuminated regions.
- A wide, faint atmospheric bloom and a smaller concentrated glow.
- A thin directional highlight rather than a uniform neon outline.
- Subtle light-intensity variation driven by the existing splash
  timeline, without visible size pulsing.

The opening bar, moving tile, orb, and final diamond retain their own
geometry and gradient direction. The orb uses a dark-to-blue radial
surface so it reads as a small energy source rather than a flat dot.

## Post-brush transition

After brush six, the luminous object follows one continuous sequence:

1. Brush-six overlap.
2. Luminous expansion behind the brush.
3. Full-screen blue-and-black diagonal flood.
4. Large-tile reform.
5. Contraction into the orb.

The broad flood retains a dark lower-left region, directional blue and
deep-navy illumination toward the upper region, a moving diagonal edge,
and layered glow. It must not read as a narrow strip, a separate small
tile, or a flat full-screen blue fade.

## Brand independence

TOBY TV must not copy Netflix branding. Do not use Netflix red, Netflix typography, copied motion signatures, or visual treatments intended to imply that TOBY TV is a Netflix product.
