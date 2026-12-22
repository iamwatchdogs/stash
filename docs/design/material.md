# Materials and motion

[Design](../DESIGN.md) · [Appearance controls](preferences.md#appearance) · [Resource budgets](../REQUIREMENTS.md#resource-budgets)

## Palette and surfaces

System follows the operating system appearance. Map dark to Matte Black and light to Satin White. Use identical geometry, hierarchy and interactions in both. These tokens are initial targets. Eight-digit hex uses trailing alpha. Verify foreground contrast after compositing at both illumination extremes.

| Token | Matte Black | Satin White |
| --- | --- | --- |
| Background base | `#0F0F11` | `#FAF9FA` |
| Primary text | `#F6F6F7` | `#272531` |
| Secondary text | `#BCBCC4` | `#615D6B` |
| Card surface | `#19191DF2` | `#FFFFFFF2` |
| Subtle surface | `#FFFFFF0D` | `#51436C0B` |
| Border | `#FFFFFF21` | `#2B19471C` |
| Surface highlight | `#FFFFFF10` | `#FFFFFF` |
| Shadow | `#00000033` | `#44305512` |
| Functional accent | `#B8E3D4` | `#276B59` |
| Secondary violet accent | `#C7B7EF` | `#70529B` |

Use muted teal-green for actions, selection, keyboard focus and syntax details. Use restrained violet for type icons. Reserve amber for warnings and red for destructive actions and errors. Keep text legible on nearly opaque cards, dialogs, menus and floating panels. Let lighting show mainly between cards. Use thin borders, subtle inset highlights and restrained shadows. Give search a nearly opaque theme surface, thin border, restrained shadow, soft inset highlight and accent focus outline. Keep utility buttons translucent. Avoid glare, strong reflections, ambient glow and heavy transparency.

## Geometry and type

All dimensions are logical pixels at reference scale. Adapt them to text scale and available space.

| Component | Radius |
| --- | --- |
| Tag chip | 5–6 |
| Compact control | 7–9 |
| Toolbar utility button | 9 |
| Floating menu | 10–12 |
| Search field | 12–14 |
| Content card | 14–16 |

Use 1 px borders, 16–18 px action icons, 32–36 px rounded-square toolbar buttons, 12–16 px card padding and 10–16 px card gaps.

Use [Inter](https://github.com/rsms/inter/blob/master/LICENSE.txt) for interface text, cards, rendered prose and Help. Use [JetBrains Mono](https://github.com/JetBrains/JetBrainsMono/blob/master/OFL.txt) for source, code examples and diagnostics. Bundle only required styles with their SIL OFL 1.1 licenses and copyright notices. Use native fallbacks for missing glyphs.

Use neutral scrollbar colors that remain distinct from the lighting. Provide rounded 7–8 px thumbs with a wider invisible drag target. Increase contrast on interaction. Avoid permanent decorative tracks and content shifts. Apply the same treatment to collections, editors, detail panes, panels, Settings and Help.

## Procedural lighting

Keep Matte Black predominantly cool charcoal with broad, diffused silver illumination. Keep Satin White near white with extremely subtle lavender shading and clean white content surfaces. Suggest satin through soft light only. Avoid literal folds, photographic fabric, hard boundaries, recognizable gradient centers, concentric gradients, geometric patterns, periodic waves and repeating tiles. Never rely solely on periodic functions or repeat recognizable lighting sequences.

| Parameter | Matte Black | Satin White |
| --- | --- | --- |
| Base RGB | (15, 15, 17) | (250, 249, 250) |
| Maximum RGB adjustment before scaling | (+16, +16, +17) | (−8, −13, +4) |
| Intensity multiplier | 0.84 | 0.84 |
| Stationary fine grain opacity | 2.1% | 1.2% |

Keep lighting intensity, grain opacity, blur and parallax rates internal. Exclude them from Settings. Apply the intensity to the combined lighting adjustment. Keep grain fixed relative to the window. Adjust initial parameters only to preserve the subtle appearance across native renderers.

Use independent spatial seeds to generate broad, overlapping irregular regions. Vary position, dimensions, curvature, inclination, intensity and separation. Sample by absolute collection offset. Keep each seed stable within the session.

```text
primary_offset   = scroll_offset * 0.185
secondary_offset = scroll_offset * 0.094
primary_light    = generate_illumination(primary_offset, primary_seed)
secondary_light  = generate_illumination(secondary_offset, secondary_seed)
background       = compose(theme_base, primary_light, secondary_light, static_grain)
```

On downward scroll, cards move up and illumination moves down. Reverse both on upward scroll. Continue variation beyond header collapse through the entire collection. Returning to an offset restores the same lighting for a given theme and viewport. Stop displacement with scrolling. Pointer movement and elapsed time alone cause no change.

Use collection motion in Home, Search and Trash. In Preview only the results column drives displacement. Keep full-page items, creation, Help and Settings stationary. Reduced motion disables displacement and retains static material unless material is off.

## Home collapse

Use a reference distance of 165–181 px. Adapt to typography and window size.

```text
progress = clamp(scroll_offset / header_collapse_distance, 0, 1)
```

Move the title and tagline upward and fade them out. Smoothly interpolate search position and width from centered to the space between Trash and Vault. Move Filter, Sort and the collection upward into the reclaimed space. Keep both controls fixed relative to the collection viewport after collapse. Reverse the interpolation to restore the original spacing. Avoid threshold jumps. Keep background sampling independent of clamped progress. [Home semantics](workspace.md#home-and-search) survive the entire transition.

## Collection transition

Span the collection width behind Filter and Sort. In Preview, limit the effect to the results column. Activate only as content passes underneath. Ramp in through the first 20 px of card movement. Blend a 58–60 px region using progressive opacity, up to 6 px of backdrop blur and a low-opacity overlay (9% dark, 13% light).

| Distance down from upper edge | Card opacity |
| --- | ---: |
| 0 px | 0% |
| 14 px | 5.5% |
| 33 px | 14% |
| 45 px | 53% |
| 58 px | 100% |

Interpolate smoothly. Increase blur toward the top. Remove it before ordinary content. Mask the complete card, including shadow, border, chips, text and controls. Conceal it fully before toolbar overlap. Reverse on re-entry. Keep Filter and Sort sharp, opaque and clickable. Make the transition layer transparent to pointer events. Avoid a visible band at rest and any opaque toolbar rectangle. Keep this mask independent of the [excerpt fade](workspace.md#cards).

## Vault perimeter

Draw a thin indicator of about 2 px along the rounded-square button perimeter. A full path represents the configured finite timeout. Recede clockwise using `clamp(remaining_time / configured_timeout, 0, 1)`. Recalculate immediately on preference changes. Reset the deadline immediately on qualifying input. Ease the path smoothly back to full over the button feedback interval. Snap to full under reduced motion. Use the functional accent and transition to muted amber during the final 60 seconds. Include remaining time in the unlocked tooltip. Remove the ring on lock, Never or disabled timer display. Show an open padlock when unlocked and a closed padlock when locked. Omit a permanent numeric countdown. Avoid pulsing or glow.

## Timing and rendering

Target 80–120 ms for button feedback, 120–160 ms for floating panels and menus, 160–200 ms for Preview, 180–220 ms for search activation and 150–200 ms for theme changes. Scroll-driven changes follow input directly. Cancel superseded transitions. Never queue animation ahead of input. Avoid staggered card entrances, bouncing controls, decorative entrance effects and artificial delays. Suppress nonessential movement under reduced motion.

Use native Rust and Slint rendering. Measure renderer costs before choosing shaders or cached procedural textures. Generate lighting at reduced resolution and upscale smoothly where useful. Cache grain and reuse resources. Invalidate lighting only for scroll, geometry or appearance changes. Keep virtualized cards independent. Avoid synchronous full-resolution CPU generation per frame. Scope blur to the transition strip. If blur exceeds budget, retain the progressive mask and approximate the soft blend. Schedule timer updates independently and avoid continuous idle redraw.

## Visual acceptance

1. Compare both themes at each supported scale. Confirm restrained lighting, readable contrast at both extremes and stable content surfaces. Verify that blank and short collections show no transition band.
2. Scroll a long mixed collection past collapse. Check continuous movement, no seams, loops or visible resets, and no change in Home ordering. Reverse to recorded offsets and compare lighting and header geometry.
3. Stop scrolling and move the pointer. Confirm stationary lighting. Repeat with reduced motion and material disabled separately.
4. Observe whole cards crossing the mask in both directions. Check full concealment, smooth return, crisp controls and unobstructed clicks. Tab to a partly hidden card and verify full visibility.
5. Test the timer at full, half, final minute, reset, timeout change, Never and lock. Measure active scrolling and idle use against the release budgets on each platform.
