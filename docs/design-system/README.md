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

## Onboarding Screen 1

Onboarding Screen 1 uses a centred, mobile-width composition on a pure
black background with controlled brand-blue ambience near the bottom.
The content column uses a 20 logical-pixel phone gutter and is capped at
460 logical pixels on wide Chrome previews.

Approved copy:

```text
Movies and shows,
ready in just a few
taps

Stream for free. No subscription required.

New to TOBY TV?

Get Started
```

The screen does not use “Games”, pricing language, an unexplained
three-dot menu, or external-link iconography. Get Started uses a normal
forward arrow.

Reusable foundations introduced for this screen:

- `TobyWordmark` renders the supplied TOBY TV wordmark asset with
  accessible semantics.
- `TobyPrimaryButton` centralises primary styling, full-width layout,
  loading, disabled, focus, pressed, and minimum-touch-target states.
- `OnboardingPageIndicator` accepts a page count and current index and
  announces the current page.
- The hero card uses a width-driven `0.66` aspect ratio, combines the
  collage artwork with a shallow responsive lower curve, and keeps the
  approved three-line headline in the lower area.
- The hero clip and border share one path. Its one-pixel border is
  brightest across the top and fades into the dark-blue background by
  the lower curve.
- Header positioning adds feature-local breathing room after the real
  safe-area inset and reserves a blank top canvas inset for web
  previews without drawing fake system interface.
- The screen-level navy and brand-blue glow begins subtly around the
  hero's lower region and strengthens toward the actions without a
  flat colour boundary.

The supplied poster collage is approved only as a development design
asset. Production artwork must be owned, licensed, authorised, or
otherwise approved for TOBY TV before release.

## Onboarding Screen 2 and flow

The onboarding route uses one static responsive shell. The TOBY TV
header, black-to-brand-blue background, page indicator, account prompt,
and Get Started action are rendered once and remain stationary during
horizontal card swipes.

A local `PageController` and current-card index coordinate a bounded
two-slide `PageView` in the hero slot. Only the Screen 1 intro card and
Screen 2 benefits card are children of the `PageView`; no backend or
product-state provider is used for this local interaction.

Screen 2 approved copy:

```text
Ready for endless
entertainment?

Watch movies and shows offline
Fresh titles added regularly
No subscription required

New to TOBY TV?

Get Started
Sign In
```

“Cancel anytime” is not used because TOBY TV is free, and “Fresh titles
added regularly” avoids making an unapproved guaranteed-weekly release
promise.

Screen 2 reuses the development collage inside the same width-driven
`0.66` carousel footprint as Screen 1. Rounded clipping contains the
artwork and copy within the card. It does not use the Screen 1 white
gradient border. Card-local top, middle-to-lower, and radial gradients
preserve artwork and text contrast without creating a separate
full-screen background.

The Screen 2 heading has heading semantics. Each benefit is announced
once in reading order, with a decorative built-in checkmark excluded
from duplicate semantics. The complete static shell scrolls vertically
when short screens or large text require it, while horizontal swiping is
restricted to the carousel region. The indicator is a semantic live
region and updates its selected dot without changing position.

The same licensing restriction applies to both artwork treatments:
production artwork must be owned, licensed, authorised, or otherwise
approved by TOBY TV.

## Brand independence

TOBY TV must not copy Netflix branding. Do not use Netflix red, Netflix typography, copied motion signatures, or visual treatments intended to imply that TOBY TV is a Netflix product.
